import Foundation

extension Notification.Name {
    static let regionChanged = Notification.Name("Youto12.regionChanged")
    static let storeChanged = Notification.Name("Youto12.storeChanged")
    /// Pause everything that plays in the video page (AVPlayer and web player), e.g. when Shorts start
    static let pauseMainPlayer = Notification.Name("Youto12.pauseMainPlayer")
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
        case .auto: return "Automatisch (Pi → Android-VR → Web)"
        case .own: return "Eigener Player (Android-VR → iOS)"
        case .web: return "① Web-Player von YouTube"
        case .tv: return "② TV-Client + Signatur (Test)"
        case .potoken: return "③ iOS + PO-Token (Test)"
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
        case .auto: return "Zu Hause Pi in HD, sonst Android-VR in HD; lehnt YouTube das ab, Web-Player (360p)"
        case .potoken: return "Erzeugt ein PO-Token mit YouTubes Bot-Prüfung (iOS nimmt es derzeit nicht an)"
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

    /// "Automatisch" without the Pi: videos that Android-VR refused or kept breaking off → web player
    static var autoWebVideos = Set<String>()

    /// What is really used for a video: "Automatisch" = own server (HD) when it answers, otherwise Android-VR
    /// (HD, needs no PO token; tested 12/2026: iOS/Android streams stop after the start with 403, web clients
    /// only get SABR), and the web player for videos VR refuses. On iOS 12 the web player has only 360p.
    static func effectiveSource(for id: String?) -> StreamSource {
        let s = streamSource
        guard s == .auto else { return s }
        if ServerCheck.reachable { return .server }
        if let id = id, autoWebVideos.contains(id) { return .web }
        return .vr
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
        ("auto", "Automatisch (Deutsch, sonst Original)"), ("original", "Immer Original"),
        ("de", "Deutsch"), ("en", "Englisch")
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

    static var backgroundAudio: Bool {
        get { return d.bool(forKey: "backgroundAudio") }
        set { d.set(newValue, forKey: "backgroundAudio") }
    }

    static var saveHistory: Bool {
        get { return d.bool(forKey: "saveHistory") }
        set { d.set(newValue, forKey: "saveHistory") }
    }
}
