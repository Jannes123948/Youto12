import UIKit

/// "Weitere Videos" over the full-screen player (user's picture): title and ✕ at the top, chips
/// (Alle, Von <Kanal>, Ähnlich, Empfehlungen, Kürzlich hochgeladen), big cards from left to right.
final class MoreVideosView: UIView, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    private enum Kind { case all, channel, similar, recommended, recent }

    var onPlay: ((Video) -> Void)?
    var onMenu: ((Video) -> Void)?
    var onClose: (() -> Void)?

    private let current: Video
    private let related: [Video]
    private var chips: [(title: String, kind: Kind)] = []
    private var selected = 0
    private var lists: [Int: [Video]] = [:]
    private var channelVideos: [Video]?
    private let titleLabel = UILabel()
    private let closeButton = UIButton(type: .system)
    private let chipScroll = UIScrollView()
    private var chipButtons: [UIButton] = []
    private let layout = UICollectionViewFlowLayout()
    private var collection: UICollectionView!
    private let message = UILabel()
    private let spinner = UIActivityIndicatorView(style: .white)

    init(current: Video, related: [Video]) {
        self.current = current
        self.related = related.filter { $0.isShort != true && $0.videoId != current.videoId }
        super.init(frame: .zero)
        backgroundColor = UIColor(white: 0, alpha: 0.85)
        chips = [("Alle", .all)]
        if current.authorId != nil { chips.append(("Von " + (current.author ?? "Kanal"), .channel)) }
        chips += [("Ähnlich", .similar), ("Empfehlungen", .recommended), ("Kürzlich hochgeladen", .recent)]
        build()
        select(0)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func build() {
        titleLabel.text = "Weitere Videos"
        titleLabel.font = UIFont.systemFont(ofSize: 20, weight: .medium)
        titleLabel.textColor = .white
        addSubview(titleLabel)
        Icons.set(closeButton, Icons.vec(28, Icons.drawClose))
        closeButton.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)
        addSubview(closeButton)

        chipScroll.showsHorizontalScrollIndicator = false
        addSubview(chipScroll)
        for (i, c) in chips.enumerated() {
            let b = UIButton(type: .custom)
            b.setTitle(c.title, for: .normal)
            b.titleLabel?.font = UIFont.systemFont(ofSize: 15, weight: .medium)
            b.contentEdgeInsets = UIEdgeInsets(top: 0, left: 14, bottom: 0, right: 14)
            b.layer.cornerRadius = 9
            b.tag = i
            b.addTarget(self, action: #selector(chipTapped(_:)), for: .touchUpInside)
            chipScroll.addSubview(b)
            chipButtons.append(b)
        }

        layout.scrollDirection = .horizontal
        layout.minimumLineSpacing = 14
        collection = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collection.backgroundColor = .clear
        collection.showsHorizontalScrollIndicator = false
        collection.dataSource = self
        collection.delegate = self
        collection.register(MoreVideoCard.self, forCellWithReuseIdentifier: MoreVideoCard.reuse)
        addSubview(collection)

        message.textColor = UIColor(white: 0.7, alpha: 1)
        message.font = UIFont.systemFont(ofSize: 15)
        message.textAlignment = .center
        message.numberOfLines = 0
        addSubview(message)
        spinner.hidesWhenStopped = true
        addSubview(spinner)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width, h = bounds.height
        let left = max(20, safeAreaInsets.left + 12), right = max(20, safeAreaInsets.right + 12)
        let top = max(12, safeAreaInsets.top + 6)
        titleLabel.frame = CGRect(x: left, y: top, width: w - left - right - 50, height: 34)
        closeButton.frame = CGRect(x: w - right - 44, y: top - 5, width: 44, height: 44)
        let chipY = titleLabel.frame.maxY + 14
        chipScroll.frame = CGRect(x: 0, y: chipY, width: w, height: 38)
        var x = left
        for b in chipButtons {
            let bw = b.intrinsicContentSize.width
            b.frame = CGRect(x: x, y: 0, width: bw, height: 38)
            x += bw + 10
        }
        chipScroll.contentSize = CGSize(width: x + right - 10, height: 38)
        let listY = chipScroll.frame.maxY + 18
        collection.frame = CGRect(x: 0, y: listY, width: w, height: max(0, h - listY - max(8, safeAreaInsets.bottom)))
        collection.contentInset = UIEdgeInsets(top: 0, left: left, bottom: 0, right: right)
        layout.invalidateLayout()
        message.frame = collection.frame.insetBy(dx: left, dy: 0)
        spinner.center = CGPoint(x: collection.frame.midX, y: collection.frame.midY)
    }

    // MARK: Lists

    private func select(_ i: Int) {
        selected = i
        for (j, b) in chipButtons.enumerated() {
            b.backgroundColor = j == i ? .white : UIColor(white: 1, alpha: 0.16)
            b.setTitleColor(j == i ? .black : .white, for: .normal)
        }
        show()
        if lists[i] == nil { load(i) }
    }

    private func show() {
        let list = lists[selected]
        if list == nil { spinner.startAnimating() } else { spinner.stopAnimating() }
        message.text = list?.isEmpty == true ? "Keine Videos gefunden." : nil
        collection.reloadData()
        if collection.numberOfItems(inSection: 0) > 0 {
            collection.setContentOffset(CGPoint(x: -collection.contentInset.left, y: 0), animated: false)
        }
    }

    private func set(_ i: Int, _ list: [Video]) {
        lists[i] = list.filter { $0.isShort != true && $0.videoId != current.videoId }
        if i == selected { show() }
    }

    private func load(_ i: Int) {
        switch chips[i].kind {
        case .all:
            set(i, related)
        case .similar:
            let other = related.filter { $0.authorId == nil || $0.authorId != current.authorId }
            set(i, other.isEmpty ? related : other)
        case .channel:
            loadChannel { [weak self] list in self?.set(i, list) }
        case .recommended:
            let finish: ([Video]) -> Void = { [weak self] list in DispatchQueue.main.async { self?.set(i, list) } }
            if Account.isLoggedIn {
                InnerTube.shared.home(continuation: nil) { r in
                    if case .success(let p) = r { finish(p.videos) } else { finish([]) }
                }
            } else {
                InnerTube.shared.forYou { r in
                    if case .success(let list) = r { finish(list) } else { finish([]) }
                }
            }
        case .recent:
            // the newest of the related videos (last 60 days), otherwise the channel's newest
            let age: (Video) -> Int = { Fmt.secondsAgo($0.publishedText) ?? Int.max }
            let fresh = related.filter { age($0) <= 60 * 86400 }.sorted { age($0) < age($1) }
            if fresh.count >= 3 { return set(i, fresh) }
            loadChannel { [weak self] list in self?.set(i, fresh + list.filter { v in !fresh.contains { $0.videoId == v.videoId } }) }
        }
    }

    private func loadChannel(_ done: @escaping ([Video]) -> Void) {
        if let c = channelVideos { return done(c) }
        guard let id = current.authorId else { return done([]) }
        InnerTube.shared.channel(id, tab: .videos, continuation: nil) { [weak self] r in
            DispatchQueue.main.async {
                var list: [Video] = []
                if case .success(let (_, page)) = r { list = page.videos }
                self?.channelVideos = list
                done(list)
            }
        }
    }

    @objc private func chipTapped(_ b: UIButton) { select(b.tag) }
    @objc private func closeTapped() { onClose?() }

    // MARK: Collection

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return lists[selected]?.count ?? 0
    }

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout,
                        sizeForItemAt indexPath: IndexPath) -> CGSize {
        let h = max(120, collectionView.bounds.height)
        let thumbH = h - 74
        let width = min(thumbH * 16 / 9, collectionView.bounds.width * 0.42)
        return CGSize(width: max(160, width), height: h)
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: MoreVideoCard.reuse, for: indexPath) as! MoreVideoCard
        guard let list = lists[selected], indexPath.item < list.count else { return cell }
        let v = list[indexPath.item]
        cell.configure(v)
        cell.onMore = { [weak self] in self?.onMenu?(v) }
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard let list = lists[selected], indexPath.item < list.count else { return }
        onPlay?(list[indexPath.item])
    }
}

