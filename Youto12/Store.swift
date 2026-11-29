import Foundation

/// Lokale Daten: Abos, Verlauf, Favoriten, Suchverlauf (UserDefaults, JSON).
final class Store {
    static let shared = Store()

    private(set) var subscriptions: [ChannelRef] = []
    private(set) var history: [HistoryEntry] = []
    private(set) var favorites: [Video] = []
    private(set) var searches: [String] = []

    private let d = UserDefaults.standard

    private init() {
        subscriptions = load([ChannelRef].self, "subscriptions") ?? []
        history = load([HistoryEntry].self, "history") ?? []
        favorites = load([Video].self, "favorites") ?? []
        searches = load([String].self, "searches") ?? []
    }

    private func load<T: Decodable>(_ type: T.Type, _ key: String) -> T? {
        guard let data = d.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private func save<T: Encodable>(_ value: T, _ key: String, notify: Bool = true) {
        if let data = try? JSONEncoder().encode(value) { d.set(data, forKey: key) }
        if notify { NotificationCenter.default.post(name: .storeChanged, object: nil) }
    }

    // MARK: Abos

    func isSubscribed(_ id: String?) -> Bool {
        guard let id = id else { return false }
        return subscriptions.contains(where: { $0.authorId == id })
    }

    @discardableResult
    func toggleSubscription(_ c: ChannelRef) -> Bool {
        if isSubscribed(c.authorId) {
            removeSubscription(c.authorId)
            return false
        }
        subscriptions.append(c)
        subscriptions.sort { $0.author.lowercased() < $1.author.lowercased() }
        save(subscriptions, "subscriptions")
        return true
    }

    /// Adds several channels at once (import); returns the number of new ones.
    @discardableResult
    func addSubscriptions(_ list: [ChannelRef]) -> Int {
        var added = 0
        for c in list where !isSubscribed(c.authorId) {
            subscriptions.append(c)
            added += 1
        }
        subscriptions.sort { $0.author.lowercased() < $1.author.lowercased() }
        save(subscriptions, "subscriptions")
        return added
    }

    func removeSubscription(_ id: String) {
        subscriptions.removeAll(where: { $0.authorId == id })
        save(subscriptions, "subscriptions")
    }

    // MARK: Favoriten

    func isFavorite(_ id: String) -> Bool {
        return favorites.contains(where: { $0.videoId == id })
    }

    @discardableResult
    func toggleFavorite(_ v: Video) -> Bool {
        if isFavorite(v.videoId) {
            removeFavorite(v.videoId)
            return false
        }
        favorites.insert(v, at: 0)
        save(favorites, "favorites")
        return true
    }

    func removeFavorite(_ id: String) {
        favorites.removeAll(where: { $0.videoId == id })
        save(favorites, "favorites")
    }

    // MARK: Verlauf

    func addHistory(_ v: Video) {
        guard Settings.saveHistory else { return }
        var position: Double = 0
        if let i = history.firstIndex(where: { $0.video.videoId == v.videoId }) {
            position = history[i].position
            history.remove(at: i)
        }
        history.insert(HistoryEntry(video: v, date: Date().timeIntervalSince1970, position: position), at: 0)
        if history.count > 300 { history.removeLast(history.count - 300) }
        save(history, "history")
    }

    func updatePosition(_ id: String, _ p: Double) {
        guard let i = history.firstIndex(where: { $0.video.videoId == id }) else { return }
        history[i].position = p
        save(history, "history", notify: false)
    }

    func entry(_ id: String) -> HistoryEntry? {
        return history.first(where: { $0.video.videoId == id })
    }

    /// Weiterschauen ab der gespeicherten Stelle (nicht ganz am Anfang oder Ende).
    func resumePosition(_ id: String, length: Int?) -> Double {
        guard let p = entry(id)?.position, p >= 15 else { return 0 }
        if let l = length, l > 0, p > Double(l) - 15 { return 0 }
        return p
    }

    func removeHistory(_ id: String) {
        history.removeAll(where: { $0.video.videoId == id })
        save(history, "history")
    }

    func clearHistory() {
        history = []
        save(history, "history")
    }

    // MARK: Suchverlauf

    func addSearch(_ q: String) {
        searches.removeAll(where: { $0.lowercased() == q.lowercased() })
        searches.insert(q, at: 0)
        if searches.count > 30 { searches.removeLast(searches.count - 30) }
        save(searches, "searches")
    }

    func removeSearch(_ q: String) {
        searches.removeAll(where: { $0 == q })
        save(searches, "searches")
    }

    func clearSearches() {
        searches = []
        save(searches, "searches")
    }
}
