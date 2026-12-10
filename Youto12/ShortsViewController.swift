import UIKit
import AVFoundation

// MARK: - Zelle

final class ShortCell: UICollectionViewCell {
    static let reuse = "ShortCell"

    let playerLayer = AVPlayerLayer()
    private let thumb = RemoteImageView()
    private let gradient = CAGradientLayer()
    private let titleLabel = UILabel()
    private let authorLabel = UILabel()
    private let favButton = UIButton(type: .system)
    private let channelButton = UIButton(type: .system)
    private let shareButton = UIButton(type: .system)
    private let audioButton = UIButton(type: .system)
    private let downloadButton = UIButton(type: .system)
    private let spinner = UIActivityIndicatorView(style: .whiteLarge)
    private let messageLabel = UILabel()
    private let pausedLabel = UILabel()

    var onFavorite: (() -> Void)?
    var onChannel: (() -> Void)?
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

        gradient.colors = [UIColor.clear.cgColor, UIColor(white: 0, alpha: 0.75).cgColor]
        contentView.layer.addSublayer(gradient)

        titleLabel.font = UIFont.systemFont(ofSize: 15, weight: .semibold)
        titleLabel.textColor = .white
        titleLabel.numberOfLines = 3
        authorLabel.font = UIFont.systemFont(ofSize: 13, weight: .regular)
        authorLabel.textColor = UIColor(white: 0.85, alpha: 1)
        authorLabel.numberOfLines = 1
        for l in [titleLabel, authorLabel] {
            l.shadowColor = UIColor(white: 0, alpha: 0.6)
            l.shadowOffset = CGSize(width: 0, height: 1)
        }

        for b in [favButton, channelButton, shareButton, audioButton, downloadButton] {
            b.setTitleColor(.white, for: .normal)
            b.titleLabel?.font = UIFont.systemFont(ofSize: 13, weight: .semibold)
            b.titleLabel?.numberOfLines = 2
            b.titleLabel?.textAlignment = .center
            b.backgroundColor = UIColor(white: 0.15, alpha: 0.7)
            b.layer.cornerRadius = 26
            b.widthAnchor.constraint(equalToConstant: 52).isActive = true
            b.heightAnchor.constraint(equalToConstant: 52).isActive = true
        }
        channelButton.setTitle("Kanal", for: .normal)
        channelButton.titleLabel?.font = UIFont.systemFont(ofSize: 12, weight: .semibold)
        shareButton.setTitle("Teilen", for: .normal)
        shareButton.titleLabel?.font = UIFont.systemFont(ofSize: 12, weight: .semibold)
        favButton.addTarget(self, action: #selector(favTapped), for: .touchUpInside)
        channelButton.addTarget(self, action: #selector(channelTapped), for: .touchUpInside)
        shareButton.addTarget(self, action: #selector(shareTapped), for: .touchUpInside)
        audioButton.titleLabel?.font = UIFont.systemFont(ofSize: 12, weight: .semibold)
        audioButton.addTarget(self, action: #selector(audioTapped), for: .touchUpInside)
        audioButton.isHidden = true
        Icons.set(downloadButton, Icons.download)
        downloadButton.tintColor = .white
        downloadButton.addTarget(self, action: #selector(downloadTapped), for: .touchUpInside)

        let buttons = UIStackView(arrangedSubviews: [audioButton, favButton, channelButton, shareButton, downloadButton])
        buttons.axis = .vertical
        buttons.spacing = 14
        buttons.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(buttons)

        let texts = UIStackView(arrangedSubviews: [authorLabel, titleLabel])
        texts.axis = .vertical
        texts.spacing = 4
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

        pausedLabel.text = "▶︎"
        pausedLabel.font = UIFont.systemFont(ofSize: 60)
        pausedLabel.textColor = UIColor(white: 1, alpha: 0.8)
        pausedLabel.isHidden = true
        pausedLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(pausedLabel)

        NSLayoutConstraint.activate([
            thumb.topAnchor.constraint(equalTo: contentView.topAnchor),
            thumb.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            thumb.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            thumb.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            buttons.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -12),
            buttons.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -24),
            texts.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 14),
            texts.trailingAnchor.constraint(equalTo: buttons.leadingAnchor, constant: -12),
            texts.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -20),
            spinner.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            messageLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 30),
            messageLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -30),
            messageLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            pausedLabel.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            pausedLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor)
        ])
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        playerLayer.frame = contentView.bounds
        let h = contentView.bounds.height * 0.4
        gradient.frame = CGRect(x: 0, y: contentView.bounds.height - h, width: contentView.bounds.width, height: h)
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

    /// Short with several audio tracks: button with the current language ("DE", "EN" …), otherwise hidden
    func setAudio(_ label: String?) {
        audioButton.isHidden = label == nil
        audioButton.setTitle(label.map { "Ton\n" + $0 }, for: .normal)
    }

    func configure(_ v: Video, favorite: Bool) {
        let portrait = v.isShort == true
        thumb.contentMode = portrait ? .scaleAspectFill : .scaleAspectFit
        thumb.setURL(portrait ? v.portraitThumbnailURL : v.largeThumbnailURL)
        titleLabel.text = v.title
        var meta: [String] = []
        if let a = v.author, !a.isEmpty { meta.append(a) }
        if let t = v.viewText, !t.isEmpty { meta.append(t) }
        authorLabel.text = meta.joined(separator: " · ")
        favButton.setTitle(favorite ? "♥" : "♡", for: .normal)
        favButton.titleLabel?.font = UIFont.systemFont(ofSize: 24)
        channelButton.isHidden = v.authorId == nil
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
        pausedLabel.isHidden = !paused
    }

    @objc private func favTapped() { onFavorite?() }
    @objc private func channelTapped() { onChannel?() }
    @objc private func shareTapped() { onShare?(shareButton) }
    @objc private func audioTapped() { onAudio?() }
    @objc private func downloadTapped() { onDownload?() }

    /// downloaded: green tick on the button
    func setDownloaded(_ done: Bool) {
        downloadButton.backgroundColor = done ? UIColor(red: 0.1, green: 0.5, blue: 0.2, alpha: 0.85)
                                              : UIColor(white: 0.15, alpha: 0.7)
    }
}

