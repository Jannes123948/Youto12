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
        shown = d.stringArray(forKey: "feedShown") ?? []
        shownSet = Set(shown)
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
        // signed in: also on YouTube (otherwise the YouTube import would bring a removed channel back)
        if Account.isLoggedIn {
            InnerTube.shared.subscribe(c.authorId, remove: isSubscribed(c.authorId)) { _ in }
        }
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

    // MARK: Schon gezeigt (frischer Feed)

    /// Videos and Shorts the feeds have already shown (newest last). They go to the end next time,
    /// so the start page and Shorts do not show the same videos after every start.
    private var shown: [String] = []
    private var shownSet = Set<String>()
    private var shownSaveScheduled = false

    func markShown(_ ids: [String]) {
        var changed = false
        for id in ids where !shownSet.contains(id) {
            shown.append(id)
            shownSet.insert(id)
            changed = true
        }
        guard changed else { return }
        if shown.count > 1500 {
            shown.removeFirst(shown.count - 1500)
            shownSet = Set(shown)
        }
        guard !shownSaveScheduled else { return }
        shownSaveScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            self.shownSaveScheduled = false
            self.d.set(self.shown, forKey: "feedShown")
        }
    }

    func wasShown(_ id: String) -> Bool { return shownSet.contains(id) }

    /// New videos first (in random order), then the ones shown before; already watched ones are left out.
    /// `dropSeen`: leave out shown ones too (Shorts), unless nothing would remain.
    func fresh(_ list: [Video], dropSeen: Bool = false) -> [Video] {
        let watched = Set(history.map { $0.video.videoId })
        let notWatched = list.filter { !watched.contains($0.videoId) }
        let unseen = notWatched.filter { !shownSet.contains($0.videoId) }.shuffled()
        if dropSeen && !unseen.isEmpty { return unseen }
        let out = unseen + notWatched.filter { shownSet.contains($0.videoId) }
        return out.isEmpty ? list : out
    }
}
