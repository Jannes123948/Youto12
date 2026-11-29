import UIKit

/// Verlauf und Favoriten (lokal).
final class LibraryViewController: VideoListViewController {
    private let seg = UISegmentedControl(items: ["Verlauf", "Favoriten"])
    private var isHistory: Bool { return seg.selectedSegmentIndex == 0 }

    override func viewDidLoad() {
        seg.selectedSegmentIndex = 0
        seg.addTarget(self, action: #selector(segmentChanged), for: .valueChanged)
        navigationItem.titleView = seg
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Leeren", style: .plain,
                                                            target: self, action: #selector(clearTapped))
        navigationItem.leftBarButtonItem = UIBarButtonItem(image: Icons.settings, style: .plain,
                                                           target: self, action: #selector(openSettings))
        super.viewDidLoad()
        NotificationCenter.default.addObserver(self, selector: #selector(storeChanged), name: .storeChanged, object: nil)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        reload()  // Fortschrittsbalken aktualisieren
    }

    @objc private func segmentChanged() { reload() }
    @objc private func storeChanged() { reload() }
    override func regionChanged() {}

    override var emptyMessage: String {
        return isHistory
            ? "Noch nichts angesehen."
            : "Noch keine Favoriten.\n\nTippe im Video auf „♡ Favorit“ oder wische in einer Liste nach links."
    }

    override func fetch(page: Int, done: @escaping (Result<[Video], Error>) -> Void) {
        navigationItem.rightBarButtonItem?.isEnabled = isHistory && !Store.shared.history.isEmpty
        done(.success(isHistory ? Store.shared.history.map { $0.video } : Store.shared.favorites))
    }

    override func progress(for v: Video) -> Double {
        guard let e = Store.shared.entry(v.videoId), let l = v.lengthSeconds, l > 0 else { return 0 }
        return e.position / Double(l)
    }

    @objc private func openSettings() {
        navigationController?.pushViewController(SettingsViewController(), animated: true)
    }

    @objc private func clearTapped() {
        let a = UIAlertController(title: "Verlauf löschen?", message: nil, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Abbrechen", style: .cancel, handler: nil))
        a.addAction(UIAlertAction(title: "Löschen", style: .destructive) { _ in Store.shared.clearHistory() })
        present(a, animated: true, completion: nil)
    }

    override func tableView(_ tableView: UITableView,
                            trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        let v = videos[indexPath.row]
        let history = isHistory
        let a = UIContextualAction(style: .destructive, title: "Entfernen") { _, _, done in
            if history { Store.shared.removeHistory(v.videoId) } else { Store.shared.removeFavorite(v.videoId) }
            done(true)
        }
        return UISwipeActionsConfiguration(actions: [a])
    }
}
