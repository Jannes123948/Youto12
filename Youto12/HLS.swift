import Foundation
import AVFoundation

/// HLS master for AVPlayer. Either YouTube's own (filtered to H.264, since iOS 12 cannot play VP9)
/// or built from DASH tracks (see `DashHLS`). Choosing a quality = serving a master playlist with only that resolution.
final class HLSMaster {
    struct Variant {
        let info: String
        let uri: String
        let height: Int
        let bandwidth: Int
        /// z. B. "720p60"
        let label: String
    }

    let header: [String]
    private(set) var variants: [Variant]

    /// ③: removes qualities whose segments YouTube refuses (seen 12/2026: only 144p → 403, the rest played)
    func dropVariants(uris: Set<String>) {
        let kept = variants.filter { !uris.contains($0.uri) }
        guard !kept.isEmpty else { return }
        variants = kept
        if let s = startLabel, !variants.contains(where: { $0.label == s }) { startLabel = nil }
    }
    /// Audio-only variant (only for the self-built DASH master).
    let audioVariant: Variant?
    /// Additional playlists served via `HLSLoader` (key = file name in the URL).
    let media: [String: String]
    let isPortrait: Bool
    /// YouTube's HLS with one set of variants per language (③): the languages, and the one kept
    private(set) var audioChoices: [AudioChoice] = []
    private(set) var audioCode: String?
    /// YouTube's original master text, to pick another language later
    private(set) var sourceText: String?

    /// AVPlayer starts with the first variant listed. Shorts set a moderate level here (up to 720p),
    /// so the preloaded first seconds (see `LocalProxy.preload`) are exactly what the player asks for.
    var startLabel: String?

    init(header: [String], variants: [Variant], audioVariant: Variant?, media: [String: String], isPortrait: Bool) {
        self.header = header
        self.variants = variants
        self.audioVariant = audioVariant
        self.media = media
        self.isPortrait = isPortrait
    }

    /// `videoId`: for a language chosen in this one video (`AudioTracks.overrides`)
    convenience init?(text: String, videoId: String? = nil) {
        guard text.hasPrefix("#EXTM3U") else { return nil }
        var header: [String] = []
        var variants: [Variant] = []
        var portrait = false
        let lines = text.components(separatedBy: .newlines)
        var i = 0
        while i < lines.count {
            let line = lines[i]
            if line.hasPrefix("#EXT-X-STREAM-INF") {
                var j = i + 1
                while j < lines.count && (lines[j].isEmpty || lines[j].hasPrefix("#")) { j += 1 }
                if j < lines.count {
                    let codecs = HLSMaster.attribute(line, "CODECS") ?? ""
                    if codecs.isEmpty || codecs.contains("avc1") {
                        let (w, h) = HLSMaster.resolution(line)
                        if variants.isEmpty { portrait = h > w }
                        let fps = Double(HLSMaster.attribute(line, "FRAME-RATE") ?? "") ?? 0
                        variants.append(Variant(info: line, uri: lines[j], height: min(w, h),
                                                bandwidth: Int(HLSMaster.attribute(line, "BANDWIDTH") ?? "") ?? 0,
                                                label: HLSMaster.label(height: min(w, h), fps: fps)))
                    }
                }
                i = j + 1
                continue
            }
            if !line.isEmpty { header.append(line) }
            i += 1
        }
        guard !variants.isEmpty else { return nil }
        let lang = HLSMaster.pickLanguage(header: header, variants: variants, pref: AudioTracks.preference(for: videoId))
        self.init(header: lang.header, variants: lang.variants, audioVariant: nil, media: [:], isPortrait: portrait)
        audioChoices = lang.choices
        audioCode = lang.code
        sourceText = text
    }

    struct AudioChoice {
        let code: String
        let name: String
    }

    private struct AudioTag {
        let lang: String
        let kind: String
        let extra: Bool
    }

