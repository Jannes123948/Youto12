import Foundation
import WebKit
#if canImport(UIKit)
import UIKit
#endif

/// Weg ③: creates a PO token ("proof of origin") the way YouTube's web player does it: the BotGuard program from
/// YouTube runs in a hidden web view (a real browser engine), its answer is exchanged for an integrity token,
/// and with that a token is minted for our visitor ID (for the streams) and for the video ID (player request).
/// Procedure as in the open-source BgUtils project. Experimental: whether the iOS client accepts a web token is open.
final class BotGuard: NSObject, WKScriptMessageHandler {
    static let shared = BotGuard()

    private static let requestKey = "O43z0dpjhgX20SCx4KAo"
    private static let apiKey = "AIzaSyDyT5W0Jh49F30Pqqtyfdf7pDLFKLJoAnw"
    private static let ua = "Mozilla/5.0 (iPhone; CPU iPhone OS 12_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/12.1.2 Mobile/15E148 Safari/604.1"

    /// Where the hidden web view lives (tests on macOS put it into their own window)
    static var attach: (WKWebView) -> Void = { w in
        #if canImport(UIKit)
        w.alpha = 0.01
        w.isUserInteractionEnabled = false
        // attach to the window so the page's timers are not throttled
        UIApplication.shared.keyWindow?.insertSubview(w, at: 0)
        #endif
    }

    private var web: WKWebView?
    private var integrityExpires = Date.distantPast
    private var integrityToken: String?
    private var busy = false
    private var queued: [() -> Void] = []
    private var pendingSnapshot: ((Result<String, Error>) -> Void)?
    private var pendingMint: ((Result<[String: String], Error>) -> Void)?
    private var cache: [String: (token: String, date: Date)] = [:]
    private let session: URLSession
    private(set) var log: [String] = []

    private override init() {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 20
        c.httpShouldSetCookies = false
        c.httpCookieAcceptPolicy = .never
        session = URLSession(configuration: c)
        super.init()
    }

    private func note(_ s: String) {
        log.append(s)
        if log.count > 30 { log.removeFirst(log.count - 30) }
    }

    /// Tokens bound to `identifiers` (visitor data, video ID). Calls back on the main thread.
    func tokens(for identifiers: [String], done: @escaping (Result<[String: String], Error>) -> Void) {
        DispatchQueue.main.async {
            let now = Date()
            let cached = identifiers.compactMap { id -> (String, String)? in
                guard let c = self.cache[id], now.timeIntervalSince(c.date) < 3 * 3600 else { return nil }
                return (id, c.token)
            }
            if cached.count == identifiers.count {
                return done(.success(Dictionary(uniqueKeysWithValues: cached)))
            }
            self.enqueue { finish in
                self.ensureIntegrity { r in
                    switch r {
                    case .failure(let e):
                        done(.failure(e))
                        finish()
                    case .success:
                        self.mint(identifiers) { r in
                            if case .success(let map) = r {
                                for (k, v) in map { self.cache[k] = (v, Date()) }
                            }
                            done(r)
                            finish()
                        }
                    }
                }
            }
        }
    }

    /// Starts BotGuard (integrity token) in the background if it is not running, so the first token is quick.
    func warmUp() {
        DispatchQueue.main.async {
            if self.integrityToken != nil && Date() < self.integrityExpires && self.web != nil { return }
            self.enqueue { finish in self.ensureIntegrity { _ in finish() } }
        }
    }

    /// one job at a time (the web view holds a single BotGuard state)
    private func enqueue(_ job: @escaping (@escaping () -> Void) -> Void) {
        let run = { job { self.busy = false; if !self.queued.isEmpty { self.queued.removeFirst()() } } }
        if busy {
            queued.append { self.busy = true; run() }
        } else {
            busy = true
            run()
        }
    }

    // MARK: Integrity token

