import Foundation
import JavaScriptCore
#if canImport(UIKit)
import UIKit
#endif

/// Weg ②: TV client (TVHTML5) without PO token. Its stream URLs are protected by a signature (`s`) and a
/// throttling parameter (`n`) that only YouTube's player JavaScript can compute. We load that player script
/// and let the solver from yt-dlp/ejs (public domain, bundled as data asset "solver") run it in JavaScriptCore.
/// The preprocessed player is cached per player version in Caches, so the slow parsing only happens once.
final class Decipher {
    static let shared = Decipher()

    struct TVConfig {
        let version: String
        let visitorData: String
        let playerPath: String
        let sts: Int
        let fetched: Date
    }

    static let tvUA = "Mozilla/5.0 (ChromiumStylePlatform) Cobalt/25.lts.30.1034943-gold (unlike Gecko), Unknown_TV_Unknown_0/Unknown (Unknown, Unknown)"

    /// Source of the solver script (tests replace it)
    static var solverSource: () -> String? = {
        #if canImport(UIKit)
        if let a = NSDataAsset(name: "solver") { return String(data: a.data, encoding: .utf8) }
        #endif
        return nil
    }

    private let queue = DispatchQueue(label: "youto12.decipher")
    private let session: URLSession
    private var config: TVConfig?
    private var context: JSContext?
    private var playerJS: String?
    private var preprocessed: String?
    private var preparedPath: String?
    private var waiting: [(Result<TVConfig, Error>) -> Void] = []
    /// last messages for "Stream-Infos"
    private(set) var log: [String] = []

    private init() {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 25
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.httpShouldSetCookies = false
        c.httpCookieAcceptPolicy = .never
        session = URLSession(configuration: c)
    }

    private func note(_ s: String) {
        log.append(s)
        if log.count > 10 { log.removeFirst(log.count - 10) }
    }

    // MARK: TV page (client version, visitor data, player script)

    /// Loads the TV page data and the player script (cached for 6 h). Calls back on a background queue.
    func prepare(done: @escaping (Result<TVConfig, Error>) -> Void) {
        queue.async {
            if let c = self.config, Date().timeIntervalSince(c.fetched) < 6 * 3600, self.preparedPath == c.playerPath {
                return done(.success(c))
            }
            self.waiting.append(done)
            guard self.waiting.count == 1 else { return }
            self.loadTVPage { r in
                self.queue.async {
                    let list = self.waiting
                    self.waiting = []
                    for f in list { f(r) }
                }
            }
        }
    }

