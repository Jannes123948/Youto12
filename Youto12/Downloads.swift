import UIKit
import AVFoundation

extension Notification.Name {
    /// A download started, progressed, finished, failed or was deleted
    static let downloadsChanged = Notification.Name("Youto12.downloadsChanged")
}

/// A finished download (file in Documents/Downloads, also visible in the Files app).
struct DownloadItem: Codable {
    var video: Video
    /// e.g. "720p" or "Nur Ton"
    var label: String
    var file: String
    var bytes: Int64
    var date: TimeInterval
}

/// Downloads videos for offline playback (since 0.2.4).
///
/// Source: separate tracks (DASH) of Android-VR (no PO token needed, files load completely), else the own
/// server (Pi), else Android's single MP4 (360p). Video and sound are loaded in parts of 4 MB (YouTube slows
/// down or refuses large single requests; a refused part gets fresh addresses) and then put together into one
/// MP4 without re-encoding (AVAssetExportSession passthrough).
final class Downloads {
    static let shared = Downloads()

    /// One offered download: a quality of this video with its (approximate) size
    struct Choice {
        let label: String
        let bytes: Int64
        let video: DashFormat?
        let audio: DashFormat?
        let muxed: URL?
        var isAudioOnly: Bool { return video == nil && muxed == nil }
    }
    static let audioLabel = "Nur Ton"

    struct Active {
        let video: Video
        let label: String
        /// starts the same download again (after an error)
        let retry: () -> Void
        var fraction: Double
        var status: String
        var failed: Bool
    }

    private(set) var items: [DownloadItem] = []
    private(set) var active: [String: Active] = [:]
    private var cancelledIds = Set<String>()
    private let lock = NSLock()
    private func isCancelled(_ id: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelledIds.contains(id)
    }
    private func setCancelled(_ id: String, _ on: Bool) {
        lock.lock()
        if on { cancelledIds.insert(id) } else { cancelledIds.remove(id) }
        lock.unlock()
    }
    private var lastPost = Date.distantPast
    private let session: URLSession
    private let queue = DispatchQueue(label: "youto12.downloads")

    private init() {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 30
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.httpShouldSetCookies = false
        session = URLSession(configuration: c)
        if let data = UserDefaults.standard.data(forKey: "downloads"),
           let list = try? JSONDecoder().decode([DownloadItem].self, from: data) {
            // only those whose file still exists (the user may have deleted it in the Files app)
            items = list.filter { FileManager.default.fileExists(atPath: Downloads.folder.appendingPathComponent($0.file).path) }
        }
    }

