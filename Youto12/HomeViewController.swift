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

    override func viewDidLoad() {
        navigationItem.titleView = UIView()
        super.viewDidLoad()
        installTopBar(logo: true)
        chips.frame = CGRect(x: 0, y: 0, width: view.bounds.width, height: 50)
        chips.onSelect = { [weak self] _ in self?.categoryChanged() }
        table.tableHeaderView = chips
        NotificationCenter.default.addObserver(self, selector: #selector(categoryChanged), name: .accountChanged, object: nil)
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
        return "Keine Videos gefunden. Zum erneut Laden nach unten ziehen."
    }

    override func fetch(page: Int, done: @escaping (Result<[Video], Error>) -> Void) {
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
                done(.success(p.videos))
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
                        self.shelf = Array(shorts.prefix(15))
                        if self.shelf.isEmpty { self.loadShelf() }
                    }
                    done(.success(p.videos.filter { $0.isShort != true }))
                default:
                    self.continuation = nil
                    if page == 1 { self.loadShelf() }
                    InnerTube.shared.forYou(done: done)
                }
            }
            return
        }
        continuation = nil
        if page == 1 { loadShelf() }
        InnerTube.shared.forYou(done: done)
    }

    /// Shorts row without login: popular shorts.
    private func loadShelf() {
        InnerTube.shared.search("shorts", kind: .shorts, continuation: nil) { [weak self] r in
            guard let self = self, self.chips.selected == 0, case .success(let p) = r else { return }
            self.shelf = Array(p.videos.prefix(15))
            self.table.reloadData()
        }
    }
}
