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
    }

    @objc private func segmentChanged() {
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
        let group = DispatchGroup()
        var all: [Video] = []
        var lastError: Error?
        for ch in list {
            group.enter()
            InnerTube.shared.feed(ch.authorId) { r in
                switch r {
                case .success(let list):
                    for original in list where original.isShort != true {
                        var v = original
                        if v.author == nil { v.author = ch.author }
                        if v.authorId == nil { v.authorId = ch.authorId }
                        all.append(v)
                    }
                case .failure(let e):
                    lastError = e
                }
                group.leave()
            }
        }
        group.notify(queue: .main) {
            if all.isEmpty, let e = lastError {
                done(.failure(e))
            } else {
                done(.success(all.sorted { ($0.published ?? 0) > ($1.published ?? 0) }))
            }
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
