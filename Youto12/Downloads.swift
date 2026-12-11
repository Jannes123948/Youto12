import UIKit
import AVFoundation
import Network

extension Notification.Name {
    static let networkChanged = Notification.Name("networkChanged")
    static let poVariantsDropped = Notification.Name("poVariantsDropped")
}

/// Online or not (Network.framework, iOS 12): offline the start page shows the downloads.
final class NetState {
    static let shared = NetState()
    private let monitor = NWPathMonitor()
    private(set) var online = true

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let now = path.status == .satisfied
            DispatchQueue.main.async {
                guard let self = self, self.online != now else { return }
                self.online = now
                NotificationCenter.default.post(name: .networkChanged, object: nil)
            }
        }
        monitor.start(queue: DispatchQueue(label: "netstate"))
    }

    func start() {}

    /// errors that mean "no internet" (also when the path monitor has not noticed it yet)
    static func isOffline(_ e: Error) -> Bool {
        let codes: [Int] = [NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost, NSURLErrorCannotFindHost,
                            NSURLErrorCannotConnectToHost, NSURLErrorDNSLookupFailed, NSURLErrorTimedOut,
                            NSURLErrorDataNotAllowed, NSURLErrorInternationalRoamingOff]
        let ns = e as NSError
        if ns.domain == NSURLErrorDomain && codes.contains(ns.code) { return true }
        let t = e.localizedDescription.lowercased()
        return t.contains("offline") || t.contains("internetverbindung") || t.contains("not connected")
    }
}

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
    /// saved along (switches at the bottom of the quality choice), shown offline on the video page
    var info: OfflineInfo? = nil
}

