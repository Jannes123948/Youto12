import Foundation
import Network

/// Local HTTP proxy for YouTube media segments (127.0.0.1, Network.framework, iOS 12).
///
/// Why: When AVPlayer loads the googlevideo segments itself, YouTube refuses later parts on the device
/// (0.0.5: picture stopped at 1:02, 0.0.5.5: from 0:15, after seeking nothing played). Here, the app fetches
/// every segment itself with URLSession. If YouTube refuses a segment (403 etc.), we fetch fresh stream URLs
/// in the background and load the same segment again – AVPlayer notices nothing and keeps playing.
///
/// Client switch (0.0.8): Stream test on macOS (11/2026) showed the pipeline itself plays fine past 1:02 and seeking
/// works. The 1:02 stop happens only on the user's device/connection: YouTube refuses the iOS client's streams
/// after ~1 min without a PO token (Android-VR, which needs none, rejects many videos and all Shorts). The files
/// of one itag are byte-identical across clients (same contentLength/lmt), so when a client is refused, the proxy
/// switches to the next client (Android-VR → Android → iOS) and loads the same bytes from there.
final class LocalProxy {
    static let shared = LocalProxy()

    private struct Stream {
        var url: URL
        let videoId: String
        /// client whose URL is currently used (can change, see `switchClient`)
        var client: String
        let itag: Int
        /// itag + language (`DashFormat.trackKey`): the same itag exists once per audio language
        let track: String
        let isAudio: Bool
    }

    private let queue = DispatchQueue(label: "youto12.proxy")
    private let lock = NSLock()
    private var listener: NWListener?
    private var port: UInt16 = 0
    private var streams: [String: Stream] = [:]
    /// texts served under /t/<name> (master playlist for HLS downloads)
    private var texts: [String: String] = [:]
    private var waiting: [String: [(Bool) -> Void]] = [:]
    private var lastRefresh: [String: Date] = [:]
    /// clients already used per video (for the client switch)
    private var tried: [String: Set<String>] = [:]
    private static let clients = ["ANDROID_VR", "ANDROID", "IOS"]
    /// Test hook (stream test): pretend YouTube refuses this client from this byte on
    var testRefuse: ((String, Int) -> Bool)?
    private let session: URLSession
    // Preloaded segments (path -> bytes), only accessed on `queue`
    private var cache: [String: Data] = [:]
    private var cacheOrder: [String] = []
    private var cacheBytes = 0
    private var pending: [String: [(Data?) -> Void]] = [:]
    private static let cacheLimit = 60 * 1024 * 1024
    /// Messages for "Stream-Infos" (called on any thread)
    var onLog: ((String) -> Void)?

    private init() {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 20
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.httpShouldSetCookies = false
        c.httpCookieAcceptPolicy = .never
        c.httpMaximumConnectionsPerHost = 6
        session = URLSession(configuration: c)
    }

    // MARK: Server

    func start() {
        queue.async { self.startListener() }
    }

    private func startListener() {
        guard listener == nil else { return }
        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        params.requiredInterfaceType = .loopback
        guard let l = try? NWListener(using: params, on: .any) else {
            queue.asyncAfter(deadline: .now() + 2) { self.startListener() }
            return
        }
        l.stateUpdateHandler = { [weak self, weak l] state in
            guard let self = self, let l = l else { return }
            switch state {
            case .ready:
                self.lock.lock()
                self.port = l.port?.rawValue ?? 0
                self.lock.unlock()
            case .failed:
                l.cancel()
                self.lock.lock()
                self.port = 0
                self.lock.unlock()
                if self.listener === l { self.listener = nil }
                self.queue.asyncAfter(deadline: .now() + 1) { self.startListener() }
            default:
                break
            }
        }
        l.newConnectionHandler = { [weak self] c in self?.accept(c) }
        listener = l
        l.start(queue: queue)
    }

