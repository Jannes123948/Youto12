import UIKit

/// Basis für alle Video-Listen: große Kacheln (oder kompakte Zeilen), optionale Shorts-Reihe,
/// Nachladen beim Scrollen, Ziehen zum Aktualisieren, Fehlermeldungen.
class VideoListViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {
    let table = UITableView(frame: .zero, style: .plain)
    var videos: [Video] = []
    /// Shorts-Reihe im Feed (leer = keine)
    var shelf: [Video] = []
    /// the Shorts row below all videos (offline start page, downloads) instead of after the second one
    var shelfBelow: Bool { return false }
    var shelfRow: Int { return shelfBelow ? videos.count : 2 }
    var nextPage = 1
    var canLoadMore = false
    private(set) var isLoading = false
    private var generation = 0
    private let refresher = UIRefreshControl()

    // Overridable
    var pagingEnabled: Bool { return false }
    var emptyMessage: String { return "Keine Videos gefunden." }
    var largeCells: Bool { return true }
    /// Remember displayed videos so the next start shows other ones first (start page)
    var tracksShown: Bool { return false }

    func fetch(page: Int, done: @escaping (Result<[Video], Error>) -> Void) {
        done(.success([]))
    }

    func progress(for v: Video) -> Double {
        guard let e = Store.shared.entry(v.videoId), let l = v.lengthSeconds, l > 0 else { return 0 }
        return e.position / Double(l)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.bg
        Theme.styleTable(table)
        table.separatorStyle = largeCells ? .none : .singleLine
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
        table.register(FeedCell.self, forCellReuseIdentifier: FeedCell.reuse)
        table.register(ChannelCell.self, forCellReuseIdentifier: ChannelCell.reuse)
        table.register(ShortsShelfCell.self, forCellReuseIdentifier: ShortsShelfCell.reuse)
        refresher.tintColor = Theme.text
        refresher.addTarget(self, action: #selector(pulledToRefresh), for: .valueChanged)
        table.refreshControl = refresher
        NotificationCenter.default.addObserver(self, selector: #selector(regionChanged),
                                               name: .regionChanged, object: nil)
        reload()
    }

    @objc private func pulledToRefresh() { reload() }

    @objc func regionChanged() {
        videos = []
        table.reloadData()
        reload()
    }

    func reload() {
        load(reset: true)
    }

    func endRefreshing() {
        refresher.endRefreshing()
    }

    func load(reset: Bool) {
        if !reset && isLoading { return }
        if reset { generation += 1 }
        let gen = generation
        let page = reset ? 1 : nextPage
        isLoading = true
        if reset && videos.isEmpty { showMessage(nil, loading: true) }
        fetch(page: page) { [weak self] result in
            guard let self = self, gen == self.generation else { return }
            self.isLoading = false
            self.refresher.endRefreshing()
            switch result {
            case .success(let new):
                if reset {
                    self.videos = new
                } else {
                    let known = Set(self.videos.map { $0.videoId })
                    self.videos += new.filter { !known.contains($0.videoId) }
                }
                self.nextPage = page + 1
                self.canLoadMore = self.pagingEnabled && !new.isEmpty
                // empty only without rows (offline the Shorts row can stand alone)
                let empty = self.tableView(self.table, numberOfRowsInSection: 0) == 0
                self.showMessage(empty ? self.emptyMessage : nil, loading: false)
            case .failure(let error):
                self.canLoadMore = false
                if reset {
                    self.videos = []
                    self.showMessage("Fehler: \(error.localizedDescription)\n\nZum erneut Laden nach unten ziehen.", loading: false)
                }
            }
            self.table.reloadData()
        }
    }

    func showMessage(_ text: String?, loading: Bool) {
        if text == nil && !loading {
            table.backgroundView = nil
        } else {
            table.backgroundView = MessageView(message: text, loading: loading)
        }
    }

    // MARK: Index-Umrechnung (Shorts-Reihe)

    private var hasShelf: Bool { return !shelf.isEmpty && (shelfBelow || videos.count >= shelfRow) }

    func isShelfRow(_ row: Int) -> Bool { return hasShelf && row == shelfRow }

    func video(at row: Int) -> Video? {
        var i = row
        if hasShelf {
            if row == shelfRow { return nil }
            if row > shelfRow { i = row - 1 }
        }
        return i < videos.count ? videos[i] : nil
    }

    // MARK: Table

    func numberOfSections(in tableView: UITableView) -> Int { return 1 }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return videos.count + (hasShelf ? 1 : 0)
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if isShelfRow(indexPath.row) {
            let cell = tableView.dequeueReusableCell(withIdentifier: ShortsShelfCell.reuse, for: indexPath) as! ShortsShelfCell
            cell.shorts = shelf
            cell.onSelect = { [weak self] i in
                guard let self = self, i < self.shelf.count else { return }
                self.openVideo(self.shelf[i], in: self.shelf)
            }
            cell.onMore = { [weak self] i in
                guard let self = self, i < self.shelf.count else { return }
                self.showVideoMenu(self.shelf[i])
            }
            return cell
        }
        guard let v = video(at: indexPath.row) else { return UITableViewCell() }
        if largeCells {
            let cell = tableView.dequeueReusableCell(withIdentifier: FeedCell.reuse, for: indexPath) as! FeedCell
            cell.configure(v, progress: progress(for: v))
            cell.onMore = { [weak self] in self?.showVideoMenu(v) }
            cell.onChannel = { [weak self] in
                guard let id = v.authorId else { return }
                self?.openChannel(id: id, name: v.author ?? "")
            }
            return cell
        }
        let cell = tableView.dequeueReusableCell(withIdentifier: VideoCell.reuse, for: indexPath) as! VideoCell
        cell.configure(v, progress: progress(for: v))
        cell.onMore = { [weak self] in self?.showVideoMenu(v) }
        return cell
    }

    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        if isShelfRow(indexPath.row) { return ShortsShelfCell.height }
        return largeCells ? FeedCell.height(for: tableView.bounds.width) : VideoCell.height
    }

    func tableView(_ tableView: UITableView, willDisplay cell: UITableViewCell, forRowAt indexPath: IndexPath) {
        if tracksShown, let v = video(at: indexPath.row) { Store.shared.markShown([v.videoId]) }
        let total = self.tableView(tableView, numberOfRowsInSection: 0)
        if canLoadMore && !isLoading && indexPath.row >= total - 5 {
            load(reset: false)
        }
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard let v = video(at: indexPath.row) else { return }
        openVideo(v, in: videos)
    }

    func tableView(_ tableView: UITableView,
                   trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        guard let v = video(at: indexPath.row) else { return nil }
        let fav = Store.shared.isFavorite(v.videoId)
        let a = UIContextualAction(style: .normal, title: fav ? "Entfernen" : "Speichern") { _, _, done in
            Store.shared.toggleFavorite(v)
            done(true)
        }
        a.backgroundColor = Theme.accent
        return UISwipeActionsConfiguration(actions: [a])
    }

    func tableView(_ tableView: UITableView,
                   leadingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        guard let v = video(at: indexPath.row), let id = v.authorId else { return nil }
        let a = UIContextualAction(style: .normal, title: "Kanal") { [weak self] _, _, done in
            self?.openChannel(id: id, name: v.author ?? "")
            done(true)
        }
        a.backgroundColor = UIColor(white: 0.3, alpha: 1)
        return UISwipeActionsConfiguration(actions: [a])
    }
}
