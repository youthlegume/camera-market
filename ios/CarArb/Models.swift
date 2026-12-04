import Foundation

/// Mirrors data/public/feed.json, written by `car-arb run`. Keys arrive in snake_case.
struct Feed: Codable, Sendable {
    let generatedAt: String
    let homeMarket: String
    let minSpreadUsd: Int
    let fx: [String: Double]
    let models: [WatchModel]
    let listings: [Listing]

    var generatedDate: Date? { ISO8601DateFormatter().date(from: generatedAt) }
}

struct WatchModel: Codable, Sendable, Identifiable, Hashable {
    let id: String
    let name: String
    let usValue: [Int]
    let notes: String
    let matchedToday: Int
}

struct CostLine: Codable, Sendable, Hashable {
    let label: String
    let usd: Int
}

struct Eligibility: Codable, Sendable, Hashable {
    let status: String  // eligible | soon | not_yet | unknown
    let eligibleOn: String?
    let monthsUntil: Int?
    let monthAssumed: Bool?
}

struct Listing: Codable, Sendable, Identifiable, Hashable {
    let id: String
    let source: String
    let sourceName: String
    let origin: String
    let url: String
    let title: String
    let modelId: String
    let modelName: String
    let trim: String?
    let year: Int?
    let month: Int?
    let mileageKm: Int?
    let transmission: String?
    let engineCc: Int?
    let chassis: String?
    let location: String?
    let imageUrl: String?
    let description: String
    let price: Double
    let currency: String
    let priceBasis: String
    let priceUsd: Int
    let landedUsd: Int
    let costBreakdown: [CostLine]
    let usValueUsd: Int
    let usValueRange: [Int]
    let valueNotes: [String]
    let spreadUsd: Int
    let marginPct: Double?
    let eligibility: Eligibility
    let isDeal: Bool
    let isNew: Bool
    let priceDropUsd: Int?
    let firstSeen: String
    let lastSeen: String?
    let stale: Bool?

    var displayName: String {
        if let trim { return "\(modelName) \(trim)" }
        return modelName
    }

    /// The name without the make, for tight rows: "Skyline GT-R (R33)".
    var shortName: String {
        let parts = displayName.split(separator: " ", maxSplits: 1)
        return parts.count == 2 ? String(parts[1]) : displayName
    }

    var specLine: String {
        var parts: [String] = []
        if let year { parts.append(String(year)) }
        if let mileageKm { parts.append("\(mileageKm.formatted()) km") }
        if let transmission { parts.append(transmission == "manual" ? "MT" : "AT") }
        return parts.joined(separator: " · ")
    }

    var localPrice: String {
        price.formatted(.currency(code: currency).precision(.fractionLength(0)))
    }

    var listingURL: URL? { URL(string: url) }
    var image: URL? { imageUrl.flatMap(URL.init(string:)) }

    var eligibilityLabel: String {
        switch eligibility.status {
        case "eligible": "25-year eligible"
        case "soon": "Eligible in \(eligibility.monthsUntil ?? 0) mo"
        case "not_yet": "Not yet eligible"
        default: "Eligibility unknown"
        }
    }
}

extension Int {
    var usd: String { formatted(.currency(code: "USD").precision(.fractionLength(0))) }
    var signedUsd: String { (self >= 0 ? "+" : "−") + abs(self).usd }
}
