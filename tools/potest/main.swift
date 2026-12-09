// Test for Weg ③ (macOS runner): creates PO tokens with the app's own BotGuard.swift in a WKWebView,
// then asks several clients for the video (WEB with Safari UA → HLS, MWEB → deciphered DASH, IOS) with and
// without the token and loads pieces from the start, after 1:02 and late in the video.
// Build: swiftc tools/potest/main.swift Youto12/BotGuard.swift Youto12/Decipher.swift -o potest
import AppKit
import WebKit

let started = Date()
func log(_ s: String) {
    print(String(format: "[%6.1f] ", Date().timeIntervalSince(started)) + s)
    fflush(stdout)
}

let videoId = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "aqz-KE-bpKQ"
Decipher.solverSource = {
    try? String(contentsOfFile: "Youto12/Assets.xcassets/solver.dataset/solver.js", encoding: .utf8)
}

let safariUA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/15.5 Safari/605.1.15,gzip(gfe)"
let iphoneUA = "Mozilla/5.0 (iPhone; CPU iPhone OS 12_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/12.1.2 Mobile/15E148 Safari/604.1"
let coreMediaUA = "AppleCoreMedia/1.0.0.16H71 (iPhone; U; CPU OS 12_5 like Mac OS X; de_de)"
let iosVersion = "20.10.4"
let iosUA = "com.google.ios.youtube/\(iosVersion) (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)"

let session: URLSession = {
    let c = URLSessionConfiguration.ephemeral
    c.timeoutIntervalForRequest = 25
    c.httpShouldSetCookies = false
    return URLSession(configuration: c)
}()

var results: [String] = []
func result(_ ok: Bool, _ msg: String) {
    let line = (ok ? "ERGEBNIS: OK – " : "ERGEBNIS: FEHLER – ") + msg
    results.append(line)
    log(line)
}

// MARK: sync helpers (the test runs on a background queue, the main run loop serves WebKit)

func wait<T>(_ f: (@escaping (T) -> Void) -> Void) -> T {
    let sem = DispatchSemaphore(value: 0)
    var out: T?
    f { v in out = v; sem.signal() }
    sem.wait()
    return out!
}

func fetch(_ url: URL, ua: String, range: String? = nil, method: String = "GET", body: Data? = nil,
           headers: [String: String] = [:]) -> (Int, Data) {
    var req = URLRequest(url: url)
    req.httpMethod = method
    req.httpBody = body
    req.setValue(ua, forHTTPHeaderField: "User-Agent")
    if let r = range { req.setValue("bytes=" + r, forHTTPHeaderField: "Range") }
    for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
    return wait { done in
        session.dataTask(with: req) { d, r, e in
            let code = (r as? HTTPURLResponse)?.statusCode ?? 0
            if code == 0 { log("  Netzwerkfehler: \(e?.localizedDescription ?? "?")") }
            done((code, d ?? Data()))
        }.resume()
    }
}

func first(_ pattern: String, _ text: String) -> String? { return Decipher.first(pattern, text) }

typealias JSON = [String: Any]

