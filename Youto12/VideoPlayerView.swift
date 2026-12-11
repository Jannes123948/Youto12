import UIKit
import AVFoundation

/// Own player (instead of AVPlayerViewController, which does not show on newer iOS versions):
/// the picture (AVPlayerLayer) and controls like the usual video apps. Works from iOS 12 on.
///
/// Upright (`inline`): ⌄ top left, CC and ⚙ top right, ⏮ ▶︎/❚❚ ⏭ in the middle, time at the bottom left,
/// full screen at the bottom right, red progress bar on the lower edge.
/// Full screen: title and channel at the top, the time above the bar, the actions (like, dislike, comments,
/// save, share, more) at the bottom left and "Weitere Videos" at the bottom right.
final class VideoPlayerView: UIView {
    enum Mode { case inline, fullscreen }

    override class var layerClass: AnyClass { return AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { return layer as! AVPlayerLayer }

    let mode: Mode
    /// cover picture and subtitles (between the picture and the controls)
    let overlay = UIView()

    var onCollapse: (() -> Void)?
    var onCaptions: (() -> Void)?
    var onGear: (() -> Void)?
    var onPrevious: (() -> Void)?
    var onNext: (() -> Void)?
    var onFullscreen: (() -> Void)?
    var onLike: (() -> Void)?
    var onDislike: (() -> Void)?
    var onComments: (() -> Void)?
    var onSave: (() -> Void)?
    var onShare: ((UIView) -> Void)?
    var onMore: (() -> Void)?
    var onMoreVideos: (() -> Void)?
    /// controls shown or hidden (⌄/⚙ of the page follow)
    var onControlsChanged: ((Bool) -> Void)?

    /// false in the mini player: no controls, taps go to the page
    var controlsEnabled = true {
        didSet {
            isUserInteractionEnabled = controlsEnabled
            if !controlsEnabled { setControls(visible: false, animated: false) }
            progressLine.isHidden = !controlsEnabled
        }
    }
    private(set) var controlsVisible = true

    private weak var player: AVPlayer?
    private var timeObserver: Any?
    private var rateObservation: NSKeyValueObservation?
    private var statusObservation: NSKeyValueObservation?
    private var hideWork: DispatchWorkItem?
    private var seeking = false

    private let controls = UIView()
    private let dim = UIView()
    private let collapseButton = UIButton(type: .system)
    private let captionsButton = UIButton(type: .system)
    private let gearButton = UIButton(type: .system)
    private let previousButton = UIButton(type: .system)
    private let playButton = UIButton(type: .system)
    private let nextButton = UIButton(type: .system)
    private let fullButton = UIButton(type: .system)
    private let timeLabel = PaddedLabel()
    private let slider = UISlider()
    private let spinner = UIActivityIndicatorView(style: .whiteLarge)
    /// thin red line on the lower edge while the controls are hidden
    private let progressLine = UIView()
    private let progressFill = UIView()
    private let seekHint = PaddedLabel()
    // full screen only
    private let titleLabel = UILabel()
    private let channelLabel = UILabel()
    private let actions = UIView()
    private let likeButton = UIButton(type: .system)
    private let dislikeButton = UIButton(type: .system)
    private let commentButton = UIButton(type: .system)
    private let saveButton = UIButton(type: .system)
    private let shareButton = UIButton(type: .system)
    private let moreButton = UIButton(type: .system)
    private let moreVideos = UIButton(type: .system)
    private let moreVideosThumb = RemoteImageView()

    /// 0 = play symbol, 1 = pause, 2 = from the start (video ended)
    private var playIcon = 0
    /// time shown as the remaining time ("-x:xx"), tap on the time switches
    private var showRemaining = false

    init(mode: Mode) {
        self.mode = mode
        super.init(frame: .zero)
        backgroundColor = .black
        playerLayer.videoGravity = .resizeAspect
        build()
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit { detach() }

    // MARK: Player

    /// Follows this player (time, ▶︎/❚❚) and shows its picture.
    func attach(_ p: AVPlayer) {
        detach()
        player = p
        playerLayer.player = p
        timeObserver = p.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.25, preferredTimescale: 600),
                                                 queue: .main) { [weak self] _ in self?.updateTime() }
        rateObservation = p.observe(\.timeControlStatus, options: [.initial, .new]) { [weak self] _, _ in
            DispatchQueue.main.async { self?.updatePlayState() }
        }
        statusObservation = p.observe(\.currentItem, options: [.new]) { [weak self] _, _ in
            DispatchQueue.main.async { self?.updateTime() }
        }
    }

