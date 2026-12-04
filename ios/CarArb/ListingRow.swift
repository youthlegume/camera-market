import SwiftUI

struct ListingRow: View {
    let listing: Listing
    var saved = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            CarImage(url: listing.image)
                .frame(width: 84, height: 63)
                .clipShape(.rect(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Text(listing.shortName)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(2)
                    if saved { Image(systemName: "star.fill").font(.caption2).foregroundStyle(.yellow) }
                }
                Text(listing.specLine)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Text("\(listing.landedUsd.usd) landed · \(listing.sourceName)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                HStack(spacing: 4) {
                    if listing.isNew { Tag("New", color: .blue) }
                    if let drop = listing.priceDropUsd { Tag("−\(drop.usd)", color: .green) }
                    if listing.eligibility.status == "soon" {
                        Tag("Legal in \(listing.eligibility.monthsUntil ?? 0) mo", color: .purple)
                    }
                    if listing.eligibility.status == "not_yet" { Tag("Not eligible", color: .gray) }
                }
            }

            Spacer(minLength: 0)

            VStack(alignment: .trailing, spacing: 2) {
                Text(listing.spreadUsd.signedUsd)
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .fixedSize()
                    .foregroundStyle(listing.spreadUsd >= 0 ? .green : .red)
                if let pct = listing.marginPct {
                    Text("\(pct, format: .number.precision(.fractionLength(0)))%")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 2)
    }
}

struct Tag: View {
    let text: String
    let color: Color
    init(_ text: String, color: Color) { self.text = text; self.color = color }

    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.15), in: .capsule)
            .foregroundStyle(color)
            .lineLimit(1)
            .fixedSize()
    }
}

struct CarImage: View {
    let url: URL?

    var body: some View {
        AsyncImage(url: url) { phase in
            if let image = phase.image {
                image.resizable().scaledToFill()
            } else {
                Rectangle().fill(.quaternary)
                    .overlay { Image(systemName: "car.side").foregroundStyle(.tertiary) }
            }
        }
    }
}
