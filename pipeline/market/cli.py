"""market update | build | seed. The site directory holds history (data/) and the published API (api/)."""
from __future__ import annotations

import argparse
import json
import re
from pathlib import Path

from . import analyze, social, update, yahoo
from .store import Site, catalog

DEFAULT_SITE = Path(__file__).resolve().parents[2] / "site"
OLD_NAMES = {  # catalog id -> file name used by the first exploratory crawl
    "canon-g7x-ii": "canon-g7-x-mark-ii", "canon-g7x-iii": "canon-g7-x-mark-iii",
    "fujifilm-f31fd": "fujifilm-finepix-f31fd", "canon-s95": "canon-powershot-s95",
}


def seed(site: Site, src: Path):
    """Import an earlier crawl (one JSON file per model) into history, merging by auction id."""
    for m in catalog():
        f = src / f"{OLD_NAMES.get(m['id'], m['id'])}.json"
        if not f.exists():
            print("no seed for", m["id"])
            continue
        old = json.loads(f.read_text())["items"]
        have = {s["auctionId"]: s for s in site.history(m["id"])}
        for it in old:
            have.setdefault(it["auctionId"], yahoo.slim(it))
        sales = sorted(have.values(), key=lambda s: s["endTime"])
        site.save_history(m["id"], sales)
        print(f"{m['id']}: {len(sales)} in history")


def main(argv=None):
    p = argparse.ArgumentParser(prog="market")
    p.add_argument("--site", type=Path, default=DEFAULT_SITE)
    sub = p.add_subparsers(dest="cmd", required=True)
    u = sub.add_parser("update", help="fetch new sales, live listings, photos; then build")
    u.add_argument("--models", nargs="*")
    u.add_argument("--max-pages", type=int, default=3, help="sold pages per model, 100 results each")
    u.add_argument("--no-photos", action="store_true")
    u.add_argument("--no-social", action="store_true", help="skip the TikTok buzz search (needs MONID_API_KEY)")
    sub.add_parser("build", help="rebuild api/ from stored data")
    so = sub.add_parser("social", help="fetch TikTok buzz only, then build")
    so.add_argument("--models", nargs="*")
    s = sub.add_parser("seed", help="import an earlier crawl directory")
    s.add_argument("src", type=Path)
    a = p.parse_args(argv)
    site = Site(a.site)
    if a.cmd == "update":
        update.run(site, a.models, a.max_pages, not a.no_photos)
        if yahoo.STATS["ok"] == 0:
            raise SystemExit("no Yahoo page loaded; the data was not refreshed")
        if not a.no_social:
            social.update(site, a.models)
        analyze.build(site)
    elif a.cmd == "social":
        social.update(site, a.models)
        analyze.build(site)
    elif a.cmd == "build":
        analyze.build(site)
    elif a.cmd == "seed":
        seed(site, a.src)


if __name__ == "__main__":
    main()
