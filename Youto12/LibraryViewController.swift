import UIKit

/// Verlauf, Favoriten und Downloads (lokal).
final class LibraryViewController: VideoListViewController {
    private let seg = UISegmentedControl(items: ["Verlauf", "Favoriten", "Downloads"])
    private var isHistory: Bool { return seg.selectedSegmentIndex == 0 }
    private var isDownloads: Bool { return seg.selectedSegmentIndex == 2 }

    override func viewDidLoad() {
        seg.selectedSegmentIndex = 0
        seg.addTarget(self, action: #selector(segmentChanged), for: .valueChanged)
        navigationItem.titleView = seg
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Löschen", style: .plain,
                                                            target: self, action: #selector(clearTapped))
        navigationItem.leftBarButtonItem = UIBarButtonItem(image: Icons.settings, style: .plain,
                                                           target: self, action: #selector(openSettings))
        super.viewDidLoad()
        NotificationCenter.default.addObserver(self, selector: #selector(storeChanged), name: .storeChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(downloadsChanged), name: .downloadsChanged, object: nil)
    }

    @objc private func downloadsChanged() {
        if isDownloads && view.window != nil { reload() }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        reload()  // Fortschrittsbalken aktualisieren
    }

    @objc private func segmentChanged() { reload() }
    @objc private func storeChanged() { reload() }
    override func regionChanged() {}

    override var emptyMessage: String {
        if isDownloads {
            return "Noch keine Downloads.\n\nTippe unter einem Video auf „⬇ Herunterladen“ oder im ⋮-Menü einer Kachel. Heruntergeladene Videos spielen auch ohne Internet und liegen in der Dateien-App unter „Auf meinem iPhone → Youto12“."
        }
        return isHistory
            ? "Noch nichts angesehen."
            : "Noch keine Favoriten.\n\nTippe im Video auf „♡ Favorit“ oder wische in einer Liste nach links."
    }

    override func fetch(page: Int, done: @escaping (Result<[Video], Error>) -> Void) {
        navigationItem.rightBarButtonItem?.isEnabled = isHistory && !Store.shared.history.isEmpty
        if isDownloads {
            // running ones first (progress in the second line), then the finished ones
            let dl = Downloads.shared
            var list: [Video] = dl.active.values.map { a in
                var v = a.video
                v.viewText = a.failed ? "Fehler: " + a.status : "⬇ \(Int(a.fraction * 100)) % · " + a.status
                v.published = nil
                v.publishedText = nil
                return v
            }
            list += dl.items.map { item in
                var v = item.video
                v.viewText = item.label + " · " + ByteCountFormatter.string(fromByteCount: item.bytes, countStyle: .file)
                v.published = nil
                v.publishedText = nil
                return v
            }
            return done(.success(list))
        }
        done(.success(isHistory ? Store.shared.history.map { $0.video } : Store.shared.favorites))
    }

    override var largeCells: Bool { return false }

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
        if isDownloads {
            let a = UIContextualAction(style: .destructive, title: "Löschen") { _, _, done in
                Downloads.shared.remove(v.videoId)
                done(true)
            }
            return UISwipeActionsConfiguration(actions: [a])
        }
        let a = UIContextualAction(style: .destructive, title: "Entfernen") { _, _, done in
            if history { Store.shared.removeHistory(v.videoId) } else { Store.shared.removeFavorite(v.videoId) }
            done(true)
        }
        return UISwipeActionsConfiguration(actions: [a])
    }
}
