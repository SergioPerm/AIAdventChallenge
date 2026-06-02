import UIKit
import DI
import PersistentStore

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
	var orientationLock = UIInterfaceOrientationMask.portrait
	var coordinator: Coordinator?
	var window: UIWindow?

	func application(
		_ application: UIApplication,
		didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
	) -> Bool {
		registerDependencies()

		let store: PersistentStore = AppDI.resolve()
		store.migrateIfNeeded()

		let window = UIWindow(frame: UIScreen.main.bounds)
		let router: Router = AppDI.resolve()
		window.rootViewController = router.rootViewController
		window.makeKeyAndVisible()
		self.window = window

		let mainCoordinator: MainCoordinator = AppDI.resolve()
		mainCoordinator.rootRouter = router
		coordinator = mainCoordinator
		mainCoordinator.start(finishCompletion: nil)

		return true
	}

	func application(
		_ application: UIApplication,
		supportedInterfaceOrientationsFor window: UIWindow?
	) -> UIInterfaceOrientationMask {
		orientationLock
	}
}

private extension AppDelegate {
	func registerDependencies() {
		AppDependency.load(container: AppDI.container)
		StorageDependency.load(container: AppDI.container)
		UtilityDI.load(container: AppDI.container)
		AppDI.container.initializeSingletonObjects()
	}
}