    private static func tag(xtags: String?, language: String?, name: String?, contentId: String?) -> AudioTag? {
        var x: [String: String] = [:]
        for part in (xtags ?? "").components(separatedBy: ":") {
            let kv = part.components(separatedBy: "=")
            if kv.count == 2 { x[kv[0]] = kv[1] }
        }
        let lang = x["lang"] ?? language ?? contentId?.components(separatedBy: ".").first ?? ""
        var kind = x["acont"] ?? ""
        if kind.isEmpty, let n = name?.lowercased(), n.contains("original") { kind = "original" }
        if lang.isEmpty && kind.isEmpty { return nil }
        return AudioTag(lang: lang, kind: kind, extra: x["drc"] != nil || x["vb"] != nil)
    }

    /// xtags in a YouTube URL: path segment `/xtags/<value>/` or query parameter
    private static func uriXtags(_ uri: String) -> String? {
        if let r = uri.range(of: "/xtags/") {
            let rest = uri[r.upperBound...]
            return String(rest.prefix(while: { $0 != "/" && $0 != "?" })).removingPercentEncoding
        }
        return URLComponents(string: uri)?.queryItems?.first { $0.name == "xtags" }?.value
    }

    private static func setAttribute(_ line: String, _ name: String, _ value: String) -> String {
        if let r = line.range(of: "," + name + "=") ?? line.range(of: ":" + name + "=") {
            let start = line.index(r.upperBound, offsetBy: 0)
            let end = line[start...].firstIndex(of: ",") ?? line.endIndex
            return line.replacingCharacters(in: start..<end, with: value)
        }
        return line + "," + name + "=" + value
    }

    static func languageName(_ lang: String, kind: String) -> String {
        let base = lang.components(separatedBy: "-").first ?? lang
        var n = Locale(identifier: "de_DE").localizedString(forLanguageCode: base) ?? lang
        if kind == "original" { n += " (Original)" } else if kind == "dubbed-auto" { n += " (KI)" }
        return n
    }

    /// Several languages in YouTube's HLS: either one set of variants per language (each with its own audio
    /// group) → keep the preferred language only; or one audio group with several renditions → mark the preferred
    /// one DEFAULT (the others stay selectable under ⚙ → Tonspur). Preference as for the DASH tracks.
    private static func pickLanguage(header: [String], variants: [Variant], pref: String)
        -> (header: [String], variants: [Variant], choices: [AudioChoice], code: String?) {
        var groups: [String: [(index: Int, tag: AudioTag?)]] = [:]
        for (i, l) in header.enumerated() where l.hasPrefix("#EXT-X-MEDIA:") && attribute(l, "TYPE") == "AUDIO" {
            guard let g = attribute(l, "GROUP-ID") else { continue }
            let t = tag(xtags: attribute(l, "YT-EXT-XTAGS"), language: attribute(l, ",LANGUAGE") ?? attribute(l, ":LANGUAGE"),
                        name: attribute(l, "NAME"), contentId: attribute(l, "YT-EXT-AUDIO-CONTENT-ID"))
            groups[g, default: []].append((i, t))
        }
        let vtags: [AudioTag?] = variants.map { v in
            if let t = tag(xtags: attribute(v.info, "YT-EXT-XTAGS") ?? uriXtags(v.uri), language: nil, name: nil,
                           contentId: attribute(v.info, "YT-EXT-AUDIO-CONTENT-ID")) { return t }
            if let g = attribute(v.info, ",AUDIO"), let r = groups[g], r.count == 1 { return r[0].tag }
            return nil
        }
        let all = vtags.compactMap { $0 }
        let plain = all.filter { !$0.extra }
        let pool = plain.isEmpty ? all : plain
        let rank: (AudioTag) -> Int = { AudioTracks.score(lang: $0.lang, kind: $0.kind, pref: pref) }
        let code: (AudioTag) -> String = { $0.kind == "original" ? "original" : ($0.lang.components(separatedBy: "-").first ?? $0.lang) }
        let langs = Set(pool.map { $0.lang.lowercased() })
        if langs.count > 1, let best = pool.min(by: { rank($0) < rank($1) }) {
            var kept: [Variant] = []
            for (i, v) in variants.enumerated() {
                if let t = vtags[i], t.lang.lowercased() == best.lang.lowercased(), t.extra == best.extra { kept.append(v) }
            }
            let used = Set(kept.compactMap { attribute($0.info, ",AUDIO") })
            let h = header.filter { l in
                guard l.hasPrefix("#EXT-X-MEDIA:"), attribute(l, "TYPE") == "AUDIO", let g = attribute(l, "GROUP-ID") else { return true }
                return used.contains(g)
            }
            var seen = Set<String>()
            var choices: [AudioChoice] = []
            for t in pool.sorted(by: { (rank($0), languageName($0.lang, kind: $0.kind)) < (rank($1), languageName($1.lang, kind: $1.kind)) })
                where seen.insert(t.lang.lowercased()).inserted {
                choices.append(AudioChoice(code: code(t), name: languageName(t.lang, kind: t.kind)))
            }
            return (h, kept.isEmpty ? variants : kept, choices, code(best))
        }
        // one group, several renditions: mark the preferred one as default
        var h = header
        for (_, list) in groups where list.count > 1 {
            let tagged = list.filter { $0.tag != nil }
            let prefer = tagged.filter { !$0.tag!.extra }
            guard let best = (prefer.isEmpty ? tagged : prefer).min(by: { rank($0.tag!) < rank($1.tag!) }) else { continue }
            for r in list {
                let yes = r.index == best.index ? "YES" : "NO"
                h[r.index] = setAttribute(setAttribute(h[r.index], "DEFAULT", yes), "AUTOSELECT", yes)
            }
        }
        return (h, variants, [], nil)
    }

