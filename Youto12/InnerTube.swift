import Foundation

typealias JSONDict = [String: Any]

enum APIError: LocalizedError {
    case message(String)

    var errorDescription: String? {
        switch self {
        case .message(let m): return m
        }
    }
}

// MARK: - JSON-Helfer (InnerTube-Antworten sind tief verschachtelt und ändern sich oft)

enum J {
    static func text(_ o: Any?) -> String? {
        if let s = o as? String { return s }
        guard let d = o as? JSONDict else { return nil }
        if let s = d["simpleText"] as? String { return s }
        if let s = d["content"] as? String { return s }
        if let runs = d["runs"] as? [JSONDict] {
            let s = runs.compactMap { $0["text"] as? String }.joined()
            return s.isEmpty ? nil : s
        }
        return nil
    }

    static func path(_ o: Any?, _ keys: String...) -> Any? {
        var cur: Any? = o
        for k in keys {
            if let arr = cur as? [Any] {
                guard let i = Int(k), i >= 0, i < arr.count else { return nil }
                cur = arr[i]
            } else if let d = cur as? JSONDict {
                cur = d[k]
            } else {
                return nil
            }
            if cur == nil { return nil }
        }
        return cur
    }

    /// Erster Wert zu einem Schlüssel (Tiefensuche).
    static func first(_ o: Any?, _ key: String) -> Any? {
        if let d = o as? JSONDict {
            if let v = d[key] { return v }
            for v in d.values {
                if let r = first(v, key) { return r }
            }
        } else if let a = o as? [Any] {
            for v in a {
                if let r = first(v, key) { return r }
            }
        }
        return nil
    }

    static func all(_ o: Any?, _ key: String, _ out: inout [Any]) {
        if let d = o as? JSONDict {
            for (k, v) in d {
                if k == key { out.append(v) } else { all(v, key, &out) }
            }
        } else if let a = o as? [Any] {
            for v in a { all(v, key, &out) }
        }
    }

    static func firstString(_ o: Any?, matching test: (String) -> Bool) -> String? {
        if let s = o as? String { return test(s) ? s : nil }
        if let d = o as? JSONDict {
            for v in d.values {
                if let r = firstString(v, matching: test) { return r }
            }
        } else if let a = o as? [Any] {
            for v in a {
                if let r = firstString(v, matching: test) { return r }
            }
        }
        return nil
    }

    static func channelId(in o: Any?) -> String? {
        var out: [Any] = []
        all(o, "browseId", &out)
        return out.compactMap { $0 as? String }.first(where: { $0.hasPrefix("UC") })
    }

    static func lastThumb(_ o: Any?) -> String? {
        guard let list = path(o, "thumbnails") as? [JSONDict] else { return nil }
        return list.last?["url"] as? String
    }

    static func url(_ s: String?) -> URL? {
        guard let s = s, !s.isEmpty else { return nil }
        if s.hasPrefix("//") { return URL(string: "https:" + s) }
        return URL(string: s)
    }
}

// MARK: - Parser für Video-, Shorts- und Kanal-Einträge

enum Parser {
    struct Items {
        var videos: [Video] = []
        var channels: [ChannelInfo] = []
        var continuation: String?
    }

    static func items(_ root: Any?) -> Items {
        var r = Items()
        walk(root, &r)
        return r
    }

    private static func walk(_ o: Any?, _ r: inout Items) {
        if let a = o as? [Any] {
            for v in a { walk(v, &r) }
            return
        }
        guard let d = o as? JSONDict else { return }
        for (k, v) in d {
            switch k {
            case "videoRenderer", "compactVideoRenderer", "gridVideoRenderer", "playlistVideoRenderer":
                if let x = v as? JSONDict, let vid = video(x) { r.videos.append(vid) }
            case "lockupViewModel":
                if let x = v as? JSONDict, let vid = lockup(x) { r.videos.append(vid) }
            case "shortsLockupViewModel":
                if let x = v as? JSONDict, let vid = shortsLockup(x) { r.videos.append(vid) }
            case "reelItemRenderer":
                if let x = v as? JSONDict, let vid = reel(x) { r.videos.append(vid) }
            case "channelRenderer", "gridChannelRenderer":
                if let x = v as? JSONDict, let ch = channel(x) { r.channels.append(ch) }
            case "continuationItemRenderer":
                if r.continuation == nil, let t = J.first(v, "token") as? String { r.continuation = t }
            default:
                walk(v, &r)
            }
        }
    }

    static func seconds(_ s: String) -> Int? {
        let parts = s.split(separator: ":").map { Int($0.trimmingCharacters(in: .whitespaces)) }
        guard !parts.isEmpty, parts.count <= 3, parts.allSatisfy({ $0 != nil }) else { return nil }
        return parts.reduce(0) { $0 * 60 + ($1 ?? 0) }
    }

    private static func isLive(_ o: Any?) -> Bool {
        return J.firstString(o, matching: { $0 == "LIVE" || $0.contains("LIVE_NOW") || $0 == "LIVE-STREAM" }) != nil
    }

    private static func video(_ d: JSONDict) -> Video? {
        guard let id = d["videoId"] as? String else { return nil }
        var v = Video(videoId: id, title: J.text(d["title"]) ?? J.text(d["headline"]) ?? "")
        let owner = d["ownerText"] ?? d["longBylineText"] ?? d["shortBylineText"]
        v.author = J.text(owner)
        v.authorId = J.channelId(in: owner)
        if let l = J.text(d["lengthText"]) { v.lengthSeconds = seconds(l) }
        v.viewText = J.text(d["shortViewCountText"]) ?? J.text(d["viewCountText"])
        v.publishedText = J.text(d["publishedTimeText"])
        if v.lengthSeconds == nil && isLive(d["badges"] ?? d["thumbnailOverlays"]) { v.liveNow = true }
        var urls: [Any] = []
        J.all(d["channelThumbnailSupportedRenderers"] ?? d["channelThumbnail"], "url", &urls)
        v.authorThumb = urls.first as? String
        return v
    }

