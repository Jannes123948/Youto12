import Foundation

extension Notification.Name {
    static let regionChanged = Notification.Name("Youto12.regionChanged")
    static let storeChanged = Notification.Name("Youto12.storeChanged")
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
    case auto, vr, hls, dash, mp4

    var title: String {
        switch self {
        case .auto: return "Automatisch"
        case .vr: return "Android-VR (ohne PO-Token)"
        case .hls: return "YouTube-HLS"
        case .dash: return "Eigenes HLS (DASH)"
        case .mp4: return "MP4 360p (Notlösung)"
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

    static var streamSource: StreamSource {
        get { return StreamSource(rawValue: d.string(forKey: "streamSource2") ?? "") ?? .auto }
        set { d.set(newValue.rawValue, forKey: "streamSource2") }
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