    private func loadTVPage(done: @escaping (Result<TVConfig, Error>) -> Void) {
        guard let url = URL(string: "https://www.youtube.com/tv") else { return }
        var req = URLRequest(url: url)
        req.setValue(Decipher.tvUA, forHTTPHeaderField: "User-Agent")
        req.setValue("de-DE,de;q=0.9", forHTTPHeaderField: "Accept-Language")
        session.dataTask(with: req) { data, _, error in
            guard let data = data, let page = String(data: data, encoding: .utf8) else {
                return done(.failure(Decipher.err("TV-Seite nicht erreichbar: " + (error?.localizedDescription ?? "?"))))
            }
            guard let version = Decipher.first(#"INNERTUBE_CLIENT_VERSION":"([^"]+)""#, page),
                  let path = Decipher.first(#"(/s/player/[A-Za-z0-9_-]+/tv-player-ias\.vflset/[A-Za-z0-9_-]+\.js)"#, page)
                    ?? Decipher.first(#"(/s/player/[A-Za-z0-9_-]+/[A-Za-z0-9_./-]+/base\.js)"#, page) else {
                return done(.failure(Decipher.err("TV-Seite: Version oder Player nicht gefunden.")))
            }
            let visitor = Decipher.first(#"VISITOR_DATA":"([^"]+)""#, page) ?? ""
            self.loadPlayer(path) { r in
                switch r {
                case .failure(let e):
                    done(.failure(e))
                case .success(let sts):
                    let c = TVConfig(version: version, visitorData: visitor, playerPath: path, sts: sts, fetched: Date())
                    self.queue.async { self.config = c }
                    done(.success(c))
                }
            }
        }.resume()
    }

    private func cacheFile(_ path: String) -> URL? {
        let name = path.replacingOccurrences(of: "/", with: "_")
        return FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("player" + name)
    }

    /// Loads the player script (or the cached preprocessed version) and returns the signature timestamp.
    private func loadPlayer(_ path: String, done: @escaping (Result<Int, Error>) -> Void) {
        queue.async {
            if let f = self.cacheFile(path), let text = try? String(contentsOf: f, encoding: .utf8),
               let stsText = text.components(separatedBy: "\n").first?.replacingOccurrences(of: "//sts:", with: ""),
               let sts = Int(stsText) {
                self.preprocessed = text
                self.playerJS = nil
                self.preparedPath = path
                return done(.success(sts))
            }
            guard let url = URL(string: "https://www.youtube.com" + path) else { return }
            var req = URLRequest(url: url)
            req.setValue(Decipher.tvUA, forHTTPHeaderField: "User-Agent")
            self.session.dataTask(with: req) { data, _, error in
                guard let data = data, let js = String(data: data, encoding: .utf8) else {
                    return done(.failure(Decipher.err("Player-Skript nicht ladbar: " + (error?.localizedDescription ?? "?"))))
                }
                guard let s = Decipher.first(#"signatureTimestamp\s*:\s*(\d+)"#, js) ?? Decipher.first(#"\bsts\s*:\s*(\d{5})"#, js),
                      let sts = Int(s) else {
                    return done(.failure(Decipher.err("Signatur-Zeitstempel im Player nicht gefunden.")))
                }
                self.queue.async {
                    self.playerJS = js
                    self.preprocessed = nil
                    self.preparedPath = path
                    self.pendingSts = sts
                    done(.success(sts))
                }
            }.resume()
        }
    }

    private var pendingSts = 0
    /// Player version whose n/sig functions are compiled in the JS context (see `solveCompiled`)
    private var compiledPath: String?

    /// Up to 0.2.3 every solve handed the whole preprocessed player (megabytes) to the solver, which compiled it
    /// again with `Function(...)` – seconds per video on an older iPhone (③ needs it for `/n/` in every manifest).
    /// Now it is compiled once per player version and the functions are kept in the context.
    private static let compiledJS = """
    var __yt12 = null;
    function __yt12load(p) { var r = { n: null, sig: null }; Function("_result", p)(r); __yt12 = r; return !!(r.n || r.sig); }
    function __yt12solve(type, list) {
      var f = __yt12 && __yt12[type];
      if (!f) { throw "Funktion " + type + " fehlt"; }
      var o = {};
      for (var i = 0; i < list.length; i++) { o[list[i]] = f(list[i]); }
      return o;
    }
    """

    /// Compiles the preprocessed player's n/sig functions into the context once per player version.
    private func compileIfNeeded(_ ctx: JSContext) -> Bool {
        guard let pre = preprocessed, let path = preparedPath else { return false }
        if compiledPath == path { return true }
        var jsError: String?
        ctx.exceptionHandler = { _, ex in jsError = ex?.toString() }
        let started = Date()
        ctx.evaluateScript(Decipher.compiledJS)
        let ok = ctx.objectForKeyedSubscript("__yt12load")?.call(withArguments: [pre])
        guard jsError == nil, ok?.toBool() == true else {
            note("Löser übersetzen: " + (jsError ?? "keine Funktionen"))
            return false
        }
        compiledPath = path
        note(String(format: "Löser übersetzt: %.1f s", Date().timeIntervalSince(started)))
        return true
    }

    /// nil = not possible (no preprocessed player yet, or an error): then the solver's normal way is used.
    private func solveCompiled(_ ctx: JSContext, n: [String], sig: [String]) -> (n: [String: String], sig: [String: String])? {
        guard compileIfNeeded(ctx), let solveFn = ctx.objectForKeyedSubscript("__yt12solve") else { return nil }
        var jsError: String?
        ctx.exceptionHandler = { _, ex in jsError = ex?.toString() }
        var out: (n: [String: String], sig: [String: String]) = ([:], [:])
        for (type, list) in [("n", n), ("sig", sig)] where !list.isEmpty {
            let r = solveFn.call(withArguments: [type, list])
            guard jsError == nil, let dict = r?.toDictionary() else {
                note("Löser (\(type)): " + (jsError ?? "keine Antwort"))
                return nil
            }
            for (k, v) in dict {
                guard let key = k as? String, let val = v as? String else { continue }
                if type == "n" { out.n[key] = val } else { out.sig[key] = val }
            }
        }
        return out
    }

    /// Compiles the solver in the background (app start), so the first video over ③/② does not wait for it.
    func warmUp() {
        prepare { r in
            guard case .success = r else { return }
            self.queue.async {
                // first run ever: the solver's own way creates the preprocessed player (result itself is unimportant)
                if self.preprocessed == nil { _ = self.solveNow(n: ["AAAAAAAAAAAAAAA"], sig: []) }
                if let ctx = self.context { _ = self.compileIfNeeded(ctx) }
            }
        }
    }

    // MARK: Solving

    /// Computes the real `n` and signature values. Calls back on a background queue.
    func solve(n: [String], sig: [String], done: @escaping (Result<(n: [String: String], sig: [String: String]), Error>) -> Void) {
        queue.async {
            done(self.solveNow(n: Array(Set(n)), sig: Array(Set(sig))))
        }
    }

    private func solveNow(n: [String], sig: [String]) -> Result<(n: [String: String], sig: [String: String]), Error> {
        if context == nil {
            guard let src = Decipher.solverSource() else { return .failure(Decipher.err("Löser-Skript fehlt in der App.")) }
            guard let ctx = JSContext() else { return .failure(Decipher.err("JavaScriptCore nicht verfügbar.")) }
            var jsError: String?
            ctx.exceptionHandler = { _, ex in jsError = ex?.toString() }
            ctx.evaluateScript(src)
            if let e = jsError { return .failure(Decipher.err("Löser startet nicht: " + e)) }
            context = ctx
        }
        guard let ctx = context, let fn = ctx.objectForKeyedSubscript("jsc"), !fn.isUndefined else {
            return .failure(Decipher.err("Löser-Funktion fehlt."))
        }
        if n.isEmpty && sig.isEmpty { return .success((n: [:], sig: [:])) }
        if let fast = solveCompiled(ctx, n: n, sig: sig) { return .success(fast) }
        var requests: [[String: Any]] = []
        if !n.isEmpty { requests.append(["type": "n", "challenges": n]) }
        if !sig.isEmpty { requests.append(["type": "sig", "challenges": sig]) }
        if requests.isEmpty { return .success((n: [:], sig: [:])) }
        var input: [String: Any] = ["requests": requests]
        if let pre = preprocessed {
            input["type"] = "preprocessed"
            input["preprocessed_player"] = pre
        } else if let js = playerJS {
            input["type"] = "player"
            input["player"] = js
            input["output_preprocessed"] = true
        } else {
            return .failure(Decipher.err("Kein Player-Skript geladen."))
        }
        var jsError: String?
        ctx.exceptionHandler = { _, ex in jsError = ex?.toString() }
        let started = Date()
        let out = fn.call(withArguments: [input])
        if let e = jsError { return .failure(Decipher.err("Löser: " + e)) }
        guard let result = out?.toDictionary() else { return .failure(Decipher.err("Löser: keine Antwort.")) }
        note(String(format: "Löser: %.1f s", Date().timeIntervalSince(started)))
        if let pre = result["preprocessed_player"] as? String, let path = preparedPath {
            preprocessed = pre
            playerJS = nil
            if let f = cacheFile(path) {
                try? ("//sts:\(pendingSts)\n" + pre).write(to: f, atomically: true, encoding: .utf8)
            }
        }
        var outN: [String: String] = [:], outSig: [String: String] = [:]
        let responses = (result["responses"] as? [[String: Any]]) ?? []
        for (i, r) in responses.enumerated() where i < requests.count {
            let type = requests[i]["type"] as? String
            if (r["type"] as? String) == "error" {
                return .failure(Decipher.err("Löser (\(type ?? "?")): " + String(describing: r["error"] ?? "?").prefix(200)))
            }
            let data = (r["data"] as? [String: Any]) ?? [:]
            for (k, v) in data {
                guard let s = v as? String else { continue }
                if type == "n" { outN[k] = s } else { outSig[k] = s }
            }
        }
        return .success((n: outN, sig: outSig))
    }

    // MARK: Player response

    /// Replaces `signatureCipher` with a real `url` and fixes the `n` parameter in every format.
    func decipherFormats(_ j: [String: Any], done: @escaping (Result<[String: Any], Error>) -> Void) {
        guard var sd = j["streamingData"] as? [String: Any] else { return done(.success(j)) }
        var ns: [String] = [], sigs: [String] = []
        let keys = ["formats", "adaptiveFormats"]
        for k in keys {
            for f in (sd[k] as? [[String: Any]]) ?? [] {
                let (u, s, _) = Decipher.split(f)
                if let s = s { sigs.append(s) }
                if let u = u, let n = Decipher.query(u, "n") { ns.append(n) }
            }
        }
        solve(n: ns, sig: sigs) { r in
            switch r {
            case .failure(let e):
                done(.failure(e))
            case .success(let solved):
                for k in keys {
                    guard let list = sd[k] as? [[String: Any]] else { continue }
                    sd[k] = list.compactMap { f -> [String: Any]? in
                        let (u, s, sp) = Decipher.split(f)
                        guard let base = u else { return nil }
                        var url = base
                        if let s = s {
                            guard let real = solved.sig[s] else { return nil }
                            url = Decipher.setQuery(url, sp, real)
                        }
                        if let n = Decipher.query(base, "n"), let real = solved.n[n] {
                            url = Decipher.setQuery(url, "n", real)
                        }
                        var g = f
                        g["url"] = url
                        g["signatureCipher"] = nil
                        return g
                    }
                }
                var out = j
                out["streamingData"] = sd
                done(.success(out))
            }
        }
    }

    /// (url, s, sp) of a format, with signatureCipher taken apart
    private static func split(_ f: [String: Any]) -> (String?, String?, String) {
        if let u = f["url"] as? String { return (u, nil, "sig") }
        guard let c = f["signatureCipher"] as? String ?? f["cipher"] as? String,
              let items = URLComponents(string: "x:/?" + c)?.queryItems else { return (nil, nil, "sig") }
        let get: (String) -> String? = { name in items.first { $0.name == name }?.value }
        return (get("url"), get("s"), get("sp") ?? "signature")
    }

    static func query(_ url: String, _ name: String) -> String? {
        return URLComponents(string: url)?.queryItems?.first { $0.name == name }?.value
    }

    /// Sets a query parameter without touching the encoding of the others.
    static func setQuery(_ url: String, _ name: String, _ value: String) -> String {
        guard var c = URLComponents(string: url) else { return url }
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        let enc = value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
        var items = c.percentEncodedQueryItems ?? []
        if let i = items.firstIndex(where: { $0.name == name }) {
            items[i] = URLQueryItem(name: name, value: enc)
        } else {
            items.append(URLQueryItem(name: name, value: enc))
        }
        c.percentEncodedQueryItems = items
        return c.string ?? url
    }

    static func first(_ pattern: String, _ text: String) -> String? {
        guard let re = try? NSRegularExpression(pattern: pattern),
              let m = re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              m.numberOfRanges > 1, let r = Range(m.range(at: 1), in: text) else { return nil }
        return String(text[r])
    }

    static func err(_ s: String) -> NSError {
        return NSError(domain: "Youto12", code: 1, userInfo: [NSLocalizedDescriptionKey: s])
    }
}
