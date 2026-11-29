import UIKit

/// Basis für alle Video-Listen: Laden, Nachladen beim Scrollen, Ziehen zum Aktualisieren, Fehlermeldungen.
class VideoListViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {
    let table = UITableView(frame: .zero, style: .plain)
    var videos: [Video] = []
    var nextPage = 1
    var canLoadMore = false
    private(set) var isLoading = false
    private var generation = 0
    private let refresher = UIRefreshControl()

    // Überschreibbar
    var pagingEnabled: Bool { return false }
    var emptyMessage: String { return "Keine Videos gefunden." }

    func fetch(page: Int, done: @escaping (Result<[Video], Error>) -> Void) {
        done(.success([]))
    }

    func progress(for v: Video) -> Double { return 0 }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.bg
        Theme.styleTable(table)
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
        table.register(ChannelCell.self, forCellReuseIdentifier: ChannelCell.reuse)
        refresher.tintColor = .white
        refresher.addTarget(self, action: #selector(pulledToRefresh), for: .valueChanged)
        table.refreshControl = refresher
        NotificationCenter.default.addObserver(self, selector: #selector(instanceChanged),
                                               name: .instanceChanged, object: nil)
        reload()
    }

    @objc private func pulledToRefresh() { reload() }

    @objc func instanceChanged() {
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
                self.showMessage(self.videos.isEmpty ? self.emptyMessage : nil, loading: false)
            case .failure(let error):
                self.canLoadMore = false
                if reset {
                    self.videos = []
                    self.showMessage("Fehler: \(error.localizedDescription)\n\nZum erneut Laden nach unten ziehen. Hilft das nicht, in den Einstellungen eine andere Invidious-Instanz wählen.", loading: false)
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

    // MARK: Table

    func numberOfSections(in tableView: UITableView) -> Int { return 1 }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return videos.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: VideoCell.reuse, for: indexPath) as! VideoCell
        let v = videos[indexPath.row]
        cell.configure(v, progress: progress(for: v))
        return cell
    }

    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        return VideoCell.height
    }

    func tableView(_ tableView: UITableView, willDisplay cell: UITableViewCell, forRowAt indexPath: IndexPath) {
        if canLoadMore && !isLoading && indexPath.row >= videos.count - 5 {
            load(reset: false)
        }
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        openVideo(videos[indexPath.row])
    }

    func tableView(_ tableView: UITableView,
                   trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        let v = videos[indexPath.row]
        let fav = Store.shared.isFavorite(v.videoId)
        let a = UIContextualAction(style: .normal, title: fav ? "Kein Favorit" : "Favorit") { _, _, done in
            Store.shared.toggleFavorite(v)
            done(true)
        }
        a.backgroundColor = Theme.accent
        return UISwipeActionsConfiguration(actions: [a])
    }

    func tableView(_ tableView: UITableView,
                   leadingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        let v = videos[indexPath.row]
        guard let id = v.authorId else { return nil }
        let a = UIContextualAction(style: .normal, title: "Kanal") { [weak self] _, _, done in
            self?.openChannel(id: id, name: v.author ?? "")
            done(true)
        }
        a.backgroundColor = UIColor(white: 0.3, alpha: 1)
        return UISwipeActionsConfiguration(actions: [a])
    }
}
