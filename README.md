# car-arb (working name)

A daily feed of enthusiast cars for sale abroad that could be worth more in the US once
landed. A Python pipeline scrapes listing sites with Firecrawl Local, scores each car against
a watchlist, and writes `data/public/feed.json`. A SwiftUI app reads that feed.

```
pipeline/   scrape → parse → match watchlist → landed cost, US value, 25-year check → feed.json
ios/        SwiftUI app: Deals, New, Coming of age, All, Saved
data/       scraped pages, SQLite history, the feed (gitignored)
scripts/    launchd template for the daily run
```

## Run it

```sh
cd pipeline
uv run car-arb check     # fetch page one of every search, confirm each parses
uv run car-arb run       # scrape, score, write ../data/public/feed.json
uv run car-arb serve     # serve the feed on :8787 for the app
uv run python -m unittest discover tests
```

`run` caches every page for the day under `data/raw/<date>/`, so reruns are free;
`--refresh` refetches and `--offline` uses only the cache. `--models s15 jza80` and
`--sources tcv` narrow a run.

App: `cd ios && xcodegen generate && open CarArb.xcodeproj`, then run on a simulator
(the default feed URL `http://localhost:8787/feed.json` works there). On a phone, set your
Mac's name or IP in Settings, e.g. `http://my-mac.local:8787/feed.json`, and pick your team
under Signing.

Daily at 7:00: see the install line in `scripts/com.car-arb.daily.plist`.

## How a car is scored

- **Match**: a listing joins a watchlist model by year range and chassis/trim patterns
  (`pipeline/watchlist.toml`). Full-width Japanese text is folded to ASCII first.
- **Landed cost**: price + inland + shipping + insurance + 2.5% duty + port/broker + delivery,
  from `pipeline/config.toml`. CarFromJapan prices already include shipping to a US port.
- **US value**: the trim's band from the watchlist, scaled for automatics and mileage. A car
  whose trim the card doesn't state gets the conservative base band.
- **Eligibility**: US 25-year rule from the registration month (unknown month = December).
  Cars becoming legal within 18 months show as "Coming of age".
- **Deal**: spread ≥ $3,000 and eligible now or soon.

## Sources

| Source | Origin | Price | Notes |
|---|---|---|---|
| TCV (tc-v.com) | Japan | FOB, USD | Chassis code and trim notes on the card |
| CarFromJapan | Japan | C&F to a US port, USD | Card rarely states trim |
| Nettiauto | Finland | Asking, EUR | Prices include Finnish VAT and car tax; small JDM import scene |

Craigslist is a candidate next source. Facebook Marketplace needs a login and forbids
scraping, so it's out for now.

## Known gaps

- **US values are placeholders.** Replace the bands with sold comps. Scraping Bring a Trailer
  and Cars & Bids results per model is the obvious next step.
- Trim is often missing from search cards; fetching the detail page for top candidates would
  firm up the value.
- Registration date stands in for manufacture date; confirm before buying.
- Several sites forbid scraping in their terms. Keep volumes personal and slow
  (`request_delay_s`).
