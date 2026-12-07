import SafariServices
import SwiftUI

struct ModelView: View {
    let id: String
    @Environment(MarketStore.self) private var market
    @Environment(UserStore.self) private var user
    @State private var detail: ModelDetail?
    @State private var failed = false
    @State private var addingHolding = false
    @State private var web: URL?

    var body: some View {
        ScrollView {
            if let d = detail {
                content(d)
            } else if failed {
                ContentUnavailableView("No data yet", systemImage: "camera",
                                       description: Text("This camera hasn't sold enough in Japan to chart."))
                    .padding(.top, 120)
            } else {
                ProgressView().padding(.top, 200)
            }
        }
        .scrollIndicators(.hidden)
        .background(.white)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { user.toggleWatch(id) } label: {
                    Image(systemName: user.isWatched(id) ? "bookmark.fill" : "bookmark").foregroundStyle(Theme.ink)
                        .contentTransition(.symbolEffect(.replace))
                        .symbolEffect(.bounce, value: user.isWatched(id))
                }
            }
        }
        .task {
            detail = await market.detail(id)
            failed = detail == nil
        }
        .sheet(isPresented: $addingHolding) {
            if let d = detail { AddHoldingSheet(modelId: id, name: d.model.name, suggested: d.stats.priceUsd) }
        }
        .sheet(item: $web) { url in SafariView(url: url).ignoresSafeArea() }
    }

    @ViewBuilder private func content(_ d: ModelDetail) -> some View {
        let s = d.stats
        VStack(alignment: .leading, spacing: 0) {
            hero(d).reveal()
            signal(d).padding(.top, 20).reveal(1)
            actions.padding(.top, 20).reveal(2)
            recap(d).padding(.top, 40)
            calls(d).padding(.top, 32)
            PriceChart(weeks: d.weekly, forecast: s.forecast).padding(.top, 48)
            numbers(s).padding(.top, 32)
            if !d.live.isEmpty { live(d).padding(.top, 48) }
            if !d.photos.isEmpty { shotOn(d).padding(.top, 48) }
            if let so = d.social, so.videosMonth > 0 { tiktok(so).padding(.top, 48) }
            foundIn(d).padding(.top, 48)
            if !d.similar.isEmpty { similar(d).padding(.top, 48) }
            footer(d).padding(.top, 48).padding(.bottom, 140)
        }
    }

    // Photo card: name and price on the card, the change as a sticker.
    private func hero(_ d: ModelDetail) -> some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 40, style: .continuous).fill(Theme.surface)
            RemoteImage(url: d.image.image ?? d.image.thumb, mode: .fill)
            Scrim(edge: .top, length: 0.42)
            VStack(alignment: .leading, spacing: 2) {
                Text(d.model.name).font(.body).foregroundStyle(Theme.ink)
                Text(Fmt.usd(d.stats.priceUsd)).font(.display).tracking(-1.3).foregroundStyle(Theme.ink)
                    .monospacedDigit()
            }
            .padding(24)
            HStack {
                Spacer()
                if let ch = d.stats.changeQuarter {
                    Sticker(text: Fmt.pct(ch), fill: changeColor(ch), ink: .white, angle: 5)
                }
            }
            .padding(24)
        }
        .frame(height: 420)
        .clipShape(RoundedRectangle(cornerRadius: 40, style: .continuous))
        .padding(.horizontal, Theme.margin)
    }

    private func signal(_ d: ModelDetail) -> some View {
        HStack(spacing: 16) {
            CallSticker(call: d.stats.call)
            Text(driverLine(d.stats)).font(.body).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, Theme.margin)
    }

    private func driverLine(_ s: Stats) -> String {
        let up = s.drivers.momentum > 0.15, down = s.drivers.momentum < -0.15
        let busier = s.drivers.demand > 0.15, quieter = s.drivers.demand < -0.15
        let more = s.drivers.supply > 0.15
        switch (up, down, busier, quieter, more) {
        case (true, _, true, _, false): return "Prices and bids are rising faster than new supply."
        case (true, _, _, _, true): return "Prices are rising, but more sellers are listing."
        case (true, _, _, _, _): return "Prices are rising on steady demand."
        case (_, true, _, _, true): return "Prices are slipping as supply grows."
        case (_, true, _, true, _): return "Prices and bidding are both cooling."
        case (_, true, _, _, _): return "Prices are drifting lower."
        case (_, _, true, _, _): return "Prices are flat, but auctions are busier."
        default: return "A steady market with no strong push either way."
        }
    }

    private var actions: some View {
        HStack(spacing: 12) {
            Button { user.toggleWatch(id) } label: {
                Label(user.isWatched(id) ? "Watching" : "Watch", systemImage: user.isWatched(id) ? "bookmark.fill" : "bookmark")
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.bounce, value: user.isWatched(id))
                    .font(.intern(17, .semibold)).foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity).frame(height: 56)
                    .background(Theme.surface, in: Capsule())
                    .contentShape(Capsule())
            }
            Button { addingHolding = true } label: {
                Label(user.owns(id) ? "Add another" : "I own one", systemImage: "plus")
                    .font(.intern(17, .semibold)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).frame(height: 56)
                    .background(Theme.blue, in: Capsule())
                    .contentShape(Capsule())
            }
        }
        .buttonStyle(.bouncy)
        .padding(.horizontal, Theme.margin)
    }

    private func recap(_ d: ModelDetail) -> some View {
        VStack(spacing: 16) {
            Text(d.recap.headline)
                .font(.title).tracking(-0.8).foregroundStyle(Theme.ink)
                .multilineTextAlignment(.center)
            Text(d.recap.body)
                .font(.intern(20)).foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center).lineSpacing(4)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, Theme.margin)
    }

    private func calls(_ d: ModelDetail) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Our call").font(.body).foregroundStyle(d.stats.call == "Sell" ? .white : Theme.ink)
                Text(d.stats.call).font(.title).foregroundStyle(d.stats.call == "Sell" ? .white : Theme.ink)
                Text("\(d.stats.score.formatted(.number.precision(.fractionLength(1)))) of 10 · \(d.stats.confidence.lowercased()) confidence")
                    .font(.caption).foregroundStyle(d.stats.call == "Sell" ? .white.opacity(0.8) : Theme.ink.opacity(0.6))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .background(callColor(d.stats.call), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .rotationEffect(.degrees(-2))
            VStack(alignment: .leading, spacing: 8) {
                Text("By \(d.stats.forecast.label)").font(.body).foregroundStyle(Theme.muted)
                Text(Fmt.usd(d.stats.forecast.usd)).font(.title).foregroundStyle(Theme.blue).monospacedDigit()
                Text("\(Fmt.usd(d.stats.forecast.lowUsd)) to \(Fmt.usd(d.stats.forecast.highUsd))")
                    .font(.caption).foregroundStyle(Theme.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        }
        .padding(.horizontal, Theme.margin)
    }

    private func numbers(_ s: Stats) -> some View {
        HStack(alignment: .top, spacing: 16) {
            stat(s.salesWeek.formatted(.number.precision(.fractionLength(0))), "Sold a week")
            stat(s.bids.map { $0.formatted(.number.precision(.fractionLength(0))) } ?? "–", "Bids per sale")
            stat(Fmt.pct(s.cleanShare, sign: false), "Clean condition")
        }
        .padding(.horizontal, Theme.margin)
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.heading).foregroundStyle(Theme.ink).monospacedDigit()
            Text(label).font(.body).foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func live(_ d: ModelDetail) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionTitle(text: "For sale in Japan", trailing: "Price in Japan")
            VStack(spacing: 20) {
                ForEach(d.live.prefix(6)) { l in
                    Button { web = URL(string: l.url) } label: { ListingRow(listing: l) }.buttonStyle(.bouncy)
                }
            }
            .padding(.horizontal, Theme.margin)
        }
    }

    private func shotOn(_ d: ModelDetail) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionTitle(text: "Shot on a \(shortName(d.model.name))", trailing: "Flickr")
            ScrollView(.horizontal) {
                HStack(spacing: 12) {
                    ForEach(d.photos) { p in
                        Button { web = p.link.flatMap(URL.init(string:)) } label: {
                            RemoteImage(url: p.url, mode: .fill)
                                .frame(width: 168, height: 216)
                                .background(Theme.surface)
                                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                                .overlay(alignment: .bottomLeading) {
                                    Text(p.author).font(.caption).foregroundStyle(Theme.ink).lineLimit(1)
                                        .padding(.horizontal, 11).padding(.vertical, 7)
                                        .background(.white.opacity(0.88), in: Capsule())
                                        .padding(12)
                                }
                        }
                        .buttonStyle(.bouncy)
                    }
                }
                .padding(.horizontal, Theme.margin)
            }
            .scrollIndicators(.hidden)
        }
    }

    // What people are posting about it: one line of numbers, then the most watched recent videos.
    private func tiktok(_ so: Social) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionTitle(text: "On TikTok", trailing: "Last 30 days")
            HStack(alignment: .top, spacing: 16) {
                stat("\(so.buzz)", "Buzz of 100")
                stat(Fmt.count(so.viewsMonth), "Views")
                stat("\(so.videosMonth)", so.videosMonth == 1 ? "New video" : "New videos")
            }
            .padding(.horizontal, Theme.margin)
            ScrollView(.horizontal) {
                HStack(spacing: 12) {
                    ForEach(so.top) { v in
                        Button { web = v.url.flatMap(URL.init(string:)) } label: {
                            RemoteImage(url: v.thumb, mode: .fill)
                                .frame(width: 140, height: 220)
                                .background(Theme.surface)
                                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                                .overlay(alignment: .bottomLeading) {
                                    HStack(spacing: 4) {
                                        Image(systemName: "play.fill").font(.system(size: 10))
                                        Text(Fmt.count(v.views)).monospacedDigit()
                                    }
                                    .font(.caption).foregroundStyle(Theme.ink)
                                    .padding(.horizontal, 11).padding(.vertical, 7)
                                    .background(.white.opacity(0.88), in: Capsule())
                                    .padding(12)
                                }
                        }
                        .buttonStyle(.bouncy)
                        .accessibilityLabel("TikTok by \(v.author ?? "unknown"), \(Fmt.count(v.views)) views")
                    }
                }
                .padding(.horizontal, Theme.margin)
            }
            .scrollIndicators(.hidden)
        }
    }

    private func foundIn(_ d: ModelDetail) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionTitle(text: "Found in")
            FlowLayout(spacing: 8) {
                ForEach(d.model.lists, id: \.self) { name in
                    NavigationLink(value: Route.list(name)) {
                        ChipButton(text: name, count: market.market?.lists.first { $0.name == name }?.count)
                    }
                    .buttonStyle(.bouncy)
                }
            }
            .padding(.horizontal, Theme.margin)
        }
    }

    private func similar(_ d: ModelDetail) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionTitle(text: "Similar cameras")
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(d.similar) { c in
                        NavigationLink(value: Route.model(c.id)) { ModelTile(card: c) }.buttonStyle(.bouncy)
                    }
                }
                .padding(.horizontal, Theme.margin)
            }
            .scrollIndicators(.hidden)
        }
    }

    private func footer(_ d: ModelDetail) -> some View {
        Text("Prices are Japan auction results from Yahoo Auctions over the last four weeks, converted at today's rate. Listings show the price in Japan; delivered adds proxy fees, shipping and a 15% US tariff. Auction prices are the current bid, not the final price. The call and forecast are a prototype model from price, bidding and supply. They are not advice.")
            .font(.caption).foregroundStyle(Theme.muted)
            .padding(.horizontal, Theme.margin)
    }
}

