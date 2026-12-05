import SwiftUI

struct WatchlistView: View {
    @Environment(MarketStore.self) private var market
    @Environment(UserStore.self) private var user

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ScreenHeader(title: "Watchlist", subtitle: user.watchlist.isEmpty ? nil : "\(user.watchlist.count) cameras").padding(.top, 8)
                    if user.watchlist.isEmpty {
                        EmptyNote(text: "Tap Watch on any camera to follow its price and call here.")
                    } else {
                        LazyVStack(spacing: 20) {
                            ForEach(user.watchlist, id: \.self) { id in
                                if let c = market.card(id) {
                                    NavigationLink(value: Route.model(id)) { ModelRow(card: c, showCall: true) }
                                        .buttonStyle(.bouncy)
                                        .reveal(user.watchlist.firstIndex(of: id) ?? 0)
                                        .contextMenu { Button("Remove", role: .destructive) { user.toggleWatch(id) } }
                                }
                            }
                        }
                        .padding(.horizontal, Theme.margin).padding(.top, 32)
                    }
                }
                .padding(.bottom, 140)
            }
            .scrollIndicators(.hidden)
            .refreshable { await market.refresh() }
            .marketDestinations()
        }
    }
}

struct LibraryView: View {
    @Environment(MarketStore.self) private var market
    @Environment(UserStore.self) private var user
    @State private var editing: Holding?

    private var value: Double { user.holdings.reduce(0) { $0 + (market.card($1.modelId)?.priceUsd ?? $1.paidUsd) } }
    private var paid: Double { user.holdings.reduce(0) { $0 + $1.paidUsd } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Library").font(.body).foregroundStyle(Theme.muted)
                        Text(Fmt.usd(value)).font(.display).tracking(-1.3).foregroundStyle(Theme.ink).monospacedDigit()
                        if !user.holdings.isEmpty {
                            let gain = value - paid
                            Text("\(gain >= 0 ? "+" : "−")\(Fmt.usd(abs(gain))) (\(Fmt.pct(paid > 0 ? gain / paid : nil))) since you bought")
                                .font(.intern(15, .semibold)).foregroundStyle(changeColor(gain))
                        }
                    }
                    .padding(.horizontal, Theme.margin).padding(.top, 8)
                    if user.holdings.isEmpty {
                        EmptyNote(text: "Tap I own one on any camera to track what your collection is worth.")
                    } else {
                        LazyVStack(spacing: 20) {
                            ForEach(user.holdings) { h in
                                if let c = market.card(h.modelId) {
                                    NavigationLink(value: Route.model(h.modelId)) { HoldingRow(holding: h, card: c) }
                                        .buttonStyle(.bouncy)
                                        .reveal(user.holdings.firstIndex { $0.id == h.id } ?? 0)
                                        .contextMenu {
                                            Button("Edit") { editing = h }
                                            Button("Remove", role: .destructive) { user.holdings.removeAll { $0.id == h.id } }
                                        }
                                }
                            }
                        }
                        .padding(.horizontal, Theme.margin).padding(.top, 32)
                    }
                }
                .padding(.bottom, 140)
            }
            .scrollIndicators(.hidden)
            .refreshable { await market.refresh() }
            .marketDestinations()
            .sheet(item: $editing) { h in AddHoldingSheet(modelId: h.modelId, name: market.card(h.modelId)?.name ?? "", suggested: h.paidUsd, existing: h) }
        }
    }
}

struct HoldingRow: View {
    let holding: Holding
    let card: ModelCard

    var body: some View {
        let gain = card.priceUsd - holding.paidUsd
        HStack(spacing: 16) {
            PhotoTile(url: card.thumb ?? card.image, radius: 18).frame(width: 56, height: 56)
            VStack(alignment: .leading, spacing: 2) {
                Text(card.name).font(.intern(17, .semibold)).foregroundStyle(Theme.ink).lineLimit(1)
                Text("Paid \(Fmt.usd(holding.paidUsd)) · \(holding.grade)").font(.body).foregroundStyle(Theme.muted).lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(Fmt.usd(card.priceUsd)).font(.intern(17, .semibold)).foregroundStyle(Theme.ink).monospacedDigit()
                Text("\(gain >= 0 ? "+" : "−")\(Fmt.usd(abs(gain)))").font(.intern(15, .medium)).foregroundStyle(changeColor(gain)).monospacedDigit()
            }
        }
        .contentShape(Rectangle())
    }
}

