//
//  InteractivePopNavigationController.swift
//  AIAdvent
//

import UIKit

final class InteractivePopNavigationController: UINavigationController, UIGestureRecognizerDelegate {
	override func viewDidLoad() {
		super.viewDidLoad()
		interactivePopGestureRecognizer?.delegate = self
		interactivePopGestureRecognizer?.isEnabled = true
	}

	override func pushViewController(_ viewController: UIViewController, animated: Bool) {
		super.pushViewController(viewController, animated: animated)
		interactivePopGestureRecognizer?.delegate = self
		interactivePopGestureRecognizer?.isEnabled = true
	}

	override func setViewControllers(_ viewControllers: [UIViewController], animated: Bool) {
		super.setViewControllers(viewControllers, animated: animated)
		interactivePopGestureRecognizer?.delegate = self
		interactivePopGestureRecognizer?.isEnabled = true
	}

	func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
		guard gestureRecognizer === interactivePopGestureRecognizer else { return true }
		return viewControllers.count > 1 && transitionCoordinator == nil
	}

	func gestureRecognizer(
		_ gestureRecognizer: UIGestureRecognizer,
		shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
	) -> Bool {
		false
	}

	func gestureRecognizer(
		_ gestureRecognizer: UIGestureRecognizer,
		shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer
	) -> Bool {
		false
	}
}

final class WindowEdgePanController: NSObject, UIGestureRecognizerDelegate {
	private weak var window: UIWindow?
	private lazy var edgeGesture: UIScreenEdgePanGestureRecognizer = {
		let recognizer = UIScreenEdgePanGestureRecognizer(
			target: self,
			action: #selector(handleEdgePan(_:))
		)
		recognizer.edges = .left
		recognizer.delegate = self
		recognizer.cancelsTouchesInView = false
		return recognizer
	}()

	func install(on window: UIWindow) {
		guard self.window !== window else { return }
		self.window = window
		window.addGestureRecognizer(edgeGesture)
	}

	@objc
	private func handleEdgePan(_ recognizer: UIScreenEdgePanGestureRecognizer) {
		guard recognizer.state == .ended else { return }
		guard let window else { return }
		guard let nav = topMostNavigationController(from: window.rootViewController) else { return }
		guard nav.viewControllers.count > 1, nav.transitionCoordinator == nil else { return }
		let translation = recognizer.translation(in: window).x
		let velocity = recognizer.velocity(in: window).x
		let width = window.bounds.width
		guard width > 0 else { return }
		if translation > width * 0.5 || velocity > 800 {
			nav.popViewController(animated: true)
		}
	}

	private func topMostNavigationController(from vc: UIViewController?) -> UINavigationController? {
		guard let vc else { return nil }
		if let presented = vc.presentedViewController {
			if let nav = topMostNavigationController(from: presented) { return nav }
		}
		if let nav = vc as? UINavigationController {
			if let deeper = topMostNavigationController(from: nav.topViewController),
			   deeper.viewControllers.count > 1 {
				return deeper
			}
			if nav.viewControllers.count > 1 {
				return nav
			}
			return topMostNavigationController(from: nav.topViewController)
		}
		for child in vc.children.reversed() where !child.view.isHidden {
			if let nav = topMostNavigationController(from: child) { return nav }
		}
		return nil
	}

	func gestureRecognizer(
		_ gestureRecognizer: UIGestureRecognizer,
		shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
	) -> Bool {
		true
	}

	func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
		guard let window else { return false }
		return topMostNavigationController(from: window.rootViewController) != nil
	}
}