    private static func lockup(_ d: JSONDict) -> Video? {
        guard (d["contentType"] as? String) == "LOCKUP_CONTENT_TYPE_VIDEO",
              let id = d["contentId"] as? String else { return nil }
        let meta = J.path(d, "metadata", "lockupMetadataViewModel")
        var v = Video(videoId: id, title: J.text(J.path(meta, "title")) ?? "")
        let rows = (J.path(meta, "metadata", "contentMetadataViewModel", "metadataRows") as? [JSONDict]) ?? []
        let texts: [[String]] = rows.map { row in
            let parts = (row["metadataParts"] as? [JSONDict]) ?? []
            return parts.compactMap { J.text($0["text"]) }
        }
        var rest: [String] = []
        if texts.count >= 2 {
            v.author = texts[0].first
            rest = Array(texts.dropFirst().joined())
        } else {
            rest = texts.first ?? []
        }
        for t in rest {
            let lower = t.lowercased()
            if lower.hasPrefix("vor ") || lower.contains("ago") || lower.contains("gestreamt") || lower.contains("premiere") {
                v.publishedText = t
            } else if v.viewText == nil {
                let hasWord = lower.contains("aufruf") || lower.contains("zuschauer") || lower.contains("view") || lower.contains("watching")
                v.viewText = hasWord ? t : t + " Aufrufe"
            }
        }
        v.authorId = J.channelId(in: d["metadata"])
        var avatars: [Any] = []
        J.all(d["metadata"], "avatarViewModel", &avatars)
        var avatarURLs: [Any] = []
        J.all(avatars.first, "url", &avatarURLs)
        v.authorThumb = avatarURLs.first as? String
        var badges: [Any] = []
        J.all(J.path(d, "contentImage"), "thumbnailBadgeViewModel", &badges)
        for b in badges {
            guard let t = J.text((b as? JSONDict)?["text"]) else { continue }
            if let s = seconds(t) { v.lengthSeconds = s } else if t.uppercased().contains("LIVE") { v.liveNow = true }
        }
        return v
    }

    private static func shortsLockup(_ d: JSONDict) -> Video? {
        let endpoint = J.path(d, "onTap", "innertubeCommand", "reelWatchEndpoint")
        guard let id = (J.path(endpoint, "videoId") as? String) ?? (J.first(d, "videoId") as? String) else { return nil }
        var v = Video(videoId: id, title: J.text(J.path(d, "overlayMetadata", "primaryText")) ?? "")
        v.viewText = J.text(J.path(d, "overlayMetadata", "secondaryText"))
        v.isShort = true
        return v
    }

    private static func reel(_ d: JSONDict) -> Video? {
        guard let id = d["videoId"] as? String else { return nil }
        var v = Video(videoId: id, title: J.text(d["headline"]) ?? "")
        v.viewText = J.text(d["viewCountText"])
        v.isShort = true
        return v
    }

    private static func channel(_ d: JSONDict) -> ChannelInfo? {
        guard let id = d["channelId"] as? String else { return nil }
        var c = ChannelInfo(authorId: id, author: J.text(d["title"]) ?? "")
        c.thumbnail = J.lastThumb(d["thumbnail"])
        let candidates = [J.text(d["subscriberCountText"]), J.text(d["videoCountText"])].compactMap { $0 }
        c.subText = candidates.first(where: { $0.contains("Abonnent") || $0.lowercased().contains("subscriber") })
        c.description = J.text(d["descriptionSnippet"])
        return c
    }
}

// MARK: - RSS-Feed eines Kanals (genaue Datumsangaben, erkennt Shorts)

final class RSSParser: NSObject, XMLParserDelegate {
    private var videos: [Video] = []
    private var cur: Video?
    private var text = ""
    private var inAuthor = false
    private static let iso = ISO8601DateFormatter()

    static func parse(_ data: Data) -> [Video] {
        let p = RSSParser()
        let x = XMLParser(data: data)
        x.delegate = p
        x.parse()
        return p.videos
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        text = ""
        switch elementName {
        case "entry":
            cur = Video(videoId: "", title: "")
        case "author":
            inAuthor = true
        case "link":
            if let h = attributeDict["href"], h.contains("/shorts/") { cur?.isShort = true }
        case "media:statistics":
            if let s = attributeDict["views"], let n = Int(s) { cur?.viewText = Fmt.number(n) + " Aufrufe" }
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        text += string
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        guard cur != nil else { return }
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch elementName {
        case "yt:videoId": cur?.videoId = t
        case "yt:channelId": cur?.authorId = t
        case "title": cur?.title = t
        case "name": if inAuthor { cur?.author = t }
        case "author": inAuthor = false
        case "published":
            if let date = RSSParser.iso.date(from: t) { cur?.published = Int(date.timeIntervalSince1970) }
        case "entry":
            if let v = cur, !v.videoId.isEmpty { videos.append(v) }
            cur = nil
        default:
            break
        }
    }
}

// MARK: - Client

/// Spricht die interne YouTube-API (InnerTube) direkt an.
/// Suche, Kanäle, ähnliche Videos: WEB-Client. Streams: iOS-Client (HLS), Fallback ANDROID_VR (MP4).
final class InnerTube {
    static let shared = InnerTube()

    enum SearchKind {
        case videos, shorts, channels, popularWeek

        var params: String {
            switch self {
            case .videos: return "EgIQAQ%3D%3D"
            case .shorts: return "EgIQCQ%3D%3D"
            case .channels: return "EgIQAg%3D%3D"
            case .popularWeek: return "CAMSBAgDEAE="
            }
        }
    }

    enum ChannelTab {
        case videos, shorts

        var params: String {
            switch self {
            case .videos: return "EgZ2aWRlb3PyBgQKAjoA"
            case .shorts: return "EgZzaG9ydHPyBgUKA5oBAA%3D%3D"
            }
        }
    }

    struct Client {
        let context: JSONDict
        let headers: [String: String]
    }

    private static let webVersion = "2.20261206.00.00"
    static var currentWebVersion: String { return webVersion }
    private static let iosVersion = "20.10.4"
    private static let vrVersion = "1.62.27"
    private static let androidVersion = "20.10.38"

    let session: URLSession
    private var rssCache: [String: (Date, [Video])] = [:]

    private init() {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 20
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        // Cookies setzen wir selbst (nur bei Anmeldung), nichts automatisch speichern
        c.httpShouldSetCookies = false
        c.httpCookieAcceptPolicy = .never
        session = URLSession(configuration: c)
    }

    var web: Client {
        return Client(context: ["clientName": "WEB", "clientVersion": InnerTube.webVersion,
                                "hl": "de", "gl": Settings.region],
                      headers: ["User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Safari/605.1.15",
                                "X-Youtube-Client-Name": "1",
                                "X-Youtube-Client-Version": InnerTube.webVersion])
    }

    var ios: Client {
        return Client(context: ["clientName": "IOS", "clientVersion": InnerTube.iosVersion,
                                "deviceMake": "Apple", "deviceModel": "iPhone16,2",
                                "osName": "iPhone", "osVersion": "18.3.2.22D82",
                                "hl": "de", "gl": Settings.region],
                      headers: ["User-Agent": "com.google.ios.youtube/\(InnerTube.iosVersion) (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)",
                                "X-Youtube-Client-Name": "5",
                                "X-Youtube-Client-Version": InnerTube.iosVersion])
    }

