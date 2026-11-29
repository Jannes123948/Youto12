import UIKit
import AVKit
import AVFoundation

final class PlayerViewController: UIViewController, UITableViewDataSource, UITableViewDelegate, AVPlayerViewControllerDelegate {
    private var video: Video
    private var details: VideoDetails?
    private var errorText: String?
    private var isLoadingDetails = false
    private var descExpanded = false
    private var pipActive = false
    private var wasPlaying = false
    private var generation = 0
    private var lastFailureAlert = Date.distantPast

    private let avc = AVPlayerViewController()
    private let videoBox = UIView()
    private let audioCover = RemoteImageView()
    private let qualityBadge = UIButton(type: .system)
    private let table = UITableView(frame: .zero, style: .plain)
    private var pm: PlayerManager { return PlayerManager.shared }

    init(video: Video) {
        self.video = video
        super.init(nibName: nil, bundle: nil)
        hidesBottomBarWhenPushed = true
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.bg
        navigationItem.largeTitleDisplayMode = .never

        videoBox.backgroundColor = .black
        videoBox.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(videoBox)

        addChild(avc)
        avc.view.translatesAutoresizingMaskIntoConstraints = false
        videoBox.addSubview(avc.view)
        avc.didMove(toParent: self)
        avc.player = pm.player
        avc.delegate = self
        avc.allowsPictureInPicturePlayback = true
        avc.updatesNowPlayingInfoCenter = false

        if let overlay = avc.contentOverlayView {
            audioCover.translatesAutoresizingMaskIntoConstraints = false
            audioCover.contentMode = .scaleAspectFit
            audioCover.isHidden = true
            overlay.addSubview(audioCover)
            NSLayoutConstraint.activate([
                audioCover.topAnchor.constraint(equalTo: overlay.topAnchor),
                audioCover.bottomAnchor.constraint(equalTo: overlay.bottomAnchor),
                audioCover.leadingAnchor.constraint(equalTo: overlay.leadingAnchor),
                audioCover.trailingAnchor.constraint(equalTo: overlay.trailingAnchor)
            ])
        }

        // Qualitäts-Knopf im Video (wie bei YouTube)
        qualityBadge.translatesAutoresizingMaskIntoConstraints = false
        qualityBadge.setTitleColor(.white, for: .normal)
        qualityBadge.titleLabel?.font = UIFont.systemFont(ofSize: 13, weight: .semibold)
        qualityBadge.backgroundColor = UIColor(white: 0, alpha: 0.55)
        qualityBadge.layer.cornerRadius = 13
        qualityBadge.contentEdgeInsets = UIEdgeInsets(top: 4, left: 10, bottom: 4, right: 10)
        qualityBadge.isHidden = true
        qualityBadge.addTarget(self, action: #selector(qualityBadgeTapped), for: .touchUpInside)
        videoBox.addSubview(qualityBadge)
        NSLayoutConstraint.activate([
            qualityBadge.trailingAnchor.constraint(equalTo: videoBox.trailingAnchor, constant: -8),
            qualityBadge.topAnchor.constraint(equalTo: videoBox.topAnchor, constant: 44),
            qualityBadge.heightAnchor.constraint(equalToConstant: 26)
        ])

        Theme.styleTable(table)
        table.translatesAutoresizingMaskIntoConstraints = false
        table.dataSource = self
        table.delegate = self
        table.estimatedRowHeight = 220
        table.register(VideoCell.self, forCellReuseIdentifier: VideoCell.reuse)
        table.register(VideoInfoCell.self, forCellReuseIdentifier: VideoInfoCell.reuse)
        table.register(UITableViewCell.self, forCellReuseIdentifier: "Status")
        view.addSubview(table)

        let guide = view.safeAreaLayoutGuide
        let aspect = videoBox.heightAnchor.constraint(equalTo: videoBox.widthAnchor, multiplier: 9.0 / 16.0)
        aspect.priority = .defaultHigh
        NSLayoutConstraint.activate([
            videoBox.topAnchor.constraint(equalTo: guide.topAnchor),
            videoBox.leadingAnchor.constraint(equalTo: guide.leadingAnchor),
            videoBox.trailingAnchor.constraint(equalTo: guide.trailingAnchor),
            aspect,
            videoBox.heightAnchor.constraint(lessThanOrEqualTo: guide.heightAnchor, multiplier: 0.8),
            avc.view.topAnchor.constraint(equalTo: videoBox.topAnchor),
            avc.view.bottomAnchor.constraint(equalTo: videoBox.bottomAnchor),
            avc.view.leadingAnchor.constraint(equalTo: videoBox.leadingAnchor),
            avc.view.trailingAnchor.constraint(equalTo: videoBox.trailingAnchor),
            table.topAnchor.constraint(equalTo: videoBox.bottomAnchor),
            table.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            table.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            table.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])

        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(appWillResignActive),
                       name: UIApplication.willResignActiveNotification, object: nil)
        nc.addObserver(self, selector: #selector(appDidEnterBackground),
                       name: UIApplication.didEnterBackgroundNotification, object: nil)
        nc.addObserver(self, selector: #selector(appDidBecomeActive),
                       name: UIApplication.didBecomeActiveNotification, object: nil)
        nc.addObserver(self, selector: #selector(storeChanged), name: .storeChanged, object: nil)

        loadDetails()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        avc.player = pm.player
        pm.onFailure = { [weak self] msg in self?.playbackFailed(msg) }
        // Zurück aus einem anderen Video (z. B. über einen Kanal): eigenes Video wieder starten
        if let d = details, pm.currentVideoId != d.video.videoId {
            startPlayback(d)
            table.reloadData()
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if isMovingFromParent {
            pm.stop()
        }
    }

    // MARK: Laden & Abspielen

    private func loadDetails() {
        generation += 1
        let gen = generation
        details = nil
        errorText = nil
        isLoadingDetails = true
        descExpanded = false
        audioCover.setURL(video.largeThumbnailURL)
        table.reloadData()
        InnerTube.shared.videoDetails(video.videoId) { [weak self] result in
            guard let self = self, gen == self.generation else { return }
            self.isLoadingDetails = false
            switch result {
            case .success(let d):
                self.details = d
                var v = d.video
                if v.publishedText == nil { v.publishedText = self.video.publishedText }
                v.isShort = self.video.isShort
                self.video = v
                self.startPlayback(d)
            case .failure(let e):
                self.errorText = e.localizedDescription
            }
            self.table.reloadData()
        }
    }

    private func startPlayback(_ d: VideoDetails) {
        let opts = Streams.options(for: d)
        guard let choice = Streams.preferred(opts) else {
            errorText = "Für dieses Video wurden keine abspielbaren Streams gefunden."
            return
        }
        let start = Store.shared.resumePosition(d.video.videoId, length: d.video.lengthSeconds)
        Store.shared.addHistory(video)
        pm.play(d, options: opts, option: choice, startAt: start)
        updateAudioCover()
    }

    private func updateAudioCover() {
        audioCover.isHidden = !(pm.currentOption?.audioOnly ?? false)
        let label = pm.currentOption?.label ?? ""
        qualityBadge.setTitle(label.isEmpty ? "⚙" : "⚙ " + label, for: .normal)
        qualityBadge.isHidden = pm.options.isEmpty
    }

    @objc private func qualityBadgeTapped() {
        chooseQuality(from: qualityBadge)
    }

    private func playbackFailed(_ msg: String) {
        guard Date().timeIntervalSince(lastFailureAlert) > 3, presentedViewController == nil else { return }
        lastFailureAlert = Date()
        let a = UIAlertController(title: "Wiedergabe fehlgeschlagen",
                                  message: msg + "\n\nTipp: eine andere Qualität wählen, z. B. „360p (MP4)“.",
                                  preferredStyle: .alert)
        if pm.options.count > 1 {
            a.addAction(UIAlertAction(title: "Andere Qualität", style: .default) { [weak self] _ in
                self?.chooseQuality(from: nil)
            })
        }
        a.addAction(UIAlertAction(title: "Erneut versuchen", style: .default) { [weak self] _ in
            if let o = self?.pm.currentOption { self?.pm.switchTo(o) }
        })
        a.addAction(UIAlertAction(title: "OK", style: .cancel, handler: nil))
        present(a, animated: true, completion: nil)
    }

    // MARK: Aktionen

    private func currentResolution() -> String? {
        guard let size = pm.player.currentItem?.presentationSize, size.width > 0 else { return nil }
        return "\(Int(min(size.width, size.height)))p"
    }

    private func chooseQuality(from source: UIView?) {
        guard !pm.options.isEmpty else { return }
        let now = currentResolution().map { "Aktuell: \($0)" }
        let sheet = UIAlertController(title: "Qualität", message: now, preferredStyle: .actionSheet)
        for o in pm.options {
            let mark = o.label == pm.currentOption?.label ? "✓ " : ""
            sheet.addAction(UIAlertAction(title: mark + o.label, style: .default) { [weak self] _ in
                self?.pm.switchTo(o)
                self?.updateAudioCover()
                self?.table.reloadData()
            })
        }
        sheet.addAction(UIAlertAction(title: "Abbrechen", style: .cancel, handler: nil))
        presentSheet(sheet, from: source)
    }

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
        Store.shared.toggleSubscription(ChannelRef(authorId: id, author: video.author ?? "", thumbnail: details?.authorThumb))
    }

    @objc private func storeChanged() {
        if table.numberOfSections > 0 && table.numberOfRows(inSection: 0) > 0 {
            table.reloadRows(at: [IndexPath(row: 0, section: 0)], with: .none)
        }
    }

    // MARK: Hintergrund-Wiedergabe

    // iOS pausiert Videos, sobald die App in den Hintergrund geht, solange der Player an einer Bildschicht hängt.
    // Deshalb schon beim Inaktivwerden (Home-Taste, Sperren) trennen und im Hintergrund sofort weiterspielen.
    @objc private func appWillResignActive() {
        wasPlaying = pm.player.rate > 0
        guard Settings.backgroundAudio, !pipActive, wasPlaying, pm.current != nil else { return }
        avc.player = nil
    }

    @objc private func appDidEnterBackground() {
        guard Settings.backgroundAudio, !pipActive, wasPlaying, pm.current != nil else { return }
        avc.player = nil
        pm.player.play()
        pm.updateNowPlaying()
    }

    @objc private func appDidBecomeActive() {
        if avc.player == nil { avc.player = pm.player }
    }

    // MARK: Bild-in-Bild (iPad)

    func playerViewControllerWillStartPictureInPicture(_ playerViewController: AVPlayerViewController) {
        pipActive = true
    }

    func playerViewControllerDidStopPictureInPicture(_ playerViewController: AVPlayerViewController) {
        pipActive = false
    }

    func playerViewController(_ playerViewController: AVPlayerViewController,
                              restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler: @escaping (Bool) -> Void) {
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
        return indexPath.section == 1 ? VideoCell.height : UITableView.automaticDimension
    }

    func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        guard section == 1, !(details?.recommended.isEmpty ?? true) else { return nil }
        let l = UILabel()
        l.text = "   Ähnliche Videos"
        l.font = UIFont.systemFont(ofSize: 15, weight: .semibold)
        l.textColor = Theme.secondary
        l.backgroundColor = Theme.bg
        return l
    }

