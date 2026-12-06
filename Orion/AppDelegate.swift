import UIKit

@main
class AppDelegate: UIResponder, UIApplicationDelegate {

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        // The window and root view controller are created in SceneDelegate.
        UITabBar.appearance().tintColor = .white
        UITabBar.appearance().barTintColor = .black
        return true
    }
}
