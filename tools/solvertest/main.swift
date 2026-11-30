// Test for Weg ② (macOS runner): loads the TV page and player script, runs the solver in JavaScriptCore,
// requests a TV player response, deciphers it and loads a chunk from late in the video.
// Build: swiftc tools/solvertest/main.swift Youto12/Decipher.swift -o solvertest
import Foundation

let started = Date()
func log(_ s: String) {
    print(String(format: "[%6.1f] ", Date().timeIntervalSince(started)) + s)
    fflush(stdout)
}

let videoId = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "aqz-KE-bpKQ"
Decipher.solverSource = {
    try? String(contentsOfFile: "Youto12/Assets.xcassets/solver.dataset/solver.js", encoding: .utf8)
}

var failed = false
let sem = DispatchSemaphore(value: 0)

func finish(_ ok: Bool, _ msg: String) {
    log((ok ? "ERGEBNIS: OK – " : "ERGEBNIS: FEHLER – ") + msg)
    failed = failed || !ok
    sem.signal()
}

// 1. TV page + player + solver with sample values
Decipher.shared.prepare { r in
    switch r {
    case .failure(let e):
        finish(false, "TV-Seite/Player: " + e.localizedDescription)
    case .success(let cfg):
        log("TV-Version \(cfg.version), Player \(cfg.playerPath), sts \(cfg.sts), visitor \(cfg.visitorData.prefix(12))…")
        let n = "ZdZIqFPQK-Ty8wId"
        let sig = "MMGZJMUucirzS_SnrSPYsc85CJNnTUi6GgR5NKn-znQEICACojE8MHS6S7uYq4TGjQX_D4aPk99hNU6wbTvorvVVMgIARwsSdQfJAA"
        Decipher.shared.solve(n: [n], sig: [sig]) { r in
            switch r {
            case .failure(let e):
                finish(false, "Löser: " + e.localizedDescription)
            case .success(let s):
                let nOut = s.n[n] ?? "–", sigOut = s.sig[sig] ?? "–"
                log("n: \(n) → \(nOut)")
                log("sig: \(sig.prefix(20))… → \(sigOut.prefix(20))… (Länge \(sig.count) → \(sigOut.count))")
                let ok = nOut != "–" && nOut != n && sigOut != "–" && sigOut != sig
                finish(ok, ok ? "Löser liefert n und Signatur" : "Löser liefert keine/unveränderte Werte")
            }
        }
    }
}
sem.wait()

// 2. second call: must use the cached preprocessed player (fast)
let t0 = Date()
Decipher.shared.solve(n: ["abcdefghijklmnop"], sig: []) { r in
    if case .success(let s) = r, s.n["abcdefghijklmnop"] != nil {
        finish(true, String(format: "zweiter Aufruf %.1f s", Date().timeIntervalSince(t0)))
    } else {
        finish(false, "zweiter Aufruf")
    }
}
sem.wait()

// 3. real TV player response → decipher → load bytes from late in the file
Decipher.shared.prepare { r in
    guard case .success(let cfg) = r else { return finish(false, "prepare 2") }
    var ctx: [String: Any] = ["clientName": "TVHTML5", "clientVersion": cfg.version, "hl": "de", "gl": "DE"]
    var req = URLRequest(url: URL(string: "https://www.youtube.com/youtubei/v1/player?prettyPrint=false")!)
    req.httpMethod = "POST"
    req.setValue("application/json", forHTTPHeaderField: "Content-Type")
    req.setValue(Decipher.tvUA, forHTTPHeaderField: "User-Agent")
    req.setValue("7", forHTTPHeaderField: "X-Youtube-Client-Name")
    req.setValue(cfg.version, forHTTPHeaderField: "X-Youtube-Client-Version")
    req.setValue("https://www.youtube.com", forHTTPHeaderField: "Origin")
    req.setValue("https://www.youtube.com/tv", forHTTPHeaderField: "Referer")
    if !cfg.visitorData.isEmpty {
        ctx["visitorData"] = cfg.visitorData
        req.setValue(cfg.visitorData, forHTTPHeaderField: "X-Goog-Visitor-Id")
    }
    let body: [String: Any] = ["videoId": videoId, "context": ["client": ctx], "contentCheckOk": true, "racyCheckOk": true,
                               "playbackContext": ["contentPlaybackContext": ["signatureTimestamp": cfg.sts,
                                                                              "html5Preference": "HTML5_PREF_WANTS"]]]
    req.httpBody = try? JSONSerialization.data(withJSONObject: body)
    URLSession.shared.dataTask(with: req) { data, _, _ in
        guard let data = data, let j = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return finish(false, "TV-Player: keine Antwort")
        }
        let ps = j["playabilityStatus"] as? [String: Any]
        let status = ps?["status"] as? String ?? "?"
        log("TV-Player: \(status) \(ps?["reason"] as? String ?? "")")
        guard status == "OK" else {
            log("ERGEBNIS: HINWEIS – TV-Client von diesem Netz abgelehnt (\(status)); der Löser selbst funktioniert")
            sem.signal()
            return
        }
        let af = (j["streamingData"] as? [String: Any])?["adaptiveFormats"] as? [[String: Any]] ?? []
        log("Formate: \(af.count), mit url: \(af.filter { $0["url"] != nil }.count), mit signatureCipher: \(af.filter { $0["signatureCipher"] != nil }.count)")
        Decipher.shared.decipherFormats(j) { r in
            guard case .success(let out) = r else {
                if case .failure(let e) = r { finish(false, "Entschlüsseln: " + e.localizedDescription) }
                return
            }
            let list = (out["streamingData"] as? [String: Any])?["adaptiveFormats"] as? [[String: Any]] ?? []
            guard let f = list.first(where: { ($0["mimeType"] as? String ?? "").hasPrefix("video/mp4") }),
                  let u = f["url"] as? String, let url = URL(string: u),
                  let len = Int(f["contentLength"] as? String ?? "") else {
                return finish(false, "keine entschlüsselte mp4-Spur")
            }
            var r2 = URLRequest(url: url)
            let start = len * 8 / 10
            r2.setValue("bytes=\(start)-\(start + 200_000)", forHTTPHeaderField: "Range")
            URLSession.shared.dataTask(with: r2) { d, resp, _ in
                let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
                finish(code == 206 && (d?.count ?? 0) > 100_000,
                       "Stück bei 80 % (itag \(f["itag"] ?? "?")): HTTP \(code), \(d?.count ?? 0) Bytes")
            }.resume()
        }
    }.resume()
}
sem.wait()
exit(failed ? 1 : 0)