    func tableView(_ tableView: UITableView, heightForHeaderInSection section: Int) -> CGFloat {
        guard section == 1, !(details?.recommended.isEmpty ?? true) else { return 0 }
        return 32
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if indexPath.section == 1 {
            let cell = tableView.dequeueReusableCell(withIdentifier: VideoCell.reuse, for: indexPath) as! VideoCell
            if let d = details { cell.configure(d.recommended[indexPath.row]) }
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
        cell.configure(video: video, details: details,
                       subscribed: Store.shared.isSubscribed(video.authorId),
                       favorite: Store.shared.isFavorite(video.videoId),
                       quality: pm.currentOption?.label,
                       expanded: descExpanded)
        cell.onChannel = { [weak self] in
            guard let self = self, let id = self.video.authorId else { return }
            self.openChannel(id: id, name: self.video.author ?? "")
        }
        cell.onSubscribe = { [weak self] in self?.toggleSubscription() }
        cell.onFavorite = { [weak self] in
            guard let self = self else { return }
            Store.shared.toggleFavorite(self.video)
        }
        cell.onQuality = { [weak self] src in self?.chooseQuality(from: src) }
        cell.onShare = { [weak self] src in self?.share(from: src) }
        cell.onToggleDescription = { [weak self] in
            guard let self = self else { return }
            self.descExpanded.toggle()
            self.table.reloadRows(at: [IndexPath(row: 0, section: 0)], with: .automatic)
        }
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
        guard let d = details else { return }
        video = d.recommended[indexPath.row]
        loadDetails()
        table.setContentOffset(.zero, animated: false)
    }
}
