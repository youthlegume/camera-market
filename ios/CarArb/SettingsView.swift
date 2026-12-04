import SwiftUI

struct SettingsView: View {
    @Environment(FeedStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var url = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Feed URL", text: $url)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("Feed")
                } footer: {
                    Text("On a phone, use your Mac's name or IP instead of localhost, e.g. http://my-mac.local:8787/feed.json")
                }

                if let feed = store.feed {
                    Section("Watchlist") {
                        ForEach(feed.models) { m in
                            LabeledContent(m.name, value: "\(m.matchedToday)")
                        }
                    }
                    Section("Exchange rates (per USD)") {
                        ForEach(feed.fx.sorted(by: { $0.key < $1.key }), id: \.key) { k, v in
                            LabeledContent(k, value: v.formatted(.number.precision(.fractionLength(2))))
                        }
                    }
                }

                if !store.hidden.isEmpty {
                    Section {
                        Button("Show \(store.hidden.count) hidden cars") { store.hidden.removeAll() }
                    }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { url = store.feedURL }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        store.feedURL = url.trimmingCharacters(in: .whitespaces)
                        dismiss()
                        Task { await store.refresh() }
                    }
                }
            }
        }
    }
}
