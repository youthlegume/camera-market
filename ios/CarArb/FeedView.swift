import SwiftUI

enum FeedFilter: String, CaseIterable, Identifiable {
    case deals = "Deals"
    case new = "New"
    case soon = "Coming of age"
    case all = "All"
    case saved = "Saved"
    var id: Self { self }
}

struct FeedView: View {
    @Environment(FeedStore.self) private var store
    @AppStorage("filter") private var filter: FeedFilter = .deals
    @State private var modelFilter: String?
    @State private var search = ""
    @State private var showSettings = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Show", selection: $filter) {
                        ForEach(FeedFilter.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                    .listRowBackground(Color.clear)
                } footer: {
                    if let summary { Text(summary) }
                }

                if let error = store.error {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .font(.callout)
                        .foregroundStyle(.orange)
                }

                ForEach(visible) { listing in
                    NavigationLink(value: listing) {
                        ListingRow(listing: listing, saved: store.saved.contains(listing.id))
                    }
                    .swipeActions(edge: .trailing) {
                        Button("Hide", systemImage: "eye.slash", role: .destructive) { store.hide(listing) }
                    }
                    .swipeActions(edge: .leading) {
                        Button(store.saved.contains(listing.id) ? "Unsave" : "Save", systemImage: "star") {
                            store.toggleSaved(listing)
                        }
                        .tint(.yellow)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .overlay { emptyState }
            .navigationTitle(modelFilter.flatMap { id in store.feed?.models.first { $0.id == id }?.name } ?? "Today")
            .navigationDestination(for: Listing.self) { ListingDetailView(listing: $0) }
            .searchable(text: $search, prompt: "Model, chassis, location")
            .refreshable { await store.refresh() }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { modelMenu }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Settings", systemImage: "gearshape") { showSettings = true }
                }
            }
            .sheet(isPresented: $showSettings) { SettingsView() }
        }
    }

    private var visible: [Listing] {
        guard let feed = store.feed else { return [] }
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        return feed.listings.filter { l in
            if filter != .saved && store.hidden.contains(l.id) { return false }
            if let modelFilter, l.modelId != modelFilter { return false }
            if !q.isEmpty {
                let hay = [l.displayName, l.title, l.chassis ?? "", l.location ?? "", l.sourceName].joined(separator: " ").lowercased()
                if !hay.contains(q) { return false }
            }
            switch filter {
            case .deals: return l.isDeal
            case .new: return l.isNew
            case .soon: return l.eligibility.status == "soon"
            case .all: return true
            case .saved: return store.saved.contains(l.id)
            }
        }
    }

    private var summary: String? {
        guard let feed = store.feed else { return nil }
        let new = feed.listings.filter(\.isNew).count
        let deals = feed.listings.filter(\.isDeal).count
        let when = feed.generatedDate?.formatted(.relative(presentation: .named)) ?? feed.generatedAt
        return "\(deals) deals, \(new) new, \(feed.listings.count) cars watched. Updated \(when)."
    }

    private var modelMenu: some View {
        Menu {
            Button("All models") { modelFilter = nil }
            Divider()
            ForEach(store.feed?.models ?? []) { m in
                Button {
                    modelFilter = m.id
                } label: {
                    if modelFilter == m.id { Label(m.name, systemImage: "checkmark") } else { Text(m.name) }
                }
            }
        } label: {
            Label("Models", systemImage: modelFilter == nil ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
        }
    }

    @ViewBuilder private var emptyState: some View {
        if store.feed == nil && store.isLoading {
            ProgressView("Loading today's cars")
        } else if store.feed == nil {
            ContentUnavailableView("No feed yet", systemImage: "car.side",
                                   description: Text("Run `car-arb run` then `car-arb serve` on your Mac, and check the feed URL in Settings."))
        } else if visible.isEmpty {
            ContentUnavailableView(emptyTitle, systemImage: "car.side", description: Text("Try another filter or model."))
        }
    }

    private var emptyTitle: String {
        switch filter {
        case .deals: "No deals right now"
        case .new: "Nothing new today"
        case .soon: "Nothing coming of age"
        case .saved: "No saved cars"
        case .all: "No cars"
        }
    }
}
