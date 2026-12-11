import UIKit

final class SettingsViewController: UITableViewController {
    private enum Row {
        case login, pasteCookies, account, importSubs, logout
        case quality, background, streamSource, server, audioLanguage, downloadSource, poCheck, ownPlayer, autoRotate, appearance
        case region, saveHistory, clearSearches, clearHistory
        case version
    }

    private var sections: [(title: String, rows: [Row], footer: String?)] {
        let account: (title: String, rows: [Row], footer: String?) = Account.isLoggedIn
            ? ("YouTube-Konto", [.account, .importSubs, .logout],
               "Angemeldet: Startseite „Für dich“ und Shorts „Entdecken“ sind personalisiert. Die Sitzung liegt verschlüsselt im iOS-Schlüsselbund; dein Passwort wird nicht gespeichert.")
            : ("YouTube-Konto", [.login, .pasteCookies],
               "Optional: Mit Anmeldung bekommst du personalisierte Videos und Shorts und kannst deine YouTube-Abos importieren. Klappt die Anmeldung im App-Fenster nicht, kannst du alternativ Cookies einfügen (z. B. aus einem Desktop-Browser).")
        return [account] + baseSections
    }

    private let baseSections: [(title: String, rows: [Row], footer: String?)] = [
        ("Downloads", [.downloadSource],
         "Automatisch: zuerst ③ (angemeldet), sonst Android-VR, dein Server (④), Android (nur bei kurzen Videos vollständig). Android-VR und ④ ergeben eine MP4-Datei (auch in der Dateien-App), ③ ein Offline-Paket, das nur in Youto12 abspielt. Musikvideos lehnt Android-VR oft ab – dann hilft ③."),
        ("Wiedergabe", [.ownPlayer, .autoRotate, .quality, .audioLanguage, .background, .streamSource, .poCheck, .server],
         "Die im Video unter ⚙ gewählte Qualität wird für die nächsten Videos gemerkt. Hintergrund-Wiedergabe: Der Ton läuft weiter, wenn du die App verlässt oder das Gerät sperrst.\n\nWiedergabe-Weg (auch im Video unter ⚙ umschaltbar):\n① Web-Player: YouTubes eigener Player, kein Abbruch bei 1:02, aber ohne Hintergrund-Wiedergabe und Qualitätswahl.\n② TV-Client: entschlüsselt die Signaturen selbst, kein PO-Token nötig (Test).\n③ PO-Token: lässt YouTubes Bot-Prüfung laufen und hängt das Token an die Streams (Test).\n④ Eigener Server: Invidious auf deinem PC/Raspberry Pi, z. B. http://192.168.1.20:3000.\n\nYouto12-Player: eigene Steuerung (⌄, CC, ⚙, ⏮ ▶︎ ⏭, Vollbild mit Aktionen). Aus = Apples iOS-Player (erscheint unter iOS 27 nicht). Gilt ab dem nächsten Video. Vollbild beim Drehen: quer drehen öffnet das Vollbild, hochkant drehen verlässt es (aus = nur über den Knopf).\n\n③: Qualitätsstufen prüfen – an: vor dem Start wird jede Stufe bei YouTube geprüft, abgelehnte fallen weg (sicherer, aber ein paar Sekunden langsamer). Aus: startet sofort; lehnt YouTube beim Abspielen ab, lädt die App mit Token neu."),
        ("Darstellung", [.appearance],
         "Automatisch folgt dem Hell/Dunkel-Modus von iOS (ab iOS 13; unter iOS 12 dunkel). Beim Umschalten wird ein offenes Video geschlossen."),
        ("Inhalte", [.region, .saveHistory, .clearSearches, .clearHistory],
         "Ohne Anmeldung basiert „Für dich“ auf der Startseite auf deinem Verlauf."),
        ("Info", [.version],
         "Youto12 lädt alles direkt von YouTube. Abos, Verlauf und Favoriten der App werden nur auf diesem Gerät gespeichert.")
    ]

