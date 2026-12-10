import UIKit

/// Home page: category chips at the top, large tiles, a row of shorts in between.
/// "Alle" = personalized (logged in: YouTube home page, otherwise similar to the history).
final class HomeViewController: VideoListViewController {
    private static let categories: [(String, String?)] = [
        ("Alle", nil), ("Musik", "Musik"), ("Gaming", "Gaming"), ("News", "Nachrichten"), ("Sport", "Sport"),
        ("Podcasts", "Podcast"), ("Kochen", "Kochen"), ("Comedy", "Comedy"), ("Wissen", "Wissenschaft"),
        ("Filme", "Filmtrailer")
    ]
    private lazy var chips = ChipBar(titles: HomeViewController.categories.map { $0.0 })
    private var continuation: String?
    /// New videos wanted while the list is on screen: reload when it appears again
    private var refreshPending = false
    /// no internet: downloaded videos, below them the downloaded Shorts
    private var offline = false
    private lazy var offlineHeader: UILabel = {
        let l = UILabel(frame: CGRect(x: 0, y: 0, width: view.bounds.width, height: 44))
        l.text = "Offline – deine heruntergeladenen Videos"
        l.textAlignment = .center
        l.font = UIFont.systemFont(ofSize: 14, weight: .semibold)
        l.textColor = Theme.secondary
        return l
    }()

    override var shelfBelow: Bool { return offline }

    override var tracksShown: Bool { return true }

    override func viewDidLoad() {
        navigationItem.titleView = UIView()
        super.viewDidLoad()
        installTopBar(logo: true)
        chips.frame = CGRect(x: 0, y: 0, width: view.bounds.width, height: 50)
        chips.onSelect = { [weak self] _ in self?.categoryChanged() }
        table.tableHeaderView = chips
        NotificationCenter.default.addObserver(self, selector: #selector(categoryChanged), name: .accountChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(feedRefresh(_:)), name: .feedRefresh, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(networkChanged), name: .networkChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(downloadsChanged), name: .downloadsChanged, object: nil)
    }

    /// back online: the normal start page again; gone offline: the downloads
    @objc private func networkChanged() {
        if NetState.shared.online == offline { categoryChanged() }
    }

    @objc private func downloadsChanged() {
        if offline && view.window != nil { reload() }
    }

    /// the downloads as start page (videos as tiles, Shorts as row below them)
    private func showOffline(_ done: @escaping (Result<[Video], Error>) -> Void) {
        offline = true
        continuation = nil
        table.tableHeaderView = offlineHeader
        let dl = Downloads.shared
        shelf = dl.shortItems.map { var v = $0.video; v.isShort = true; return v }
        let list = dl.videoItems.map { $0.video }
        if list.isEmpty && shelf.isEmpty {
            return done(.failure(APIError.message("Keine Internetverbindung und noch nichts heruntergeladen.")))
        }
        done(.success(list))
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if refreshPending { freshReload() }
    }

    /// After a long break or a long video: new videos, but not while someone is scrolling through the list
    @objc private func feedRefresh(_ n: Notification) {
        let now = (n.userInfo?["now"] as? Bool) == true
        let covered = view.window == nil || MainTabBarController.shared?.playerCoversLists == true
        if now || covered { freshReload() } else { refreshPending = true }
    }

    private func freshReload() {
        refreshPending = false
        shelf = []
        continuation = nil
        if view.window != nil {
            table.setContentOffset(CGPoint(x: 0, y: -table.adjustedContentInset.top), animated: false)
        }
        reload()
    }

    @objc private func categoryChanged() {
        videos = []
        shelf = []
        continuation = nil
        table.reloadData()
        table.setContentOffset(CGPoint(x: 0, y: -table.adjustedContentInset.top), animated: false)
        reload()
    }

    override var pagingEnabled: Bool { return continuation != nil }

    override var emptyMessage: String {
        return offline ? "Noch keine Videos heruntergeladen." : "Keine Videos gefunden. Zum erneut Laden nach unten ziehen."
    }

    override func fetch(page: Int, done: @escaping (Result<[Video], Error>) -> Void) {
        if page == 1 && !NetState.shared.online { return showOffline(done) }
        if page == 1 && offline {
            offline = false
            table.tableHeaderView = chips
        }
        // a request without internet fails: show the downloads instead of an error
        let done: (Result<[Video], Error>) -> Void = { [weak self] r in
            if page == 1, case .failure(let e) = r, NetState.isOffline(e), let self = self, !Downloads.shared.items.isEmpty {
                return self.showOffline(done)
            }
            done(r)
        }
        fetchOnline(page: page, done: done)
    }

    private func fetchOnline(page: Int, done: @escaping (Result<[Video], Error>) -> Void) {
        let query = HomeViewController.categories[chips.selected].1
        guard let q = query else {
            fetchPersonal(page: page, done: done)
            return
        }
        if page == 1 { shelf = [] }
        let cont = page == 1 ? nil : continuation
        InnerTube.shared.popular(q, continuation: cont) { [weak self] r in
            switch r {
            case .success(let p):
                self?.continuation = p.continuation
                done(.success(page == 1 ? Store.shared.fresh(p.videos) : p.videos))
            case .failure(let e):
                done(.failure(e))
            }
        }
    }

    private func fetchPersonal(page: Int, done: @escaping (Result<[Video], Error>) -> Void) {
        if Account.isLoggedIn {
            let cont = page == 1 ? nil : continuation
            InnerTube.shared.home(continuation: cont) { [weak self] r in
                guard let self = self else { return }
                switch r {
                case .success(let p) where !p.videos.isEmpty || page > 1:
                    self.continuation = p.continuation
                    let shorts = p.videos.filter { $0.isShort == true }
                    if page == 1 {
                        self.shelf = Array(Store.shared.fresh(shorts).prefix(15))
                        if self.shelf.isEmpty { self.loadShelf() }
                    }
                    // YouTube's first page is often the same: new videos first, watched ones out
                    let list = p.videos.filter { $0.isShort != true }
                    done(.success(page == 1 ? Store.shared.fresh(list) : list))
                default:
                    self.continuation = nil
                    if page == 1 { self.loadShelf() }
                    InnerTube.shared.forYou { r in done(r.map { Store.shared.fresh($0) }) }
                }
            }
            return
        }
        continuation = nil
        if page == 1 { loadShelf() }
        InnerTube.shared.forYou { r in done(r.map { Store.shared.fresh($0) }) }
    }

    /// Shorts row without login: popular shorts of a random topic, new ones first.
    private func loadShelf() {
        let topic = ShortsViewController.topics.randomElement() ?? "shorts"
        InnerTube.shared.search(topic, kind: .shorts, continuation: nil) { [weak self] r in
            guard let self = self, self.chips.selected == 0, case .success(let p) = r else { return }
            self.shelf = Array(Store.shared.fresh(p.videos).prefix(15))
            self.table.reloadData()
        }
    }
}