    static var folder: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("Downloads", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: nil)
        return dir
    }

    private static var temp: URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("downloads", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: nil)
        return dir
    }

    func item(_ videoId: String) -> DownloadItem? {
        return items.first { $0.video.videoId == videoId }
    }

    func fileURL(_ item: DownloadItem) -> URL {
        return Downloads.folder.appendingPathComponent(item.file)
    }

    /// Text for the button below the video
    func buttonText(_ videoId: String) -> String {
        if let a = active[videoId] {
            return a.failed ? "⬇ Fehler" : "⬇ \(Int(a.fraction * 100)) %"
        }
        return item(videoId) != nil ? "✓ Heruntergeladen" : "⬇ Herunterladen"
    }

    private func save() {
        if let data = try? JSONEncoder().encode(items) { UserDefaults.standard.set(data, forKey: "downloads") }
    }

    private func changed(force: Bool = true) {
        if !force && Date().timeIntervalSince(lastPost) < 0.5 { return }
        lastPost = Date()
        NotificationCenter.default.post(name: .downloadsChanged, object: nil)
    }

    func remove(_ videoId: String) {
        cancel(videoId)
        if let i = items.firstIndex(where: { $0.video.videoId == videoId }) {
            try? FileManager.default.removeItem(at: fileURL(items[i]))
            items.remove(at: i)
            save()
        }
        changed()
    }

    func cancel(_ videoId: String) {
        guard active[videoId] != nil else { return }
        setCancelled(videoId, true)
        active[videoId] = nil
        changed()
    }

    // MARK: Start

    /// The qualities this video can be downloaded in, with sizes (main thread).
    func choices(for video: Video, done: @escaping (Result<(VideoDetails, String, [Choice]), Error>) -> Void) {
        InnerTube.shared.downloadSource(video.videoId) { r in
            switch r {
            case .failure(let e):
                done(.failure(e))
            case .success(let (d, client)):
                let length = d.video.lengthSeconds ?? video.lengthSeconds ?? 0
                func size(_ f: DashFormat?) -> Int64 {
                    guard let f = f else { return 0 }
                    if let c = Downloads.clen(f.url) { return c }
                    return Int64(f.bitrate) * Int64(length) / 8
                }
                let audio = AudioTracks.pick(d.dash.filter { $0.isAudio && $0.codecs.hasPrefix("mp4a") }, videoId: video.videoId).first
                var byLabel: [String: DashFormat] = [:]
                for v in d.dash where !v.isAudio && v.codecs.hasPrefix("avc1") {
                    if let old = byLabel[v.label], old.bitrate >= v.bitrate { continue }
                    byLabel[v.label] = v
                }
                var list: [Choice] = []
                if let a = audio {
                    for v in byLabel.values.sorted(by: { (min($0.width, $0.height), $0.bitrate) > (min($1.width, $1.height), $1.bitrate) }) {
                        list.append(Choice(label: v.label, bytes: size(v) + size(a), video: v, audio: a, muxed: nil))
                    }
                    list.append(Choice(label: Downloads.audioLabel, bytes: size(a), video: nil, audio: a, muxed: nil))
                } else if let u = d.muxedURL {
                    let bytes = Downloads.clen(u) ?? Int64(length) * 600_000 / 8
                    list.append(Choice(label: "360p", bytes: bytes, video: nil, audio: nil, muxed: u))
                }
                if list.isEmpty { return done(.failure(APIError.message("Keine ladbaren Spuren gefunden."))) }
                done(.success((d, client, list)))
            }
        }
    }

    /// File size from the `clen` parameter of a stream address
    static func clen(_ u: URL) -> Int64? {
        guard let v = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "clen" })?.value,
              let n = Int64(v), n > 0 else { return nil }
        return n
    }

    func start(_ video: Video, _ d: VideoDetails, client: String, choice: Choice) {
        let id = video.videoId
        guard active[id] == nil || active[id]?.failed == true else { return }
        setCancelled(id, false)
        active[id] = Active(video: video, label: choice.label, retry: { [weak self] in
            self?.start(video, d, client: client, choice: choice)
        }, fraction: 0, status: "Startet …", failed: false)
        changed()
        // a little more time when the app goes to the background meanwhile
        var task = UIBackgroundTaskIdentifier.invalid
        task = UIApplication.shared.beginBackgroundTask(withName: "download") {
            UIApplication.shared.endBackgroundTask(task)
            task = .invalid
        }
        run(video, choice, client: client) { result in
            DispatchQueue.main.async {
                switch result {
                case .success(let item):
                    self.active[id] = nil
                    self.items.removeAll { $0.video.videoId == id }
                    self.items.insert(item, at: 0)
                    self.save()
                    self.changed()
                case .failure(let e):
                    if !self.isCancelled(id) { self.fail(id, e.localizedDescription) }
                }
                if task != .invalid { UIApplication.shared.endBackgroundTask(task) }
                task = .invalid
            }
        }
    }

    private func fail(_ id: String, _ why: String) {
        active[id]?.failed = true
        active[id]?.status = why
        changed()
    }

    private func progress(_ id: String, _ fraction: Double, _ status: String) {
        DispatchQueue.main.async {
            guard self.active[id] != nil, !self.isCancelled(id) else { return }
            self.active[id]?.fraction = fraction
            self.active[id]?.status = status
            self.changed(force: false)
        }
    }

    // MARK: Loading

    private func run(_ video: Video, _ choice: Choice, client: String,
                     done: @escaping (Result<DownloadItem, Error>) -> Void) {
        let id = video.videoId
        let name = Downloads.fileName(video.title, id)
        let made: (URL) -> DownloadItem = { target in
            let size = (try? FileManager.default.attributesOfItem(atPath: target.path))?[.size] as? Int64 ?? 0
            return DownloadItem(video: video, label: choice.label, file: target.lastPathComponent, bytes: size,
                                date: Date().timeIntervalSince1970)
        }
        // Android MP4: one file
        if let u = choice.muxed {
            let target = Downloads.folder.appendingPathComponent(name + ".mp4")
            load(id, url: u, key: nil, client: client, to: target, share: (0, 1)) { r in
                switch r {
                case .failure(let e): done(.failure(e))
                case .success: done(.success(made(target)))
                }
            }
            return
        }
        guard let a = choice.audio else { return done(.failure(APIError.message("Keine Tonspur."))) }
        let videoTrack = choice.video
        let tmpAudio = Downloads.temp.appendingPathComponent(id + "-a.m4a")
        let total = Double((videoTrack?.bitrate ?? 0) + a.bitrate)
        let audioShare = total > 0 ? Double(a.bitrate) / total : 0.5
        let finish: (URL?) -> Void = { tmpVideo in
            self.progress(id, 0.99, "Zusammensetzen …")
            let target = Downloads.folder.appendingPathComponent(name + (tmpVideo == nil ? ".m4a" : ".mp4"))
            Downloads.mux(video: tmpVideo, audio: tmpAudio, to: target) { err in
                try? FileManager.default.removeItem(at: tmpAudio)
                if let v = tmpVideo { try? FileManager.default.removeItem(at: v) }
                if let e = err { return done(.failure(e)) }
                done(.success(made(target)))
            }
        }
        load(id, url: a.url, key: a.trackKey, client: client, to: tmpAudio, share: (0, audioShare)) { r in
            if case .failure(let e) = r { return done(.failure(e)) }
            guard let v = videoTrack else { return finish(nil) }
            let tmpVideo = Downloads.temp.appendingPathComponent(id + "-v.mp4")
            self.load(id, url: v.url, key: v.trackKey, client: client, to: tmpVideo,
                      share: (audioShare, 1 - audioShare)) { r2 in
                switch r2 {
                case .failure(let e):
                    try? FileManager.default.removeItem(at: tmpAudio)
                    done(.failure(e))
                case .success:
                    finish(tmpVideo)
                }
            }
        }
    }

    /// Loads one file in parts of 4 MB into `to`. `key`: track key for fresh addresses after a refusal.
    /// `share`: (offset, part) of the whole progress bar.
    private func load(_ id: String, url: URL, key: String?, client: String, to target: URL,
                      share: (Double, Double), done: @escaping (Result<Int64, Error>) -> Void) {
        try? FileManager.default.removeItem(at: target)
        FileManager.default.createFile(atPath: target.path, contents: nil, attributes: nil)
        guard let handle = try? FileHandle(forWritingTo: target) else {
            return done(.failure(APIError.message("Datei kann nicht angelegt werden.")))
        }
        let chunk = 4 * 1024 * 1024
        var current = url
        var offset = 0
        var total = -1
        var failures = 0
        func next() {
            if isCancelled(id) {
                handle.closeFile()
                return done(.failure(APIError.message("Abgebrochen")))
            }
            var req = URLRequest(url: current)
            let end = total > 0 ? min(offset + chunk, total) - 1 : offset + chunk - 1
            req.setValue("bytes=\(offset)-\(end)", forHTTPHeaderField: "Range")
            session.dataTask(with: req) { data, response, error in
                let http = response as? HTTPURLResponse
                let code = http?.statusCode ?? 0
                guard let data = data, code == 206 || code == 200, !data.isEmpty else {
                    failures += 1
                    guard failures <= 6 else {
                        handle.closeFile()
                        let why = code > 0 ? "HTTP \(code)" : (error?.localizedDescription ?? "keine Antwort")
                        return done(.failure(APIError.message("Download abgebrochen bei \(offset / 1_048_576) MB: " + why)))
                    }
                    // refused (403) or old address: fresh addresses of the same client, then the same part again
                    if let k = key, code == 403 || code == 404 || code == 410 || failures % 2 == 0 {
                        InnerTube.shared.streamURLs(id, client: client) { urls in
                            if let u = urls[k] { current = u }
                            self.queue.asyncAfter(deadline: .now() + 1) { next() }
                        }
                    } else {
                        self.queue.asyncAfter(deadline: .now() + 1) { next() }
                    }
                    return
                }
                failures = 0
                if total < 0 {
                    // "bytes 0-4194303/123456789"
                    if let range = http?.allHeaderFields["Content-Range"] as? String ?? http?.allHeaderFields["content-range"] as? String,
                       let t = Int(range.components(separatedBy: "/").last ?? "") {
                        total = t
                    } else if code == 200 {
                        total = data.count          // the server sent the whole file at once
                    }
                }
                handle.write(data)
                offset += data.count
                if total > 0 {
                    let f = Double(offset) / Double(total)
                    self.progress(id, share.0 + share.1 * f * 0.98,
                                  "\(offset / 1_048_576) von \(total / 1_048_576) MB")
                }
                if code == 200 || (total > 0 && offset >= total) {
                    handle.closeFile()
                    return done(.success(Int64(offset)))
                }
                self.queue.async { next() }
            }.resume()
        }
        queue.async { next() }
    }

    /// Video + sound into one MP4 (or only the sound into M4A), without re-encoding.
    private static func mux(video: URL?, audio: URL, to target: URL, done: @escaping (Error?) -> Void) {
        try? FileManager.default.removeItem(at: target)
        let comp = AVMutableComposition()
        let a = AVURLAsset(url: audio)
        guard let at = a.tracks(withMediaType: .audio).first,
              let ca = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            return done(APIError.message("Tonspur nicht lesbar."))
        }
        var duration = a.duration
        if let vurl = video {
            let v = AVURLAsset(url: vurl)
            guard let vt = v.tracks(withMediaType: .video).first,
                  let cv = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
                return done(APIError.message("Bildspur nicht lesbar."))
            }
            duration = CMTimeMinimum(v.duration, a.duration)
            do {
                try cv.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: vt, at: .zero)
            } catch {
                return done(error)
            }
            cv.preferredTransform = vt.preferredTransform
        }
        do {
            try ca.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: at, at: .zero)
        } catch {
            return done(error)
        }
        guard let export = AVAssetExportSession(asset: comp, presetName: AVAssetExportPresetPassthrough) else {
            return done(APIError.message("Zusammensetzen nicht möglich."))
        }
        export.outputURL = target
        export.outputFileType = video == nil ? .m4a : .mp4
        export.exportAsynchronously {
            if export.status == .completed { return done(nil) }
            done(export.error ?? APIError.message("Zusammensetzen fehlgeschlagen."))
        }
    }

    /// "Titel (videoId)" without characters the Files app does not like
    static func fileName(_ title: String, _ id: String) -> String {
        let bad = CharacterSet(charactersIn: "/\\?%*|\"<>:")
        var t = title.components(separatedBy: bad).joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        if t.count > 80 { t = String(t.prefix(80)) }
        return (t.isEmpty ? "Video" : t) + " (\(id))"
    }
}