    private var androidVR: Client {
        return Client(context: ["clientName": "ANDROID_VR", "clientVersion": InnerTube.vrVersion,
                                "deviceMake": "Oculus", "deviceModel": "Quest 3", "androidSdkVersion": 32,
                                "osName": "Android", "osVersion": "12L",
                                "hl": "de", "gl": Settings.region],
                      headers: ["User-Agent": "com.google.android.apps.youtube.vr.oculus/\(InnerTube.vrVersion) (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip",
                                "X-Youtube-Client-Name": "28",
                                "X-Youtube-Client-Version": InnerTube.vrVersion])
    }

    private var android: Client {
        return Client(context: ["clientName": "ANDROID", "clientVersion": InnerTube.androidVersion,
                                "androidSdkVersion": 34, "osName": "Android", "osVersion": "14",
                                "hl": "de", "gl": Settings.region],
                      headers: ["User-Agent": "com.google.android.youtube/\(InnerTube.androidVersion) (Linux; U; Android 14) gzip",
                                "X-Youtube-Client-Name": "3",
                                "X-Youtube-Client-Version": InnerTube.androidVersion])
    }

    /// Ruft `done` auf einem Hintergrund-Thread auf (Parsen nicht im Main-Thread).
    func post(_ endpoint: String, _ client: Client, _ body: JSONDict,
                      done: @escaping (Result<JSONDict, Error>) -> Void) {
        guard let url = URL(string: "https://www.youtube.com/youtubei/v1/\(endpoint)?prettyPrint=false") else { return }
        var b = body
        b["context"] = ["client": client.context]
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.httpBody = try? JSONSerialization.data(withJSONObject: b, options: [])
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        for (k, v) in client.headers { req.setValue(v, forHTTPHeaderField: k) }
        // signed in: also for the TV client (Weg ②), which YouTube otherwise often stops with its bot check
        let name = client.context["clientName"] as? String
        if name == "WEB" || name == "TVHTML5" {
            for (k, v) in Account.authHeaders() { req.setValue(v, forHTTPHeaderField: k) }
        }
        session.dataTask(with: req) { data, response, error in
            if let error = error {
                done(.failure(error))
                return
            }
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            var obj: JSONDict?
            if let data = data {
                obj = (try? JSONSerialization.jsonObject(with: data, options: [])) as? JSONDict
            }
            if code >= 400 || obj == nil {
                let msg = (J.path(obj, "error", "message") as? String) ?? "YouTube antwortet mit HTTP \(code)."
                done(.failure(APIError.message(msg)))
            } else if let o = obj {
                done(.success(o))
            }
        }.resume()
    }

    // MARK: Suche

    func search(_ query: String, kind: SearchKind, continuation: String?,
                done: @escaping (Result<SearchPage, Error>) -> Void) {
        var body: JSONDict = ["query": query, "params": kind.params]
        if let c = continuation { body = ["continuation": c] }
        post("search", web, body) { r in
            let out = r.map { j -> SearchPage in
                let items = Parser.items(j)
                var videos = items.videos
                if kind == .shorts {
                    videos = videos.map { v in
                        var s = v
                        s.isShort = true
                        return s
                    }
                }
                return SearchPage(videos: videos, channels: items.channels, continuation: items.continuation)
            }
            DispatchQueue.main.async { done(out) }
        }
    }

    // MARK: Kanal

    func channel(_ id: String, tab: ChannelTab, continuation: String?,
                 done: @escaping (Result<(ChannelInfo?, VideoPage), Error>) -> Void) {
        var body: JSONDict = ["browseId": id, "params": tab.params]
        if let c = continuation { body = ["continuation": c] }
        post("browse", web, body) { r in
            let out = r.map { j -> (ChannelInfo?, VideoPage) in
                let items = Parser.items(j)
                var videos = items.videos
                if tab == .shorts {
                    videos = videos.map { v in
                        var s = v
                        s.isShort = true
                        return s
                    }
                }
                return (InnerTube.channelInfo(j, id: id), VideoPage(videos: videos, continuation: items.continuation))
            }
            DispatchQueue.main.async { done(out) }
        }
    }

    private static func channelInfo(_ j: JSONDict, id: String) -> ChannelInfo? {
        guard let meta = J.path(j, "metadata", "channelMetadataRenderer") as? JSONDict else { return nil }
        var c = ChannelInfo(authorId: (meta["externalId"] as? String) ?? id, author: (meta["title"] as? String) ?? "")
        c.thumbnail = J.lastThumb(meta["avatar"])
        c.description = meta["description"] as? String
        c.subText = J.firstString(j["header"], matching: { $0.contains("Abonnent") || $0.lowercased().contains("subscriber") })
        return c
    }

    /// Neueste Videos eines Kanals über den RSS-Feed (10 Minuten zwischengespeichert). Nur im Main-Thread aufrufen.
    func feed(_ channelId: String, done: @escaping (Result<[Video], Error>) -> Void) {
        if let c = rssCache[channelId], Date().timeIntervalSince(c.0) < 600 {
            done(.success(c.1))
            return
        }
        guard let url = URL(string: "https://www.youtube.com/feeds/videos.xml?channel_id=\(channelId)") else { return }
        session.dataTask(with: url) { data, response, error in
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            let result: Result<[Video], Error>
            if let data = data, code < 400 {
                result = .success(RSSParser.parse(data))
            } else {
                result = .failure(error ?? APIError.message("Feed nicht erreichbar (HTTP \(code))."))
            }
            DispatchQueue.main.async {
                if case .success(let v) = result { self.rssCache[channelId] = (Date(), v) }
                done(result)
            }
        }.resume()
    }

    /// Latest videos of many channels (Abos tab, Shorts of the Abos). Up to 0.2.3 all RSS requests ran at once:
    /// with many subscriptions most of them waited for a connection, timed out and those channels were missing.
    /// Now at most 6 at a time, a failed feed is tried again, then the channel page is used instead.
    /// Calls back on the main thread with all videos and the names of channels that could not be loaded.
    func feeds(_ channels: [ChannelRef], done: @escaping ([Video], [String]) -> Void) {
        var pending = channels
        var running = 0
        var all: [Video] = []
        var failed: [String] = []
        func next() {
            while running < 6, !pending.isEmpty {
                let ch = pending.removeFirst()
                running += 1
                feedRobust(ch.authorId, attempt: 0) { r in
                    running -= 1
                    switch r {
                    case .success(let list):
                        for original in list {
                            var v = original
                            if v.author == nil { v.author = ch.author }
                            if v.authorId == nil { v.authorId = ch.authorId }
                            all.append(v)
                        }
                    case .failure:
                        failed.append(ch.author)
                    }
                    if running == 0 && pending.isEmpty { done(all, failed) } else { next() }
                }
            }
        }
        if channels.isEmpty { return done([], []) }
        next()
    }