    static func label(height: Int, fps: Double) -> String {
        return "\(height)p" + (fps >= 49 ? "60" : "")
    }

    /// Available quality levels like on YouTube (e.g. 1080p60, 720p60, 480p …), highest first.
    var qualities: [(label: String, height: Int)] {
        var seen = Set<String>()
        var out: [(label: String, height: Int)] = []
        for v in variants.sorted(by: { ($0.height, $0.label) > ($1.height, $1.label) }) where v.height > 0 {
            if seen.insert(v.label).inserted { out.append((label: v.label, height: v.height)) }
        }
        return out
    }

    /// nil = alle Stufen (Auto), sonst genau diese Stufe.
    func playlist(label: String?) -> String {
        guard let l = label else { return render(ordered) }
        let chosen = variants.filter { $0.label == l }
        return render(chosen.isEmpty ? variants : chosen)
    }

    /// Variants in the order of the Auto master (start variant first).
    var ordered: [Variant] {
        guard let s = startLabel, let i = variants.firstIndex(where: { $0.label == s }) else { return variants }
        var v = variants
        v.insert(v.remove(at: i), at: 0)
        return v
    }

    /// Start with the best level up to `maxHeight` (e.g. 720).
    func preferStart(maxHeight: Int) {
        startLabel = qualities.first(where: { $0.height <= maxHeight })?.label
    }

    /// Local segment URLs (init + segments) of the start variant and the audio track covering the first `seconds`.
    func firstSegmentURLs(seconds: Double) -> [String] {
        var names: [String] = []
        if let v = ordered.first { names.append((v.uri as NSString).lastPathComponent) }
        names.append("audio.m3u8")
        var out: [String] = []
        for n in names {
            guard let text = media[n] else { continue }
            var total = 0.0
            var duration = 0.0
            for line in text.components(separatedBy: "\n") {
                if line.hasPrefix("#EXT-X-MAP:"), let u = HLSMaster.attribute(line, "URI"), u.hasPrefix("http") {
                    out.append(u)
                } else if line.hasPrefix("#EXTINF:") {
                    duration = Double(String(line.dropFirst(8).prefix(while: { $0 != "," }))) ?? 0
                } else if line.hasPrefix("http") {
                    if total >= seconds { break }
                    out.append(line)
                    total += duration
                }
            }
        }
        return out
    }

