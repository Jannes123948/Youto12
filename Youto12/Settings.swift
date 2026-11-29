import Foundation

extension Notification.Name {
    static let instanceChanged = Notification.Name("Youto12.instanceChanged")
    static let storeChanged = Notification.Name("Youto12.storeChanged")
}

enum Quality: String, CaseIterable {
    case best, hd720, sd360, audio

    var title: String {
        switch self {
        case .best: return "Höchste verfügbare"
        case .hd720: return "Bis 720p"
        case .sd360: return "360p (spart Daten)"
        case .audio: return "Nur Audio"
        }
    }
}

enum Settings {
    private static let d = UserDefaults.standard
    static let defaultInstance = "https://inv.nadeko.net"

    static let regions: [(String, String)] = [
        ("DE", "Deutschland"), ("AT", "Österreich"), ("CH", "Schweiz"),
        ("US", "USA"), ("GB", "Großbritannien"), ("FR", "Frankreich")
    ]

    static func registerDefaults() {
        d.register(defaults: [
            "instance": defaultInstance,
            "proxy": true,
            "region": "DE",
            "quality": Quality.best.rawValue,
            "backgroundAudio": true,
            "saveHistory": true
        ])
    }

    static func normalize(_ s: String) -> String {
        var t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return defaultInstance }
        let lower = t.lowercased()
        if !lower.hasPrefix("http://") && !lower.hasPrefix("https://") { t = "https://" + t }
        while t.hasSuffix("/") { t.removeLast() }
        return t
    }

    static var instance: String {
        get { return normalize(d.string(forKey: "instance") ?? defaultInstance) }
        set {
            d.set(normalize(newValue), forKey: "instance")
            NotificationCenter.default.post(name: .instanceChanged, object: nil)
        }
    }

    /// Streams über die Instanz leiten (`local=true`). YouTube-Links sind an die IP der Instanz gebunden.
    static var proxy: Bool {
        get { return d.bool(forKey: "proxy") }
        set { d.set(newValue, forKey: "proxy") }
    }

    static var region: String {
        get { return d.string(forKey: "region") ?? "DE" }
        set {
            d.set(newValue, forKey: "region")
            NotificationCenter.default.post(name: .instanceChanged, object: nil)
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
