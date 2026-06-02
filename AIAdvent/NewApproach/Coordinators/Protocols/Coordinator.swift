import UIKit
import DI

protocol CoordinatorFlow {
	var rawName: String { get }
}

open class Coordinator: NSObject, CoordinatorOutput {
	let alertDemonstrator: AlertsDemonstrator = AppDI.resolve()

	var parentCoordinator: Coordinator?
	var childCoordinators: [Coordinator] = []
	var router: Router?
	var rootRouter: Router?
	var finishFlowCompletion: (() -> Void)?

	func childDidFinish(_ child: Coordinator?) {
		guard let child else { return }
		for (index, coordinator) in childCoordinators.enumerated() where coordinator === child {
			childCoordinators.remove(at: index)
			child.parentCoordinator = nil
			break
		}
	}

	@MainActor
	func showErrorAsync(_ err: any Error) {
		alertDemonstrator.showError(error: err)
	}

	@MainActor
	func showAlertAsync(_ err: Error) {
		alertDemonstrator.showError(error: err, isUnknown: false)
	}

	@MainActor
	func showAlert(msg: String) {
		alertDemonstrator.showMsg(msg: msg)
	}

	func show(alertController: UIAlertController) {
		alertDemonstrator.show(alertController: alertController)
	}

	func finishFlow() {
		parentCoordinator?.childDidFinish(self)
		finishFlowCompletion?()
	}
}

@MainActor
protocol CoordinatorOutput: AnyObject {
	func showErrorAsync(_ err: Error)
	func showAlertAsync(_ err: Error)
	func showAlert(msg: String)
}

extension Coordinator {
	func addDependency(_ coordinator: Coordinator) {
		childCoordinators.append(coordinator)
		coordinator.parentCoordinator = self
		coordinator.rootRouter = rootRouter
	}

	func presentScreen(
		vc: any PresentableController,
		completion: (() -> Void)? = nil,
		pushCompletion: (() -> Void)? = nil,
		transition: UIViewControllerTransitioningDelegate? = nil,
		withBackBtn: Bool = true,
		backBtnAction: (() -> Void)? = nil,
		animated: Bool = true,
		onRootRouter: Bool = false
	) {
		let targetRouter = onRootRouter ? rootRouter : router

		targetRouter?.push(
			vc: vc,
			completion: completion,
			pushCompletion: pushCompletion,
			transition: transition,
			animated: animated
		)

		if withBackBtn {
			setBackButton(for: vc, action: backBtnAction, router: targetRouter)
		}
	}

	func setBackButton(
		for vc: any PresentableController,
		action: (() -> Void)?,
		router: Router?
	) {
		router?.setBackAction(for: vc, action: action)

		let backButton = NavigationBackButton()
		let backAction = UIAction { [weak router, weak vc] _ in
			guard let vc else { return }
			router?.pop(vc: vc, animated: true, completion: nil)
		}
		backButton.addAction(backAction, for: .touchUpInside)
		backButton.frame = CGRect(x: 0, y: 0, width: 44, height: 44)

		vc.navigationItem.hidesBackButton = true
		vc.navigationItem.leftItemsSupplementBackButton = false
		vc.navigationItem.leftBarButtonItem = UIBarButtonItem(customView: backButton)
	}
}
