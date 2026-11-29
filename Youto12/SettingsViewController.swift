import UIKit

final class SettingsViewController: UITableViewController {
    private enum Row {
        case instance, pickInstance, testInstance, proxy
        case quality, background
        case region, saveHistory, clearSearches, clearHistory
        case version
    }

    private let sections: [(title: String, rows: [Row], footer: String?)] = [
        ("Invidious-Instanz", [.instance, .pickInstance, .testInstance, .proxy],
         "Youto12 holt alle Daten über eine Invidious-Instanz. Funktioniert eine nicht, wähle einfach eine andere. „Über Instanz streamen“ leitet die Videos durch die Instanz – meist nötig, weil YouTube-Links an deren IP gebunden sind."),
        ("Wiedergabe", [.quality, .background],
         "Hintergrund-Wiedergabe: Der Ton läuft weiter, wenn du die App verlässt oder das Gerät sperrst. Bild-in-Bild gibt es unter iOS 12 nur auf dem iPad."),
        ("Inhalte", [.region, .saveHistory, .clearSearches, .clearHistory], nil),
        ("Info", [.version],
         "Abos, Verlauf und Favoriten werden nur auf diesem Gerät gespeichert – es wird kein Google-Konto benutzt.")
    ]

    init() {
        super.init(style: .grouped)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.backgroundColor = Theme.bg
        tableView.separatorColor = Theme.separator
        tableView.indicatorStyle = .white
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
        cell.selectedBackgroundView = { let v = UIView(); v.backgroundColor = UIColor(white: 0.22, alpha: 1); return v }()
        cell.textLabel?.textColor = Theme.text
        cell.detailTextLabel?.textColor = Theme.secondary
        switch sections[indexPath.section].rows[indexPath.row] {
        case .instance:
            cell.textLabel?.text = "Instanz"
            cell.detailTextLabel?.text = Settings.instance.replacingOccurrences(of: "https://", with: "")
            cell.accessoryType = .disclosureIndicator
        case .pickInstance:
            cell.textLabel?.text = "Aus öffentlicher Liste wählen"
            cell.accessoryType = .disclosureIndicator
        case .testInstance:
            cell.textLabel?.text = "Verbindung testen"
            cell.textLabel?.textColor = Theme.accent
        case .proxy:
            cell.textLabel?.text = "Über Instanz streamen"
            cell.accessoryView = makeSwitch(Settings.proxy, tag: 1)
            cell.selectionStyle = .none
        case .quality:
            cell.textLabel?.text = "Standard-Qualität"
            cell.detailTextLabel?.text = Settings.quality.title
            cell.accessoryType = .disclosureIndicator
        case .background:
            cell.textLabel?.text = "Hintergrund-Wiedergabe"
            cell.accessoryView = makeSwitch(Settings.backgroundAudio, tag: 2)
            cell.selectionStyle = .none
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
        case 1: Settings.proxy = s.isOn
        case 2: Settings.backgroundAudio = s.isOn
        case 3: Settings.saveHistory = s.isOn
        default: break
        }
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let cell = tableView.cellForRow(at: indexPath)
        switch sections[indexPath.section].rows[indexPath.row] {
        case .instance: editInstance()
        case .pickInstance: navigationController?.pushViewController(InstancePickerViewController(), animated: true)
        case .testInstance: testInstance(Settings.instance)
        case .quality: chooseQuality(cell)
        case .region: chooseRegion(cell)
        case .clearSearches: confirm("Suchverlauf löschen?") { Store.shared.clearSearches() }
        case .clearHistory: confirm("Wiedergabeverlauf löschen?") { Store.shared.clearHistory() }
        default: break
        }
    }

