import UIKit
import AVFoundation

// MARK: - Zelle

/// Symbol with a caption below (right column of the Shorts player)
final class ShortActionButton: UIControl {
    let icon = UIImageView()
    let caption = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        icon.tintColor = .white
        icon.contentMode = .scaleAspectFit
        icon.translatesAutoresizingMaskIntoConstraints = false
        caption.font = UIFont.systemFont(ofSize: 13, weight: .semibold)
        caption.textColor = .white
        caption.textAlignment = .center
        caption.adjustsFontSizeToFitWidth = true
        caption.minimumScaleFactor = 0.7
        caption.translatesAutoresizingMaskIntoConstraints = false
        for v in [icon, caption] as [UIView] {
            v.isUserInteractionEnabled = false
            v.layer.shadowColor = UIColor.black.cgColor
            v.layer.shadowOpacity = 0.5
            v.layer.shadowRadius = 2
            v.layer.shadowOffset = CGSize(width: 0, height: 1)
            addSubview(v)
        }
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 68),
            icon.topAnchor.constraint(equalTo: topAnchor),
            icon.centerXAnchor.constraint(equalTo: centerXAnchor),
            icon.widthAnchor.constraint(equalToConstant: 32),
            icon.heightAnchor.constraint(equalToConstant: 32),
            caption.topAnchor.constraint(equalTo: icon.bottomAnchor, constant: 4),
            caption.leadingAnchor.constraint(equalTo: leadingAnchor),
            caption.trailingAnchor.constraint(equalTo: trailingAnchor),
            caption.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func set(_ draw: @escaping () -> Void, _ text: String?, tint: UIColor = .white) {
        icon.image = Icons.vec(32, draw)
        icon.tintColor = tint
        caption.text = text
        caption.isHidden = text == nil
    }

    override var isHighlighted: Bool {
        didSet { alpha = isHighlighted ? 0.5 : 1 }
    }
}

final class ShortCell: UICollectionViewCell {
    static let reuse = "ShortCell"

    let playerLayer = AVPlayerLayer()
    private let thumb = RemoteImageView()
    private let gradient = CAGradientLayer()
    private let topGradient = CAGradientLayer()
    private let titleLabel = UILabel()
    private let channelLabel = UILabel()
    private let avatar = RemoteImageView()
    private let channelSquare = RemoteImageView()
    private let subscribeButton = UIButton(type: .custom)
    private let audioPill = PaddedLabel()
    private let likeButton = ShortActionButton()
    private let commentButton = ShortActionButton()
    private let saveButton = ShortActionButton()
    private let shareButton = ShortActionButton()
    private let downloadButton = ShortActionButton()
    private let spinner = UIActivityIndicatorView(style: .whiteLarge)
    private let messageLabel = UILabel()
    private let pausedIcon = UIImageView(image: Icons.vec(72, Icons.drawPlay))

    var onLike: (() -> Void)?
    var onComments: (() -> Void)?
    var onFavorite: (() -> Void)?
    var onChannel: (() -> Void)?
    var onSubscribe: (() -> Void)?
    var onShare: ((UIView) -> Void)?
    var onAudio: (() -> Void)?
    var onDownload: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.backgroundColor = .black
        contentView.clipsToBounds = true

        thumb.contentMode = .scaleAspectFit
        thumb.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(thumb)

        playerLayer.videoGravity = .resizeAspect
        contentView.layer.addSublayer(playerLayer)

        gradient.colors = [UIColor.clear.cgColor, UIColor(white: 0, alpha: 0.6).cgColor]
        contentView.layer.addSublayer(gradient)
        topGradient.colors = [UIColor(white: 0, alpha: 0.45).cgColor, UIColor.clear.cgColor]
        contentView.layer.addSublayer(topGradient)

        titleLabel.font = UIFont.systemFont(ofSize: 15)
        titleLabel.textColor = .white
        titleLabel.numberOfLines = 2
        channelLabel.font = UIFont.systemFont(ofSize: 16, weight: .semibold)
        channelLabel.textColor = .white
        channelLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        for l in [titleLabel, channelLabel] {
            l.shadowColor = UIColor(white: 0, alpha: 0.6)
            l.shadowOffset = CGSize(width: 0, height: 1)
        }