    private func feedRobust(_ id: String, attempt: Int, done: @escaping (Result<[Video], Error>) -> Void) {
        feed(id) { r in
            if case .success = r { return done(r) }
            if attempt < 1 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { self.feedRobust(id, attempt: attempt + 1, done: done) }
                return
            }
            // RSS refuses this channel: its video page instead (dates estimated from "vor 3 Tagen")
            self.channel(id, tab: .videos, continuation: nil) { r2 in
                DispatchQueue.main.async {
                    switch r2 {
                    case .success(let (_, page)):
                        let now = Int(Date().timeIntervalSince1970)
                        done(.success(page.videos.map { v in
                            var v = v
                            if v.published == nil, let ago = Fmt.secondsAgo(v.publishedText) { v.published = now - ago }
                            return v
                        }))
                    case .failure:
                        done(r)
                    }
                }
            }
        }
    }

    // MARK: Konto

    /// Personalized YouTube home page (logged in only). Contains videos and shorts.
    func home(continuation: String?, done: @escaping (Result<VideoPage, Error>) -> Void) {
        var body: JSONDict = ["browseId": "FEwhat_to_watch"]
        if let c = continuation { body = ["continuation": c] }
        post("browse", web, body) { r in
            let out = r.map { j -> VideoPage in
                let items = Parser.items(j)
                return VideoPage(videos: items.videos, continuation: items.continuation)
            }
            DispatchQueue.main.async { done(out) }
        }
    }

    func accountName(done: @escaping (String?) -> Void) {
        post("account/account_menu", web, [:]) { r in
            var name: String?
            if case .success(let j) = r {
                let header = J.first(j, "activeAccountHeaderRenderer")
                name = J.text(J.path(header, "accountName"))
                if let handle = J.text(J.path(header, "channelHandle")), let n = name { name = "\(n) (\(handle))" }
            }
            DispatchQueue.main.async { done(name) }
        }
    }

    /// Channels subscribed on YouTube (logged in only), all pages.
    func subscribedChannels(done: @escaping (Result<[ChannelInfo], Error>) -> Void) {
        var all: [ChannelInfo] = []
        func page(_ cont: String?, _ n: Int) {
            var body: JSONDict = ["browseId": "FEchannels"]
            if let c = cont { body = ["continuation": c] }
            post("browse", web, body) { r in
                switch r {
                case .success(let j):
                    let items = Parser.items(j)
                    DispatchQueue.main.async {
                        all += items.channels
                        if let c = items.continuation, n < 30, !items.channels.isEmpty {
                            page(c, n + 1)
                        } else {
                            done(.success(all))
                        }
                    }
                case .failure(let e):
                    DispatchQueue.main.async { all.isEmpty ? done(.failure(e)) : done(.success(all)) }
                }
            }
        }
        page(nil, 0)
    }

    // MARK: Kommentare, Untertitel, Likes

    func comments(_ token: String, done: @escaping (Result<([Comment], String?), Error>) -> Void) {
        post("next", web, ["continuation": token]) { r in
            let out = r.map { j -> ([Comment], String?) in
                var payloads: [Any] = []
                J.all(j, "commentEntityPayload", &payloads)
                let list = payloads.compactMap { p -> Comment? in
                    guard let text = J.text(J.path(p, "properties", "content")) else { return nil }
                    return Comment(author: (J.path(p, "author", "displayName") as? String) ?? "",
                                   avatar: J.path(p, "author", "avatarThumbnailUrl") as? String,
                                   text: text,
                                   published: J.path(p, "properties", "publishedTime") as? String,
                                   likes: J.path(p, "toolbar", "likeCountNotliked") as? String,
                                   replies: J.path(p, "toolbar", "replyCount") as? String)
                }
                var params: [Any] = []
                J.all(j, "createCommentParams", &params)
                let found = params.compactMap { $0 as? String }
                if !found.isEmpty {
                    DispatchQueue.main.async {
                        for p in found where !InnerTube.commentParamsSeen.contains(p) { InnerTube.commentParamsSeen.append(p) }
                    }
                }
                var conts: [Any] = []
                J.all(j["onResponseReceivedEndpoints"], "continuationItemRenderer", &conts)
                let next = conts.last.flatMap { J.first($0, "token") as? String }
                return (list, list.isEmpty ? nil : next)
            }
            DispatchQueue.main.async { done(out) }
        }
    }

    func captions(_ track: CaptionTrack, done: @escaping ([Cue]) -> Void) {
        guard let url = URL(string: track.url + "&fmt=json3") else {
            done([])
            return
        }
        session.dataTask(with: url) { data, _, _ in
            var cues: [Cue] = []
            if let data = data,
               let obj = (try? JSONSerialization.jsonObject(with: data, options: [])) as? JSONDict,
               let events = obj["events"] as? [JSONDict] {
                for e in events {
                    guard let segs = e["segs"] as? [JSONDict], let start = e["tStartMs"] as? Double else { continue }
                    let text = segs.compactMap { $0["utf8"] as? String }.joined()
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    if text.isEmpty { continue }
                    let dur = (e["dDurationMs"] as? Double) ?? 3000
                    cues.append(Cue(start: start / 1000, end: (start + dur) / 1000, text: text))
                }
            }
            let sorted = cues.sorted { $0.start < $1.start }
            DispatchQueue.main.async { done(sorted) }
        }.resume()
    }

    /// Like or remove a like (logged in only).
    func like(_ videoId: String, remove: Bool, done: @escaping (Bool) -> Void) {
        post(remove ? "like/removelike" : "like/like", web, ["target": ["videoId": videoId]]) { r in
            var ok = false
            if case .success = r { ok = true }
            DispatchQueue.main.async { done(ok) }
        }
    }

    /// Writes a comment (signed in). Parameters from YouTube's comment answer if there are some for this video,
    /// otherwise built like YouTube.js does (protobuf: 2 = video ID, 5 = {1: 0}, 10 = 7).
    func createComment(_ videoId: String, text: String, done: @escaping (Result<Void, Error>) -> Void) {
        let seen = InnerTube.commentParamsSeen.first { p in
            var s = (p.removingPercentEncoding ?? p).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
            while s.count % 4 != 0 { s += "=" }
            guard let d = Data(base64Encoded: s) else { return false }
            return String(decoding: d, as: UTF8.self).contains(videoId)
        }
        var bytes: [UInt8] = [0x12, UInt8(videoId.utf8.count)] + Array(videoId.utf8)
        bytes += [0x2A, 0x02, 0x08, 0x00, 0x50, 0x07]
        let built = Data(bytes).base64EncodedString()
            .addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        post("comment/create_comment", web, ["commentText": text, "createCommentParams": seen ?? built]) { r in
            var out: Result<Void, Error> = .success(())
            switch r {
            case .failure(let e): out = .failure(e)
            case .success(let j):
                if (J.first(j, "status") as? String) == "STATUS_FAILED" {
                    out = .failure(APIError.message(J.text(J.first(j, "feedbackText")) ?? "YouTube hat den Kommentar abgelehnt."))
                }
            }
            DispatchQueue.main.async { done(out) }
        }
    }