    private func editInstance() {
        let a = UIAlertController(title: "Invidious-Instanz",
                                  message: "Adresse einer Invidious-Instanz mit aktivierter API, z. B. https://inv.nadeko.net",
                                  preferredStyle: .alert)
        a.addTextField { tf in
            tf.text = Settings.instance
            tf.keyboardType = .URL
            tf.autocapitalizationType = .none
            tf.autocorrectionType = .no
            tf.clearButtonMode = .whileEditing
            tf.keyboardAppearance = .dark
        }
        a.addAction(UIAlertAction(title: "Abbrechen", style: .cancel, handler: nil))
        a.addAction(UIAlertAction(title: "Standard", style: .default) { [weak self] _ in
            Settings.instance = Settings.defaultInstance
            self?.tableView.reloadData()
        })
        a.addAction(UIAlertAction(title: "Speichern & testen", style: .default) { [weak self, weak a] _ in
            Settings.instance = a?.textFields?.first?.text ?? ""
            self?.tableView.reloadData()
            self?.testInstance(Settings.instance)
        })
        present(a, animated: true, completion: nil)
    }

    private func testInstance(_ base: String) {
        let wait = UIAlertController(title: "Teste Verbindung …", message: base, preferredStyle: .alert)
        present(wait, animated: true, completion: nil)
        Invidious.shared.test(base: base) { [weak self] ok, text in
            wait.dismiss(animated: true) {
                self?.showAlert(ok ? "✓ Verbindung OK" : "Fehler", text)
            }
        }
    }

    private func chooseQuality(_ source: UIView?) {
        let sheet = UIAlertController(title: "Standard-Qualität", message: "Im Video kannst du jederzeit wechseln.", preferredStyle: .actionSheet)
        for q in Quality.allCases {
            let mark = q == Settings.quality ? "✓ " : ""
            sheet.addAction(UIAlertAction(title: mark + q.title, style: .default) { [weak self] _ in
                Settings.quality = q
                self?.tableView.reloadData()
            })
        }
        sheet.addAction(UIAlertAction(title: "Abbrechen", style: .cancel, handler: nil))
        presentSheet(sheet, from: source)
    }

    private func chooseRegion(_ source: UIView?) {
        let sheet = UIAlertController(title: "Region", message: "Für Trends und Suchergebnisse.", preferredStyle: .actionSheet)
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

    private func confirm(_ title: String, _ action: @escaping () -> Void) {
        let a = UIAlertController(title: title, message: nil, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Abbrechen", style: .cancel, handler: nil))
        a.addAction(UIAlertAction(title: "Löschen", style: .destructive) { _ in action() })
        present(a, animated: true, completion: nil)
    }
}

/// Liste öffentlicher Instanzen von api.invidious.io.
final class InstancePickerViewController: UITableViewController {
    private var instances: [String] = []
    private var message: String? = "Lade Liste …"

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Öffentliche Instanzen"
        Theme.styleTable(tableView)
        Invidious.shared.publicInstances { [weak self] r in
            guard let self = self else { return }
            switch r {
            case .success(let list):
                self.instances = list
                self.message = list.isEmpty ? "Keine Instanzen mit aktivierter API gefunden." : nil
            case .failure(let e):
                self.message = "Liste konnte nicht geladen werden: \(e.localizedDescription)"
            }
            self.tableView.backgroundView = self.message.map { MessageView(message: $0, loading: false) }
            self.tableView.reloadData()
        }
        tableView.backgroundView = MessageView(message: nil, loading: true)
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return instances.count
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        let uri = instances[indexPath.row]
        cell.backgroundColor = Theme.bg
        cell.selectedBackgroundView = Theme.selectionView()
        cell.textLabel?.textColor = Theme.text
        cell.textLabel?.text = uri.replacingOccurrences(of: "https://", with: "")
        cell.tintColor = Theme.accent
        cell.accessoryType = uri == Settings.instance ? .checkmark : .none
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let uri = instances[indexPath.row]
        let wait = UIAlertController(title: "Teste Instanz …", message: uri, preferredStyle: .alert)
        present(wait, animated: true, completion: nil)
        Invidious.shared.test(base: uri) { [weak self] ok, text in
            wait.dismiss(animated: true) {
                guard let self = self else { return }
                let a = UIAlertController(title: ok ? "✓ Funktioniert" : "Problem", message: text, preferredStyle: .alert)
                a.addAction(UIAlertAction(title: "Abbrechen", style: .cancel, handler: nil))
                a.addAction(UIAlertAction(title: "Diese verwenden", style: .default) { _ in
                    Settings.instance = uri
                    self.navigationController?.popViewController(animated: true)
                })
                self.present(a, animated: true, completion: nil)
            }
        }
    }
}