    init() {
        super.init(style: .grouped)
        title = "Einstellungen"
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        NotificationCenter.default.addObserver(self, selector: #selector(accountChanged), name: .accountChanged, object: nil)
        tableView.backgroundColor = Theme.bg
        tableView.separatorColor = Theme.separator
        tableView.indicatorStyle = Theme.indicator
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        tableView.reloadData()
    }

    override func numberOfSections(in tableView: UITableView) -> Int { return sections.count }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return sections[section].rows.count
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        return sections[section].title
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        return sections[section].footer
    }

    override func tableView(_ tableView: UITableView, willDisplayHeaderView view: UIView, forSection section: Int) {
        (view as? UITableViewHeaderFooterView)?.textLabel?.textColor = Theme.secondary
    }

    override func tableView(_ tableView: UITableView, willDisplayFooterView view: UIView, forSection section: Int) {
        (view as? UITableViewHeaderFooterView)?.textLabel?.textColor = UIColor(white: 0.5, alpha: 1)
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .value1, reuseIdentifier: nil)
        cell.backgroundColor = Theme.card
        let sel = UIView()
        sel.backgroundColor = Theme.separator
        cell.selectedBackgroundView = sel
        cell.textLabel?.textColor = Theme.text
        cell.detailTextLabel?.textColor = Theme.secondary
        switch sections[indexPath.section].rows[indexPath.row] {
        case .login:
            cell.textLabel?.text = "Mit Google anmelden"
            cell.textLabel?.textColor = Theme.accent
        case .pasteCookies:
            cell.textLabel?.text = "Cookies einfügen (Alternative)"
            cell.accessoryType = .disclosureIndicator
        case .account:
            cell.textLabel?.text = "Angemeldet"
            cell.detailTextLabel?.text = Account.name ?? "YouTube"
            cell.selectionStyle = .none
        case .importSubs:
            cell.textLabel?.text = "Abos von YouTube übernehmen"
            cell.textLabel?.textColor = Theme.accent
        case .logout:
            cell.textLabel?.text = "Abmelden"
            cell.textLabel?.textColor = Theme.accent
        case .quality:
            cell.textLabel?.text = "Standard-Qualität"
            cell.detailTextLabel?.text = Settings.lastQualityLabel ?? Settings.quality.title
            cell.accessoryType = .disclosureIndicator
        case .streamSource:
            cell.textLabel?.text = "Wiedergabe-Weg"
            cell.detailTextLabel?.text = Settings.streamSource.title
            cell.accessoryType = .disclosureIndicator
        case .downloadSource:
            cell.textLabel?.text = "Download-Quelle"
            cell.detailTextLabel?.text = Settings.downloadSource.title
            cell.accessoryType = .disclosureIndicator
        case .audioLanguage:
            cell.textLabel?.text = "Sprache (Tonspur)"
            cell.detailTextLabel?.text = Settings.audioLanguageTitle
            cell.accessoryType = .disclosureIndicator
        case .server:
            cell.textLabel?.text = "Eigener Server (④)"
            cell.detailTextLabel?.text = Settings.serverURL ?? "–"
            cell.accessoryType = .disclosureIndicator
        case .ownPlayer:
            cell.textLabel?.text = "Youto12-Player (für iOS 27)"
            cell.textLabel?.adjustsFontSizeToFitWidth = true
            cell.accessoryView = makeSwitch(Settings.ownPlayer, tag: 5)
            cell.selectionStyle = .none
        case .autoRotate:
            cell.textLabel?.text = "Vollbild beim Drehen"
            cell.textLabel?.adjustsFontSizeToFitWidth = true
            cell.accessoryView = makeSwitch(Settings.autoRotate, tag: 6)
            cell.selectionStyle = .none
        case .poCheck:
            cell.textLabel?.text = "③: Qualitätsstufen prüfen"
            cell.textLabel?.adjustsFontSizeToFitWidth = true
            cell.accessoryView = makeSwitch(Settings.poCheck, tag: 4)
            cell.selectionStyle = .none
        case .background:
            cell.textLabel?.text = "Hintergrund-Wiedergabe"
            cell.accessoryView = makeSwitch(Settings.backgroundAudio, tag: 2)
            cell.selectionStyle = .none
        case .appearance:
            cell.textLabel?.text = "Hell / Dunkel"
            cell.detailTextLabel?.text = Settings.appearanceTitle
            cell.accessoryType = .disclosureIndicator
        case .region:
            cell.textLabel?.text = "Region"
            cell.detailTextLabel?.text = Settings.regionName
            cell.accessoryType = .disclosureIndicator
        case .saveHistory:
            cell.textLabel?.text = "Verlauf speichern"
            cell.accessoryView = makeSwitch(Settings.saveHistory, tag: 3)
            cell.selectionStyle = .none
        case .clearSearches:
            cell.textLabel?.text = "Suchverlauf löschen"
            cell.textLabel?.textColor = Theme.accent
        case .clearHistory:
            cell.textLabel?.text = "Wiedergabeverlauf löschen"
            cell.textLabel?.textColor = Theme.accent
        case .version:
            let info = Bundle.main.infoDictionary
            let v = info?["CFBundleShortVersionString"] as? String ?? "?"
            let b = info?["CFBundleVersion"] as? String ?? "?"
            cell.textLabel?.text = "Version"
            cell.detailTextLabel?.text = "\(v) (\(b))"
            cell.selectionStyle = .none
        }
        return cell
    }

    private func makeSwitch(_ on: Bool, tag: Int) -> UISwitch {
        let s = UISwitch()
        s.isOn = on
        s.tag = tag
        s.addTarget(self, action: #selector(switchChanged(_:)), for: .valueChanged)
        return s
    }

    @objc private func switchChanged(_ s: UISwitch) {
        switch s.tag {
        case 2: Settings.backgroundAudio = s.isOn
        case 3: Settings.saveHistory = s.isOn
        case 4: Settings.poCheck = s.isOn
        case 5: Settings.ownPlayer = s.isOn
        case 6: Settings.autoRotate = s.isOn
        default: break
        }
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let cell = tableView.cellForRow(at: indexPath)
        switch sections[indexPath.section].rows[indexPath.row] {
        case .login: login()
        case .pasteCookies: pasteCookies()
        case .importSubs: importSubscriptions()
        case .logout: confirm("Abmelden?", button: "Abmelden") { Account.logout() }
        case .quality: chooseQuality(cell)
        case .streamSource: chooseStreamSource()
        case .downloadSource: chooseDownloadSource()
        case .audioLanguage:
            let entries = Settings.audioLanguages.map { l in
                MenuEntry(l.1, checked: l.0 == Settings.audioLanguage) { [weak self] in
                    Settings.audioLanguage = l.0
                    self?.tableView.reloadData()
                }
            }
            presentMenu(entries, title: "Sprache für alle Videos und Shorts (gibt es sie nicht, die Originalsprache)")
        case .server: askServerURL { [weak self] _ in self?.tableView.reloadData() }
        case .region: chooseRegion(cell)
        case .appearance: chooseAppearance()
        case .clearSearches: confirm("Suchverlauf löschen?") { Store.shared.clearSearches() }
        case .clearHistory: confirm("Wiedergabeverlauf löschen?") { Store.shared.clearHistory() }
        default: break
        }
    }

    private func chooseQuality(_ source: UIView?) {
        let sheet = UIAlertController(title: "Standard-Qualität", message: "Im Video kannst du jederzeit wechseln.",
                                      preferredStyle: .actionSheet)
        for q in Quality.allCases {
            let mark = q == Settings.quality ? "✓ " : ""
            sheet.addAction(UIAlertAction(title: mark + q.title, style: .default) { [weak self] _ in
                Settings.quality = q
                Settings.lastQualityLabel = nil
                self?.tableView.reloadData()
            })
        }
        sheet.addAction(UIAlertAction(title: "Abbrechen", style: .cancel, handler: nil))
        presentSheet(sheet, from: source)
    }

    private func chooseDownloadSource() {
        let entries = Settings.DownloadSource.allCases.map { s in
            MenuEntry(s.title, checked: s == Settings.downloadSource) { [weak self] in
                if s == .potoken {
                    self?.confirmGoogleAccount {
                        Settings.downloadSource = s
                        self?.tableView.reloadData()
                    }
                    return
                }
                if s == .server && (Settings.serverURL ?? "").isEmpty {
                    self?.askServerURL { ok in
                        if ok { Settings.downloadSource = s }
                        self?.tableView.reloadData()
                    }
                    return
                }
                Settings.downloadSource = s
                self?.tableView.reloadData()
            }
        }
        presentMenu(entries, title: "Download-Quelle")
    }

    private func chooseStreamSource() {
        let entries = StreamSource.allCases.map { s in
            MenuEntry(s.title, checked: s == Settings.streamSource) { [weak self] in
                if s == .potoken {
                    self?.confirmGoogleAccount {
                        Settings.streamSource = s
                        self?.tableView.reloadData()
                    }
                    return
                }
                if s == .server && (Settings.serverURL ?? "").isEmpty {
                    self?.askServerURL { ok in
                        if ok { Settings.streamSource = s }
                        self?.tableView.reloadData()
                    }
                    return
                }
                Settings.streamSource = s
                self?.tableView.reloadData()
            }
        }
        presentMenu(entries, title: "Wiedergabe-Weg")
    }

    private func chooseAppearance() {
        var list: [MenuEntry] = []
        for (code, name) in Settings.appearances {
            list.append(MenuEntry(name, checked: Settings.appearance == code) {
                guard Settings.appearance != code else { return }
                Settings.appearance = code
                // new colors everywhere: build the screens again, back here
                (UIApplication.shared.delegate as? AppDelegate)?.rebuildUI(openSettings: true)
            })
        }
        presentMenu(list)
    }

    private func chooseRegion(_ source: UIView?) {
        let sheet = UIAlertController(title: "Region", message: "Für Suchergebnisse und beliebte Videos.",
                                      preferredStyle: .actionSheet)
        for (code, name) in Settings.regions {
            let mark = code == Settings.region ? "✓ " : ""
            sheet.addAction(UIAlertAction(title: mark + name, style: .default) { [weak self] _ in
                Settings.region = code
                self?.tableView.reloadData()
            })
        }
        sheet.addAction(UIAlertAction(title: "Abbrechen", style: .cancel, handler: nil))
        presentSheet(sheet, from: source)
    }

    private func confirm(_ title: String, button: String = "Löschen", _ action: @escaping () -> Void) {
        let a = UIAlertController(title: title, message: nil, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Abbrechen", style: .cancel, handler: nil))
        a.addAction(UIAlertAction(title: button, style: .destructive) { _ in action() })
        present(a, animated: true, completion: nil)
    }

    // MARK: Konto

    @objc private func accountChanged() {
        tableView.reloadData()
        if Account.isLoggedIn && Account.name == nil {
            InnerTube.shared.accountName { [weak self] name in
                Account.name = name
                self?.tableView.reloadData()
            }
        }
    }

    private func login() {
        let vc = LoginViewController()
        vc.onFinish = { [weak self] ok in
            guard ok, let self = self else { return }
            self.offerImport()
        }
        let nav = UINavigationController(rootViewController: vc)
        nav.navigationBar.barStyle = .default
        nav.navigationBar.tintColor = Theme.accent
        nav.navigationBar.titleTextAttributes = [NSAttributedString.Key.foregroundColor: UIColor.black]
        present(nav, animated: true, completion: nil)
    }

    private func pasteCookies() {
        let a = UIAlertController(title: "Cookies einfügen",
                                  message: "Füge den Cookie-Header von youtube.com ein (Format „name=wert; name2=wert2“) oder den Inhalt einer cookies.txt. Er muss SAPISID enthalten.",
                                  preferredStyle: .alert)
        a.addTextField { tf in
            tf.placeholder = "SAPISID=…; SID=…; …"
            tf.autocapitalizationType = .none
            tf.autocorrectionType = .no
            tf.keyboardAppearance = Theme.keyboard
            tf.text = UIPasteboard.general.string
        }
        a.addAction(UIAlertAction(title: "Abbrechen", style: .cancel, handler: nil))
        a.addAction(UIAlertAction(title: "Übernehmen", style: .default) { [weak self, weak a] _ in
            guard let header = Account.parseCookies(a?.textFields?.first?.text ?? "") else {
                self?.showAlert("Ungültig", "In den Cookies wurde kein SAPISID gefunden.")
                return
            }
            Account.save(cookieHeader: header)
            self?.offerImport()
        })
        present(a, animated: true, completion: nil)
    }

    private func offerImport() {
        let a = UIAlertController(title: "Angemeldet",
                                  message: "Sollen deine YouTube-Abos in Youto12 übernommen werden?",
                                  preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Später", style: .cancel, handler: nil))
        a.addAction(UIAlertAction(title: "Übernehmen", style: .default) { [weak self] _ in self?.importSubscriptions() })
        present(a, animated: true, completion: nil)
    }

    private func importSubscriptions() {
        let wait = UIAlertController(title: "Lade Abos …", message: nil, preferredStyle: .alert)
        present(wait, animated: true, completion: nil)
        InnerTube.shared.subscribedChannels { [weak self] r in
            wait.dismiss(animated: true) {
                switch r {
                case .success(let list):
                    let refs = list.map { ChannelRef(authorId: $0.authorId, author: $0.author, thumbnail: $0.thumbnail) }
                    let added = Store.shared.addSubscriptions(refs)
                    self?.showAlert("Abos übernommen", "\(list.count) Kanäle gefunden, \(added) neu hinzugefügt.")
                case .failure(let e):
                    self?.showAlert("Fehler", e.localizedDescription)
                }
            }
        }
    }
}

extension UIViewController {
    /// Asks for the address of the own server (Invidious) for Weg ④. `done(true)` when one was saved.
    func askServerURL(done: @escaping (Bool) -> Void) {
        let a = UIAlertController(title: "Eigener Server",
                                  message: "Adresse deiner Invidious-Instanz, z. B. http://192.168.1.20:3000. Der Server lädt die Videos und reicht sie an die App weiter (local=true).",
                                  preferredStyle: .alert)
        a.addTextField { tf in
            tf.text = Settings.serverURL ?? "http://"
            tf.keyboardType = .URL
            tf.autocapitalizationType = .none
            tf.autocorrectionType = .no
            tf.clearButtonMode = .whileEditing
        }
        a.addAction(UIAlertAction(title: "Abbrechen", style: .cancel) { _ in done(false) })
        if Settings.serverURL != nil {
            a.addAction(UIAlertAction(title: "Entfernen", style: .destructive) { _ in
                Settings.serverURL = nil
                if Settings.streamSource == .server { Settings.streamSource = .auto }
                done(false)
            })
        }
        a.addAction(UIAlertAction(title: "Speichern", style: .default) { [weak a] _ in
            var t = (a?.textFields?.first?.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            while t.hasSuffix("/") { t.removeLast() }
            if !t.isEmpty && !t.lowercased().hasPrefix("http") { t = "http://" + t }
            guard let u = URL(string: t), u.host != nil else {
                done(false)
                return
            }
            Settings.serverURL = t
            ServerCheck.refresh()
            done(true)
        })
        present(a, animated: true, completion: nil)
    }
}