    /// Subscribe to / unsubscribe from a channel on YouTube (signed in), so the YouTube account stays in step
    func subscribe(_ channelId: String, remove: Bool, done: @escaping (Bool) -> Void) {
        post(remove ? "subscription/unsubscribe" : "subscription/subscribe", web, ["channelIds": [channelId]]) { r in
            var ok = false
            if case .success = r { ok = true }
            DispatchQueue.main.async { done(ok) }
        }
    }

    /// Dislike or remove it (logged in only).
    func dislike(_ videoId: String, remove: Bool, done: @escaping (Bool) -> Void) {
        post(remove ? "like/removelike" : "like/dislike", web, ["target": ["videoId": videoId]]) { r in
            var ok = false
            if case .success = r { ok = true }
            DispatchQueue.main.async { done(ok) }
        }
    }

    // MARK: Suchvorschläge

    /// YouTube's search suggestions while typing (like in the app). Calls back on the main thread, [] on errors.
    func suggestions(_ q: String, done: @escaping ([String]) -> Void) {
        var c = URLComponents(string: "https://suggestqueries-clients6.youtube.com/complete/search")
        c?.queryItems = [URLQueryItem(name: "client", value: "youtube"), URLQueryItem(name: "ds", value: "yt"),
                         URLQueryItem(name: "hl", value: "de"), URLQueryItem(name: "gl", value: Settings.region),
                         URLQueryItem(name: "ie", value: "utf-8"), URLQueryItem(name: "oe", value: "utf-8"),
                         URLQueryItem(name: "q", value: q)]
        guard let url = c?.url else { return done([]) }
        session.dataTask(with: url) { data, _, _ in
            // window.google.ac.h(["q",[["vorschlag",0,[512]], …],{…}])
            var out: [String] = []
            if let data = data, let text = String(data: data, encoding: .utf8),
               let a = text.firstIndex(of: "("), let b = text.lastIndex(of: ")"), a < b,
               let json = String(text[text.index(after: a)..<b]).data(using: .utf8),
               let arr = (try? JSONSerialization.jsonObject(with: json, options: [])) as? [Any],
               arr.count > 1, let list = arr[1] as? [Any] {
                out = list.compactMap { ($0 as? [Any])?.first as? String }
            }
            DispatchQueue.main.async { done(out) }
        }.resume()
    }

    // MARK: Startseite

    /// Popular videos of the week for a search term (YouTube no longer has a trends page).
    func popular(_ query: String, continuation: String?, done: @escaping (Result<VideoPage, Error>) -> Void) {
        search(query, kind: .popularWeek, continuation: continuation) { r in
            done(r.map { VideoPage(videos: $0.videos.filter { $0.isShort != true }, continuation: $0.continuation) })
        }
    }

    /// „Für dich“: ähnliche Videos zu den zuletzt angesehenen Videos (ohne Konto).
    func forYou(done: @escaping (Result<[Video], Error>) -> Void) {
        let history = Store.shared.history
        // the newest one plus 3 random ones of the last 15 (always the same 4 gave the same list every start)
        let recent = history.filter { $0.video.isShort != true }.prefix(15).map { $0.video.videoId }
        let seeds = Array(recent.prefix(1) + recent.dropFirst().shuffled().prefix(3))
        if seeds.isEmpty {
            popular(["Musik", "Gaming", "Comedy", "Sport", "Wissenschaft"].randomElement() ?? "Musik",
                    continuation: nil) { r in done(r.map { $0.videos }) }
            return
        }
        let watched = Set(history.map { $0.video.videoId })
        let group = DispatchGroup()
        var lists = [[Video]](repeating: [], count: seeds.count)
        var lastError: Error?
        for (i, id) in seeds.enumerated() {
            group.enter()
            next(id) { r in
                switch r {
                case .success(let n): lists[i] = n.related
                case .failure(let e): lastError = e
                }
                group.leave()
            }
        }
        group.notify(queue: .main) {
            var out: [Video] = []
            var seen = Set<String>()
            let longest = lists.map { $0.count }.max() ?? 0
            for row in 0..<longest {
                for list in lists where row < list.count {
                    let v = list[row]
                    if v.isShort == true || watched.contains(v.videoId) || seen.contains(v.videoId) { continue }
                    seen.insert(v.videoId)
                    out.append(v)
                }
            }
            if out.isEmpty, let e = lastError { done(.failure(e)) } else { done(.success(out)) }
        }
    }

    // MARK: Video

    struct NextInfo {
        var related: [Video] = []
        var ownerThumb: String?
        var subText: String?
        var dateText: String?
        var likeText: String?
        var likeTextLiked: String?
        var likeStatus: String?
        var commentCount: String?
        var handle: String?
        var commentsToken: String?
    }

    /// createCommentParams seen in comment answers (signed in); contain the video ID
    static var commentParamsSeen: [String] = []

    func next(_ id: String, done: @escaping (Result<NextInfo, Error>) -> Void) {
        post("next", web, ["videoId": id]) { r in
            let out = r.map { j -> NextInfo in
                var n = NextInfo()
                let primary = J.first(j, "videoPrimaryInfoRenderer")
                n.dateText = J.text(J.path(primary, "dateText"))
                let owner = J.first(j, "videoOwnerRenderer")
                n.ownerThumb = J.lastThumb(J.path(owner, "thumbnail"))
                n.subText = J.text(J.path(owner, "subscriberCountText"))
                let secondary = J.first(j, "secondaryResults") ?? j
                n.related = Parser.items(secondary).videos.filter { $0.videoId != id }
                var likes: [Any] = []
                J.all(j, "likeButtonViewModel", &likes)
                n.likeText = (J.first(J.first(likes.first, "defaultButtonViewModel"), "title") as? String)
                    ?? (J.first(likes.first, "title") as? String)
                n.likeTextLiked = J.first(J.first(likes.first, "toggledButtonViewModel"), "title") as? String
                n.likeStatus = J.first(likes.first, "likeStatus") as? String
                if let base = J.first(owner, "canonicalBaseUrl") as? String, base.hasPrefix("/@") {
                    n.handle = String(base.dropFirst())
                }
                var headers: [Any] = []
                J.all(j, "engagementPanelTitleHeaderRenderer", &headers)
                for h in headers {
                    let title = J.text(J.path(h, "title")) ?? ""
                    if title == "Kommentare" || title == "Comments", let c = J.text(J.path(h, "contextualInfo")) {
                        n.commentCount = c
                    }
                }
                var sections: [Any] = []
                J.all(j, "itemSectionRenderer", &sections)
                for sec in sections {
                    if ((sec as? JSONDict)?["sectionIdentifier"] as? String) == "comment-item-section",
                       let t = J.first(sec, "token") as? String {
                        n.commentsToken = t
                    }
                }
                return n
            }
            DispatchQueue.main.async { done(out) }
        }
    }