struct OfflineInfo: Codable {
    var description: String?
    var likeText: String?
    var subText: String?
    var dateText: String?
    var authorThumb: String?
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
        /// ③: master playlist of this quality (downloaded by iOS as an offline package)
        var hls: String? = nil
        /// ③: YouTube's own address (master or sound list) and the bitrate of the quality, tried as well
        var hlsDirect: URL? = nil
        var hlsBitrate: Int = 0
        /// ③ with several languages: our master first (it keeps the chosen language)
        var hlsProxyFirst = false
        /// ③ without a separate sound track: media list of one quality; its pieces are loaded and only the
        /// sound is kept (an .m4a file, no picture)
        var tsAudio: URL? = nil
        var isAudioOnly: Bool { return label == Downloads.audioLabel }
    }
    static let audioLabel = "Nur Ton"
    /// client name of ③ downloads (YouTube's HLS)
    static let hlsClient = "WEB_HLS"
    /// downloads at the same time; the others wait in the queue (order = priority)
    static let maxParallel = 1

    /// What is saved along with the video (default: everything)
    enum Extra: String, CaseIterable {
        case description = "dlDescription", likes = "dlLikes", subs = "dlSubs"
        var title: String {
            switch self {
            case .description: return "Beschreibung mitspeichern"
            case .likes: return "Likes mitspeichern"
            case .subs: return "Abos (Kanal) mitspeichern"
            }
        }
        var on: Bool {
            get { return UserDefaults.standard.object(forKey: rawValue) as? Bool ?? true }
            nonmutating set { UserDefaults.standard.set(newValue, forKey: rawValue) }
        }
    }

    struct Active {
        let video: Video
        let label: String
        /// starts the work (again after an error)
        let job: () -> Void
        var fraction: Double
        var status: String
        var failed: Bool
        /// in the queue, not started yet
        var waiting: Bool
    }

    private(set) var items: [DownloadItem] = []
    private(set) var active: [String: Active] = [:]
    /// video ids of all active downloads, in priority order
    private(set) var order: [String] = []

    /// Active downloads in priority order (running first)
    var ordered: [Active] {
        let all = order.compactMap { active[$0] }
        return all.filter { !$0.waiting && !$0.failed } + all.filter { $0.waiting } + all.filter { $0.failed }
    }

    /// 1 = next in the queue
    func queuePosition(_ id: String) -> Int? {
        let waiting = order.filter { active[$0]?.waiting == true }
        return waiting.firstIndex(of: id).map { $0 + 1 }
    }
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
            items = list.filter { FileManager.default.fileExists(atPath: Downloads.fileURL(file: $0.file).path) }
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

    /// folder "Videos" (videos, music …) and folder "Shorts"
    var videoItems: [DownloadItem] { return items.filter { $0.video.isShort != true } }
    var shortItems: [DownloadItem] { return items.filter { $0.video.isShort == true } }

    // MARK: Thumbnails (also offline)

    static var thumbFolder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("thumbs", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: nil)
        return dir
    }

    /// stored copy of an i.ytimg.com picture of a downloaded video ("<id>-hqdefault.jpg")
    static func thumbFile(for url: URL) -> URL? {
        guard url.host == "i.ytimg.com" else { return nil }
        let parts = url.pathComponents         // ["/", "vi", "<id>", "hqdefault.jpg"]
        guard parts.count >= 4 else { return nil }
        return thumbFolder.appendingPathComponent(parts[2] + "-" + parts[3])
    }

    private func saveThumbs(_ v: Video) {
        for u in [v.thumbnailURL, v.largeThumbnailURL, v.portraitThumbnailURL].compactMap({ $0 }) {
            guard let f = Downloads.thumbFile(for: u) else { continue }
            session.dataTask(with: u) { data, response, _ in
                guard let data = data, (response as? HTTPURLResponse)?.statusCode == 200, UIImage(data: data) != nil else { return }
                try? data.write(to: f)
            }.resume()
        }
    }

    private func removeThumbs(_ v: Video) {
        for u in [v.thumbnailURL, v.largeThumbnailURL, v.portraitThumbnailURL].compactMap({ $0 }) {
            if let f = Downloads.thumbFile(for: u) { try? FileManager.default.removeItem(at: f) }
        }
    }

    func fileURL(_ item: DownloadItem) -> URL {
        return Downloads.fileURL(file: item.file)
    }

    /// "hls:<path below the app folder>" = offline package of ③ (where iOS put it), else a file in Downloads
    static func fileURL(file: String) -> URL {
        if file.hasPrefix("hls:") {
            return URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(String(file.dropFirst(4)))
        }
        return folder.appendingPathComponent(file)
    }

    /// size of a file or of a folder (offline package)
    static func size(of url: URL) -> Int64 {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else { return 0 }
        if !isDir.boolValue { return (try? fm.attributesOfItem(atPath: url.path))?[.size] as? Int64 ?? 0 }
        var total: Int64 = 0
        if let e = fm.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey]) {
            for case let f as URL in e {
                total += Int64((try? f.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
            }
        }
        return total
    }

    /// Text for the button below the video
    func buttonText(_ videoId: String) -> String {
        if let a = active[videoId] {
            if a.failed { return "⬇ Fehler" }
            if a.waiting { return "⬇ Wartet" }
            return "⬇ \(Int(a.fraction * 100)) %"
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
            removeThumbs(items[i].video)
            items.remove(at: i)
            save()
        }
        changed()
    }

    func cancel(_ videoId: String) {
        guard active[videoId] != nil else { return }
        setCancelled(videoId, true)
        HLSDownloads.shared.cancel(videoId)
        active[videoId] = nil
        order.removeAll { $0 == videoId }
        changed()
        pump()
    }

    // MARK: Queue

    /// Puts a waiting download at the front of the queue (loads next)
    func moveToFront(_ id: String) {
        guard order.contains(id) else { return }
        order.removeAll { $0 == id }
        order.insert(id, at: 0)
        changed()
        pump()
    }

    /// Starts a waiting download right away (besides the running ones)
    func startNow(_ id: String) {
        guard active[id]?.waiting == true else { return }
        launch(id)
    }

    private func pump() {
        var running = active.values.filter { !$0.waiting && !$0.failed }.count
        for id in order where running < Downloads.maxParallel {
            guard active[id]?.waiting == true else { continue }
            launch(id)
            running += 1
        }
    }

    private func launch(_ id: String) {
        guard let a = active[id] else { return }
        active[id]?.waiting = false
        active[id]?.failed = false
        active[id]?.status = "Startet …"
        changed()
        a.job()
    }

    // MARK: Start

    /// The qualities this video can be downloaded in, with sizes (main thread).
    func choices(for video: Video, skipPo: Bool = false,
                 done: @escaping (Result<(VideoDetails, String, [Choice]), Error>) -> Void) {
        InnerTube.shared.downloadSource(video.videoId, short: video.isShort == true,
                                        length: video.lengthSeconds, skipPo: skipPo) { r in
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
                if client == Downloads.hlsClient, let m = d.master {
                    let several = m.audioChoices.count > 1
                    for q in m.qualities {
                        let bw = m.variants.first { $0.label == q.label }?.bandwidth ?? 0
                        list.append(Choice(label: q.label, bytes: Int64(bw) * Int64(length) / 8, video: nil, audio: nil,
                                           muxed: nil, hls: m.playlist(label: q.label), hlsDirect: d.hlsURL,
                                           hlsBitrate: bw, hlsProxyFirst: several))
                    }
                    if let text = m.audioPlaylist() {
                        let bw = m.audioVariant?.bandwidth ?? 160_000
                        // the sound list itself (a media playlist is a valid HLS asset too)
                        let audios = m.header.filter { $0.hasPrefix("#EXT-X-MEDIA:") && HLSMaster.attribute($0, "TYPE") == "AUDIO" }
                        let uri = (audios.first { HLSMaster.attribute($0, "DEFAULT") == "YES" } ?? audios.first)
                            .flatMap { HLSMaster.attribute($0, "URI") }
                        let direct = uri.flatMap { URL(string: $0, relativeTo: d.hlsURL)?.absoluteURL }
                        list.append(Choice(label: Downloads.audioLabel, bytes: Int64(bw) * Int64(length) / 8, video: nil,
                                           audio: nil, muxed: nil, hls: text, hlsDirect: direct, hlsBitrate: 0,
                                           hlsProxyFirst: several))
                    } else if let v = m.variants.filter({ $0.height >= 360 }).min(by: { $0.bandwidth < $1.bandwidth })
                                ?? m.variants.min(by: { $0.bandwidth < $1.bandwidth }),
                              let list2 = URL(string: v.uri, relativeTo: d.hlsURL)?.absoluteURL {
                        // YouTube's HLS without a separate sound track (picture and sound in the same pieces): the
                        // smallest quality from 360p on (sound 128 kbit/s); only the sound is kept (user: "Nur Ton"
                        // was a video, bigger than 144p, with the picture moving behind the cover)
                        var c = Choice(label: Downloads.audioLabel, bytes: Int64(128_000 / 8) * Int64(length),
                                       video: nil, audio: nil, muxed: nil)
                        c.tsAudio = list2
                        list.append(c)
                    }
                } else if let a = audio {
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

    /// The same quality from another source, otherwise the next lower one ("720p60" → "720p" …)
    static func closest(_ label: String, _ list: [Choice]) -> Choice? {
        if let c = list.first(where: { $0.label == label }) { return c }
        if label == audioLabel { return list.first { $0.label == audioLabel } }
        let height: (String) -> Int = { Int($0.prefix { $0.isNumber }) ?? 0 }
        let videos = list.filter { $0.label != audioLabel }.sorted { height($0.label) > height($1.label) }
        return videos.first { height($0.label) <= height(label) } ?? videos.last ?? list.first
    }

    /// File size from the `clen` parameter of a stream address
    static func clen(_ u: URL) -> Int64? {
        guard let v = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "clen" })?.value,
              let n = Int64(v), n > 0 else { return nil }
        return n
    }

    /// Queues a download; `now` = start right away (besides the running ones)
    func start(_ video: Video, _ d: VideoDetails, client: String, choice: Choice, now: Bool = false) {
        let id = video.videoId
        guard active[id] == nil || active[id]?.failed == true else { return }
        setCancelled(id, false)
        active[id] = Active(video: video, label: choice.label, job: { [weak self] in
            self?.work(video, d, client: client, choice: choice)
        }, fraction: 0, status: "Wartet …", failed: false, waiting: true)
        order.removeAll { $0 == id }
        if now {
            order.insert(id, at: 0)
            launch(id)
        } else {
            order.append(id)
            changed()
            pump()
        }
    }

    /// Again after an error (at the front of the queue)
    func retry(_ id: String) {
        guard active[id]?.failed == true else { return }
        setCancelled(id, false)
        active[id]?.failed = false
        active[id]?.waiting = true
        active[id]?.fraction = 0
        active[id]?.status = "Wartet …"
        moveToFront(id)
    }

    private func work(_ video: Video, _ d: VideoDetails, client: String, choice: Choice) {
        let id = video.videoId
        // description, likes, subscribers: loaded meanwhile, saved with the video
        let wantDesc = Extra.description.on, wantLikes = Extra.likes.on, wantSubs = Extra.subs.on
        var info = OfflineInfo()
        if wantDesc { info.description = d.description }
        let infoGroup = DispatchGroup()
        if wantLikes || wantSubs {
            infoGroup.enter()
            InnerTube.shared.next(id) { r in
                DispatchQueue.main.async {
                    if case .success(let n) = r {
                        if wantLikes { info.likeText = n.likeText }
                        if wantSubs { info.subText = n.subText; info.authorThumb = n.ownerThumb }
                        info.dateText = n.dateText
                    }
                    infoGroup.leave()
                }
            }
        }
        // a little more time when the app goes to the background meanwhile
        var task = UIBackgroundTaskIdentifier.invalid
        task = UIApplication.shared.beginBackgroundTask(withName: "download") {
            UIApplication.shared.endBackgroundTask(task)
            task = .invalid
        }
        run(video, choice, client: client) { result in
            infoGroup.notify(queue: .main) {
                if self.isCancelled(id) || self.active[id] == nil {
                    // cancelled meanwhile: throw away what came
                    if case .success(let item) = result { try? FileManager.default.removeItem(at: self.fileURL(item)) }
                } else {
                    switch result {
                    case .success(var item):
                        if wantDesc || wantLikes || wantSubs { item.info = info }
                        self.saveThumbs(item.video)
                        self.active[id] = nil
                        self.order.removeAll { $0 == id }
                        self.items.removeAll { $0.video.videoId == id }
                        self.items.insert(item, at: 0)
                        self.save()
                        self.changed()
                    case .failure(let e):
                        if client == Downloads.hlsClient {
                            // ③ refused while loading (YouTube: "no permission"): the other sources, same quality
                            self.progress(id, 0, "③ abgelehnt – andere Quelle …")
                            self.choices(for: video, skipPo: true) { r in
                                guard self.active[id] != nil, !self.isCancelled(id) else { return }
                                switch r {
                                case .success(let (d2, c2, list)):
                                    guard let pick = Downloads.closest(choice.label, list) else {
                                        return self.fail(id, e.localizedDescription)
                                    }
                                    self.work(video, d2, client: c2, choice: pick)
                                case .failure(let e2):
                                    self.fail(id, e.localizedDescription + "\n\nAndere Quellen: " + e2.localizedDescription)
                                }
                            }
                        } else {
                            self.fail(id, e.localizedDescription)
                        }
                    }
                }
                if task != .invalid { UIApplication.shared.endBackgroundTask(task) }
                task = .invalid
                self.pump()
            }
        }
    }

    private func fail(_ id: String, _ why: String) {
        active[id]?.failed = true
        active[id]?.status = why
        changed()
        // show the reason right away (the button only said "Fehler")
        guard UIApplication.shared.applicationState == .active,
              var top = UIApplication.shared.keyWindow?.rootViewController else { return }
        while let p = top.presentedViewController { top = p }
        let title = active[id]?.video.title ?? "Video"
        let a = UIAlertController(title: "Download fehlgeschlagen", message: title + "\n\n" + why, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "OK", style: .cancel, handler: nil))
        a.addAction(UIAlertAction(title: "Erneut versuchen", style: .default) { [weak self] _ in self?.retry(id) })
        top.present(a, animated: true, completion: nil)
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
            return DownloadItem(video: video, label: choice.label, file: target.lastPathComponent,
                                bytes: Downloads.size(of: target), date: Date().timeIntervalSince1970)
        }
        // ③ sound only without a separate sound track: the pieces, the sound taken out
        if let list = choice.tsAudio {
            loadTSAudio(id, list: list) { r in
                switch r {
                case .failure(let e): done(.failure(e))
                case .success(let adts):
                    let target = Downloads.folder.appendingPathComponent(name + ".m4a")
                    Downloads.mux(video: nil, audio: adts, to: target) { err in
                        if err == nil {
                            try? FileManager.default.removeItem(at: adts)
                            return done(.success(made(target)))
                        }
                        // not convertible: keep the AAC file itself (plays as well)
                        let raw = Downloads.folder.appendingPathComponent(name + ".aac")
                        try? FileManager.default.removeItem(at: raw)
                        do {
                            try FileManager.default.moveItem(at: adts, to: raw)
                            done(.success(made(raw)))
                        } catch {
                            done(.failure(err ?? error))
                        }
                    }
                }
            }
            return
        }
        // ③: iOS loads YouTube's HLS itself into an offline package
        if let master = choice.hls {
            let finish: (URL) -> Void = { location in
                // path below the app folder ("Library/…"): the folder's id changes with app updates
                let path = location.path
                guard let r = path.range(of: "/Library/") else {
                    return done(.failure(APIError.message("Ablage unbekannt: " + path)))
                }
                let rel = String(path[path.index(after: r.lowerBound)...])
                done(.success(DownloadItem(video: video, label: choice.label, file: "hls:" + rel,
                                           bytes: Downloads.size(of: location), date: Date().timeIntervalSince1970)))
            }
            // two ways: YouTube's address directly, or our master (only this quality/language) via the local
            // server. If the first fails, the second is tried; the reasons of both are shown.
            typealias Way = (name: String, url: URL?, master: String?, options: [String: Any]?)
            var direct: Way? = nil
            if let u = choice.hlsDirect {
                let opts: [String: Any]? = choice.hlsBitrate > 0
                    ? [AVAssetDownloadTaskMinimumRequiredMediaBitrateKey: choice.hlsBitrate] : nil
                direct = ("direkt", u, nil, opts)
            }
            let local: Way = ("lokale Liste", nil, master, nil)
            let ways: [Way] = choice.hlsProxyFirst ? [local] + (direct.map { [$0] } ?? []) : (direct.map { [$0] } ?? []) + [local]
            func attempt(_ i: Int, _ reasons: [String]) {
                guard i < ways.count else {
                    return done(.failure(APIError.message("③ Download: " + reasons.joined(separator: " / "))))
                }
                let w = ways[i]
                if i > 0 { progress(id, 0, "Zweiter Versuch (\(w.name)) …") }
                HLSDownloads.shared.start(id: id, title: video.title, url: w.url, master: w.master, options: w.options,
                                          progress: { f in
                    self.progress(id, f * 0.99, "\(Int(f * 100)) % geladen (③ Web-HLS, \(w.name))")
                }, done: { r in
                    switch r {
                    case .success(let location): finish(location)
                    case .failure(let e):
                        if self.isCancelled(id) { return done(.failure(e)) }
                        attempt(i + 1, reasons + [w.name + ": " + e.localizedDescription])
                    }
                })
            }
            DispatchQueue.main.async { attempt(0, []) }
            return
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

    /// ③ sound only: all pieces of one quality's media list one after another, the sound (AAC) taken out of
    /// each MPEG-TS piece into one ADTS file.
    private func loadTSAudio(_ id: String, list: URL, done: @escaping (Result<URL, Error>) -> Void) {
        let target = Downloads.temp.appendingPathComponent(id + "-ton.aac")
        let ua = "AppleCoreMedia/1.0.0.16H71 (iPhone; U; CPU OS 12_5 like Mac OS X; de_de)"
        session.dataTask(with: list) { data, response, _ in
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            let text = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
            let pieces = text.components(separatedBy: .newlines)
                .filter { !$0.isEmpty && !$0.hasPrefix("#") }
                .compactMap { URL(string: $0, relativeTo: list)?.absoluteURL }
            guard code == 200, !pieces.isEmpty else {
                return done(.failure(APIError.message("Nur Ton (③): Liste HTTP \(code)")))
            }
            try? FileManager.default.removeItem(at: target)
            FileManager.default.createFile(atPath: target.path, contents: nil, attributes: nil)
            guard let handle = try? FileHandle(forWritingTo: target) else {
                return done(.failure(APIError.message("Datei kann nicht angelegt werden.")))
            }
            var pid = -1
            var written = 0
            func piece(_ i: Int, tries: Int) {
                if self.isCancelled(id) {
                    handle.closeFile()
                    return done(.failure(APIError.message("Abgebrochen")))
                }
                guard i < pieces.count else {
                    handle.closeFile()
                    guard written > 0 else {
                        return done(.failure(APIError.message("Nur Ton (③): keine Tonspur in den Stücken")))
                    }
                    return done(.success(target))
                }
                var req = URLRequest(url: pieces[i])
                req.setValue(ua, forHTTPHeaderField: "User-Agent")
                self.session.dataTask(with: req) { data, response, error in
                    let c = (response as? HTTPURLResponse)?.statusCode ?? 0
                    guard let data = data, c == 200 || c == 206 else {
                        guard tries < 4 else {
                            handle.closeFile()
                            let why = c > 0 ? "HTTP \(c)" : (error?.localizedDescription ?? "keine Antwort")
                            return done(.failure(APIError.message("Nur Ton (③): Stück \(i + 1) von \(pieces.count): " + why)))
                        }
                        return self.queue.asyncAfter(deadline: .now() + 1) { piece(i, tries: tries + 1) }
                    }
                    guard let sound = TSAudio.extract(data, pid: &pid) else {
                        handle.closeFile()
                        return done(.failure(APIError.message("Nur Ton (③): Stücke sind kein MPEG-TS")))
                    }
                    handle.write(sound)
                    written += sound.count
                    let f = Double(i + 1) / Double(pieces.count)
                    self.progress(id, f * 0.98, "Nur Ton: Stück \(i + 1) von \(pieces.count) (③)")
                    self.queue.async { piece(i + 1, tries: 0) }
                }.resume()
            }
            self.queue.async { piece(0, tries: 0) }
        }.resume()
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
    /// ⬇ below a video or in the ⋮ menu: choose the quality (with size), or cancel / delete / priority
    func showDownloadMenu(_ v: Video) {
        let dl = Downloads.shared
        if let a = dl.active[v.videoId] {
            var entries: [MenuEntry] = []
            let title: String
            if a.failed {
                title = "Fehler: " + a.status
                entries.append(MenuEntry("Erneut versuchen (\(a.label))", icon: "⬇") { dl.retry(v.videoId) })
            } else if a.waiting {
                title = "Wartet – Platz \(dl.queuePosition(v.videoId) ?? 1) (\(a.label))"
                entries.append(MenuEntry("Sofort starten", icon: "⚡") { dl.startNow(v.videoId) })
                if (dl.queuePosition(v.videoId) ?? 1) > 1 {
                    entries.append(MenuEntry("Als Nächstes laden", icon: "⬇") { dl.moveToFront(v.videoId) })
                }
            } else {
                title = "Lädt (\(a.label)): \(Int(a.fraction * 100)) % · " + a.status
            }
            entries.append(MenuEntry("Download abbrechen", icon: "✕") { dl.cancel(v.videoId) })
            presentMenu(entries, title: title)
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
                    self.presentDownloadChoices(v, d, client: client, list)
                }
            }
        }
    }

    /// Quality list with sizes; at the bottom the switches for what is saved along
    func presentDownloadChoices(_ v: Video, _ d: VideoDetails, client: String, _ list: [Downloads.Choice]) {
        let dl = Downloads.shared
        let remembered = UserDefaults.standard.string(forKey: "downloadQuality")
        let busy = !dl.active.isEmpty
        let source = client == Downloads.hlsClient ? StreamSource.potoken.title
            : client == "SERVER" ? StreamSource.server.title
            : client == "ANDROID_VR" ? StreamSource.vr.title : "Android (MP4)"
        var entries: [MenuEntry] = []
        // one tap: the remembered quality (or the best up to 720p), right away, past the queue
        let quick = list.first { $0.label == remembered }
            ?? list.first { !$0.isAudioOnly && (Int($0.label.prefix { $0.isNumber }) ?? 0) <= 720 }
            ?? list[0]
        entries.append(MenuEntry("Sofort herunterladen (\(quick.label))", icon: "⚡",
                                 detail: "ca. " + ByteCountFormatter.string(fromByteCount: quick.bytes, countStyle: .file)) {
            UserDefaults.standard.set(quick.label, forKey: "downloadQuality")
            dl.start(v, d, client: client, choice: quick, now: true)
        })
        for c in list {
            entries.append(MenuEntry(c.label, icon: "⬇", detail: "ca. " + ByteCountFormatter.string(fromByteCount: c.bytes, countStyle: .file),
                                     checked: c.label == remembered) {
                UserDefaults.standard.set(c.label, forKey: "downloadQuality")
                dl.start(v, d, client: client, choice: c)
            })
        }
        for x in Downloads.Extra.allCases {
            let on = x.on
            entries.append(MenuEntry(x.title, checked: on) { [weak self] in
                x.on = !on
                self?.presentDownloadChoices(v, d, client: client, list)
            })
        }
        self.presentMenu(entries, title: (busy ? "In die Warteschlange – " : "Herunterladen – ") + "Auflösung wählen (\(source))")
    }
}