    func audioPlaylist() -> String? {
        guard let a = audioVariant else { return youtubeAudioMaster() }
        return render([a], header: header.filter { !$0.hasPrefix("#EXT-X-MEDIA") })
    }

    /// ③ (YouTube's HLS): sound only = the default audio rendition as the only variant
    private func youtubeAudioMaster() -> String? {
        let audios = header.filter { $0.hasPrefix("#EXT-X-MEDIA:") && HLSMaster.attribute($0, "TYPE") == "AUDIO" }
        guard let a = audios.first(where: { HLSMaster.attribute($0, "DEFAULT") == "YES" }) ?? audios.first,
              let uri = HLSMaster.attribute(a, "URI") else { return nil }
        let codecs = variants.lazy.compactMap { HLSMaster.attribute($0.info, "CODECS") }.first ?? ""
        let audioCodec = codecs.components(separatedBy: ",").first { $0.hasPrefix("mp4a") } ?? "mp4a.40.2"
        var out = header.filter { !$0.hasPrefix("#EXT-X-MEDIA") && !$0.hasPrefix("#EXT-X-STREAM-INF") }
        out.append("#EXT-X-STREAM-INF:BANDWIDTH=160000,CODECS=\"\(audioCodec)\"")
        out.append(uri)
        return out.joined(separator: "\n") + "\n"
    }

    private func render(_ chosen: [Variant], header: [String]? = nil) -> String {
        var out = header ?? self.header
        for v in chosen {
            out.append(v.info)
            out.append(v.uri)
        }
        return out.joined(separator: "\n") + "\n"
    }

    static func attribute(_ line: String, _ name: String) -> String? {
        guard let r = line.range(of: name + "=") else { return nil }
        let rest = line[r.upperBound...]
        if rest.hasPrefix("\"") {
            let body = rest.dropFirst()
            guard let end = body.firstIndex(of: "\"") else { return nil }
            return String(body[..<end])
        }
        return String(rest.prefix(while: { $0 != "," }))
    }

    private static func resolution(_ line: String) -> (Int, Int) {
        guard let res = attribute(line, "RESOLUTION") else { return (0, 0) }
        let parts = res.split(separator: "x").compactMap { Int($0) }
        guard parts.count == 2 else { return (0, 0) }
        return (parts[0], parts[1])
    }
}

// MARK: - DASH → HLS

/// A separate video or audio track from YouTube (fragmented MP4 with a sidx index).
struct DashFormat {
    let url: URL
    let itag: Int
    let codecs: String
    let isAudio: Bool
    let width: Int
    let height: Int
    let bitrate: Int
    let label: String
    let initEnd: Int
    let indexStart: Int
    let indexEnd: Int
}

extension DashFormat {
    /// Tags of an audio track from the `xtags` parameter of its URL, e.g. "acont=dubbed-auto:lang=de"
    /// (acont: original, dubbed, dubbed-auto = AI dubbing; drc/vb = compressed/voice-boost variants).
    var audioTags: [String: String] {
        guard isAudio, let v = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first(where: { $0.name == "xtags" })?.value else { return [:] }
        var out: [String: String] = [:]
        for part in v.components(separatedBy: ":") {
            let kv = part.components(separatedBy: "=")
            if kv.count == 2 { out[kv[0]] = kv[1] }
        }
        return out
    }

    var language: String? { return audioTags["lang"] }
    var audioKind: String? { return audioTags["acont"] }
    var isAudioVariant: Bool { return audioTags["drc"] != nil || audioTags["vb"] != nil }

    /// Unique per file of a video (the same itag exists once per language)
    var trackKey: String {
        let t = audioTags
        guard !t.isEmpty else { return "\(itag)" }
        return "\(itag)/\(t["lang"] ?? "")" + (t["drc"] != nil ? "/drc" : "") + (t["vb"] != nil ? "/vb" : "")
    }

