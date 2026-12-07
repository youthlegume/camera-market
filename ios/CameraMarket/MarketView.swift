import SwiftUI

enum Route: Hashable {
    case model(String)
    case list(String)
}

extension View {
    func marketDestinations() -> some View {
        navigationDestination(for: Route.self) { r in
            switch r {
            case .model(let id): ModelView(id: id)
            case .list(let name): ListView(name: name)
            }
        }
    }
}

struct ScreenHeader: View {
    let title: String
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.title).tracking(-0.8).foregroundStyle(Theme.ink)
            if let subtitle { Text(subtitle).font(.body).foregroundStyle(Theme.muted) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Theme.margin)
    }
}

struct ModelRow: View {
    let card: ModelCard
    var showCall = false
    var note: String? = nil

    var body: some View {
        HStack(spacing: 14) {
            PhotoTile(url: card.thumb ?? card.image, radius: 18).frame(width: 56, height: 56)
            VStack(alignment: .leading, spacing: 2) {
                Text(card.name).font(.intern(17, .semibold)).foregroundStyle(Theme.ink).lineLimit(2).minimumScaleFactor(0.85)
                Text(note ?? (showCall ? card.call : card.type)).font(.body).foregroundStyle(Theme.muted).lineLimit(1)
            }
            .layoutPriority(1)
            Spacer(minLength: 4)
            Sparkline(values: card.spark, color: changeColor(card.changeQuarter)).frame(width: 40, height: 24)
            VStack(alignment: .trailing, spacing: 2) {
                Text(Fmt.usd(card.priceUsd)).font(.intern(17, .semibold)).foregroundStyle(Theme.ink).monospacedDigit()
                Text(Fmt.pct(card.changeQuarter)).font(.intern(15, .medium)).foregroundStyle(changeColor(card.changeQuarter)).monospacedDigit()
            }
            .frame(width: 76, alignment: .trailing)
        }
        .contentShape(Rectangle())
    }
}

struct MarketView: View {
    @Environment(MarketStore.self) private var market
    @State private var filter: Filter = .rising
    @State private var settings = false
    @State private var path: [Route] = []

    enum Filter: String, CaseIterable, Identifiable {
        case rising = "Rising", trending = "Trending", falling = "Falling", buy = "Buy calls", traded = "Most traded", all = "All"
        var id: String { rawValue }
    }

    private var rows: [ModelCard] {
        let all = market.market?.models ?? []
        switch filter {
        case .rising: return all.filter { ($0.changeQuarter ?? 0) > 0 }.sorted { ($0.changeQuarter ?? 0) > ($1.changeQuarter ?? 0) }
        case .trending: return all.filter { ($0.buzz ?? 0) > 0 }.sorted { ($0.buzz ?? 0) > ($1.buzz ?? 0) }
        case .falling: return all.filter { ($0.changeQuarter ?? 0) < 0 }.sorted { ($0.changeQuarter ?? 0) < ($1.changeQuarter ?? 0) }
        case .buy: return all.filter { $0.call == "Buy" }.sorted { $0.score > $1.score }
        case .traded: return all.sorted { $0.salesWeek > $1.salesWeek }
        case .all: return all.sorted { $0.name < $1.name }
        }
    }

    private var hasBuzz: Bool { market.market?.models.contains { ($0.buzz ?? 0) > 0 } ?? false }

