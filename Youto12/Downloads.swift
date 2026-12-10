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

    enum Quality: String {
        case p1080 = "1080p", p720 = "720p", p480 = "480p", p360 = "360p", audio = "Nur Ton"
        var maxHeight: Int {
            switch self {
            case .p1080: return 1080
            case .p720: return 720
            case .p480: return 480
            case .p360: return 360
            case .audio: return 0
            }
        }
        static let all: [Quality] = [.p1080, .p720, .p480, .p360, .audio]
    }

    struct Active {
        let video: Video
        let quality: Quality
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

    func start(_ video: Video, quality: Quality) {
        let id = video.videoId
        guard active[id] == nil || active[id]?.failed == true else { return }
        setCancelled(id, false)
        active[id] = Active(video: video, quality: quality, fraction: 0, status: "Suche Quelle …", failed: false)
        changed()
        // a little more time when the app goes to the background meanwhile
        var task = UIBackgroundTaskIdentifier.invalid
        task = UIApplication.shared.beginBackgroundTask(withName: "download") {
            UIApplication.shared.endBackgroundTask(task)
            task = .invalid
        }
        let end = {
            if task != .invalid { UIApplication.shared.endBackgroundTask(task) }
            task = .invalid
        }
        InnerTube.shared.downloadSource(id) { [weak self] r in
            guard let self = self, !self.isCancelled(id) else { return end() }
            switch r {
            case .failure(let e):
                self.fail(id, e.localizedDescription)
                end()
            case .success(let (d, client)):
                self.run(video, d, client: client, quality: quality) { result in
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
                        end()
                    }
                }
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

    private func run(_ video: Video, _ d: VideoDetails, client: String, quality: Quality,
                     done: @escaping (Result<DownloadItem, Error>) -> Void) {
        let id = video.videoId
        let name = Downloads.fileName(video.title, id)
        let audios = d.dash.filter { $0.isAudio && $0.codecs.hasPrefix("mp4a") }
        let audioTrack = AudioTracks.pick(audios, videoId: id).first
        let videos = d.dash.filter { !$0.isAudio && $0.codecs.hasPrefix("avc1") }
            .sorted { ($0.height, $0.bitrate) > ($1.height, $1.bitrate) }
        let videoTrack = quality == .audio ? nil
            : (videos.first { min($0.width, $0.height) <= quality.maxHeight } ?? videos.last)
        let made: (URL, String) -> DownloadItem = { target, label in
            let size = (try? FileManager.default.attributesOfItem(atPath: target.path))?[.size] as? Int64 ?? 0
            return DownloadItem(video: video, label: label, file: target.lastPathComponent, bytes: size,
                                date: Date().timeIntervalSince1970)
        }

        // no separate tracks (Android MP4): one file
        guard let a = audioTrack, quality == .audio || videoTrack != nil else {
            guard let u = d.muxedURL else { return done(.failure(APIError.message("Keine ladbaren Spuren gefunden."))) }
            let target = Downloads.folder.appendingPathComponent(name + ".mp4")
            load(id, url: u, key: nil, client: client, to: target, share: (0, 1)) { r in
                switch r {
                case .failure(let e): done(.failure(e))
                case .success: done(.success(made(target, "360p")))
                }
            }
            return
        }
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
                let label = tmpVideo == nil ? Quality.audio.rawValue : (videoTrack?.label ?? quality.rawValue)
                done(.success(made(target, label)))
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
    /// ⬇ below a video or in the ⋮ menu: choose the quality, or cancel / delete
    func showDownloadMenu(_ v: Video) {
        let dl = Downloads.shared
        var entries: [MenuEntry] = []
        if let a = dl.active[v.videoId] {
            if a.failed {
                entries.append(MenuEntry("Erneut versuchen (\(a.quality.rawValue))", icon: "⬇") { dl.start(v, quality: a.quality) })
            }
            entries.append(MenuEntry("Download abbrechen", icon: "✕") { dl.cancel(v.videoId) })
            presentMenu(entries, title: a.failed ? "Fehler: " + a.status : "Lädt: " + a.status)
            return
        }
        if let item = dl.item(v.videoId) {
            var e = MenuEntry("Download löschen (\(item.label), \(ByteCountFormatter.string(fromByteCount: item.bytes, countStyle: .file)))",
                              icon: "✕") { dl.remove(v.videoId) }
            e.destructive = true
            entries.append(e)
            presentMenu(entries, title: "Heruntergeladen – spielt auch ohne Internet")
            return
        }
        let remembered = UserDefaults.standard.string(forKey: "downloadQuality")
        for q in Downloads.Quality.all {
            entries.append(MenuEntry(q.rawValue, icon: "⬇", checked: q.rawValue == remembered) {
                UserDefaults.standard.set(q.rawValue, forKey: "downloadQuality")
                dl.start(v, quality: q)
            })
        }
        presentMenu(entries, title: "Herunterladen (Qualität)")
    }
}
