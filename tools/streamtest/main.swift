// Stream test on macOS (GitHub Actions): plays a real video with the app's own HLS.swift + Proxy.swift in AVPlayer
// and logs every 2 s whether picture and sound are running. Usage: streamtest <client: VR|IOS|ANDROID> <proxy|direct> [videoId]
import Foundation
import AVFoundation

setvbuf(stdout, nil, _IOLBF, 0)
let args = CommandLine.arguments
let clientArg = args.count > 1 ? args[1] : "VR"
let useProxy = (args.count > 2 ? args[2] : "proxy") == "proxy"
let videoId = args.count > 3 ? args[3] : "dQw4w9WgXcQ"

func log(_ s: String) { print(String(format: "[%6.1f] ", Date().timeIntervalSince(startTime)) + s) }
let startTime = Date()

struct ClientDef { let name: String; let version: String; let num: String; let ua: String; let extra: [String: Any] }
func clientDef(_ c: String) -> ClientDef {
    switch c {
    case "IOS", "ios":
        return ClientDef(name: "IOS", version: "20.10.4", num: "5",
                         ua: "com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)",
                         extra: ["deviceMake": "Apple", "deviceModel": "iPhone16,2", "osName": "iPhone", "osVersion": "18.3.2.22D82"])
    case "ANDROID", "android":
        return ClientDef(name: "ANDROID", version: "20.10.38", num: "3",
                         ua: "com.google.android.youtube/20.10.38 (Linux; U; Android 14) gzip",
                         extra: ["androidSdkVersion": 34, "osName": "Android", "osVersion": "14"])
    default:
        return ClientDef(name: "ANDROID_VR", version: "1.62.27", num: "28",
                         ua: "com.google.android.apps.youtube.vr.oculus/1.62.27 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip",
                         extra: ["deviceMake": "Oculus", "deviceModel": "Quest 3", "androidSdkVersion": 32, "osName": "Android", "osVersion": "12L"])
    }
}

func fetchFormats(_ id: String, _ client: String) -> [DashFormat] {
    let c = clientDef(client)
    var ctx: [String: Any] = ["clientName": c.name, "clientVersion": c.version, "hl": "de", "gl": "DE"]
    for (k, v) in c.extra { ctx[k] = v }
    let body: [String: Any] = ["videoId": id, "contentCheckOk": true, "racyCheckOk": true, "context": ["client": ctx]]
    var req = URLRequest(url: URL(string: "https://www.youtube.com/youtubei/v1/player?prettyPrint=false")!)
    req.httpMethod = "POST"
    req.httpBody = try? JSONSerialization.data(withJSONObject: body)
    req.setValue("application/json", forHTTPHeaderField: "Content-Type")
    req.setValue(c.ua, forHTTPHeaderField: "User-Agent")
    req.setValue(c.num, forHTTPHeaderField: "X-Youtube-Client-Name")
    req.setValue(c.version, forHTTPHeaderField: "X-Youtube-Client-Version")
    let sem = DispatchSemaphore(value: 0)
    var out: [DashFormat] = []
    URLSession.shared.dataTask(with: req) { data, _, _ in
        defer { sem.signal() }
        guard let data = data, let j = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return }
        let ps = j["playabilityStatus"] as? [String: Any]
        log("player \(c.name): \(ps?["status"] ?? "?") \(ps?["reason"] ?? "")")
        let sd = j["streamingData"] as? [String: Any]
        var adaptive = (sd?["adaptiveFormats"] as? [[String: Any]]) ?? []
        let isAudio: ([String: Any]) -> Bool = { (($0["mimeType"] as? String) ?? "").hasPrefix("audio") }
        if adaptive.contains(where: { isAudio($0) && $0["xtags"] == nil }) {
            adaptive = adaptive.filter { !isAudio($0) || $0["xtags"] == nil }
        }
        for f in adaptive {
            guard let s = f["url"] as? String, let url = URL(string: s), let itag = f["itag"] as? Int,
                  let mime = f["mimeType"] as? String,
                  let initEnd = Int(((f["initRange"] as? [String: Any])?["end"] as? String) ?? ""),
                  let iS = Int(((f["indexRange"] as? [String: Any])?["start"] as? String) ?? ""),
                  let iE = Int(((f["indexRange"] as? [String: Any])?["end"] as? String) ?? ""),
                  mime.hasPrefix("video/mp4") || mime.hasPrefix("audio/mp4") else { continue }
            let w = (f["width"] as? Int) ?? 0, h = (f["height"] as? Int) ?? 0
            var codecs = HLSMaster.attribute(mime, "codecs") ?? ""
            // UPPER_CODECS=1: codec strings as Invidious sends them ("avc1.4D401F")
            if ProcessInfo.processInfo.environment["UPPER_CODECS"] == "1" {
                let p = codecs.components(separatedBy: ".")
                if p.count == 2 { codecs = p[0] + "." + p[1].uppercased() }
            }
            out.append(DashFormat(url: url, itag: itag, codecs: codecs,
                                  isAudio: mime.hasPrefix("audio"), width: w, height: h,
                                  bitrate: (f["bitrate"] as? Int) ?? 0,
                                  label: HLSMaster.label(height: min(w, h), fps: Double((f["fps"] as? Int) ?? 30)),
                                  initEnd: initEnd, indexStart: iS, indexEnd: iE))
        }
    }.resume()
    sem.wait()
    return out
}

/// Stand-in for the app's InnerTube (only what Proxy.swift needs).
final class InnerTube {
    static let shared = InnerTube()
    func streamURLs(_ id: String, client: String, done: @escaping ([String: URL]) -> Void) {
        DispatchQueue.global().async {
            var m: [String: URL] = [:]
            for f in fetchFormats(id, client) { m[f.trackKey] = f.url }
            log("Proxy holt frische URLs: \(m.count)")
            done(m)
        }
    }
}

