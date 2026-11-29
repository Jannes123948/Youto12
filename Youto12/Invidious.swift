import Foundation

enum APIError: LocalizedError {
    case message(String)

    var errorDescription: String? {
        switch self {
        case .message(let m): return m
        }
    }
}

/// Client für die Invidious-API (https://docs.invidious.io/api/).
final class Invidious {
    static let shared = Invidious()

    private let session: URLSession

    private init() {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 20
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: c)
    }

    var base: String { return Settings.instance }

    /// Macht relative (`/vi/…`) und protokoll-relative (`//yt3…`) Adressen absolut.
    func absolute(_ s: String?) -> URL? {
        guard let s = s, !s.isEmpty else { return nil }
        if s.hasPrefix("//") { return URL(string: "https:" + s) }
        if s.hasPrefix("/") { return URL(string: base + s) }
        return URL(string: s)
    }

    func get<T: Decodable>(_ path: String, _ query: [(String, String)] = [], as type: T.Type,
                           base customBase: String? = nil,
                           done: @escaping (Result<T, Error>) -> Void) {
        let b = customBase ?? base
        guard var comps = URLComponents(string: b + path) else {
            done(.failure(APIError.message("Ungültige Instanz-Adresse: \(b)")))
            return
        }
        if !query.isEmpty {
            comps.queryItems = query.map { URLQueryItem(name: $0.0, value: $0.1) }
        }
        guard let url = comps.url else {
            done(.failure(APIError.message("Ungültige Adresse.")))
            return
        }
        var req = URLRequest(url: url)
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        session.dataTask(with: req) { data, response, error in
            let result: Result<T, Error>
            if let error = error {
                result = .failure(error)
            } else {
                let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                let body = data ?? Data()
                if code >= 400 {
                    result = .failure(APIError.message(Invidious.errorText(body, code: code)))
                } else {
                    do {
                        result = .success(try JSONDecoder().decode(T.self, from: body))
                    } catch {
                        if let e = Invidious.serverError(body) {
                            result = .failure(APIError.message(e))
                        } else {
                            NSLog("Decode-Fehler \(url): \(error)")
                            result = .failure(APIError.message("Unerwartete Antwort der Instanz. Ist die API dort aktiviert?"))
                        }
                    }
                }
            }
            DispatchQueue.main.async { done(result) }
        }.resume()
    }

    private static func serverError(_ data: Data) -> String? {
        guard let obj = (try? JSONSerialization.jsonObject(with: data, options: [])) as? [String: Any] else { return nil }
        return obj["error"] as? String
    }

    private static func errorText(_ data: Data, code: Int) -> String {
        if let e = serverError(data) { return "\(e) (HTTP \(code))" }
        return "Die Instanz antwortet mit HTTP \(code)."
    }

    // MARK: - Endpunkte

    func trending(type: String?, done: @escaping (Result<[Video], Error>) -> Void) {
        var q = [("region", Settings.region)]
        if let t = type { q.append(("type", t)) }
        get("/api/v1/trending", q, as: VideoList.self) { r in done(r.map { $0.items }) }
    }

    func popular(done: @escaping (Result<[Video], Error>) -> Void) {
        get("/api/v1/popular", as: VideoList.self) { r in done(r.map { $0.items }) }
    }

    func search(_ query: String, page: Int, type: String, done: @escaping (Result<[SearchItem], Error>) -> Void) {
        let q = [("q", query), ("page", String(page)), ("type", type), ("region", Settings.region)]
        get("/api/v1/search", q, as: SearchList.self) { r in done(r.map { $0.items }) }
    }

    private var videoQuery: [(String, String)] {
        var q = [("region", Settings.region)]
        if Settings.proxy { q.append(("local", "true")) }
        return q
    }

    func video(_ id: String, done: @escaping (Result<VideoDetails, Error>) -> Void) {
        get("/api/v1/videos/\(id)", videoQuery, as: VideoDetails.self, done: done)
    }

    func channel(_ id: String, done: @escaping (Result<ChannelInfo, Error>) -> Void) {
        get("/api/v1/channels/\(id)", as: ChannelInfo.self, done: done)
    }

    func channelVideos(_ id: String, page: Int, continuation: String?, done: @escaping (Result<VideoPage, Error>) -> Void) {
        var q = [("page", String(page))]
        if let c = continuation { q.append(("continuation", c)) }
        get("/api/v1/channels/\(id)/videos", q, as: VideoPage.self, done: done)
    }

    /// Prüft eine Instanz: Version abfragen und ein Testvideo laden.
    func test(base b: String, done: @escaping (Bool, String) -> Void) {
        get("/api/v1/stats", as: InstanceStats.self, base: b) { r in
            var version = ""
            if case .success(let s) = r { version = s.software?.version ?? "" }
            var q = [("region", Settings.region)]
            if Settings.proxy { q.append(("local", "true")) }
            self.get("/api/v1/videos/jNQXAC9IVRw", q, as: VideoDetails.self, base: b) { r2 in
                switch r2 {
                case .success(let d):
                    let n = d.formatStreams.count
                    if n > 0 {
                        done(true, "Invidious \(version)\nVideos lassen sich laden (\(n) Streams).")
                    } else {
                        done(false, "Die Instanz antwortet, liefert aber keine Streams.")
                    }
                case .failure(let e):
                    done(false, e.localizedDescription)
                }
            }
        }
    }

    /// Öffentliche Instanzen mit aktivierter API von api.invidious.io.
    func publicInstances(done: @escaping (Result<[String], Error>) -> Void) {
        guard let url = URL(string: "https://api.invidious.io/instances.json?sort_by=health") else { return }
        session.dataTask(with: url) { data, _, error in
            var result: Result<[String], Error> = .failure(error ?? APIError.message("Liste konnte nicht geladen werden."))
            if let data = data,
               let list = (try? JSONSerialization.jsonObject(with: data, options: [])) as? [[Any]] {
                var uris: [String] = []
                for entry in list where entry.count >= 2 {
                    guard let info = entry[1] as? [String: Any],
                          (info["api"] as? Bool) == true,
                          (info["type"] as? String) == "https",
                          let uri = info["uri"] as? String else { continue }
                    uris.append(Settings.normalize(uri))
                }
                result = .success(uris)
            }
            DispatchQueue.main.async { done(result) }
        }.resume()
    }
}
