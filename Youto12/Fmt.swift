import Foundation

/// Formatierung auf Deutsch.
enum Fmt {
    /// "20.700 Abonnenten" by +1 → "20.701 Abonnenten". Rounded numbers ("4,56 Mio.") stay as they are,
    /// as on YouTube.
    static func bump(_ text: String?, by delta: Int) -> String? {
        guard let t = text, delta != 0 else { return text }
        let chars = Array(t)
        var end = 0
        while end < chars.count, chars[end].isNumber || chars[end] == "." { end += 1 }
        guard end > 0 else { return text }
        let rest = String(chars[end...])
        let word = rest.trimmingCharacters(in: .whitespaces).components(separatedBy: CharacterSet.whitespaces).first ?? ""
        if rest.hasPrefix(",") || ["Mio.", "Mio", "Mrd.", "Mrd", "Tsd.", "K", "M", "B"].contains(word) { return text }
        guard let n = Int(String(chars[..<end]).replacingOccurrences(of: ".", with: "")) else { return text }
        let f = NumberFormatter()
        f.locale = Locale(identifier: "de_DE")
        f.numberStyle = .decimal
        return (f.string(from: NSNumber(value: max(0, n + delta))) ?? "\(n + delta)") + rest
    }

    /// "vor 3 Tagen" / "3 days ago" → seconds (approximate), nil if unknown
    static func secondsAgo(_ text: String?) -> Int? {
        guard let t = text?.lowercased(),
              let n = Int(t.components(separatedBy: CharacterSet.decimalDigits.inverted).first { !$0.isEmpty } ?? "") else { return nil }
        let units: [(String, Int)] = [("sekunde", 1), ("second", 1), ("minute", 60), ("stunde", 3600), ("hour", 3600),
                                      ("tag", 86400), ("day", 86400), ("woche", 604800), ("week", 604800),
                                      ("monat", 2592000), ("month", 2592000), ("jahr", 31536000), ("year", 31536000)]
        guard let u = units.first(where: { t.contains($0.0) }) else { return nil }
        return n * u.1
    }

    static func duration(_ s: Int) -> String {
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, sec) }
        return String(format: "%d:%02d", m, sec)
    }

    static func number(_ n: Int) -> String {
        func short(_ v: Double, _ unit: String) -> String {
            var s = v >= 10 ? String(format: "%.0f", v) : String(format: "%.1f", v)
            if s.hasSuffix(".0") { s = String(s.dropLast(2)) }
            return s.replacingOccurrences(of: ".", with: ",") + " " + unit
        }
        if n >= 1_000_000_000 { return short(Double(n) / 1e9, "Mrd.") }
        if n >= 1_000_000 { return short(Double(n) / 1e6, "Mio.") }
        if n >= 1_000 { return short(Double(n) / 1e3, "Tsd.") }
        return String(n)
    }

    static func ago(_ ts: Int) -> String {
        let diff = max(0, Int(Date().timeIntervalSince1970) - ts)
        let units: [(Int, String, String)] = [
            (31_536_000, "Jahr", "Jahren"), (2_592_000, "Monat", "Monaten"), (604_800, "Woche", "Wochen"),
            (86_400, "Tag", "Tagen"), (3_600, "Stunde", "Stunden"), (60, "Minute", "Minuten")
        ]
        for (seconds, one, many) in units where diff >= seconds {
            let v = diff / seconds
            return "vor \(v) \(v == 1 ? one : many)"
        }
        return "gerade eben"
    }

    static func speed(_ s: Float) -> String {
        return String(format: "%g", s).replacingOccurrences(of: ".", with: ",") + "x"
    }

    static func meta(_ v: Video) -> String {
        var parts: [String] = []
        if let t = v.viewText, !t.isEmpty { parts.append(t) }
        if let p = v.published, p > 0 {
            parts.append(ago(p))
        } else if let t = v.publishedText, !t.isEmpty {
            parts.append(t)
        }
        return parts.joined(separator: " · ")
    }
}
