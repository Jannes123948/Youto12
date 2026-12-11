import UIKit
import AVFoundation

@UIApplicationMain
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    private var wentToBackground: Date?

    func applicationDidBecomeActive(_ application: UIApplication) {
        ServerCheck.refresh()           // at home or on the way? (Automatisch: Pi or web player)
        LocalProxy.shared.checkAlive()  // Shorts preloading and own HLS need it
        // back after more than 10 minutes = like a new start: new videos on the start page and in Shorts
        if let t = wentToBackground, Date().timeIntervalSince(t) > 600 {
            NotificationCenter.default.post(name: .feedRefresh, object: nil, userInfo: ["now": true])
        }
        wentToBackground = nil
        // ③ needs BotGuard (hidden web view) and the TV player script: prepare both before the first video
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { InnerTube.shared.warmUpPoToken() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { SubscriptionsViewController.syncFromYouTube() }
        AppDelegate.followSystemAppearance()
    }

    func applicationDidEnterBackground(_ application: UIApplication) {
        wentToBackground = Date()
    }

    /// system dialogs (alerts, keyboard) in the same look; automatic = as iOS
    static func styleWindow(_ w: UIWindow) {
        w.backgroundColor = Theme.bg
        if #available(iOS 13.0, *) {
            w.overrideUserInterfaceStyle = Settings.appearance == "auto" ? .unspecified : (Theme.dark ? .dark : .light)
        }
    }

    /// Light/dark changed: build the screens again with the new colors (an open video is closed).
    /// `openSettings`: back to the settings (the change was made there).
    func rebuildUI(openSettings: Bool) {
        MainTabBarController.shared?.closePlayer()
        Theme.refresh()
        Theme.apply()
        guard let w = window else { return }
        AppDelegate.styleWindow(w)
        let root = MainTabBarController()
        w.rootViewController = root
        if openSettings, let last = root.viewControllers?.last as? UINavigationController {
            root.selectedViewController = last
            last.pushViewController(SettingsViewController(), animated: false)
        }
    }

    /// automatic: iOS switched between light and dark (not while a video is open)
    static func followSystemAppearance() {
        guard Settings.appearance == "auto", Theme.wantsDark != Theme.dark,
              PlayerManager.shared.current == nil,
              let app = UIApplication.shared.delegate as? AppDelegate else { return }
        app.rebuildUI(openSettings: false)
    }

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        Settings.registerDefaults()
        AudioTracks.preference = Settings.audioLanguage
        ServerCheck.refresh()
        LocalProxy.shared.start()
        NetState.shared.start()
        Theme.refresh()
        Theme.apply()
        PlayerManager.activateAudio(active: false)
        let w = UIWindow(frame: UIScreen.main.bounds)
        AppDelegate.styleWindow(w)
        w.rootViewController = MainTabBarController()
        w.makeKeyAndVisible()
        window = w
        // layout test in the simulator (workflow layouttest.yml): start with "-openVideo <id>"
        let tab = UserDefaults.standard.integer(forKey: "openTab")
        if tab > 0 { (w.rootViewController as? UITabBarController)?.selectedIndex = tab }
        if let id = UserDefaults.standard.string(forKey: "openVideo"), !id.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                var v = Video(videoId: id, title: "Layout-Test")
                v.author = "Testkanal"
                (w.rootViewController as? MainTabBarController)?.play(v)
            }
        }
        return true
    }
}

/// Tabs + Video-Player, der sich zum Mini-Player über der Tab-Leiste verkleinern lässt.
/// iOS 12 bug: the tab bar buttons jump (e.g. when going back) because the safe area is briefly reported
/// as tall as the bar itself. Keep the last sensible value.
final class StableTabBar: UITabBar {
    private var cachedInsets = UIEdgeInsets.zero

    override var safeAreaInsets: UIEdgeInsets {
        let insets = super.safeAreaInsets
        if insets.bottom < bounds.height { cachedInsets = insets }
        return cachedInsets
    }

    /// iOS 12 also squeezes the buttons together to the left now and then (wrong width while laying out,
    /// e.g. after the mini player changed the safe area). Spread them evenly over the whole width every time.
    override func layoutSubviews() {
        super.layoutSubviews()
        let buttons = subviews.filter { String(describing: type(of: $0)) == "UITabBarButton" }
            .sorted { $0.frame.minX < $1.frame.minX }
        guard !buttons.isEmpty, bounds.width > 0 else { return }
        let left = cachedInsets.left, right = cachedInsets.right
        let w = ((bounds.width - left - right) / CGFloat(buttons.count)).rounded(.down)
        for (i, b) in buttons.enumerated() {
            var f = b.frame
            f.origin.x = left + CGFloat(i) * w
            f.size.width = w
            if b.frame != f { b.frame = f }
        }
    }
}

final class MainTabBarController: UITabBarController {
    static weak var shared: MainTabBarController?