    func detach() {
        if let t = timeObserver { player?.removeTimeObserver(t) }
        timeObserver = nil
        rateObservation = nil
        statusObservation = nil
        playerLayer.player = nil
        player = nil
    }

    /// Picture on/off (off in the background: iOS would pause a player with a visible picture)
    var showsVideo: Bool {
        get { return playerLayer.player != nil }
        set { playerLayer.player = newValue ? player : nil }
    }

    // MARK: Content

    func setTitle(_ title: String, channel: String?) {
        titleLabel.text = title
        channelLabel.text = channel
    }

    func setLiked(_ liked: Bool, disliked: Bool) {
        likeButton.tintColor = liked ? Theme.accent : .white
        dislikeButton.tintColor = disliked ? Theme.accent : .white
    }

    func setSaved(_ saved: Bool) {
        saveButton.setImage(Icons.vec(26, saved ? Icons.drawBookmarkFilled : Icons.drawBookmark), for: .normal)
    }

    /// picture of the next video in "Weitere Videos" (nil = hide the button)
    func setNextVideo(_ v: Video?) {
        moreVideos.isHidden = v == nil || mode == .inline
        moreVideosThumb.setURL(v?.thumbnailURL)
    }

    func setHasNext(_ has: Bool) {
        nextButton.alpha = has ? 1 : 0.4
    }

    // MARK: Building

    private func round(_ b: UIButton, _ image: UIImage, size: CGFloat, background: Bool = true) {
        Icons.set(b, image)
        b.backgroundColor = background ? UIColor(white: 0, alpha: 0.4) : .clear
        b.layer.cornerRadius = size / 2
        b.adjustsImageWhenHighlighted = true
    }

