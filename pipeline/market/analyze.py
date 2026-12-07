"""Turn sold history into the published market view: price, trend, volume, bidding, a call and a short recap.

The call and forecast are prototype heuristics, not a backtested model. The app says so.
"""
from __future__ import annotations

import math
import re
import shutil
import statistics
from collections import Counter, defaultdict
from datetime import datetime, timedelta, timezone
from pathlib import Path

from . import filters, social, yahoo
from .store import Site, catalog, config, now_iso

RENDERS = Path(__file__).resolve().parent.parent / "renders"

DAY = 86400.0


def ts(item: dict) -> float:
    return datetime.fromisoformat(item["endTime"]).timestamp()


def clip(x: float, lo: float = -1.0, hi: float = 1.0) -> float:
    return max(lo, min(hi, x))


def median(xs):
    return statistics.median(xs) if xs else None


def landed_jpy(price: float, cfg: dict) -> float:
    c = cfg["landed"]
    return (price * (1 + c["payment_fee_pct"] / 100 + c["us_tariff_pct"] / 100)
            + c["proxy_fee_jpy"] + c["domestic_shipping_jpy"] + c["intl_shipping_jpy"])


def clean_sales(sales: list[dict], model: dict) -> tuple[list[dict], int]:
    body = [s for s in sales if s.get("price") and filters.is_body(s, model)]
    parts = sum(1 for s in body if filters.for_parts(s))
    working = [s for s in body if not filters.for_parts(s)]
    if not working:
        return [], parts
    newest = max(ts(s) for s in working)
    window = [s["price"] for s in working if ts(s) >= newest - 60 * DAY] or [s["price"] for s in working]
    window.sort()
    ref = window[int(0.6 * (len(window) - 1))]  # above the median: leftover accessories sit low, not high
    kept = [s for s in working if 0.3 * ref <= s["price"] <= 3.0 * ref]
    return kept, parts


def weekly(sales: list[dict], weeks: int, now: float) -> list[dict]:
    """Median price per week (weeks start Monday, UTC), oldest first."""
    start_of_this_week = datetime.fromtimestamp(now, timezone.utc).date()
    start_of_this_week -= timedelta(days=start_of_this_week.weekday())
    buckets = defaultdict(list)
    for s in sales:
        d = datetime.fromtimestamp(ts(s), timezone.utc).date()
        buckets[d - timedelta(days=d.weekday())].append(s)
    out = []
    for k in range(weeks - 1, -1, -1):
        wk = start_of_this_week - timedelta(weeks=k)
        b = buckets.get(wk, [])
        bids = [s["bidCount"] for s in b if not s.get("isFixedPrice")]
        out.append({"week": wk.isoformat(), "median_jpy": median([s["price"] for s in b]), "n": len(b),
                    "bids": round(statistics.mean(bids), 1) if bids else None})
    return out


def slope_per_week(series: list[dict]) -> tuple[float, float]:
    """Weighted least squares of log weekly median on week index. Returns (slope, residual sd)."""
    pts = [(i, math.log(w["median_jpy"]), w["n"]) for i, w in enumerate(series) if w["median_jpy"] and w["n"] >= 2]
    if len(pts) < 5:
        return 0.0, 0.1
    sw = sum(p[2] for p in pts)
    mx = sum(p[0] * p[2] for p in pts) / sw
    my = sum(p[1] * p[2] for p in pts) / sw
    sxx = sum(p[2] * (p[0] - mx) ** 2 for p in pts)
    if sxx == 0:
        return 0.0, 0.1
    b = sum(p[2] * (p[0] - mx) * (p[1] - my) for p in pts) / sxx
    resid = [p[1] - (my + b * (p[0] - mx)) for p in pts]
    sd = statistics.pstdev(resid) if len(resid) > 1 else 0.1
    return b, sd


def pct(a, b):
    return (a / b - 1) if a and b else None