    /// e.g. "Deutsch (KI-Synchronisation)"
    var trackName: String {
        guard let lang = language, !lang.isEmpty else { return "Ton" }
        let name = Locale(identifier: "de_DE").localizedString(forIdentifier: lang)
            ?? Locale(identifier: "de_DE").localizedString(forLanguageCode: lang) ?? lang
        switch audioKind {
        case "original"?: return name + " (Original)"
        case "dubbed-auto"?: return name + " (KI-Synchronisation)"
        case "dubbed"?: return name + " (synchronisiert)"
        default: return name
        }
    }
}

/// Choice of the audio track(s) for videos with several languages (YouTube dubs, also AI dubbing).
enum AudioTracks {
    /// "auto" = German if there is a German track, otherwise the original; "original"; or a language code.
    /// Set by the app from `Settings.audioLanguage`.
    static var preference = "auto"

    /// Language chosen inside one video (⚙ → Tonspur, Shorts "Ton"): only for that video (0.2.4, user wish);
    /// all others follow the setting. Kept on the device (newest 300).
    private static let lock = NSLock()
    private static var overrides: [String: String] = UserDefaults.standard.dictionary(forKey: "audioOverrides") as? [String: String] ?? [:]
    private static var overrideOrder: [String] = UserDefaults.standard.stringArray(forKey: "audioOverrideOrder") ?? []

    static func preference(for videoId: String?) -> String {
        guard let id = videoId else { return preference }
        lock.lock()
        defer { lock.unlock() }
        return overrides[id] ?? preference
    }

    /// The language chosen for this one video, nil = as in the settings
    static func override(for videoId: String) -> String? {
        lock.lock()
        defer { lock.unlock() }
        return overrides[videoId]
    }

    static func clearOverride(for videoId: String) {
        lock.lock()
        overrides[videoId] = nil
        overrideOrder.removeAll { $0 == videoId }
        let o = overrides, order = overrideOrder
        lock.unlock()
        UserDefaults.standard.set(o, forKey: "audioOverrides")
        UserDefaults.standard.set(order, forKey: "audioOverrideOrder")
    }

    static func setOverride(_ code: String, for videoId: String) {
        lock.lock()
        overrides[videoId] = code
        overrideOrder.removeAll { $0 == videoId }
        overrideOrder.append(videoId)
        if overrideOrder.count > 300 {
            for old in overrideOrder.prefix(overrideOrder.count - 300) { overrides[old] = nil }
            overrideOrder.removeFirst(overrideOrder.count - 300)
        }
        let o = overrides, order = overrideOrder
        lock.unlock()
        UserDefaults.standard.set(o, forKey: "audioOverrides")
        UserDefaults.standard.set(order, forKey: "audioOverrideOrder")
    }

    /// One track per language, without drc/voice-boost variants, at most 4 (preferred first).
    static func pick(_ audios: [DashFormat], videoId: String? = nil) -> [DashFormat] {
        let pref = preference(for: videoId)
        let plain = audios.filter { !$0.isAudioVariant }
        let source = plain.isEmpty ? audios : plain
        var best: [String: DashFormat] = [:]
        for a in source {
            let k = a.language ?? ""
            if let o = best[k], o.bitrate >= a.bitrate { continue }
            best[k] = a
        }
        let sorted = best.values.sorted { (score($0, pref), -$0.bitrate) < (score($1, pref), -$1.bitrate) }
        return Array(sorted.prefix(4))
    }

    private static func score(_ f: DashFormat, _ pref: String) -> Int {
        return score(lang: f.language ?? "", kind: f.audioKind ?? "", pref: pref)
    }