extension UIViewController {
    /// ⬇ below a video or in the ⋮ menu: choose the quality (with size), or cancel / delete
    func showDownloadMenu(_ v: Video) {
        let dl = Downloads.shared
        if let a = dl.active[v.videoId] {
            var entries: [MenuEntry] = []
            if a.failed {
                entries.append(MenuEntry("Erneut versuchen (\(a.label))", icon: "⬇") { a.retry() })
            }
            entries.append(MenuEntry("Download abbrechen", icon: "✕") { dl.cancel(v.videoId) })
            presentMenu(entries, title: a.failed ? "Fehler: " + a.status : "Lädt: " + a.status)
            return
        }
        if let item = dl.item(v.videoId) {
            var e = MenuEntry("Download löschen (\(item.label), \(ByteCountFormatter.string(fromByteCount: item.bytes, countStyle: .file)))",
                              icon: "✕") { dl.remove(v.videoId) }
            e.destructive = true
            presentMenu([e], title: "Heruntergeladen – spielt auch ohne Internet")
            return
        }
        let wait = UIAlertController(title: "Suche Qualitäten …", message: nil, preferredStyle: .alert)
        present(wait, animated: true, completion: nil)
        dl.choices(for: v) { [weak self] r in
            wait.dismiss(animated: true) {
                guard let self = self else { return }
                switch r {
                case .failure(let e):
                    let a = UIAlertController(title: "Download nicht möglich", message: e.localizedDescription, preferredStyle: .alert)
                    a.addAction(UIAlertAction(title: "OK", style: .default, handler: nil))
                    self.present(a, animated: true, completion: nil)
                case .success(let (d, client, list)):
                    let remembered = UserDefaults.standard.string(forKey: "downloadQuality")
                    let entries = list.map { c in
                        MenuEntry(c.label, icon: "⬇", detail: "ca. " + ByteCountFormatter.string(fromByteCount: c.bytes, countStyle: .file),
                                  checked: c.label == remembered) {
                            UserDefaults.standard.set(c.label, forKey: "downloadQuality")
                            dl.start(v, d, client: client, choice: c)
                        }
                    }
                    self.presentMenu(entries, title: "Herunterladen – Auflösung wählen")
                }
            }
        }
    }
}