// --- Setup
let clientName = clientDef(clientArg).name
if useProxy {
    LocalProxy.shared.onLog = { log("PROXY: " + $0) }
    // REFUSE_AFTER=<Byte>: simulates the device problem (YouTube refuses the first client from this byte on)
    if let n = Int(ProcessInfo.processInfo.environment["REFUSE_AFTER"] ?? "") {
        let refused = clientDef(clientArg).name
        log("Simuliere Sperre: \(refused) ab Byte \(n)")
        LocalProxy.shared.testRefuse = { client, lo in client == refused && lo > n }
    }
    LocalProxy.shared.start()
    for _ in 0..<50 where LocalProxy.shared.baseURL == nil { Thread.sleep(forTimeInterval: 0.1) }
    log("Proxy: \(LocalProxy.shared.baseURL ?? "NICHT BEREIT")")
}
let formats = fetchFormats(videoId, clientArg)
log("Formate: \(formats.count)")
guard !formats.isEmpty else { log("FEHLER: keine Formate"); exit(2) }

let sem = DispatchSemaphore(value: 0)
var master: HLSMaster?
let cfg = URLSessionConfiguration.default
DashHLS.build(formats, session: URLSession(configuration: cfg), videoId: videoId, client: clientName) { m in
    master = m
    sem.signal()
}
sem.wait()
guard let m = master else { log("FEHLER: DashHLS.build lieferte nil"); exit(3) }
let quality = ProcessInfo.processInfo.environment["QUALITY"]
let text = m.playlist(label: quality)
log("Master:\n" + text)
if let first = m.media.keys.sorted().first, let mt = m.media[first] {
    log("Media \(first) (Anfang):\n" + mt.components(separatedBy: "\n").prefix(12).joined(separator: "\n"))
}

let loader = HLSLoader(playlist: text, media: m.media)
let asset = AVURLAsset(url: URL(string: "\(HLSLoader.scheme)://master/\(videoId).m3u8")!)
asset.resourceLoader.setDelegate(loader, queue: HLSLoader.queue)
let item = AVPlayerItem(asset: asset)
let output = AVPlayerItemVideoOutput(pixelBufferAttributes: nil)
item.add(output)
let player = AVPlayer(playerItem: item)
player.isMuted = true

let nc = NotificationCenter.default
nc.addObserver(forName: .AVPlayerItemPlaybackStalled, object: item, queue: .main) { _ in log("EVENT: Stall") }
nc.addObserver(forName: .AVPlayerItemFailedToPlayToEndTime, object: item, queue: .main) { n in
    log("EVENT: FailedToPlayToEnd \((n.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error)?.localizedDescription ?? "")")
}
nc.addObserver(forName: .AVPlayerItemNewErrorLogEntry, object: item, queue: .main) { _ in
    if let e = item.errorLog()?.events.last {
        log("EVENT: ErrorLog \(e.errorStatusCode) \(e.errorDomain) \(e.errorComment ?? "") \(e.uri ?? "")")
    }
}
player.play()

var frames = 0
var lastFrameTime = -1.0
var seekDone = false
let total = Double(ProcessInfo.processInfo.environment["DURATION"] ?? "") ?? 100
let seekAt = total / 2
var tick = 0
var stuckTicks = 0
var lastPos = -1.0
let timer = Timer(timeInterval: 0.25, repeats: true) { t in
    let now = item.currentTime()
    if output.hasNewPixelBuffer(forItemTime: now), output.copyPixelBuffer(forItemTime: now, itemTimeForDisplay: nil) != nil {
        frames += 1
        lastFrameTime = now.seconds
    }
    tick += 1
    guard tick % 8 == 0 else { return }
    let elapsed = Date().timeIntervalSince(startTime)
    let pos = now.seconds
    let tcs: String
    switch player.timeControlStatus {
    case .playing: tcs = "playing"
    case .paused: tcs = "paused"
    case .waitingToPlayAtSpecifiedRate: tcs = "waiting(\(player.reasonForWaitingToPlay?.rawValue ?? "?"))"
    @unknown default: tcs = "?"
    }
    let bitrate = item.accessLog()?.events.last.map { Int($0.indicatedBitrate / 1000) } ?? 0
    let loaded = item.loadedTimeRanges.map { $0.timeRangeValue }.map { String(format: "%.0f-%.0f", $0.start.seconds, $0.end.seconds) }.joined(separator: ",")
    log(String(format: "pos %.1f  status %@  item %d  frames %d (letztes Bild bei %.1f)  size %.0fx%.0f  %d kbit/s  gepuffert [%@]",
               pos, tcs, item.status.rawValue, frames, lastFrameTime, item.presentationSize.width, item.presentationSize.height,
               bitrate, loaded))
    if let e = item.error { log("ITEM-FEHLER: \(e)") }
    stuckTicks = abs(pos - lastPos) < 0.1 ? stuckTicks + 1 : 0
    lastPos = pos
    if !seekDone && elapsed > seekAt {
        seekDone = true
        let target = pos + 90
        log("SEEK → \(target)")
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600))
    }
    let duration = item.duration.seconds
    let atEnd = duration.isFinite && pos >= duration - 1.5
    if elapsed > total || (atEnd && seekDone) {
        t.invalidate()
        let ok = frames > 20 && (stuckTicks < 3 || atEnd)
        log(ok ? "ERGEBNIS: OK" : "ERGEBNIS: PROBLEM (frames \(frames), stuck \(stuckTicks))")
        exit(ok ? 0 : 1)
    }
}
RunLoop.main.add(timer, forMode: .common)
RunLoop.main.run()