    init() {
        super.init(nibName: nil, bundle: nil)
        setValue(StableTabBar(), forKey: "tabBar")
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private(set) var player: PlayerViewController?
    private var playerMini = false
    /// The video page fills the screen (the lists behind it can be reloaded unnoticed)
    var playerCoversLists: Bool { return player != nil && !playerMini }
    private let miniHeight: CGFloat = 60

    override func viewDidLoad() {
        super.viewDidLoad()
        MainTabBarController.shared = self
        tabBar.isTranslucent = false
        tabBar.itemPositioning = .fill
        // set directly (not only via appearance): at the start "Start" was not red until tapped
        tabBar.tintColor = Theme.accent
        tabBar.unselectedItemTintColor = UIColor(white: 0.6, alpha: 1)
        viewControllers = [
            nav(HomeViewController(), "Start", Icons.home),
            nav(ShortsViewController(), "Shorts", Icons.shorts),
            nav(SubscriptionsViewController(), "Abos", Icons.subscriptions),
            nav(DownloadsViewController(), "Downloads", Icons.download),
            nav(LibraryViewController(), "Mediathek", Icons.library)
        ]
    }

    private func nav(_ vc: UIViewController, _ title: String, _ icon: UIImage) -> UINavigationController {
        vc.title = title
        let n = UINavigationController(rootViewController: vc)
        n.navigationBar.barStyle = Theme.barStyle
        n.navigationBar.tintColor = Theme.text
        n.tabBarItem = UITabBarItem(title: title, image: icon, selectedImage: icon)
        return n
    }

    private var markedFirstTab = false

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // iOS 12 with the replaced tab bar: the selected tab is drawn grey at the start → select it again
        if !markedFirstTab {
            markedFirstTab = true
            let i = selectedIndex
            selectedViewController = viewControllers?[(i + 1) % max(1, viewControllers?.count ?? 1)]
            selectedIndex = i
            tabBar.setNeedsLayout()
        }
    }

    /// over the video page (black at the top) always light
    override var preferredStatusBarStyle: UIStatusBarStyle {
        if playerCoversLists { return .lightContent }
        // Shorts: always over the (dark) video
        if let n = selectedViewController as? UINavigationController, n.topViewController is ShortsViewController {
            return .lightContent
        }
        return Theme.statusBar
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        if #available(iOS 13.0, *), traitCollection.userInterfaceStyle != previous?.userInterfaceStyle {
            DispatchQueue.main.async { AppDelegate.followSystemAppearance() }
        }
    }

    // MARK: Player

    private var expandedFrame: CGRect { return view.bounds }

    private var miniFrame: CGRect {
        return CGRect(x: 0, y: tabBar.frame.minY - miniHeight, width: view.bounds.width, height: miniHeight)
    }

    func play(_ v: Video) {
        if let p = player {
            p.load(v)
            setMini(false, animated: true)
            return
        }
        let p = PlayerViewController(video: v)
        p.host = self
        addChild(p)
        view.addSubview(p.view)
        p.didMove(toParent: self)
        player = p
        playerMini = false
        p.setMini(false)
        p.view.frame = expandedFrame.offsetBy(dx: 0, dy: view.bounds.height)
        p.view.layoutIfNeeded()
        UIView.animate(withDuration: 0.3, delay: 0, options: [.curveEaseOut], animations: {
            p.view.frame = self.expandedFrame
        }, completion: nil)
        updateInsets()
    }

    func setMini(_ mini: Bool, animated: Bool) {
        guard let p = player else { return }
        playerMini = mini
        p.setMini(mini)
        let target = mini ? miniFrame : expandedFrame
        let change = {
            p.view.transform = .identity
            p.view.frame = target
            p.view.layoutIfNeeded()
        }
        if animated {
            UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 0.92, initialSpringVelocity: 0.3,
                           options: [.allowUserInteraction], animations: change, completion: nil)
        } else {
            change()
        }
        updateInsets()
    }

    func closePlayer() {
        guard let p = player else { return }
        p.stopAll()
        PlayerManager.shared.stop()
        player = nil
        UIView.animate(withDuration: 0.2, animations: {
            p.view.alpha = 0
            p.view.frame = p.view.frame.offsetBy(dx: 0, dy: 40)
        }, completion: { _ in
            p.willMove(toParent: nil)
            p.view.removeFromSuperview()
            p.removeFromParent()
        })
        updateInsets()
    }

    /// Verkleinert den Player und öffnet eine Seite im aktuellen Tab (z. B. Kanal).
    func minimizeAndPush(_ vc: UIViewController) {
        setMini(true, animated: true)
        (selectedViewController as? UINavigationController)?.pushViewController(vc, animated: true)
    }

    private func updateInsets() {
        let inset: CGFloat = (player != nil && playerMini) ? miniHeight : 0
        for vc in viewControllers ?? [] {
            vc.additionalSafeAreaInsets.bottom = inset
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        if let p = player, p.view.transform.isIdentity, p.view.alpha == 1 {
            p.view.frame = playerMini ? miniFrame : expandedFrame
            view.bringSubviewToFront(p.view)
        }
    }
}
