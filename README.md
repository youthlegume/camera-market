# Camera Market (prototype)

A stock-app view of the used camera market. Every day a job reads Japan's sold auction results
(Yahoo Auctions), works out each model's price, trend, trading volume and bidding, writes a short
recap with a Buy, Hold or Sell call, and publishes JSON. An iPhone app reads it.

```
pipeline/   Yahoo sold + live listings → clean → stats, call, forecast, recap → site/api/*.json
ios/        SwiftUI app: Market, Watchlist, Library, Search, a page per camera
site/       gitignored here; it is the gh-pages branch (history in data/, the app's JSON in api/)
.github/    the daily job that updates gh-pages
```

## Data

- **Sold prices**: Yahoo Auctions closed results, newest first, limited to the model's film or
  digital camera category. Titles are filtered to camera bodies (no lenses, backs, cases,
  manuals, catalogs, lots) and junk or for-parts listings are counted but kept out of prices.
- **Price**: median of the last four weeks. Change is against the median 90 to 118 days ago.
- **The call**: half price momentum, 30% change in bids per auction, minus 20% for rising supply,
  scored 0 to 10. Thin data pulls the score toward Hold. It is a heuristic, not a backtested model.
- **Forecast**: half the recent weekly trend carried 13 weeks, with a range from weekly noise.
- **Landed price**: Buyee fees, domestic and international shipping and a 15% US tariff,
  from `pipeline/config.toml`. Prototype estimates.
- **Photos**: product shots from Wikipedia, else the most-watched recent listing's photo.
  "Shot on" comes from Flickr's public tag feed (no key).
- **For sale**: live Yahoo listings, linked through Buyee.

Models live in `pipeline/catalog.toml`: search words, category, title include and exclude words,
lists, Wikipedia page and Flickr tag.

## Run it

```sh
cd pipeline
python3 -m market update                   # fetch new sales, live listings, photos; build api/
python3 -m market update --models contax-t2 --max-pages 10
python3 -m market build                    # rebuild api/ from stored data only
cd ../site && python3 -m http.server 8000  # serve for the simulator
```

Yahoo pages take about 30 seconds each, so a full update with the default three pages per model
takes ten to fifteen minutes on six threads.

## App

```sh
cd ios && xcodegen generate && open CameraMarket.xcodeproj
```

The app reads `https://youthlegume.github.io/camera-market/api` by default. Change it under the
gear on Market, for example to `http://127.0.0.1:8000/api` in the simulator, or launch with
`-baseURL <url>`.

With a free Apple ID: pick your Personal Team under Signing, plug in the phone, Run. iOS expires
free-team apps after 7 days, so run it again from Xcode each week. Watchlist and Library live on
the phone and survive reinstalls from Xcode.