    /// Streams + Basisdaten.
    /// Reihenfolge (automatisch): Android-VR (DASH → eigenes HLS, braucht **kein** PO-Token) → iOS-Client
    /// (YouTube-HLS, dann eigenes HLS aus DASH). Die iOS-Streams brauchen eigentlich ein PO-Token; ohne bricht
    /// YouTube je nach Gerät/IP nach ~1 Minute ab (Bild schwarz, Ton läuft kurz weiter = Fehler bei 1:02).
    /// Android-VR lehnt Shorts und manche Videos ab („kein Bot“) – dann bleibt nur der iOS-Client.
    /// `forShorts`: the Shorts player has no web player, so ① falls back to the automatic path there.
    /// `online`: also for a downloaded video, fetch the streams (they are added to its quality list)
    func player(_ id: String, forShorts: Bool = false, online: Bool = false,
                done: @escaping (Result<VideoDetails, Error>) -> Void) {
        // downloaded: play the file at once (also without internet); online qualities come afterwards
        if !online, let item = Downloads.shared.item(id) {
            var d = VideoDetails(video: item.video)
            d.offlineURL = Downloads.shared.fileURL(item)
            d.offlineLabel = item.label
            d.sourceName = "Heruntergeladen (\(item.label), offline)"
            if let i = item.info {
                d.description = i.description ?? ""
                d.likeText = i.likeText
                d.subText = i.subText
                d.dateText = i.dateText
                d.authorThumb = i.authorThumb
            }
            return DispatchQueue.main.async { done(.success(d)) }
        }
        let body: JSONDict = ["videoId": id, "contentCheckOk": true, "racyCheckOk": true]
        var source = Settings.effectiveSource(for: id)
        if forShorts && (source == .web || (Settings.streamSource == .auto && (source == .vr || source == .potoken))) {
            source = .own
        }
        let finish: (Result<VideoDetails, Error>) -> Void = { r in DispatchQueue.main.async { done(r) } }
        switch source {
        case .web: return webPlayerInfo(id, body, done: finish)
        case .tv: return tvPlayer(id, done: finish)
        case .potoken: return poTokenPlayer(id, done: finish)
        case .server: return serverPlayer(id, done: finish)
        default: break
        }
        if source == .hls || source == .dash {
            iosPlayer(id, body, source: source, vr: nil, vrReason: nil, done: finish)
            return
        }
        post("player", androidVR, body) { r in
            var vr: VideoDetails?
            var reason: String?
            switch r {
            case .success(let j):
                reason = InnerTube.unplayableReason(j)
                if reason == nil { vr = InnerTube.parsePlayer(j, id: id) }
            case .failure(let e):
                reason = e.localizedDescription
            }
            if var d = vr {
                if source == .mp4 {
                    d.dash = []
                    d.hlsURL = nil
                    if d.muxedURL != nil {
                        d.sourceName = "MP4 360p (Android-VR-Client)"
                        finish(.success(d))
                        return
                    }
                } else if !d.dash.isEmpty {
                    DashHLS.build(d.dash, session: self.session, videoId: id, client: "ANDROID_VR") { master in
                        if let m = master {
                            d.master = m
                            d.sourceName = "Eigenes HLS (Android-VR-Client, ohne PO-Token)"
                            finish(.success(d))
                        } else if source == .vr {
                            finish(.failure(APIError.message("Android-VR: Spuren konnten nicht gelesen werden.")))
                        } else {
                            self.iosPlayer(id, body, source: .auto, vr: d, vrReason: nil, done: finish)
                        }
                    }
                    return
                }
            }
            if source == .vr || source == .mp4 {
                finish(.failure(APIError.message("Android-VR: " + (reason ?? "keine Streams."))))
                return
            }
            self.iosPlayer(id, body, source: .auto, vr: vr, vrReason: reason, done: finish)
        }
    }

    /// Further attempts when a stream does not start (Shorts: Android-VR refuses them, iOS streams may be blocked).
    /// Step 1: Android client, own HLS from DASH. Step 2: Android client, MP4 360p (itag 18). Beyond that: failure.
    func playerAlternative(_ id: String, step: Int, done: @escaping (Result<VideoDetails, Error>) -> Void) {
        let finish: (Result<VideoDetails, Error>) -> Void = { r in DispatchQueue.main.async { done(r) } }
        guard step == 1 || step == 2 else {
            finish(.failure(APIError.message("Keine weitere Stream-Quelle.")))
            return
        }
        let body: JSONDict = ["videoId": id, "contentCheckOk": true, "racyCheckOk": true]
        post("player", android, body) { r in
            var reason = "keine Streams."
            switch r {
            case .success(let j):
                if let why = InnerTube.unplayableReason(j) {
                    reason = why
                } else if var d = InnerTube.parsePlayer(j, id: id) {
                    d.hlsURL = nil
                    if step == 2 {
                        d.dash = []
                        if d.muxedURL != nil {
                            d.sourceName = "MP4 360p (Android-Client)"
                            finish(.success(d))
                            return
                        }
                    } else if !d.dash.isEmpty {
                        DashHLS.build(d.dash, session: self.session, videoId: id, client: "ANDROID") { master in
                            if let m = master {
                                d.master = m
                                d.sourceName = "Eigenes HLS (Android-Client)"
                                finish(.success(d))
                            } else {
                                finish(.failure(APIError.message("Android: Spuren konnten nicht gelesen werden.")))
                            }
                        }
                        return
                    }
                }
            case .failure(let e):
                reason = e.localizedDescription
            }
            finish(.failure(APIError.message("Android: " + reason)))
        }
    }

