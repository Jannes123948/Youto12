import UIKit
import AVFoundation
import MediaPlayer

struct StreamOption {
    enum Kind {
        case hls(String?)
        case hlsAudio
        case url(URL)
    }

    let label: String
    let kind: Kind
    let height: Int
    let audioOnly: Bool
}

enum Streams {
    static func options(for d: VideoDetails) -> [StreamOption] {
        // downloaded: the file first (also as sound only), then the online qualities when they are there
        var out: [StreamOption] = []
        if let l = d.offlineLabel, let u = d.offlineURL {
            if l == Downloads.audioLabel {
                out.append(StreamOption(label: l + " (offline)", kind: .url(u), height: 1, audioOnly: true))
            } else {
                // a downloaded video can also be played as sound only (cover picture, e.g. for music)
                out.append(StreamOption(label: l + " (offline)", kind: .url(u), height: 1, audioOnly: false))
                out.append(StreamOption(label: "Nur Ton (offline)", kind: .url(u), height: 0, audioOnly: true))
            }
        }
        let live = d.video.liveNow == true
        if let m = d.master {
            out.append(StreamOption(label: live ? "Live (Auto)" : "Auto", kind: .hls(nil), height: 100_000, audioOnly: false))
            for q in m.qualities {
                out.append(StreamOption(label: q.label, kind: .hls(q.label), height: q.height, audioOnly: false))
            }
        }
        if let u = d.hlsURL, (d.master?.audioChoices.count ?? 0) <= 1 {
            // YouTube's original stream without our own playlist, as a fallback (not with several
            // languages as separate variants: AVPlayer would take the first one, e.g. Italian)
            out.append(StreamOption(label: d.master == nil ? (live ? "Live" : "Auto") : "Auto (direkt)",
                                    kind: .url(u), height: 99_999, audioOnly: false))
        }
        if let u = d.muxedURL {
            out.append(StreamOption(label: "360p (MP4)", kind: .url(u), height: 360, audioOnly: false))
        }
        if d.master?.audioVariant != nil {
            out.append(StreamOption(label: "Nur Audio", kind: .hlsAudio, height: 0, audioOnly: true))
        } else if let u = d.audioURL, !live {
            out.append(StreamOption(label: "Nur Audio", kind: .url(u), height: 0, audioOnly: true))
        }
        return out
    }

    static func preferred(_ opts: [StreamOption]) -> StreamOption? {
        let videos = opts.filter { !$0.audioOnly }
        // Quality last chosen in a video takes precedence
        if let label = Settings.lastQualityLabel {
            if let exact = opts.first(where: { $0.label == label }) { return exact }
            if label == "Nur Audio" { return opts.first(where: { $0.audioOnly }) ?? videos.first }
            if label.hasPrefix("Auto") { return videos.first ?? opts.first }
            let h = Int(String(label.prefix(while: { $0 >= "0" && $0 <= "9" }))) ?? 0
            if h > 0, let near = videos.first(where: { $0.height <= h }) { return near }
        }
        switch Settings.quality {
        case .best:
            return videos.first ?? opts.first
        case .hd720:
            return videos.first(where: { $0.height <= 720 }) ?? videos.first ?? opts.first
        case .sd360:
            return videos.first(where: { $0.height <= 360 }) ?? videos.last ?? opts.first
        case .audio:
            return opts.first(where: { $0.audioOnly }) ?? videos.first
        }
    }

    /// Builds the AVPlayerItem; for HLS, a loader that must be retained as long as the item plays.
    static func makeItem(_ o: StreamOption, _ d: VideoDetails) -> (AVPlayerItem, HLSLoader?) {
        switch o.kind {
        case .url(let u):
            return (AVPlayerItem(url: u), nil)
        case .hlsAudio:
            if let m = d.master, let text = m.audioPlaylist(),
               let u = URL(string: "\(HLSLoader.scheme)://master/\(d.video.videoId)-audio.m3u8") {
                let loader = HLSLoader(playlist: text, media: m.media)
                let asset = AVURLAsset(url: u)
                asset.resourceLoader.setDelegate(loader, queue: HLSLoader.queue)
                return (AVPlayerItem(asset: asset), loader)
            }
            return (AVPlayerItem(url: URL(fileURLWithPath: "/dev/null")), nil)
        case .hls(let quality):
            if let m = d.master, let u = URL(string: "\(HLSLoader.scheme)://master/\(d.video.videoId).m3u8") {
                let loader = HLSLoader(playlist: m.playlist(label: quality), media: m.media)
                let asset = AVURLAsset(url: u)
                asset.resourceLoader.setDelegate(loader, queue: HLSLoader.queue)
                return (AVPlayerItem(asset: asset), loader)
            }
            if let h = d.hlsURL { return (AVPlayerItem(url: h), nil) }
            return (AVPlayerItem(url: URL(fileURLWithPath: "/dev/null")), nil)
        }
    }
}