        audioPill.font = UIFont.systemFont(ofSize: 14, weight: .semibold)
        audioPill.textColor = .white
        audioPill.backgroundColor = UIColor(white: 0.12, alpha: 0.75)
        audioPill.layer.cornerRadius = 6
        audioPill.clipsToBounds = true
        audioPill.insets = UIEdgeInsets(top: 4, left: 9, bottom: 4, right: 9)
        audioPill.isUserInteractionEnabled = true
        audioPill.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(audioTapped)))
        audioPill.isHidden = true

        for (img, r) in [(avatar, CGFloat(18)), (channelSquare, CGFloat(9))] {
            img.contentMode = .scaleAspectFill
            img.clipsToBounds = true
            img.layer.cornerRadius = r
            img.backgroundColor = UIColor(white: 0.3, alpha: 1)
            img.isUserInteractionEnabled = true
            img.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(channelTapped)))
        }
        channelSquare.layer.borderColor = UIColor.white.cgColor
        channelSquare.layer.borderWidth = 2
        channelLabel.isUserInteractionEnabled = true
        channelLabel.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(channelTapped)))

        subscribeButton.titleLabel?.font = UIFont.systemFont(ofSize: 15, weight: .semibold)
        subscribeButton.contentEdgeInsets = UIEdgeInsets(top: 0, left: 14, bottom: 0, right: 14)
        subscribeButton.layer.cornerRadius = 17
        subscribeButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        subscribeButton.addTarget(self, action: #selector(subscribeTapped), for: .touchUpInside)

        likeButton.addTarget(self, action: #selector(likeTapped), for: .touchUpInside)
        commentButton.addTarget(self, action: #selector(commentsTapped), for: .touchUpInside)
        saveButton.addTarget(self, action: #selector(favTapped), for: .touchUpInside)
        shareButton.addTarget(self, action: #selector(shareTapped), for: .touchUpInside)
        downloadButton.addTarget(self, action: #selector(downloadTapped), for: .touchUpInside)
        shareButton.set(Icons.drawShare, "Teilen")
        setDownloaded(false)

        let buttons = UIStackView(arrangedSubviews: [likeButton, commentButton, saveButton, shareButton, downloadButton, channelSquare])
        buttons.axis = .vertical
        buttons.alignment = .center
        buttons.spacing = 16
        buttons.setCustomSpacing(22, after: downloadButton)
        buttons.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(buttons)

        let channelRow = UIStackView(arrangedSubviews: [avatar, channelLabel, subscribeButton])
        channelRow.axis = .horizontal
        channelRow.alignment = .center
        channelRow.spacing = 10
        let pillRow = UIStackView(arrangedSubviews: [audioPill, UIView()])
        pillRow.axis = .horizontal
        let texts = UIStackView(arrangedSubviews: [pillRow, channelRow, titleLabel])
        texts.axis = .vertical
        texts.alignment = .leading
        texts.spacing = 10
        texts.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(texts)

        spinner.translatesAutoresizingMaskIntoConstraints = false
        spinner.hidesWhenStopped = true
        contentView.addSubview(spinner)

        messageLabel.textColor = .white
        messageLabel.font = UIFont.systemFont(ofSize: 15)
        messageLabel.numberOfLines = 0
        messageLabel.textAlignment = .center
        messageLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(messageLabel)

        pausedIcon.tintColor = UIColor(white: 1, alpha: 0.85)
        pausedIcon.isHidden = true
        pausedIcon.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(pausedIcon)

        NSLayoutConstraint.activate([
            thumb.topAnchor.constraint(equalTo: contentView.topAnchor),
            thumb.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            thumb.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            thumb.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            buttons.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -4),
            buttons.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -18),
            avatar.widthAnchor.constraint(equalToConstant: 36),
            avatar.heightAnchor.constraint(equalToConstant: 36),
            channelSquare.widthAnchor.constraint(equalToConstant: 40),
            channelSquare.heightAnchor.constraint(equalToConstant: 40),
            subscribeButton.heightAnchor.constraint(equalToConstant: 34),
            texts.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 14),
            texts.trailingAnchor.constraint(lessThanOrEqualTo: buttons.leadingAnchor, constant: -6),
            channelRow.trailingAnchor.constraint(lessThanOrEqualTo: buttons.leadingAnchor, constant: -6),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: buttons.leadingAnchor, constant: -6),
            texts.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -20),
            spinner.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            messageLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 30),
            messageLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -30),
            messageLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            pausedIcon.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            pausedIcon.centerYAnchor.constraint(equalTo: contentView.centerYAnchor)
        ])
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        playerLayer.frame = contentView.bounds
        let w = contentView.bounds.width
        let h = contentView.bounds.height * 0.4
        gradient.frame = CGRect(x: 0, y: contentView.bounds.height - h, width: w, height: h)
        topGradient.frame = CGRect(x: 0, y: 0, width: w, height: 140)
        CATransaction.commit()
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        playerLayer.player = nil
        setLoading(false)
        showMessage(nil)
        setPaused(false)
        setAudio(nil)
    }

    /// Dubbed audio ("Automatisch synchronisiert" like YouTube) or the language of the playing track; nil = hidden
    func setAudio(_ label: String?) {
        audioPill.text = label
        audioPill.isHidden = label == nil
    }

    func configure(_ v: Video, favorite: Bool, subscribed: Bool) {
        let portrait = v.isShort == true
        thumb.contentMode = portrait ? .scaleAspectFill : .scaleAspectFit
        thumb.setURL(portrait ? v.portraitThumbnailURL : v.largeThumbnailURL)
        titleLabel.text = v.title
        channelLabel.text = v.author ?? ""
        avatar.setURL(J.url(v.authorThumb))
        channelSquare.setURL(J.url(v.authorThumb))
        saveButton.set(favorite ? Icons.drawBookmarkFilled : Icons.drawBookmark, favorite ? "Gespeichert" : "Speichern")
        subscribeButton.isHidden = v.authorId == nil
        setSubscribed(subscribed)
        if likeButton.caption.text == nil { setLike(nil, liked: false) }
        if commentButton.caption.text == nil { setComments(nil) }
    }

    /// Details from YouTube's "next" (handle, avatar, counts)
    func setInfo(handle: String?, avatarURL: String?) {
        if let h = handle { channelLabel.text = h }
        if let a = avatarURL {
            avatar.setURL(J.url(a))
            channelSquare.setURL(J.url(a))
        }
    }

    func setLike(_ count: String?, liked: Bool) {
        likeButton.set(liked ? Icons.drawHeartFilled : Icons.drawHeart, count ?? "Mag ich",
                       tint: liked ? Theme.accent : .white)
    }

    func setComments(_ count: String?) {
        commentButton.set(Icons.drawComment, count ?? "Anzeigen")
    }

    func setSubscribed(_ on: Bool) {
        subscribeButton.setTitle(on ? "Abonniert" : "Abonnieren", for: .normal)
        subscribeButton.setTitleColor(on ? .white : .black, for: .normal)
        subscribeButton.backgroundColor = on ? UIColor(white: 1, alpha: 0.25) : .white
    }

    /// Fill the screen with portrait videos (like Shorts), show landscape videos in full.
    func setFill(_ fill: Bool) {
        playerLayer.videoGravity = fill ? .resizeAspectFill : .resizeAspect
    }

    func setLoading(_ on: Bool) {
        if on { spinner.startAnimating() } else { spinner.stopAnimating() }
    }

    func showMessage(_ text: String?) {
        messageLabel.text = text
        messageLabel.isHidden = text == nil
    }

    func setPaused(_ paused: Bool) {
        pausedIcon.isHidden = !paused
    }

    @objc private func likeTapped() { onLike?() }
    @objc private func commentsTapped() { onComments?() }
    @objc private func favTapped() { onFavorite?() }
    @objc private func channelTapped() { onChannel?() }
    @objc private func subscribeTapped() { onSubscribe?() }
    @objc private func shareTapped() { onShare?(shareButton) }
    @objc private func audioTapped() { onAudio?() }
    @objc private func downloadTapped() { onDownload?() }

    /// downloaded: tick in green, same look as the other buttons
    func setDownloaded(_ done: Bool) {
        downloadButton.set(done ? Icons.drawCheck : Icons.drawDownload, done ? "Geladen" : "Download",
                           tint: done ? UIColor(red: 0.3, green: 0.85, blue: 0.4, alpha: 1) : .white)
    }
}

// MARK: - Shorts-Player

