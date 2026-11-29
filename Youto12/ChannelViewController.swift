import UIKit

final class ChannelViewController: VideoListViewController {
    private let channelId: String
    private var name: String
    private var info: ChannelInfo?
    private var continuation: String?
    private let header = ChannelHeaderView(frame: CGRect(x: 0, y: 0, width: 320, height: ChannelHeaderView.height))

    init(channelId: String, name: String) {
        self.channelId = channelId
        self.name = name
        super.init(nibName: nil, bundle: nil)
        title = name
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private var channelTab: InnerTube.ChannelTab { return header.tabs.selectedSegmentIndex == 1 ? .shorts : .videos }

    override var pagingEnabled: Bool { return continuation != nil }
    override var emptyMessage: String {
        return channelTab == .shorts ? "Dieser Kanal hat keine Shorts." : "Dieser Kanal hat keine Videos."
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.largeTitleDisplayMode = .never
        header.frame = CGRect(x: 0, y: 0, width: view.bounds.width, height: ChannelHeaderView.height)
        header.nameLabel.text = name
        header.subscribeButton.addTarget(self, action: #selector(toggleSubscription), for: .touchUpInside)
        header.tabs.addTarget(self, action: #selector(tabChanged), for: .valueChanged)
        table.tableHeaderView = header
        updateButton()
        NotificationCenter.default.addObserver(self, selector: #selector(updateButton), name: .storeChanged, object: nil)
    }

    @objc private func tabChanged() {
        continuation = nil
        videos = []
        table.reloadData()
        reload()
    }

    private func apply(_ info: ChannelInfo) {
        self.info = info
        if !info.author.isEmpty {
            name = info.author
            title = info.author
        }
        header.nameLabel.text = name
        header.subLabel.text = info.subText
        header.avatar.setURL(J.url(info.thumbnail))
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
        InnerTube.shared.channel(channelId, tab: channelTab, continuation: cont) { [weak self] r in
            switch r {
            case .success(let (info, p)):
                if let info = info { self?.apply(info) }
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
