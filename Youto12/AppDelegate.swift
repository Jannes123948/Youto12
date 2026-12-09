import UIKit
import AVFoundation

@UIApplicationMain
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func applicationDidBecomeActive(_ application: UIApplication) {
        ServerCheck.refresh()           // at home or on the way? (Automatisch: Pi or web player)
        LocalProxy.shared.checkAlive()  // Shorts preloading and own HLS need it
    }

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        Settings.registerDefaults()
        AudioTracks.preference = Settings.audioLanguage
        ServerCheck.refresh()
        LocalProxy.shared.start()
        Theme.apply()
        PlayerManager.activateAudio(active: false)
        let w = UIWindow(frame: UIScreen.main.bounds)
        w.backgroundColor = Theme.bg
        w.rootViewController = MainTabBarController()
        w.makeKeyAndVisible()
        window = w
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
    private let miniHeight: CGFloat = 60

    override func viewDidLoad() {
        super.viewDidLoad()
        MainTabBarController.shared = self
        tabBar.isTranslucent = false
        viewControllers = [
            nav(HomeViewController(), "Start", Icons.home),
            nav(ShortsViewController(), "Shorts", Icons.shorts),
            nav(SubscriptionsViewController(), "Abos", Icons.subscriptions),
            nav(LibraryViewController(), "Mediathek", Icons.library)
        ]
    }

    private func nav(_ vc: UIViewController, _ title: String, _ icon: UIImage) -> UINavigationController {
        vc.title = title
        let n = UINavigationController(rootViewController: vc)
        n.navigationBar.barStyle = .black
        n.navigationBar.tintColor = .white
        n.tabBarItem = UITabBarItem(title: title, image: icon, selectedImage: nil)
        return n
    }

    override var preferredStatusBarStyle: UIStatusBarStyle { return .lightContent }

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