def recap(name: str, short: str, s: dict) -> dict:
    """A plain-English summary built from the numbers. No hype, no dashes."""
    ch3 = s["change_quarter"] or 0.0
    bids_ch = pct(s["bids"], s["bids_prior"]) or 0.0
    supply_ch = pct(s["sales_week"], s["sales_week_prior"]) or 0.0
    if ch3 > 0.03 and bids_ch > 0.05:
        head = "Climbing, and bidders are piling in."
    elif ch3 > 0.03:
        head = "Prices are up, but bidding is cooling."
    elif ch3 < -0.03 and supply_ch > 0.1:
        head = "Slipping as more sellers list."
    elif ch3 < -0.03:
        head = "Softening. Patient buyers have the edge."
    elif bids_ch > 0.1:
        head = "Flat prices, busier auctions."
    else:
        head = "Steady. Prices barely moved."

    usd = lambda v: f"${v:,.0f}"
    parts = [f"The {short} sold for a median {usd(s['price_usd'])} in Japan over the last four weeks"]
    if s["change_quarter"] is not None:
        word = "up" if ch3 >= 0 else "down"
        parts[0] += f", {word} {abs(ch3) * 100:.0f}% from three months ago."
    else:
        parts[0] += "."
    if s["bids"] is not None and s["bids_prior"]:
        trend = "up from" if bids_ch > 0.05 else "down from" if bids_ch < -0.05 else "about the same as"
        parts.append(f"Auctions drew {s['bids']:.0f} bids on average, {trend} {s['bids_prior']:.0f} before.")
    if s["sales_week_prior"]:
        trend = "more than" if supply_ch > 0.1 else "fewer than" if supply_ch < -0.1 else "about as many as"
        parts.append(f"About {s['sales_week']:.0f} sold a week, {trend} last quarter.")
    parts.append(f"Bought through a proxy and shipped to the US, expect about {usd(s['landed_usd'])} all in.")
    return {"headline": head, "body": " ".join(parts)}


def summarize(model: dict, sales: list[dict], parts: int, jpy: float, cfg: dict, now: float) -> dict:
    recent = [s for s in sales if ts(s) >= now - 28 * DAY]
    prior = [s for s in sales if now - 84 * DAY <= ts(s) < now - 28 * DAY]
    base = [s for s in sales if now - 118 * DAY <= ts(s) < now - 90 * DAY]
    month = [s for s in sales if now - 56 * DAY <= ts(s) < now - 28 * DAY]
    if len(recent) < 3:
        recent = sorted(sales, key=ts)[-8:]
    price = median([s["price"] for s in recent])
    series = weekly(sales, 26, now)
    slope, sd = slope_per_week(series[-16:])

    def avg_bids(xs):
        b = [s["bidCount"] for s in xs if not s.get("isFixedPrice")]
        return statistics.mean(b) if b else None

    grades = Counter(filters.grade(s) for s in recent)
    total = sum(grades.values()) or 1
    out = {
        "price_jpy": price,
        "price_usd": price / jpy if price else None,
        "change_month": pct(price, median([s["price"] for s in month])) if len(month) >= 3 else None,
        "change_quarter": pct(price, median([s["price"] for s in base])) if len(base) >= 3 else None,
        "sales_week": len([s for s in sales if ts(s) >= now - 28 * DAY]) / 4,
        "sales_week_prior": len(prior) / 8 if prior else None,
        "bids": avg_bids(recent),
        "bids_prior": avg_bids(prior),
        "watchers": statistics.mean([s.get("watchCount") or 0 for s in recent]) if recent else None,
        "low_usd": min(s["price"] for s in recent) / jpy if recent else None,
        "high_usd": max(s["price"] for s in recent) / jpy if recent else None,
        "condition": {g: round(grades.get(g, 0) / total, 2) for g in ("Mint", "Excellent", "Good", "Fair", "Poor")},
        "clean_share": round((grades.get("Mint", 0) + grades.get("Excellent", 0)) / total, 2),
        "for_parts_share": round(parts / (parts + len(sales)), 2) if sales else None,
        "sold_total": len(sales),
        "landed_usd": landed_jpy(price, cfg) / jpy if price else None,
    }
    # The call: momentum, demand (bids per auction), supply (sales per week). Supply rising is a negative.
    m = clip((out["change_quarter"] if out["change_quarter"] is not None else slope * 13) / 0.15)
    b = clip((pct(out["bids"], out["bids_prior"]) or 0) / 0.3)
    s_ = clip((pct(out["sales_week"], out["sales_week_prior"]) or 0) / 0.5)
    score = 5 + 5 * (0.5 * m + 0.3 * b - 0.2 * s_)
    n_recent = len([s for s in sales if ts(s) >= now - 28 * DAY])
    score = 5 + (score - 5) * min(1.0, n_recent / 20)  # few sales: lean toward Hold
    out["confidence"] = "High" if n_recent >= 20 else "Medium" if n_recent >= 6 else "Low"
    out["score"] = round(score, 1)
    out["call"] = "Buy" if score >= 6.2 else "Sell" if score <= 3.8 else "Hold"
    out["drivers"] = {"momentum": round(m, 2), "demand": round(b, 2), "supply": round(s_, 2)}
    drift = clip(slope, -0.03, 0.03) * 13 * 0.5  # half of the recent weekly trend, carried 13 weeks
    spread = clip(sd * math.sqrt(13) / 2, 0.04, 0.25)
    fc = price * math.exp(drift) if price else None
    when = datetime.fromtimestamp(now + 90 * DAY, timezone.utc)
    out["forecast"] = {
        "usd": fc / jpy if fc else None,
        "low_usd": fc * math.exp(-spread) / jpy if fc else None,
        "high_usd": fc * math.exp(spread) / jpy if fc else None,
        "date": when.date().isoformat(),
        "label": when.strftime("%B"),
    }
    out["weekly"] = [dict(w, median_usd=(w["median_jpy"] / jpy if w["median_jpy"] else None)) for w in series]
    # Sparkline: three-week rolling median, so one odd week doesn't make a zigzag.
    usd = [w["median_usd"] for w in out["weekly"]]
    smooth = [median([v for v in usd[max(0, i - 2):i + 1] if v]) for i in range(len(usd))]
    out["spark"] = [round(v) if v else None for v in smooth[-13:]]
    return out