/// Ein gemeinsamer AVPlayer für die ganze App: Hintergrund-Wiedergabe, Sperrbildschirm, Kontrollzentrum.
final class PlayerManager: NSObject {
    static let shared = PlayerManager()

    let player = AVPlayer()
    private(set) var current: VideoDetails?
    private(set) var options: [StreamOption] = []
    private(set) var currentOption: StreamOption?
    var onFailure: ((String) -> Void)?
    /// Playback speed (1 = normal)
    var speed: Float = 1 {
        didSet { if player.rate > 0 { player.rate = speed } }
    }

    private var timeObserver: Any?
    /// Error log of the current stream (for "Stream info")
    private(set) var errorLog: [String] = []
    var onReloaded: (() -> Void)?
    /// Weg ①: the stream comes from YouTube's web player, so a reload goes through it again (position)
    var onNeedsWebReload: ((Double) -> Void)?
    private var recovering = false
    /// HTTP 403 seen: reload even if the audio keeps playing (video image is already black then)
    private var forceRecovery = false
    /// Recent HTTP 403 entries; AVPlayer also logs 403s it recovers from by itself, so only act on repeats
    private var forbiddenTimes: [Date] = []
    private var lastForced: Date?
    private var forcedCount = 0
    private var recoveries = 0
    private var recoveryWork: DispatchWorkItem?
    private var statusObservation: NSKeyValueObservation?
    private var rateObservation: NSKeyValueObservation?
    private var artwork: MPMediaItemArtwork?
    private var loader: HLSLoader?

    var currentVideoId: String? { return current?.video.videoId }

    var position: Double {
        let s = player.currentTime().seconds
        return s.isFinite ? s : 0
    }

