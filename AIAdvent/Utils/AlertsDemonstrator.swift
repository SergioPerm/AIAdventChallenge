import SnapKit
import UIKit

final class AlertsDemonstrator {
	struct Bundle {
		let window: UIWindow
		let vc: UIViewController
	}

	private var bundlesByUID: [UUID: Bundle] = [:]

	func showLoader() -> UUID {
		let window = UIWindow(frame: UIScreen.main.bounds)
		window.windowLevel = .alert
		let containerVC = UIViewController()
		window.rootViewController = containerVC
		window.makeKeyAndVisible()

		let bundle = Bundle(window: window, vc: containerVC)
		let uid = UUID()
		bundlesByUID[uid] = bundle

		let activityIndicator = UIActivityIndicatorView(style: .medium)
		activityIndicator.translatesAutoresizingMaskIntoConstraints = false
		activityIndicator.isUserInteractionEnabled = false
		activityIndicator.startAnimating()

		let alert = UIAlertController(
			title: nil,
			message: "Please wait",
			preferredStyle: .alert
		)

		alert.view.addSubview(activityIndicator)

		activityIndicator.snp.makeConstraints { make in
			make.width.height.equalTo(16)
			make.leading.equalToSuperview().offset(16)
			make.centerY.equalToSuperview()
		}

		containerVC.present(alert, animated: false)
		return uid
	}

	func closeLoader(by uid: UUID) {
		guard let bundle = bundlesByUID[uid] else {
			assertionFailure("UID not found")
			return
		}

		bundle.vc.dismiss(animated: false) { [weak self] in
			self?.bundlesByUID[uid] = nil
		}
	}

	func showError(error: Error, isUnknown: Bool = true) {
		dismissAll()
		let title = isUnknown ? "Unknown error" : nil
		showAlert(title: title, message: error.localizedDescription)
	}

	func showMsg(msg: String) {
		dismissAll()
		showAlert(title: nil, message: msg)
	}

	func show(alertController: UIAlertController) {
		dismissAll()
		let (window, containerVC, uid) = makeAlertContainer()
		bundlesByUID[uid] = Bundle(window: window, vc: containerVC)
		containerVC.present(alertController, animated: true)
	}
}

private extension AlertsDemonstrator {
	func showAlert(title: String?, message: String?) {
		let (window, containerVC, uid) = makeAlertContainer()
		bundlesByUID[uid] = Bundle(window: window, vc: containerVC)

		let alert = UIAlertController(
			title: title,
			message: message,
			preferredStyle: .alert
		)

		alert.addAction(UIAlertAction(title: "OK", style: .default) { [weak self] _ in
			containerVC.dismiss(animated: false)
			self?.bundlesByUID[uid] = nil
		})

		containerVC.present(alert, animated: true)
	}

	func makeAlertContainer() -> (UIWindow, UIViewController, UUID) {
		let window = UIWindow(frame: UIScreen.main.bounds)
		window.windowLevel = .alert
		let containerVC = UIViewController()
		window.rootViewController = containerVC
		window.makeKeyAndVisible()
		return (window, containerVC, UUID())
	}

	func dismissAll() {
		bundlesByUID.forEach { _, bundle in
			bundle.vc.dismiss(animated: false)
		}
		bundlesByUID.removeAll()
	}
}
