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

    // MARK: ③ WEB client with Safari UA (signed in) + PO token → YouTube's HLS up to 1080p
    //
    // As yt-dlp's "web_safari" (12/2026): signed-in requests with a PO token get `hlsManifestUrl` with H.264 + AAC
    // variants (itag 95 = 720p, 96 = 1080p), which AVPlayer on iOS 12 plays natively. The stream token goes into the
    // manifest path as `/pot/<token>`; YouTube binds it to the video ID (experiment), otherwise to the data sync ID
    // or visitor ID – so all candidates are minted and the first one whose segment loads is used.
    // Tested from home without account: no HLS (only SABR) – the account is what makes the difference.

    private static let safariUA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/15.5 Safari/605.1.15,gzip(gfe)"

    private func webSafari(_ visitor: String) -> Client {
        return Client(context: ["clientName": "WEB", "clientVersion": InnerTube.currentWebVersion,
                                "hl": "de", "gl": Settings.region, "visitorData": visitor],
                      headers: ["User-Agent": InnerTube.safariUA,
                                "X-Youtube-Client-Name": "1",
                                "X-Youtube-Client-Version": InnerTube.currentWebVersion,
                                "X-Goog-Visitor-Id": visitor,
                                "Origin": "https://www.youtube.com",
                                "Referer": "https://www.youtube.com/"])
    }

    /// Visitor ID (one per app start).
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
    /// Data sync ID of the signed-in account (from the last WEB response)
    private static var datasync: String?

    /// Gets BotGuard (hidden web view, ~2 s) and the TV player script ready in the background, so the first
    /// video over ③ does not wait for them (app start / back in the foreground; only when ③ may be used).
    func warmUpPoToken() {
        guard Account.isLoggedIn else { return }
        let way = Settings.streamSource
        guard way == .potoken || way == .auto else { return }
        Decipher.shared.warmUp()
        visitorData { vd in
            BotGuard.shared.warmUp()
            if let vd = vd { BotGuard.shared.tokens(for: [vd]) { _ in } }
        }
    }

    /// ③ for videos where YouTube answered 403 while playing (main thread): 1 = with player token,
    /// 2 = with player token and stream token first. Raised by `PlayerManager.recover`.
    private static var poLevel: [String: Int] = [:]

    static func poTokenRefused(_ id: String) -> Int {
        let l = min(2, (poLevel[id] ?? 0) + 1)
        poLevel[id] = l
        return l
    }

    /// ③ web_safari HLS (signed in). Since 0.2.4: the player request goes out at once WITHOUT player token
    /// (yt-dlp: web_safari's HLS needs no PO token); BotGuard mints the token in parallel and is only used when
    /// that fails. Stream tokens only when the HLS does not play without one. Times go to "Stream-Infos".
    func poTokenPlayer(_ id: String, done: @escaping (Result<VideoDetails, Error>) -> Void) {
        let t0 = Date()
        var times: [String] = []
        let timesLock = NSLock()
        let mark: (String) -> Void = { what in
            timesLock.lock()
            times.append(String(format: "%@ %.1f", what, Date().timeIntervalSince(t0)))
            timesLock.unlock()
        }
        let fail: (String) -> Void = { why in
            mark("Fehler")
            timesLock.lock()
            let t = times.joined(separator: ", ")
            timesLock.unlock()
            done(.failure(APIError.message("③ PO-Token: " + why + " (Zeiten s: " + t + ")")))
        }
        guard Account.isLoggedIn else {
            return fail("braucht die Anmeldung mit Google (Einstellungen → Konto).")
        }
        let level = InnerTube.poLevel[id] ?? 0
        visitorData { vd in
            guard let vd = vd else { return fail("keine Besucher-ID von YouTube.") }
            mark("Besucher")
            // runs in parallel: player token (only needed if the fast way fails) and the TV player script (n solver)
            var tokenResult: Result<[String: String], Error>?
            var tokenWaiter: (() -> Void)?
            BotGuard.shared.tokens(for: [id]) { r in
                tokenResult = r
                tokenWaiter?()
                tokenWaiter = nil
            }
            Decipher.shared.prepare { _ in }
            let finished: (VideoDetails, String) -> Void = { d, how in
                var d = d
                mark("fertig")
                timesLock.lock()
                d.sourceName = "③ Web-HLS (angemeldet, \(how)) · Zeiten s: " + times.joined(separator: ", ")
                timesLock.unlock()
                done(.success(d))
            }
            // both ways at the same time (before: the token way only started after the fast way had failed,
            // user: ③ slow): 1. without player token, 2. with player token as soon as BotGuard has it.
            // The first that works wins; an error only when both failed.
            let lock = NSLock()
            var settled = false
            var pending = 2
            var errors: [String] = []
            let win: (VideoDetails, String) -> Void = { d, how in
                lock.lock()
                if settled { lock.unlock(); return }
                settled = true
                lock.unlock()
                finished(d, how)
            }
            let lose: (String) -> Void = { why in
                lock.lock()
                errors.append(why)
                pending -= 1
                let last = pending == 0 && !settled
                if last { settled = true }
                let all = errors.joined(separator: " / ")
                lock.unlock()
                if last { fail(all) }
            }
            if level > 0 {
                lose("ohne Token: übersprungen (403 beim Abspielen)")
            } else {
                self.poTokenAttempt(id, vd, playerToken: nil, streamTokenFirst: false, mark: mark) { r in
                    switch r {
                    case .success(let (d, how)): win(d, "Player-Token: nicht nötig, " + how)
                    case .failure(let e): lose("ohne Token: " + e.localizedDescription)
                    }
                }
            }
            let slow: (Result<[String: String], Error>) -> Void = { r in
                lock.lock()
                let already = settled
                lock.unlock()
                if already { return }           // the fast way already plays
                guard case .success(let pt) = r, let token = pt[id] else {
                    if case .failure(let e) = r { return lose("Token: " + e.localizedDescription) }
                    return lose("kein Token erzeugt")
                }
                mark("Token")
                self.poTokenAttempt(id, vd, playerToken: token, streamTokenFirst: level >= 2, mark: mark) { r2 in
                    switch r2 {
                    case .success(let (d, how)): win(d, "Player-Token: ja, " + how)
                    case .failure(let e2): lose("mit Token: " + e2.localizedDescription)
                    }
                }
            }
            DispatchQueue.main.async {     // tokenResult/tokenWaiter live on the main thread
                if let r = tokenResult { slow(r) } else { tokenWaiter = { if let r = tokenResult { slow(r) } } }
            }
        }
    }

    /// One player request (web_safari) + manifest check; result: details and a note on the stream token.
    private func poTokenAttempt(_ id: String, _ vd: String, playerToken: String?, streamTokenFirst: Bool,
                                mark: @escaping (String) -> Void,
                                done: @escaping (Result<(VideoDetails, String), Error>) -> Void) {
        let fail: (String) -> Void = { done(.failure(APIError.message($0))) }
        let send: (Int?) -> Void = { sts in
            var body: JSONDict = ["videoId": id, "contentCheckOk": true, "racyCheckOk": true]
            if let t = playerToken { body["serviceIntegrityDimensions"] = ["poToken": t] }
            if let sts = sts {
                body["playbackContext"] = ["contentPlaybackContext": ["signatureTimestamp": sts,
                                                                      "html5Preference": "HTML5_PREF_WANTS"]]
            }
            self.post("player", self.webSafari(vd), body) { r in
                mark(playerToken == nil ? "Player" : "Player mit Token")
                switch r {
                case .failure(let e):
                    fail(e.localizedDescription)
                case .success(let j):
                    if let ds = J.path(j, "responseContext", "mainAppWebResponseContext", "datasyncId") as? String,
                       !ds.isEmpty {
                        InnerTube.datasync = ds
                    }
                    if let why = InnerTube.unplayableReason(j) { return fail("YouTube lehnt ab: " + why) }
                    guard var d = InnerTube.parsePlayer(j, id: id), let hls = d.hlsURL else {
                        return fail("kein HLS (nur SABR)")
                    }
                    d.dash = []
                    d.audioURL = nil
                    d.muxedURL = nil
                    self.fixN(hls.absoluteString) { manifest, nNote in
                        mark(nNote)
                        let ok: (URL, HLSMaster, String) -> Void = { url, master, which in
                            mark("Prüfung")
                            d.hlsURL = url
                            d.master = master
                            done(.success((d, "Stream-Token: " + which)))
                        }
                        // stream tokens: signed in → bound to the account's data sync ID (as yt-dlp);
                        // YouTube experiment → video ID; logged out → visitor data
                        let withTokens: ([String], @escaping ((URL, HLSMaster, String)?, [String]) -> Void) -> Void = { tried, cb in
                            var ids: [String] = []
                            if let ds = InnerTube.datasync { ids.append(ds) }
                            ids += [id, vd]
                            BotGuard.shared.tokens(for: ids) { r in
                                guard case .success(let tokens) = r else {
                                    var why = "keine Stream-Token"
                                    if case .failure(let e) = r { why = e.localizedDescription }
                                    return cb(nil, tried + ["Token: " + why])
                                }
                                let names = ["Konto", "Video", "Besucher"].suffix(ids.count)
                                let candidates: [(String?, String)] = zip(ids, names).compactMap {
                                    pair -> (String?, String)? in tokens[pair.0].map { ($0, pair.1) }
                                }
                                self.firstWorking(manifest, videoId: id, candidates, tried: tried, done: cb)
                            }
                        }
                        let finish: ((URL, HLSMaster, String)?, [String]) -> Void = { found, tried in
                            if let f = found { return ok(f.0, f.1, f.2) }
                            fail("Stream abgelehnt – " + tried.joined(separator: "; "))
                        }
                        if streamTokenFirst {
                            // after a 403 while playing: tokens first, without as the last try
                            withTokens([]) { found, tried in
                                if let f = found { return ok(f.0, f.1, f.2) }
                                self.firstWorking(manifest, videoId: id, [(nil, "ohne")], tried: tried, done: finish)
                            }
                        } else {
                            // first without stream token (usually enough)
                            self.firstWorking(manifest, videoId: id, [(nil, "ohne")], tried: []) { found, tried in
                                if let f = found { return ok(f.0, f.1, f.2) }
                                mark("Prüfung ohne")
                                withTokens(tried, finish)
                            }
                        }
                    }
                }
            }
        }
        // without token: send at once (HLS needs no signature timestamp); with token: as before with sts
        if playerToken == nil { return send(nil) }
        Decipher.shared.prepare { cfg in
            DispatchQueue.main.async {
                if case .success(let c) = cfg { send(c.sts) } else { send(nil) }
            }
        }
    }

    /// `/n/<value>/` in the manifest path must be the solved value (like on the stream URLs).
    /// Waits for the TV player script first (up to 0.2.3 a solve before it had loaded failed silently).
    private func fixN(_ url: String, done: @escaping (String, String) -> Void) {
        guard let n = Decipher.first(#"/n/([^/]+)/"#, url) else { return done(url, "kein n") }
        Decipher.shared.prepare { cfg in
            if case .failure(let e) = cfg { return done(url, "n ungelöst (" + e.localizedDescription + ")") }
            Decipher.shared.solve(n: [n], sig: []) { r in
                if case .success(let s) = r, let real = s.n[n] {
                    done(url.replacingOccurrences(of: "/n/\(n)/", with: "/n/\(real)/"), "n gelöst")
                } else {
                    var why = "?"
                    if case .failure(let e) = r { why = e.localizedDescription }
                    done(url, "n ungelöst (" + why + ")")
                }
            }
        }
    }

    /// The stream token goes into the manifest path before `/file/index.m3u8` or `/playlist/index.m3u8` (as yt-dlp).
    static func manifestWithPot(_ manifest: String, _ pot: String) -> String {
        guard var c = URLComponents(string: manifest) else { return manifest }
        var path = c.percentEncodedPath
        var suffix = ""
        for s in ["/file/index.m3u8", "/playlist/index.m3u8"] where path.hasSuffix(s) {
            suffix = s
            path = String(path.dropLast(s.count))
        }
        while path.hasSuffix("/") { path.removeLast() }
        c.percentEncodedPath = path + "/pot/" + pot + suffix
        return c.string ?? manifest
    }

    /// Tries the stream tokens in order. A token counts when the master loads and, at the same time, the start
    /// variant, the variant of the remembered quality and the default audio list (each: list + first KB of the
    /// first segment) answer. Up to 0.2.3 only the start variant was checked → 403 later with other levels/audio.
    private func firstWorking(_ manifest: String, videoId: String, _ tokens: [(String?, String)], tried: [String],
                              done: @escaping ((URL, HLSMaster, String)?, [String]) -> Void) {
        guard let first = tokens.first else { return done(nil, tried) }
        let (pot, name) = first
        let next: (String) -> Void = { why in
            self.firstWorking(manifest, videoId: videoId, Array(tokens.dropFirst()), tried: tried + [name + ": " + why], done: done)
        }
        guard let url = URL(string: pot.map { InnerTube.manifestWithPot(manifest, $0) } ?? manifest) else {
            return next("Adresse")
        }
        var req = URLRequest(url: url)
        req.setValue(InnerTube.safariUA, forHTTPHeaderField: "User-Agent")
        session.dataTask(with: req) { data, response, _ in
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard code == 200, let text = data.flatMap({ String(data: $0, encoding: .utf8) }),
                  let master = HLSMaster(text: text, videoId: videoId),
                  !master.ordered.isEmpty else {
                return next("Liste HTTP \(code)")
            }
            // check switched off (Einstellungen): start at once without the qualities refused before; the check
            // runs in the background meanwhile and takes refused qualities out of the running video
            if !Settings.poCheck {
                let known = InnerTube.refusedLabels(videoId)
                if !known.isEmpty {
                    master.dropVariants(uris: Set(master.variants.filter { known.contains($0.label) }.map { $0.uri }))
                }
                done((url, master, name + ", ungeprüft"), tried)
                self.checkVariants(master, url: url) { refused, _, _ in
                    guard !refused.isEmpty else { return }
                    let labels = Set(master.variants.filter { refused.contains($0.uri) }.map { $0.label })
                    master.dropVariants(uris: refused)
                    DispatchQueue.main.async {
                        InnerTube.rememberRefused(videoId, labels)
                        NotificationCenter.default.post(name: .poVariantsDropped, object: videoId)
                    }
                }
                return
            }
            self.checkVariants(master, url: url) { refused, soundRefused, problems in
                let videoCount = Set(master.variants.map { $0.uri }).count
                if soundRefused || refused.count >= videoCount {
                    return next(problems.joined(separator: ", "))
                }
                if refused.isEmpty { return done((url, master, name), tried) }
                // play with the qualities that work
                let labels = Set(master.variants.filter { refused.contains($0.uri) }.map { $0.label })
                DispatchQueue.main.async { InnerTube.rememberRefused(videoId, labels) }
                master.dropVariants(uris: refused)
                done((url, master, name + " (abgelehnt: " + problems.joined(separator: ", ") + ")"), tried)
            }
        }.resume()
    }

    /// Qualities YouTube refused for a video (③), kept for the app's run
    private static var refused: [String: Set<String>] = [:]
    private static let refusedLock = NSLock()
    static func refusedLabels(_ id: String) -> Set<String> {
        refusedLock.lock(); defer { refusedLock.unlock() }
        return refused[id] ?? []
    }
    static func rememberRefused(_ id: String, _ labels: Set<String>) {
        refusedLock.lock(); defer { refusedLock.unlock() }
        refused[id, default: []].formUnion(labels)
    }

    /// Checks every quality (YouTube sometimes refuses single ones, e.g. only 144p) and the sound in parallel.
    /// `done(refused variant URIs, sound refused, problems)` on a background queue.
    private func checkVariants(_ master: HLSMaster, url: URL, done: @escaping (Set<String>, Bool, [String]) -> Void) {
            guard let start = master.ordered.first else { return done([], false, []) }
            var targets: [(String, String)] = []
            var seen = Set<String>()
            for v in [start] + master.variants where !seen.contains(v.uri) {
                seen.insert(v.uri)
                targets.append((v.label, v.uri))
            }
            let videoCount = targets.count
            let audios = master.header.filter { $0.hasPrefix("#EXT-X-MEDIA:") && HLSMaster.attribute($0, "TYPE") == "AUDIO" }
            if let a = audios.first(where: { HLSMaster.attribute($0, "DEFAULT") == "YES" }) ?? audios.first,
               let u = HLSMaster.attribute(a, "URI") {
                targets.append(("Ton", u))
            }
            let group = DispatchGroup()
            let lock = NSLock()
            var problems: [String] = []
            var refused = Set<String>()
            var soundRefused = false
            for (i, (what, uri)) in targets.enumerated() {
                guard let u = URL(string: uri, relativeTo: url) else { continue }
                group.enter()
                self.checkMediaList(u) { problem in
                    if let p = problem {
                        lock.lock()
                        problems.append(what + " " + p)
                        if i < videoCount { refused.insert(uri) } else { soundRefused = true }
                        lock.unlock()
                    }
                    group.leave()
                }
            }
            group.notify(queue: .global()) {
                done(refused, soundRefused, problems)
            }
    }

    /// Media playlist + the first KB of its first segment; nil = fine, otherwise what failed ("Stück HTTP 403").
    private func checkMediaList(_ u: URL, done: @escaping (String?) -> Void) {
        session.dataTask(with: u) { data, response, _ in
            let c2 = (response as? HTTPURLResponse)?.statusCode ?? 0
            let text = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
            let seg = text.components(separatedBy: .newlines).first { !$0.isEmpty && !$0.hasPrefix("#") }
            guard c2 == 200, let s = seg, let su = URL(string: s, relativeTo: u) else {
                return done("Liste HTTP \(c2)")
            }
            var sr = URLRequest(url: su)
            sr.setValue("AppleCoreMedia/1.0.0.16H71 (iPhone; U; CPU OS 12_5 like Mac OS X; de_de)",
                        forHTTPHeaderField: "User-Agent")
            // only the beginning: whether YouTube answers is enough
            sr.setValue("bytes=0-1023", forHTTPHeaderField: "Range")
            self.session.dataTask(with: sr) { _, response, _ in
                let c3 = (response as? HTTPURLResponse)?.statusCode ?? 0
                done(c3 == 200 || c3 == 206 ? nil : "Stück HTTP \(c3)")
            }.resume()
        }.resume()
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
                self.finishDash(d, client: "SERVER", name: "④ Eigener Server (\(host))") { r in
                    // the Pi passes every byte through (about 7–8 Mbit/s): start at 720p at most, AVPlayer goes up
                    if case .success(let d) = r { d.master?.preferStart(maxHeight: 720) }
                    done(r)
                }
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
            // Invidious writes "avc1.4D401F", YouTube itself "avc1.4d401f": iOS 12 may drop the video track
            // with the upper-case form (sound but no picture), so use YouTube's spelling
            let codecs = (HLSMaster.attribute(type, "codecs") ?? "").lowercased()
            d.dash.append(DashFormat(url: url, itag: itag, codecs: codecs, isAudio: isAudio, width: w, height: h,
                                     bitrate: bitrate, label: HLSMaster.label(height: min(w, h), fps: fps),
                                     initEnd: ini.1, indexStart: idx.0, indexEnd: idx.1))
        }
        if let best = AudioTracks.pick(d.dash.filter { $0.isAudio && $0.codecs.hasPrefix("mp4a") }, videoId: d.video.videoId).first {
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

    /// Fresh URLs (itag → URL) for the proxy, for the clients of ② and ④.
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
