import Foundation

extension Notification.Name {
    static let regionChanged = Notification.Name("Youto12.regionChanged")
    static let storeChanged = Notification.Name("Youto12.storeChanged")
    /// Pause everything that plays in the video page (AVPlayer and web player), e.g. when Shorts start
    static let pauseMainPlayer = Notification.Name("Youto12.pauseMainPlayer")
    /// Start page and Shorts should load new videos (app back after a long break, or a long video watched).
    /// userInfo["now"] = true: reload right away, even if the list is on screen
    static let feedRefresh = Notification.Name("Youto12.feedRefresh")
}

enum Quality: String, CaseIterable {
    case best, hd720, sd360, audio

    var title: String {
        switch self {
        case .best: return "Automatisch (beste)"
        case .hd720: return "Bis 720p"
        case .sd360: return "Bis 360p (spart Daten)"
        case .audio: return "Nur Audio"
        }
    }
}

enum StreamSource: String, CaseIterable {
    case auto, web, server, own, tv, potoken, vr, hls, dash, mp4

    var title: String {
        switch self {
        case .auto: return "Automatisch (Pi → Android-VR → ③ → Web)"
        case .own: return "Eigener Player (Android-VR → iOS)"
        case .web: return "① Web-Player von YouTube"
        case .tv: return "② TV-Client + Signatur (Test)"
        case .potoken: return "③ Web-HLS + PO-Token (angemeldet)"
        case .server: return "④ Eigener Server (Invidious)"
        case .vr: return "Android-VR (ohne PO-Token)"
        case .hls: return "YouTube-HLS"
        case .dash: return "Eigenes HLS (DASH)"
        case .mp4: return "MP4 360p (Notlösung)"
        }
    }

    /// Short explanation shown in the menus
    var hint: String? {
        switch self {
        case .web: return "YouTubes eigener Player – kein Abbruch bei 1:02, aber ohne Hintergrund-Wiedergabe"
        case .tv: return "Entschlüsselt die Signaturen selbst, braucht kein PO-Token"
        case .auto: return "Zu Hause Pi, sonst Android-VR (HD), dann ③ (angemeldet, bis 1080p), zuletzt Web-Player (360p)"
        case .potoken: return "Braucht die Anmeldung mit Google; YouTubes HLS bis 1080p mit PO-Token"
        case .server: return Settings.serverURL ?? "Adresse in den Einstellungen eintragen"
        default: return nil
        }
    }
}

enum Settings {
    private static let d = UserDefaults.standard

    /// Last quality chosen in a video (e.g. "720p60", "Auto", "Nur Audio"), applied to the next video.
    static var lastQualityLabel: String? {
        get { return d.string(forKey: "qualityLabel") }
        set { d.set(newValue, forKey: "qualityLabel") }
    }

    /// "Automatisch" without the Pi: how far a video has fallen back (0 = Android-VR, 1 = ③, 2 = web player)
    private static var autoStage: [String: Int] = [:]

    /// What is really used for a video: "Automatisch" = own server (HD) when it answers, otherwise Android-VR
    /// (HD, needs no PO token; tested 12/2026: iOS/Android streams stop after the start with 403), then ③
    /// (signed in: YouTube's HLS with PO token, up to 1080p), last the web player (360p on iOS 12).
    static func effectiveSource(for id: String?) -> StreamSource {
        let s = streamSource
        guard s == .auto else { return s }
        if ServerCheck.reachable { return .server }
        let stage = id.flatMap { autoStage[$0] } ?? 0
        if stage <= 0 { return .vr }
        if stage == 1 && Account.isLoggedIn { return .potoken }
        return .web
    }

    /// Why "Automatisch" skipped ways (for "Stream-Infos")
    private(set) static var autoLog: [String] = []

    /// "Automatisch": the current way failed for this video → next one
    static func autoFallBack(_ id: String, reason: String? = nil) {
        if let r = reason {
            autoLog.append(r)
            if autoLog.count > 4 { autoLog.removeFirst() }
        }
        switch effectiveSource(for: id) {
        case .vr: autoStage[id] = 1
        case .potoken: autoStage[id] = 2
        default: break
        }
    }

    /// Where downloads come from (Einstellungen → Download-Quelle)
    enum DownloadSource: String, CaseIterable {
        case auto, vr, server, potoken
        var title: String {
            switch self {
            // same names as the ways in "Wiedergabe-Weg"
            case .auto: return "Automatisch (③ → Android-VR → Pi → Android)"
            case .vr: return StreamSource.vr.title
            case .server: return StreamSource.server.title
            case .potoken: return StreamSource.potoken.title
            }
        }
    }

