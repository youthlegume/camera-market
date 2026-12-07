import SwiftUI

/// One photo in the feed, with the camera that took it.
struct FeedItem: Identifiable, Hashable {
    let photo: Photo
    let modelId: String
    var id: String { photo.url }

    static func == (a: FeedItem, b: FeedItem) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

/// Full-screen photos taken on each camera, one per swipe, to find cameras by what they shoot.
struct FeedView: View {
    @Environment(MarketStore.self) private var market
    @State private var items: [FeedItem] = []
    @State private var path: [Route] = []
    @State private var current: String?

    private var currentItem: FeedItem? { items.first { $0.id == current } ?? items.first }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if items.isEmpty {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView(.vertical) {
                        LazyVStack(spacing: 0) {
                            ForEach(items) { item in
                                // The whole photo at its own aspect ratio, centered above the caption.
                                RemoteImage(url: item.photo.url, mode: .fit)
                                    .padding(.top, 64)       // below the status bar
                                    .padding(.bottom, 192)   // above the caption and tab bar
                                    .containerRelativeFrame([.horizontal, .vertical])
                            }
                        }
                        .scrollTargetLayout()
                    }
                    .scrollTargetBehavior(.paging)
                    .scrollPosition(id: $current)
                    .scrollIndicators(.hidden)
                    .ignoresSafeArea()
                    // Stays put while photos page behind it; only its contents change.
                    .overlay(alignment: .bottom) {
                        if let item = currentItem {
                            FeedCaption(item: item) { path.append(.model(item.modelId)) }
                                .padding(.horizontal, Theme.margin)
                                .padding(.bottom, 80) // clears the floating tab bar (inside the safe area)
                        }
                    }
                }
            }
            .background(Color(.systemBackground))
            .toolbar(.hidden, for: .navigationBar)
            .marketDestinations()
        }
        .task(id: market.market?.generated) { await load() }
    }

    /// Loads every camera's photos, then deals them out so the same camera never shows twice in a row.
    private func load() async {
        guard items.isEmpty, let ids = market.market?.models.map(\.id) else { return }
        var byModel: [String: [Photo]] = [:]
        await withTaskGroup(of: (String, [Photo]).self) { group in
            for id in ids {
                group.addTask { (id, await market.detail(id)?.photos ?? []) }
            }
            for await (id, photos) in group where !photos.isEmpty { byModel[id] = photos.shuffled() }
        }
        var out: [FeedItem] = []
        while !byModel.isEmpty {
            for id in byModel.keys.shuffled() {
                guard let photo = byModel[id]?.popLast() else { continue }
                if out.last?.modelId != id { out.append(FeedItem(photo: photo, modelId: id)) } else { byModel[id]?.append(photo) }
                if byModel[id]?.isEmpty == true { byModel[id] = nil }
            }
        }
        items = out
    }
}

private struct FeedCaption: View {
    let item: FeedItem
    let open: () -> Void
    @Environment(MarketStore.self) private var market
    @Environment(UserStore.self) private var user

    var body: some View {
        if let card = market.card(item.modelId) { caption(card) }
    }

    // A floating card like the tab bar, so the text never sits on the photo itself.
    private func caption(_ card: ModelCard) -> some View {
        HStack(spacing: 12) {
            Button(action: open) {
                HStack(spacing: 12) {
                    PhotoTile(url: card.thumb ?? card.image, radius: 14).frame(width: 44, height: 44)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Shot on \(card.name)").font(.intern(16, .semibold)).foregroundStyle(Theme.ink).lineLimit(1)
                        HStack(spacing: 6) {
                            Text(Fmt.usd(card.priceUsd)).foregroundStyle(Theme.ink).monospacedDigit()
                            Text(Fmt.pct(card.changeQuarter)).foregroundStyle(changeColor(card.changeQuarter))
                            Text("· by \(item.photo.author)").foregroundStyle(Theme.muted).lineLimit(1)
                        }
                        .font(.intern(14, .medium))
                    }
                    Spacer(minLength: 0)
                }
                // A new photo swaps the details in place with a blur instead of moving the card.
                .id(item.id)
                .transition(.blurReplace)
                .contentShape(Rectangle())
            }
            .buttonStyle(.bouncy)
            Button { withAnimation(Motion.bounce) { user.toggleWatch(card.id) } } label: {
                Image(systemName: user.isWatched(card.id) ? "bookmark.fill" : "bookmark")
                    .font(.system(size: 18, weight: .medium)).foregroundStyle(Theme.ink)
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.bounce, value: user.isWatched(card.id))
                    .id(card.id)
                    .transition(.blurReplace)
                    .frame(width: 44, height: 44)
                    .background(Color(hex: 0xEFEFEF), in: Circle())
            }
            .buttonStyle(.bouncy)
            .accessibilityLabel(user.isWatched(card.id) ? "Stop watching \(card.name)" : "Watch \(card.name)")
        }
        .padding(10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(.black.opacity(0.06)))
        .shadow(color: .black.opacity(0.12), radius: 16, y: 8)
        .animation(.easeInOut(duration: 0.28), value: item.id)
    }
}