func shortName(_ name: String) -> String {
    let parts = name.split(separator: " ", maxSplits: 1)
    return parts.count == 2 ? String(parts[1]) : name
}

struct ListingRow: View {
    let listing: LiveListing

    private var isAuction: Bool { listing.kind == "Auction" }

    /// Auctions: how live the bidding is. Buy now: just the condition.
    private var detail: String {
        guard isAuction else { return listing.grade }
        let bids = listing.bids ?? 0
        let ends = Fmt.ends(listing.ends)
        return [listing.grade, bids == 1 ? "1 bid" : "\(bids) bids", ends.isEmpty ? nil : ends.lowercased()]
            .compactMap { $0 }.joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: 16) {
            RemoteImage(url: listing.image, mode: .fill)
                .frame(width: 72, height: 72)
                .background(Theme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(listing.title).font(.body).foregroundStyle(Theme.ink).lineLimit(1)
                Text(detail).font(.body).foregroundStyle(Theme.muted).lineLimit(1)
                delivered.font(.intern(15, .semibold)).lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(Fmt.usd(listing.priceUsd)).font(.intern(17, .semibold)).foregroundStyle(Theme.ink).monospacedDigit()
                Text(isAuction ? "Current bid" : "Buy now").font(.intern(13)).foregroundStyle(Theme.muted)
            }
        }
        .contentShape(Rectangle())
    }

    /// Buy now prices are final, so they get a comparison to the market. A live bid only gets its all-in cost.
    private var delivered: Text {
        let cost = Text("\(Fmt.usd(listing.landedUsd)) delivered").foregroundStyle(Theme.muted)
        guard !isAuction, let vs = listing.vsMarket else { return cost }
        return Text("\(Fmt.pct(vs)) vs market").foregroundStyle(vs <= 0 ? Theme.blue : Theme.muted)
            + Text(" · ").foregroundStyle(Theme.muted) + cost
    }
}

