"""car-arb: scrape watched models, score them, write data/public/feed.json for the iOS app."""

from __future__ import annotations

import argparse
import functools
import http.server
import json
import socket
import sys
from datetime import date, datetime, timezone

from . import fx, score, store
from .config import DATA, load_config, load_watchlist
from .scrape import fetch_markdown
from .sources import ADAPTERS

FEED = DATA / "public" / "feed.json"


def run(args: argparse.Namespace) -> int:
    cfg = load_config()
    models = load_watchlist()
    if args.models:
        models = [m for m in models if m.id in args.models]
    sources = args.sources or list(ADAPTERS)
    today = date.today()
    rates = fx.rates(cfg["fx_fallback"], offline=args.offline)
    db = store.connect()

    # Several watched models share one search page (all the Skylines), so fetch each page once.
    searches: dict[tuple[str, str, str], list] = {}
    for m in models:
        for s in m.sources:
            if s in sources:
                searches.setdefault((s, m.make, m.slug(s)), []).append(m)

    counts: dict[str, int] = {}
    for (src, make, slug), group in searches.items():
        adapter = ADAPTERS[src]
        listings = []
        for url in adapter.search_urls(make, slug, args.pages or cfg["pages_per_search"]):
            md = fetch_markdown(url, delay=cfg["request_delay_s"], refresh=args.refresh, offline=args.offline)
            if md is None:
                break
            page = adapter.parse(md)
            print(f"  {src:13} {make}/{slug:10} {len(page):3} listings  {url}")
            fresh = [x for x in page if x.id not in {y.id for y in listings}]
            if not fresh:
                break
            listings += fresh

        for l in listings:
            m = score.match_model(l, group)
            if m is None or not l.price:
                continue
            entry = build_entry(l, m, adapter, cfg, rates, today)
            store.upsert(db, entry, today)
            counts[m.id] = counts.get(m.id, 0) + 1
    db.commit()

    entries = store.recent_entries(db, today, cfg["keep_days"])
    entries.sort(key=lambda e: e["spread_usd"], reverse=True)
    feed = {
        "generated_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "home_market": cfg["home_market"],
        "min_spread_usd": cfg["min_spread_usd"],
        "fx": {k: v for k, v in rates.items() if k in {"EUR", "JPY", "GBP"}},
        "models": [
            {"id": m.id, "name": m.name, "us_value": list(m.us_value), "notes": m.notes, "matched_today": counts.get(m.id, 0)}
            for m in load_watchlist()
        ],
        "listings": entries,
    }
    FEED.parent.mkdir(parents=True, exist_ok=True)
    FEED.write_text(json.dumps(feed, indent=1, ensure_ascii=False))

    deals = [e for e in entries if e["is_deal"]]
    new = [e for e in entries if e["is_new"]]
    print(f"\n{len(entries)} listings, {len(new)} new today, {len(deals)} deals -> {FEED}")
    for e in deals[:10]:
        print(f"  +${e['spread_usd']:>7,}  {e['model_name']:32} {e['year']}  {e['source_name']:12} {e['url']}")
    return 0


def build_entry(l, m, adapter, cfg: dict, rates: dict, today: date) -> dict:
    landed, breakdown = score.landed_cost(l, adapter.ORIGIN, cfg, rates)
    value, band, trim, value_notes = score.us_value(l, m)
    elig = score.eligibility(l.year, l.month, today, cfg["soon_months"])
    spread = round(value - landed)
    return {
        "id": l.id,
        "source": l.source,
        "source_name": adapter.NAME,
        "origin": adapter.ORIGIN,
        "url": l.url,
        "title": l.title,
        "model_id": m.id,
        "model_name": m.name,
        "year": l.year,
        "month": l.month,
        "mileage_km": l.mileage_km,
        "transmission": l.transmission,
        "engine_cc": l.engine_cc,
        "chassis": l.chassis,
        "location": l.location,
        "image_url": l.image_url,
        "description": l.text[:280],
        "price": l.price,
        "currency": l.currency,
        "price_basis": l.price_basis,
        "price_usd": round(fx.to_usd(l.price, l.currency, rates)),
        "landed_usd": round(landed),
        "cost_breakdown": breakdown,
        "us_value_usd": round(value),
        "us_value_range": list(band),
        "trim": trim,
        "value_notes": value_notes,
        "spread_usd": spread,
        "margin_pct": round(100 * spread / landed, 1) if landed else None,
        "eligibility": elig,
        "is_deal": spread >= cfg["min_spread_usd"] and elig["status"] in {"eligible", "soon"},
    }


def check(args: argparse.Namespace) -> int:
    """Fetch page one of every search and report what parsed, to catch broken slugs and parsers."""
    cfg = load_config()
    seen = set()
    bad = 0
    for m in load_watchlist():
        for s in m.sources:
            key = (s, m.make, m.slug(s))
            if key in seen:
                continue
            seen.add(key)
            url = ADAPTERS[s].search_urls(m.make, m.slug(s), 1)[0]
            md = fetch_markdown(url, delay=cfg["request_delay_s"], refresh=args.refresh)
            n = len(ADAPTERS[s].parse(md)) if md else -1
            bad += n <= 0
            print(f"{'OK ' if n > 0 else 'BAD'} {n:3}  {s:13} {url}")
    return 1 if bad else 0


def serve(args: argparse.Namespace) -> int:
    FEED.parent.mkdir(parents=True, exist_ok=True)
    handler = functools.partial(http.server.SimpleHTTPRequestHandler, directory=str(FEED.parent))
    host = socket.gethostname()
    print(f"Serving {FEED.parent} on port {args.port}")
    print(f"  Simulator: http://localhost:{args.port}/feed.json")
    print(f"  iPhone on this Wi-Fi: http://{host}:{args.port}/feed.json  (or use this Mac's IP)")
    http.server.ThreadingHTTPServer(("0.0.0.0", args.port), handler).serve_forever()
    return 0


def main(argv: list[str] | None = None) -> int:
    p = argparse.ArgumentParser(prog="car-arb", description=__doc__)
    sub = p.add_subparsers(dest="cmd", required=True)

    r = sub.add_parser("run", help="scrape, score and write the feed")
    r.add_argument("--sources", nargs="*", choices=list(ADAPTERS))
    r.add_argument("--models", nargs="*", help="watchlist ids to run (default: all)")
    r.add_argument("--pages", type=int, help="override pages_per_search")
    r.add_argument("--refresh", action="store_true", help="ignore today's page cache")
    r.add_argument("--offline", action="store_true", help="use only cached pages and rates")
    r.set_defaults(fn=run)

    c = sub.add_parser("check", help="fetch page one of each search and count parsed listings")
    c.add_argument("--refresh", action="store_true")
    c.set_defaults(fn=check)

    s = sub.add_parser("serve", help="serve the feed to the app over your LAN")
    s.add_argument("--port", type=int, default=8787)
    s.set_defaults(fn=serve)

    args = p.parse_args(argv)
    return args.fn(args)


if __name__ == "__main__":
    sys.exit(main())
