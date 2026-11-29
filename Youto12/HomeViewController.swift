import UIKit

final class HomeViewController: VideoListViewController {
    private let seg = UISegmentedControl(items: ["Trends", "Musik", "Gaming", "Beliebt"])

    override func viewDidLoad() {
        seg.selectedSegmentIndex = 0
        seg.addTarget(self, action: #selector(segmentChanged), for: .valueChanged)
        navigationItem.titleView = seg
        super.viewDidLoad()
    }

    @objc private func segmentChanged() {
        videos = []
        table.reloadData()
        reload()
    }

    override var emptyMessage: String {
        return "Hier ist gerade nichts. YouTube hat die Trends teilweise abgeschafft – probiere „Beliebt“, die Suche oder deine Abos."
    }

    override func fetch(page: Int, done: @escaping (Result<[Video], Error>) -> Void) {
        switch seg.selectedSegmentIndex {
        case 1: Invidious.shared.trending(type: "music", done: done)
        case 2: Invidious.shared.trending(type: "gaming", done: done)
        case 3: Invidious.shared.popular(done: done)
        default: Invidious.shared.trending(type: nil, done: done)
        }
    }
}