    /// Streams for a download (main thread): separate tracks (DASH) whose files can be loaded completely
    /// without PO token – Android-VR, else the own server (Pi), else Android's single MP4 (360p).
    /// Result: details + client name (for fresh URLs when YouTube refuses a part).
    /// `short`: Shorts also try the Android client's tracks (Android-VR refuses Shorts; Android's streams stop
    /// after about a minute, so only for short ones).
    func downloadSource(_ id: String, short: Bool = false, length: Int? = nil, skipPo: Bool = false,
                        done: @escaping (Result<(VideoDetails, String), Error>) -> Void) {
        let main: (Result<(VideoDetails, String), Error>) -> Void = { r in DispatchQueue.main.async { done(r) } }
        let body: JSONDict = ["videoId": id, "contentCheckOk": true, "racyCheckOk": true]
        /// a source: on success it calls `main` itself, otherwise `next` with the reason
        typealias Step = (_ next: @escaping (String) -> Void) -> Void
        let vr: Step = { next in
            self.post("player", self.androidVR, body) { r in
                switch r {
                case .success(let j):
                    if let why = InnerTube.unplayableReason(j) { return next("Android-VR: " + why) }
                    guard let d = InnerTube.parsePlayer(j, id: id), !d.dash.isEmpty else { return next("Android-VR: keine Spuren") }
                    main(.success((d, "ANDROID_VR")))
                case .failure(let e):
                    next("Android-VR: " + e.localizedDescription)
                }
            }
        }
        let server: Step = { next in
            guard !(Settings.serverURL ?? "").isEmpty else { return next("④: kein Server eingetragen") }
            self.serverPlayer(id) { r in
                switch r {
                case .success(let d) where !d.dash.isEmpty: main(.success((d, "SERVER")))
                case .success: next("④: keine Spuren")
                case .failure(let e): next(e.localizedDescription)
                }
            }
        }
        // ③: YouTube's HLS (signed in) → AVAssetDownloadTask; Android-VR refuses many music videos
        let po: Step = { next in
            if skipPo { return next("③: beim Laden abgelehnt") }
            guard Account.isLoggedIn else { return next("③: nicht angemeldet") }
            self.poTokenPlayer(id) { r in
                switch r {
                case .success(let d) where d.master != nil && d.master?.media.isEmpty == true:
                    main(.success((d, Downloads.hlsClient)))
                case .success:
                    next("③: kein HLS")
                case .failure(let e):
                    next(InnerTube.shortReason(e.localizedDescription))
                }
            }
        }
        // Android's streams stop after about one minute without PO token (tested 12/2026):
        // only short videos load completely
        let mp4: Step = { next in
            self.playerAlternative(id, step: 2) { r in
                switch r {
                case .success(let d): main(.success((d, "ANDROID")))
                case .failure(let e): next("Android: " + e.localizedDescription)
                }
            }
        }
        // Android client's own tracks (Shorts up to about a minute load completely)
        let android: Step = { next in
            self.post("player", self.android, body) { r in
                switch r {
                case .success(let j):
                    if let why = InnerTube.unplayableReason(j) { return next("Android: " + why) }
                    guard var d = InnerTube.parsePlayer(j, id: id), !d.dash.isEmpty else { return next("Android: keine Spuren") }
                    d.hlsURL = nil
                    d.muxedURL = nil
                    main(.success((d, "ANDROID")))
                case .failure(let e):
                    next("Android: " + e.localizedDescription)
                }
            }
        }
        // the chosen source first, then the others (user 12/2026: "③" chosen → every download failed).
        // Automatic = ③ first (user: works best for videos and Shorts), then Android-VR, Pi, Android.
        let pi: [Step] = ServerCheck.reachable ? [server] : []
        let shortAndroid: [Step] = short && (length ?? 0) <= 55 ? [android] : []
        let rest: [Step] = short ? shortAndroid + pi + [vr, mp4] : [vr] + pi + [mp4]
        let steps: [Step]
        switch Settings.downloadSource {
        case .auto, .potoken: steps = [po] + rest
        case .vr: steps = [vr] + shortAndroid + pi + [po, mp4]
        case .server: steps = [server] + shortAndroid + [po, vr, mp4]
        }
        func run(_ rest: ArraySlice<Step>, _ reasons: [String]) {
            guard let step = rest.first else {
                return main(.failure(APIError.message(reasons.map { "• " + $0 }.joined(separator: "\n"))))
            }
            step { why in run(rest.dropFirst(), reasons + [why]) }
        }
        run(steps[...], [])
    }

    /// ③'s long check report ("ohne: 360p Stück HTTP 403, 480p …; Konto: …") in one line
    static func shortReason(_ text: String) -> String {
        guard text.count > 160 else { return text }
        let codes = ["403", "404", "410", "429", "500"].filter { text.contains("HTTP " + $0) }
        let head = text.components(separatedBy: " – ").first ?? String(text.prefix(60))
        return head + (codes.isEmpty ? "" : " (alle Stufen HTTP " + codes.joined(separator: "/") + ", mit und ohne Token)")
    }

    /// Fresh stream URLs (itag → URL) of one client, for the local proxy when YouTube refuses a segment.
    func streamURLs(_ id: String, client: String, done: @escaping ([String: URL]) -> Void) {
        if altStreamURLs(id, client: client, done: done) { return }
        let c: Client
        switch client {
        case "ANDROID_VR": c = androidVR
        case "ANDROID": c = android
        default: c = ios
        }
        let body: JSONDict = ["videoId": id, "contentCheckOk": true, "racyCheckOk": true]
        post("player", c, body) { r in
            var out: [String: URL] = [:]
            if case .success(let j) = r, InnerTube.unplayableReason(j) == nil, let d = InnerTube.parsePlayer(j, id: id) {
                for f in d.dash { out[f.trackKey] = f.url }
            }
            done(out)
        }
    }

    /// iOS-Client: YouTube-HLS, sonst eigenes HLS aus den DASH-Spuren.
    private func iosPlayer(_ id: String, _ body: JSONDict, source: StreamSource, vr: VideoDetails?, vrReason: String?,
                           done: @escaping (Result<VideoDetails, Error>) -> Void) {
        post("player", ios, body) { r in
            var details: VideoDetails?
            var reason: String?
            switch r {
            case .success(let j):
                reason = InnerTube.unplayableReason(j)
                details = InnerTube.parsePlayer(j, id: id)
                if source == .dash { details?.hlsURL = nil }
                if source == .hls { details?.dash = [] }
            case .failure(let e):
                reason = e.localizedDescription
            }
            let lastResort: (VideoDetails?) -> Void = { d in
                if let v = vr, v.muxedURL != nil {
                    var v2 = v
                    v2.sourceName = "MP4 360p (Android-VR-Client)"
                    done(.success(v2))
                } else if let d = d, d.audioURL != nil || d.muxedURL != nil {
                    done(.success(d))
                } else {
                    done(.failure(APIError.message(reason ?? vrReason ?? "Dieses Video kann nicht abgespielt werden.")))
                }
            }
            guard reason == nil, let d = details, d.hlsURL != nil || !d.dash.isEmpty else {
                lastResort(details)
                return
            }
            self.prepareStreams(d) { prepared in
                if prepared.master != nil {
                    var p = prepared
                    if p.hlsURL == nil || p.sourceName.hasPrefix("Eigenes") {
                        p.sourceName = "Eigenes HLS (iOS-Client, braucht evtl. PO-Token)"
                    }
                    if let why = vrReason { p.sourceName += " – Android-VR: \(why)" }
                    done(.success(p))
                } else {
                    lastResort(prepared)
                }
            }
        }
    }