// MARK: - Indicator at the top (next to the search)

/// Download symbol with a progress ring; only in the bar while something is downloading.
final class DownloadIndicatorButton: UIButton {
    private let ring = CAShapeLayer()
    private let track = CAShapeLayer()
    weak var host: UIViewController?
    lazy var barItem = UIBarButtonItem(customView: self)

    init(host: UIViewController) {
        self.host = host
        super.init(frame: CGRect(x: 0, y: 0, width: 32, height: 32))
        setImage(Icons.download, for: .normal)
        tintColor = Theme.text
        for (l, c) in [(track, UIColor(white: 1, alpha: 0.2)), (ring, Theme.accent)] {
            l.fillColor = UIColor.clear.cgColor
            l.strokeColor = c.cgColor
            l.lineWidth = 2.5
            l.lineCap = .round
            l.path = UIBezierPath(arcCenter: CGPoint(x: 16, y: 16), radius: 14.5,
                                  startAngle: -.pi / 2, endAngle: .pi * 1.5, clockwise: true).cgPath
            layer.addSublayer(l)
        }
        ring.strokeEnd = 0
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
        NotificationCenter.default.addObserver(self, selector: #selector(update), name: .downloadsChanged, object: nil)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var intrinsicContentSize: CGSize { return CGSize(width: 32, height: 32) }

    @objc func update() {
        guard let nav = host?.navigationItem else { return }
        let running = Array(Downloads.shared.active.values)
        var items = nav.rightBarButtonItems ?? []
        let shown = items.contains { $0 === barItem }
        if running.isEmpty {
            if shown { nav.setRightBarButtonItems(items.filter { $0 !== barItem }, animated: true) }
            return
        }
        if !shown {
            items.append(barItem)       // to the left of the search (items run right to left)
            nav.setRightBarButtonItems(items, animated: true)
        }
        let ok = running.filter { !$0.failed }
        let fraction = ok.isEmpty ? 0 : ok.reduce(0) { $0 + $1.fraction } / Double(ok.count)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ring.strokeEnd = CGFloat(max(0.03, min(1, fraction)))
        ring.strokeColor = (ok.isEmpty ? Theme.secondary : Theme.accent).cgColor
        CATransaction.commit()
    }

    @objc private func tapped() {
        guard let host = host else { return }
        host.presentSheet(title: "Downloads", content: DownloadProgressViewController(host: host))
    }
}

/// List of the running downloads: title, percent, MB and a progress bar.
final class DownloadProgressViewController: UITableViewController {
    private weak var host: UIViewController?
    private var rows: [Downloads.Active] = []

    init(host: UIViewController) {
        self.host = host
        super.init(style: .plain)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.backgroundColor = Theme.bg
        tableView.separatorColor = UIColor(white: 1, alpha: 0.08)
        tableView.rowHeight = 76
        tableView.register(DownloadProgressCell.self, forCellReuseIdentifier: "p")
        let footer = UIButton(type: .system)
        footer.setTitle("Alle Downloads anzeigen", for: .normal)
        footer.setTitleColor(Theme.accent, for: .normal)
        footer.frame = CGRect(x: 0, y: 0, width: 300, height: 50)
        footer.addTarget(self, action: #selector(showAll), for: .touchUpInside)
        tableView.tableFooterView = footer
        NotificationCenter.default.addObserver(self, selector: #selector(refresh), name: .downloadsChanged, object: nil)
        refresh()
    }

    @objc private func refresh() {
        rows = Downloads.shared.active.values.sorted { $0.video.title < $1.video.title }
        tableView.reloadData()     // whole table: the number of rows changes
        if rows.isEmpty {
            let l = UILabel()
            l.text = "Keine laufenden Downloads."
            l.textColor = Theme.secondary
            l.textAlignment = .center
            tableView.backgroundView = l
        } else {
            tableView.backgroundView = nil
        }
    }

    @objc private func showAll() {
        let host = self.host
        dismiss(animated: true) {
            guard let tabs = host?.tabBarController else { return }
            for (i, vc) in (tabs.viewControllers ?? []).enumerated() {
                if let nav = vc as? UINavigationController, nav.viewControllers.first is DownloadsViewController {
                    tabs.selectedIndex = i
                }
            }
        }
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return rows.count
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "p", for: indexPath) as! DownloadProgressCell
        cell.configure(rows[indexPath.row])
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard indexPath.row < rows.count else { return }
        let v = rows[indexPath.row].video
        let host = self.host
        dismiss(animated: true) { host?.showDownloadMenu(v) }   // cancel / try again
    }
}

final class DownloadProgressCell: UITableViewCell {
    private let title = UILabel()
    private let detail = UILabel()
    private let bar = UIProgressView(progressViewStyle: .default)

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = Theme.bg
        selectedBackgroundView = Theme.selectionView()
        title.font = .systemFont(ofSize: 15, weight: .medium)
        title.textColor = Theme.text
        detail.font = .systemFont(ofSize: 13)
        detail.textColor = Theme.secondary
        bar.progressTintColor = Theme.accent
        bar.trackTintColor = UIColor(white: 1, alpha: 0.15)
        for v in [title, detail, bar] as [UIView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            contentView.addSubview(v)
        }
        NSLayoutConstraint.activate([
            title.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            title.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            title.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 10),
            detail.leadingAnchor.constraint(equalTo: title.leadingAnchor),
            detail.trailingAnchor.constraint(equalTo: title.trailingAnchor),
            detail.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 3),
            bar.leadingAnchor.constraint(equalTo: title.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: title.trailingAnchor),
            bar.topAnchor.constraint(equalTo: detail.bottomAnchor, constant: 8)
        ])
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(_ a: Downloads.Active) {
        title.text = a.video.title
        if a.failed {
            detail.text = "Fehler (\(a.label)) – tippen zum Wiederholen"
            detail.textColor = Theme.accent
        } else {
            detail.text = "\(Int(a.fraction * 100)) % · \(a.label) · " + a.status
            detail.textColor = Theme.secondary
        }
        bar.progress = Float(a.fraction)
    }
}

private var indicatorKey = 0

extension UIViewController {
    /// Adds the download indicator to the top bar (appears only while downloading).
    func installDownloadIndicator() {
        if objc_getAssociatedObject(self, &indicatorKey) != nil { return }
        let b = DownloadIndicatorButton(host: self)
        objc_setAssociatedObject(self, &indicatorKey, b, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        b.update()
    }
}