// MARK: - Shorts-Player

/// Vertical Shorts player. As a tab: "Discover" (shorts search across topics) and "Subscriptions" (shorts from your subscribed channels).
/// Opened from a list: plays exactly those shorts.
final class ShortsViewController: UIViewController, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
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
            collection.topAnchor.constraint(equalTo: guide.topAnchor),
            collection.bottomAnchor.constraint(equalTo: guide.bottomAnchor),
            collection.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collection.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
        collection.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(togglePause)))

        observePlayer()
        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: nil,
                                                             queue: .main) { [weak self] n in
            guard let self = self, let item = n.object as? AVPlayerItem, item == self.player.currentItem else { return }
            self.player.seek(to: .zero)
            if self.isVisible { self.player.play() }
        }

        if mode == .feed {
            seg.selectedSegmentIndex = 0
            seg.addTarget(self, action: #selector(segmentChanged), for: .valueChanged)
            navigationItem.titleView = seg
            NotificationCenter.default.addObserver(self, selector: #selector(segmentChanged), name: .accountChanged, object: nil)
            NotificationCenter.default.addObserver(self, selector: #selector(feedRefresh(_:)), name: .feedRefresh, object: nil)
            loadFeed(reset: true)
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

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        isVisible = true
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
            player.play()
            visibleCell(current)?.setPaused(false)
        } else if current < 0 && !items.isEmpty {
            activate(0)
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        isVisible = false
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
        // Kommt gar keine Antwort, nach 20 s die nächste Quelle versuchen
        let timeout = DispatchWorkItem { [weak self] in
            guard let self = self, gen == self.generation, token == self.loadToken else { return }
            self.loadToken += 1
            self.tryNext(i, gen: gen, step: step, why: "Quelle \(step + 1): keine Antwort (Zeitüberschreitung)")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 20, execute: timeout)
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
                self.started(i, gen: gen, step: step, d: d, item: item)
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
    private func started(_ i: Int, gen: Int, step: Int, d: VideoDetails, item: AVPlayerItem) {
        let cell = visibleCell(i)
        cell?.setFill(d.master?.isPortrait ?? (items[i].isShort == true))
        cell?.playerLayer.player = player
        if isVisible { player.play() }
        var h = items[i]
        if h.author == nil { h.author = d.video.author }
        if h.authorId == nil { h.authorId = d.video.authorId }
        if h.title.isEmpty { h.title = d.video.title }
        h.isShort = true
        items[i] = h
        cell?.configure(h, favorite: Store.shared.isFavorite(h.videoId))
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
            InnerTube.shared.playerAlternative(id, step: 1) { r in
                // Android streams stop after about a minute without PO token (HTTP 403):
                // longer Shorts via the Pi (at home) or ③ (signed in), otherwise as before
                guard case .success(let d) = r, (d.video.lengthSeconds ?? 0) > 55,
                      longSource(id, done: { r2 in
                          if case .success = r2 { done(r2) } else { done(r) }
                      }) else { return done(r) }
            }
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
        DispatchQueue.main.asyncAfter(deadline: .now() + 12, execute: w)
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
        let own = AudioTracks.override(for: items[current].videoId)
        if let item = player.currentItem, let g = audioGroup(item), g.options.count > 1,
           let o = item.currentMediaSelection.selectedMediaOption(in: g) {
            let code = o.extendedLanguageTag ?? o.locale?.languageCode ?? "?"
            return cell.setAudio((code.components(separatedBy: "-").first ?? code).uppercased())
        }
        cell.setAudio(ShortsViewController.choiceLabel(own))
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

    @objc private func togglePause() {
        guard current >= 0, player.currentItem != nil else { return }
        let cell = visibleCell(current)
        if player.rate > 0 {
            player.pause()
            cell?.setPaused(true)
        } else {
            player.play()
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
        cell.configure(v, favorite: Store.shared.isFavorite(v.videoId))
        cell.setAudio(ShortsViewController.choiceLabel(AudioTracks.override(for: v.videoId)))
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
            cell?.configure(item, favorite: Store.shared.isFavorite(item.videoId))
        }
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
