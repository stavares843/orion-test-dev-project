import UIKit

class SceneDelegate: UIResponder, UIWindowSceneDelegate {

    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }

        let tabBarController = UITabBarController()
        tabBarController.viewControllers = [createBrowserTab()]

        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = tabBarController
        window.makeKeyAndVisible()
        self.window = window
    }

    private func createBrowserTab() -> UINavigationController {
        let browserVC = BrowserViewController()
        browserVC.tabBarItem = UITabBarItem(title: "Browser", image: UIImage(systemName: "globe"), tag: 0)
        return UINavigationController(rootViewController: browserVC)
    }
}
