import UIKit

/// Search. Before searching (and while typing) like on YouTube: search history (deletable), suggestions from
/// YouTube for the typed text, matching videos from your watch history, and ideas from what you watched.
final class SearchViewController: UIViewController, UITableViewDataSource, UITableViewDelegate, UISearchBarDelegate {
    private let table = UITableView(frame: .zero, style: .plain)
    private let searchController = UISearchController(searchResultsController: nil)
    private let seg = UISegmentedControl(items: ["Videos", "Shorts", "Kanäle"])
    private var query = ""
    private var videos: [Video] = []
    private var channels: [ChannelInfo] = []
    private var continuation: String?
    private var canLoadMore = false
    private var isLoading = false
    private var generation = 0

    // Suggestions (shown while there is no search or while typing a new one)
    private enum Row {
        case history(String)
        case suggestion(String)
        case video(Video)
    }
    private struct Section {
        let title: String?
        let clear: (() -> Void)?
        let rows: [Row]
    }
    private var suggesting = true
    private var sections: [Section] = []
    private var typed = ""
    private var youtubeSuggestions: [String] = []
    private var suggestionsFor = ""
    private var suggestGeneration = 0

    private var channelMode: Bool { return seg.selectedSegmentIndex == 2 }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.bg
        seg.selectedSegmentIndex = 0
        seg.addTarget(self, action: #selector(segmentChanged), for: .valueChanged)
        navigationItem.titleView = seg

        searchController.obscuresBackgroundDuringPresentation = false
        searchController.searchBar.placeholder = "YouTube durchsuchen"
        searchController.searchBar.barStyle = Theme.barStyle
        searchController.searchBar.keyboardAppearance = Theme.keyboard
        searchController.searchBar.tintColor = Theme.text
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
        table.register(FeedCell.self, forCellReuseIdentifier: FeedCell.reuse)
        table.separatorStyle = .none
        table.register(ChannelCell.self, forCellReuseIdentifier: ChannelCell.reuse)
        table.register(SuggestionCell.self, forCellReuseIdentifier: SuggestionCell.reuse)
        table.keyboardDismissMode = .onDrag
        NotificationCenter.default.addObserver(self, selector: #selector(storeChanged), name: .storeChanged, object: nil)
        rebuildSuggestions()
    }

    private var focusedOnce = false

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // Beim Öffnen direkt ins Suchfeld
        if !focusedOnce && query.isEmpty {
            focusedOnce = true
            searchController.isActive = true
            DispatchQueue.main.async { self.searchController.searchBar.becomeFirstResponder() }
        }
    }

    @objc private func segmentChanged() {
        if !query.isEmpty && !suggesting { search(reset: true) } else { table.reloadData() }
    }

    @objc private func storeChanged() {
        if suggesting { rebuildSuggestions() }
    }

    // MARK: Suche

    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        let q = (searchBar.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        searchBar.resignFirstResponder()
        startSearch(q)
    }

