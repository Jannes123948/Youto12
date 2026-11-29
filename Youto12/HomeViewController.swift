import UIKit

/// Start: „Für dich“ (ähnliche Videos zu deinem Verlauf) und beliebte Videos der Woche je Kategorie.
final class HomeViewController: VideoListViewController {
    private static let categories: [(String, String?)] = [
        ("Für dich", nil), ("Musik", "Musik"), ("Gaming", "Gaming"), ("News", "Nachrichten"), ("Sport", "Sport")
    ]
    private let seg = UISegmentedControl(items: HomeViewController.categories.map { $0.0 })
    private var continuation: String?

    override func viewDidLoad() {
        seg.selectedSegmentIndex = 0
        seg.setTitleTextAttributes([NSAttributedString.Key.font: UIFont.systemFont(ofSize: 12, weight: .medium)], for: .normal)
        seg.addTarget(self, action: #selector(segmentChanged), for: .valueChanged)
        navigationItem.titleView = seg
        super.viewDidLoad()
        NotificationCenter.default.addObserver(self, selector: #selector(segmentChanged), name: .accountChanged, object: nil)
    }

    @objc private func segmentChanged() {
        videos = []
        table.reloadData()
        reload()
    }

    override var pagingEnabled: Bool { return continuation != nil }

    override var emptyMessage: String {
        return "Keine Videos gefunden. Zum erneut Laden nach unten ziehen."
    }

    override func fetch(page: Int, done: @escaping (Result<[Video], Error>) -> Void) {
        let query = HomeViewController.categories[seg.selectedSegmentIndex].1
        guard let q = query else {
            if Account.isLoggedIn {
                // Personalized YouTube home page; on error, use the history-based fallback
                let cont = page == 1 ? nil : continuation
                InnerTube.shared.home(continuation: cont) { [weak self] r in
                    switch r {
                    case .success(let p) where !p.videos.isEmpty || page > 1:
                        self?.continuation = p.continuation
                        done(.success(p.videos.filter { $0.isShort != true }))
                    default:
                        self?.continuation = nil
                        InnerTube.shared.forYou(done: done)
                    }
                }
                return
            }
            continuation = nil
            InnerTube.shared.forYou(done: done)
            return
        }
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
}
