import Foundation
import Observation

/// Loads the published market JSON, keeps the last good copy on disk so the app opens offline.
@MainActor
@Observable
final class MarketStore {
    static let defaultBase = "https://youthlegume.github.io/camera-market/api"

    var market: Market?
    var details: [String: ModelDetail] = [:]
    var loading = false
    var error: String?

    var baseURL: String {
        get { UserDefaults.standard.string(forKey: "baseURL") ?? Self.defaultBase }
        set { UserDefaults.standard.set(newValue, forKey: "baseURL") }
    }

    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }()

    private var cacheDir: URL {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appending(path: "market")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    init() {
        if let data = try? Data(contentsOf: cacheDir.appending(path: "market.json")) {
            market = try? decoder.decode(Market.self, from: data)
        }
    }

    func card(_ id: String) -> ModelCard? { market?.models.first { $0.id == id } }

    func refresh() async {
        loading = true
        defer { loading = false }
        do {
            let data = try await fetch("market.json")
            market = try decoder.decode(Market.self, from: data)
            try? data.write(to: cacheDir.appending(path: "market.json"))
            details = [:]
            error = nil
        } catch {
            self.error = "Couldn't reach the market data. Showing the last copy."
        }
    }

    func detail(_ id: String) async -> ModelDetail? {
        if let d = details[id] { return d }
        let file = cacheDir.appending(path: "\(id).json")
        do {
            let data = try await fetch("models/\(id).json")
            let d = try decoder.decode(ModelDetail.self, from: data)
            try? data.write(to: file)
            details[id] = d
            return d
        } catch {
            if let data = try? Data(contentsOf: file), let d = try? decoder.decode(ModelDetail.self, from: data) {
                details[id] = d
                return d
            }
            return nil
        }
    }

    private func fetch(_ path: String) async throws -> Data {
        guard let url = URL(string: "\(baseURL)/\(path)") else { throw URLError(.badURL) }
        var req = URLRequest(url: url)
        req.cachePolicy = .reloadIgnoringLocalCacheData
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }
}

/// Watchlist and library, saved as one JSON file in Documents.
@MainActor
@Observable
final class UserStore {
    private struct Saved: Codable {
        var watchlist: [String]
        var holdings: [Holding]
    }

    var watchlist: [String] = [] { didSet { save() } }
    var holdings: [Holding] = [] { didSet { save() } }

    private let file = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appending(path: "user.json")

    init() {
        if let data = try? Data(contentsOf: file), let s = try? JSONDecoder().decode(Saved.self, from: data) {
            watchlist = s.watchlist
            holdings = s.holdings
        }
    }

    func isWatched(_ id: String) -> Bool { watchlist.contains(id) }

    func toggleWatch(_ id: String) {
        if let i = watchlist.firstIndex(of: id) { watchlist.remove(at: i) } else { watchlist.insert(id, at: 0) }
    }

    func owns(_ id: String) -> Bool { holdings.contains { $0.modelId == id } }

    private func save() {
        let s = Saved(watchlist: watchlist, holdings: holdings)
        if let data = try? JSONEncoder().encode(s) { try? data.write(to: file, options: .atomic) }
    }
}
