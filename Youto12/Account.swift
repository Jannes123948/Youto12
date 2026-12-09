import UIKit
import WebKit
import Security
import CommonCrypto

extension Notification.Name {
    static let accountChanged = Notification.Name("Youto12.accountChanged")
}

/// Small Keychain wrapper (the session cookies do not belong in UserDefaults).
enum Keychain {
    private static func query(_ key: String) -> [String: Any] {
        return [kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: "Youto12",
                kSecAttrAccount as String: key]
    }

    static func set(_ value: String?, for key: String) {
        SecItemDelete(query(key) as CFDictionary)
        guard let v = value else { return }
        var add = query(key)
        add[kSecValueData as String] = Data(v.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(add as CFDictionary, nil)
    }

    static func get(_ key: String) -> String? {
        var q = query(key)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
}

/// YouTube login via the session cookies of the web login (no password is stored in the app).
enum Account {
    private static var cached: String?
    private static var loaded = false

    static var cookieHeader: String? {
        if !loaded {
            cached = Keychain.get("cookies")
            loaded = true
        }
        return cached
    }

    static var name: String? {
        get { return UserDefaults.standard.string(forKey: "accountName") }
        set { UserDefaults.standard.set(newValue, forKey: "accountName") }
    }

    static var isLoggedIn: Bool {
        return cookieValue("SAPISID") != nil || cookieValue("__Secure-3PAPISID") != nil
    }

    static func save(cookieHeader header: String) {
        Keychain.set(header, for: "cookies")
        cached = header
        loaded = true
        NotificationCenter.default.post(name: .accountChanged, object: nil)
    }

    static func logout() {
        Keychain.set(nil, for: "cookies")
        cached = nil
        loaded = true
        name = nil
        let store = WKWebsiteDataStore.default()
        store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: Date(timeIntervalSince1970: 0)) {}
        NotificationCenter.default.post(name: .accountChanged, object: nil)
    }

    static func cookieValue(_ name: String) -> String? {
        guard let header = cookieHeader else { return nil }
        for part in header.components(separatedBy: ";") {
            let kv = part.trimmingCharacters(in: .whitespaces)
            guard let eq = kv.firstIndex(of: "=") else { continue }
            if kv[..<eq] == name { return String(kv[kv.index(after: eq)...]) }
        }
        return nil
    }

    /// Header for logged-in InnerTube requests (SAPISIDHASH as on youtube.com).
    static func authHeaders() -> [String: String] {
        guard let cookie = cookieHeader, isLoggedIn else { return [:] }
        let ts = Int(Date().timeIntervalSince1970)
        let origin = "https://www.youtube.com"
        func hash(_ secret: String) -> String { return "\(ts)_" + sha1("\(ts) \(secret) \(origin)") }
        var parts: [String] = []
        if let s = cookieValue("SAPISID") ?? cookieValue("__Secure-3PAPISID") { parts.append("SAPISIDHASH " + hash(s)) }
        if let s = cookieValue("__Secure-1PAPISID") { parts.append("SAPISID1PHASH " + hash(s)) }
        if let s = cookieValue("__Secure-3PAPISID") { parts.append("SAPISID3PHASH " + hash(s)) }
        return ["Cookie": cookie,
                "Authorization": parts.joined(separator: " "),
                "X-Origin": origin,
                "Origin": origin,
                "Referer": origin + "/",
                "X-Goog-AuthUser": "0"]
    }

    private static func sha1(_ s: String) -> String {
        let bytes = Array(s.utf8)
        var digest = [UInt8](repeating: 0, count: Int(CC_SHA1_DIGEST_LENGTH))
        _ = CC_SHA1(bytes, CC_LONG(bytes.count), &digest)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    /// Cookie header from a pasted string ("a=b; c=d" or Netscape cookies.txt).
    static func parseCookies(_ text: String) -> String? {
        var pairs: [(String, String)] = []
        let lines = text.components(separatedBy: .newlines)
        if lines.contains(where: { $0.components(separatedBy: "\t").count >= 7 }) {
            for l in lines where !l.hasPrefix("#") || l.hasPrefix("#HttpOnly_") {
                let f = l.components(separatedBy: "\t")
                guard f.count >= 7, f[0].contains("youtube.com") else { continue }
                pairs.append((f[5], f[6].trimmingCharacters(in: .whitespacesAndNewlines)))
            }
        } else {
            var t = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if t.lowercased().hasPrefix("cookie:") { t = String(t.dropFirst(7)) }
            for part in t.components(separatedBy: ";") {
                let kv = part.trimmingCharacters(in: .whitespaces)
                guard let eq = kv.firstIndex(of: "="), eq != kv.startIndex else { continue }
                pairs.append((String(kv[..<eq]), String(kv[kv.index(after: eq)...])))
            }
        }
        var seen = Set<String>()
        let unique = pairs.filter { seen.insert($0.0).inserted }
        let header = unique.map { "\($0.0)=\($0.1)" }.joined(separator: "; ")
        return header.contains("SAPISID") ? header : nil
    }
}

/// Google sign-in in an in-app browser. As soon as the YouTube session cookies exist, they are taken over.
final class LoginViewController: UIViewController, WKNavigationDelegate {
    var onFinish: ((Bool) -> Void)?
    private var web: WKWebView!
    private var finished = false

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Mit Google anmelden"
        view.backgroundColor = .white
        navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .cancel, target: self, action: #selector(cancel))
        navigationItem.rightBarButtonItems = [
            UIBarButtonItem(title: "Fertig", style: .done, target: self, action: #selector(checkNow)),
            UIBarButtonItem(title: "Ansicht", style: .plain, target: self, action: #selector(switchAgent))
        ]

        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = WKWebsiteDataStore.default()
        web = WKWebView(frame: .zero, configuration: cfg)
        web.customUserAgent = LoginViewController.agents[agentIndex].1
        web.navigationDelegate = self
        web.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(web)
        NSLayoutConstraint.activate([
            web.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            web.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            web.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            web.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
        web.load(URLRequest(url: LoginViewController.start))
    }

    private static let start = URL(string: "https://accounts.google.com/ServiceLogin?service=youtube&hl=de&continue=https%3A%2F%2Fwww.youtube.com%2Fsignin%3Faction_handle_signin%3Dtrue%26next%3D%252F")!

    /// Browser identities for the sign-in page. Pretending to be a new Safari on the old iOS 12 WebKit made
    /// Google's page reset itself (the e-mail vanished after "Next"), so the real iOS version comes first.
    private static let agents: [(String, String)] = {
        let ver = UIDevice.current.systemVersion
        let major = ver.components(separatedBy: ".").first ?? "12"
        let safari = major == "12" ? "12.1.2" : "\(major).0"
        let os = ver.replacingOccurrences(of: ".", with: "_")
        return [
            ("iPhone-Safari", "Mozilla/5.0 (iPhone; CPU iPhone OS \(os) like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/\(safari) Mobile/15E148 Safari/604.1"),
            ("PC (Firefox)", "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:128.0) Gecko/20100101 Firefox/128.0"),
            ("Mac-Safari", "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_14_6) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/12.1.2 Safari/605.1.15")
        ]
    }()

    private static var savedAgent: Int {
        get { return min(max(0, UserDefaults.standard.integer(forKey: "loginAgent")), agents.count - 1) }
        set { UserDefaults.standard.set(newValue, forKey: "loginAgent") }
    }

    private var agentIndex = LoginViewController.savedAgent

    /// If the sign-in page does not continue, try the next browser identity.
    @objc private func switchAgent() {
        agentIndex = (agentIndex + 1) % LoginViewController.agents.count
        LoginViewController.savedAgent = agentIndex
        web.customUserAgent = LoginViewController.agents[agentIndex].1
        web.load(URLRequest(url: LoginViewController.start))
        showAlert("Ansicht: \(LoginViewController.agents[agentIndex].0)",
                  "Die Anmeldeseite wird neu geladen. Klappt es nicht, tippe noch einmal auf „Ansicht“ oder nutze in den Einstellungen „Cookies einfügen“.")
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if webView.url?.host?.contains("youtube.com") == true { collectCookies(manual: false) }
    }

    @objc private func checkNow() {
        collectCookies(manual: true)
    }

    @objc private func cancel() {
        finish(false)
    }

    private func collectCookies(manual: Bool) {
        WKWebsiteDataStore.default().httpCookieStore.getAllCookies { [weak self] cookies in
            guard let self = self, !self.finished else { return }
            let yt = cookies.filter { $0.domain.hasSuffix("youtube.com") }
            guard yt.contains(where: { $0.name == "SAPISID" || $0.name == "__Secure-3PAPISID" }) else {
                if manual {
                    self.showAlert("Noch nicht angemeldet", "Bitte melde dich zuerst vollständig an, bis YouTube geladen ist.")
                }
                return
            }
            var seen = Set<String>()
            let header = yt.filter { seen.insert($0.name).inserted }.map { "\($0.name)=\($0.value)" }.joined(separator: "; ")
            Account.save(cookieHeader: header)
            self.finish(true)
        }
    }

    private func finish(_ ok: Bool) {
        guard !finished else { return }
        finished = true
        dismiss(animated: true) { [onFinish] in onFinish?(ok) }
    }
}

extension UIViewController {
    /// Weg ③ only works with the Google account: ask before switching to it
    func confirmGoogleAccount(then go: @escaping () -> Void) {
        let a = UIAlertController(title: "Weg ③ braucht dein Google-Konto",
                                  message: "Bist du in Youto12 bei deinem Google-Konto angemeldet?",
                                  preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Nein", style: .cancel) { [weak self] _ in
            self?.offerGoogleLogin(notice: nil, then: go)
        })
        a.addAction(UIAlertAction(title: "Ja", style: .default) { [weak self] _ in
            if Account.isLoggedIn {
                go()
            } else {
                self?.offerGoogleLogin(notice: "Die App findet keine Anmeldung.", then: go)
            }
        })
        present(a, animated: true, completion: nil)
    }

    private func offerGoogleLogin(notice: String?, then go: @escaping () -> Void) {
        let text = [notice, "Ohne Anmeldung liefert YouTube bei Weg ③ keine Videos (nur 403 oder „kein HLS“)."]
            .compactMap { $0 }.joined(separator: "\n\n")
        let a = UIAlertController(title: "Jetzt anmelden?", message: text, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Abbrechen", style: .cancel, handler: nil))
        a.addAction(UIAlertAction(title: "Mit Google anmelden", style: .default) { [weak self] _ in
            let vc = LoginViewController()
            vc.onFinish = { ok in if ok { go() } }
            let nav = UINavigationController(rootViewController: vc)
            nav.navigationBar.barStyle = .default
            nav.navigationBar.tintColor = Theme.accent
            nav.navigationBar.titleTextAttributes = [NSAttributedString.Key.foregroundColor: UIColor.black]
            self?.present(nav, animated: true, completion: nil)
        })
        present(a, animated: true, completion: nil)
    }
}