// MARK: - ③ HLS downloads (offline package by iOS)

/// Loads YouTube's HLS (Weg ③) with AVAssetDownloadURLSession. The master (only the chosen quality and the
/// preferred language) is served by the local proxy; playlists and segments come directly from YouTube.
final class HLSDownloads: NSObject, AVAssetDownloadDelegate {
    static let shared = HLSDownloads()

    private struct Job {
        let id: String
        let task: AVAssetDownloadTask
        let progress: (Double) -> Void
        let done: (Result<URL, Error>) -> Void
        var location: URL?
    }

    private var jobs: [Int: Job] = [:]
    private var cleaned = false
    private lazy var session: AVAssetDownloadURLSession = {
        let c = URLSessionConfiguration.background(withIdentifier: "youto12.hls")
        return AVAssetDownloadURLSession(configuration: c, assetDownloadDelegate: self, delegateQueue: OperationQueue.main)
    }()

    /// main thread
    /// `url` = an HLS address to load as it is; otherwise `master` is served by the local server
    func start(id: String, title: String, url direct: URL?, master: String?, options: [String: Any]?,
               progress: @escaping (Double) -> Void, done: @escaping (Result<URL, Error>) -> Void) {
        if !cleaned {
            cleaned = true
            // tasks of an earlier app start nobody waits for any more
            session.getAllTasks { tasks in
                DispatchQueue.main.async {
                    for t in tasks where self.jobs[t.taskIdentifier] == nil { t.cancel() }
                }
            }
        }
        if let d = direct { return begin(id: id, title: title, url: d, options: options, progress: progress, done: done) }
        guard let m = master else { return done(.failure(APIError.message("keine Liste"))) }
        LocalProxy.shared.whenReady { base in
            guard base != nil, let u = LocalProxy.shared.registerText(m, name: id + "-download.m3u8") else {
                return done(.failure(APIError.message("lokaler Server nicht bereit")))
            }
            self.begin(id: id, title: title, url: u, options: options, progress: progress, done: done)
        }
    }