def live_listings(model: dict, items: list[dict], price_jpy: float | None, jpy: float, cfg: dict) -> list[dict]:
    out = []
    for it in items:
        if not it.get("price") or not filters.is_body(it, model) or filters.for_parts(it):
            continue
        buy_now = it.get("buyNowPrice")
        price = buy_now if it.get("isFixedPrice") and buy_now else it["price"]
        if price_jpy and price < 0.35 * price_jpy and it.get("bidCount", 0) < 5:
            continue  # an opening bid of a few yen tells us nothing about the final price
        out.append({
            "id": it["auctionId"],
            "title": it["title"],
            "image": it.get("imageUrl"),
            "kind": "Buy now" if it.get("isFixedPrice") else "Auction",
            "price_usd": price / jpy,
            "buy_now_usd": buy_now / jpy if buy_now else None,
            "landed_usd": landed_jpy(price, cfg) / jpy,
            "vs_market": pct(price, price_jpy) if it.get("isFixedPrice") else None,  # a live bid is not a price yet
            "bids": it.get("bidCount"),
            "ends": it.get("endTime"),
            "grade": filters.grade(it),
            "url": yahoo.buyee_url(it["auctionId"]),
            "yahoo_url": f"https://page.auctions.yahoo.co.jp/jp/auction/{it['auctionId']}",
        })
    out.sort(key=lambda x: x["ends"] or "")
    return out[:15]


