"""Fetch new sold results and live listings for every model, plus FX, product photos and Flickr shots."""
from __future__ import annotations

import json
import time
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timedelta, timezone

from . import yahoo
from .store import Site, catalog, config, now_iso

UA = "camera-market-prototype/0.2 (personal research)"


def _json(url: str):
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    return json.loads(urllib.request.urlopen(req, timeout=60).read().decode("utf-8", "ignore"))


def end_ts(item: dict) -> float:
    return datetime.fromisoformat(item["endTime"]).timestamp()


def update_sales(site: Site, model: dict, max_pages: int, history_days: int, pause: float) -> str:
    sales = site.history(model["id"])
    known = {s["auctionId"] for s in sales}
    newest = max((end_ts(s) for s in sales), default=0)
    added = 0
    for page in range(max_pages):
        start = 1 + 100 * page
        if start > 1000:  # Yahoo stops paging after 1,000 results
            break
        listing = yahoo.closed(model["q"], model["cat"], start)
        time.sleep(pause)
        if not listing or not listing.get("items"):
            break
        items = [yahoo.slim(i) for i in listing["items"]]
        fresh = [i for i in items if i["auctionId"] not in known]
        for i in fresh:
            known.add(i["auctionId"])
            sales.append(i)
        added += len(fresh)
        oldest_on_page = min(end_ts(i) for i in items)
        if oldest_on_page < newest - 2 * 86400:  # reached sales we already had
            break
        if start + 100 > listing.get("totalResultsAvailable", 0):
            break
    cutoff = (datetime.now(timezone.utc) - timedelta(days=history_days)).timestamp()
    sales = [s for s in sales if end_ts(s) >= cutoff]
    sales.sort(key=end_ts)
    site.save_history(model["id"], sales)

    live = yahoo.open_listings(model["q"], model["cat"])
    time.sleep(pause)
    if live is not None:
        site.save_open(model["id"], [yahoo.slim(i) for i in live.get("items", [])])
    return f"{model['id']}: +{added} sold, {len(sales)} kept, {len((live or {}).get('items', []))} live"


def update_fx(site: Site, fallback: float):
    try:
        rate = _json("https://open.er-api.com/v6/latest/USD")["rates"]["JPY"]
        site.save_fx({"jpy_per_usd": rate, "fetched": now_iso(), "source": "open.er-api.com"})
    except Exception:
        if not site.fx():
            site.save_fx({"jpy_per_usd": fallback, "fetched": now_iso(), "source": "fallback"})


def update_media(site: Site, models: list[dict]):
    """Product photo from the model's Wikipedia page. Fetched once per model."""
    media = {k: v for k, v in site.media().items() if v.get("image")}  # failures are retried next run
    todo = [m for m in models if m["id"] not in media]
    titles = sorted({m["wiki"].replace("_", " ") for m in todo})
    found: dict[str, dict] = {}
    for i in range(0, len(titles), 40):
        params = {"action": "query", "prop": "pageimages", "piprop": "original|thumbnail", "pithumbsize": 640,
                  "redirects": 1, "format": "json", "titles": "|".join(titles[i:i + 40])}
        try:
            q = _json("https://en.wikipedia.org/w/api.php?" + urllib.parse.urlencode(params))["query"]
        except Exception:
            continue
        alias = {r["from"]: r["to"] for r in q.get("normalized", []) + q.get("redirects", [])}
        pages = {p["title"]: p for p in q.get("pages", {}).values()}
        for t in titles[i:i + 40]:
            p = pages.get(alias.get(alias.get(t, t), alias.get(t, t)))
            if p and p.get("original"):
                found[t] = {"image": p["original"]["source"], "thumb": (p.get("thumbnail") or {}).get("source"),
                            "source": "https://en.wikipedia.org/wiki/" + urllib.parse.quote(p["title"].replace(" ", "_"))}
        time.sleep(1)
    for m in todo:
        hit = found.get(m["wiki"].replace("_", " "))
        if hit:
            media[m["id"]] = hit
    site.save_media(media)


def update_photos(site: Site, model: dict):
    """Recent public Flickr photos tagged with the camera. Film scans rarely carry camera EXIF, so tags it is."""
    try:
        feed = _json("https://www.flickr.com/services/feeds/photos_public.gne?format=json&nojsoncallback=1&tags="
                     + urllib.parse.quote(model["tag"]))
    except Exception:
        return
    photos = []
    for it in feed.get("items", []):
        m = (it.get("media") or {}).get("m")
        if not m:
            continue
        author = it.get("author", "")
        name = author.split('("')[-1].rstrip('")') if '("' in author else author
        photos.append({"url": m.replace("_m.", "_b."), "thumb": m.replace("_m.", "_n."),
                       "link": it.get("link"), "author": name, "title": it.get("title", "")})
    site.save_photos(model["id"], photos[:12])


def run(site: Site, only: list[str] | None = None, max_pages: int = 3, photos: bool = True):
    cfg = config()
    models = [m for m in catalog() if not only or m["id"] in only]
    update_fx(site, cfg["fx"]["fallback_jpy_per_usd"])
    update_media(site, models)
    with ThreadPoolExecutor(cfg["fetch"]["threads"]) as ex:
        jobs = [ex.submit(update_sales, site, m, max_pages, cfg["fetch"]["history_days"], cfg["fetch"]["pause_seconds"])
                for m in models]
        for j in jobs:
            try:
                print(j.result(), flush=True)
            except Exception as e:  # one model failing should not stop the rest
                print("error:", e, flush=True)
    print(f"yahoo pages: {yahoo.STATS['ok']} ok, {yahoo.STATS['failed']} failed", flush=True)
    if photos:
        for m in models:
            update_photos(site, m)
            time.sleep(0.5)