    private func begin(id: String, title: String, url: URL, options: [String: Any]?,
                       progress: @escaping (Double) -> Void, done: @escaping (Result<URL, Error>) -> Void) {
        guard let task = session.makeAssetDownloadTask(asset: AVURLAsset(url: url), assetTitle: title,
                                                       assetArtworkData: nil, options: options) else {
            return done(.failure(APIError.message("iOS kann diesen Download nicht anlegen.")))
        }
        task.taskDescription = id
        jobs[task.taskIdentifier] = Job(id: id, task: task, progress: progress, done: done, location: nil)
        task.resume()
    }

    func cancel(_ id: String) {
        for (k, j) in jobs where j.id == id {
            j.task.cancel()
            if let l = j.location { try? FileManager.default.removeItem(at: l) }
            jobs[k] = nil
        }
    }

    func urlSession(_ session: URLSession, assetDownloadTask: AVAssetDownloadTask, didLoad timeRange: CMTimeRange,
                    totalTimeRangesLoaded loadedTimeRanges: [NSValue], timeRangeExpectedToLoad: CMTimeRange) {
        guard let j = jobs[assetDownloadTask.taskIdentifier] else { return }
        let total = CMTimeGetSeconds(timeRangeExpectedToLoad.duration)
        guard total > 0 else { return }
        let loaded = loadedTimeRanges.reduce(0.0) { $0 + CMTimeGetSeconds($1.timeRangeValue.duration) }
        j.progress(min(1, loaded / total))
    }

