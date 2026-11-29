import UIKit

enum Theme {
    static let bg = UIColor(white: 0.07, alpha: 1)
    static let card = UIColor(white: 0.14, alpha: 1)
    static let separator = UIColor(white: 0.2, alpha: 1)
    static let text = UIColor.white
    static let secondary = UIColor(white: 0.62, alpha: 1)
    static let accent = UIColor(red: 1.0, green: 0.17, blue: 0.17, alpha: 1)
    static let sheet = UIColor(white: 0.16, alpha: 1)

    /// Rounded button sized to its text (no truncation).
    static func chip(_ b: UIButton, _ title: String, light: Bool = false) {
        b.setTitle(title, for: .normal)
        b.titleLabel?.font = UIFont.systemFont(ofSize: 14, weight: .semibold)
        b.setTitleColor(light ? .black : .white, for: .normal)
        b.backgroundColor = light ? .white : card
        b.layer.cornerRadius = 17
        b.contentEdgeInsets = UIEdgeInsets(top: 0, left: 14, bottom: 0, right: 14)
        b.setContentCompressionResistancePriority(.required, for: .horizontal)
        b.setContentHuggingPriority(.required, for: .horizontal)
    }

    static func apply() {
        let nb = UINavigationBar.appearance()
        nb.barStyle = .black
        nb.tintColor = .white
        nb.titleTextAttributes = [NSAttributedString.Key.foregroundColor: UIColor.white]
        let tb = UITabBar.appearance()
        tb.barStyle = .black
        tb.tintColor = accent
        UISwitch.appearance().onTintColor = accent
        UISegmentedControl.appearance().tintColor = .white
    }

    static func styleTable(_ t: UITableView) {
        t.backgroundColor = bg
        t.separatorColor = separator
        t.indicatorStyle = .white
        t.tableFooterView = UIView()
        t.keyboardDismissMode = .onDrag
    }

    static func selectionView() -> UIView {
        let v = UIView()
        v.backgroundColor = card
        return v
    }

    static func pill(_ b: UIButton, title: String, filled: Bool) {
        b.setTitle(title, for: .normal)
        b.titleLabel?.font = UIFont.systemFont(ofSize: 14, weight: .semibold)
        b.setTitleColor(.white, for: .normal)
        b.backgroundColor = filled ? accent : card
        b.layer.cornerRadius = 8
        b.contentEdgeInsets = UIEdgeInsets(top: 7, left: 14, bottom: 7, right: 14)
    }
}

extension UIViewController {
    /// Shorts open in the vertical Shorts player (with all shorts in the list), everything else in the normal player.
    func openVideo(_ v: Video, in list: [Video]? = nil) {
        if v.isShort == true {
            var shorts = (list ?? [v]).filter { $0.isShort == true }
            if shorts.isEmpty { shorts = [v] }
            let start = shorts.firstIndex(where: { $0.videoId == v.videoId }) ?? 0
            navigationController?.pushViewController(ShortsViewController(videos: shorts, start: start), animated: true)
        } else {
            MainTabBarController.shared?.play(v)
        }
    }

    func openChannel(id: String, name: String) {
        navigationController?.pushViewController(ChannelViewController(channelId: id, name: name), animated: true)
    }

    func showAlert(_ title: String, _ message: String?) {
        let a = UIAlertController(title: title, message: message, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "OK", style: .default, handler: nil))
        present(a, animated: true, completion: nil)
    }

    /// Action Sheets brauchen auf dem iPad eine Quelle für das Popover.
    func presentSheet(_ sheet: UIAlertController, from source: UIView?) {
        if let pop = sheet.popoverPresentationController {
            let src = source ?? view!
            pop.sourceView = src
            pop.sourceRect = src.bounds
        }
        present(sheet, animated: true, completion: nil)
    }
}
