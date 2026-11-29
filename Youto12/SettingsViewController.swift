import UIKit

final class SettingsViewController: UITableViewController {
    private enum Row {
        case quality, background
        case region, saveHistory, clearSearches, clearHistory
        case version
    }

    private let sections: [(title: String, rows: [Row], footer: String?)] = [
        ("Wiedergabe", [.quality, .background],
         "Hintergrund-Wiedergabe: Der Ton läuft weiter, wenn du die App verlässt oder das Gerät sperrst. Bild-in-Bild gibt es unter iOS 12 nur auf dem iPad."),
        ("Inhalte", [.region, .saveHistory, .clearSearches, .clearHistory],
         "„Für dich“ auf der Startseite basiert auf deinem Verlauf."),
        ("Info", [.version],
         "Youto12 lädt alles direkt von YouTube, ohne Google-Konto. Abos, Verlauf und Favoriten werden nur auf diesem Gerät gespeichert.")
    ]

    init() {
        super.init(style: .grouped)
        title = "Einstellungen"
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
        let sel = UIView()
        sel.backgroundColor = UIColor(white: 0.22, alpha: 1)
        cell.selectedBackgroundView = sel
        cell.textLabel?.textColor = Theme.text
        cell.detailTextLabel?.textColor = Theme.secondary
        switch sections[indexPath.section].rows[indexPath.row] {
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
        case 2: Settings.backgroundAudio = s.isOn
        case 3: Settings.saveHistory = s.isOn
        default: break
        }
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let cell = tableView.cellForRow(at: indexPath)
        switch sections[indexPath.section].rows[indexPath.row] {
        case .quality: chooseQuality(cell)
        case .region: chooseRegion(cell)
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
                self?.tableView.reloadData()
            })
        }
        sheet.addAction(UIAlertAction(title: "Abbrechen", style: .cancel, handler: nil))
        presentSheet(sheet, from: source)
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

    private func confirm(_ title: String, _ action: @escaping () -> Void) {
        let a = UIAlertController(title: title, message: nil, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Abbrechen", style: .cancel, handler: nil))
        a.addAction(UIAlertAction(title: "Löschen", style: .destructive) { _ in action() })
        present(a, animated: true, completion: nil)
    }
}