    /// iOS may silently close the listening socket while the app is in the background: ask ourselves (1 s);
    /// no HTTP answer → start a new listener (new port; playlists built afterwards use it).
    func checkAlive() {
        guard let base = baseURL, let url = URL(string: base + "/ping") else { return start() }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 1)
        req.httpMethod = "GET"
        URLSession.shared.dataTask(with: req) { _, response, _ in
            guard !(response is HTTPURLResponse) else { return }
            self.queue.async {
                self.listener?.cancel()
                self.listener = nil
                self.lock.lock()
                self.port = 0
                self.lock.unlock()
                self.startListener()
            }
        }.resume()
    }

    /// The server's address once it answers (main thread): asks itself, starts it again if needed and waits
    /// up to `timeout` seconds (user: download "lokaler Server nicht bereit" right after the app came back).
    func whenReady(timeout: Double = 4, done: @escaping (String?) -> Void) {
        let deadline = Date().addingTimeInterval(timeout)
        func poll() {
            if let base = baseURL, let url = URL(string: base + "/ping") {
                var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 1)
                req.httpMethod = "GET"
                URLSession.shared.dataTask(with: req) { _, response, _ in
                    DispatchQueue.main.async {
                        if response is HTTPURLResponse { return done(base) }
                        self.queue.async {
                            self.listener?.cancel()
                            self.listener = nil
                            self.lock.lock()
                            self.port = 0
                            self.lock.unlock()
                            self.startListener()
                        }
                        retry()
                    }
                }.resume()
            } else {
                start()
                retry()
            }
        }
        func retry() {
            guard Date() < deadline else { return done(nil) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { poll() }
        }
        poll()
    }

    /// e.g. "http://127.0.0.1:52345", nil while the server is not ready (then AVPlayer loads directly).
    var baseURL: String? {
        lock.lock()
        defer { lock.unlock() }
        return port == 0 ? nil : "http://127.0.0.1:\(port)"
    }

    /// Serves a text (e.g. an HLS master) at http://127.0.0.1:<port>/t/<name>
    func registerText(_ text: String, name: String) -> URL? {
        guard let base = baseURL else { return nil }
        lock.lock()
        texts[name] = text
        lock.unlock()
        return URL(string: base + "/t/" + name)
    }

    /// Registers a track; returns the key used in the segment URLs.
    func register(url: URL, videoId: String, client: String, itag: Int, track: String, isAudio: Bool) -> String {
        let key = "\(videoId)-\(client)-\(track)".replacingOccurrences(of: "/", with: "_")
        lock.lock()
        streams[key] = Stream(url: url, videoId: videoId, client: client, itag: itag, track: track, isAudio: isAudio)
        touch(videoId)
        // Up to 0.2.2 only the newest video was kept here: after ~50 Shorts the prepared next Shorts
        // (and a paused video) lost their tracks → 404 → Shorts fell back to a source that cannot be preloaded.
        if streams.count > 400 {
            let keep = Set(recent.suffix(20))
            streams = streams.filter { keep.contains($0.value.videoId) }
            recent = Array(recent.suffix(20))
        }
        lock.unlock()
        return key
    }

    private func stream(_ key: String) -> Stream? {
        lock.lock()
        defer { lock.unlock() }
        if let s = streams[key] {
            if recent.last != s.videoId { touch(s.videoId) }
            return s
        }
        return nil
    }

    /// Videos by last use (newest last); call with `lock` held
    private var recent: [String] = []
    private func touch(_ videoId: String) {
        if let i = recent.lastIndex(of: videoId) { recent.remove(at: i) }
        recent.append(videoId)
        if recent.count > 200 { recent.removeFirst(recent.count - 200) }
    }

    // MARK: Preloading

    /// Loads the given local segment URLs into memory (e.g. the first 10 s of the next Shorts).
    func preload(_ urls: [String]) {
        queue.async {
            for u in urls {
                guard let path = URL(string: u)?.path, let p = self.parse(path),
                      self.cache[path] == nil, self.pending[path] == nil else { continue }
                self.pending[path] = []
                self.fetch(p.key, from: p.start, to: p.end, attempt: 2) { data, _ in
                    let waiters = self.pending.removeValue(forKey: path) ?? []
                    if let d = data { self.store(path, d) }
                    for w in waiters { w(data) }
                }
            }
        }
    }

    private func store(_ path: String, _ data: Data) {
        cache[path] = data
        cacheOrder.append(path)
        cacheBytes += data.count
        while cacheBytes > LocalProxy.cacheLimit, !cacheOrder.isEmpty {
            let old = cacheOrder.removeFirst()
            cacheBytes -= cache.removeValue(forKey: old)?.count ?? 0
        }
    }

    /// "/s/<key>/<start>-<end>"
    private func parse(_ path: String) -> (key: String, start: Int, end: Int)? {
        let parts = path.components(separatedBy: "/")
        guard parts.count == 4, parts[1] == "s" else { return nil }
        let se = parts[3].components(separatedBy: "-").compactMap { Int($0) }
        guard se.count == 2, se[1] >= se[0] else { return nil }
        return (parts[2], se[0], se[1])
    }

    // MARK: Requests

    private func accept(_ c: NWConnection) {
        c.start(queue: queue)
        receive(c, Data())
    }

    private func receive(_ c: NWConnection, _ buffer: Data) {
        c.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self] data, _, complete, error in
            guard let self = self else { return }
            var b = buffer
            if let d = data { b.append(d) }
            if let end = b.range(of: Data("\r\n\r\n".utf8)) {
                self.handle(c, String(decoding: b[b.startIndex..<end.lowerBound], as: UTF8.self))
            } else if complete || error != nil || b.count > 65_536 {
                c.cancel()
            } else {
                self.receive(c, b)
            }
        }
    }

    /// Path: /s/<key>/<start>-<end>  (byte range of the segment in the YouTube file)
    private func handle(_ c: NWConnection, _ header: String) {
        let lines = header.components(separatedBy: "\r\n")
        let first = (lines.first ?? "").components(separatedBy: " ")
        guard first.count >= 2 else { return reply(c, status: 400) }
        let method = first[0]
        let path = first[1]
        if path.hasPrefix("/t/") {
            lock.lock()
            let text = texts[String(path.dropFirst(3))]
            lock.unlock()
            guard let t = text else { return reply(c, status: 404) }
            let body = Data(t.utf8)
            return reply(c, status: 200, type: "application/vnd.apple.mpegurl",
                         body: method == "HEAD" ? nil : body, length: body.count)
        }
        guard let p = parse(path), let s = stream(p.key) else { return reply(c, status: 404) }
        let key = p.key, start = p.start, end = p.end
        let total = end - start + 1

        // Range from AVPlayer refers to the segment itself (0 = first byte of the segment)
        var lo = 0, hi = total - 1, partial = false
        for l in lines.dropFirst() where l.lowercased().hasPrefix("range:") {
            let v = l.dropFirst(6).trimmingCharacters(in: .whitespaces).lowercased()
            guard v.hasPrefix("bytes=") else { continue }
            let r = v.dropFirst(6).components(separatedBy: "-")
            if r.count == 2, let a = Int(r[0]) {
                lo = min(a, total - 1)
                if let b = Int(r[1]) { hi = min(b, total - 1) }
                partial = true
            }
        }
        guard hi >= lo else { return reply(c, status: 416) }
        let type = s.isAudio ? "audio/mp4" : "video/mp4"
        if method == "HEAD" {
            return reply(c, status: partial ? 206 : 200, type: type, body: nil, length: hi - lo + 1,
                         range: partial ? (lo, hi, total) : nil)
        }
        // already preloaded?
        let serve: (Data) -> Void = { [weak self] full in
            guard let self = self else { return }
            let part = full.subdata(in: lo..<(hi + 1))
            self.reply(c, status: partial ? 206 : 200, type: type, body: part, length: part.count,
                       range: partial ? (lo, hi, total) : nil)
        }
        if let full = cache[path], full.count == total {
            return serve(full)
        }
        if pending[path] != nil {
            pending[path]?.append { [weak self] data in
                if let d = data, d.count == total {
                    serve(d)
                } else {
                    self?.load(c, key: key, start: start, lo: lo, hi: hi, total: total, partial: partial, type: type)
                }
            }
            return
        }
        load(c, key: key, start: start, lo: lo, hi: hi, total: total, partial: partial, type: type)
    }

    private func load(_ c: NWConnection, key: String, start: Int, lo: Int, hi: Int, total: Int,
                      partial: Bool, type: String) {
        fetch(key, from: start + lo, to: start + hi, attempt: 0) { [weak self] data, code in
            guard let self = self else { return }
            if let data = data {
                self.reply(c, status: partial ? 206 : 200, type: type, body: data, length: data.count,
                           range: partial ? (lo, lo + data.count - 1, total) : nil)
            } else {
                self.reply(c, status: code >= 400 ? code : 502)
            }
        }
    }

    private func fetch(_ key: String, from lo: Int, to hi: Int, attempt: Int,
                       done: @escaping (Data?, Int) -> Void) {
        guard let s = stream(key) else { return done(nil, 404) }
        let finished: (Data?, Int, Error?) -> Void = { [weak self] data, code, error in
            guard let self = self else { return }
            let want = hi - lo + 1
            if let data = data, code == 206, data.count == want {
                return self.queue.async { done(data, code) }
            }
            if let data = data, code == 200, data.count > hi {
                // server ignored the range: cut it out ourselves
                return self.queue.async { done(data.subdata(in: lo..<(hi + 1)), 206) }
            }
            let why = code > 0 ? "HTTP \(code)" : (error?.localizedDescription ?? "keine Antwort")
            guard attempt < 6 else {
                self.onLog?("Stück bei Byte \(lo) (itag \(s.itag), \(s.client)): \(why) – aufgegeben")
                return self.queue.async { done(nil, code) }
            }
            let retry = {
                self.queue.asyncAfter(deadline: .now() + (attempt == 0 ? 0 : 0.5)) {
                    self.fetch(key, from: lo, to: hi, attempt: attempt + 1, done: done)
                }
            }
            if code == 0 && attempt == 0 {
                self.onLog?("Stück bei Byte \(lo) (itag \(s.itag)): \(why) → nochmal")
                retry()                                     // network hiccup: just try again
            } else if attempt % 2 == 0 {
                self.onLog?("Stück bei Byte \(lo) (itag \(s.itag), \(s.client)): \(why) → neue Adresse")
                self.refresh(s.videoId, client: s.client) { _ in retry() }
            } else {
                self.onLog?("Stück bei Byte \(lo) (itag \(s.itag), \(s.client)): \(why) → anderer Client")
                self.switchClient(s.videoId, from: s.client) { _ in retry() }
            }
        }
        if let refuse = testRefuse, refuse(s.client, lo) {
            return finished(nil, 403, nil)
        }
        var req = URLRequest(url: s.url)
        req.setValue("bytes=\(lo)-\(hi)", forHTTPHeaderField: "Range")
        session.dataTask(with: req) { data, response, error in
            finished(data, (response as? HTTPURLResponse)?.statusCode ?? 0, error)
        }.resume()
    }

    /// Fetches fresh stream URLs for all tracks of a video (several waiting segments share one request).
    private func refresh(_ videoId: String, client: String, done: @escaping (Bool) -> Void) {
        let k = videoId + "|" + client
        lock.lock()
        if let t = lastRefresh[k], Date().timeIntervalSince(t) < 4 {
            lock.unlock()
            return done(true)           // URLs are brand-new already
        }
        if waiting[k] != nil {
            waiting[k]?.append(done)
            lock.unlock()
            return
        }
        waiting[k] = [done]
        lock.unlock()
        InnerTube.shared.streamURLs(videoId, client: client) { [weak self] urls in
            guard let self = self else { return }
            self.lock.lock()
            for (key, s) in self.streams where s.videoId == videoId && s.client == client {
                if let u = urls[s.track], LocalProxy.sameFile(u, s.url) { self.streams[key]?.url = u }
            }
            self.lastRefresh[k] = Date()
            let list = self.waiting.removeValue(forKey: k) ?? []
            self.lock.unlock()
            if urls.isEmpty { self.onLog?("Neue Adressen (\(client)): keine erhalten") }
            for f in list { f(!urls.isEmpty) }
        }
    }

    /// Moves all tracks of a video to the next client that delivers the same files.
    private func switchClient(_ videoId: String, from current: String, done: @escaping (Bool) -> Void) {
        let k = videoId + "|switch"
        lock.lock()
        // another segment of this video has already switched away from `current`
        let onCurrent = streams.values.contains { $0.videoId == videoId && $0.client == current }
        if !onCurrent {
            lock.unlock()
            return done(true)
        }
        if waiting[k] != nil {
            waiting[k]?.append(done)
            lock.unlock()
            return
        }
        waiting[k] = [done]
        tried[videoId, default: []].insert(current)
        lock.unlock()
        trySwitch(videoId, from: current, k)
    }

    private func trySwitch(_ videoId: String, from current: String, _ k: String) {
        lock.lock()
        let next = LocalProxy.clients.first { !(tried[videoId] ?? []).contains($0) }
        if let n = next { tried[videoId, default: []].insert(n) }
        lock.unlock()
        guard let n = next else {
            // all clients used: start over with the full list next time
            lock.lock()
            tried[videoId] = [current]
            let list = waiting.removeValue(forKey: k) ?? []
            lock.unlock()
            onLog?("Kein weiterer Client liefert dieses Video")
            for f in list { f(false) }
            return
        }
        InnerTube.shared.streamURLs(videoId, client: n) { [weak self] urls in
            guard let self = self else { return }
            self.lock.lock()
            var moved = 0
            for (key, s) in self.streams where s.videoId == videoId && s.client == current {
                if let u = urls[s.track], LocalProxy.sameFile(u, s.url) {
                    self.streams[key]?.url = u
                    self.streams[key]?.client = n
                    moved += 1
                }
            }
            if moved > 0 { self.lastRefresh[videoId + "|" + n] = Date() }
            let list = moved > 0 ? (self.waiting.removeValue(forKey: k) ?? []) : []
            self.lock.unlock()
            if moved > 0 {
                self.onLog?("Wechsel zu Client \(n) (\(moved) Spuren)")
                for f in list { f(true) }
            } else {
                self.onLog?("Client \(n): " + (urls.isEmpty ? "abgelehnt" : "andere Dateien"))
                self.trySwitch(videoId, from: current, k)
            }
        }
    }

    /// Same file on YouTube's side: `lmt` (last modified) must match when both URLs carry it.
    private static func sameFile(_ a: URL, _ b: URL) -> Bool {
        func lmt(_ u: URL) -> String? {
            return URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "lmt" }?.value
        }
        guard let x = lmt(a), let y = lmt(b) else { return true }
        return x == y
    }

    private func reply(_ c: NWConnection, status: Int, type: String = "text/plain", body: Data? = nil,
                       length: Int = 0, range: (Int, Int, Int)? = nil) {
        let text: String
        switch status {
        case 200: text = "OK"
        case 206: text = "Partial Content"
        case 404: text = "Not Found"
        case 416: text = "Range Not Satisfiable"
        default: text = "Error"
        }
        var head = "HTTP/1.1 \(status) \(text)\r\n"
        head += "Content-Type: \(type)\r\n"
        head += "Content-Length: \(status < 300 ? length : 0)\r\n"
        head += "Accept-Ranges: bytes\r\n"
        if let r = range { head += "Content-Range: bytes \(r.0)-\(r.1)/\(r.2)\r\n" }
        head += "Connection: close\r\n\r\n"
        var out = Data(head.utf8)
        if status < 300, let b = body { out.append(b) }
        c.send(content: out, completion: .contentProcessed { _ in c.cancel() })
    }
}