func player(_ client: JSON, ua: String, clientId: String, version: String, visitor: String,
            poToken: String?, sts: Int?, extraHeaders: [String: String] = [:]) -> JSON? {
    var ctx = client
    ctx["visitorData"] = visitor
    ctx["hl"] = "de"
    ctx["gl"] = "DE"
    var body: JSON = ["videoId": videoId, "context": ["client": ctx], "contentCheckOk": true, "racyCheckOk": true]
    if let s = sts {
        body["playbackContext"] = ["contentPlaybackContext": ["signatureTimestamp": s, "html5Preference": "HTML5_PREF_WANTS"]]
    }
    if let p = poToken { body["serviceIntegrityDimensions"] = ["poToken": p] }
    var h = ["Content-Type": "application/json", "X-Youtube-Client-Name": clientId,
             "X-Youtube-Client-Version": version, "X-Goog-Visitor-Id": visitor]
    for (k, v) in extraHeaders { h[k] = v }
    let (code, data) = fetch(URL(string: "https://www.youtube.com/youtubei/v1/player?prettyPrint=false")!, ua: ua,
                             method: "POST", body: try? JSONSerialization.data(withJSONObject: body), headers: h)
    guard let j = (try? JSONSerialization.jsonObject(with: data)) as? JSON else {
        log("  player: HTTP \(code), keine JSON-Antwort")
        return nil
    }
    let ps = j["playabilityStatus"] as? JSON
    let status = ps?["status"] as? String ?? "?"
    let reason = ps?["reason"] as? String ?? ""
    let sd = j["streamingData"] as? JSON ?? [:]
    let all = ((sd["formats"] as? [JSON]) ?? []) + ((sd["adaptiveFormats"] as? [JSON]) ?? [])
    let withURL = all.filter { $0["url"] != nil }.count
    let withCipher = all.filter { $0["signatureCipher"] != nil }.count
    log("  player: HTTP \(code), \(status) \(reason) | Formate: \(withURL) mit URL, \(withCipher) verschlüsselt, "
        + "HLS: \(sd["hlsManifestUrl"] != nil ? "ja" : "nein"), SABR: \(sd["serverAbrStreamingUrl"] != nil ? "ja" : "nein")")
    return status == "OK" ? j : nil
}

