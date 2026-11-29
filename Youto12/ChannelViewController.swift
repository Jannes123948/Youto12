import UIKit

final class ChannelViewController: VideoListViewController {
    private let channelId: String
    private var name: String
    private var info: ChannelInfo?
    private var continuation: String?
    private let header = ChannelHeaderView(frame: CGRect(x: 0, y: 0, width: 320, height: 88))

    init(channelId: String, name: String) {
        self.channelId = channelId
        self.name = name
        super.init(nibName: nil, bundle: nil)
        title = name
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var pagingEnabled: Bool { return continuation != nil }
    override var emptyMessage: String { return "Dieser Kanal hat keine Videos." }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.largeTitleDisplayMode = .never
        header.frame = CGRect(x: 0, y: 0, width: view.bounds.width, height: 88)
        header.nameLabel.text = name
        header.subscribeButton.addTarget(self, action: #selector(toggleSubscription), for: .touchUpInside)
        table.tableHeaderView = header
        updateButton()
        loadInfo()
        NotificationCenter.default.addObserver(self, selector: #selector(updateButton), name: .storeChanged, object: nil)
    }

    private func loadInfo() {
        Invidious.shared.channel(channelId) { [weak self] r in
            guard let self = self, case .success(let info) = r else { return }
            self.info = info
            if !info.author.isEmpty {
                self.name = info.author
                self.title = info.author
            }
            self.header.nameLabel.text = self.name
            if let n = info.subCount, n > 0 { self.header.subLabel.text = Fmt.number(n) + " Abonnenten" }
            self.header.avatar.setURL(Invidious.shared.absolute(info.thumbnail))
        }
    }

    @objc private func updateButton() {
        header.setSubscribed(Store.shared.isSubscribed(channelId))
    }

    @objc private func toggleSubscription() {
        Store.shared.toggleSubscription(ChannelRef(authorId: channelId, author: name, thumbnail: info?.thumbnail))
    }

    override func fetch(page: Int, done: @escaping (Result<[Video], Error>) -> Void) {
        let cont = page == 1 ? nil : continuation
        let fallbackName = name
        let id = channelId
        Invidious.shared.channelVideos(channelId, page: page, continuation: cont) { [weak self] r in
            switch r {
            case .success(let p):
                self?.continuation = p.continuation
                done(.success(p.videos.map { v in
                    var v = v
                    if v.author == nil { v.author = fallbackName }
                    if v.authorId == nil { v.authorId = id }
                    return v
                }))
            case .failure(let e):
                done(.failure(e))
            }
        }
    }

    // Im eigenen Kanal ergibt „Kanal öffnen“ keinen Sinn
    override func tableView(_ tableView: UITableView,
                            leadingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        return nil
    }
}
