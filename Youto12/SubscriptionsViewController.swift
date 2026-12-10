import UIKit

/// Lokale Abos: Feed mit den neuesten Videos aller abonnierten Kanäle und Kanalliste.
final class SubscriptionsViewController: VideoListViewController {
    private let seg = UISegmentedControl(items: ["Neueste", "Kanäle"])
    private var feedIds: [String] = []

    private var showChannels: Bool { return seg.selectedSegmentIndex == 1 }
    private var subs: [ChannelRef] { return Store.shared.subscriptions }

    override func viewDidLoad() {
        seg.selectedSegmentIndex = 0
        seg.addTarget(self, action: #selector(segmentChanged), for: .valueChanged)
        navigationItem.titleView = seg
        super.viewDidLoad()
        installTopBar(logo: false)
        NotificationCenter.default.addObserver(self, selector: #selector(storeChanged), name: .storeChanged, object: nil)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if !showChannels && feedIds != subs.map({ $0.authorId }) { reload() }
        SubscriptionsViewController.syncFromYouTube()
    }

    @objc private func segmentChanged() {
        failedNote = nil
        if showChannels {
            table.reloadData()
            updateChannelMessage()
        } else {
            reload()
        }
    }

    @objc private func storeChanged() {
        if showChannels {
            table.reloadData()
            updateChannelMessage()
        }
    }

    private func updateChannelMessage() {
        showMessage(subs.isEmpty ? noSubsText : nil, loading: false)
    }

    private let noSubsText = "Noch keine Abos.\n\nÖffne einen Kanal (über die Suche oder unter einem Video) und tippe auf „Abonnieren“. Abos werden nur auf diesem Gerät gespeichert. Shorts deiner Abos findest du im Shorts-Tab."

    override var emptyMessage: String {
        return subs.isEmpty ? noSubsText : "Keine neuen Videos gefunden."
    }

    override func reload() {
        if showChannels {
            endRefreshing()
            table.reloadData()
            updateChannelMessage()
            return
        }
        super.reload()
    }

    override func fetch(page: Int, done: @escaping (Result<[Video], Error>) -> Void) {
        let list = subs
        feedIds = list.map { $0.authorId }
        if list.isEmpty {
            done(.success([]))
            return
        }
        InnerTube.shared.feeds(list) { [weak self] all, failed in
            if all.isEmpty && !failed.isEmpty {
                done(.failure(APIError.message("Feeds nicht erreichbar (\(failed.count) Kanäle).")))
                return
            }
            self?.failedNote = failed.isEmpty ? nil
                : "\(failed.count) von \(list.count) Kanälen nicht geladen: " + failed.prefix(5).joined(separator: ", ")
                    + (failed.count > 5 ? " …" : "") + " (nach unten ziehen = erneut versuchen)"
            done(.success(all.filter { $0.isShort != true }.sorted { ($0.published ?? 0) > ($1.published ?? 0) }))
        }
    }

    /// Shown above the list when some channels could not be loaded
    private var failedNote: String? {
        didSet {
            guard failedNote != oldValue else { return }
            if let t = failedNote {
                let l = UILabel(frame: CGRect(x: 0, y: 0, width: table.bounds.width, height: 44))
                l.text = t
                l.numberOfLines = 2
                l.font = UIFont.systemFont(ofSize: 12)
                l.textColor = Theme.secondary
                l.textAlignment = .center
                table.tableHeaderView = l
            } else {
                table.tableHeaderView = nil
            }
        }
    }

    // MARK: Abgleich mit YouTube

    /// Signed in: take over the channels subscribed on YouTube by themselves (adds only, at most every 6 h),
    /// so the Abos list is complete without the manual import in the settings.
    static func syncFromYouTube(force: Bool = false) {
        guard Account.isLoggedIn else { return }
        let key = "subsSyncedAt"
        let last = UserDefaults.standard.double(forKey: key)
        guard force || Date().timeIntervalSince1970 - last > 6 * 3600 else { return }
        InnerTube.shared.subscribedChannels { r in
            guard case .success(let list) = r, !list.isEmpty else { return }
            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: key)
            Store.shared.addSubscriptions(list.map { ChannelRef(authorId: $0.authorId, author: $0.author, thumbnail: $0.thumbnail) })
        }
    }

    // MARK: Table (Kanal-Modus)

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return showChannels ? subs.count : super.tableView(tableView, numberOfRowsInSection: section)
    }

    override func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        return showChannels ? ChannelCell.height : super.tableView(tableView, heightForRowAt: indexPath)
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard showChannels else { return super.tableView(tableView, cellForRowAt: indexPath) }
        let c = subs[indexPath.row]
        let cell = tableView.dequeueReusableCell(withIdentifier: ChannelCell.reuse, for: indexPath) as! ChannelCell
        cell.configure(name: c.author, thumbnail: c.thumbnail, subtitle: nil)
        return cell
    }

    override func tableView(_ tableView: UITableView, willDisplay cell: UITableViewCell, forRowAt indexPath: IndexPath) {
        if !showChannels { super.tableView(tableView, willDisplay: cell, forRowAt: indexPath) }
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        guard showChannels else { return super.tableView(tableView, didSelectRowAt: indexPath) }
        tableView.deselectRow(at: indexPath, animated: true)
        let c = subs[indexPath.row]
        openChannel(id: c.authorId, name: c.author)
    }

    override func tableView(_ tableView: UITableView,
                            trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        guard showChannels else {
            return super.tableView(tableView, trailingSwipeActionsConfigurationForRowAt: indexPath)
        }
        let c = subs[indexPath.row]
        let a = UIContextualAction(style: .destructive, title: "Deabonnieren") { _, _, done in
            Store.shared.removeSubscription(c.authorId)
            done(true)
        }
        return UISwipeActionsConfiguration(actions: [a])
    }

    override func tableView(_ tableView: UITableView,
                            leadingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        return showChannels ? nil : super.tableView(tableView, leadingSwipeActionsConfigurationForRowAt: indexPath)
    }
}
