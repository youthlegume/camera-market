"""Social buzz per camera from Monid's free TikTok search.

Each run searches TikTok for every model and merges the videos into what earlier runs saw, so coverage
grows day by day. Buzz is how much attention the videos posted in the last 30 days got, ranked across models.

The free tier allows 50 social calls an hour and 200 a day per workspace, so one call per model per day.
"""
from __future__ import annotations

import json
import math
import os
import re
import time
import urllib.error
import urllib.request
from datetime import datetime, timedelta, timezone

from .store import Site, catalog, now_iso

API = "https://api.monid.ai/v1/run"
WINDOW_DAYS = 30
KEEP_DAYS = 365  # videos posted before this are dropped from the store


class RateLimited(Exception):
    @property
    def retry_after(self) -> int:
        m = re.search(r"Retry after (\d+)s", str(self))
        return int(m.group(1)) + 2 if m else 60


def search_tiktok(key: str, query: str, limit: int = 20) -> list[dict]:
    body = json.dumps({"provider": "sft", "endpoint": "/free/tiktok/search", "input": {"query": query, "limit": limit}})
    req = urllib.request.Request(API, body.encode(), {"Authorization": f"Bearer {key}", "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=90) as r:
            run = json.load(r)
    except urllib.error.HTTPError as e:
        if e.code == 404:  # no match
            return []
        if e.code == 429:
            raise RateLimited(e.read().decode(errors="replace")[:300])
        raise
    if run.get("status") == "BLOCKED":
        raise RateLimited(json.dumps({k: v for k, v in run.items() if k not in ("output", "hints")})[:300])
    return (run.get("output") or {}).get("videos") or []


def slim(v: dict) -> dict:
    return {"id": v["id"], "url": v.get("url"), "author": (v.get("author") or {}).get("handle"),
            "text": (v.get("text") or "")[:200], "views": v.get("views") or 0, "likes": v.get("likes") or 0,
            "comments": v.get("comments") or 0, "shares": v.get("shares") or 0,
            "posted": v.get("postedAt"), "thumb": v.get("thumbnailUrl")}


def _ts(iso: str | None) -> float:
    return datetime.fromisoformat(iso.replace("Z", "+00:00")).timestamp() if iso else 0.0


def update(site: Site, only: list[str] | None = None, pause: float = 1.0):
    key = os.environ.get("MONID_API_KEY")
    if not key:
        print("social: MONID_API_KEY not set, skipped", flush=True)
        return
    today = datetime.now(timezone.utc).date().isoformat()
    cutoff = (datetime.now(timezone.utc) - timedelta(days=KEEP_DAYS)).timestamp()
    done = 0
    # The free tier allows a couple of calls a minute: wait as long as Monid asks, within a time budget.
    deadline = time.monotonic() + 45 * 60
    # Stalest first, so when a limit cuts a run short, the skipped models go first next time.
    models = sorted((m for m in catalog() if not only or m["id"] in only),
                    key=lambda m: site.social(m["id"]).get("fetched", ""))
    for m in models:
        rec = site.social(m["id"])
        if rec.get("fetched", "")[:10] == today:  # a rerun the same day spends no calls
            continue
        found = None
        while found is None:
            try:
                try:
                    found = search_tiktok(key, m["name"])
                except urllib.error.HTTPError as e:  # Monid's upstream fails now and then; one retry
                    if e.code < 500:
                        raise
                    time.sleep(5)
                    found = search_tiktok(key, m["name"])
            except RateLimited as e:
                if time.monotonic() + e.retry_after > deadline:
                    break
                time.sleep(e.retry_after)
            except Exception as e:
                print(f"social: {m['id']}: {e}", flush=True)
                break
        if found is None:
            if time.monotonic() >= deadline - 120:
                print(f"social: out of time after {done} searches; the rest go first next run", flush=True)
                break
            continue
        videos = {v["id"]: v for v in rec.get("videos", [])}
        for v in found:
            videos[v["id"]] = slim(v)  # newer counts replace older ones
        kept = [v for v in videos.values() if _ts(v["posted"]) >= cutoff]
        site.save_social(m["id"], {"fetched": now_iso(), "videos": sorted(kept, key=lambda v: v["posted"] or "", reverse=True),
                                   "snapshots": rec.get("snapshots", [])})
        done += 1
        print(f"social: {m['id']}: {len(found)} found, {len(kept)} stored", flush=True)
        time.sleep(pause)


def summarize(site: Site, ids: list[str]) -> dict[str, dict]:
    """Per model: recent videos, their views, a 0-100 buzz rank across models, and the change against a week ago."""
    now = datetime.now(timezone.utc)
    since = (now - timedelta(days=WINDOW_DAYS)).timestamp()
    out = {}
    for mid in ids:
        rec = site.social(mid)
        if not rec.get("videos"):
            continue
        recent = [v for v in rec["videos"] if _ts(v["posted"]) >= since]
        out[mid] = {"videos_month": len(recent), "views_month": sum(v["views"] for v in recent),
                    "likes_month": sum(v["likes"] for v in recent),
                    "top": sorted(recent, key=lambda v: -v["views"])[:3]}
    # Rank on log views so one viral video does not flatten everyone else. No recent views, no buzz.
    order = sorted((k for k in out if out[k]["views_month"] > 0),
                   key=lambda k: (math.log1p(out[k]["views_month"]), out[k]["videos_month"]))
    for mid in out:
        out[mid]["buzz"] = 0
    for i, mid in enumerate(order):
        out[mid]["buzz"] = round(1 + 99 * i / max(1, len(order) - 1))

    today = now.date().isoformat()
    week_ago = (now - timedelta(days=7)).date().isoformat()
    for mid, s in out.items():
        rec = site.social(mid)
        snaps = [x for x in rec.get("snapshots", []) if x["date"] != today]
        prior = [x for x in snaps if x["date"] <= week_ago]
        s["buzz_change_week"] = s["buzz"] - prior[-1]["buzz"] if prior else None
        snaps.append({"date": today, "buzz": s["buzz"], "views_month": s["views_month"], "videos_month": s["videos_month"]})
        rec["snapshots"] = snaps[-120:]
        site.save_social(mid, rec)
        s["history"] = [{"date": x["date"], "buzz": x["buzz"]} for x in rec["snapshots"]]
    return out