    /// 0 = best. "auto" = like YouTube for a German user: German (also AI dubbing) if there is one, else the original.
    static func score(lang rawLang: String, kind: String, pref rawPref: String? = nil) -> Int {
        let lang = rawLang.lowercased()
        let pref = (rawPref ?? preference).lowercased()
        switch pref {
        case "original":
            // the original voice; a track not marked as dubbed is the original as well (user: with "Original"
            // the German dub played when no track carried the mark)
            if kind == "original" { return 0 }
            if kind.isEmpty { return 1 }
        case "auto":
            if lang == "de" || lang.hasPrefix("de-") { return 0 }
            if kind == "original" { return 1 }
        default:
            if lang == pref || lang.hasPrefix(pref + "-") { return 0 }
        }
        if kind == "original" { return 2 }
        if lang == "de" || lang.hasPrefix("de-") { return 3 }
        if lang == "en" || lang.hasPrefix("en-") { return 4 }
        if lang.isEmpty { return 5 }
        return 9
    }

    /// Selects the preferred audio track in a loaded item (0.2.4: AVPlayer otherwise picked the iPhone's system
    /// language by itself, e.g. the German dub although "Original" was set). Call when the item is ready.
    static func applyPreference(to item: AVPlayerItem, videoId: String?) {
        let pref = preference(for: videoId)
        guard let g = item.asset.mediaSelectionGroup(forMediaCharacteristic: .audible), g.options.count > 1 else { return }
        func rank(_ o: AVMediaSelectionOption) -> Int {
            let lang = o.extendedLanguageTag ?? o.locale?.languageCode ?? ""
            let name = o.displayName.lowercased()
            // ("ki" alone also matched "Türkisch")
            let kind = name.contains("original") ? "original"
                : (name.contains("(ki") || name.contains("ki-synchron") || name.contains("dubbed-auto")
                    || name.contains("auto-dub")) ? "dubbed-auto"
                : (name.contains("synchron") || name.contains("dubbed")) ? "dubbed" : ""
            return score(lang: lang, kind: kind, pref: pref)
        }
        guard let best = g.options.min(by: { rank($0) < rank($1) }) else { return }
        if item.currentMediaSelection.selectedMediaOption(in: g) != best { item.select(best, in: g) }
    }

    /// Code to remember when the user picks a track ("original" for the original, otherwise the language)
    static func preferenceCode(language: String?, displayName: String) -> String {
        if displayName.contains("Original") { return "original" }
        return (language ?? "auto").components(separatedBy: "-").first ?? "auto"
    }
}

/// Builds HLS playlists from DASH tracks: reads the segment index (sidx) of each track
/// and describes the segments as byte ranges (#EXT-X-BYTERANGE, fMP4 with #EXT-X-MAP).
enum DashHLS {
    private static let scheme = HLSLoader.scheme

