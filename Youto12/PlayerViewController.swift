import UIKit
import AVKit
import AVFoundation

/// Label with inner padding (subtitles).
final class PaddedLabel: UILabel {
    var insets = UIEdgeInsets(top: 3, left: 8, bottom: 3, right: 8)

    override func drawText(in rect: CGRect) {
        super.drawText(in: rect.inset(by: insets))
    }

    override var intrinsicContentSize: CGSize {
        let s = super.intrinsicContentSize
        return CGSize(width: s.width + insets.left + insets.right, height: s.height + insets.top + insets.bottom)
    }
}

/// Video page. Lives as a child of the `MainTabBarController` and can shrink to a mini player.
final class PlayerViewController: UIViewController, UITableViewDataSource, UITableViewDelegate, AVPlayerViewControllerDelegate,
                                  UIGestureRecognizerDelegate, AVPictureInPictureControllerDelegate {
    weak var host: MainTabBarController?

    private(set) var video: Video { didSet { refreshPlayerInfo() } }
    private var details: VideoDetails? { didSet { refreshPlayerInfo() } }
    private var errorText: String?
    private var isLoadingDetails = false
    private var comments: [Comment] = []
    private var commentsNext: String?
    private var liked = false { didSet { refreshPlayerInfo() } }
    private var disliked = false { didSet { refreshPlayerInfo() } }
    /// subscribed when the video was opened (YouTube's count includes it then): the shown count moves from there
    private var subscribedAtLoad: Bool?
    /// own player (Einstellungen → "Youto12-Player"), instead of AVPlayerViewController
    private var playerView: VideoPlayerView?
    private var fullPlayer: FullscreenPlayerController?
    private var ownPiP: AVPictureInPictureController?
    /// videos watched before on this page (⏮)
    private var previousVideos: [Video] = []
    private var generation = 0
    private var pipActive = false
    private var wasPlaying = false
    private var lastFailureAlert = Date.distantPast
    private(set) var isMini = false

    private let avc = AVPlayerViewController()
    private let videoBox = UIView()
    private let topStrip = UIView()
    private let collapseButton = UIButton(type: .system)
    private let gearButton = UIButton(type: .system)
    private let audioCover = RemoteImageView()
    private let subtitleLabel = PaddedLabel()
    private let table = UITableView(frame: .zero, style: .plain)
    private let miniBar = UIView()
    /// Frosted background of the mini player (like the bars at the top): the list shows through blurred
    private let miniBlur = UIVisualEffectView(effect: UIBlurEffect(style: Theme.dark ? .dark : .extraLight))
    private let miniTitle = UILabel()
    private let miniAuthor = UILabel()
    private let miniPlay = UIButton(type: .system)
    private let miniClose = UIButton(type: .system)
    private let miniProgress = UIView()
    private var videoTap: UITapGestureRecognizer!
    private var cues: [Cue] = []
    private var activeCaption: CaptionTrack?
    private var timeObserver: Any?
    /// Weg ①: YouTube's web player instead of our AVPlayer (Settings.streamSource == .web)
    private var webPlayer: WebPlayerView?
    /// web player kept loaded (invisible, stopped) after the hand-over, for a fast next video
    private var parkedWeb: WebPlayerView?
    private var lastWebSave = Date.distantPast
    private enum Layout {
        /// space between the status bar and ⌄
        static let collapseGap: CGFloat = 6
        /// height of the row with ⌄ above the video
        static let collapseHeight: CGFloat = 34
    }
    private var pm: PlayerManager { return PlayerManager.shared }

    init(video: Video) {
        self.video = video
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit {
        if let t = timeObserver { PlayerManager.shared.player.removeTimeObserver(t) }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.bg
        view.clipsToBounds = true

        // Black area under the status bar; ⌄ (shrink) and ⚙ sit in the video like the controls in full screen
        topStrip.backgroundColor = .black
        Icons.set(collapseButton, Icons.chevronDown)
        collapseButton.addTarget(self, action: #selector(collapseTapped), for: .touchUpInside)
        Icons.set(gearButton, Icons.settings)
        gearButton.addTarget(self, action: #selector(gearTapped), for: .touchUpInside)
        topStrip.addSubview(collapseButton)
        for b in [gearButton] {
            b.tintColor = .white
            b.imageEdgeInsets = UIEdgeInsets(top: 8, left: 8, bottom: 8, right: 8)
            b.backgroundColor = UIColor(white: 0, alpha: 0.45)
            b.layer.cornerRadius = 22
        }
        topStrip.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(stripPanned(_:))))
        collapseButton.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(stripPanned(_:))))
        view.addSubview(topStrip)

        // Video
        videoBox.backgroundColor = .black
        videoBox.clipsToBounds = true
        view.addSubview(videoBox)
        let overlayHost: UIView?
        if Settings.ownPlayer {
            let pv = VideoPlayerView(mode: .inline)
            pv.frame = videoBox.bounds
            pv.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            videoBox.addSubview(pv)
            pv.attach(pm.player)
            wire(pv)
            playerView = pv
            overlayHost = pv.overlay
            if AVPictureInPictureController.isPictureInPictureSupported(),
               let pip = AVPictureInPictureController(playerLayer: pv.playerLayer) {
                pip.delegate = self
                if #available(iOS 14.2, *) { pip.canStartPictureInPictureAutomaticallyFromInline = true }
                ownPiP = pip
            }
            NotificationCenter.default.addObserver(self, selector: #selector(deviceRotated),
                                                   name: UIDevice.orientationDidChangeNotification, object: nil)
            UIDevice.current.beginGeneratingDeviceOrientationNotifications()
        } else {
            addChild(avc)
            avc.view.frame = videoBox.bounds
            avc.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            videoBox.addSubview(avc.view)
            avc.didMove(toParent: self)
            avc.player = pm.player
            avc.delegate = self
            avc.allowsPictureInPicturePlayback = true
            if #available(iOS 14.2, *) {
                // iPhone with iOS 14+: picture in picture starts by itself when the app is left
                avc.canStartPictureInPictureAutomaticallyFromInline = true
            }
            avc.updatesNowPlayingInfoCenter = false
            overlayHost = avc.contentOverlayView
        }
        if let overlay = overlayHost {
            audioCover.frame = overlay.bounds
            audioCover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            audioCover.contentMode = .scaleAspectFit
            audioCover.backgroundColor = .black
            audioCover.isHidden = true
            overlay.addSubview(audioCover)
            subtitleLabel.font = UIFont.systemFont(ofSize: 16, weight: .medium)
            subtitleLabel.textColor = .white
            subtitleLabel.backgroundColor = UIColor(white: 0, alpha: 0.65)
            subtitleLabel.numberOfLines = 0
            subtitleLabel.textAlignment = .center
            subtitleLabel.layer.cornerRadius = 4
            subtitleLabel.clipsToBounds = true
            subtitleLabel.isHidden = true
            subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
            overlay.addSubview(subtitleLabel)
            NSLayoutConstraint.activate([
                subtitleLabel.centerXAnchor.constraint(equalTo: overlay.centerXAnchor),
                subtitleLabel.bottomAnchor.constraint(equalTo: overlay.bottomAnchor, constant: -40),
                subtitleLabel.widthAnchor.constraint(lessThanOrEqualTo: overlay.widthAnchor, multiplier: 0.9)
            ])
        }
        videoTap = UITapGestureRecognizer(target: self, action: #selector(expandTapped))
        videoTap.isEnabled = false
        videoBox.addGestureRecognizer(videoTap)
        videoBox.addSubview(gearButton)
        // a tap shows/hides AVKit's controls; ⌄ and ⚙ follow them
        let inlineTap = UITapGestureRecognizer(target: self, action: #selector(inlineTapped))
        inlineTap.cancelsTouchesInView = false
        inlineTap.delegate = self
        videoBox.addGestureRecognizer(inlineTap)
        inlineTap.isEnabled = playerView == nil          // the own player handles its taps itself
        self.inlineTap = inlineTap
        setInlineControls(visible: true)
        let swipeDown = UISwipeGestureRecognizer(target: self, action: #selector(collapseTapped))
        swipeDown.direction = .down
        swipeDown.cancelsTouchesInView = false
        videoBox.addGestureRecognizer(swipeDown)

        // Info + similar videos
        Theme.styleTable(table)
        table.separatorStyle = .none
        table.dataSource = self
        table.delegate = self
        table.estimatedRowHeight = 400
        table.register(FeedCell.self, forCellReuseIdentifier: FeedCell.reuse)
        table.register(VideoInfoCell.self, forCellReuseIdentifier: VideoInfoCell.reuse)
        table.register(UITableViewCell.self, forCellReuseIdentifier: "Status")
        view.addSubview(table)

        // Mini player
        miniBlur.isHidden = true
        miniBlur.isUserInteractionEnabled = false
        view.insertSubview(miniBlur, at: 0)
        miniBar.backgroundColor = .clear
        miniTitle.font = UIFont.systemFont(ofSize: 14, weight: .semibold)
        miniTitle.textColor = Theme.text
        miniAuthor.font = UIFont.systemFont(ofSize: 12)
        miniAuthor.textColor = Theme.secondary
        Icons.set(miniPlay, Icons.play, tint: Theme.text)
        miniPlay.imageEdgeInsets = UIEdgeInsets(top: 4, left: 4, bottom: 4, right: 4)
        miniPlay.addTarget(self, action: #selector(miniPlayTapped), for: .touchUpInside)
        Icons.set(miniClose, Icons.close, tint: Theme.text)
        miniClose.imageEdgeInsets = UIEdgeInsets(top: 3, left: 3, bottom: 3, right: 3)
        miniClose.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)
        for v in [miniTitle, miniAuthor, miniPlay, miniClose] as [UIView] { miniBar.addSubview(v) }
        miniBar.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(expandTapped)))
        let swipeUp = UISwipeGestureRecognizer(target: self, action: #selector(expandTapped))
        swipeUp.direction = .up
        miniBar.addGestureRecognizer(swipeUp)
        view.addSubview(miniBar)
        miniProgress.backgroundColor = Theme.accent
        view.addSubview(miniProgress)

        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(appWillResignActive),
                       name: UIApplication.willResignActiveNotification, object: nil)
        nc.addObserver(self, selector: #selector(appDidEnterBackground),
                       name: UIApplication.didEnterBackgroundNotification, object: nil)
        nc.addObserver(self, selector: #selector(appDidBecomeActive),
                       name: UIApplication.didBecomeActiveNotification, object: nil)
        nc.addObserver(self, selector: #selector(storeChanged), name: .storeChanged, object: nil)
        nc.addObserver(self, selector: #selector(pauseRequested), name: .pauseMainPlayer, object: nil)

        timeObserver = pm.player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.25, preferredTimescale: 600),
                                                         queue: .main) { [weak self] _ in self?.tick() }
        pm.onFailure = { [weak self] msg in self?.playbackFailed(msg) }
        pm.onReloaded = { [weak self] in self?.updateQualityUI() }
        pm.onNeedsWebReload = { [weak self] t in
            guard let self = self, let d = self.details, self.webPlayer == nil else { return }
            self.pm.player.pause()
            self.showWebPlayer(d.video.videoId, start: t)
            self.updateQualityUI()
        }
        setMini(isMini)
        loadDetails()
    }

    // MARK: Layout (full screen ↔ mini player)

    func setMini(_ mini: Bool) {
        isMini = mini
        guard isViewLoaded, videoTap != nil else { return }
        avc.showsPlaybackControls = !mini
        playerView?.controlsEnabled = !mini
        videoTap.isEnabled = mini
        webPlayer?.isUserInteractionEnabled = !mini && (webPlayer?.alpha ?? 0) > 0.5
        updateMini()
        view.setNeedsLayout()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let w = view.bounds.width, h = view.bounds.height
        let safe = view.safeAreaInsets
        if isMini {
            topStrip.isHidden = true
            collapseButton.isHidden = true
            gearButton.isHidden = true
            table.isHidden = true
            miniBar.isHidden = false
            miniProgress.isHidden = false
            view.backgroundColor = .clear
            miniBlur.isHidden = false
            miniBlur.frame = view.bounds
            let vw = ((h - 2) * 16 / 9).rounded()
            videoBox.frame = CGRect(x: 0, y: 0, width: vw, height: h - 2)
            miniBar.frame = CGRect(x: vw, y: 0, width: w - vw, height: h - 2)
            let bw = miniBar.bounds.width
            miniClose.frame = CGRect(x: bw - 44, y: 0, width: 44, height: miniBar.bounds.height)
            miniPlay.frame = CGRect(x: bw - 88, y: 0, width: 44, height: miniBar.bounds.height)
            miniTitle.frame = CGRect(x: 10, y: 10, width: max(0, bw - 98), height: 18)
            miniAuthor.frame = CGRect(x: 10, y: 30, width: max(0, bw - 98), height: 16)
        } else {
            topStrip.isHidden = false
            table.isHidden = false
            miniBar.isHidden = true
            miniProgress.isHidden = true
            view.backgroundColor = Theme.bg
            miniBlur.isHidden = true
            collapseButton.isHidden = playerView != nil
            gearButton.isHidden = playerView != nil
            // ⌄ just above the video, a little below the status bar; the video moves down by that much
            // The page is a child of the tab controller and gets no safe area from iOS (tested in the simulator:
            // 0 on iPhone 12 Pro → ⌄ sat in the status bar). So take the status bar height from the window.
            let top = max(safe.top, view.window?.safeAreaInsets.top ?? 0, UIApplication.shared.statusBarFrame.height)
            // own player: ⌄ sits in the video, the strip is only the status bar
            let row = playerView == nil ? Layout.collapseGap + Layout.collapseHeight : 0
            topStrip.frame = CGRect(x: 0, y: 0, width: w, height: top + row)
            collapseButton.frame = CGRect(x: 6 + safe.left, y: top + Layout.collapseGap,
                                          width: 48, height: Layout.collapseHeight)
            let available = h - topStrip.frame.maxY - 120
            let vh = min((w * 9 / 16).rounded(), max(available, 160))
            videoBox.frame = CGRect(x: 0, y: topStrip.frame.maxY, width: w, height: vh)
            // below AVKit's top row (full screen / picture in picture / volume), at the sides of ▶
            let by = min(50, max(4, vh / 2 - 60))
            gearButton.frame = CGRect(x: w - 52 - safe.right, y: by, width: 44, height: 44)
            table.frame = CGRect(x: 0, y: videoBox.frame.maxY, width: w, height: h - videoBox.frame.maxY)
        }
    }

    private func updateMini() {
        miniTitle.text = video.title
        miniAuthor.text = video.author
        setMiniPlay(isPlaying)
    }

    private var miniShowsPause = false

    private func setMiniPlay(_ playing: Bool) {
        guard miniShowsPause != playing || miniPlay.image(for: .normal) == nil else { return }
        miniShowsPause = playing
        miniPlay.setImage(playing ? Icons.pause : Icons.play, for: .normal)
    }

    private var isPlaying: Bool {
        if let w = webPlayer { return w.isPlaying }
        return pm.player.rate > 0
    }

    @objc private func collapseTapped() { host?.setMini(true, animated: true) }
    @objc private func expandTapped() { host?.setMini(false, animated: true) }
    @objc private func closeTapped() { host?.closePlayer() }

    @objc private func miniPlayTapped() {
        if let w = webPlayer {
            w.toggle()
        } else if pm.player.rate > 0 {
            pm.player.pause()
        } else {
            pm.player.play()
        }
        updateMini()
    }

    @objc private func pauseRequested() {
        webPlayer?.pause()
        pm.player.pause()
    }

    /// Before the player is closed: stop the web player and remember the position
    func stopAll() {
        saveCurrentPosition()
        removeWebPlayer()
    }

    @objc private func stripPanned(_ g: UIPanGestureRecognizer) {
        let y = max(0, g.translation(in: view).y)
        switch g.state {
        case .changed:
            view.transform = CGAffineTransform(translationX: 0, y: y)
        case .ended, .cancelled:
            if y > 90 || g.velocity(in: view).y > 700 {
                host?.setMini(true, animated: true)
            } else {
                UIView.animate(withDuration: 0.2) { self.view.transform = .identity }
            }
        default:
            break
        }
    }

    private func tick() {
        let t = pm.position
        if activeCaption != nil, let c = cues.first(where: { $0.start <= t && t < $0.end }) {
            if subtitleLabel.text != c.text { subtitleLabel.text = c.text }
            subtitleLabel.isHidden = false
        } else {
            subtitleLabel.isHidden = true
        }
        if isMini {
            let dur = pm.player.currentItem?.duration.seconds ?? 0
            let f = dur.isFinite && dur > 0 ? CGFloat(t / dur) : 0
            miniProgress.frame = CGRect(x: 0, y: view.bounds.height - 2, width: view.bounds.width * min(1, f), height: 2)
            setMiniPlay(pm.player.rate > 0)
        }
    }

    // MARK: Loading & playback

    func load(_ v: Video) {
        if v.videoId != video.videoId {
            previousVideos.append(video)
            if previousVideos.count > 30 { previousVideos.removeFirst() }
        }
        disliked = false
        subscribedAtLoad = Store.shared.isSubscribed(v.authorId)
        video = v
        comments = []
        commentsNext = nil
        cues = []
        activeCaption = nil
        liked = false
        subtitleLabel.isHidden = true
        updateMini()
        loadDetails()
        table.setContentOffset(.zero, animated: false)
    }

    private func loadDetails() {
        if isViewLoaded && inlineTap != nil { setInlineControls(visible: true) }
        generation += 1
        let gen = generation
        details = nil
        errorText = nil
        isLoadingDetails = true
        audioCover.setURL(video.largeThumbnailURL)
        // "Automatisch": first find out whether the Pi answers (at most 2 s, result kept for 60 s)
        if Settings.streamSource == .auto && Settings.serverURL != nil && !ServerCheck.fresh {
            table.reloadData()
            ServerCheck.refresh { [weak self] in
                guard let self = self, gen == self.generation else { return }
                self.loadDetailsNow(gen)
            }
            return
        }
        loadDetailsNow(gen)
    }

    private func loadDetailsNow(_ gen: Int) {
        if Settings.effectiveSource(for: video.videoId) == .web && Downloads.shared.item(video.videoId) == nil {
            pm.stop()
            showWebPlayer(video.videoId, start: Store.shared.resumePosition(video.videoId, length: video.lengthSeconds))
            updateQualityUI()
        }
        table.reloadData()
        var started = false
        let adopt: (VideoDetails) -> Void = { [weak self] d in
            guard let self = self else { return }
            // web player without stream data: keep what we already know about the video
            var v = d.video.title.isEmpty ? self.video : d.video
            if v.publishedText == nil { v.publishedText = self.video.publishedText }
            if v.authorThumb == nil { v.authorThumb = d.authorThumb ?? self.video.authorThumb }
            v.isShort = self.video.isShort
            self.video = v
            self.updateMini()
        }
        // start playing as soon as the streams are there (related videos and comments come afterwards)
        let ready: (VideoDetails) -> Void = { [weak self] d in
            guard let self = self, gen == self.generation, !started else { return }
            started = true
            adopt(d)
            self.startPlayback(d)
        }
        InnerTube.shared.videoDetails(video.videoId, playerReady: ready) { [weak self] result in
            guard let self = self, gen == self.generation else { return }
            self.isLoadingDetails = false
            switch result {
            case .success(let d):
                self.details = d
                // signed in: YouTube tells whether this video is liked already
                if d.likeStatus == "LIKE" { self.liked = true }
                if d.likeStatus == "DISLIKE" { self.disliked = true }
                adopt(d)
                if !started {
                    started = true
                    self.startPlayback(d)
                }
                self.loadCommentPreview(gen)
            case .failure(let e):
                // "Automatisch": Pi not reachable any more → Android-VR; refused → ③ (signed in) → web player
                if Settings.streamSource == .auto {
                    switch Settings.effectiveSource(for: self.video.videoId) {
                    case .server:
                        ServerCheck.markUnreachable()
                        self.loadDetails()
                        return
                    case .vr, .potoken:
                        Settings.autoFallBack(self.video.videoId, reason: e.localizedDescription)
                        self.loadDetails()
                        return
                    default:
                        break
                    }
                }
                self.errorText = e.localizedDescription
            }
            self.table.reloadData()
        }
    }

    private func loadCommentPreview(_ gen: Int) {
        guard let token = details?.commentsToken else { return }
        InnerTube.shared.comments(token) { [weak self] r in
            guard let self = self, gen == self.generation, case .success(let (list, next)) = r else { return }
            self.comments = list
            self.commentsNext = next
            self.table.reloadData()
        }
    }

    private func startPlayback(_ d: VideoDetails) {
        if Settings.effectiveSource(for: d.video.videoId) == .web && d.offlineLabel == nil {
            Store.shared.addHistory(video)
            // already started in loadDetails (or already handed over to the iOS player)
            if webPlayer?.videoId == d.video.videoId || pm.currentVideoId == d.video.videoId {
                updateQualityUI()
                return
            }
            pm.stop()
            let start = Store.shared.resumePosition(d.video.videoId, length: d.video.lengthSeconds ?? video.lengthSeconds)
            showWebPlayer(d.video.videoId, start: start)
            updateQualityUI()
            return
        }
        removeWebPlayer()
        let opts = Streams.options(for: d)
        guard let choice = Streams.preferred(opts) else {
            errorText = "Für dieses Video wurden keine abspielbaren Streams gefunden."
            return
        }
        let start = Store.shared.resumePosition(d.video.videoId, length: d.video.lengthSeconds)
        Store.shared.addHistory(video)
        pm.play(d, options: opts, option: choice, startAt: start)
        updateQualityUI()
        // downloaded: also fetch the online qualities (only added to ⚙ → Qualität, the file keeps playing)
        if d.offlineLabel != nil {
            let id = d.video.videoId
            InnerTube.shared.player(id, online: true) { [weak self] r in
                guard let self = self, case .success(let online) = r, self.video.videoId == id else { return }
                self.pm.addOnline(online)
                if let cur = self.pm.current, cur.video.videoId == id { self.details = cur }
                self.updateQualityUI()
            }
        }
    }

    private func updateQualityUI() {
        if let w = webPlayer {
            audioCover.isHidden = w.alpha >= 1        // thumbnail while the web player fetches the stream
        } else {
            audioCover.isHidden = !(pm.currentOption?.audioOnly ?? false)
        }
        table.reloadData()
    }

    // MARK: Weg ① – web player

    private func showWebPlayer(_ id: String, start: Double) {
        let w: WebPlayerView
        if let existing = webPlayer {
            w = existing
        } else if let parked = parkedWeb {
            w = parked
            parkedWeb = nil
            webPlayer = w
            videoBox.bringSubviewToFront(w)
            keepControlsOnTop()
        } else {
            w = WebPlayerView(frame: videoBox.bounds)
            w.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            w.onUpdate = { [weak self] in self?.webUpdated() }
            w.onError = { [weak self] msg in self?.webFailed(msg) }
            w.onDirectSource = { [weak self] u, t, dur in self?.handOffToNative(u, at: t, duration: dur) }
            videoBox.addSubview(w)
            webPlayer = w
            keepControlsOnTop()
        }
        // invisible while it only fetches the stream: no touches (it lay over the Youto12 player and took
        // the taps – user: black, and pulling the time did nothing)
        w.isUserInteractionEnabled = false
        // YouTube's player only fetches the stream (muted, invisible); the iOS player shows it.
        // Without a direct address after 12 s, the web player itself stays (with sound).
        w.alpha = 0.01
        w.load(id, start: start)
        if pm.speed != 1 { w.setRate(pm.speed) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self, weak w] in
            guard let self = self, let w = w, self.webPlayer === w, w.videoId == id, w.alpha < 1 else { return }
            w.alpha = 1
            w.isUserInteractionEnabled = !self.isMini
            w.unmute()
            self.updateQualityUI()
        }
    }

    /// Weg ①: continue with the stream address from YouTube's web player in the normal iOS player
    /// (full screen, aspect ratio, background playback and picture in picture as usual).
    private func handOffToNative(_ url: URL, at t: Double, duration: Double) {
        guard let w = webPlayer, w.videoId == video.videoId else { return }
        var d = details ?? VideoDetails(video: video)
        // another length than the video: probably an ad, wait for the real video
        if let len = d.video.lengthSeconds ?? video.lengthSeconds, len > 0, duration > 0,
           abs(duration - Double(len)) > 5 { return }
        let log = w.log
        let start = t < 1 ? w.startTime : t
        parkWebPlayer()
        d.sourceName = "① Web-Player → iOS-Player"
        d.master = nil
        d.hlsURL = nil
        d.muxedURL = nil
        d.dash = []
        let id = d.video.videoId
        let go: (VideoDetails) -> Void = { [weak self] d in
            guard let self = self, self.video.videoId == id else { return }
            self.details = d
            let opts = Streams.options(for: d)
            guard let o = Streams.preferred(opts) else { return }
            self.pm.play(d, options: opts, option: o, startAt: start)
            for l in log.suffix(3) { self.pm.note(l) }
            self.updateQualityUI()
        }
        let isHLS = url.path.contains("m3u8") || url.path.contains("/manifest/") || url.host?.hasPrefix("manifest") == true
        guard isHLS else {
            d.muxedURL = url                        // single MP4 (usually 360p)
            return go(d)
        }
        URLSession.shared.dataTask(with: url) { data, _, _ in
            var h = d
            h.hlsURL = url
            if let data = data, let text = String(data: data, encoding: .utf8) { h.master = HLSMaster(text: text, videoId: d.video.videoId) }
            DispatchQueue.main.async { go(h) }
        }.resume()
    }

    private func removeWebPlayer() {
        for w in [webPlayer, parkedWeb].compactMap({ $0 }) {
            w.stop()
            w.removeFromSuperview()
        }
        webPlayer = nil
        parkedWeb = nil
    }

    private func parkWebPlayer() {
        guard let w = webPlayer else { return }
        w.halt()
        w.alpha = 0.01
        w.isUserInteractionEnabled = false
        videoBox.sendSubviewToBack(w)
        parkedWeb = w
        webPlayer = nil
    }

    private func webUpdated() {
        guard let w = webPlayer, let id = w.videoId else { return }
        if w.state == 0 {
            Store.shared.updatePosition(id, 0)
        } else if w.time > 0, Date().timeIntervalSince(lastWebSave) > 5 {
            lastWebSave = Date()
            Store.shared.updatePosition(id, w.time)
        }
        UIApplication.shared.isIdleTimerDisabled = w.isPlaying
        setMiniPlay(w.isPlaying)
        if isMini {
            let f = w.duration > 0 ? CGFloat(w.time / w.duration) : 0
            miniProgress.frame = CGRect(x: 0, y: view.bounds.height - 2, width: view.bounds.width * min(1, f), height: 2)
        }
    }

    private func webFailed(_ msg: String) {
        guard presentedViewController == nil else { return }
        let a = UIAlertController(title: "Web-Player", message: msg, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Anderen Weg wählen", style: .default) { [weak self] _ in
            self?.showSourceMenu()
        })
        a.addAction(UIAlertAction(title: "OK", style: .cancel, handler: nil))
        present(a, animated: true, completion: nil)
    }

    private func saveCurrentPosition() {
        if let w = webPlayer, let id = w.videoId {
            if w.time > 0 { Store.shared.updatePosition(id, w.time) }
        } else {
            pm.saveProgress()
        }
    }

    // MARK: Switching the playback path (①–④ and the older sources)

    private func sourceEntries() -> [MenuEntry] {
        let current = Settings.streamSource
        return StreamSource.allCases.map { s in
            MenuEntry(s.title, checked: s == current) { [weak self] in self?.switchSource(s) }
        }
    }

    private func showSourceMenu() {
        presenter.presentMenu(sourceEntries(), title: "Wiedergabe-Weg")
    }

    // MARK: ⚙ in full screen

    /// AVKit's full-screen view while it is shown (menus must be presented from there)
    private weak var fullscreenVC: UIViewController?
    private lazy var fullscreenGear: UIButton = {
        let b = UIButton(type: .system)
        Icons.set(b, Icons.settings)
        b.imageEdgeInsets = UIEdgeInsets(top: 8, left: 8, bottom: 8, right: 8)
        b.backgroundColor = UIColor(white: 0, alpha: 0.45)
        b.layer.cornerRadius = 22
        b.addTarget(self, action: #selector(gearTapped), for: .touchUpInside)
        return b
    }()

    private var presenter: UIViewController { return fullscreenVC ?? self }

    func playerViewController(_ playerViewController: AVPlayerViewController,
                              willBeginFullScreenPresentationWithAnimationCoordinator coordinator: UIViewControllerTransitionCoordinator) {
        coordinator.animate(alongsideTransition: nil) { [weak self] ctx in
            guard let self = self, !ctx.isCancelled, let fs = ctx.viewController(forKey: .to) else { return }
            self.fullscreenVC = fs
            let b = self.fullscreenGear
            let safe = fs.view.safeAreaInsets
            b.frame = CGRect(x: fs.view.bounds.width - 44 - 12 - safe.right, y: safe.top + 64, width: 44, height: 44)
            b.autoresizingMask = [.flexibleLeftMargin, .flexibleBottomMargin]
            b.alpha = 0
            fs.view.addSubview(b)
            let tap = UITapGestureRecognizer(target: self, action: #selector(self.fullscreenTapped))
            tap.cancelsTouchesInView = false
            tap.delegate = self
            fs.view.addGestureRecognizer(tap)
            self.fullscreenTap = tap
        }
    }

    private var fullscreenTap: UITapGestureRecognizer?
    private var gearHide: DispatchWorkItem?

    /// AVKit shows/hides its controls on a tap; the gear follows (and hides after 3.5 s while playing, like them)
    @objc private func fullscreenTapped() {
        let show = fullscreenGear.alpha < 0.5
        setFullscreenGear(visible: show)
    }

    private func setFullscreenGear(visible: Bool) {
        gearHide?.cancel()
        UIView.animate(withDuration: 0.2) { self.fullscreenGear.alpha = visible ? 1 : 0 }
        guard visible else { return }
        let w = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            if self.pm.player.rate > 0 { self.setFullscreenGear(visible: false) } else { self.setFullscreenGear(visible: true) }
        }
        gearHide = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.5, execute: w)
    }

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        return touch.view !== fullscreenGear && touch.view !== collapseButton && touch.view !== gearButton
    }

    // MARK: ⌄ and ⚙ in the video (not full screen)

    private var inlineTap: UITapGestureRecognizer?
    private var inlineHide: DispatchWorkItem?

    @objc private func inlineTapped() {
        guard !isMini else { return }
        setInlineControls(visible: gearButton.alpha < 0.5)
    }

    /// Like AVKit's controls: hidden 3.5 s after showing while the video plays, stay while paused
    private func setInlineControls(visible: Bool) {
        inlineHide?.cancel()
        UIView.animate(withDuration: 0.2) {
            self.gearButton.alpha = visible ? 1 : 0
        }
        guard visible else { return }
        let w = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            // the visible web player (Weg ①) has its own controls: keep ⌄/⚙ there
            let webVisible = (self.webPlayer?.alpha ?? 0) > 0.5
            self.setInlineControls(visible: !(self.isPlaying && !webVisible))
        }
        inlineHide = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.5, execute: w)
    }

    private func keepControlsOnTop() {
        videoBox.bringSubviewToFront(gearButton)
    }

    func gestureRecognizer(_ g: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        return true
    }

    func playerViewController(_ playerViewController: AVPlayerViewController,
                              willEndFullScreenPresentationWithAnimationCoordinator coordinator: UIViewControllerTransitionCoordinator) {
        coordinator.animate(alongsideTransition: nil) { [weak self] ctx in
            guard let self = self, !ctx.isCancelled else { return }
            self.gearHide?.cancel()
            self.fullscreenGear.removeFromSuperview()
            if let t = self.fullscreenTap { t.view?.removeGestureRecognizer(t) }
            self.fullscreenTap = nil
            self.fullscreenVC = nil
        }
    }

    private func switchSource(_ s: StreamSource, confirmed: Bool = false) {
        if s == .potoken && !confirmed {
            presenter.confirmGoogleAccount { [weak self] in self?.switchSource(s, confirmed: true) }
            return
        }
        if s == .server && (Settings.serverURL ?? "").isEmpty {
            askServerURL { [weak self] ok in
                if ok { self?.switchSource(s) }
            }
            return
        }
        saveCurrentPosition()
        Settings.streamSource = s
        loadDetails()
    }

    private func playbackFailed(_ msg: String) {
        guard Date().timeIntervalSince(lastFailureAlert) > 3, presentedViewController == nil, !isMini else { return }
        lastFailureAlert = Date()
        let a = UIAlertController(title: "Wiedergabe fehlgeschlagen",
                                  message: msg + "\n\nTipp: unter ⚙ eine andere Qualität wählen oder in den Einstellungen die Stream-Quelle wechseln.",
                                  preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Erneut versuchen", style: .default) { [weak self] _ in
            if let o = self?.pm.currentOption { self?.pm.switchTo(o) }
        })
        a.addAction(UIAlertAction(title: "OK", style: .cancel, handler: nil))
        present(a, animated: true, completion: nil)
    }

    // MARK: ⚙ menu (quality, speed, subtitles)

    private func currentResolution() -> String? {
        guard let size = pm.player.currentItem?.presentationSize, size.width > 0 else { return nil }
        return "\(Int(min(size.width, size.height)))p"
    }

    private func qualityDetail() -> String {
        if webPlayer != nil { return "Web-Player" }
        let label = pm.currentOption?.label ?? "–"
        if label.hasPrefix("Auto"), let r = currentResolution() { return "\(label) (\(r))" }
        return label
    }

    @objc private func gearTapped() {
        if fullscreenVC != nil { gearHide?.cancel() }
        showPlayerMenu()
    }

    private func showPlayerMenu() {
        var entries: [MenuEntry] = []
        let sources = sourceEntries()
        entries.append(MenuEntry.sub("Wiedergabe-Weg", icon: "⇄", detail: Settings.streamSource.title) {
            return ("Wiedergabe-Weg", sources)
        })
        if webPlayer != nil {
            entries.append(MenuEntry("Qualität", icon: "⚙", detail: "wählt der Web-Player"))
        } else {
            entries.append(MenuEntry.sub("Qualität", icon: "⚙", detail: qualityDetail()) { [weak self] in
                guard let self = self else { return ("Qualität", []) }
                let current = self.pm.currentOption?.label
                let list = self.pm.options.map { o in
                    MenuEntry(o.label, checked: o.label == current) { [weak self] in
                        self?.selectQuality(o)
                    }
                }
                return ("Qualität (wird gemerkt)", list)
            })
        }
        if webPlayer == nil, let item = pm.player.currentItem,
           let group = item.asset.mediaSelectionGroup(forMediaCharacteristic: .audible), group.options.count > 1 {
            let current = item.currentMediaSelection.selectedMediaOption(in: group)
            let id = video.videoId
            entries.append(MenuEntry.sub("Tonspur", icon: "🔊", detail: current?.displayName ?? "–") {
                let list = group.options.map { o in
                    MenuEntry(o.displayName, checked: o == current) {
                        item.select(o, in: group)
                        // only for this video; all others follow the setting
                        AudioTracks.setOverride(AudioTracks.preferenceCode(
                            language: o.extendedLanguageTag ?? o.locale?.languageCode, displayName: o.displayName), for: id)
                    }
                }
                return ("Tonspur (nur für dieses Video)", list)
            })
        } else if webPlayer == nil, let m = details?.master, m.audioChoices.count > 1 {
            // YouTube's HLS (③): one set of variants per language → choosing rebuilds the master
            let current = m.audioCode
            entries.append(MenuEntry.sub("Tonspur", icon: "🔊",
                                         detail: m.audioChoices.first { $0.code == current }?.name ?? "–") { [weak self] in
                let list = m.audioChoices.map { c in
                    MenuEntry(c.name, checked: c.code == current) { [weak self] in
                        guard let self = self else { return }
                        AudioTracks.setOverride(c.code, for: self.video.videoId)
                        self.reloadAudioLanguage()
                    }
                }
                return ("Tonspur (nur für dieses Video)", list)
            })
        }
        let speed = pm.speed
        entries.append(MenuEntry.sub("Wiedergabegeschwindigkeit", icon: "⏱", detail: speed == 1 ? "Normal" : Fmt.speed(speed)) {
            let speeds: [Float] = [0.25, 0.5, 0.75, 1, 1.25, 1.5, 1.75, 2]
            let list = speeds.map { s in
                MenuEntry(s == 1 ? "Normal" : Fmt.speed(s), checked: s == PlayerManager.shared.speed) { [weak self] in
                    PlayerManager.shared.speed = s
                    self?.webPlayer?.setRate(s)
                }
            }
            return ("Wiedergabegeschwindigkeit", list)
        })
        let captions = webPlayer != nil ? [] : (details?.captions ?? [])
        let web = webPlayer != nil
        let activeURL = activeCaption?.url
        entries.append(MenuEntry.sub("Untertitel", icon: "💬", detail: activeCaption?.name ?? "Aus") { [weak self] in
            var list = [MenuEntry("Aus", checked: activeURL == nil) { [weak self] in self?.setCaption(nil) }]
            for t in captions {
                list.append(MenuEntry(t.name, checked: t.url == activeURL) { [weak self] in
                    self?.setCaption(t)
                })
            }
            if captions.isEmpty {
                list.append(MenuEntry(web ? "Im Web-Player: CC-Knopf im Video" : "Keine Untertitel verfügbar"))
            }
            _ = self
            return ("Untertitel", list)
        })
        let vid = video.videoId
        let repeating = pm.repeatVideoId == vid
        entries.append(MenuEntry("Wiederholen", icon: "🔁", detail: repeating ? "An" : "Aus", checked: repeating) { [weak self] in
            self?.pm.repeatVideoId = repeating ? nil : vid
        })
        entries.append(MenuEntry("Stream-Infos", icon: "ℹ︎") { [weak self] in self?.showStreamInfo() })
        presenter.presentMenu(entries)
    }

    private func selectQuality(_ o: StreamOption) {
        Settings.lastQualityLabel = o.label
        if o.label == pm.currentOption?.label && pm.player.currentItem?.status != .failed { return }
        pm.switchTo(o)
        updateQualityUI()
    }

    private func setCaption(_ t: CaptionTrack?) {
        activeCaption = t
        cues = []
        subtitleLabel.isHidden = true
        guard let track = t else { return }
        InnerTube.shared.captions(track) { [weak self] list in
            guard let self = self, self.activeCaption?.url == track.url else { return }
            self.cues = list
        }
    }

    /// Same video, other language from YouTube's HLS (③), at the same position and quality
    private func reloadAudioLanguage() {
        guard var d = details, let text = d.master?.sourceText, let m = HLSMaster(text: text, videoId: video.videoId) else { return }
        m.startLabel = d.master?.startLabel
        d.master = m
        details = d
        let opts = Streams.options(for: d)
        let label = pm.currentOption?.label
        guard let o = opts.first(where: { $0.label == label }) ?? Streams.preferred(opts) else { return }
        pm.play(d, options: opts, option: o, startAt: pm.position, isRecovery: true)
    }

    private func showStreamInfo() {
        var lines: [String] = []
        let source = details?.sourceName ?? ""
        lines.append("Quelle: " + (source.isEmpty ? "–" : source))
        lines.append("Weg: " + Settings.streamSource.title
            + (Settings.streamSource == .auto ? " → " + Settings.effectiveSource(for: video.videoId).title : ""))
        if Settings.streamSource == .auto && !Settings.autoLog.isEmpty {
            lines.append("Übersprungen: " + Settings.autoLog.suffix(2).joined(separator: " | "))
        }
        if let w = webPlayer {
            lines.append("Position: " + Fmt.duration(Int(w.time)) + " / " + Fmt.duration(Int(w.duration)))
            let log = w.log.suffix(6)
            lines.append(log.isEmpty ? "Keine Fehler." : "Letzte Meldungen:\n" + log.joined(separator: "\n"))
            presenter.showAlert("Stream-Infos", lines.joined(separator: "\n"))
            return
        }
        lines.append("Qualität: " + qualityDetail())
        lines.append("Position: " + Fmt.duration(Int(pm.position)))
        let log = pm.errorLog.suffix(8)
        lines.append(log.isEmpty ? "Keine Fehler." : "Letzte Meldungen:\n" + log.joined(separator: "\n"))
        presenter.showAlert("Stream-Infos", lines.joined(separator: "\n"))
    }

    // MARK: Actions

    private func share(from source: UIView) {
        guard let url = video.shareURL else { return }
        let vc = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        if let pop = vc.popoverPresentationController {
            pop.sourceView = source
            pop.sourceRect = source.bounds
        }
        present(vc, animated: true, completion: nil)
    }

    private func toggleSubscription() {
        guard let id = video.authorId else { return }
        Store.shared.toggleSubscription(ChannelRef(authorId: id, author: video.author ?? "",
                                                   thumbnail: details?.authorThumb ?? video.authorThumb))
    }

    private func toggleLike() {
        guard Account.isLoggedIn else {
            showAlert("Anmelden", "Zum Liken melde dich mit Google an: Mediathek → ⚙ → „Mit Google anmelden“.")
            return
        }
        let id = video.videoId
        InnerTube.shared.like(id, remove: liked) { [weak self] ok in
            guard let self = self, self.video.videoId == id else { return }
            if ok { self.liked.toggle() } else { self.showAlert("Fehler", "„Mag ich“ konnte nicht gesetzt werden.") }
            self.table.reloadData()
        }
    }

    private func openChannelFromPlayer() {
        guard let id = video.authorId else { return }
        host?.minimizeAndPush(ChannelViewController(channelId: id, name: video.author ?? ""))
    }

    private func showDescription() {
        presentSheet(title: "Beschreibung", content: DescriptionViewController(video: video, details: details))
    }

    private func showComments() {
        let vc: CommentsViewController
        if comments.isEmpty {
            vc = CommentsViewController(initial: [], token: details?.commentsToken, videoId: video.videoId)
        } else {
            vc = CommentsViewController(initial: comments, token: commentsNext, videoId: video.videoId)
        }
        presentSheet(title: "Kommentare", content: vc)
    }

    @objc private func storeChanged() {
        // Always reload completely (partial updates can crash while the row count changes)
        refreshPlayerInfo()
        table.reloadData()
    }

    // MARK: Background playback

    // iOS pauses videos when the app goes to the background, as long as the player is attached to a video layer.
    // So detach as soon as the app becomes inactive (home button, lock) and keep playing right away in the background.
    /// iOS 14.2+ (and iPad): picture in picture can take over, so the picture must stay attached at first
    private var autoPiP: Bool {
        if #available(iOS 14.2, *) {
            return AVPictureInPictureController.isPictureInPictureSupported() && webPlayer == nil
        }
        return false
    }

    @objc private func appWillResignActive() {
        wasPlaying = isPlaying
        if wasPlaying { PlayerManager.activateAudio() }
        guard Settings.backgroundAudio, !pipActive, wasPlaying, pm.current != nil, !autoPiP else { return }
        attachPicture(false)
    }

    @objc private func appDidEnterBackground() {
        guard Settings.backgroundAudio, !pipActive, wasPlaying, pm.current != nil else { return }
        let keepPlaying = { [weak self] in
            guard let self = self, !self.pipActive else { return }
            self.attachPicture(false)
            PlayerManager.activateAudio()
            self.pm.player.play()
            self.pm.updateNowPlaying()
        }
        if autoPiP {
            // picture in picture starts a moment later; if it does not, continue with sound only
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: keepPlaying)
        } else {
            keepPlaying()
        }
    }

    @objc private func appDidBecomeActive() {
        attachPicture(true)
    }

    /// picture on/off at the visible player (off: iOS keeps playing the sound in the background)
    private func attachPicture(_ on: Bool) {
        if let pv = playerView {
            pv.showsVideo = on
            fullPlayer?.playerView.showsVideo = on
        } else if on {
            if avc.player == nil { avc.player = pm.player }
        } else {
            avc.player = nil
        }
    }

    // MARK: Own player (Youto12-Player)

    private func wire(_ pv: VideoPlayerView) {
        pv.onCollapse = { [weak self] in self?.collapseTapped() }
        pv.onGear = { [weak self] in self?.showPlayerMenu() }
        pv.onCaptions = { [weak self] in self?.showCaptionMenu() }
        pv.onPrevious = { [weak self] in self?.playPrevious() }
        pv.onNext = { [weak self] in self?.playNext() }
        pv.onFullscreen = { [weak self] in self?.toggleFullscreen() }
        pv.onLike = { [weak self] in self?.toggleLike() }
        pv.onDislike = { [weak self] in self?.toggleDislike() }
        pv.onSave = { [weak self] in
            guard let self = self else { return }
            Store.shared.toggleFavorite(self.video)
            self.refreshPlayerInfo()
        }
        // these open a page of their own: from full screen back to the video page first
        pv.onComments = { [weak self] in self?.leaveFullscreen { self?.showComments() } }
        pv.onShare = { [weak self] _ in
            self?.leaveFullscreen {
                guard let self = self else { return }
                self.share(from: self.playerView ?? self.videoBox)
            }
        }
        pv.onMore = { [weak self] in
            self?.leaveFullscreen {
                guard let self = self else { return }
                self.showVideoMenu(self.video)
            }
        }
        pv.onMoreVideos = { [weak self] in self?.showMoreVideos() }
        pv.setTitle(video.title, channel: video.author)
    }

    /// "Weitere Videos" over the full-screen player (chips + cards); inline: the list below the video
    private func showMoreVideos() {
        guard let host = fullPlayer?.view else {
            if (details?.recommended.count ?? 0) > 0 {
                table.scrollToRow(at: IndexPath(row: 0, section: 1), at: .top, animated: true)
            }
            return
        }
        let panel = MoreVideosView(current: video, related: details?.recommended ?? [])
        panel.frame = host.bounds
        panel.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        panel.alpha = 0
        host.addSubview(panel)
        UIView.animate(withDuration: 0.2) { panel.alpha = 1 }
        let close: () -> Void = { [weak panel] in
            UIView.animate(withDuration: 0.2, animations: { panel?.alpha = 0 }, completion: { _ in panel?.removeFromSuperview() })
        }
        panel.onClose = close
        panel.onPlay = { [weak self] v in
            close()
            self?.load(v)
        }
        panel.onMenu = { [weak self] v in self?.presenter.showVideoMenu(v) }
    }

    private var nextVideo: Video? {
        return details?.recommended.first { $0.isShort != true }
    }

    /// title, like/save state and the next video in both players
    private func refreshPlayerInfo() {
        for pv in [playerView, fullPlayer?.playerView].compactMap({ $0 }) {
            pv.setTitle(video.title, channel: video.author)
            pv.setLiked(liked, disliked: disliked)
            pv.setSaved(Store.shared.isFavorite(video.videoId))
            pv.setNextVideo(nextVideo)
            pv.setHasNext(nextVideo != nil)
        }
    }

    private func playPrevious() {
        // like the usual apps: more than 3 s in → to the start, otherwise the video before
        if pm.position > 3 || previousVideos.isEmpty {
            pm.player.seek(to: .zero)
            return
        }
        let v = previousVideos.removeLast()
        load(v)
        previousVideos.removeLast()           // load() put the current one on the stack
    }

    private func playNext() {
        guard let v = nextVideo else { return }
        load(v)
    }

    private func showCaptionMenu() {
        let captions = details?.captions ?? []
        let activeURL = activeCaption?.url
        var list = [MenuEntry("Aus", checked: activeURL == nil) { [weak self] in self?.setCaption(nil) }]
        for t in captions {
            list.append(MenuEntry(t.name, checked: t.url == activeURL) { [weak self] in self?.setCaption(t) })
        }
        if captions.isEmpty { list.append(MenuEntry("Keine Untertitel verfügbar")) }
        presenter.presentMenu(list)
    }

    private func toggleDislike() {
        guard Account.isLoggedIn else {
            presenter.showAlert("Anmelden", "Dafür melde dich mit Google an: Mediathek → ⚙ → „Mit Google anmelden“.")
            return
        }
        let id = video.videoId
        InnerTube.shared.dislike(id, remove: disliked) { [weak self] ok in
            guard let self = self, self.video.videoId == id, ok else { return }
            self.disliked.toggle()
            if self.disliked { self.liked = false }
            self.table.reloadData()
        }
    }

    // MARK: Full screen with the own player

    private func toggleFullscreen() {
        if fullPlayer != nil { leaveFullscreen(nil) } else { enterFullscreen() }
    }

    private var videoIsPortrait: Bool {
        let s = pm.player.currentItem?.presentationSize ?? .zero
        return s.height > s.width && s.width > 0
    }

    private func enterFullscreen() {
        guard fullPlayer == nil, !isMini, presentedViewController == nil, host?.presentedViewController == nil else { return }
        let fs = FullscreenPlayerController(portraitVideo: videoIsPortrait)
        fs.playerView.attach(pm.player)
        wire(fs.playerView)
        fullPlayer = fs
        fullscreenVC = fs
        moveOverlay(to: fs.playerView.overlay)
        refreshPlayerInfo()
        (host ?? self).present(fs, animated: true, completion: nil)
    }

    /// closes the full screen (if open), then `then`
    private func leaveFullscreen(_ then: (() -> Void)?) {
        guard let fs = fullPlayer else { then?(); return }
        fullPlayer = nil
        fullscreenVC = nil
        if let pv = playerView { moveOverlay(to: pv.overlay) }
        fs.dismiss(animated: true) {
            fs.playerView.detach()
            then?()
        }
    }

    /// cover picture and subtitles into the visible player
    private func moveOverlay(to overlay: UIView) {
        audioCover.removeFromSuperview()
        audioCover.frame = overlay.bounds
        overlay.addSubview(audioCover)
        subtitleLabel.removeFromSuperview()
        overlay.addSubview(subtitleLabel)
        NSLayoutConstraint.activate([
            subtitleLabel.centerXAnchor.constraint(equalTo: overlay.centerXAnchor),
            subtitleLabel.bottomAnchor.constraint(equalTo: overlay.bottomAnchor, constant: -40),
            subtitleLabel.widthAnchor.constraint(lessThanOrEqualTo: overlay.widthAnchor, multiplier: 0.9)
        ])
    }

    /// turning the phone: landscape → full screen, upright → back (only for landscape videos)
    @objc private func deviceRotated() {
        guard Settings.autoRotate, playerView != nil, !isMini, view.window != nil, !videoIsPortrait, pm.current != nil else { return }
        switch UIDevice.current.orientation {
        case .landscapeLeft, .landscapeRight:
            if fullPlayer == nil && host?.presentedViewController == nil { enterFullscreen() }
        case .portrait:
            if fullPlayer != nil { leaveFullscreen(nil) }
        default:
            break
        }
    }

    // picture in picture of the own player
    func pictureInPictureControllerWillStartPictureInPicture(_ c: AVPictureInPictureController) {
        pipActive = true
        attachPicture(true)
    }

    func pictureInPictureControllerDidStopPictureInPicture(_ c: AVPictureInPictureController) {
        pipActive = false
    }

    // MARK: Picture in picture (iPad; iPhone from iOS 14)

    func playerViewControllerWillStartPictureInPicture(_ playerViewController: AVPlayerViewController) {
        pipActive = true
        attachPicture(true)
    }

    func playerViewControllerDidStopPictureInPicture(_ playerViewController: AVPlayerViewController) {
        pipActive = false
    }

    func playerViewController(_ playerViewController: AVPlayerViewController,
                              restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler: @escaping (Bool) -> Void) {
        host?.setMini(false, animated: false)
        completionHandler(true)
    }

    // MARK: Table

    private var hasStatusRow: Bool { return isLoadingDetails || errorText != nil }

    func numberOfSections(in tableView: UITableView) -> Int { return 2 }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        if section == 0 { return hasStatusRow ? 2 : 1 }
        return details?.recommended.count ?? 0
    }

    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        return indexPath.section == 1 ? FeedCell.height(for: tableView.bounds.width) : UITableView.automaticDimension
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if indexPath.section == 1 {
            let cell = tableView.dequeueReusableCell(withIdentifier: FeedCell.reuse, for: indexPath) as! FeedCell
            if let d = details, indexPath.row < d.recommended.count {
                let v = d.recommended[indexPath.row]
                cell.configure(v, progress: 0)
                cell.onMore = { [weak self] in self?.showVideoMenu(v) }
                cell.onChannel = { [weak self] in
                    guard let id = v.authorId else { return }
                    self?.host?.minimizeAndPush(ChannelViewController(channelId: id, name: v.author ?? ""))
                }
            }
            return cell
        }
        if indexPath.row == 1 {
            let cell = tableView.dequeueReusableCell(withIdentifier: "Status", for: indexPath)
            cell.backgroundColor = Theme.bg
            cell.selectionStyle = .none
            cell.textLabel?.numberOfLines = 0
            cell.textLabel?.font = UIFont.systemFont(ofSize: 14)
            if let e = errorText {
                cell.textLabel?.textColor = Theme.accent
                cell.textLabel?.text = "⚠︎ \(e)\n\nTippen zum erneut Versuchen."
            } else {
                cell.textLabel?.textColor = Theme.secondary
                cell.textLabel?.text = "Lädt …"
            }
            return cell
        }
        let cell = tableView.dequeueReusableCell(withIdentifier: VideoInfoCell.reuse, for: indexPath) as! VideoInfoCell
        // counts follow likes and subscriptions (YouTube gives the count for "liked"; subscribers ±1)
        var shown = details
        let subscribed = Store.shared.isSubscribed(video.authorId)
        if var s = shown {
            if liked, let l = s.likeTextLiked { s.likeText = l }
            let before = subscribedAtLoad ?? subscribed
            s.subText = Fmt.bump(s.subText, by: (subscribed ? 1 : 0) - (before ? 1 : 0))
            shown = s
        }
        cell.configure(video: video, details: shown,
                       subscribed: subscribed,
                       favorite: Store.shared.isFavorite(video.videoId),
                       liked: liked,
                       quality: webPlayer != nil ? "Web" : pm.currentOption?.label,
                       commentPreview: comments.first,
                       hasComments: details?.commentsToken != nil)
        cell.onChannel = { [weak self] in self?.openChannelFromPlayer() }
        cell.onSubscribe = { [weak self] in self?.toggleSubscription() }
        cell.onLike = { [weak self] in self?.toggleLike() }
        cell.onShare = { [weak self] src in self?.share(from: src) }
        cell.onSave = { [weak self] in
            guard let self = self else { return }
            Store.shared.toggleFavorite(self.video)
        }
        cell.onQuality = { [weak self] in self?.showPlayerMenu() }
        cell.onDownload = { [weak self] in
            guard let self = self else { return }
            self.showDownloadMenu(self.video)
        }
        cell.onDescription = { [weak self] in self?.showDescription() }
        cell.onComments = { [weak self] in self?.showComments() }
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if indexPath.section == 0 {
            if indexPath.row == 1 && errorText != nil {
                if let d = details {
                    errorText = nil
                    startPlayback(d)
                    table.reloadData()
                } else {
                    loadDetails()
                }
            }
            return
        }
        guard let d = details, indexPath.row < d.recommended.count else { return }
        let v = d.recommended[indexPath.row]
        if v.isShort == true {
            host?.minimizeAndPush(ShortsViewController(videos: [v], start: 0))
        } else {
            load(v)
        }
    }
}
