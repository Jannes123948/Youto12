import UIKit
import AVFoundation

@UIApplicationMain
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        Settings.registerDefaults()
        Theme.apply()
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback, options: [])
        } catch {
            NSLog("Audio-Session: \(error)")
        }
        let w = UIWindow(frame: UIScreen.main.bounds)
        w.backgroundColor = Theme.bg
        w.rootViewController = MainTabBarController()
        w.makeKeyAndVisible()
        window = w
        return true
    }
}

final class MainTabBarController: UITabBarController {
    override func viewDidLoad() {
        super.viewDidLoad()
        viewControllers = [
            nav(HomeViewController(), "Start", Icons.home),
            nav(SearchViewController(), "Suche", Icons.search),
            nav(SubscriptionsViewController(), "Abos", Icons.subscriptions),
            nav(LibraryViewController(), "Mediathek", Icons.library),
            nav(SettingsViewController(), "Einstellungen", Icons.settings)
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
}