struct ModelTile: View {
    let card: ModelCard

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PhotoTile(url: card.image ?? card.thumb, radius: 28).frame(width: 168, height: 168)
            VStack(alignment: .leading, spacing: 2) {
                Text(card.name).font(.body).foregroundStyle(Theme.ink).lineLimit(1)
                HStack(spacing: 6) {
                    Text(Fmt.usd(card.priceUsd)).foregroundStyle(Theme.muted)
                    Text(Fmt.pct(card.changeQuarter)).font(.intern(15, .semibold)).foregroundStyle(changeColor(card.changeQuarter))
                }
                .font(.body)
            }
            .padding(.horizontal, 4)
        }
        .frame(width: 168)
    }
}

struct SafariView: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController { SFSafariViewController(url: url) }
    func updateUIViewController(_ vc: SFSafariViewController, context: Context) {}
}

extension URL: @retroactive Identifiable {
    public var id: String { absoluteString }
}

/// Chips that wrap onto new lines.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x + size.width > width, x > 0 { x = 0; y += row + spacing; row = 0 }
            x += size.width + spacing
            row = max(row, size.height)
        }
        return CGSize(width: width.isFinite ? width : x, height: y + row)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, row: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX { x = bounds.minX; y += row + spacing; row = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            row = max(row, size.height)
        }
    }
}