    private func buzzNote(_ c: ModelCard) -> String {
        guard let w = c.buzzChangeWeek, w != 0 else { return "Buzz \(c.buzz ?? 0)" }
        return "Buzz \(c.buzz ?? 0), \(w > 0 ? "up" : "down") \(abs(w)) this week"
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    // No page header: the tab bar says where you are. Settings sits alone in the corner.
                    HStack {
                        Spacer()
                        Button { settings = true } label: {
                            Image(systemName: "gearshape").font(.system(size: 20)).foregroundStyle(Theme.muted)
                                .frame(width: 44, height: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(.bouncy)
                        .accessibilityLabel("Settings")
                    }
                    .padding(.leading, Theme.margin).padding(.trailing, Theme.margin - 12)
                    if let e = market.error { Text(e).font(.body).foregroundStyle(Theme.red).padding(.horizontal, Theme.margin).padding(.top, 8) }
                    if let pick = market.market?.models.filter({ $0.call == "Buy" }).max(by: { $0.score < $1.score }) {
                        NavigationLink(value: Route.model(pick.id)) { TopPick(card: pick) }
                            .buttonStyle(BouncyButtonStyle(scale: 0.97))
                            .reveal()
                            .padding(.top, 24)
                    }
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            // Trending appears once the data carries TikTok buzz.
                            ForEach(Filter.allCases.filter { $0 != .trending || hasBuzz }) { f in
                                Button { filter = f } label: { ChipButton(text: f.rawValue, selected: f == filter) }
                                    .buttonStyle(.bouncy)
                            }
                        }
                        .padding(.horizontal, Theme.margin)
                        .animation(Motion.bounce, value: filter)
                    }
                    .scrollIndicators(.hidden)
                    .scrollClipDisabled() // chips can bounce past the row edge without being cut off
                    .padding(.top, 32)
                    LazyVStack(spacing: 20) {
                        ForEach(Array(rows.enumerated()), id: \.element.id) { i, c in
                            NavigationLink(value: Route.model(c.id)) { ModelRow(card: c, showCall: filter != .buy, note: filter == .trending ? buzzNote(c) : nil) }.buttonStyle(.bouncy)
                                .reveal(i + 1)
                        }
                    }
                    // A new list per filter: the rows bounce in fresh instead of the old ones sliding around.
                    .id(filter)
                    .padding(.horizontal, Theme.margin)
                    .padding(.top, 24)
                    if let lists = market.market?.lists, !lists.isEmpty {
                        SectionTitle(text: "Browse lists").padding(.top, 48)
                        FlowLayout(spacing: 8) {
                            ForEach(lists) { l in
                                NavigationLink(value: Route.list(l.name)) { ChipButton(text: l.name, count: l.count) }.buttonStyle(.bouncy)
                            }
                        }
                        .padding(.horizontal, Theme.margin).padding(.top, 16)
                    }
                }
                .padding(.bottom, 140)
            }
            .scrollIndicators(.hidden)
            .refreshable { await market.refresh() }
            .marketDestinations()
            .sheet(isPresented: $settings) { SettingsView() }
            .onAppear {
                // Debug hooks for screenshots: launch with -openModel <id> or -filter <name>.
                if let f = UserDefaults.standard.string(forKey: "filter").flatMap(Filter.init(rawValue:)) { filter = f }
                if path.isEmpty, let id = UserDefaults.standard.string(forKey: "openModel") { path = [.model(id)] }
            }
        }
    }
}

/// The single strongest Buy call, as a big card at the top of Market.
struct TopPick: View {
    let card: ModelCard

    var body: some View {
        // Renders sit on the same grey as the card, so the camera gets its own band between the text, no fade needed.
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Top call this week").font(.body).foregroundStyle(Theme.muted)
                    Text(card.name).font(.heading).foregroundStyle(Theme.ink)
                }
                Spacer()
                CallSticker(call: card.call, angle: 6)
            }
            RemoteImage(url: card.image ?? card.thumb, mode: .fit)
                .frame(height: 200)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
            HStack(alignment: .lastTextBaseline) {
                Text(Fmt.usd(card.priceUsd)).font(.title).foregroundStyle(Theme.ink).monospacedDigit()
                Spacer()
                Text(Fmt.pct(card.changeQuarter)).font(.intern(17, .semibold)).foregroundStyle(changeColor(card.changeQuarter))
            }
        }
        .padding(24)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 40, style: .continuous))
        .padding(.horizontal, Theme.margin)
    }
}

struct ListView: View {
    let name: String
    @Environment(MarketStore.self) private var market

    var body: some View {
        let cards = (market.market?.models ?? []).filter { $0.lists.contains(name) }.sorted { ($0.changeQuarter ?? 0) > ($1.changeQuarter ?? 0) }
        let rising = cards.filter { ($0.changeQuarter ?? 0) > 0 }.count
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ScreenHeader(title: name, subtitle: "\(cards.count) cameras, \(rising) rising over 3 months")
                LazyVStack(spacing: 20) {
                    ForEach(Array(cards.enumerated()), id: \.element.id) { i, c in
                        NavigationLink(value: Route.model(c.id)) { ModelRow(card: c, showCall: true) }.buttonStyle(.bouncy).reveal(i)
                    }
                }
                .padding(.horizontal, Theme.margin).padding(.top, 32)
            }
            .padding(.bottom, 140)
        }
        .scrollIndicators(.hidden)
        .background(.white)
    }
}