    /// Prefer YouTube's HLS; otherwise build our own HLS from the DASH tracks. Calls back on a background thread.
    private func prepareStreams(_ d: VideoDetails, done: @escaping (VideoDetails) -> Void) {
        let fromDash: (VideoDetails) -> Void = { d in
            guard !d.dash.isEmpty else {
                done(d)
                return
            }
            DashHLS.build(d.dash, session: self.session, videoId: d.video.videoId, client: "IOS") { master in
                var out = d
                out.master = master
                if master != nil { out.sourceName = "Eigenes HLS aus DASH-Spuren" }
                done(out)
            }
        }
        guard let url = d.hlsURL else {
            fromDash(d)
            return
        }
        session.dataTask(with: url) { data, _, _ in
            var out = d
            if let data = data, let text = String(data: data, encoding: .utf8) {
                out.master = HLSMaster(text: text, videoId: d.video.videoId)
            }
            if out.master == nil {
                fromDash(out)
            } else {
                out.sourceName = "YouTube-HLS (iOS-Client)"
                done(out)
            }
        }.resume()
    }

    static func unplayableReason(_ j: JSONDict) -> String? {
        let status = J.path(j, "playabilityStatus", "status") as? String
        if status == "OK" { return nil }
        return (J.path(j, "playabilityStatus", "reason") as? String) ?? "Video nicht verfügbar (\(status ?? "?"))."
    }

    static func parsePlayer(_ j: JSONDict, id: String) -> VideoDetails? {
        guard let vd = j["videoDetails"] as? JSONDict else { return nil }
        var v = Video(videoId: (vd["videoId"] as? String) ?? id, title: (vd["title"] as? String) ?? "")
        v.author = vd["author"] as? String
        v.authorId = vd["channelId"] as? String
        v.lengthSeconds = Int((vd["lengthSeconds"] as? String) ?? "")
        if let n = Int((vd["viewCount"] as? String) ?? "") { v.viewText = Fmt.number(n) + " Aufrufe" }
        if (vd["isLive"] as? Bool) == true { v.liveNow = true }
        var d = VideoDetails(video: v)
        d.description = (vd["shortDescription"] as? String) ?? ""
        let sd = j["streamingData"] as? JSONDict
        if let s = sd?["hlsManifestUrl"] as? String { d.hlsURL = URL(string: s) }
        let formats = (sd?["formats"] as? [JSONDict]) ?? []
        if let f = formats.first(where: { ($0["itag"] as? Int) == 18 }), let s = f["url"] as? String {
            d.muxedURL = URL(string: s)
        }
        var adaptive = (sd?["adaptiveFormats"] as? [JSONDict]) ?? []
        // Shorts carry extra audio variants of the same itag (xtags: drc = compressed, vb = voice boost).
        // Keep only the plain track when there is one.
        let isAudio: (JSONDict) -> Bool = { (($0["mimeType"] as? String) ?? "").hasPrefix("audio") }
        if adaptive.contains(where: { isAudio($0) && $0["xtags"] == nil }) {
            adaptive = adaptive.filter { !isAudio($0) || $0["xtags"] == nil || $0["audioTrack"] != nil }
        }
        let audio = adaptive
            .filter { (($0["mimeType"] as? String) ?? "").hasPrefix("audio/mp4") && $0["url"] is String }
            .sorted { (($0["bitrate"] as? Int) ?? 0) > (($1["bitrate"] as? Int) ?? 0) }
        if let s = audio.first?["url"] as? String { d.audioURL = URL(string: s) }
        d.dash = adaptive.compactMap { dashFormat($0) }
        let tracks = (J.path(j, "captions", "playerCaptionsTracklistRenderer", "captionTracks") as? [JSONDict]) ?? []
        d.captions = tracks.compactMap { t -> CaptionTrack? in
            guard let url = t["baseUrl"] as? String else { return nil }
            return CaptionTrack(name: J.text(t["name"]) ?? ((t["languageCode"] as? String) ?? "?"),
                                languageCode: (t["languageCode"] as? String) ?? "",
                                url: url, isAuto: (t["kind"] as? String) == "asr")
        }
        // Several audio languages (dubs, AI dubbing): all stay, DashHLS offers up to 4 (see AudioTracks)
        if let best = AudioTracks.pick(d.dash.filter { $0.isAudio && $0.codecs.hasPrefix("mp4a") }, videoId: id).first {
            d.audioURL = best.url
        }
        return d
    }

    private static func dashFormat(_ f: JSONDict) -> DashFormat? {
        guard let s = f["url"] as? String, let url = URL(string: s),
              let itag = f["itag"] as? Int,
              let mime = f["mimeType"] as? String,
              let initEnd = Int((J.path(f, "initRange", "end") as? String) ?? ""),
              let indexStart = Int((J.path(f, "indexRange", "start") as? String) ?? ""),
              let indexEnd = Int((J.path(f, "indexRange", "end") as? String) ?? ""),
              indexEnd > indexStart else { return nil }
        guard mime.hasPrefix("video/mp4") || mime.hasPrefix("audio/mp4") else { return nil }
        let codecs = HLSMaster.attribute(mime, "codecs") ?? ""
        let w = (f["width"] as? Int) ?? 0, h = (f["height"] as? Int) ?? 0
        let label = HLSMaster.label(height: min(w, h), fps: Double((f["fps"] as? Int) ?? 30))
        return DashFormat(url: url, itag: itag, codecs: codecs, isAudio: mime.hasPrefix("audio"),
                          width: w, height: h,
                          bitrate: (f["bitrate"] as? Int) ?? 0, label: label,
                          initEnd: initEnd, indexStart: indexStart, indexEnd: indexEnd)
    }

    /// Player-Daten und Infos (Kanal, ähnliche Videos) parallel laden.
    /// `playerReady`: called (main thread) as soon as the streams are there, so playback does not wait for
    /// the `next` request (related videos, comments – a large answer that takes a while on older iPhones).
    func videoDetails(_ id: String, playerReady: ((VideoDetails) -> Void)? = nil,
                      done: @escaping (Result<VideoDetails, Error>) -> Void) {
        let group = DispatchGroup()
        var playerResult: Result<VideoDetails, Error>?
        var nextInfo: NextInfo?
        group.enter()
        player(id) { r in
            playerResult = r
            if case .success(let d) = r, let ready = playerReady {
                DispatchQueue.main.async { ready(d) }
            }
            group.leave()
        }
        group.enter()
        next(id) { r in
            if case .success(let n) = r { nextInfo = n }
            group.leave()
        }
        group.notify(queue: .main) {
            switch playerResult {
            case .some(.success(var d)):
                if let n = nextInfo {
                    d.recommended = n.related
                    d.authorThumb = n.ownerThumb
                    d.subText = n.subText
                    d.dateText = n.dateText
                    d.likeText = n.likeText
                    d.likeTextLiked = n.likeTextLiked
                    d.likeStatus = n.likeStatus
                    d.commentCount = n.commentCount
                    d.channelHandle = n.handle
                    d.commentsToken = n.commentsToken
                }
                done(.success(d))
            case .some(.failure(let e)):
                done(.failure(e))
            case .none:
                done(.failure(APIError.message("Unbekannter Fehler.")))
            }
        }
    }
}