    private func ensureIntegrity(done: @escaping (Result<Void, Error>) -> Void) {
        if integrityToken != nil && Date() < integrityExpires && web != nil { return done(.success(())) }
        integrityToken = nil
        post("Create", [BotGuard.requestKey]) { r in
            switch r {
            case .failure(let e):
                done(.failure(e))
            case .success(let raw):
                guard let ch = BotGuard.challenge(raw) else {
                    return done(.failure(Decipher.err("BotGuard: unbekannte Antwort von Create.")))
                }
                self.note("Create: Programm \(ch.program.count) Zeichen, Skript " + (ch.wrappedScript != nil
                    ? "eingebettet (\(ch.wrappedScript!.count))" : "von " + (ch.scriptURL ?? "–")) + ", Name \(ch.globalName)")
                self.loadInterpreter(ch) { r in
                    switch r {
                    case .failure(let e): done(.failure(e))
                    case .success(let script): self.runVM(script, ch, done: done)
                    }
                }
            }
        }
    }

    private struct Challenge {
        let wrappedScript: String?
        let scriptURL: String?
        let program: String
        let globalName: String
    }

    /// [messageId, wrappedScript, wrappedUrl, interpreterHash, program, globalName, , clientExperimentsStateBlob]
    private static func challenge(_ raw: Any) -> Challenge? {
        var list: [Any]?
        if let a = raw as? [Any] {
            if a.count > 1, let scrambled = a[1] as? String, var data = Data(base64Encoded: BotGuard.padded(scrambled)) {
                data = Data(data.map { UInt8((Int($0) + 97) & 0xff) })
                list = (try? JSONSerialization.jsonObject(with: data, options: [])) as? [Any]
            } else {
                list = a.first as? [Any]
            }
        }
        guard let c = list, c.count > 5, let program = c[4] as? String, let name = c[5] as? String else { return nil }
        let firstString: (Any) -> String? = { v in (v as? [Any])?.first { $0 is String } as? String }
        return Challenge(wrappedScript: firstString(c[1]), scriptURL: firstString(c[2]), program: program, globalName: name)
    }

    private static func padded(_ s: String) -> String {
        var t = s.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while t.count % 4 != 0 { t += "=" }
        return t
    }

    private func loadInterpreter(_ ch: Challenge, done: @escaping (Result<String, Error>) -> Void) {
        if let s = ch.wrappedScript { return done(.success(s)) }
        guard var u = ch.scriptURL else { return done(.failure(Decipher.err("BotGuard: kein Programm erhalten."))) }
        if u.hasPrefix("//") { u = "https:" + u }
        guard let url = URL(string: u) else { return done(.failure(Decipher.err("BotGuard: ungültige Adresse."))) }
        session.dataTask(with: url) { data, _, error in
            DispatchQueue.main.async {
                if let d = data, let s = String(data: d, encoding: .utf8) { done(.success(s)) } else {
                    done(.failure(Decipher.err("BotGuard: Programm nicht ladbar: " + (error?.localizedDescription ?? "?"))))
                }
            }
        }.resume()
    }

    private var pageReady = false
    private var readyWaiting: [(WKWebView) -> Void] = []