    func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
        if searchText.isEmpty && !query.isEmpty { clearResults() }
        showSuggestions()
    }

    func searchBarTextDidBeginEditing(_ searchBar: UISearchBar) {
        // like YouTube: tapping into the field shows suggestions again (the results stay underneath)
        if !query.isEmpty { showSuggestions() }
    }

    func searchBarCancelButtonClicked(_ searchBar: UISearchBar) {
        clearResults()
    }

    private func startSearch(_ q: String) {
        query = q
        suggesting = false
        Store.shared.addSearch(q)
        search(reset: true)
    }

    private func clearResults() {
        generation += 1
        query = ""
        videos = []
        channels = []
        isLoading = false
        showSuggestions()
    }

    private func showSuggestions() {
        suggesting = true
        rebuildSuggestions()
    }

    private func search(reset: Bool) {
        guard !query.isEmpty else { return }
        if !reset && isLoading { return }
        if reset {
            generation += 1
            continuation = nil
            videos = []
            channels = []
            table.reloadData()
            table.backgroundView = MessageView(message: nil, loading: true)
        }
        let gen = generation
        let kind: InnerTube.SearchKind = channelMode ? .channels : (seg.selectedSegmentIndex == 1 ? .shorts : .videos)
        isLoading = true
        InnerTube.shared.search(query, kind: kind, continuation: reset ? nil : continuation) { [weak self] result in
            guard let self = self, gen == self.generation else { return }
            self.isLoading = false
            switch result {
            case .success(let page):
                let knownVideos = Set(self.videos.map { $0.videoId })
                self.videos += page.videos.filter { !knownVideos.contains($0.videoId) }
                let knownChannels = Set(self.channels.map { $0.authorId })
                self.channels += page.channels.filter { !knownChannels.contains($0.authorId) }
                self.continuation = page.continuation
                self.canLoadMore = page.continuation != nil
                if !self.suggesting { self.updateMessage() }
            case .failure(let e):
                self.canLoadMore = false
                if reset && !self.suggesting {
                    self.table.backgroundView = MessageView(message: "Fehler: \(e.localizedDescription)", loading: false)
                }
            }
            if !self.suggesting { self.table.reloadData() }
        }
    }

    private func updateMessage() {
        if suggesting {
            table.backgroundView = sections.isEmpty
                ? MessageView(message: "Suche nach Videos, Shorts oder Kanälen.", loading: false) : nil
        } else {
            let empty = channelMode ? channels.isEmpty : videos.isEmpty
            table.backgroundView = empty ? MessageView(message: "Keine Ergebnisse für „\(query)“.", loading: false) : nil
        }
    }

    // MARK: Vorschläge

    private func rebuildSuggestions() {
        guard isViewLoaded else { return }
        typed = (searchController.searchBar.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let t = typed.lowercased()
        let history = Store.shared.history.map { $0.video }
        var list: [Section] = []
        if t.isEmpty {
            let searches = Store.shared.searches.prefix(12).map { Row.history($0) }
            if !searches.isEmpty {
                list.append(Section(title: "Suchverlauf", clear: { [weak self] in self?.confirmClearSearches() }, rows: searches))
            }
            // ideas from what you watched: its channels and YouTube's suggestions for the last one
            var ideas: [String] = []
            var seen = Set(Store.shared.searches.map { $0.lowercased() })
            for name in history.prefix(25).compactMap({ $0.author }) where seen.insert(name.lowercased()).inserted {
                ideas.append(name)
                if ideas.count >= 5 { break }
            }
            for s in youtubeSuggestions where suggestionsFor == historySeed && seen.insert(s.lowercased()).inserted {
                ideas.append(s)
                if ideas.count >= 9 { break }
            }
            if !ideas.isEmpty {
                list.append(Section(title: "Passend zu deinem Verlauf", clear: nil, rows: ideas.map { Row.suggestion($0) }))
            }
            let recent = history.filter { $0.isShort != true }.prefix(5).map { Row.video($0) }
            if !recent.isEmpty {
                list.append(Section(title: "Zuletzt angesehen", clear: { [weak self] in self?.confirmClearHistory() }, rows: recent))
            }
            if let seed = historySeed, suggestionsFor != seed { loadSuggestions(for: seed) }
        } else {
            let fromHistory = Store.shared.searches.filter { $0.lowercased().contains(t) }.prefix(4)
            var seen = Set(fromHistory.map { $0.lowercased() })
            var rows = fromHistory.map { Row.history($0) }
            if suggestionsFor.lowercased() == t {
                for s in youtubeSuggestions where seen.insert(s.lowercased()).inserted {
                    rows.append(.suggestion(s))
                    if rows.count >= 12 { break }
                }
            } else {
                loadSuggestions(for: typed)
                // until YouTube answers: keep the earlier suggestions that still match
                for s in youtubeSuggestions where s.lowercased().hasPrefix(t) && seen.insert(s.lowercased()).inserted {
                    rows.append(.suggestion(s))
                }
            }
            if !rows.isEmpty { list.append(Section(title: nil, clear: nil, rows: rows)) }
            let watched = history.filter {
                $0.title.lowercased().contains(t) || ($0.author?.lowercased().contains(t) ?? false)
            }.prefix(3).map { Row.video($0) }
            if !watched.isEmpty {
                list.append(Section(title: "Aus deinem Verlauf", clear: nil, rows: watched))
            }
        }
        sections = list
        if suggesting {
            table.reloadData()
            updateMessage()
        }
    }

    /// Text for "Passend zu deinem Verlauf": the channel of the last watched video
    private var historySeed: String? {
        return Store.shared.history.first(where: { $0.video.isShort != true })?.video.author
    }

    private func loadSuggestions(for text: String) {
        suggestGeneration += 1
        let g = suggestGeneration
        // short pause while typing, so not every letter sends a request
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self = self, g == self.suggestGeneration else { return }
            InnerTube.shared.suggestions(text) { [weak self] list in
                guard let self = self, g == self.suggestGeneration else { return }
                self.youtubeSuggestions = list
                self.suggestionsFor = text
                if self.suggesting { self.rebuildSuggestions() }
            }
        }
    }

    private func confirmClearSearches() {
        let a = UIAlertController(title: "Suchverlauf löschen?", message: nil, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Abbrechen", style: .cancel, handler: nil))
        a.addAction(UIAlertAction(title: "Löschen", style: .destructive) { _ in Store.shared.clearSearches() })
        present(a, animated: true, completion: nil)
    }

    private func confirmClearHistory() {
        let a = UIAlertController(title: "Wiedergabeverlauf löschen?", message: "Alle angesehenen Videos werden aus dem Verlauf entfernt.",
                                  preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Abbrechen", style: .cancel, handler: nil))
        a.addAction(UIAlertAction(title: "Löschen", style: .destructive) { _ in Store.shared.clearHistory() })
        present(a, animated: true, completion: nil)
    }

    private func useSuggestion(_ text: String) {
        searchController.searchBar.text = text
        searchController.searchBar.resignFirstResponder()
        startSearch(text)
    }

    // MARK: Table

    func numberOfSections(in tableView: UITableView) -> Int {
        return suggesting ? sections.count : 1
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        if suggesting { return section < sections.count ? sections[section].rows.count : 0 }
        return channelMode ? channels.count : videos.count
    }

    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        if suggesting {
            if case .video = sections[indexPath.section].rows[indexPath.row] { return VideoCell.height }
            return 48
        }
        return channelMode ? ChannelCell.height : FeedCell.height(for: tableView.bounds.width)
    }

    func tableView(_ tableView: UITableView, heightForHeaderInSection section: Int) -> CGFloat {
        guard suggesting, section < sections.count, sections[section].title != nil else { return 0 }
        return 40
    }

    func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        guard suggesting, section < sections.count, let title = sections[section].title else { return nil }
        let v = UIView(frame: CGRect(x: 0, y: 0, width: tableView.bounds.width, height: 40))
        v.backgroundColor = Theme.bg
        let l = UILabel()
        l.text = title
        l.font = UIFont.systemFont(ofSize: 15, weight: .bold)
        l.textColor = Theme.text
        l.translatesAutoresizingMaskIntoConstraints = false
        v.addSubview(l)
        NSLayoutConstraint.activate([
            l.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: 16),
            l.bottomAnchor.constraint(equalTo: v.bottomAnchor, constant: -6)
        ])
        if sections[section].clear != nil {
            let b = UIButton(type: .system)
            b.setTitle("Löschen", for: .normal)
            b.setTitleColor(Theme.accent, for: .normal)
            b.titleLabel?.font = UIFont.systemFont(ofSize: 14, weight: .semibold)
            b.tag = section
            b.addTarget(self, action: #selector(clearTapped(_:)), for: .touchUpInside)
            b.translatesAutoresizingMaskIntoConstraints = false
            v.addSubview(b)
            NSLayoutConstraint.activate([
                b.trailingAnchor.constraint(equalTo: v.trailingAnchor, constant: -16),
                b.centerYAnchor.constraint(equalTo: l.centerYAnchor)
            ])
        }
        return v
    }

    @objc private func clearTapped(_ b: UIButton) {
        guard b.tag < sections.count else { return }
        sections[b.tag].clear?()
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if suggesting {
            switch sections[indexPath.section].rows[indexPath.row] {
            case .history(let q):
                let cell = tableView.dequeueReusableCell(withIdentifier: SuggestionCell.reuse, for: indexPath) as! SuggestionCell
                cell.configure(q, icon: Icons.clock, accessory: Icons.close)
                cell.onAccessory = { Store.shared.removeSearch(q) }
                return cell
            case .suggestion(let q):
                let cell = tableView.dequeueReusableCell(withIdentifier: SuggestionCell.reuse, for: indexPath) as! SuggestionCell
                cell.configure(q, icon: Icons.search, accessory: Icons.arrowUpLeft)
                cell.onAccessory = { [weak self] in
                    // into the search field to continue typing (like YouTube)
                    self?.searchController.searchBar.text = q + " "
                    self?.searchController.searchBar.becomeFirstResponder()
                    self?.rebuildSuggestions()
                }
                return cell
            case .video(let v):
                let cell = tableView.dequeueReusableCell(withIdentifier: VideoCell.reuse, for: indexPath) as! VideoCell
                let progress: Double
                if let e = Store.shared.entry(v.videoId), let l = v.lengthSeconds, l > 0 { progress = e.position / Double(l) } else { progress = 0 }
                cell.configure(v, progress: progress)
                cell.onMore = { [weak self] in self?.showVideoMenu(v) }
                return cell
            }
        }
        if channelMode {
            let c = channels[indexPath.row]
            let cell = tableView.dequeueReusableCell(withIdentifier: ChannelCell.reuse, for: indexPath) as! ChannelCell
            var sub: [String] = []
            if let t = c.subText { sub.append(t) }
            if Store.shared.isSubscribed(c.authorId) { sub.append("abonniert") }
            cell.configure(name: c.author, thumbnail: c.thumbnail, subtitle: sub.joined(separator: " · "))
            return cell
        }
        let v = videos[indexPath.row]
        let cell = tableView.dequeueReusableCell(withIdentifier: FeedCell.reuse, for: indexPath) as! FeedCell
        cell.configure(v)
        cell.onMore = { [weak self] in self?.showVideoMenu(v) }
        cell.onChannel = { [weak self] in
            guard let id = v.authorId else { return }
            self?.openChannel(id: id, name: v.author ?? "")
        }
        return cell
    }

    func tableView(_ tableView: UITableView, willDisplay cell: UITableViewCell, forRowAt indexPath: IndexPath) {
        guard !suggesting, canLoadMore, !isLoading else { return }
        let count = channelMode ? channels.count : videos.count
        if indexPath.row >= count - 5 { search(reset: false) }
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if suggesting {
            switch sections[indexPath.section].rows[indexPath.row] {
            case .history(let q), .suggestion(let q):
                useSuggestion(q)
            case .video(let v):
                searchController.searchBar.resignFirstResponder()
                openVideo(v, in: [v])
            }
        } else if channelMode {
            let c = channels[indexPath.row]
            openChannel(id: c.authorId, name: c.author)
        } else {
            openVideo(videos[indexPath.row], in: videos)
        }
    }

    func tableView(_ tableView: UITableView,
                   trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        if suggesting {
            switch sections[indexPath.section].rows[indexPath.row] {
            case .history(let q):
                let a = UIContextualAction(style: .destructive, title: "Löschen") { _, _, done in
                    Store.shared.removeSearch(q)      // the table is rebuilt via storeChanged
                    done(true)
                }
                return UISwipeActionsConfiguration(actions: [a])
            case .video(let v):
                let a = UIContextualAction(style: .destructive, title: "Aus Verlauf") { _, _, done in
                    Store.shared.removeHistory(v.videoId)
                    done(true)
                }
                return UISwipeActionsConfiguration(actions: [a])
            case .suggestion:
                return nil
            }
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

/// One line of the search suggestions: symbol, text, button on the right (✕ deletes, ↖ takes it into the field).
final class SuggestionCell: UITableViewCell {
    static let reuse = "SuggestionCell"
    private let icon = UIImageView()
    private let label = UILabel()
    private let button = UIButton(type: .system)
    var onAccessory: (() -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = Theme.bg
        selectedBackgroundView = Theme.selectionView()
        icon.tintColor = Theme.secondary
        icon.contentMode = .scaleAspectFit
        label.textColor = Theme.text
        label.font = UIFont.systemFont(ofSize: 16)
        button.tintColor = Theme.secondary
        button.addTarget(self, action: #selector(tapped), for: .touchUpInside)
        for v in [icon, label, button] as [UIView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            contentView.addSubview(v)
        }
        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            icon.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 20),
            icon.heightAnchor.constraint(equalToConstant: 20),
            label.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 16),
            label.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            label.trailingAnchor.constraint(equalTo: button.leadingAnchor, constant: -8),
            button.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -6),
            button.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            button.widthAnchor.constraint(equalToConstant: 44),
            button.heightAnchor.constraint(equalToConstant: 44)
        ])
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(_ text: String, icon image: UIImage, accessory: UIImage) {
        label.text = text
        icon.image = image
        button.setImage(accessory, for: .normal)
        button.imageEdgeInsets = UIEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)
    }

    @objc private func tapped() { onAccessory?() }
}
