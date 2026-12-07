import Foundation

// Mirrors pipeline/market/analyze.py output. Keys are snake_case in JSON.

struct Market: Codable, Sendable {
    let generated: String
    let jpyPerUsd: Double
    let models: [ModelCard]
    let lists: [CameraList]
    let note: String
}

struct CameraList: Codable, Sendable, Hashable, Identifiable {
    let name: String
    let count: Int
    var id: String { name }
}

struct ModelCard: Codable, Sendable, Hashable, Identifiable {
    let id: String
    let name: String
    let type: String
    let year: Int
    let lists: [String]
    let image: String?
    let thumb: String?
    let priceUsd: Double
    let changeMonth: Double?
    let changeQuarter: Double?
    let salesWeek: Double
    let bids: Double?
    let score: Double
    let call: String
    let forecastUsd: Double?
    let spark: [Double?]
    let landedUsd: Double?
    let buzz: Int?
    let buzzChangeWeek: Int?
}

struct ModelDetail: Codable, Sendable {
    let generated: String
    let model: ModelInfo
    let image: ImageInfo
    let stats: Stats
    let weekly: [Week]
    let recap: Recap
    let live: [LiveListing]
    let recent: [RecentSale]
    let photos: [Photo]
    let social: Social?
    let similar: [ModelCard]
}

/// TikTok attention over the last 30 days. Buzz ranks models 1-100 by views; 0 means no recent videos.
struct Social: Codable, Sendable {
    let videosMonth: Int
    let viewsMonth: Int
    let buzz: Int
    let buzzChangeWeek: Int?
    let top: [SocialVideo]
}

struct SocialVideo: Codable, Sendable, Identifiable {
    let id: String
    let url: String?
    let author: String?
    let text: String
    let views: Int
    let posted: String?
    let thumb: String?
}

struct ModelInfo: Codable, Sendable {
    let id: String
    let name: String
    let type: String
    let year: Int
    let lists: [String]
}

struct ImageInfo: Codable, Sendable {
    let image: String?
    let thumb: String?
    let source: String?
}

struct Stats: Codable, Sendable {
    let priceUsd: Double
    let changeMonth: Double?
    let changeQuarter: Double?
    let salesWeek: Double
    let salesWeekPrior: Double?
    let bids: Double?
    let bidsPrior: Double?
    let watchers: Double?
    let lowUsd: Double?
    let highUsd: Double?
    let condition: [String: Double]
    let cleanShare: Double
    let forPartsShare: Double?
    let soldTotal: Int
    let landedUsd: Double?
    let score: Double
    let call: String
    let confidence: String
    let drivers: Drivers
    let forecast: Forecast
}

struct Drivers: Codable, Sendable {
    let momentum: Double
    let demand: Double
    let supply: Double
}

struct Forecast: Codable, Sendable {
    let usd: Double?
    let lowUsd: Double?
    let highUsd: Double?
    let date: String
    let label: String
}

struct Week: Codable, Sendable, Identifiable {
    let week: String
    let medianUsd: Double?
    let n: Int
    let bids: Double?
    var id: String { week }
    var date: Date { DateParse.day(week) ?? .now }
}

struct Recap: Codable, Sendable {
    let headline: String
    let body: String
}

struct LiveListing: Codable, Sendable, Identifiable {
    let id: String
    let title: String
    let image: String?
    let kind: String
    let priceUsd: Double
    let buyNowUsd: Double?
    let landedUsd: Double
    let vsMarket: Double?
    let bids: Int?
    let ends: String?
    let grade: String
    let url: String
    let yahooUrl: String
}

struct RecentSale: Codable, Sendable, Identifiable {
    let title: String
    let priceUsd: Double
    let bids: Int?
    let ended: String
    let grade: String
    let image: String?
    let url: String
    var id: String { url }
}

struct Photo: Codable, Sendable, Identifiable {
    let url: String
    let thumb: String
    let link: String?
    let author: String
    let title: String
    var id: String { url }
}

// What the user keeps on the phone.

struct Holding: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var modelId: String
    var paidUsd: Double
    var grade: String
    var acquired: Date
    var note: String = ""
}

enum DateParse {
    static func iso(_ s: String?) -> Date? {
        guard let s else { return nil }
        return try? Date(s, strategy: .iso8601)
    }

    static func day(_ s: String) -> Date? {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd"
        return f.date(from: s)
    }
}