struct EmptyNote: View {
    let text: String
    var body: some View {
        Text(text).font(.bodyLarge).foregroundStyle(Theme.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(24)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .padding(.horizontal, Theme.margin).padding(.top, 32)
    }
}

struct AddHoldingSheet: View {
    let modelId: String
    let name: String
    let suggested: Double
    var existing: Holding? = nil
    @Environment(UserStore.self) private var user
    @Environment(\.dismiss) private var dismiss
    @State private var paid = ""
    @State private var grade = "Excellent"
    @State private var acquired = Date()

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 32) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(existing == nil ? "Add to library" : "Edit").font(.body).foregroundStyle(Theme.muted)
                    Text(name).font(.title).foregroundStyle(Theme.ink)
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("What you paid").font(.body).foregroundStyle(Theme.muted)
                    HStack(spacing: 4) {
                        Text("$").font(.display).foregroundStyle(Theme.muted)
                        TextField(String(Int(suggested)), text: $paid).font(.display).keyboardType(.decimalPad).foregroundStyle(Theme.ink)
                    }
                }
                VStack(alignment: .leading, spacing: 12) {
                    Text("Condition").font(.body).foregroundStyle(Theme.muted)
                    HStack(spacing: 8) {
                        ForEach(["Mint", "Excellent", "Good", "Fair"], id: \.self) { g in
                            Button { grade = g } label: { ChipButton(text: g, selected: grade == g) }.buttonStyle(.bouncy)
                        }
                    }
                }
                DatePicker("Bought", selection: $acquired, displayedComponents: .date).font(.bodyLarge)
                Spacer()
                Button {
                    let value = Double(paid.replacingOccurrences(of: ",", with: "")) ?? suggested
                    if var h = existing {
                        h.paidUsd = value; h.grade = grade; h.acquired = acquired
                        if let i = user.holdings.firstIndex(where: { $0.id == h.id }) { user.holdings[i] = h }
                    } else {
                        user.holdings.insert(Holding(modelId: modelId, paidUsd: value, grade: grade, acquired: acquired), at: 0)
                    }
                    dismiss()
                } label: {
                    Text("Save").font(.intern(17, .semibold)).foregroundStyle(.white)
                        .frame(maxWidth: .infinity).frame(height: 56).background(Theme.ink, in: Capsule())
                }
                .buttonStyle(.bouncy)
            }
            .padding(Theme.margin)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Cancel") { dismiss() }.foregroundStyle(Theme.muted) } }
            .onAppear {
                if let e = existing { paid = String(Int(e.paidUsd)); grade = e.grade; acquired = e.acquired }
            }
        }
        .presentationDetents([.large])
    }
}

struct SearchView: View {
    @Environment(MarketStore.self) private var market
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @FocusState private var focused: Bool

    private var results: [ModelCard] {
        let all = (market.market?.models ?? []).sorted { $0.name < $1.name }
        guard !query.isEmpty else { return all }
        let q = query.lowercased().replacingOccurrences(of: " ", with: "")
        return all.filter {
            ($0.name + $0.type + $0.lists.joined()).lowercased().replacingOccurrences(of: " ", with: "").contains(q)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 12) {
                        Image(systemName: "magnifyingglass").foregroundStyle(Theme.muted)
                        TextField("Search cameras", text: $query).font(.bodyLarge).focused($focused).submitLabel(.search)
                    }
                    .padding(.horizontal, 20).frame(height: 56)
                    .background(Theme.surface, in: Capsule())
                    .padding(.horizontal, Theme.margin).padding(.top, 8)
                    LazyVStack(spacing: 20) {
                        ForEach(results) { c in NavigationLink(value: Route.model(c.id)) { ModelRow(card: c) }.buttonStyle(.bouncy) }
                    }
                    .padding(.horizontal, Theme.margin).padding(.top, 24)
                }
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .marketDestinations()
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() }.foregroundStyle(Theme.ink) } }
            .onAppear { focused = true }
        }
    }
}

struct SettingsView: View {
    @Environment(MarketStore.self) private var market
    @Environment(\.dismiss) private var dismiss
    @State private var url = ""

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 24) {
                Text("Data source").font(.title).foregroundStyle(Theme.ink)
                Text("The folder that holds market.json. The default is the daily build on GitHub Pages. For a pipeline on your Mac, use http://your-mac.local:8000/api.")
                    .font(.body).foregroundStyle(Theme.muted)
                TextField(MarketStore.defaultBase, text: $url)
                    .font(.body).textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                    .padding(.horizontal, 20).frame(height: 56).background(Theme.surface, in: Capsule())
                HStack(spacing: 12) {
                    Button("Use default") { url = MarketStore.defaultBase }
                        .font(.intern(17, .semibold)).foregroundStyle(Theme.ink)
                        .frame(maxWidth: .infinity).frame(height: 56).background(Theme.surface, in: Capsule())
                    Button("Save and reload") {
                        market.baseURL = url.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                        Task { await market.refresh(); dismiss() }
                    }
                    .font(.intern(17, .semibold)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).frame(height: 56).background(Theme.ink, in: Capsule())
                }
                .buttonStyle(.bouncy)
                if let m = market.market {
                    Text("\(m.models.count) cameras · ¥\(Int(m.jpyPerUsd)) per dollar · built \(Fmt.ago(m.generated))\n\n\(m.note)")
                        .font(.caption).foregroundStyle(Theme.muted)
                }
                Spacer()
            }
            .padding(Theme.margin)
            .onAppear { url = market.baseURL }
        }
    }
}
