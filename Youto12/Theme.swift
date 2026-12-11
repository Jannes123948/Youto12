import UIKit

enum Theme {
    /// dark or light (Einstellungen → Darstellung). Automatic = like iOS (from iOS 13; iOS 12 has no dark mode → dark)
    private(set) static var dark = true

    /// what the setting wants now
    static var wantsDark: Bool {
        switch Settings.appearance {
        case "light": return false
        case "dark": return true
        default:
            if #available(iOS 13.0, *) { return UIScreen.main.traitCollection.userInterfaceStyle != .light }
            return true
        }
    }

    static func refresh() { dark = wantsDark }

    static var bg: UIColor { return dark ? UIColor(white: 0.07, alpha: 1) : .white }
    static var card: UIColor { return dark ? UIColor(white: 0.14, alpha: 1) : UIColor(white: 0.94, alpha: 1) }
    static var separator: UIColor { return dark ? UIColor(white: 0.2, alpha: 1) : UIColor(white: 0.87, alpha: 1) }
    static var text: UIColor { return dark ? .white : UIColor(white: 0.06, alpha: 1) }
    static var secondary: UIColor { return dark ? UIColor(white: 0.62, alpha: 1) : UIColor(white: 0.4, alpha: 1) }
    static let accent = UIColor(red: 1.0, green: 0.17, blue: 0.17, alpha: 1)
    static var sheet: UIColor { return dark ? UIColor(white: 0.16, alpha: 1) : .white }
    static var barStyle: UIBarStyle { return dark ? .black : .default }
    static var keyboard: UIKeyboardAppearance { return dark ? .dark : .light }
    static var indicator: UIScrollView.IndicatorStyle { return dark ? .white : .black }
    static var statusBar: UIStatusBarStyle {
        if dark { return .lightContent }
        if #available(iOS 13.0, *) { return .darkContent }
        return .default
    }

    /// Rounded button sized to its text (no truncation); `light` = highlighted (filled with the text color),
    /// `icon` = drawn symbol in front of the text.
    static func chip(_ b: UIButton, _ title: String, light: Bool = false, icon: UIImage? = nil) {
        b.setTitle(title, for: .normal)
        b.titleLabel?.font = UIFont.systemFont(ofSize: 14, weight: .semibold)
        let fg = light ? bg : text
        b.setTitleColor(fg, for: .normal)
        b.setImage(icon, for: .normal)
        b.tintColor = fg
        b.imageEdgeInsets = icon == nil ? .zero : UIEdgeInsets(top: 0, left: -4, bottom: 0, right: 4)
        b.backgroundColor = light ? text : card
        b.layer.cornerRadius = 17
        b.contentEdgeInsets = UIEdgeInsets(top: 0, left: icon == nil ? 14 : 18, bottom: 0, right: 14)
        b.setContentCompressionResistancePriority(.required, for: .horizontal)
        b.setContentHuggingPriority(.required, for: .horizontal)
    }

    static func apply() {
        let nb = UINavigationBar.appearance()
        nb.barStyle = barStyle
        nb.tintColor = text
        nb.titleTextAttributes = [NSAttributedString.Key.foregroundColor: text]
        let tb = UITabBar.appearance()
        tb.barStyle = barStyle
        tb.tintColor = accent
        UISwitch.appearance().onTintColor = accent
        UISegmentedControl.appearance().tintColor = text
    }

    static func styleTable(_ t: UITableView) {
        t.backgroundColor = bg
        t.separatorColor = separator
        t.indicatorStyle = indicator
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
        b.setTitleColor(filled ? .white : text, for: .normal)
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
