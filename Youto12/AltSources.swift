import Foundation

/// Is the own server (Weg ④) reachable right now? (at home yes, on the way usually not)
enum ServerCheck {
    private(set) static var reachable = false
    private static var checked = Date.distantPast
    private static var waiting: [() -> Void] = []

    /// result younger than 60 s
    static var fresh: Bool { return Date().timeIntervalSince(checked) < 60 }

    static func markUnreachable() {
        reachable = false
        checked = Date()
    }

    /// Asks the server (at most 2 s) and calls `done` on the main thread.
    static func refresh(done: (() -> Void)? = nil) {
        DispatchQueue.main.async {
            guard let base = Settings.serverURL, let url = URL(string: base + "/api/v1/stats") else {
                reachable = false
                checked = Date()
                done?()
                return
            }
            if let d = done { waiting.append(d) }
            guard waiting.count <= 1 || done == nil else { return }
            var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 2)
            req.httpMethod = "GET"
            URLSession.shared.dataTask(with: req) { _, response, _ in
                DispatchQueue.main.async {
                    reachable = response is HTTPURLResponse
                    checked = Date()
                    let list = waiting
                    waiting = []
                    for f in list { f() }
                }
            }.resume()
        }
    }
}

/// The alternative playback paths ①–④ (switchable under ⚙ → "Wiedergabe-Weg" and in the settings).
extension InnerTube {

    // MARK: ① Web player – only the video data, YouTube's web player loads the streams itself

    func webPlayerInfo(_ id: String, _ body: JSONDict, done: @escaping (Result<VideoDetails, Error>) -> Void) {
        post("player", ios, body) { r in
            var d: VideoDetails
            if case .success(let j) = r, let parsed = InnerTube.parsePlayer(j, id: id) {
                d = parsed
            } else {
                // details are optional here; title etc. stay as they are in the list
                d = VideoDetails(video: Video(videoId: id, title: ""))
            }
            d.hlsURL = nil
            d.master = nil
            d.dash = []
            d.muxedURL = nil
            d.audioURL = nil
            d.sourceName = "① Web-Player von YouTube"
            done(.success(d))
        }
    }

    // MARK: ② TV client + deciphered signatures

    private func tvClient(_ c: Decipher.TVConfig) -> Client {
        var ctx: JSONDict = ["clientName": "TVHTML5", "clientVersion": c.version, "hl": "de", "gl": Settings.region]
        var headers = ["User-Agent": Decipher.tvUA,
                       "X-Youtube-Client-Name": "7",
                       "X-Youtube-Client-Version": c.version,
                       "Origin": "https://www.youtube.com",
                       "Referer": "https://www.youtube.com/tv"]
        if !c.visitorData.isEmpty {
            ctx["visitorData"] = c.visitorData
            headers["X-Goog-Visitor-Id"] = c.visitorData
        }
        return Client(context: ctx, headers: headers)
    }

    /// Player response of the TV client with real stream URLs (signature and n solved).
    private func tvResponse(_ id: String, done: @escaping (Result<JSONDict, Error>) -> Void) {
        Decipher.shared.prepare { r in
            switch r {
            case .failure(let e):
                done(.failure(e))
            case .success(let cfg):
                let body: JSONDict = ["videoId": id, "contentCheckOk": true, "racyCheckOk": true,
                                      "playbackContext": ["contentPlaybackContext": ["signatureTimestamp": cfg.sts,
                                                                                     "html5Preference": "HTML5_PREF_WANTS"]]]
                self.post("player", self.tvClient(cfg), body) { r in
                    switch r {
                    case .failure(let e):
                        done(.failure(e))
                    case .success(let j):
                        if let why = InnerTube.unplayableReason(j) {
                            return done(.failure(APIError.message("YouTube lehnt den TV-Client ab: " + why)))
                        }
                        Decipher.shared.decipherFormats(j, done: done)
                    }
                }
            }
        }
    }

    func tvPlayer(_ id: String, done: @escaping (Result<VideoDetails, Error>) -> Void) {
        tvResponse(id) { r in
            switch r {
            case .failure(let e):
                done(.failure(APIError.message("② TV-Client: " + e.localizedDescription)))
            case .success(let j):
                guard var d = InnerTube.parsePlayer(j, id: id), !d.dash.isEmpty || d.muxedURL != nil else {
                    return done(.failure(APIError.message("② TV-Client: keine Streams (evtl. nur SABR).")))
                }
                d.hlsURL = nil
                self.finishDash(d, client: "TVHTML5", name: "② TV-Client (Signatur entschlüsselt)", done: done)
            }
        }
    }

    // MARK: ③ iOS client + PO token from BotGuard