    /// `videoId`/`client`: for the local proxy, which fetches fresh URLs when YouTube refuses a segment.
    static func build(_ formats: [DashFormat], session: URLSession, videoId: String, client: String,
                      done: @escaping (HLSMaster?) -> Void) {
        let proxy = LocalProxy.shared.baseURL
        let videos = formats.filter { !$0.isAudio && $0.codecs.hasPrefix("avc1") }
        // several languages (dubs): one EXT-X-MEDIA per track, the preferred one first and DEFAULT
        let tracks = AudioTracks.pick(formats.filter { $0.isAudio && $0.codecs.hasPrefix("mp4a") }, videoId: videoId)
        guard let a = tracks.first, !videos.isEmpty else {
            done(nil)
            return
        }
        // pro Qualitätsstufe (z. B. 720p60) nur eine Spur
        var byLabel: [String: DashFormat] = [:]
        for v in videos {
            if let old = byLabel[v.label], old.bitrate >= v.bitrate { continue }
            byLabel[v.label] = v
        }
        let chosen = Array(byLabel.values)
        let all = chosen + tracks
        let group = DispatchGroup()
        let lock = NSLock()
        var playlists: [String: String] = [:]
        for f in all {
            group.enter()
            segments(f, session: session) { segs in
                if let segs = segs, !segs.isEmpty {
                    var base: String?
                    if let p = proxy {
                        let key = LocalProxy.shared.register(url: f.url, videoId: videoId, client: client,
                                                             itag: f.itag, track: f.trackKey, isAudio: f.isAudio)
                        base = p + "/s/" + key
                    }
                    let text = mediaPlaylist(f, segs, proxy: base)
                    lock.lock()
                    playlists[f.trackKey] = text
                    lock.unlock()
                }
                group.leave()
            }
        }
        group.notify(queue: .global()) {
            guard let audioText = playlists[a.trackKey] else {
                done(nil)
                return
            }
            var media: [String: String] = ["audio.m3u8": audioText]
            var header = [
                "#EXTM3U",
                "#EXT-X-VERSION:7",
                "#EXT-X-INDEPENDENT-SEGMENTS",
            ]
            for (i, t) in tracks.enumerated() {
                guard i == 0 || playlists[t.trackKey] != nil else { continue }
                let file = i == 0 ? "audio.m3u8" : "audio\(i).m3u8"
                if i > 0 { media[file] = playlists[t.trackKey] }
                let lang = t.language.map { ",LANGUAGE=\"\($0)\"" } ?? ""
                let name = tracks.count > 1 ? t.trackName : "Ton"
                header.append("#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID=\"aud\",NAME=\"\(name)\"\(lang),"
                    + (i == 0 ? "DEFAULT=YES,AUTOSELECT=YES" : "DEFAULT=NO,AUTOSELECT=NO")
                    + ",URI=\"\(scheme)://dash/\(file)\"")
            }
            var variants: [HLSMaster.Variant] = []
            var portrait = false
            for v in chosen.sorted(by: { (min($0.width, $0.height), $0.label) > (min($1.width, $1.height), $1.label) }) {
                guard let text = playlists[v.trackKey] else { continue }
                let name = "video\(v.itag).m3u8"
                media[name] = text
                let info = "#EXT-X-STREAM-INF:BANDWIDTH=\(v.bitrate + a.bitrate),CODECS=\"\(v.codecs),\(a.codecs)\",RESOLUTION=\(v.width)x\(v.height),AUDIO=\"aud\""
                if variants.isEmpty { portrait = v.height > v.width }
                variants.append(HLSMaster.Variant(info: info, uri: "\(scheme)://dash/\(name)",
                                                  height: min(v.width, v.height), bandwidth: v.bitrate + a.bitrate,
                                                  label: v.label))
            }
            guard !variants.isEmpty else {
                done(nil)
                return
            }
            let audioOnly = HLSMaster.Variant(info: "#EXT-X-STREAM-INF:BANDWIDTH=\(a.bitrate),CODECS=\"\(a.codecs)\"",
                                              uri: "\(scheme)://dash/audio.m3u8", height: 0, bandwidth: a.bitrate,
                                              label: "Audio")
            done(HLSMaster(header: header, variants: variants, audioVariant: audioOnly, media: media, isPortrait: portrait))
        }
    }

    private struct Segment {
        let offset: Int
        let size: Int
        let duration: Double
    }

    private static func segments(_ f: DashFormat, session: URLSession, done: @escaping ([Segment]?) -> Void) {
        var req = URLRequest(url: f.url)
        req.setValue("bytes=\(f.indexStart)-\(f.indexEnd)", forHTTPHeaderField: "Range")
        session.dataTask(with: req) { data, response, _ in
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard let data = data, code == 206 || code == 200 else {
                done(nil)
                return
            }
            done(parseSidx([UInt8](data.prefix(f.indexEnd - f.indexStart + 1)), anchor: f.indexEnd + 1))
        }.resume()
    }

