import UIKit
import WebKit

/// Weg ①: YouTube's own embedded player (IFrame Player API) in a web view.
/// YouTube's player handles PO token, signatures and SABR itself, so the 1:02 stop of our own player cannot
/// happen here. Downsides: no background playback, the quality is chosen by YouTube, some videos forbid embedding.
/// Identification as an app as YouTube asks for it: page origin/Referer "https://<bundle id>".
final class WebPlayerView: UIView, WKNavigationDelegate {
    private let web: WKWebView
    private(set) var videoId: String?
    private(set) var time: Double = 0
    private(set) var duration: Double = 0
    /// YouTube player state: -1 unstarted, 0 ended, 1 playing, 2 paused, 3 buffering, 5 cued
    private(set) var state = -1
    private(set) var log: [String] = []
    /// called about once per second and on every state change (main thread)
    var onUpdate: (() -> Void)?
    var onError: ((String) -> Void)?

    var isPlaying: Bool { return state == 1 || state == 3 }

    private static var origin: String {
        return "https://" + (Bundle.main.bundleIdentifier ?? "com.youto12.app").lowercased()
    }

    override init(frame: CGRect) {
        let cfg = WKWebViewConfiguration()
        cfg.allowsInlineMediaPlayback = true
        cfg.mediaTypesRequiringUserActionForPlayback = []
        cfg.allowsPictureInPictureMediaPlayback = true
        cfg.allowsAirPlayForMediaPlayback = true
        let uc = WKUserContentController()
        cfg.userContentController = uc
        web = WKWebView(frame: CGRect(origin: .zero, size: frame.size), configuration: cfg)
        super.init(frame: frame)
        uc.add(WeakMessageHandler(self), name: "yt")
        backgroundColor = .black
        web.isOpaque = false
        web.backgroundColor = .black
        web.scrollView.backgroundColor = .black
        web.scrollView.isScrollEnabled = false
        web.scrollView.bounces = false
        web.navigationDelegate = self
        web.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(web)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit {
        web.configuration.userContentController.removeScriptMessageHandler(forName: "yt")
    }

    func load(_ id: String, start: Double) {
        // video ids only contain [A-Za-z0-9_-]; anything else must not end up in the page
        let safe = id.filter { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" }
        videoId = safe
        time = start
        duration = 0
        state = -1
        log = []
        let html = WebPlayerPage.html(id: safe, start: Int(max(0, start)), origin: WebPlayerView.origin)
        web.loadHTMLString(html, baseURL: URL(string: WebPlayerView.origin + "/"))
    }

    func play() { run("player && player.playVideo()") }
    func pause() { run("player && player.pauseVideo()") }
    func toggle() { if isPlaying { pause() } else { play() } }
    func seek(to t: Double) { run("player && player.seekTo(\(max(0, t)), true)") }
    func setRate(_ r: Float) { run("player && player.setPlaybackRate(\(r))") }

    func stop() {
        run("player && player.stopVideo()")
        web.loadHTMLString("<html><body style='background:#000'></body></html>", baseURL: nil)
        videoId = nil
        state = -1
    }

    private func run(_ js: String) {
        web.evaluateJavaScript(js, completionHandler: nil)
    }

    fileprivate func received(_ body: Any) {
        guard let m = body as? [String: Any], let e = m["e"] as? String else { return }
        switch e {
        case "time":
            if let t = m["t"] as? Double { time = t }
            if let d = m["d"] as? Double, d > 0 { duration = d }
            if let s = m["s"] as? Int { state = s }
        case "state":
            if let s = m["s"] as? Int {
                state = s
                if s == 0 { addLog("Ende erreicht") }
            }
        case "ready":
            addLog("Web-Player bereit")
            if let d = m["d"] as? Double, d > 0 { duration = d }
        case "error":
            let code = (m["code"] as? Int) ?? -1
            let msg = WebPlayerView.message(code)
            addLog("Fehler \(code): \(msg)")
            onError?(msg)
        case "js":
            addLog("JS: " + ((m["m"] as? String) ?? "?"))
        default:
            break
        }
        onUpdate?()
    }

    private func addLog(_ s: String) {
        log.append(s)
        if log.count > 20 { log.removeFirst(log.count - 20) }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        addLog("Laden fehlgeschlagen: " + error.localizedDescription)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        addLog("Laden fehlgeschlagen: " + error.localizedDescription)
    }

    private static func message(_ code: Int) -> String {
        switch code {
        case 2: return "Ungültige Video-ID."
        case 5: return "Der Web-Player kann dieses Video nicht abspielen (HTML5-Fehler)."
        case 100: return "Video nicht gefunden oder privat."
        case 101, 150: return "Der Kanal erlaubt das Einbetten dieses Videos nicht. Bitte eine andere Stream-Quelle wählen."
        case 152, 153: return "YouTube lehnt den eingebetteten Player ab (Fehler \(code))."
        case -1: return "Der Web-Player von YouTube konnte nicht geladen werden."
        default: return "Fehler \(code) im Web-Player."
        }
    }
}

/// WKUserContentController keeps its handlers strongly; this breaks the cycle.
private final class WeakMessageHandler: NSObject, WKScriptMessageHandler {
    weak var target: WebPlayerView?

    init(_ t: WebPlayerView) {
        target = t
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.received(message.body)
    }
}