    /// Visitor ID that the PO token gets bound to (one per app start).
    private func visitorData(done: @escaping (String?) -> Void) {
        if let v = InnerTube.visitor { return done(v) }
        post("visitor_id", web, [:]) { r in
            var v: String?
            if case .success(let j) = r { v = J.path(j, "responseContext", "visitorData") as? String }
            if let v = v { InnerTube.visitor = v }
            done(v)
        }
    }

    private static var visitor: String?

    private func poResponse(_ id: String, done: @escaping (Result<(JSONDict, String), Error>) -> Void) {
        visitorData { vd in
            guard let vd = vd else { return done(.failure(APIError.message("keine Besucher-ID von YouTube."))) }
            BotGuard.shared.tokens(for: [vd, id]) { r in
                switch r {
                case .failure(let e):
                    done(.failure(e))
                case .success(let tokens):
                    guard let gvs = tokens[vd] else { return done(.failure(APIError.message("kein Token erzeugt."))) }
                    let base = self.ios
                    var ctx = base.context
                    ctx["visitorData"] = vd
                    var headers = base.headers
                    headers["X-Goog-Visitor-Id"] = vd
                    var body: JSONDict = ["videoId": id, "contentCheckOk": true, "racyCheckOk": true]
                    if let p = tokens[id] { body["serviceIntegrityDimensions"] = ["poToken": p] }
                    self.post("player", Client(context: ctx, headers: headers), body) { r in
                        switch r {
                        case .failure(let e):
                            done(.failure(e))
                        case .success(let j):
                            if let why = InnerTube.unplayableReason(j) {
                                return done(.failure(APIError.message("YouTube lehnt ab: " + why)))
                            }
                            done(.success((j, gvs)))
                        }
                    }
                }
            }
        }
    }

    func poTokenPlayer(_ id: String, done: @escaping (Result<VideoDetails, Error>) -> Void) {
        poResponse(id) { r in
            switch r {
            case .failure(let e):
                done(.failure(APIError.message("③ PO-Token: " + e.localizedDescription)))
            case .success(let (j, pot)):
                guard var d = InnerTube.parsePlayer(j, id: id), !d.dash.isEmpty || d.muxedURL != nil else {
                    return done(.failure(APIError.message("③ PO-Token: keine Streams.")))
                }
                d.hlsURL = nil
                d.dash = d.dash.map { $0.with(url: InnerTube.addPot($0.url, pot)) }
                d.muxedURL = d.muxedURL.map { InnerTube.addPot($0, pot) }
                d.audioURL = d.audioURL.map { InnerTube.addPot($0, pot) }
                self.finishDash(d, client: "IOS_PO", name: "③ iOS-Client + PO-Token", done: done)
            }
        }
    }

    private static func addPot(_ u: URL, _ pot: String) -> URL {
        return URL(string: Decipher.setQuery(u.absoluteString, "pot", pot)) ?? u
    }

    // MARK: ④ Own server (Invidious API, streams proxied by the server with local=true)

    private func serverResponse(_ id: String, done: @escaping (Result<(JSONDict, String), Error>) -> Void) {
        guard let base = Settings.serverURL, !base.isEmpty,
              let url = URL(string: base + "/api/v1/videos/\(id)?local=true&hl=de&region=\(Settings.region)") else {
            return done(.failure(APIError.message("Keine Server-Adresse eingetragen (Einstellungen → Eigener Server).")))
        }
        session.dataTask(with: url) { data, response, error in
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            let obj = data.flatMap { (try? JSONSerialization.jsonObject(with: $0, options: [])) as? JSONDict }
            if let o = obj, code < 400, o["error"] == nil { return done(.success((o, base))) }
            let msg = (obj?["error"] as? String) ?? (code > 0 ? "HTTP \(code)" : (error?.localizedDescription ?? "keine Antwort"))
            done(.failure(APIError.message(msg)))
        }.resume()
    }

    func serverPlayer(_ id: String, done: @escaping (Result<VideoDetails, Error>) -> Void) {
        serverResponse(id) { r in
            switch r {
            case .failure(let e):
                done(.failure(APIError.message("④ Server: " + e.localizedDescription)))
            case .success(let (j, base)):
                let d = InnerTube.parseInvidious(j, id: id, base: base)
                guard !d.dash.isEmpty || d.muxedURL != nil || d.hlsURL != nil else {
                    return done(.failure(APIError.message("④ Server: keine Streams geliefert.")))
                }
                let host = URL(string: base)?.host ?? base
                self.finishDash(d, client: "SERVER", name: "④ Eigener Server (\(host))", done: done)
            }
        }
    }

    private static func int(_ v: Any?) -> Int? {
        if let i = v as? Int { return i }
        if let s = v as? String { return Int(s) }
        return nil
    }

    private static func absolute(_ s: String, _ base: String) -> URL? {
        if s.hasPrefix("http://") || s.hasPrefix("https://") { return URL(string: s) }
        if s.hasPrefix("//") { return URL(string: "https:" + s) }
        return URL(string: base + (s.hasPrefix("/") ? s : "/" + s))
    }

