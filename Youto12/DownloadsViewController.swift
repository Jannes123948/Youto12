import UIKit

/// Tab "Downloads": running downloads (with progress), then the folders "Videos" (videos, music …) and
/// "Shorts" (only when Shorts are on the device). Downloaded videos play without internet.
final class DownloadsViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {
    private let table = UITableView(frame: .zero, style: .grouped)
    private var running: [Video] = []
    private enum Folder { case videos, shorts }
    private var folders: [Folder] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.bg
        Theme.styleTable(table)
        table.backgroundColor = Theme.bg
        table.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(table)
        NSLayoutConstraint.activate([
            table.topAnchor.constraint(equalTo: view.topAnchor),
            table.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            table.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            table.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
        table.dataSource = self
        table.delegate = self
        table.register(VideoCell.self, forCellReuseIdentifier: VideoCell.reuse)
        NotificationCenter.default.addObserver(self, selector: #selector(downloadsChanged), name: .downloadsChanged, object: nil)
        reload()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        reload()
    }

    @objc private func downloadsChanged() {
        if view.window != nil { reload() }
    }

    private func reload() {
        let dl = Downloads.shared
        running = dl.ordered.map { a in
            var v = a.video
            if a.failed {
                v.viewText = "Fehler: " + a.status
            } else if a.waiting {
                v.viewText = "Wartet – Platz \(dl.queuePosition(a.video.videoId) ?? 1) · tippen: sofort / als Nächstes"
            } else {
                v.viewText = "⬇ \(Int(a.fraction * 100)) % · " + a.status
            }
            v.published = nil
            v.publishedText = nil
            return v
        }
        folders = [.videos] + (dl.shortItems.isEmpty ? [] : [.shorts])
        let total = dl.items.reduce(Int64(0)) { $0 + $1.bytes }
        navigationItem.title = dl.items.isEmpty ? "Downloads"
            : "Downloads (\(ByteCountFormatter.string(fromByteCount: total, countStyle: .file)))"
        if dl.items.isEmpty && running.isEmpty {
            table.backgroundView = MessageView(message: "Noch keine Downloads.\n\nTippe unter einem Video auf „⬇ Herunterladen“, "
                + "im ⋮-Menü einer Kachel oder bei Shorts auf ⬇ und wähle die Auflösung. Heruntergeladenes spielt auch "
                + "ohne Internet; Videos liegen zusätzlich in der Dateien-App unter „Auf meinem iPhone → Youto12“.", loading: false)
        } else {
            table.backgroundView = nil
        }
        table.reloadData()
    }

    // MARK: Table

    func numberOfSections(in tableView: UITableView) -> Int {
        return Downloads.shared.items.isEmpty && running.isEmpty ? 0 : 2
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return section == 0 ? running.count : folders.count
    }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        if section == 0 { return running.isEmpty ? nil : "Wird geladen" }
        return "Ordner"
    }

    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        return indexPath.section == 0 ? VideoCell.height : 64
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if indexPath.section == 0 {
            let cell = tableView.dequeueReusableCell(withIdentifier: VideoCell.reuse, for: indexPath) as! VideoCell
            let v = running[indexPath.row]
            cell.configure(v)
            cell.onMore = { [weak self] in self?.showDownloadMenu(v) }
            return cell
        }
        let cell = tableView.dequeueReusableCell(withIdentifier: "folder")
            ?? UITableViewCell(style: .subtitle, reuseIdentifier: "folder")
        let dl = Downloads.shared
        let shorts = folders[indexPath.row] == .shorts
        let list = shorts ? dl.shortItems : dl.videoItems
        let bytes = list.reduce(Int64(0)) { $0 + $1.bytes }
        cell.textLabel?.text = shorts ? "Shorts" : "Videos"
        cell.textLabel?.font = UIFont.systemFont(ofSize: 17, weight: .semibold)
        cell.textLabel?.textColor = Theme.text
        cell.detailTextLabel?.text = "\(list.count) " + (shorts ? (list.count == 1 ? "Short" : "Shorts") : (list.count == 1 ? "Video" : "Videos"))
            + (bytes > 0 ? " · " + ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file) : "")
        cell.detailTextLabel?.textColor = Theme.secondary
        cell.imageView?.image = shorts ? Icons.shorts : Icons.folder
        cell.imageView?.tintColor = shorts ? Theme.accent : Theme.text
        cell.backgroundColor = Theme.bg
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if indexPath.section == 0 {
            showDownloadMenu(running[indexPath.row])
            return
        }
        let shorts = folders[indexPath.row] == .shorts
        navigationController?.pushViewController(DownloadFolderViewController(shorts: shorts), animated: true)
    }

    func tableView(_ tableView: UITableView,
                   trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        guard indexPath.section == 0 else { return nil }
        let v = running[indexPath.row]
        let a = UIContextualAction(style: .destructive, title: "Abbrechen") { _, _, done in
            Downloads.shared.cancel(v.videoId)
            done(true)
        }
        return UISwipeActionsConfiguration(actions: [a])
    }
}

/// One folder of the downloads: the videos (or Shorts) on the device; tapping plays, swiping deletes.
final class DownloadFolderViewController: VideoListViewController {
    private let shorts: Bool

    init(shorts: Bool) {
        self.shorts = shorts
        super.init(nibName: nil, bundle: nil)
        title = shorts ? "Shorts" : "Videos"
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        NotificationCenter.default.addObserver(self, selector: #selector(downloadsChanged), name: .downloadsChanged, object: nil)
    }

    @objc private func downloadsChanged() {
        if view.window != nil { reload() }
    }

    override func regionChanged() {}
    override var largeCells: Bool { return false }
    override var emptyMessage: String { return shorts ? "Keine Shorts heruntergeladen." : "Keine Videos heruntergeladen." }

    override func fetch(page: Int, done: @escaping (Result<[Video], Error>) -> Void) {
        let dl = Downloads.shared
        done(.success((shorts ? dl.shortItems : dl.videoItems).map { item in
            var v = item.video
            v.viewText = item.label + " · " + ByteCountFormatter.string(fromByteCount: item.bytes, countStyle: .file)
            v.published = nil
            v.publishedText = nil
            if shorts { v.isShort = true }
            return v
        }))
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