    private override init() {
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(poVariantsDropped(_:)), name: .poVariantsDropped, object: nil)
        // use our DEFAULT track (preferred language), not the iPhone's system language
        player.appliesMediaSelectionCriteriaAutomatically = false
        Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            self?.checkStuck()
            self?.checkStart()
        }
        setupRemoteCommands()
        LocalProxy.shared.onLog = { [weak self] line in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.errorLog.append(line)
                if self.errorLog.count > 30 { self.errorLog.removeFirst(self.errorLog.count - 30) }
            }
        }
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 5, preferredTimescale: 1),
                                                      queue: .main) { [weak self] _ in
            self?.saveProgress()
            self?.updateNowPlaying()
            self?.countWatchTime()
        }
        rateObservation = player.observe(\.rate, options: [.new]) { [weak self] player, _ in
            DispatchQueue.main.async {
                guard let self = self else { return }
                // play() (also from the player controls) sets the rate to 1, so keep the chosen speed
                if player.rate == 1 && self.speed != 1 { player.rate = self.speed }
                // Do not auto-lock the screen while a video is playing
                UIApplication.shared.isIdleTimerDisabled = player.rate > 0 && self.current != nil
                self.updateNowPlaying()
            }
        }
        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(itemDidEnd(_:)), name: .AVPlayerItemDidPlayToEndTime, object: nil)
        nc.addObserver(self, selector: #selector(itemStalled(_:)), name: .AVPlayerItemPlaybackStalled, object: nil)
        nc.addObserver(self, selector: #selector(itemFailedToEnd(_:)), name: .AVPlayerItemFailedToPlayToEndTime, object: nil)
        nc.addObserver(self, selector: #selector(itemErrorLog(_:)), name: .AVPlayerItemNewErrorLogEntry, object: nil)
    }

    /// Sets the audio session to playback (needed for background audio and picture in picture).
    /// The web player of Weg ① can switch it to "ambient" (muted video) – then iOS stops the sound in the
    /// background. So this is set again before every playback and when the app is left.
    static func activateAudio(active: Bool = true) {
        let s = AVAudioSession.sharedInstance()
        do {
            if s.category != .playback || s.mode != .moviePlayback {
                try s.setCategory(.playback, mode: .moviePlayback, options: [])
            }
            if active { try s.setActive(true) }
        } catch {
            NSLog("Audio-Session: \(error)")
        }
    }

    /// A downloaded video plays from the file; the online streams found afterwards join its quality list
    /// (the playing option stays).
    func addOnline(_ online: VideoDetails) {
        guard var cur = current, cur.video.videoId == online.video.videoId, cur.offlineLabel != nil else { return }
        cur.hlsURL = online.hlsURL
        cur.master = online.master
        cur.muxedURL = online.muxedURL
        cur.audioURL = online.audioURL
        cur.dash = online.dash
        cur.captions = online.captions.isEmpty ? cur.captions : online.captions
        cur.sourceName += " · online: " + online.sourceName
        current = cur
        options = Streams.options(for: cur)
    }

    func play(_ d: VideoDetails, options: [StreamOption], option: StreamOption, startAt: Double,
              isRecovery: Bool = false) {
        if !isRecovery {
            quickRebuilds = 0
            recoveries = 0
            errorLog = []
            forcedCount = 0
            lastForced = nil
        }
        forbiddenTimes = []
        forceRecovery = false
        recoveryWork?.cancel()
        startStuckSince = nil
        startNudged = false
        if !isRecovery {
            startRebuilt = false
            startSwitched = false
            startReported = false
        }
        saveProgress()
        if current?.video.videoId != d.video.videoId {
            watchedSeconds = 0
            longWatchReported = false
        }
        current = d
        self.options = options
        currentOption = option
        artwork = nil
        PlayerManager.activateAudio()
        let (item, hlsLoader) = Streams.makeItem(option, d)
        loader = hlsLoader
        statusObservation = item.observe(\.status, options: [.new]) { [weak self] item, _ in
            if item.status == .readyToPlay {
                DispatchQueue.main.async {
                    AudioTracks.applyPreference(to: item, videoId: d.video.videoId)
                    // sound only from a file with picture: do not decode the picture at all
                    if option.audioOnly {
                        for t in item.tracks where t.assetTrack?.mediaType == .video { t.isEnabled = false }
                    }
                }
                return
            }
            guard item.status == .failed else { return }
            let msg = item.error?.localizedDescription ?? "Unbekannter Fehler"
            DispatchQueue.main.async {
                self?.errorLog.append("Fehler: " + msg)
                self?.scheduleRecovery(after: 0.5)
            }
        }
        player.replaceCurrentItem(with: item)
        if startAt > 1 {
            player.seek(to: CMTime(seconds: startAt, preferredTimescale: 600))
        }
        player.play()
        if speed != 1 { player.rate = speed }
        loadArtwork(for: d.video)
        updateNowPlaying()
    }

    /// Adds a line to the messages shown in "Stream-Infos"
    func note(_ line: String) {
        errorLog.append(line)
        if errorLog.count > 30 { errorLog.removeFirst(errorLog.count - 30) }
    }

    /// ③ without the check: the background check found refused qualities. The master object is shared with
    /// `current`, so the options are rebuilt; the video reloads (same position) when it plays "Auto" or a refused one.
    @objc private func poVariantsDropped(_ n: Notification) {
        guard let id = n.object as? String, let d = current, d.video.videoId == id, let o = currentOption else { return }
        let opts = Streams.options(for: d)
        if let same = opts.first(where: { $0.label == o.label }), case .hls(let label) = o.kind, label != nil {
            options = opts
            currentOption = same
            return
        }
        guard case .hls = o.kind else { options = opts; return }
        note("③: abgelehnte Stufen entfernt, neu geladen")
        let next = opts.first(where: { $0.label == o.label }) ?? Streams.preferred(opts)
        if let n = next { play(d, options: opts, option: n, startAt: position, isRecovery: true) }
    }

    func switchTo(_ option: StreamOption) {
        guard let d = current else { return }
        play(d, options: options, option: option, startAt: position)
    }

    func stop() {
        saveProgress()
        player.pause()
        player.replaceCurrentItem(with: nil)
        statusObservation = nil
        recoveryWork?.cancel()
        UIApplication.shared.isIdleTimerDisabled = false
        loader = nil
        current = nil
        currentOption = nil
        options = []
        artwork = nil
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// Seconds the current video has really been playing; from 10 minutes on the start page and Shorts
    /// load new videos (a long video changes what YouTube recommends).
    private var watchedSeconds = 0.0
    private var longWatchReported = false

    private func countWatchTime() {
        guard current != nil, player.rate > 0 else { return }
        watchedSeconds += 5
        if watchedSeconds >= 600 && !longWatchReported {
            longWatchReported = true
            NotificationCenter.default.post(name: .feedRefresh, object: nil)
        }
    }

    func saveProgress() {
        guard let d = current else { return }
        let p = position
        if p > 0 { Store.shared.updatePosition(d.video.videoId, p) }
    }

    func seek(by delta: Double) {
        let t = max(0, position + delta)
        player.seek(to: CMTime(seconds: t, preferredTimescale: 600))
        updateNowPlaying()
    }

    // MARK: Automatic recovery when the stream gets stuck

    /// User report (0.2.4): at a fixed quality the picture sometimes stops; choosing another quality and back
    /// helps. That is a new player item with the same addresses at the same position – done here by itself
    /// after 6 s without progress (at most 4× per video; after that the normal recovery with fresh addresses).
    private var stuckSince: Date?
    private var stuckAt = -1.0
    private var quickRebuilds = 0

    /// A new video that does not start (user: black, no sound; pulling the time back got it going):
    /// after 4 s jump to where it is (like the user's seek), after 10 s build the player again (once).
    private var startStuckSince: Date?
    private var startNudged = false
    private var startRebuilt = false
    private var startSwitched = false
    private var startReported = false

    private func checkStart() {
        guard let d = current, let o = currentOption, !recovering, let item = player.currentItem,
              player.rate > 0, player.timeControlStatus != .playing, position <= 0.5, item.status != .failed else {
            startStuckSince = nil
            return
        }
        guard let since = startStuckSince else {
            startStuckSince = Date()
            return
        }
        let waited = Date().timeIntervalSince(since)
        if waited >= 4 && !startNudged {
            startNudged = true
            errorLog.append("Start hängt → neu angesprungen")
            let t = CMTime(seconds: max(0, position) + 0.05, preferredTimescale: 600)
            player.seek(to: t, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    self.player.play()
                    if self.speed != 1 { self.player.rate = self.speed }
                }
            }
        } else if waited >= 10 && !startRebuilt {
            startRebuilt = true
            startStuckSince = nil
            errorLog.append("Start hängt weiter → Player neu aufgebaut")
            play(d, options: options, option: o, startAt: 0, isRecovery: true)
            onReloaded?()
        } else if waited >= 10 && !startSwitched {
            // still nothing: next way (Automatisch: Pi → Android-VR → ③ → web player)
            startSwitched = true
            startStuckSince = nil
            let id = d.video.videoId
            let way = Settings.effectiveSource(for: id)
            if Settings.streamSource == .auto {
                if way == .server { ServerCheck.markUnreachable() } else { Settings.autoFallBack(id, reason: way.title + ": startet nicht") }
            }
            errorLog.append(way.title + " startet nicht → " + Settings.effectiveSource(for: id).title)
            forceRecovery = true
            scheduleRecovery(after: 0)
        } else if waited >= 10 && !startReported {
            // say why, right in the player (user: black without sound, no idea why)
            startReported = true
            onFailure?("Das Video startet nicht.\n\n" + startDiagnosis(item))
        }
    }

    /// What the player knows about a start that does not happen (shown to the user)
    func startDiagnosis(_ item: AVPlayerItem) -> String {
        var lines: [String] = []
        if let d = current { lines.append("Weg: " + d.sourceName) }
        lines.append("Qualität: " + (currentOption?.label ?? "–"))
        let status = ["unbekannt", "bereit", "Fehler"][min(2, max(0, item.status.rawValue))]
        lines.append("Status: \(status), Puffer bereit: \(item.isPlaybackLikelyToKeepUp ? "ja" : "nein")")
        if let w = player.reasonForWaitingToPlay { lines.append("Wartet: " + w.rawValue) }
        if let ev = item.errorLog()?.events.last {
            lines.append("Letzter Fehler: HTTP \(ev.errorStatusCode) \(ev.errorComment ?? "") \(URL(string: ev.uri ?? "")?.host ?? "")")
        }
        if let e = item.error { lines.append("Fehler: " + e.localizedDescription) }
        lines += errorLog.suffix(4)
        return lines.joined(separator: "\n")
    }

    private func checkStuck() {
        guard let d = current, let o = currentOption, !recovering, let item = player.currentItem,
              item.status == .readyToPlay, player.rate > 0,
              player.timeControlStatus == .waitingToPlayAtSpecifiedRate else {
            stuckSince = nil
            return
        }
        let pos = position
        guard pos > 0.5 else { return }                 // still starting
        if stuckSince == nil || abs(pos - stuckAt) > 0.5 {
            stuckSince = Date()
            stuckAt = pos
            return
        }
        guard let since = stuckSince, Date().timeIntervalSince(since) >= 6, quickRebuilds < 4 else { return }
        stuckSince = nil
        quickRebuilds += 1
        errorLog.append("Hänger bei \(Fmt.duration(Int(pos))) → Player neu aufgebaut (\(quickRebuilds))")
        play(d, options: options, option: o, startAt: pos, isRecovery: true)
        onReloaded?()
    }

    @objc private func itemStalled(_ n: Notification) {
        guard let item = n.object as? AVPlayerItem, item == player.currentItem else { return }
        DispatchQueue.main.async { self.scheduleRecovery(after: 20) }
    }

    @objc private func itemFailedToEnd(_ n: Notification) {
        guard let item = n.object as? AVPlayerItem, item == player.currentItem else { return }
        let err = (n.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error)?.localizedDescription ?? "?"
        DispatchQueue.main.async {
            self.errorLog.append("Abbruch: " + err)
            self.scheduleRecovery(after: 0.5)
        }
    }

    @objc private func itemErrorLog(_ n: Notification) {
        guard let item = n.object as? AVPlayerItem, let ev = item.errorLog()?.events.last else { return }
        let host = URL(string: ev.uri ?? "")?.host ?? ""
        let line = "HTTP \(ev.errorStatusCode) \(ev.errorComment ?? "") \(host)"
        let forbidden = ev.errorStatusCode == 403 || ev.errorStatusCode == -12660
        DispatchQueue.main.async {
            self.errorLog.append(line)
            if self.errorLog.count > 30 { self.errorLog.removeFirst(self.errorLog.count - 30) }
            guard forbidden, item == self.player.currentItem, self.player.rate > 0 else { return }
            let now = Date()
            self.forbiddenTimes = self.forbiddenTimes.filter { now.timeIntervalSince($0) < 15 } + [now]
            // only if YouTube keeps refusing (3x in 15 s), at most every 30 s and 5x per video
            let calm = self.lastForced.map { now.timeIntervalSince($0) > 30 } ?? true
            if self.forbiddenTimes.count >= 3 && calm && self.forcedCount < 5 {
                self.forbiddenTimes = []
                self.lastForced = now
                self.forcedCount += 1
                self.forceRecovery = true
                self.scheduleRecovery(after: 1)
            }
        }
    }

    private func scheduleRecovery(after delay: Double) {
        guard current != nil else { return }
        recoveryWork?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.recover() }
        recoveryWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: w)
    }

    /// Fetches fresh stream URLs and continues at the same position.
    private func recover() {
        guard let d = current, !recovering else { return }
        let failed = player.currentItem?.status == .failed
        // paused by the user (rate 0): never reload or start playing again by ourselves
        if player.rate == 0 && !failed {
            forceRecovery = false
            return
        }
        if player.timeControlStatus == .playing && !forceRecovery { return }
        forceRecovery = false
        guard recoveries < 40 else {
            onFailure?("Die Wiedergabe bricht immer wieder ab.\n" + (errorLog.last ?? ""))
            return
        }
        recoveries += 1
        recovering = true
        let t = position
        let label = currentOption?.label
        let id = d.video.videoId
        errorLog.append("Neu laden bei \(Fmt.duration(Int(t))) (Versuch \(recoveries))")
        if Settings.streamSource == .auto { ServerCheck.refresh() }      // maybe left home
        // ③ refused (403): next time with player token, then with stream token first
        if d.sourceName.hasPrefix("③"), failed || errorLog.suffix(6).contains(where: { $0.hasPrefix("HTTP 403") }) {
            let level = InnerTube.poTokenRefused(id)
            errorLog.append("③: YouTube verweigert (403) → " + (level == 1 ? "mit Player-Token" : "mit Stream-Token"))
        }
        // "Automatisch": the current way keeps breaking off for this video → next one (VR → ③ → web player)
        let way = Settings.effectiveSource(for: id)
        if Settings.streamSource == .auto && (way == .vr || way == .potoken) && recoveries % 3 == 0 {
            Settings.autoFallBack(id)
            errorLog.append(way.title + " bricht ab → " + Settings.effectiveSource(for: id).title)
        }
        if Settings.effectiveSource(for: id) == .web, let reload = onNeedsWebReload {
            recovering = false
            reload(t)
            return
        }
        // downloaded video playing an online quality: fetch the online streams again (the file stays in the list)
        InnerTube.shared.player(id, online: d.offlineLabel != nil) { [weak self] r in
            guard let self = self else { return }
            self.recovering = false
            guard self.currentVideoId == id else { return }
            guard case .success(let fresh) = r else {
                self.scheduleRecovery(after: 5)
                return
            }
            var merged = d
            merged.hlsURL = fresh.hlsURL
            merged.master = fresh.master
            merged.muxedURL = fresh.muxedURL
            merged.audioURL = fresh.audioURL
            merged.dash = fresh.dash
            merged.sourceName = fresh.sourceName
            let opts = Streams.options(for: merged)
            guard let o = opts.first(where: { $0.label == label }) ?? Streams.preferred(opts) else { return }
            self.play(merged, options: opts, option: o, startAt: t, isRecovery: true)
            self.onReloaded?()
        }
    }

    /// Video that repeats at its end (⚙ → Wiederholen), nil = off
    var repeatVideoId: String?

    @objc private func itemDidEnd(_ n: Notification) {
        guard let item = n.object as? AVPlayerItem, item == player.currentItem, let d = current else { return }
        if repeatVideoId == d.video.videoId {
            player.seek(to: .zero) { [weak self] _ in self?.player.play() }
            return
        }
        Store.shared.updatePosition(d.video.videoId, 0)
        updateNowPlaying()
    }

    // MARK: Sperrbildschirm / Kontrollzentrum

    private func setupRemoteCommands() {
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.addTarget { [weak self] _ in
            self?.player.play()
            return .success
        }
        c.pauseCommand.addTarget { [weak self] _ in
            self?.player.pause()
            return .success
        }
        c.togglePlayPauseCommand.addTarget { [weak self] _ in
            guard let p = self?.player else { return .commandFailed }
            if p.rate > 0 { p.pause() } else { p.play() }
            return .success
        }
        c.skipForwardCommand.preferredIntervals = [15]
        c.skipForwardCommand.addTarget { [weak self] _ in
            self?.seek(by: 15)
            return .success
        }
        c.skipBackwardCommand.preferredIntervals = [15]
        c.skipBackwardCommand.addTarget { [weak self] _ in
            self?.seek(by: -15)
            return .success
        }
        c.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let e = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            self?.player.seek(to: CMTime(seconds: e.positionTime, preferredTimescale: 600))
            return .success
        }
        c.nextTrackCommand.isEnabled = false
        c.previousTrackCommand.isEnabled = false
    }

    func updateNowPlaying() {
        guard let d = current else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: d.video.title,
            MPMediaItemPropertyArtist: d.video.author ?? "",
            MPNowPlayingInfoPropertyElapsedPlaybackTime: position,
            MPNowPlayingInfoPropertyPlaybackRate: player.rate
        ]
        if let dur = player.currentItem?.duration.seconds, dur.isFinite, dur > 0 {
            info[MPMediaItemPropertyPlaybackDuration] = dur
        } else if let l = d.video.lengthSeconds, l > 0 {
            info[MPMediaItemPropertyPlaybackDuration] = Double(l)
        }
        if let a = artwork { info[MPMediaItemPropertyArtwork] = a }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func loadArtwork(for v: Video) {
        guard let url = v.largeThumbnailURL else { return }
        let id = v.videoId
        ImageLoader.shared.load(url) { [weak self] img in
            guard let self = self, let img = img, self.currentVideoId == id else { return }
            self.artwork = MPMediaItemArtwork(boundsSize: img.size) { _ in img }
            self.updateNowPlaying()
        }
    }
}