    static var downloadSource: DownloadSource {
        get { return DownloadSource(rawValue: d.string(forKey: "downloadSource") ?? "") ?? .auto }
        set { d.set(newValue.rawValue, forKey: "downloadSource") }
    }

    static var streamSource: StreamSource {
        get { return StreamSource(rawValue: d.string(forKey: "streamSource2") ?? "") ?? .auto }
        set { d.set(newValue.rawValue, forKey: "streamSource2") }
    }

    /// Audio language for videos with several tracks: "auto" (German, else original), "original" or a code
    static var audioLanguage: String {
        get { return d.string(forKey: "audioLanguage") ?? "auto" }
        set {
            d.set(newValue, forKey: "audioLanguage")
            AudioTracks.preference = newValue
        }
    }

    static let audioLanguages: [(String, String)] = [
        ("auto", "Wie YouTube (Deutsch, sonst Original)"), ("original", "Immer Original"),
        ("de", "Deutsch"), ("en", "Englisch"), ("es", "Spanisch"), ("fr", "Französisch"), ("it", "Italienisch"),
        ("pt", "Portugiesisch"), ("nl", "Niederländisch"), ("pl", "Polnisch"), ("tr", "Türkisch"),
        ("ru", "Russisch"), ("ar", "Arabisch"), ("hi", "Hindi"), ("ja", "Japanisch"), ("ko", "Koreanisch"),
        ("zh", "Chinesisch")
    ]

    static var audioLanguageTitle: String {
        if let t = audioLanguages.first(where: { $0.0 == audioLanguage })?.1 { return t }
        return Locale(identifier: "de_DE").localizedString(forLanguageCode: audioLanguage) ?? audioLanguage
    }

    /// Own server (Invidious), e.g. "http://192.168.1.20:3000", for StreamSource.server
    static var serverURL: String? {
        get { return d.string(forKey: "serverURL") }
        set { d.set(newValue, forKey: "serverURL") }
    }

    static let regions: [(String, String)] = [
        ("DE", "Deutschland"), ("AT", "Österreich"), ("CH", "Schweiz"),
        ("US", "USA"), ("GB", "Großbritannien"), ("FR", "Frankreich")
    ]

    static func registerDefaults() {
        d.register(defaults: [
            "region": "DE",
            "quality": Quality.best.rawValue,
            "backgroundAudio": true,
            "saveHistory": true
        ])
    }

    static var region: String {
        get { return d.string(forKey: "region") ?? "DE" }
        set {
            d.set(newValue, forKey: "region")
            NotificationCenter.default.post(name: .regionChanged, object: nil)
        }
    }

    static var regionName: String {
        return regions.first(where: { $0.0 == region })?.1 ?? region
    }

    static var quality: Quality {
        get { return Quality(rawValue: d.string(forKey: "quality") ?? "") ?? .best }
        set { d.set(newValue.rawValue, forKey: "quality") }
    }

    /// ③: check every quality before playing (slower, but refused qualities are left out); off = start at once,
    /// a refusal while playing reloads with tokens
    static var poCheck: Bool {
        get { return d.object(forKey: "poCheck") as? Bool ?? true }
        set { d.set(newValue, forKey: "poCheck") }
    }

    /// own player (like the usual video apps) instead of Apple's AVPlayerViewController, which does not show on
    /// iOS 26/27 in our page; works from iOS 12 on
    /// turning the phone opens / leaves full screen (Youto12 player)
    static var autoRotate: Bool {
        get { return d.object(forKey: "autoRotate") as? Bool ?? true }
        set { d.set(newValue, forKey: "autoRotate") }
    }

    static var ownPlayer: Bool {
        get { return d.object(forKey: "ownPlayer") as? Bool ?? true }
        set { d.set(newValue, forKey: "ownPlayer") }
    }

    /// "auto" (like iOS), "light", "dark"
    static var appearance: String {
        get { return d.string(forKey: "appearance") ?? "auto" }
        set { d.set(newValue, forKey: "appearance") }
    }
    static let appearances: [(String, String)] = [("auto", "Automatisch (wie iOS)"), ("light", "Hell"), ("dark", "Dunkel")]
    static var appearanceTitle: String { return appearances.first { $0.0 == appearance }?.1 ?? "Automatisch" }

    static var backgroundAudio: Bool {
        get { return d.bool(forKey: "backgroundAudio") }
        set { d.set(newValue, forKey: "backgroundAudio") }
    }

    static var saveHistory: Bool {
        get { return d.bool(forKey: "saveHistory") }
        set { d.set(newValue, forKey: "saveHistory") }
    }
}