    /// The hidden page, once its script runs (the first web view process can take seconds to start)
    private func makeWebView(done: @escaping (WKWebView) -> Void) {
        if let w = web {
            if pageReady { return done(w) }
            readyWaiting.append(done)
            return
        }
        let cfg = WKWebViewConfiguration()
        cfg.userContentController.add(WeakBGHandler(self), name: "bg")
        let w = WKWebView(frame: CGRect(x: 0, y: 0, width: 2, height: 2), configuration: cfg)
        w.customUserAgent = BotGuard.ua
        BotGuard.attach(w)
        web = w
        pageReady = false
        readyWaiting = [done]
        w.loadHTMLString(BotGuard.page, baseURL: URL(string: "https://www.youtube.com/"))
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) {
            guard self.web === w, !self.pageReady else { return }
            self.note("Seite lädt nicht")
            self.web = nil
            w.removeFromSuperview()
            self.readyWaiting = []
            self.pendingSnapshot?(.failure(Decipher.err("BotGuard: Seite lädt nicht.")))
        }
    }

    private func runVM(_ script: String, _ ch: Challenge, done: @escaping (Result<Void, Error>) -> Void) {
        let args = [script, ch.program, ch.globalName]
        guard let json = try? JSONSerialization.data(withJSONObject: args, options: []),
              let text = String(data: json, encoding: .utf8) else { return done(.failure(Decipher.err("BotGuard: Daten."))) }
        var finished = false
        let snapshot: (Result<String, Error>) -> Void = { r in
            guard !finished else { return }
            finished = true
            self.pendingSnapshot = nil
            switch r {
            case .failure(let e):
                done(.failure(e))
            case .success(let response):
                self.post("GenerateIT", [BotGuard.requestKey, response]) { r in
                    switch r {
                    case .failure(let e):
                        done(.failure(e))
                    case .success(let raw):
                        guard let a = raw as? [Any], let token = a.first as? String else {
                            return done(.failure(Decipher.err("BotGuard: kein Integritäts-Token.")))
                        }
                        let ttl = (a.count > 1 ? (a[1] as? Double) : nil) ?? 3600
                        self.integrityToken = token
                        self.integrityExpires = Date().addingTimeInterval(max(300, ttl - 120))
                        self.note("Integritäts-Token erhalten (\(Int(ttl / 60)) min)")
                        done(.success(()))
                    }
                }
            }
        }
        pendingSnapshot = snapshot
        // page start (up to 15 s for the first web view) + VM
        DispatchQueue.main.asyncAfter(deadline: .now() + 35) {
            snapshot(.failure(Decipher.err("BotGuard: Zeitüberschreitung.")))
        }
        makeWebView { w in
            guard !finished else { return }
            w.evaluateJavaScript("bgStart.apply(null, \(text)); 1") { _, e in
                if let e = e as NSError? {
                    let u = e.userInfo
                    let msg = "\(u["WKJavaScriptExceptionMessage"] ?? e.localizedDescription) "
                        + "Zeile \(u["WKJavaScriptExceptionLineNumber"] ?? "?")"
                    self.note("JS-Fehler Start: " + msg)
                    snapshot(.failure(Decipher.err("BotGuard: " + msg)))
                }
            }
        }
    }

    private func mint(_ ids: [String], done: @escaping (Result<[String: String], Error>) -> Void) {
        guard let w = web, let token = integrityToken,
              let json = try? JSONSerialization.data(withJSONObject: [token, ids], options: []),
              let text = String(data: json, encoding: .utf8) else {
            return done(.failure(Decipher.err("BotGuard: nicht bereit.")))
        }
        var finished = false
        pendingMint = { r in
            guard !finished else { return }
            finished = true
            if case .failure = r { self.integrityToken = nil }      // start over next time
            done(r)
        }
        w.evaluateJavaScript("bgMint.apply(null, \(text)); 1") { _, e in
            if let e = e { self.note("JS-Fehler Mint: \(e.localizedDescription)") }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) {
            if !finished { self.pendingMint?(.failure(Decipher.err("BotGuard: Token-Erzeugung hängt."))) }
        }
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let m = message.body as? [String: Any], let t = m["t"] as? String else { return }
        switch t {
        case "snap":
            if let r = m["r"] as? String { pendingSnapshot?(.success(r)) } else {
                pendingSnapshot?(.failure(Decipher.err("BotGuard: leere Antwort.")))
            }
        case "mint":
            let map = (m["r"] as? [String: String]) ?? [:]
            pendingMint?(map.isEmpty ? .failure(Decipher.err("BotGuard: kein Token.")) : .success(map))
        case "ready":
            pageReady = true
            if let w = web {
                let list = readyWaiting
                readyWaiting = []
                for f in list { f(w) }
            }
        case "dbg":
            note("JS: " + ((m["m"] as? String) ?? ""))
        case "err":
            let e = Decipher.err("BotGuard: " + ((m["m"] as? String) ?? "?"))
            note(e.localizedDescription)
            if pendingMint != nil { pendingMint?(.failure(e)) }
            pendingSnapshot?(.failure(e))
        default:
            break
        }
    }

    // MARK: Network

    private func post(_ method: String, _ body: [Any], done: @escaping (Result<Any, Error>) -> Void) {
        guard let url = URL(string: "https://www.youtube.com/api/jnn/v1/" + method),
              let data = try? JSONSerialization.data(withJSONObject: body, options: []) else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.httpBody = data
        req.setValue("application/json+protobuf", forHTTPHeaderField: "Content-Type")
        req.setValue(BotGuard.apiKey, forHTTPHeaderField: "x-goog-api-key")
        req.setValue("grpc-web-javascript/0.1", forHTTPHeaderField: "x-user-agent")
        req.setValue(BotGuard.ua, forHTTPHeaderField: "User-Agent")
        req.setValue("https://www.youtube.com", forHTTPHeaderField: "Origin")
        session.dataTask(with: req) { data, response, error in
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            let obj = data.flatMap { try? JSONSerialization.jsonObject(with: $0, options: []) }
            DispatchQueue.main.async {
                if let o = obj, code < 400 { done(.success(o)) } else {
                    done(.failure(Decipher.err("BotGuard \(method): " + (code > 0 ? "HTTP \(code)" : (error?.localizedDescription ?? "?")))))
                }
            }
        }.resume()
    }

    // MARK: Page

    private static let page = """
    <!DOCTYPE html><html><head><meta charset="utf-8"></head><body><script>
    function send(o){try{window.webkit.messageHandlers.bg.postMessage(o)}catch(e){}}
    function dbg(m){send({t:'dbg',m:String(m)})}
    window.onerror=function(m,u,l){dbg('onerror '+m+' @'+l)};
    send({t:'ready'});
    var bgSignal=null;
    function b64ToU8(s){s=s.replace(/-/g,'+').replace(/_/g,'/');while(s.length%4)s+='=';
      var b=atob(s),u=new Uint8Array(b.length);for(var i=0;i<b.length;i++)u[i]=b.charCodeAt(i);return u}
    function u8ToB64url(u){var s='';for(var i=0;i<u.length;i++)s+=String.fromCharCode(u[i]);
      return btoa(s).replace(/\\+/g,'-').replace(/\\//g,'_')}
    function bgStart(script,program,globalName){
      try{
        (0,eval)(script);
        var vm=window[globalName];
        dbg('Skript geladen, VM '+(typeof vm)+(vm?' a='+typeof vm.a:''));
        if(!vm||!vm.a){send({t:'err',m:'VM fehlt ('+globalName+')'});return}
        var fns=null;
        var cb=function(a,b,c,d){fns={snap:a,shut:b,pass:c,cam:d}};
        var ret=vm.a(program,cb,true,undefined,function(){},[[],[]]);
        dbg('vm.a fertig, Rückgabe '+(Array.isArray(ret)?'Liste '+ret.length:typeof ret)+', Funktionen '+(fns?Object.keys(fns).filter(function(k){return typeof fns[k]==='function'}).join(','):'keine'));
        var tries=0;
        var wait=function(){
          if(fns&&fns.snap){
            var out=[];
            dbg('Snapshot startet nach '+tries+' Versuchen');
            fns.snap(function(r){bgSignal=out;dbg('Snapshot fertig, Länge '+(r?r.length:0)+', Signal '+out.length);send({t:'snap',r:r})},[undefined,undefined,out,undefined]);
          }else if(++tries<200){setTimeout(wait,50)}else{send({t:'err',m:'keine VM-Funktionen'})}
        };
        wait();
      }catch(e){send({t:'err',m:'Start: '+e})}
    }
    function bgMint(token,ids){
      try{
        if(!bgSignal||typeof bgSignal[0]!=='function'){send({t:'err',m:'kein Minter'});return}
        Promise.resolve(bgSignal[0](b64ToU8(token))).then(function(mint){
          if(typeof mint!=='function'){send({t:'err',m:'Minter ist keine Funktion'});return}
          var out={},left=ids.length;
          ids.forEach(function(id){
            Promise.resolve(mint(new TextEncoder().encode(id))).then(function(bytes){
              if(!bytes){send({t:'err',m:'leeres Token'});return}
              out[id]=u8ToB64url(bytes);
              if(--left===0)send({t:'mint',r:out});
            },function(e){send({t:'err',m:'Mint: '+e})});
          });
        },function(e){send({t:'err',m:'Minter: '+e})});
      }catch(e){send({t:'err',m:'Mint: '+e})}
    }
    </script></body></html>
    """
}

private final class WeakBGHandler: NSObject, WKScriptMessageHandler {
    weak var target: BotGuard?

    init(_ t: BotGuard) {
        target = t
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(userContentController, didReceive: message)
    }
}
