"""Yahoo Auctions Japan: closed (sold) and open search results, read from the page's __NEXT_DATA__ JSON."""
from __future__ import annotations

import json
import re
import time
import urllib.parse
import urllib.request

UA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124 Safari/537.36"
NEXT = re.compile(r'<script id="__NEXT_DATA__"[^>]*>(.*?)</script>', re.S)

# Page fetches that worked and failed this run, so a blocked or broken run is visible.
STATS = {"ok": 0, "failed": 0}

# Fields kept from each search result. Everything else is dropped to keep history small.
KEEP = ("auctionId", "title", "price", "bidCount", "endTime", "itemCondition", "watchCount",
        "isFixedPrice", "buyNowPrice", "imageUrl")


def _get(url: str, tries: int = 5) -> dict | None:
    for attempt in range(tries):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": UA, "Accept-Language": "ja"})
            html = urllib.request.urlopen(req, timeout=90).read().decode("utf-8", "ignore")
            m = NEXT.search(html)
            if not m:
                raise ValueError("no __NEXT_DATA__")
            props = json.loads(m.group(1))["props"]["pageProps"]
            listing = props["initialState"]["search"]["items"]["listing"]
            STATS["ok"] += 1
            return listing
        except Exception as e:  # network errors, throttling pages, layout changes
            err = e
            time.sleep(15 * (attempt + 1))  # Yahoo answers bursts with 500s
    STATS["failed"] += 1
    if STATS["failed"] <= 5:
        print(f"fetch failed: {type(err).__name__}: {err} ({url[:90]})", flush=True)
    return None


def slim(item: dict) -> dict:
    out = {k: item.get(k) for k in KEEP}
    path = item.get("categoryPath") or []
    out["cat"] = [c["id"] for c in path[2:]]
    out["catName"] = path[-1]["name"] if path else ""
    return out


def closed(query: str, cat: int, start: int = 1, per_page: int = 100) -> dict | None:
    """Sold results, newest first. `start` is 1-based (1, 101, 201...)."""
    params = {"p": query, "auccat": cat, "n": per_page, "b": start, "s1": "end", "o1": "d"}
    return _get("https://auctions.yahoo.co.jp/closedsearch/closedsearch?" + urllib.parse.urlencode(params))


def open_listings(query: str, cat: int, per_page: int = 50) -> dict | None:
    """Live listings, ending soonest first."""
    params = {"p": query, "auccat": cat, "n": per_page, "s1": "end", "o1": "a"}
    return _get("https://auctions.yahoo.co.jp/search/search?" + urllib.parse.urlencode(params))


def buyee_url(auction_id: str) -> str:
    return f"https://buyee.jp/item/jdirectitems/auction/{auction_id}"