    private func build() {
        overlay.isUserInteractionEnabled = false
        addSubview(overlay)

        dim.backgroundColor = UIColor(white: 0, alpha: 0.35)
        dim.isUserInteractionEnabled = false
        controls.addSubview(dim)
        addSubview(controls)

        let big: CGFloat = mode == .fullscreen ? 72 : 64
        let side: CGFloat = mode == .fullscreen ? 52 : 46
        round(collapseButton, Icons.vec(28, Icons.drawChevronDown), size: 44, background: false)
        round(captionsButton, Icons.vec(28, Icons.drawCC), size: 44, background: false)
        round(gearButton, Icons.vec(28, Icons.drawGear), size: 44, background: false)
        round(previousButton, Icons.vec(side * 0.5, Icons.drawPrevious), size: side)
        round(playButton, Icons.vec(big * 0.5, Icons.drawPause), size: big)
        round(nextButton, Icons.vec(side * 0.5, Icons.drawNext), size: side)
        round(fullButton, Icons.vec(24, mode == .inline ? Icons.drawEnterFull : Icons.drawExitFull), size: 44)
        collapseButton.isHidden = mode == .fullscreen
        for b in [collapseButton, captionsButton, gearButton, previousButton, playButton, nextButton, fullButton] {
            controls.addSubview(b)
        }
        collapseButton.addTarget(self, action: #selector(collapseTapped), for: .touchUpInside)
        captionsButton.addTarget(self, action: #selector(captionsTapped), for: .touchUpInside)
        gearButton.addTarget(self, action: #selector(gearTapped), for: .touchUpInside)
        previousButton.addTarget(self, action: #selector(previousTapped), for: .touchUpInside)
        playButton.addTarget(self, action: #selector(playTapped), for: .touchUpInside)
        nextButton.addTarget(self, action: #selector(nextTapped), for: .touchUpInside)
        fullButton.addTarget(self, action: #selector(fullTapped), for: .touchUpInside)

        timeLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 14, weight: .semibold)
        timeLabel.textColor = .white
        timeLabel.backgroundColor = UIColor(white: 0, alpha: 0.45)
        timeLabel.layer.cornerRadius = 14
        timeLabel.clipsToBounds = true
        timeLabel.textAlignment = .center
        controls.addSubview(timeLabel)
        timeLabel.isUserInteractionEnabled = true
        timeLabel.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(timeTapped)))

        slider.minimumTrackTintColor = Theme.accent
        slider.maximumTrackTintColor = UIColor(white: 1, alpha: 0.35)
        slider.setThumbImage(VideoPlayerView.thumbImage(14), for: .normal)
        slider.setThumbImage(VideoPlayerView.thumbImage(18), for: .highlighted)
        slider.addTarget(self, action: #selector(sliderBegan), for: .touchDown)
        slider.addTarget(self, action: #selector(sliderMoved), for: .valueChanged)
        slider.addTarget(self, action: #selector(sliderEnded), for: [.touchUpInside, .touchUpOutside, .touchCancel])
        controls.addSubview(slider)

        spinner.hidesWhenStopped = true
        addSubview(spinner)

        progressLine.backgroundColor = UIColor(white: 1, alpha: 0.3)
        progressLine.isUserInteractionEnabled = false
        progressFill.backgroundColor = Theme.accent
        progressLine.addSubview(progressFill)
        addSubview(progressLine)

        seekHint.font = UIFont.systemFont(ofSize: 15, weight: .bold)
        seekHint.textColor = .white
        seekHint.backgroundColor = UIColor(white: 0, alpha: 0.5)
        seekHint.layer.cornerRadius = 16
        seekHint.clipsToBounds = true
        seekHint.textAlignment = .center
        seekHint.alpha = 0
        addSubview(seekHint)

        if mode == .fullscreen {
            titleLabel.font = UIFont.systemFont(ofSize: 18, weight: .bold)
            titleLabel.textColor = .white
            channelLabel.font = UIFont.systemFont(ofSize: 14, weight: .medium)
            channelLabel.textColor = UIColor(white: 0.85, alpha: 1)
            controls.addSubview(titleLabel)
            controls.addSubview(channelLabel)

            actions.backgroundColor = UIColor(white: 0.2, alpha: 0.75)
            actions.layer.cornerRadius = 26
            controls.addSubview(actions)
            let icons: [(UIButton, UIImage, Selector)] = [
                (likeButton, Icons.vec(26, Icons.drawThumbUp), #selector(likeTapped)),
                (dislikeButton, Icons.vec(26, Icons.drawThumbDown), #selector(dislikeTapped)),
                (commentButton, Icons.vec(26, Icons.drawComment), #selector(commentTapped)),
                (saveButton, Icons.vec(26, Icons.drawBookmark), #selector(saveTapped)),
                (shareButton, Icons.vec(26, Icons.drawShare), #selector(shareTapped)),
                (moreButton, Icons.vec(26, Icons.drawMore), #selector(moreTapped))
            ]
            for (b, img, sel) in icons {
                Icons.set(b, img)
                b.addTarget(self, action: sel, for: .touchUpInside)
                actions.addSubview(b)
            }

            moreVideos.setTitle("Weitere Videos", for: .normal)
            moreVideos.setTitleColor(.white, for: .normal)
            moreVideos.titleLabel?.font = UIFont.systemFont(ofSize: 16, weight: .semibold)
            moreVideos.backgroundColor = UIColor(white: 0.2, alpha: 0.75)
            moreVideos.layer.cornerRadius = 26
            moreVideos.contentHorizontalAlignment = .left
            moreVideos.contentEdgeInsets = UIEdgeInsets(top: 0, left: 18, bottom: 0, right: 0)
            moreVideos.addTarget(self, action: #selector(moreVideosTapped), for: .touchUpInside)
            moreVideosThumb.contentMode = .scaleAspectFill
            moreVideosThumb.clipsToBounds = true
            moreVideosThumb.layer.cornerRadius = 10
            moreVideosThumb.layer.borderColor = UIColor.white.cgColor
            moreVideosThumb.layer.borderWidth = 2
            moreVideosThumb.isUserInteractionEnabled = false
            moreVideos.addSubview(moreVideosThumb)
            moreVideos.isHidden = true
            controls.addSubview(moreVideos)
        }

        // one tap: controls on/off; two taps on the left/right half: 10 s back/forward
        let double = UITapGestureRecognizer(target: self, action: #selector(doubleTapped(_:)))
        double.numberOfTapsRequired = 2
        double.delegate = self
        addGestureRecognizer(double)
        let single = UITapGestureRecognizer(target: self, action: #selector(singleTapped))
        single.require(toFail: double)
        single.delegate = self
        addGestureRecognizer(single)

        updatePlayState()
        updateTime()
    }

    private static func thumbImage(_ d: CGFloat) -> UIImage {
        let r = UIGraphicsImageRenderer(size: CGSize(width: d + 8, height: d + 8))
        return r.image { _ in
            Theme.accent.setFill()
            UIBezierPath(ovalIn: CGRect(x: 4, y: 4, width: d, height: d)).fill()
        }
    }

    // MARK: Layout

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width, h = bounds.height
        overlay.frame = bounds
        controls.frame = bounds
        dim.frame = bounds
        spinner.center = CGPoint(x: w / 2, y: h / 2)
        let safe = mode == .fullscreen ? safeAreaInsets : .zero
        let left = max(12, safe.left + 8), right = max(12, safe.right + 8)

        // middle row
        let big = playButton.layer.cornerRadius * 2, side = previousButton.layer.cornerRadius * 2
        let gap: CGFloat = mode == .fullscreen ? 70 : max(28, min(56, w * 0.1))
        playButton.frame = CGRect(x: (w - big) / 2, y: (h - big) / 2, width: big, height: big)
        previousButton.frame = CGRect(x: playButton.frame.minX - gap - side, y: (h - side) / 2, width: side, height: side)
        nextButton.frame = CGRect(x: playButton.frame.maxX + gap, y: (h - side) / 2, width: side, height: side)
        seekHint.frame = CGRect(x: 0, y: 0, width: 92, height: 32)

        if mode == .inline {
            collapseButton.frame = CGRect(x: 4, y: 4, width: 44, height: 44)
            gearButton.frame = CGRect(x: w - 48, y: 4, width: 44, height: 44)
            captionsButton.frame = CGRect(x: w - 100, y: 4, width: 44, height: 44)
            fullButton.frame = CGRect(x: w - 52, y: h - 64, width: 44, height: 44)
            timeLabel.frame = CGRect(x: 10, y: h - 54, width: timeLabel.intrinsicContentSize.width, height: 28)
            // the bar just above the lower edge: the red dot sits on the line and is not cut off by the edge
            // (user: in portrait the dot was below the bar)
            slider.frame = CGRect(x: -2, y: h - 22, width: w + 4, height: 28)
            progressLine.frame = CGRect(x: 0, y: h - 3, width: w, height: 3)
        } else {
            let top = max(12, safe.top + 6)
            gearButton.frame = CGRect(x: w - right - 44, y: top, width: 44, height: 44)
            captionsButton.frame = CGRect(x: gearButton.frame.minX - 56, y: top, width: 44, height: 44)
            titleLabel.frame = CGRect(x: left + 8, y: top + 2, width: max(0, captionsButton.frame.minX - left - 24), height: 24)
            channelLabel.frame = CGRect(x: left + 8, y: titleLabel.frame.maxY + 2, width: titleLabel.bounds.width, height: 20)
            let bottom = h - max(10, safe.bottom)
            actions.frame = CGRect(x: left, y: bottom - 56, width: 6 * 54 + 12, height: 52)
            for (i, b) in [likeButton, dislikeButton, commentButton, saveButton, shareButton, moreButton].enumerated() {
                b.frame = CGRect(x: 6 + CGFloat(i) * 54, y: 4, width: 54, height: 44)
            }
            let mvw: CGFloat = 230
            moreVideos.frame = CGRect(x: w - right - mvw, y: bottom - 56, width: mvw, height: 52)
            moreVideosThumb.frame = CGRect(x: mvw - 78, y: 5, width: 72, height: 42)
            slider.frame = CGRect(x: left, y: actions.frame.minY - 40, width: w - left - right, height: 30)
            timeLabel.frame = CGRect(x: left, y: slider.frame.minY - 40, width: timeLabel.intrinsicContentSize.width, height: 30)
            fullButton.frame = CGRect(x: w - right - 48, y: slider.frame.minY - 50, width: 44, height: 44)
            progressLine.frame = .zero
        }
        fullButton.layer.cornerRadius = 22
        updateTime()
    }

    // MARK: Controls on/off

    func setControls(visible: Bool, animated: Bool = true) {
        hideWork?.cancel()
        controlsVisible = visible && controlsEnabled
        let show = controlsVisible
        let apply = {
            self.controls.alpha = show ? 1 : 0
            self.progressLine.alpha = show || self.mode == .fullscreen ? 0 : 1
        }
        if animated { UIView.animate(withDuration: 0.2, animations: apply) } else { apply() }
        controls.isUserInteractionEnabled = show
        onControlsChanged?(show)
        if show { scheduleHide() }
    }

    /// hidden after 3.5 s while the video plays (stay while paused)
    private func scheduleHide() {
        hideWork?.cancel()
        let w = DispatchWorkItem { [weak self] in
            guard let self = self, self.isPlaying, !self.seeking else { return }
            self.setControls(visible: false)
        }
        hideWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.5, execute: w)
    }

    private var isPlaying: Bool { return (player?.rate ?? 0) > 0 }

    @objc private func singleTapped() {
        setControls(visible: !controlsVisible)
    }

    @objc private func doubleTapped(_ g: UITapGestureRecognizer) {
        guard let p = player else { return }
        let x = g.location(in: self).x
        let delta: Double = x < bounds.width / 2 ? -10 : 10
        let now = p.currentTime().seconds
        guard now.isFinite else { return }
        p.seek(to: CMTime(seconds: max(0, now + delta), preferredTimescale: 600))
        seekHint.text = delta < 0 ? "« 10 s" : "10 s »"
        seekHint.center = CGPoint(x: delta < 0 ? bounds.width * 0.22 : bounds.width * 0.78, y: bounds.height / 2)
        seekHint.alpha = 1
        UIView.animate(withDuration: 0.4, delay: 0.6, options: [], animations: { self.seekHint.alpha = 0 }, completion: nil)
    }

    // MARK: State

    private func updatePlayState() {
        guard let p = player else { return }
        let waiting = p.timeControlStatus == .waitingToPlayAtSpecifiedRate
        if waiting { spinner.startAnimating() } else { spinner.stopAnimating() }
        playButton.alpha = waiting ? 0 : 1
        let playing = p.rate > 0
        // at the end: "from the start" instead of play
        var ended = false
        if !playing, let item = p.currentItem, item.duration.isNumeric, item.duration.seconds > 1 {
            ended = p.currentTime().seconds >= item.duration.seconds - 0.5
        }
        let icon = playing ? 1 : (ended ? 2 : 0)
        if icon != playIcon {
            playIcon = icon
            let big = playButton.layer.cornerRadius * 2
            playButton.setImage(Icons.vec(big * 0.5, icon == 1 ? Icons.drawPause : (icon == 2 ? Icons.drawReplay : Icons.drawPlay)),
                                for: .normal)
        }
        if playing && controlsVisible { scheduleHide() }
        if !playing && !controlsVisible && controlsEnabled && p.currentItem != nil && !waiting {
            setControls(visible: true)
        }
    }

    private func updateTime() {
        guard !seeking else { return }
        let now = player?.currentTime().seconds ?? 0
        let total = player?.currentItem?.duration.seconds ?? 0
        let t = now.isFinite ? max(0, now) : 0
        let d = total.isFinite && total > 0 ? total : 0
        if showRemaining && d > 0 {
            timeLabel.text = "-" + VideoPlayerView.clock(max(0, d - t))
        } else {
            timeLabel.text = d > 0 ? VideoPlayerView.clock(t) + " / " + VideoPlayerView.clock(d) : VideoPlayerView.clock(t)
        }
        slider.maximumValue = Float(max(d, 1))
        slider.value = Float(min(t, max(d, 1)))
        let f = d > 0 ? CGFloat(t / d) : 0
        progressFill.frame = CGRect(x: 0, y: 0, width: progressLine.bounds.width * f, height: progressLine.bounds.height)
        // always the whole text (sizeToFit left out the label's padding → "0:12 / 2…")
        timeLabel.frame.size = CGSize(width: timeLabel.intrinsicContentSize.width, height: mode == .inline ? 28 : 30)
        if playIcon == 2 && t < d - 1 { updatePlayState() }
    }

    static func clock(_ s: Double) -> String {
        let n = Int(s)
        let h = n / 3600, m = (n % 3600) / 60, sec = n % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
    }

    // MARK: Seeking

    @objc private func sliderBegan() {
        seeking = true
        hideWork?.cancel()
    }

    @objc private func sliderMoved() {
        let total = Double(slider.maximumValue)
        timeLabel.text = VideoPlayerView.clock(Double(slider.value)) + " / " + VideoPlayerView.clock(total)
    }

    @objc private func sliderEnded() {
        let target = Double(slider.value)
        player?.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            DispatchQueue.main.async {
                self?.seeking = false
                self?.updateTime()
            }
        }
        scheduleHide()
    }

    // MARK: Buttons

    @objc private func timeTapped() {
        showRemaining.toggle()
        updateTime()
        scheduleHide()
    }

    @objc private func collapseTapped() { onCollapse?() }
    @objc private func captionsTapped() { onCaptions?(); scheduleHide() }
    @objc private func gearTapped() { hideWork?.cancel(); onGear?() }
    @objc private func previousTapped() { onPrevious?(); scheduleHide() }
    @objc private func nextTapped() { onNext?() }
    @objc private func fullTapped() { onFullscreen?() }
    @objc private func likeTapped() { onLike?(); scheduleHide() }
    @objc private func dislikeTapped() { onDislike?(); scheduleHide() }
    @objc private func commentTapped() { onComments?() }
    @objc private func saveTapped() { onSave?(); scheduleHide() }
    @objc private func shareTapped() { onShare?(shareButton) }
    @objc private func moreTapped() { onMore?() }
    @objc private func moreVideosTapped() { onMoreVideos?() }

    @objc private func playTapped() {
        guard let p = player else { return }
        if p.rate > 0 {
            p.pause()
        } else {
            if let item = p.currentItem, item.duration.isNumeric,
               p.currentTime().seconds >= item.duration.seconds - 0.5 {
                p.seek(to: .zero)
            }
            PlayerManager.activateAudio()
            p.play()
            if PlayerManager.shared.speed != 1 { p.rate = PlayerManager.shared.speed }
        }
        updatePlayState()
        scheduleHide()
    }
}

extension VideoPlayerView: UIGestureRecognizerDelegate {
    /// taps on buttons and the bar belong to them
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        if touch.view is UIControl || touch.view === timeLabel { return false }
        // "Weitere Videos" on top: its own taps (cards, chips)
        var v = touch.view
        while let x = v, x !== self {
            if x is MoreVideosView { return false }
            v = x.superview
        }
        return true
    }
}

/// Full screen with our own player (landscape for landscape videos).
final class FullscreenPlayerController: UIViewController {
    let playerView = VideoPlayerView(mode: .fullscreen)
    var onClose: (() -> Void)?
    private let portraitVideo: Bool

    init(portraitVideo: Bool) {
        self.portraitVideo = portraitVideo
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
        modalTransitionStyle = .crossDissolve
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func loadView() {
        view = playerView
    }

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        return portraitVideo ? .allButUpsideDown : .landscape
    }

    override var preferredInterfaceOrientationForPresentation: UIInterfaceOrientation {
        if portraitVideo { return .portrait }
        // the side the phone is held at
        return UIDevice.current.orientation == .landscapeRight ? .landscapeLeft : .landscapeRight
    }

    override var prefersStatusBarHidden: Bool { return true }
    override var prefersHomeIndicatorAutoHidden: Bool { return true }
}
