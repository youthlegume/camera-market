import SwiftUI

struct ListingDetailView: View {
    @Environment(FeedStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let listing: Listing

    var body: some View {
        List {
            Section {
                CarImage(url: listing.image)
                    .frame(height: 220)
                    .frame(maxWidth: .infinity)
                    .clipped()
                    .listRowInsets(EdgeInsets())
            }

            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text(listing.displayName).font(.title3.weight(.semibold))
                    Text(listing.specLine).foregroundStyle(.secondary)
                    Text(listing.title).font(.caption).foregroundStyle(.tertiary)
                }
                spreadSummary
            }

            Section("Landed cost") {
                ForEach(listing.costBreakdown, id: \.self) { line in
                    LabeledContent(line.label, value: line.usd.usd)
                }
                LabeledContent("Total") { Text(listing.landedUsd.usd).bold() }
                if listing.currency != "USD" {
                    LabeledContent("Asking", value: listing.localPrice)
                }
            }

            Section {
                ForEach(listing.valueNotes, id: \.self) { Text($0) }
                LabeledContent("Range", value: listing.usValueRange.map(\.usd).joined(separator: " – "))
            } header: {
                Text("US value estimate")
            } footer: {
                Text("Placeholder values from watchlist.toml. Check recent sold comps before you buy.")
            }

            Section("Import") {
                LabeledContent("Status", value: listing.eligibilityLabel)
                if let on = listing.eligibility.eligibleOn {
                    LabeledContent("25 years from", value: on)
                }
                if listing.eligibility.monthAssumed == true {
                    Text("Month unknown; assumed December. Confirm the manufacture date with the seller.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }

            Section("Details") {
                if let chassis = listing.chassis { LabeledContent("Chassis", value: chassis) }
                if let cc = listing.engineCc { LabeledContent("Engine", value: "\(cc.formatted()) cc") }
                if let location = listing.location { LabeledContent("Location", value: location) }
                LabeledContent("Source", value: listing.sourceName)
                LabeledContent("First seen", value: listing.firstSeen)
                if !listing.description.isEmpty {
                    Text(listing.description).font(.caption).foregroundStyle(.secondary)
                }
            }

            Section {
                if let url = listing.listingURL {
                    Link(destination: url) { Label("Open on \(listing.sourceName)", systemImage: "safari") }
                }
                Button("Hide this car", systemImage: "eye.slash", role: .destructive) {
                    store.hide(listing)
                    dismiss()
                }
            }
        }
        .navigationTitle(listing.year.map(String.init) ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if let url = listing.listingURL { ShareLink(item: url) }
                Button(store.saved.contains(listing.id) ? "Unsave" : "Save",
                       systemImage: store.saved.contains(listing.id) ? "star.fill" : "star") {
                    store.toggleSaved(listing)
                }
            }
        }
    }

    private var spreadSummary: some View {
        HStack {
            stat("Landed", listing.landedUsd.usd)
            Spacer()
            stat("US value", listing.usValueUsd.usd)
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("Spread").font(.caption).foregroundStyle(.secondary)
                Text(listing.spreadUsd.signedUsd)
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(listing.spreadUsd >= 0 ? .green : .red)
            }
        }
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.headline.monospacedDigit())
        }
    }
}