/// Big card: picture with duration, below channel picture, title, ⋯ and "Kanal · Aufrufe · Datum"
final class MoreVideoCard: UICollectionViewCell {
    static let reuse = "MoreVideoCard"

    private let thumb = RemoteImageView()
    private let duration = PaddedLabel()
    private let avatar = RemoteImageView()
    private let title = UILabel()
    private let meta = UILabel()
    private let more = UIButton(type: .system)
    var onMore: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        thumb.contentMode = .scaleAspectFill
        thumb.clipsToBounds = true
        thumb.layer.cornerRadius = 12
        thumb.backgroundColor = UIColor(white: 0.2, alpha: 1)
        duration.font = UIFont.monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
        duration.textColor = .white
        duration.backgroundColor = UIColor(white: 0, alpha: 0.7)
        duration.layer.cornerRadius = 6
        duration.clipsToBounds = true
        avatar.contentMode = .scaleAspectFill
        avatar.clipsToBounds = true
        avatar.layer.cornerRadius = 18
        avatar.backgroundColor = UIColor(white: 0.3, alpha: 1)
        title.font = UIFont.systemFont(ofSize: 16, weight: .semibold)
        title.textColor = .white
        meta.font = UIFont.systemFont(ofSize: 13)
        meta.textColor = UIColor(white: 0.7, alpha: 1)
        Icons.set(more, Icons.vec(22, Icons.drawMore))
        more.addTarget(self, action: #selector(moreTapped), for: .touchUpInside)
        for v in [thumb, duration, avatar, title, meta, more] as [UIView] { contentView.addSubview(v) }
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = contentView.bounds.width, h = contentView.bounds.height
        let th = h - 74
        thumb.frame = CGRect(x: 0, y: 0, width: w, height: th)
        let ds = duration.intrinsicContentSize
        duration.frame = CGRect(x: w - ds.width - 8, y: th - ds.height - 8, width: ds.width, height: ds.height)
        avatar.frame = CGRect(x: 0, y: th + 14, width: 36, height: 36)
        more.frame = CGRect(x: w - 32, y: th + 8, width: 32, height: 32)
        title.frame = CGRect(x: 46, y: th + 10, width: w - 46 - 34, height: 22)
        meta.frame = CGRect(x: 46, y: title.frame.maxY + 2, width: w - 46, height: 18)
    }

    func configure(_ v: Video) {
        thumb.setURL(v.largeThumbnailURL)
        duration.text = v.lengthSeconds.map { Fmt.duration($0) }
        duration.isHidden = v.lengthSeconds == nil
        avatar.setURL(J.url(v.authorThumb))
        avatar.isHidden = v.authorThumb == nil
        title.text = v.title
        meta.text = [v.author, v.viewText, v.publishedText].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        setNeedsLayout()
    }

    @objc private func moreTapped() { onMore?() }
}