/// Vertical Shorts player. As a tab: "Discover" (shorts search across topics) and "Subscriptions" (shorts from your subscribed channels).
/// Opened from a list: plays exactly those shorts.
final class ShortsViewController: UIViewController, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout,
    UIGestureRecognizerDelegate {
    private enum Mode { case feed, fixed }

    static let topics = ["shorts", "lustig", "tiere", "musik", "gaming", "fußball", "kochen", "comedy",
                                 "lifehacks", "autos", "kunst", "tanzen"]

    private let mode: Mode
    private let seg = UISegmentedControl(items: ["Entdecken", "Abos"])
    private let layout = UICollectionViewFlowLayout()
    private var collection: UICollectionView!
    private var items: [Video] = []
    private var startIndex = 0
    /// Player of the current Short. Swapped for an already buffered one when the next Short was prepared.
    private var player = AVPlayer() {
        didSet { observePlayer() }
    }
    private var loader: HLSLoader?
    private var current = -1
    private var generation = 0
    private var feedGeneration = 0
    private var topicIndex = 0
    private var continuations: [String: String] = [:]
    private var homeContinuation: String?
    private var homeExhausted = false
    private var loadingMore = false
    private var isVisible = false
    private var lastSize = CGSize.zero
    private var endObserver: NSObjectProtocol?
    private var watchdog: DispatchWorkItem?
    private var statusObservation: NSKeyValueObservation?
    private var playingObservation: NSKeyValueObservation?
    private var attemptLog: [String] = []
    private var loadToken = 0
    /// Prepared stream data of the next Shorts (player request + playlists), so swiping starts quickly
    /// preloaded stream data, key "<videoId>#<step>"
    private var prepared: [String: (Date, VideoDetails)] = [:]
    private var preparing = Set<String>()
    /// Source step that last worked; new Shorts start there and are preloaded with it
    private var workingStep = 0 {
        didSet { workingStepSince = Date() }
    }
    private var workingStepSince = Date()
    private static let preloadCount = 4
    /// The next Shorts that already have their own paused, buffering player (first picture visible while swiping)
    private struct Ready {
        let player: AVPlayer
        let loader: HLSLoader?
        let details: VideoDetails
        let made: Date
    }
    private var ready: [String: Ready] = [:]
    private static let readyCount = 2
    /// Topics in random order (new order every time the feed is loaded fresh)
    private var topicOrder = ShortsViewController.topics.shuffled()
    private var refreshPending = false
    /// Likes, comments, handle per Short (YouTube "next"), and what the user liked here
    private var infos: [String: InnerTube.NextInfo] = [:]
    private var infoLoading = Set<String>()
    private var likedIds = Set<String>()
    private var unlikedIds = Set<String>()
    /// what plays now (quality menu, stream info)
    private var currentDetails: VideoDetails?
    private var currentLabel: String?
    private var currentStep = 0
    private var speed: Float = 1
    /// Shorts over 55 s start on Android at once; the source for the full length (Pi/③) loads alongside
    /// and takes over at 40 s (Android stops after about a minute without PO token)
    private var longUpgrade: (gen: Int, details: VideoDetails)?
    private let topBar = UIView()
    private let progressTrack = UIView()
    private let progressFill = UIView()
    private var progressTimer: Timer?

    init() {
        mode = .feed
        super.init(nibName: nil, bundle: nil)
    }

    init(videos: [Video], start: Int) {
        mode = .fixed
        super.init(nibName: nil, bundle: nil)
        items = videos
        startIndex = start
        hidesBottomBarWhenPushed = true
        title = "Shorts"
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit {
        if let o = endObserver { NotificationCenter.default.removeObserver(o) }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        navigationItem.largeTitleDisplayMode = .never

        layout.scrollDirection = .vertical
        layout.minimumLineSpacing = 0
        layout.minimumInteritemSpacing = 0
        collection = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collection.backgroundColor = .black
        collection.isPagingEnabled = true
        collection.showsVerticalScrollIndicator = false
        collection.contentInsetAdjustmentBehavior = .never
        collection.dataSource = self
        collection.delegate = self
        collection.register(ShortCell.self, forCellWithReuseIdentifier: ShortCell.reuse)
        collection.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(collection)
        let guide = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            collection.topAnchor.constraint(equalTo: view.topAnchor),
            collection.bottomAnchor.constraint(equalTo: guide.bottomAnchor),
            collection.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collection.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
        // tap = pause, double tap = like with a big heart (like YouTube). Taps on buttons stay with the buttons
        // (user: liking or subscribing paused the Short).
        let double = UITapGestureRecognizer(target: self, action: #selector(doubleTapped(_:)))
        double.numberOfTapsRequired = 2
        double.delegate = self
        collection.addGestureRecognizer(double)
        let single = UITapGestureRecognizer(target: self, action: #selector(togglePause))
        single.delegate = self
        single.require(toFail: double)
        collection.addGestureRecognizer(single)
        installOverlay(guide)

        observePlayer()
        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: nil,
                                                             queue: .main) { [weak self] n in
            guard let self = self, let item = n.object as? AVPlayerItem, item == self.player.currentItem else { return }
            self.player.seek(to: .zero)
            if self.isVisible { self.playCurrent() }
        }

        if mode == .feed {
            seg.selectedSegmentIndex = 0
            seg.addTarget(self, action: #selector(segmentChanged), for: .valueChanged)
            NotificationCenter.default.addObserver(self, selector: #selector(segmentChanged), name: .accountChanged, object: nil)
            NotificationCenter.default.addObserver(self, selector: #selector(feedRefresh(_:)), name: .feedRefresh, object: nil)
            loadFeed(reset: true)
        }
    }

    /// Top: back (opened from a list) or Entdecken/Abos, search and ⋯ over the video; thin progress bar at the bottom
    private func installOverlay(_ guide: UILayoutGuide) {
        topBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(topBar)
        let back = UIButton(type: .system)
        Icons.set(back, Icons.vec(28, Icons.drawBack))
        back.addTarget(self, action: #selector(backTapped), for: .touchUpInside)
        back.isHidden = mode == .feed
        let search = UIButton(type: .system)
        Icons.set(search, Icons.vec(28, Icons.drawSearch))
        search.addTarget(self, action: #selector(searchTapped), for: .touchUpInside)
        let more = UIButton(type: .system)
        Icons.set(more, Icons.vec(28, Icons.drawMore))
        more.addTarget(self, action: #selector(moreTapped), for: .touchUpInside)
        for b in [back, search, more] {
            b.translatesAutoresizingMaskIntoConstraints = false
            b.layer.shadowColor = UIColor.black.cgColor
            b.layer.shadowOpacity = 0.4
            b.layer.shadowRadius = 2
            topBar.addSubview(b)
            b.widthAnchor.constraint(equalToConstant: 44).isActive = true
            b.heightAnchor.constraint(equalToConstant: 44).isActive = true
            b.centerYAnchor.constraint(equalTo: topBar.centerYAnchor).isActive = true
        }
        seg.tintColor = .white
        if #available(iOS 13.0, *) { seg.overrideUserInterfaceStyle = .dark }
        seg.isHidden = mode != .feed
        seg.translatesAutoresizingMaskIntoConstraints = false
        topBar.addSubview(seg)
        NSLayoutConstraint.activate([
            topBar.topAnchor.constraint(equalTo: guide.topAnchor),
            topBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            topBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            topBar.heightAnchor.constraint(equalToConstant: 50),
            back.leadingAnchor.constraint(equalTo: topBar.leadingAnchor, constant: 6),
            more.trailingAnchor.constraint(equalTo: topBar.trailingAnchor, constant: -8),
            search.trailingAnchor.constraint(equalTo: more.leadingAnchor, constant: -6),
            seg.centerXAnchor.constraint(equalTo: topBar.centerXAnchor),
            seg.centerYAnchor.constraint(equalTo: topBar.centerYAnchor)
        ])

        progressTrack.backgroundColor = UIColor(white: 1, alpha: 0.3)
        progressFill.backgroundColor = .white
        progressTrack.translatesAutoresizingMaskIntoConstraints = false
        progressTrack.isUserInteractionEnabled = false
        view.addSubview(progressTrack)
        progressTrack.addSubview(progressFill)
        NSLayoutConstraint.activate([
            progressTrack.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            progressTrack.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            progressTrack.bottomAnchor.constraint(equalTo: guide.bottomAnchor),
            progressTrack.heightAnchor.constraint(equalToConstant: 2)
        ])
    }

    override var preferredStatusBarStyle: UIStatusBarStyle { return .lightContent }

    @objc private func backTapped() { navigationController?.popViewController(animated: true) }

    @objc private func searchTapped() {
        navigationController?.pushViewController(SearchViewController(), animated: true)
    }

    /// every 0.25 s: progress bar; long Shorts switch to the full-length source in time
    private func tick() {
        guard let item = player.currentItem else {
            progressFill.frame = .zero
            return
        }
        let t = item.currentTime().seconds
        let d = item.duration.seconds
        let w = progressTrack.bounds.width
        let f = d.isFinite && d > 0 && t.isFinite ? CGFloat(min(1, max(0, t / d))) : 0
        progressFill.frame = CGRect(x: 0, y: 0, width: w * f, height: 2)
        if let u = longUpgrade, u.gen == generation, t >= 40 { applyLongUpgrade() }
    }

    private func applyLongUpgrade() {
        guard let u = longUpgrade, u.gen == generation, current >= 0 else { return }
        longUpgrade = nil
        let opts = Streams.options(for: u.details)
        guard let o = opts.first(where: { !$0.audioOnly }) else { return }
        switchStream(u.details, o)
    }

    /// Same Short, other stream (quality, or the full-length source), at the same position
    private func switchStream(_ d: VideoDetails, _ o: StreamOption) {
        guard current >= 0 else { return }
        let t = player.currentTime()
        let (item, hlsLoader) = Streams.makeItem(o, d)
        loader = hlsLoader
        player.replaceCurrentItem(with: item)
        if t.seconds > 0.5 { player.seek(to: t, toleranceBefore: .zero, toleranceAfter: .zero) }
        if isVisible { playCurrent() }
        currentDetails = d
        currentLabel = o.label
        watch(item, i: current, gen: generation, step: currentStep, source: d.sourceName)
    }

    private func playCurrent() {
        player.play()
        if speed != 1 { player.rate = speed }
    }

    // MARK: ⋯ menu (quality, audio, speed …)

    @objc private func moreTapped() {
        guard current >= 0, current < items.count else { return }
        let v = items[current]
        var list: [MenuEntry] = []
        if let d = currentDetails {
            let opts = Streams.options(for: d).filter { !$0.audioOnly }
            if opts.count > 1 {
                list.append(MenuEntry.sub("Qualität", icon: "⚙", detail: currentLabel) { [weak self] in
                    ("Qualität", opts.map { o in
                        MenuEntry(o.label, checked: o.label == self?.currentLabel) { self?.switchStream(d, o) }
                    })
                })
            }
        }
        list.append(MenuEntry("Tonspur / Sprache", icon: "🔊",
                              detail: ShortsViewController.choiceLabel(AudioTracks.override(for: v.videoId))) { [weak self] in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self?.chooseAudio() }
        })
        list.append(MenuEntry.sub("Geschwindigkeit", icon: "⏱", detail: Fmt.speed(speed)) { [weak self] in
            ("Geschwindigkeit", [0.5, 0.75, 1, 1.25, 1.5, 2].map { (r: Float) in
                MenuEntry(Fmt.speed(r), checked: r == self?.speed) {
                    self?.speed = r
                    if self?.player.rate ?? 0 > 0 { self?.player.rate = r }
                }
            })
        })
        list.append(MenuEntry("Herunterladen", icon: "⬇") { [weak self] in
            var item = v
            item.isShort = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self?.showDownloadMenu(item) }
        })
        if let id = v.authorId {
            list.append(MenuEntry("Kanal öffnen", icon: "👤") { [weak self] in
                self?.openChannel(id: id, name: v.author ?? "")
            })
        }
        list.append(MenuEntry("Stream-Infos", icon: "ℹ︎") { [weak self] in
            guard let self = self else { return }
            var text = (self.currentDetails?.sourceName ?? "–") + "\nQualität: " + (self.currentLabel ?? "–")
            if !self.attemptLog.isEmpty { text += "\n\nVorher versucht:\n" + self.attemptLog.joined(separator: "\n") }
            if let ev = self.player.currentItem?.errorLog()?.events.last {
                text += "\n\nLetzter Fehler: HTTP \(ev.errorStatusCode) \(ev.errorComment ?? "")"
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.showAlert("Stream-Infos", text) }
        })
        presentMenu(list)
    }

    // MARK: Likes, comments, channel

    private func loadInfo(_ id: String) {
        guard infos[id] == nil, !infoLoading.contains(id) else { return }
        infoLoading.insert(id)
        InnerTube.shared.next(id) { [weak self] r in
            guard let self = self else { return }
            self.infoLoading.remove(id)
            guard case .success(let n) = r else { return }
            self.infos[id] = n
            if let i = self.items.firstIndex(where: { $0.videoId == id }) {
                if self.items[i].authorThumb == nil, let t = n.ownerThumb { self.items[i].authorThumb = t }
                if let c = self.collection.cellForItem(at: IndexPath(item: i, section: 0)) as? ShortCell {
                    self.applyInfo(c, id)
                }
            }
        }
    }

    private func isLiked(_ id: String) -> Bool {
        if likedIds.contains(id) { return true }
        if unlikedIds.contains(id) { return false }
        return infos[id]?.likeStatus == "LIKE"
    }

    private func applyInfo(_ c: ShortCell, _ id: String) {
        let n = infos[id]
        let liked = isLiked(id)
        c.setLike(liked ? (n?.likeTextLiked ?? n?.likeText) : n?.likeText, liked: liked)
        c.setComments(n?.commentCount)
        c.setInfo(handle: n?.handle, avatarURL: n?.ownerThumb)
    }

    private func toggleLike(_ i: Int) {
        guard i < items.count else { return }
        guard Account.isLoggedIn else {
            return showAlert("Anmelden", "Zum Liken melde dich mit Google an: Mediathek → ⚙ → „Mit Google anmelden“.")
        }
        let id = items[i].videoId
        let was = isLiked(id)
        InnerTube.shared.like(id, remove: was) { [weak self] ok in
            guard let self = self else { return }
            guard ok else { return self.showAlert("Fehler", "„Mag ich“ konnte nicht gesetzt werden.") }
            if was { self.likedIds.remove(id); self.unlikedIds.insert(id) } else { self.unlikedIds.remove(id); self.likedIds.insert(id) }
            if let j = self.items.firstIndex(where: { $0.videoId == id }), let c = self.visibleCell(j) { self.applyInfo(c, id) }
        }
    }

    private func showComments(_ i: Int) {
        guard i < items.count else { return }
        let id = items[i].videoId
        let open: () -> Void = { [weak self] in
            guard let self = self else { return }
            self.presentSheet(title: "Kommentare",
                              content: CommentsViewController(initial: [], token: self.infos[id]?.commentsToken, videoId: id))
        }
        if infos[id] != nil { return open() }
        InnerTube.shared.next(id) { [weak self] r in
            if case .success(let n) = r { self?.infos[id] = n }
            open()
        }
    }

    private func toggleSubscription(_ i: Int) {
        guard i < items.count, let id = items[i].authorId else { return }
        let v = items[i]
        let on = Store.shared.toggleSubscription(ChannelRef(authorId: id, author: v.author ?? "",
                                                            thumbnail: infos[v.videoId]?.ownerThumb ?? v.authorThumb))
        for case let c as ShortCell in collection.visibleCells {
            if let p = collection.indexPath(for: c), p.item < items.count, items[p.item].authorId == id { c.setSubscribed(on) }
        }
    }

    private func observePlayer() {
        player.actionAtItemEnd = .none
        player.appliesMediaSelectionCriteriaAutomatically = false
        // Spinner bis das Bild wirklich läuft
        playingObservation = player.observe(\.timeControlStatus, options: [.new]) { [weak self] p, _ in
            guard p.timeControlStatus == .playing else { return }
            DispatchQueue.main.async {
                guard let self = self, self.current >= 0, p === self.player else { return }
                let cell = self.visibleCell(self.current)
                cell?.setLoading(false)
                cell?.showMessage(nil)
            }
        }
    }

    /// After a long break or a long video: new Shorts (while watching Shorts only when asked to do it right away)
    @objc private func feedRefresh(_ n: Notification) {
        if (n.userInfo?["now"] as? Bool) == true || !isVisible {
            refreshPending = false
            if seg.selectedSegmentIndex == 0 { loadFeed(reset: true) }
        } else {
            refreshPending = true
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        if collection.bounds.size != lastSize {
            lastSize = collection.bounds.size
            layout.invalidateLayout()
            if current >= 0 && current < items.count {
                collection.layoutIfNeeded()
                collection.scrollToItem(at: IndexPath(item: current, section: 0), at: .top, animated: false)
            }
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
        tabBarController?.setNeedsStatusBarAppearanceUpdate()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        tabBarController?.setNeedsStatusBarAppearanceUpdate()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        isVisible = true
        tabBarController?.setNeedsStatusBarAppearanceUpdate()
        progressTimer?.invalidate()
        progressTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in self?.tick() }
        PlayerManager.shared.player.pause()
        NotificationCenter.default.post(name: .pauseMainPlayer, object: nil)
        if refreshPending && mode == .feed && seg.selectedSegmentIndex == 0 {
            refreshPending = false
            loadFeed(reset: true)
            return
        }
        if current >= 0 { preload(after: current) }
        if mode == .fixed && current < 0 && !items.isEmpty {
            collection.layoutIfNeeded()
            let i = min(startIndex, items.count - 1)
            collection.scrollToItem(at: IndexPath(item: i, section: 0), at: .top, animated: false)
            activate(i)
        } else if current >= 0 && player.currentItem != nil {
            playCurrent()
            visibleCell(current)?.setPaused(false)
        } else if current < 0 && !items.isEmpty {
            activate(0)
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        isVisible = false
        progressTimer?.invalidate()
        progressTimer = nil
        navigationController?.setNavigationBarHidden(false, animated: animated)
        player.pause()
        // the buffered players of the next Shorts are made again when the tab comes back (data stays prepared)
        dropReady()
        if isMovingFromParent {
            player.replaceCurrentItem(with: nil)
            loader = nil
        }
    }

    private func dropReady(except keep: Set<String> = []) {
        for (k, r) in ready where !keep.contains(k) {
            r.player.pause()
            r.player.replaceCurrentItem(with: nil)
            for case let c as ShortCell in collection.visibleCells where c.playerLayer.player === r.player {
                c.playerLayer.player = nil
            }
            ready[k] = nil
        }
    }

    // MARK: Laden

    @objc private func segmentChanged() {
        loadFeed(reset: true)
    }

    private func showMessage(_ text: String?, loading: Bool) {
        if text == nil && !loading {
            collection.backgroundView = nil
        } else {
            collection.backgroundView = MessageView(message: text, loading: loading)
        }
    }

    private func loadFeed(reset: Bool) {
        guard mode == .feed else { return }
        if !reset && (loadingMore || seg.selectedSegmentIndex == 1) { return }
        if reset {
            feedGeneration += 1
            generation += 1
            items = []
            current = -1
            continuations = [:]
            homeContinuation = nil
            homeExhausted = false
            topicOrder = ShortsViewController.topics.shuffled()
            topicIndex = 0
            player.replaceCurrentItem(with: nil)
            loader = nil
            dropReady()
            prepared = [:]
            collection.reloadData()
            showMessage(nil, loading: true)
        }
        let fg = feedGeneration
        loadingMore = true
        let finish: (Result<[Video], Error>) -> Void = { [weak self] r in
            guard let self = self, fg == self.feedGeneration else { return }
            self.loadingMore = false
            switch r {
            case .success(let new):
                let known = Set(self.items.map { $0.videoId })
                let unknown = new.filter { !known.contains($0.videoId) }
                // Discover: Shorts already seen or watched are left out (unless there is nothing else);
                // subscriptions stay sorted by date
                let add = self.seg.selectedSegmentIndex == 0 ? Store.shared.fresh(unknown, dropSeen: true) : unknown
                let wasEmpty = self.items.isEmpty
                self.items += add
                self.collection.reloadData()
                if self.items.isEmpty {
                    let subs = self.seg.selectedSegmentIndex == 1
                    self.showMessage(subs
                        ? (Store.shared.subscriptions.isEmpty
                            ? "Noch keine Abos. Abonniere Kanäle, dann erscheinen hier ihre Shorts."
                            : "Deine Abos haben in letzter Zeit keine Shorts hochgeladen.")
                        : "Keine Shorts gefunden.", loading: false)
                } else {
                    self.showMessage(nil, loading: false)
                }
                if wasEmpty && !self.items.isEmpty {
                    self.collection.setContentOffset(.zero, animated: false)
                    self.activate(0)
                }
            case .failure(let e):
                if self.items.isEmpty {
                    self.showMessage("Fehler: \(e.localizedDescription)\n\nOben erneut auf den Reiter tippen.", loading: false)
                }
            }
        }
        if seg.selectedSegmentIndex == 1 {
            subscriptionShorts(finish)
        } else {
            discover(finish)
        }
    }

    private func discover(_ finish: @escaping (Result<[Video], Error>) -> Void) {
        // Logged in: shorts from your personalized YouTube home page, topic shorts only as a supplement
        if Account.isLoggedIn && !homeExhausted {
            InnerTube.shared.home(continuation: homeContinuation) { [weak self] r in
                guard let self = self else { return }
                var shorts: [Video] = []
                if case .success(let p) = r {
                    shorts = p.videos.filter { $0.isShort == true }
                    self.homeContinuation = p.continuation
                    if p.continuation == nil { self.homeExhausted = true }
                } else {
                    self.homeExhausted = true
                }
                if shorts.count >= 4 {
                    finish(.success(shorts))
                } else {
                    self.discoverTopic { r2 in
                        switch r2 {
                        case .success(let more): finish(.success(shorts + more))
                        case .failure(let e): shorts.isEmpty ? finish(.failure(e)) : finish(.success(shorts))
                        }
                    }
                }
            }
            return
        }
        discoverTopic(finish)
    }

    private func discoverTopic(_ finish: @escaping (Result<[Video], Error>) -> Void) {
        let topic = topicOrder[topicIndex % topicOrder.count]
        topicIndex += 1
        InnerTube.shared.search(topic, kind: .shorts, continuation: continuations[topic]) { [weak self] r in
            switch r {
            case .success(let page):
                self?.continuations[topic] = page.continuation
                finish(.success(page.videos.shuffled()))
            case .failure(let e):
                finish(.failure(e))
            }
        }
    }

    private func subscriptionShorts(_ finish: @escaping (Result<[Video], Error>) -> Void) {
        let subs = Store.shared.subscriptions
        if subs.isEmpty {
            finish(.success([]))
            return
        }
        InnerTube.shared.feeds(subs) { all, failed in
            if all.isEmpty && !failed.isEmpty {
                finish(.failure(APIError.message("Feeds nicht erreichbar (\(failed.count) Kanäle).")))
            } else {
                finish(.success(all.filter { $0.isShort == true }.sorted { ($0.published ?? 0) > ($1.published ?? 0) }))
            }
        }
    }

    // MARK: Abspielen

    private func visibleCell(_ i: Int) -> ShortCell? {
        return collection.cellForItem(at: IndexPath(item: i, section: 0)) as? ShortCell
    }

    private func activate(_ i: Int) {
        guard i >= 0, i < items.count, i != current else { return }
        current = i
        generation += 1
        let gen = generation
        player.pause()
        player.replaceCurrentItem(with: nil)
        loader = nil
        // only the old player leaves its cell; prepared players keep showing their first picture
        for case let c as ShortCell in collection.visibleCells {
            if c.playerLayer.player === player { c.playerLayer.player = nil }
            c.setPaused(false)
        }
        if mode == .feed { Store.shared.markShown([items[i].videoId]) }
        longUpgrade = nil
        currentDetails = nil
        currentLabel = nil
        progressFill.frame = .zero
        loadInfo(items[i].videoId)
        if i + 1 < items.count { loadInfo(items[i + 1].videoId) }
        visibleCell(i)?.setLoading(true)
        attemptLog = []
        // a fallback source (YouTube-HLS or MP4) cannot be preloaded: after a minute try the first one again
        if workingStep > 0 && Date().timeIntervalSince(workingStepSince) > 60 { workingStep = 0 }
        load(i, gen: gen, step: workingStep)
        if mode == .feed && i >= items.count - 4 { loadFeed(reset: false) }
    }

    /// Steps see `fetch`: 0 Android client (own HLS), 1 normal path, 2 Android MP4 360p.
    private func load(_ i: Int, gen: Int, step: Int) {
        guard i < items.count else { return }
        let v = items[i]
        loadToken += 1
        let token = loadToken
        let key = v.videoId + "#\(step)"
        // already buffering in its own player: take that player over (starts at once)
        if let r = ready.removeValue(forKey: key), let item = r.player.currentItem, item.status != .failed,
           Date().timeIntervalSince(r.made) < 3 * 3600 {
            prepared[key] = nil
            item.preferredForwardBufferDuration = 0     // while playing: buffer as AVPlayer likes
            player = r.player
            loader = r.loader
            started(i, gen: gen, step: step, d: r.details, item: item)
            return
        }
        // no answer at all: next source after 10 s (was 20 s – user: Shorts take about 20 s)
        let timeout = DispatchWorkItem { [weak self] in
            guard let self = self, gen == self.generation, token == self.loadToken else { return }
            self.loadToken += 1
            self.tryNext(i, gen: gen, step: step, why: "Quelle \(step + 1): keine Antwort (Zeitüberschreitung)")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 10, execute: timeout)
        let handler: (Result<VideoDetails, Error>) -> Void = { [weak self] r in
            timeout.cancel()
            guard let self = self, gen == self.generation, token == self.loadToken, i < self.items.count else { return }
            switch r {
            case .success(let d):
                if let m = d.master, m.startLabel == nil { m.preferStart(maxHeight: 720) }
                let opts = Streams.options(for: d)
                guard let o = opts.first(where: { !$0.audioOnly }) ?? opts.first else {
                    self.tryNext(i, gen: gen, step: step, why: "\(d.sourceName): keine abspielbaren Streams")
                    return
                }
                let (item, hlsLoader) = Streams.makeItem(o, d)
                self.loader = hlsLoader
                self.player.replaceCurrentItem(with: item)
                self.started(i, gen: gen, step: step, d: d, item: item, label: o.label)
            case .failure(let e):
                self.tryNext(i, gen: gen, step: step, why: e.localizedDescription)
            }
        }
        if let entry = prepared.removeValue(forKey: key), Date().timeIntervalSince(entry.0) < 3 * 3600 {
            DispatchQueue.main.async { handler(.success(entry.1)) }
        } else {
            ShortsViewController.fetch(v.videoId, step: step, done: handler)
        }
    }

    /// The current player has the item of Short `i`: show it, play, remember, prepare the next ones.
    private func started(_ i: Int, gen: Int, step: Int, d: VideoDetails, item: AVPlayerItem, label: String? = nil) {
        currentDetails = d
        currentLabel = label ?? Streams.options(for: d).first(where: { !$0.audioOnly })?.label
        currentStep = step
        // long Short on the Android source: fetch the full-length source alongside (before: waited for it = slow start)
        longUpgrade = nil
        if step == 0, d.offlineURL == nil, (d.video.lengthSeconds ?? 0) > 55, d.sourceName.contains("Android") {
            let id = items[i].videoId
            _ = ShortsViewController.longSource(id) { [weak self] r in
                guard let self = self, gen == self.generation, case .success(let full) = r else { return }
                self.longUpgrade = (gen, full)
            }
        }
        let cell = visibleCell(i)
        cell?.setFill(d.master?.isPortrait ?? (items[i].isShort == true))
        cell?.playerLayer.player = player
        if isVisible { playCurrent() }
        var h = items[i]
        if h.author == nil { h.author = d.video.author }
        if h.authorId == nil { h.authorId = d.video.authorId }
        if h.title.isEmpty { h.title = d.video.title }
        h.isShort = true
        items[i] = h
        if let c = cell {
            c.configure(h, favorite: Store.shared.isFavorite(h.videoId), subscribed: Store.shared.isSubscribed(h.authorId))
            applyInfo(c, h.videoId)
        }
        if step == 0 { Store.shared.addHistory(h) }
        watch(item, i: i, gen: gen, step: step, source: d.sourceName)
        preload(after: i)
    }

    /// Order of the sources for Shorts. Step 0 = Android client with our own HLS through the local proxy:
    /// Android-VR refuses all Shorts anyway, and only our own HLS lets us preload the first 10 s into the proxy.
    /// Step 1 = the normal path (never the web player), step 2 = Android client MP4 360p.
    private static func fetch(_ id: String, step: Int, done: @escaping (Result<VideoDetails, Error>) -> Void) {
        // downloaded: the file (also without internet)
        if Downloads.shared.item(id) != nil { return InnerTube.shared.player(id, done: done) }
        switch step {
        case 0:
            // Android starts at once; longer Shorts get their full-length source while playing (`longUpgrade`)
            InnerTube.shared.playerAlternative(id, step: 1, done: done)
        case 1: InnerTube.shared.player(id, forShorts: true, done: done)
        default: InnerTube.shared.playerAlternative(id, step: 2, done: done)
        }
    }

    /// Source for Shorts longer than a minute; false if there is none (no Pi, not signed in).
    private static func longSource(_ id: String, done: @escaping (Result<VideoDetails, Error>) -> Void) -> Bool {
        let main: (Result<VideoDetails, Error>) -> Void = { r in DispatchQueue.main.async { done(r) } }
        let way = Settings.streamSource
        if ServerCheck.reachable && (way == .auto || way == .server) {
            InnerTube.shared.serverPlayer(id, done: main)
            return true
        }
        if Account.isLoggedIn && (way == .auto || way == .potoken) {
            InnerTube.shared.poTokenPlayer(id, done: main)
            return true
        }
        return false
    }

    /// Loads the next Shorts in advance (at most 4 ahead): stream data + the first 10 s into the proxy's memory;
    /// the next 2 also get their own paused player that buffers already and shows the first picture.
    /// (Up to 0.2.2 only the data and the 10 s were ready – AVPlayer itself still started from zero after the swipe.)
    private func preload(after i: Int) {
        guard i >= 0, i < items.count else { return }
        let keep = Set(items[max(0, i - 1)..<min(items.count, i + 1 + ShortsViewController.preloadCount)].map { $0.videoId })
        prepared = prepared.filter { keep.contains(ShortsViewController.videoId(ofKey: $0.key)) }
        let soon = Set(items[min(items.count, i + 1)..<min(items.count, i + 1 + ShortsViewController.readyCount)].map { $0.videoId })
        dropReady(except: Set(ready.keys.filter { soon.contains(ShortsViewController.videoId(ofKey: $0)) }))
        guard i + 1 < items.count, isVisible else { return }
        let step = workingStep
        for j in (i + 1)...min(i + ShortsViewController.preloadCount, items.count - 1) {
            let id = items[j].videoId
            let key = id + "#\(step)"
            if ready[key] != nil { continue }
            if prepared[key] != nil {
                if j <= i + ShortsViewController.readyCount { makeReady(key, at: j) }
                continue
            }
            if preparing.contains(key) { continue }
            preparing.insert(key)
            ShortsViewController.fetch(id, step: step) { [weak self] r in
                guard let self = self else { return }
                self.preparing.remove(key)
                guard case .success(let d) = r, d.master != nil || d.muxedURL != nil || d.hlsURL != nil
                    || d.offlineURL != nil else { return }
                // load the first 10 seconds into memory already
                if let m = d.master {
                    m.preferStart(maxHeight: 720)
                    LocalProxy.shared.preload(m.firstSegmentURLs(seconds: 10))
                }
                self.prepared[key] = (Date(), d)
                // still one of the next two? then a buffering player right away
                if self.isVisible, let jj = self.items.firstIndex(where: { $0.videoId == id }),
                   jj > self.current, jj <= self.current + ShortsViewController.readyCount {
                    self.makeReady(key, at: jj)
                }
            }
        }
    }

    private static func videoId(ofKey key: String) -> String {
        return String(key.split(separator: "#").first ?? "")
    }

    /// Paused player for a prepared Short: AVPlayer loads and buffers its item while paused,
    /// and the cell already shows the first picture during the swipe.
    private func makeReady(_ key: String, at j: Int) {
        guard ready[key] == nil, let d = prepared[key]?.1, j < items.count else { return }
        let opts = Streams.options(for: d)
        guard let o = opts.first(where: { !$0.audioOnly }) ?? opts.first else { return }
        if let m = d.master, m.startLabel == nil { m.preferStart(maxHeight: 720) }
        let (item, hlsLoader) = Streams.makeItem(o, d)
        item.preferredForwardBufferDuration = 10
        let p = AVPlayer()
        p.actionAtItemEnd = .none
        p.automaticallyWaitsToMinimizeStalling = true
        p.appliesMediaSelectionCriteriaAutomatically = false
        p.replaceCurrentItem(with: item)
        ready[key] = Ready(player: p, loader: hlsLoader, details: d, made: Date())
        if let cell = visibleCell(j) {
            cell.setFill(d.master?.isPortrait ?? (items[j].isShort == true))
            cell.playerLayer.player = p
        }
    }

    private func tryNext(_ i: Int, gen: Int, step: Int, why: String) {
        guard gen == generation else { return }
        attemptLog.append("• " + why)
        // next Shorts start (and are preloaded) with the next source right away
        if step == workingStep && step < 2 { workingStep = step + 1 }
        if step < 2 {
            load(i, gen: gen, step: step + 1)
            return
        }
        // everything failed: start over with the first source next time
        workingStep = 0
        let cell = visibleCell(i)
        cell?.setLoading(false)
        cell?.showMessage("Dieser Short lässt sich nicht abspielen.\n\n" + attemptLog.joined(separator: "\n"))
    }

    /// If the item fails or shows no picture after 12 s, the next stream source is tried.
    private func watch(_ item: AVPlayerItem, i: Int, gen: Int, step: Int, source: String) {
        watchdog?.cancel()
        statusObservation = item.observe(\.status, options: [.initial, .new]) { [weak self] it, _ in
            if it.status == .readyToPlay {
                DispatchQueue.main.async {
                    guard let self = self, gen == self.generation, self.player.currentItem === it else { return }
                    if i < self.items.count { AudioTracks.applyPreference(to: it, videoId: self.items[i].videoId) }
                    self.updateAudioButton()
                }
                return
            }
            guard it.status == .failed else { return }
            DispatchQueue.main.async {
                guard let self = self, gen == self.generation, self.player.currentItem === it else { return }
                self.watchdog?.cancel()
                if self.longUpgrade?.gen == gen { return self.applyLongUpgrade() }
                self.tryNext(i, gen: gen, step: step, why: source + ": " + (it.error?.localizedDescription ?? "Fehler"))
            }
        }
        let w = DispatchWorkItem { [weak self] in
            guard let self = self, gen == self.generation, self.player.currentItem === item else { return }
            if item.currentTime().seconds > 0.2 { return }
            // pausiert oder nicht sichtbar: kein Fehler, später erneut prüfen
            if !self.isVisible || self.player.rate == 0 {
                self.watch(item, i: i, gen: gen, step: step, source: source)
                return
            }
            var why = "startet nicht"
            if let ev = item.errorLog()?.events.last {
                why = "HTTP \(ev.errorStatusCode) \(ev.errorComment ?? "")"
            }
            self.tryNext(i, gen: gen, step: step, why: source + ": " + why)
        }
        watchdog = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 8, execute: w)
    }

    // MARK: Tonspur

    /// all audio tracks the Short offers (also just one)
    private func audioGroup(_ item: AVPlayerItem) -> AVMediaSelectionGroup? {
        guard let g = item.asset.mediaSelectionGroup(forMediaCharacteristic: .audible), !g.options.isEmpty else { return nil }
        return g
    }

    /// The button is always there (user wish): language of the playing track, or the choice for this Short
    private func updateAudioButton() {
        guard let cell = visibleCell(current), current >= 0, current < items.count else { return }
        // like YouTube: a note only when a dubbed track plays (tap = choose); the choice is also under ⋯
        if let item = player.currentItem, let g = audioGroup(item), g.options.count > 1,
           let o = item.currentMediaSelection.selectedMediaOption(in: g) {
            let name = o.displayName
            let low = name.lowercased()
            if low.contains("original") { return cell.setAudio(nil) }
            if low.contains("(ki") || low.contains("ki-synchron") || low.contains("auto") {
                return cell.setAudio("Automatisch synchronisiert")
            }
            return cell.setAudio(name)
        }
        cell.setAudio(nil)
    }

    /// Button text before the Short plays (or when it has only one track): what is chosen for it
    static func choiceLabel(_ own: String?) -> String {
        guard let c = own else { return "AUTO" }
        return c == "original" ? "ORIG" : c.uppercased()
    }

    private func chooseAudio() {
        guard current >= 0, current < items.count else { return }
        let id = items[current].videoId
        let item = player.currentItem
        let g = item.flatMap { audioGroup($0) }
        let own = AudioTracks.override(for: id)
        let apply: () -> Void = { [weak self] in
            if let it = item { AudioTracks.applyPreference(to: it, videoId: id) }
            self?.updateAudioButton()
        }
        var list: [MenuEntry] = [
            MenuEntry("Original", checked: own == "original") {
                AudioTracks.setOverride("original", for: id)
                apply()
            },
            MenuEntry("Wie in den Einstellungen (\(Settings.audioLanguageTitle))", checked: own == nil) {
                AudioTracks.clearOverride(for: id)
                apply()
            }
        ]
        if let it = item, let g = g, g.options.count > 1 {
            let cur = it.currentMediaSelection.selectedMediaOption(in: g)
            for o in g.options {
                let code = AudioTracks.preferenceCode(language: o.extendedLanguageTag ?? o.locale?.languageCode,
                                                      displayName: o.displayName)
                list.append(MenuEntry(o.displayName, checked: o == cur && own != nil && own != "original") { [weak self] in
                    it.select(o, in: g)
                    // only for this Short; the others follow the setting (Einstellungen → Sprache)
                    AudioTracks.setOverride(code, for: id)
                    self?.updateAudioButton()
                })
            }
        }
        let one = (g?.options.count ?? 0) <= 1
        presentMenu(list, title: one ? "Tonspur (nur für diesen Short) – dieser Short hat nur eine Tonspur"
                                     : "Tonspur (nur für diesen Short)")
    }

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        var v = touch.view
        while let x = v, !(x is ShortCell), x !== collection {
            // buttons, and pictures/labels with their own tap (channel, audio note)
            if x is UIControl || !(x.gestureRecognizers ?? []).isEmpty { return false }
            v = x.superview
        }
        return true
    }

    @objc private func doubleTapped(_ g: UITapGestureRecognizer) {
        guard current >= 0, current < items.count else { return }
        showHeart(at: g.location(in: view))
        let id = items[current].videoId
        if !isLiked(id) { toggleLike(current) }      // a double tap never takes the like away
    }

    /// big red heart where the finger was; grows, wobbles a little and fades
    private func showHeart(at p: CGPoint) {
        let size: CGFloat = 110
        let heart = UIImageView(image: Icons.vec(size, Icons.drawHeartFilled))
        heart.tintColor = Theme.accent
        heart.frame = CGRect(x: p.x - size / 2, y: p.y - size / 2, width: size, height: size)
        heart.layer.shadowColor = UIColor.black.cgColor
        heart.layer.shadowOpacity = 0.3
        heart.layer.shadowRadius = 6
        heart.isUserInteractionEnabled = false
        let angle = CGFloat.random(in: -0.35...0.35)
        heart.transform = CGAffineTransform(rotationAngle: angle).scaledBy(x: 0.3, y: 0.3)
        heart.alpha = 0
        view.addSubview(heart)
        UIView.animate(withDuration: 0.18, delay: 0, usingSpringWithDamping: 0.5, initialSpringVelocity: 0.8, options: [], animations: {
            heart.alpha = 1
            heart.transform = CGAffineTransform(rotationAngle: angle).scaledBy(x: 1.15, y: 1.15)
        }, completion: { _ in
            UIView.animate(withDuration: 0.12, animations: {
                heart.transform = CGAffineTransform(rotationAngle: angle)
            }, completion: { _ in
                UIView.animate(withDuration: 0.4, delay: 0.25, options: [], animations: {
                    heart.alpha = 0
                    heart.transform = CGAffineTransform(rotationAngle: angle).translatedBy(x: 0, y: -60).scaledBy(x: 1.3, y: 1.3)
                }, completion: { _ in heart.removeFromSuperview() })
            })
        })
    }

    @objc private func togglePause() {
        guard current >= 0, player.currentItem != nil else { return }
        let cell = visibleCell(current)
        if player.rate > 0 {
            player.pause()
            cell?.setPaused(true)
        } else {
            playCurrent()
            cell?.setPaused(false)
        }
    }

    private func pageIndex() -> Int {
        let h = max(1, collection.bounds.height)
        return Int((collection.contentOffset.y / h).rounded())
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        activate(pageIndex())
    }

    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        activate(pageIndex())
    }

    // MARK: Collection

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return items.count
    }

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout,
                        sizeForItemAt indexPath: IndexPath) -> CGSize {
        return collectionView.bounds.size
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: ShortCell.reuse, for: indexPath) as! ShortCell
        let v = items[indexPath.item]
        cell.configure(v, favorite: Store.shared.isFavorite(v.videoId), subscribed: Store.shared.isSubscribed(v.authorId))
        applyInfo(cell, v.videoId)
        cell.setAudio(nil)
        if indexPath.item == current && player.currentItem != nil {
            cell.playerLayer.player = player
        } else if let r = ready.first(where: { ShortsViewController.videoId(ofKey: $0.key) == v.videoId })?.value {
            cell.setFill(r.details.master?.isPortrait ?? (v.isShort == true))
            cell.playerLayer.player = r.player
        }
        cell.onFavorite = { [weak self, weak cell] in
            guard let self = self, indexPath.item < self.items.count else { return }
            let item = self.items[indexPath.item]
            Store.shared.toggleFavorite(item)
            cell?.configure(item, favorite: Store.shared.isFavorite(item.videoId),
                            subscribed: Store.shared.isSubscribed(item.authorId))
        }
        cell.onLike = { [weak self] in self?.toggleLike(indexPath.item) }
        cell.onComments = { [weak self] in self?.showComments(indexPath.item) }
        cell.onSubscribe = { [weak self] in self?.toggleSubscription(indexPath.item) }
        cell.onChannel = { [weak self] in
            guard let self = self, indexPath.item < self.items.count, let id = self.items[indexPath.item].authorId else { return }
            self.openChannel(id: id, name: self.items[indexPath.item].author ?? "")
        }
        cell.onAudio = { [weak self] in self?.chooseAudio() }
        cell.setDownloaded(Downloads.shared.item(v.videoId) != nil)
        cell.onDownload = { [weak self] in
            guard let self = self, indexPath.item < self.items.count else { return }
            var item = self.items[indexPath.item]
            item.isShort = true                  // lands in the folder "Shorts"
            self.showDownloadMenu(item)
        }
        cell.onShare = { [weak self] src in
            guard let self = self, indexPath.item < self.items.count, let url = self.items[indexPath.item].shareURL else { return }
            let vc = UIActivityViewController(activityItems: [url], applicationActivities: nil)
            if let pop = vc.popoverPresentationController {
                pop.sourceView = src
                pop.sourceRect = src.bounds
            }
            self.present(vc, animated: true, completion: nil)
        }
        return cell
    }
}