/// HLS: master → best avc1 variant → segments at 0 s, ~70 s, ~300 s and the last one
func testHLS(_ name: String, _ master: String) -> Bool {
    guard let mu = URL(string: master) else { return false }
    let (code, data) = fetch(mu, ua: coreMediaUA)
    let text = String(data: data, encoding: .utf8) ?? ""
    log("  \(name): Master HTTP \(code), \(text.count) Zeichen")
    guard code == 200 else { return false }
    let lines = text.components(separatedBy: "\n")
    var best: (Int, String)?
    var labels: [String] = []
    for (i, l) in lines.enumerated() where l.hasPrefix("#EXT-X-STREAM-INF") && l.contains("avc1") && i + 1 < lines.count {
        let h = Int(first(#"RESOLUTION=\d+x(\d+)"#, l) ?? "0") ?? 0
        labels.append("\(h)p")
        if h <= 1080 && h > (best?.0 ?? 0) { best = (h, lines[i + 1]) }
    }
    log("  \(name): avc1-Stufen \(labels.joined(separator: " "))")
    guard let variant = best, let vu = URL(string: variant.1, relativeTo: mu) else { return false }
    let (c2, d2) = fetch(vu, ua: coreMediaUA)
    let pl = String(data: d2, encoding: .utf8) ?? ""
    var segs: [(Double, String)] = []
    var t = 0.0
    var dur = 0.0
    for l in pl.components(separatedBy: "\n") {
        if l.hasPrefix("#EXTINF:") { dur = Double(l.dropFirst(8).components(separatedBy: ",")[0]) ?? 0 }
        else if !l.isEmpty && !l.hasPrefix("#") { segs.append((t, l)); t += dur }
    }
    log("  \(name): \(variant.0)p-Liste HTTP \(c2), \(segs.count) Stücke, \(Int(t)) s, n in Stück-Adressen: \(segs.first?.1.contains("/n/") == true)")
    guard !segs.isEmpty else { return false }
    var ok = true
    for want in [0.0, 70.0, 300.0, t - 1] {
        guard let s = segs.last(where: { $0.0 <= want }), let su = URL(string: s.1, relativeTo: vu) else { continue }
        let (c, d) = fetch(su, ua: coreMediaUA)
        log("  \(name): Stück bei \(Int(s.0)) s → HTTP \(c), \(d.count) Bytes")
        if c != 200 || d.count < 1000 { ok = false }
    }
    return ok
}

/// DASH: an avc1 track, bytes from the start, from ~25 % and ~75 % of the file
func testDash(_ name: String, _ j: JSON, ua: String, pot: String?, headers: [String: String] = [:]) -> Bool {
    let sd = j["streamingData"] as? JSON ?? [:]
    let formats = (sd["adaptiveFormats"] as? [JSON]) ?? []
    let video = formats.filter { ($0["mimeType"] as? String ?? "").contains("avc1") && $0["url"] != nil }
        .sorted { ($0["height"] as? Int ?? 0) > ($1["height"] as? Int ?? 0) }
        .first { ($0["height"] as? Int ?? 0) <= 1080 }
    guard let f = video, var u = f["url"] as? String,
          let len = Int(f["contentLength"] as? String ?? "") else {
        log("  \(name): keine avc1-Spur mit URL")
        return false
    }
    if let p = pot { u = Decipher.setQuery(u, "pot", p) }
    log("  \(name): itag \(f["itag"] ?? "?") \(f["height"] ?? "?")p, \(len / 1_000_000) MB, n=\(Decipher.query(u, "n")?.prefix(8) ?? "-")…")
    var ok = true
    for frac in [0.0, 0.25, 0.75] {
        let a = Int(Double(len) * frac)
        let (c, d) = fetch(URL(string: u)!, ua: ua, range: "\(a)-\(a + 500_000)", headers: headers)
        log("  \(name): Bytes ab \(Int(frac * 100)) % → HTTP \(c), \(d.count) Bytes")
        if c >= 400 || d.count < 1000 { ok = false }
    }
    return ok
}

func run() {
    // 1. web page: client version + visitor data
    let (hc, hd) = fetch(URL(string: "https://www.youtube.com/?hl=de")!, ua: safariUA)
    let home = String(data: hd, encoding: .utf8) ?? ""
    let webVersion = first(#"INNERTUBE_CLIENT_VERSION":"([^"]+)""#, home) ?? "2.20251120.01.00"
    let given = CommandLine.arguments.count > 2 && !CommandLine.arguments[2].isEmpty ? CommandLine.arguments[2] : nil
    guard let visitor = given ?? first(#"VISITOR_DATA":"([^"]+)""#, home) else {
        result(false, "Startseite (HTTP \(hc)): keine Besucher-ID")
        return
    }
    let (_, md) = fetch(URL(string: "https://m.youtube.com/?hl=de")!, ua: iphoneUA)
    let mwebVersion = first(#"INNERTUBE_CLIENT_VERSION":"([^"]+)""#, String(data: md, encoding: .utf8) ?? "") ?? webVersion
    log("WEB \(webVersion), MWEB \(mwebVersion), Besucher \(visitor.prefix(16))…")

    // 2. BotGuard in the WKWebView → tokens for visitor data and video ID
    let t0 = Date()
    let r: Result<[String: String], Error> = wait { done in BotGuard.shared.tokens(for: [visitor, videoId], done: done) }
    var gvs: String?, playerPot: String?
    switch r {
    case .failure(let e):
        result(false, "BotGuard: " + e.localizedDescription)
        log("BotGuard-Log: " + BotGuard.shared.log.joined(separator: " | "))
    case .success(let map):
        gvs = map[visitor]
        playerPot = map[videoId]
        result(gvs != nil && playerPot != nil, String(format: "BotGuard-Token in %.1f s (Längen %d / %d)",
               Date().timeIntervalSince(t0), gvs?.count ?? 0, playerPot?.count ?? 0))
        log("BotGuard-Log: " + BotGuard.shared.log.joined(separator: " | "))
        print("TOKEN-VISITOR: " + visitor)
        print("TOKEN-GVS: " + (gvs ?? ""))
        print("TOKEN-PLAYER: " + (playerPot ?? ""))
        // second call must come from the cache / the running VM quickly
        let t1 = Date()
        let r2: Result<[String: String], Error> = wait { done in BotGuard.shared.tokens(for: [visitor, "dQw4w9WgXcQ"], done: done) }
        if case .success = r2 { log(String(format: "zweites Token: %.1f s", Date().timeIntervalSince(t1))) }
        else { log("zweites Token fehlgeschlagen") }
    }

    // 3. player script (sts + n/sig solver)
    let pr: Result<Decipher.TVConfig, Error> = wait { done in Decipher.shared.prepare(done: done) }
    var sts: Int?
    if case .success(let c) = pr { sts = c.sts; log("Player \(c.playerPath), sts \(c.sts)") }
    else { log("Player-Skript nicht geladen") }

    let webHeaders = ["Origin": "https://www.youtube.com", "Referer": "https://www.youtube.com/"]
    let webSafari: JSON = ["clientName": "WEB", "clientVersion": webVersion]
    let mweb: JSON = ["clientName": "MWEB", "clientVersion": mwebVersion]
    let ios: JSON = ["clientName": "IOS", "clientVersion": iosVersion, "deviceMake": "Apple", "deviceModel": "iPhone16,2",
                     "osName": "iPhone", "osVersion": "18.3.2.22D82"]

    // 4a. WEB with Safari UA → HLS (+ /pot/ in the manifest path)
    for withPot in [true, false] where withPot == false || gvs != nil {
        log("── WEB/Safari (HLS) \(withPot ? "mit" : "ohne") PO-Token")
        guard let j = player(webSafari, ua: safariUA, clientId: "1", version: webVersion, visitor: visitor,
                             poToken: withPot ? playerPot : nil, sts: sts, extraHeaders: webHeaders),
              var m = (j["streamingData"] as? JSON)?["hlsManifestUrl"] as? String else {
            result(false, "WEB/Safari-HLS \(withPot ? "mit" : "ohne") Token: kein HLS")
            continue
        }
        log("  Manifest enthält /n/: \(m.contains("/n/"))")
        if withPot, let p = gvs { m = m.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/pot/" + p }
        result(testHLS("HLS", m), "WEB/Safari-HLS \(withPot ? "mit" : "ohne") Token")
    }

    // 4b. MWEB → deciphered DASH (+ &pot=)
    for withPot in [true, false] where withPot == false || gvs != nil {
        log("── MWEB (DASH, entschlüsselt) \(withPot ? "mit" : "ohne") PO-Token")
        guard let j = player(mweb, ua: iphoneUA, clientId: "2", version: mwebVersion, visitor: visitor,
                             poToken: withPot ? playerPot : nil, sts: sts, extraHeaders: ["Origin": "https://m.youtube.com"]) else {
            result(false, "MWEB \(withPot ? "mit" : "ohne") Token: abgelehnt")
            continue
        }
        let dr: Result<[String: Any], Error> = wait { done in Decipher.shared.decipherFormats(j, done: done) }
        guard case .success(let dj) = dr else { result(false, "MWEB: Entschlüsseln fehlgeschlagen"); continue }
        result(testDash("MWEB", dj, ua: iphoneUA, pot: withPot ? gvs : nil, headers: ["Origin": "https://m.youtube.com"]),
               "MWEB-DASH \(withPot ? "mit" : "ohne") Token")
    }

    // 4c. IOS (+ &pot=) – what the app's Weg ③ did so far
    for withPot in [true, false] where withPot == false || gvs != nil {
        log("── IOS \(withPot ? "mit" : "ohne") PO-Token")
        guard let j = player(ios, ua: iosUA, clientId: "5", version: iosVersion, visitor: visitor,
                             poToken: withPot ? playerPot : nil, sts: nil) else {
            result(false, "IOS \(withPot ? "mit" : "ohne") Token: abgelehnt")
            continue
        }
        if var m = (j["streamingData"] as? JSON)?["hlsManifestUrl"] as? String {
            if withPot, let p = gvs { m = m.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/pot/" + p }
            result(testHLS("iOS-HLS", m), "IOS-HLS \(withPot ? "mit" : "ohne") Token")
        }
        result(testDash("IOS", j, ua: iosUA, pot: withPot ? gvs : nil), "IOS-DASH \(withPot ? "mit" : "ohne") Token")
    }
}

// MARK: app (WKWebView needs the main run loop and a window)

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let win = NSWindow(contentRect: NSRect(x: 100, y: 100, width: 200, height: 200), styleMask: [.titled],
                   backing: .buffered, defer: false)
win.makeKeyAndOrderFront(nil)
BotGuard.attach = { w in
    w.frame = NSRect(x: 0, y: 0, width: 200, height: 200)
    win.contentView?.addSubview(w)
}
DispatchQueue.global().async {
    run()
    log("──────── Zusammenfassung")
    for r in results { print(r) }
    exit(0)
}
Timer.scheduledTimer(withTimeInterval: 600, repeats: false) { _ in
    log("Zeitlimit")
    exit(1)
}
app.run()
