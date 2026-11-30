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
    /// direct stream address of YouTube's player (no MSE on iOS 12 → normal URL): url, position, duration
    var onDirectSource: ((URL, Double, Double) -> Void)?
    /// true: the mobile site m.youtube.com instead of the embedded player (fallback when embedding is refused)
    private(set) var mobile = false
    private(set) var startTime: Double = 0
    /// IFrame API loaded and player created: the next video only needs loadVideoById (much faster)
    private var ready = false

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
        // m.youtube.com fallback: report the <video> element like the embedded player does, show only the video
        uc.addUserScript(WKUserScript(source: WebPlayerView.mobileScript, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        // in every frame (also YouTube's embed iframe): report the address of the playing <video>
        uc.addUserScript(WKUserScript(source: WebPlayerView.sourceScript, injectionTime: .atDocumentEnd, forMainFrameOnly: false))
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
        startTime = start
        if ready && !mobile {
            run("player.mute(); player.loadVideoById({videoId:'\(safe)', startSeconds:\(Int(max(0, start)))})")
            return
        }
        ready = false
        mobile = false
        web.customUserAgent = nil
        let html = WebPlayerPage.html(id: safe, start: Int(max(0, start)), origin: WebPlayerView.origin)
        web.loadHTMLString(html, baseURL: URL(string: WebPlayerView.origin + "/"))
    }

    /// Fallback: the mobile YouTube site with only its video visible (for videos that refuse embedding).
    func loadMobile() {
        guard let id = videoId,
              let url = URL(string: "https://m.youtube.com/watch?v=\(id)&t=\(Int(max(time, startTime)))s") else { return }
        mobile = true
        ready = false
        state = -1
        addLog("Wechsel zu m.youtube.com")
        web.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 12_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/12.1.2 Mobile/15E148 Safari/604.1"
        web.load(URLRequest(url: url))
    }

    func play() { run(mobile ? "ytv() && ytv().play()" : "player && player.playVideo()") }
    func pause() { run(mobile ? "ytv() && ytv().pause()" : "player && player.pauseVideo()") }
    func toggle() { if isPlaying { pause() } else { play() } }
    /// Stops the video but keeps the page with the loaded player for the next video.
    func halt() {
        run(mobile ? "ytv() && ytv().pause()" : "player && player.stopVideo()")
        state = -1
    }

    func unmute() { run(mobile ? "ytv() && (ytv().muted = false)" : "player && player.unMute()") }
    func seek(to t: Double) {
        run(mobile ? "ytv() && (ytv().currentTime = \(max(0, t)))" : "player && player.seekTo(\(max(0, t)), true)")
    }
    func setRate(_ r: Float) {
        run(mobile ? "ytv() && (ytv().playbackRate = \(r))" : "player && player.setPlaybackRate(\(r))")
    }

    func stop() {
        run(mobile ? "ytv() && ytv().pause()" : "player && player.stopVideo()")
        mobile = false
        ready = false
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
            ready = true
            if let d = m["d"] as? Double, d > 0 { duration = d }
        case "error":
            let code = (m["code"] as? Int) ?? -1
            let msg = WebPlayerView.message(code)
            addLog("Fehler \(code): \(msg)")
            if !mobile && [101, 150, 152, 153, -1].contains(code) {
                loadMobile()
                return
            }
            onError?(msg)
        case "src":
            guard let s = m["u"] as? String, let u = URL(string: s) else { return }
            let t = (m["t"] as? Double) ?? time
            let d = (m["d"] as? Double) ?? 0
            addLog(String(format: "Stream-Adresse erhalten (%@, %.0f s)", u.host ?? "?", d))
            onDirectSource?(u, t, d)
            return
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

    private static let sourceScript = """
    (function(){
      if (!/(^|\\.)youtube(-nocookie)?\\.com$/.test(location.hostname)) return;
      var sent = '';
      function send(o){ try { window.webkit.messageHandlers.yt.postMessage(o) } catch(e) {} }
      setInterval(function(){
        var v = document.querySelector('video');
        if (!v) return;
        var s = v.currentSrc || v.src || '';
        if (!s || s === sent || !/^https?:/.test(s) || v.readyState < 1) return;
        if (document.querySelector('.ad-showing, .ad-interrupting')) return;
        sent = s;
        send({e:'src', u:s, t:v.currentTime, d:v.duration || 0});
      }, 500);
    })();
    """

    private static let mobileScript = """
    (function(){
      if (location.hostname !== 'm.youtube.com') return;
      window.ytv = function(){ return document.querySelector('video'); };
      function send(o){ try { window.webkit.messageHandlers.yt.postMessage(o) } catch(e) {} }
      var css = document.createElement('style');
      css.textContent = '#player-container-id,#player,.player-container{position:fixed!important;top:0!important;left:0!important;' +
        'width:100vw!important;height:100vh!important;z-index:2147483646!important;background:#000!important}' +
        'video{object-fit:contain!important}ytm-mobile-topbar-renderer,header{display:none!important}body{overflow:hidden!important}';
      document.documentElement.appendChild(css);
      setInterval(function(){
        var v = ytv();
        if (!v) return;
        var s = v.ended ? 0 : (v.paused ? 2 : (v.readyState < 3 ? 3 : 1));
        send({e:'time', t:v.currentTime||0, d:v.duration||0, s:s});
      }, 1000);
    })();
    """

    private static func message(_ code: Int) -> String {
        switch code {
        case 2: return "Ungültige Video-ID."
        case 5: return "Der Web-Player kann dieses Video nicht abspielen (HTML5-Fehler)."
        case 100: return "Video nicht gefunden oder privat."
        case 101, 150: return "YouTube verweigert dieses Video im eingebetteten Player (Fehler \(code): Einbetten verboten oder Bot-Prüfung)."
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
