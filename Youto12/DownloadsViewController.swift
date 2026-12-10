import UIKit

/// Tab "Downloads": running downloads (with progress) and downloaded videos, which play without internet.
final class DownloadsViewController: VideoListViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        NotificationCenter.default.addObserver(self, selector: #selector(downloadsChanged), name: .downloadsChanged, object: nil)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        reload()
    }

    @objc private func downloadsChanged() {
        if view.window != nil { reload() }
    }

    override func regionChanged() {}
    override var largeCells: Bool { return false }

    override var emptyMessage: String {
        return "Noch keine Downloads.\n\nTippe unter einem Video auf „⬇ Herunterladen“ oder im ⋮-Menü einer Kachel "
            + "und wähle die Auflösung. Heruntergeladene Videos spielen auch ohne Internet und liegen zusätzlich "
            + "in der Dateien-App unter „Auf meinem iPhone → Youto12“."
    }

    override func fetch(page: Int, done: @escaping (Result<[Video], Error>) -> Void) {
        let dl = Downloads.shared
        // running ones first (progress in the second line), then the finished ones
        var list: [Video] = dl.ordered.map { a in
            var v = a.video
            if a.failed {
                v.viewText = "Fehler – tippen zum Wiederholen"
            } else if a.waiting {
                v.viewText = "Wartet – Platz \(dl.queuePosition(a.video.videoId) ?? 1) · tippen: sofort / als Nächstes"
            } else {
                v.viewText = "⬇ \(Int(a.fraction * 100)) % · " + a.status
            }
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
        let total = dl.items.reduce(Int64(0)) { $0 + $1.bytes }
        navigationItem.title = dl.items.isEmpty ? "Downloads"
            : "Downloads (\(ByteCountFormatter.string(fromByteCount: total, countStyle: .file)))"
        done(.success(list))
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        guard let v = video(at: indexPath.row) else { return }
        // running or failed: the menu (cancel / try again); finished: play
        if Downloads.shared.active[v.videoId] != nil {
            tableView.deselectRow(at: indexPath, animated: true)
            showDownloadMenu(v)
            return
        }
        super.tableView(tableView, didSelectRowAt: indexPath)
    }

    override func tableView(_ tableView: UITableView,
                            trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        guard let v = video(at: indexPath.row) else { return nil }
        let a = UIContextualAction(style: .destructive, title: "Löschen") { _, _, done in
            Downloads.shared.remove(v.videoId)
            done(true)
        }
        return UISwipeActionsConfiguration(actions: [a])
    }
}