    private static func range(_ v: Any?) -> (Int, Int)? {
        guard let s = v as? String else { return nil }
        let p = s.components(separatedBy: "-").compactMap { Int($0) }
        return p.count == 2 ? (p[0], p[1]) : nil
    }

    static func parseInvidious(_ j: JSONDict, id: String, base: String) -> VideoDetails {
        var v = Video(videoId: (j["videoId"] as? String) ?? id, title: (j["title"] as? String) ?? "")
        v.author = j["author"] as? String
        v.authorId = j["authorId"] as? String
        v.lengthSeconds = int(j["lengthSeconds"])
        if let n = int(j["viewCount"]) { v.viewText = Fmt.number(n) + " Aufrufe" }
        if (j["liveNow"] as? Bool) == true { v.liveNow = true }
        var d = VideoDetails(video: v)
        d.description = (j["description"] as? String) ?? ""
        if let h = j["hlsUrl"] as? String { d.hlsURL = absolute(h, base) }
        for f in (j["formatStreams"] as? [JSONDict]) ?? [] where int(f["itag"]) == 18 {
            if let s = f["url"] as? String { d.muxedURL = absolute(s, base) }
        }
        for f in (j["adaptiveFormats"] as? [JSONDict]) ?? [] {
            guard let s = f["url"] as? String, let url = absolute(s, base), let itag = int(f["itag"]),
                  let type = f["type"] as? String,
                  let ini = range(f["init"]), let idx = range(f["index"]), idx.1 > idx.0 else { continue }
            let isAudio = type.hasPrefix("audio")
            guard type.hasPrefix("video/mp4") || type.hasPrefix("audio/mp4") else { continue }
            let bitrate = int(f["bitrate"]) ?? 0
            var w = 0, h = 0
            if let size = f["size"] as? String {
                let p = size.components(separatedBy: "x").compactMap { Int($0) }
                if p.count == 2 { w = p[0]; h = p[1] }
            }
            let fps = Double(int(f["fps"]) ?? 30)
            let codecs = HLSMaster.attribute(type, "codecs") ?? ""
            d.dash.append(DashFormat(url: url, itag: itag, codecs: codecs, isAudio: isAudio, width: w, height: h,
                                     bitrate: bitrate, label: HLSMaster.label(height: min(w, h), fps: fps),
                                     initEnd: ini.1, indexStart: idx.0, indexEnd: idx.1))
        }
        if let best = AudioTracks.pick(d.dash.filter { $0.isAudio && $0.codecs.hasPrefix("mp4a") }).first {
            d.audioURL = best.url
        }
        return d
    }

    // MARK: Shared

    /// Own HLS from the DASH tracks (through the local proxy); without tracks, the MP4 is used.
    private func finishDash(_ d: VideoDetails, client: String, name: String,
                            done: @escaping (Result<VideoDetails, Error>) -> Void) {
        var d = d
        d.sourceName = name
        guard !d.dash.isEmpty else { return done(.success(d)) }
        DashHLS.build(d.dash, session: session, videoId: d.video.videoId, client: client) { master in
            d.master = master
            if master == nil {
                d.sourceName += " – Spuren nicht lesbar"
                if d.muxedURL == nil && d.hlsURL == nil {
                    return done(.failure(APIError.message(name + ": Spuren konnten nicht gelesen werden.")))
                }
            }
            done(.success(d))
        }
    }

    /// Fresh URLs (itag → URL) for the proxy, for the clients of ②–④.
    func altStreamURLs(_ id: String, client: String, done: @escaping ([String: URL]) -> Void) -> Bool {
        switch client {
        case "TVHTML5":
            tvResponse(id) { r in
                var out: [String: URL] = [:]
                if case .success(let j) = r, let d = InnerTube.parsePlayer(j, id: id) {
                    for f in d.dash { out[f.trackKey] = f.url }
                }
                done(out)
            }
        case "IOS_PO":
            poResponse(id) { r in
                var out: [String: URL] = [:]
                if case .success(let (j, pot)) = r, let d = InnerTube.parsePlayer(j, id: id) {
                    for f in d.dash { out[f.trackKey] = InnerTube.addPot(f.url, pot) }
                }
                done(out)
            }
        case "SERVER":
            serverResponse(id) { r in
                var out: [String: URL] = [:]
                if case .success(let (j, base)) = r {
                    for f in InnerTube.parseInvidious(j, id: id, base: base).dash { out[f.trackKey] = f.url }
                }
                done(out)
            }
        default:
            return false
        }
        return true
    }
}

extension DashFormat {
    func with(url: URL) -> DashFormat {
        return DashFormat(url: url, itag: itag, codecs: codecs, isAudio: isAudio, width: width, height: height,
                          bitrate: bitrate, label: label, initEnd: initEnd, indexStart: indexStart, indexEnd: indexEnd)
    }
}
