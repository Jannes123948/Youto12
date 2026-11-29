import UIKit

final class SearchViewController: UIViewController, UITableViewDataSource, UITableViewDelegate, UISearchBarDelegate {
    private let table = UITableView(frame: .zero, style: .plain)
    private let searchController = UISearchController(searchResultsController: nil)
    private let seg = UISegmentedControl(items: ["Videos", "Kanäle"])
    private var query = ""
    private var videos: [Video] = []
    private var channels: [ChannelInfo] = []
    private var page = 1
    private var canLoadMore = false
    private var isLoading = false
    private var generation = 0

    private var channelMode: Bool { return seg.selectedSegmentIndex == 1 }
    private var showingRecent: Bool { return query.isEmpty }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.bg
        seg.selectedSegmentIndex = 0
        seg.addTarget(self, action: #selector(segmentChanged), for: .valueChanged)
        navigationItem.titleView = seg

        searchController.obscuresBackgroundDuringPresentation = false
        searchController.searchBar.placeholder = "YouTube durchsuchen"
        searchController.searchBar.barStyle = .black
        searchController.searchBar.keyboardAppearance = .dark
        searchController.searchBar.tintColor = .white
        searchController.searchBar.delegate = self
        navigationItem.searchController = searchController
        navigationItem.hidesSearchBarWhenScrolling = false
        definesPresentationContext = true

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
        table.register(UITableViewCell.self, forCellReuseIdentifier: "Recent")
        updateMessage()
    }

    @objc private func segmentChanged() {
        if !query.isEmpty { search(reset: true) } else { table.reloadData() }
    }

    // MARK: Suche

    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        let q = (searchBar.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        searchBar.resignFirstResponder()
        startSearch(q)
    }

    func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
        if searchText.isEmpty { clearResults() }
    }

    func searchBarCancelButtonClicked(_ searchBar: UISearchBar) {
        clearResults()
    }

    private func startSearch(_ q: String) {
        query = q
        Store.shared.addSearch(q)
        search(reset: true)
    }

    private func clearResults() {
        generation += 1
        query = ""
        videos = []
        channels = []
        isLoading = false
        table.reloadData()
        updateMessage()
    }

    private func search(reset: Bool) {
        guard !query.isEmpty else { return }
        if !reset && isLoading { return }
        if reset {
            generation += 1
            page = 1
            videos = []
            channels = []
            table.reloadData()
            table.backgroundView = MessageView(message: nil, loading: true)
        }
        let gen = generation
        let p = page
        isLoading = true
        Invidious.shared.search(query, page: p, type: channelMode ? "channel" : "video") { [weak self] result in
            guard let self = self, gen == self.generation else { return }
            self.isLoading = false
            switch result {
            case .success(let items):
                for item in items {
                    switch item {
                    case .video(let v):
                        if !self.videos.contains(where: { $0.videoId == v.videoId }) { self.videos.append(v) }
                    case .channel(let c):
                        if !self.channels.contains(where: { $0.authorId == c.authorId }) { self.channels.append(c) }
                    case .other:
                        break
                    }
                }
                self.page = p + 1
                self.canLoadMore = !items.isEmpty
                self.updateMessage()
            case .failure(let e):
                self.canLoadMore = false
                if reset {
                    self.table.backgroundView = MessageView(message: "Fehler: \(e.localizedDescription)", loading: false)
                }
            }
            self.table.reloadData()
        }
    }

    private func updateMessage() {
        if showingRecent {
            table.backgroundView = Store.shared.searches.isEmpty
                ? MessageView(message: "Suche nach Videos oder Kanälen.", loading: false) : nil
        } else {
            let empty = channelMode ? channels.isEmpty : videos.isEmpty
            table.backgroundView = empty ? MessageView(message: "Keine Ergebnisse für „\(query)“.", loading: false) : nil
        }
    }

    // MARK: Table

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        if showingRecent { return Store.shared.searches.count }
        return channelMode ? channels.count : videos.count
    }

    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        if showingRecent { return 48 }
        return channelMode ? ChannelCell.height : VideoCell.height
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if showingRecent {
            let cell = tableView.dequeueReusableCell(withIdentifier: "Recent", for: indexPath)
            cell.backgroundColor = Theme.bg
            cell.selectedBackgroundView = Theme.selectionView()
            cell.textLabel?.textColor = Theme.text
            cell.textLabel?.text = "🕘  " + Store.shared.searches[indexPath.row]
            return cell
        }
        if channelMode {
            let c = channels[indexPath.row]
            let cell = tableView.dequeueReusableCell(withIdentifier: ChannelCell.reuse, for: indexPath) as! ChannelCell
            var sub: [String] = []
            if let n = c.subCount, n > 0 { sub.append(Fmt.number(n) + " Abonnenten") }
            if Store.shared.isSubscribed(c.authorId) { sub.append("abonniert") }
            cell.configure(name: c.author, thumbnail: c.thumbnail, subtitle: sub.joined(separator: " · "))
            return cell
        }
        let cell = tableView.dequeueReusableCell(withIdentifier: VideoCell.reuse, for: indexPath) as! VideoCell
        cell.configure(videos[indexPath.row])
        return cell
    }

    func tableView(_ tableView: UITableView, willDisplay cell: UITableViewCell, forRowAt indexPath: IndexPath) {
        guard !showingRecent, canLoadMore, !isLoading else { return }
        let count = channelMode ? channels.count : videos.count
        if indexPath.row >= count - 5 { search(reset: false) }
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if showingRecent {
            let q = Store.shared.searches[indexPath.row]
            searchController.searchBar.text = q
            searchController.searchBar.resignFirstResponder()
            startSearch(q)
        } else if channelMode {
            let c = channels[indexPath.row]
            openChannel(id: c.authorId, name: c.author)
        } else {
            openVideo(videos[indexPath.row])
        }
    }

    func tableView(_ tableView: UITableView,
                   trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        if showingRecent {
            let q = Store.shared.searches[indexPath.row]
            let a = UIContextualAction(style: .destructive, title: "Löschen") { [weak self] _, _, done in
                Store.shared.removeSearch(q)
                self?.table.deleteRows(at: [indexPath], with: .automatic)
                self?.updateMessage()
                done(true)
            }
            return UISwipeActionsConfiguration(actions: [a])
        }
        guard !channelMode else { return nil }
        let v = videos[indexPath.row]
        let fav = Store.shared.isFavorite(v.videoId)
        let a = UIContextualAction(style: .normal, title: fav ? "Kein Favorit" : "Favorit") { _, _, done in
            Store.shared.toggleFavorite(v)
            done(true)
        }
        a.backgroundColor = Theme.accent
        return UISwipeActionsConfiguration(actions: [a])
    }
}