    /// ISO/IEC 14496-12 segment index box: offsets relative to the first byte after the box.
    private static func parseSidx(_ b: [UInt8], anchor: Int) -> [Segment]? {
        func u16(_ p: Int) -> Int { return Int(b[p]) << 8 | Int(b[p + 1]) }
        func u32(_ p: Int) -> Int { return Int(b[p]) << 24 | Int(b[p + 1]) << 16 | Int(b[p + 2]) << 8 | Int(b[p + 3]) }
        guard b.count >= 32, b[4] == 0x73, b[5] == 0x69, b[6] == 0x64, b[7] == 0x78 else { return nil }  // "sidx"
        var p = 8
        let version = b[p]
        p += 4                  // version + flags
        p += 4                  // reference_ID
        let timescale = u32(p)
        p += 4
        var firstOffset = 0
        if version == 0 {
            p += 4              // earliest_presentation_time
            firstOffset = u32(p)
            p += 4
        } else {
            guard b.count >= p + 16 else { return nil }
            p += 8
            firstOffset = u32(p) << 32 | u32(p + 4)
            p += 8
        }
        p += 2                  // reserved
        guard p + 2 <= b.count, timescale > 0 else { return nil }
        let count = u16(p)
        p += 2
        var out: [Segment] = []
        var offset = anchor + firstOffset
        for _ in 0..<count {
            guard p + 12 <= b.count else { break }
            let size = u32(p) & 0x7fff_ffff
            let duration = Double(u32(p + 4)) / Double(timescale)
            p += 12
            out.append(Segment(offset: offset, size: size, duration: duration))
            offset += size
        }
        return out
    }

    /// With `proxy` (e.g. http://127.0.0.1:port/s/key), every segment gets its own local URL
    /// "<proxy>/<start>-<end>"; without it, AVPlayer loads byte ranges from YouTube directly.
    private static func mediaPlaylist(_ f: DashFormat, _ segs: [Segment], proxy: String?) -> String {
        let target = Int((segs.map { $0.duration }.max() ?? 5).rounded(.up))
        let url = f.url.absoluteString
        var lines = [
            "#EXTM3U",
            "#EXT-X-VERSION:7",
            "#EXT-X-TARGETDURATION:\(max(1, target))",
            "#EXT-X-MEDIA-SEQUENCE:0",
            "#EXT-X-PLAYLIST-TYPE:VOD",
            "#EXT-X-INDEPENDENT-SEGMENTS",
        ]
        if let p = proxy {
            lines.append("#EXT-X-MAP:URI=\"\(p)/0-\(f.initEnd)\"")
            for s in segs {
                lines.append(String(format: "#EXTINF:%.3f,", s.duration))
                lines.append("\(p)/\(s.offset)-\(s.offset + s.size - 1)")
            }
        } else {
            lines.append("#EXT-X-MAP:URI=\"\(url)\",BYTERANGE=\"\(f.initEnd + 1)@0\"")
            for s in segs {
                lines.append(String(format: "#EXTINF:%.3f,", s.duration))
                lines.append("#EXT-X-BYTERANGE:\(s.size)@\(s.offset)")
                lines.append(url)
            }
        }
        lines.append("#EXT-X-ENDLIST")
        return lines.joined(separator: "\n") + "\n"
    }
}

// MARK: - Loader

/// Serves our own playlists to AVPlayer via a custom URL scheme.
final class HLSLoader: NSObject, AVAssetResourceLoaderDelegate {
    static let scheme = "youto12hls"
    static let queue = DispatchQueue(label: "youto12.hls")

    private let master: Data
    private let media: [String: Data]

    init(playlist: String, media: [String: String] = [:]) {
        master = Data(playlist.utf8)
        var m: [String: Data] = [:]
        for (k, v) in media { m[k] = Data(v.utf8) }
        self.media = m
    }

    func resourceLoader(_ resourceLoader: AVAssetResourceLoader,
                        shouldWaitForLoadingOfRequestedResource loadingRequest: AVAssetResourceLoadingRequest) -> Bool {
        guard let url = loadingRequest.request.url, url.scheme == HLSLoader.scheme else { return false }
        let data: Data
        if url.host == "dash" {
            guard let d = media[url.lastPathComponent] else {
                loadingRequest.finishLoading(with: NSError(domain: "Youto12", code: 404, userInfo: nil))
                return true
            }
            data = d
        } else {
            data = master
        }
        loadingRequest.dataRequest?.respond(with: data)
        loadingRequest.finishLoading()
        return true
    }
}
