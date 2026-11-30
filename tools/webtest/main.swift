// Test for Weg ① (macOS runner): loads the same page as the app (WebPlayerPage) in a WKWebView window,
// jumps to 0:50 and checks that the video plays past 1:02 (up to 1:15).
// Build: swiftc tools/webtest/main.swift Youto12/WebPlayerPage.swift -o webtest
import AppKit
import WebKit

let started = Date()
func log(_ s: String) {
    print(String(format: "[%6.1f] ", Date().timeIntervalSince(started)) + s)
    fflush(stdout)
}

let videoId = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "aqz-KE-bpKQ"
let origin = "https://com.youto12.app"

final class Watcher: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
    var web: WKWebView!
    var seeked = false
    var muted = false
    var maxTime = 0.0
    var lastLog = Date.distantPast
    var errors: [String] = []

    func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let m = message.body as? [String: Any], let e = m["e"] as? String else { return }
        switch e {
        case "time":
            let t = (m["t"] as? Double) ?? 0
            let s = (m["s"] as? Int) ?? -9
            maxTime = max(maxTime, t)
            if Date().timeIntervalSince(lastLog) > 4 {
                lastLog = Date()
                log(String(format: "Zeit %.1f s, Zustand %d, Dauer %.0f s", t, s, (m["d"] as? Double) ?? 0))
            }
            if !seeked && t > 2 {
                seeked = true
                log("springe zu 0:50")
                web.evaluateJavaScript("player.seekTo(50, true)", completionHandler: nil)
            }
            if t >= 75 { done(true, String(format: "spielt über 1:02 hinaus (%.0f s erreicht)", t)) }
        case "error":
            let code = (m["code"] as? Int) ?? -1
            errors.append("Fehler \(code)")
            log("Player-Fehler \(code)")
            done(false, "Player-Fehler \(code)")
        default:
            log("Ereignis: \(m)")
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        log("Seite geladen")
    }

    func done(_ ok: Bool, _ msg: String) {
        log((ok ? "ERGEBNIS: OK – " : "ERGEBNIS: FEHLER – ") + msg)
        exit(ok ? 0 : 1)
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let w = Watcher()
let cfg = WKWebViewConfiguration()
cfg.mediaTypesRequiringUserActionForPlayback = []
cfg.userContentController.add(w, name: "yt")
let web = WKWebView(frame: NSRect(x: 0, y: 0, width: 640, height: 360), configuration: cfg)
web.navigationDelegate = w
w.web = web
let win = NSWindow(contentRect: NSRect(x: 100, y: 100, width: 640, height: 360), styleMask: [.titled],
                   backing: .buffered, defer: false)
win.contentView = web
win.makeKeyAndOrderFront(nil)
app.activate(ignoringOtherApps: true)
web.loadHTMLString(WebPlayerPage.html(id: videoId, start: 0, origin: origin), baseURL: URL(string: origin + "/"))

// autoplay with sound may be blocked on the runner: try muted after 15 s
Timer.scheduledTimer(withTimeInterval: 15, repeats: false) { _ in
    if w.maxTime < 1 {
        log("startet nicht – versuche stumm")
        web.evaluateJavaScript("player && (player.mute(), player.playVideo())", completionHandler: nil)
    }
}
func snapshot(_ name: String) {
    web.takeSnapshot(with: nil) { img, _ in
        guard let img = img, let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else { return log("kein Bild") }
        try? png.write(to: URL(fileURLWithPath: name))
        log("Bild gespeichert: " + name)
    }
}

// simulated tap into the middle of the player (user gesture), then pictures for the log
func click() {
    let p = NSPoint(x: 320, y: 180)
    for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
        if let e = NSEvent.mouseEvent(with: type, location: p, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                      windowNumber: win.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) {
            win.sendEvent(e)
        }
    }
}
Timer.scheduledTimer(withTimeInterval: 12, repeats: false) { _ in snapshot("shot1.png") }
Timer.scheduledTimer(withTimeInterval: 20, repeats: false) { _ in
    if w.maxTime < 1 {
        log("klicke in den Player")
        click()
    }
}
Timer.scheduledTimer(withTimeInterval: 30, repeats: false) { _ in snapshot("shot2.png") }
Timer.scheduledTimer(withTimeInterval: 150, repeats: false) { _ in
    w.done(false, String(format: "Zeitlimit, höchste Position %.1f s %@", w.maxTime, w.errors.joined(separator: ", ")))
}
app.run()
