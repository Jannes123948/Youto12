// Test for the language choice in YouTube's HLS (Weg ③), with made-up masters in both known layouts.
// Build: swiftc Youto12/HLS.swift Youto12/Proxy.swift tools/hlstest/main.swift -o hlstest
import Foundation

final class InnerTube {
    static let shared = InnerTube()
    func streamURLs(_ id: String, client: String, done: @escaping ([String: URL]) -> Void) { done([:]) }
    func altStreamURLs(_ id: String, client: String, done: @escaping ([String: URL]) -> Void) -> Bool { return false }
}

var failed = false
func check(_ ok: Bool, _ msg: String) {
    print((ok ? "ERGEBNIS: OK – " : "ERGEBNIS: FEHLER – ") + msg)
    if !ok { failed = true }
}

// Layout A: one set of variants per language, each with its own audio group (muxed TS like itag 95/96)
var a = "#EXTM3U\n#EXT-X-INDEPENDENT-SEGMENTS\n"
let langs = [("it", "dubbed"), ("pt-BR", "dubbed"), ("de-DE", "dubbed"), ("en-US", "original"), ("es-US", "dubbed")]
for (i, (l, k)) in langs.enumerated() {
    a += "#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID=\"g\(i)\",LANGUAGE=\"\(l)\",NAME=\"\(l)\(k == "original" ? " original" : "")\",DEFAULT=YES,AUTOSELECT=YES,YT-EXT-XTAGS=\"acont=\(k):lang=\(l)\"\n"
}
for (i, (l, k)) in langs.enumerated() {
    for (h, itag) in [(720, 95), (1080, 96)] {
        a += "#EXT-X-STREAM-INF:BANDWIDTH=\(h * 3000),CODECS=\"avc1.4d401f,mp4a.40.2\",RESOLUTION=\(h * 16 / 9)x\(h),FRAME-RATE=30,AUDIO=\"g\(i)\"\n"
        a += "https://manifest.googlevideo.com/api/manifest/hls_playlist/itag/\(itag)/xtags/acont%3D\(k)%3Alang%3D\(l)/playlist/index.m3u8\n"
    }
}
for (pref, want) in [("auto", "de"), ("original", "original"), ("es", "es")] {
    AudioTracks.preference = pref
    guard let m = HLSMaster(text: a) else { check(false, "A: nicht lesbar"); continue }
    let text = m.playlist(label: nil)
    let uris = text.components(separatedBy: "\n").filter { $0.hasPrefix("https") }
    let media = text.components(separatedBy: "\n").filter { $0.hasPrefix("#EXT-X-MEDIA") }
    print("A/\(pref): \(m.audioCode ?? "-"), Varianten \(uris.count), Audio-Gruppen \(media.count), Auswahl: "
          + m.audioChoices.map { "\($0.name)=\($0.code)" }.joined(separator: ", "))
    check(m.audioCode == want && uris.count == 2 && media.count == 1 && m.audioChoices.count == 5,
          "A (\(pref)) → \(want)")
}

// Layout B: one audio group with several renditions (separate audio playlists)
var b = "#EXTM3U\n"
for (l, k) in langs {
    b += "#EXT-X-MEDIA:URI=\"https://x/a/\(l).m3u8\",TYPE=AUDIO,GROUP-ID=\"234\",LANGUAGE=\"\(l)\",NAME=\"\(l)\",DEFAULT=\(l == "it" ? "YES" : "NO"),AUTOSELECT=YES,YT-EXT-XTAGS=\"acont=\(k):lang=\(l)\"\n"
}
b += "#EXT-X-STREAM-INF:BANDWIDTH=2000000,CODECS=\"avc1.4d401f,mp4a.40.2\",RESOLUTION=1280x720,AUDIO=\"234\"\nhttps://x/v/720.m3u8\n"
AudioTracks.preference = "original"
if let m = HLSMaster(text: b) {
    let defaults = m.playlist(label: nil).components(separatedBy: "\n").filter { $0.contains("DEFAULT=YES") }
    print("B: " + defaults.joined(separator: " | "))
    check(defaults.count == 1 && defaults[0].contains("en-US") && m.audioChoices.isEmpty, "B: Original als DEFAULT")
} else {
    check(false, "B: nicht lesbar")
}

// Layout C: a normal single-language master stays as it is
let c = "#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1,CODECS=\"avc1.4d401f,mp4a.40.2\",RESOLUTION=640x360\nhttps://x/360.m3u8\n#EXT-X-STREAM-INF:BANDWIDTH=2,CODECS=\"avc1.4d401f,mp4a.40.2\",RESOLUTION=1280x720\nhttps://x/720.m3u8\n"
check(HLSMaster(text: c)?.variants.count == 2, "C: ohne Sprachen unverändert")
exit(failed ? 1 : 0)
