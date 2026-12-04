import Foundation
import Observation

/// Loads the feed from the configured URL, caches the last good copy on disk,
/// and keeps the user's saved and hidden listings.
@MainActor
@Observable
final class FeedStore {
    static let defaultURL = "http://localhost:8787/feed.json"

    var feed: Feed?
    var isLoading = false
    var error: String?
    var saved: Set<String> { didSet { persist(saved, key: "saved") } }
    var hidden: Set<String> { didSet { persist(hidden, key: "hidden") } }

    var feedURL: String {
        get { UserDefaults.standard.string(forKey: "feedURL") ?? Self.defaultURL }
        set { UserDefaults.standard.set(newValue, forKey: "feedURL") }
    }

    private let cacheFile = URL.cachesDirectory.appending(path: "feed.json")

    init() {
        saved = Self.load(key: "saved")
        hidden = Self.load(key: "hidden")
        if let data = try? Data(contentsOf: cacheFile) { feed = try? Self.decode(data) }
    }

    func refresh() async {
        guard let url = URL(string: feedURL) else {
            error = "The feed URL isn't valid. Fix it in Settings."
            return
        }
        isLoading = true
        defer { isLoading = false }
        do {
            var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
            request.timeoutInterval = 10
            let (data, _) = try await URLSession.shared.data(for: request)
            feed = try Self.decode(data)
            try? data.write(to: cacheFile)
            error = nil
        } catch is DecodingError {
            error = "The feed loaded but couldn't be read. Is the pipeline up to date?"
        } catch {
            self.error = feed == nil
                ? "Couldn't reach \(url.host() ?? "the feed"). Is `car-arb serve` running?"
                : "Couldn't refresh. Showing the last feed."
        }
    }

    func toggleSaved(_ listing: Listing) {
        if saved.contains(listing.id) { saved.remove(listing.id) } else { saved.insert(listing.id) }
    }

    func hide(_ listing: Listing) { hidden.insert(listing.id) }

    static func decode(_ data: Data) throws -> Feed {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(Feed.self, from: data)
    }

    private func persist(_ set: Set<String>, key: String) {
        UserDefaults.standard.set(Array(set), forKey: key)
    }

    private static func load(key: String) -> Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: key) ?? [])
    }
}