def build(site: Site):
    cfg = config()
    jpy = site.fx().get("jpy_per_usd") or cfg["fx"]["fallback_jpy_per_usd"]
    media = site.media()
    now = datetime.now(timezone.utc).timestamp()
    models = catalog()
    stats = {}
    for m in models:
        sales, parts = clean_sales(site.history(m["id"]), m)
        if len(sales) < 8:
            continue
        stats[m["id"]] = (sales, summarize(m, sales, parts, jpy, cfg, now))

    for mid, (sales, _) in stats.items():  # no Wikipedia photo: use the most-watched clean recent sale's photo
        if not (media.get(mid) or {}).get("image"):
            best = max((s for s in sales[-200:] if s.get("imageUrl") and filters.grade(s) in ("Mint", "Excellent")),
                       key=lambda s: s.get("watchCount") or 0, default=None)
            if best:
                # The resizing proxy wraps the original: auc-pctr.c.yimg.jp/i/<host/path>?w=300... Link the original.
                big = re.sub(r"^https://auc-pctr\.c\.yimg\.jp/i/", "https://", best["imageUrl"]).split("?")[0]
                media[mid] = {"image": big, "thumb": best["imageUrl"], "source": "Yahoo Auctions listing"}

    # Studio renders (pipeline/renders/<id>.jpg) win over any photo: uniform look across the app.
    # Copied next to api/ so the link is relative and works on any host.
    out = site.root / "renders"
    for mid in stats:
        src = RENDERS / f"{mid}.jpg"
        if src.exists():
            out.mkdir(exist_ok=True)
            shutil.copy2(src, out / src.name)
            media[mid] = {"image": f"../renders/{src.name}", "thumb": f"../renders/{src.name}", "source": "Studio render"}

    buzz = social.summarize(site, list(stats))

    def card(m):
        s = stats[m["id"]][1]
        b = buzz.get(m["id"], {})
        img = media.get(m["id"], {})
        return {
            "id": m["id"], "name": m["name"], "type": m["type"], "year": m["year"], "lists": m["lists"],
            "image": img.get("image"), "thumb": img.get("thumb"),
            "price_usd": s["price_usd"], "change_month": s["change_month"], "change_quarter": s["change_quarter"],
            "sales_week": s["sales_week"], "bids": s["bids"], "score": s["score"], "call": s["call"],
            "forecast_usd": s["forecast"]["usd"], "spark": s["spark"], "landed_usd": s["landed_usd"],
            "buzz": b.get("buzz"), "buzz_change_week": b.get("buzz_change_week"),
        }

    cards = [card(m) for m in models if m["id"] in stats]
    lists = Counter(l for c in cards for l in c["lists"])
    generated = now_iso()
    site.publish("market.json", {
        "generated": generated, "jpy_per_usd": jpy, "models": cards,
        "lists": [{"name": k, "count": v} for k, v in sorted(lists.items(), key=lambda kv: -kv[1])],
        "note": "Japan sold prices from Yahoo Auctions, converted at today's rate. Calls and forecasts are prototype heuristics.",
    })

    by_id = {c["id"]: c for c in cards}
    for m in models:
        if m["id"] not in stats:
            continue
        sales, s = stats[m["id"]]
        me = by_id[m["id"]]
        peers = [c for c in cards if c["id"] != m["id"]]
        peers.sort(key=lambda c: (c["type"] != m["type"], abs(math.log(c["price_usd"] / me["price_usd"]))))
        recent = sorted(sales, key=ts, reverse=True)[:15]
        short = m["name"].split(" ", 1)[-1] if len(m["name"].split(" ", 1)[-1]) >= 2 else m["name"]
        site.publish(f"models/{m['id']}.json", {
            "generated": generated,
            "model": {k: m[k] for k in ("id", "name", "type", "year", "lists")},
            "image": media.get(m["id"], {}),
            "stats": {k: v for k, v in s.items() if k not in ("weekly", "spark")},
            "weekly": s["weekly"],
            "recap": recap(m["name"], short, s),
            "live": live_listings(m, site.open_items(m["id"]), s["price_jpy"], jpy, cfg),
            "recent": [{"title": r["title"], "price_usd": r["price"] / jpy, "bids": r.get("bidCount"),
                        "ended": r["endTime"], "grade": filters.grade(r), "image": r.get("imageUrl"),
                        "url": f"https://page.auctions.yahoo.co.jp/jp/auction/{r['auctionId']}"} for r in recent],
            "photos": site.photos(m["id"]),
            "social": buzz.get(m["id"]),
            "similar": peers[:6],
        })
    print(f"published {len(cards)} models at ¥{jpy:.1f}/$")
    return cards