    func urlSession(_ session: URLSession, assetDownloadTask: AVAssetDownloadTask, didFinishDownloadingTo location: URL) {
        if jobs[assetDownloadTask.taskIdentifier] != nil {
            jobs[assetDownloadTask.taskIdentifier]?.location = location
        } else {
            try? FileManager.default.removeItem(at: location)
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let j = jobs.removeValue(forKey: task.taskIdentifier) else { return }
        if let e = error {
            if let l = j.location { try? FileManager.default.removeItem(at: l) }
            return j.done(.failure(APIError.message("③ HLS: " + e.localizedDescription)))
        }
        guard let l = j.location else { return j.done(.failure(APIError.message("③ HLS: kein Ergebnis"))) }
        j.done(.success(l))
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
        for (l, c) in [(track, Theme.text.withAlphaComponent(0.2)), (ring, Theme.accent)] {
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
        let ok = running.filter { !$0.failed && !$0.waiting }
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
        tableView.separatorColor = Theme.separator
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
        rows = Downloads.shared.ordered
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
        bar.trackTintColor = Theme.text.withAlphaComponent(0.15)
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
        } else if a.waiting {
            let pos = Downloads.shared.queuePosition(a.video.videoId) ?? 1
            detail.text = "Wartet – Platz \(pos) (\(a.label)) · tippen: sofort / als Nächstes"
            detail.textColor = Theme.secondary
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

// MARK: - Sound out of MPEG-TS pieces

/// YouTube's HLS of ③ sometimes has picture and sound in the same MPEG-TS pieces; for "Nur Ton" only the
/// AAC sound (ADTS frames) is kept.
enum TSAudio {
    /// ADTS data of one piece; nil = not MPEG-TS. `pid` keeps the sound stream from piece to piece (-1 = not known).
    static func extract(_ data: Data, pid: inout Int) -> Data? {
        let b = [UInt8](data)
        guard b.count >= 188, b[0] == 0x47 else { return nil }
        var out = Data()
        var i = 0
        while i + 188 <= b.count {
            let end = i + 188
            defer { i = end }
            guard b[i] == 0x47 else { continue }
            let start = b[i + 1] & 0x40 != 0
            let p = (Int(b[i + 1] & 0x1F) << 8) | Int(b[i + 2])
            let afc = (b[i + 3] >> 4) & 3
            if afc == 0 || afc == 2 { continue }                    // no payload
            var off = i + 4
            if afc == 3 { off += 1 + Int(b[i + 4]) }                 // adaptation field
            guard off < end else { continue }
            if start && off + 9 <= end && b[off] == 0 && b[off + 1] == 0 && b[off + 2] == 1 {
                // start of a PES packet: stream ids 0xC0…0xDF are sound
                let sid = b[off + 3]
                if pid < 0 && sid >= 0xC0 && sid <= 0xDF { pid = p }
                guard p == pid else { continue }
                off += 9 + Int(b[off + 8])
                guard off < end else { continue }
            } else if p != pid {
                continue
            }
            out.append(contentsOf: b[off..<end])
        }
        return out
    }
}
