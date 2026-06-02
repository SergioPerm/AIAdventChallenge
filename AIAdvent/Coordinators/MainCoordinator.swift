import DI
import NetworkClient
import UIKit
import SwiftUI

enum MainFlow: String, CoordinatorFlow {
	case main

	var rawName: String { rawValue }
}

@MainActor
final class MainCoordinator: Coordinator {
	init(router: Router) {
		super.init()
		self.router = router
	}

	func start(finishCompletion: (() -> Void)?) {
		self.finishFlowCompletion = finishCompletion

		let networkClient: NetworkClient = AppDI.resolve()
		let viewModel = AIAdventRequestViewModel(networkClient: networkClient)
		viewModel.onResponseReceived = { [weak self] responseText, modeTitle in
			self?.showResponse(responseText, modeTitle: modeTitle)
		}

		let rootViewController = PresentableHostingVC(
			rootView: AIAdventRequestView(viewModel: viewModel),
			router: router,
			presentableControllerViewType: .mainNavigationStack
		)
		presentScreen(
			vc: rootViewController,
			withBackBtn: false,
			animated: false
		)
	}

	private func showResponse(_ responseText: String, modeTitle: String) {
		let responseViewController = PresentableHostingVC(
			rootView: ResponseView(responseText: responseText, modeTitle: modeTitle),
			router: router,
			presentableControllerViewType: .mainNavigationStack
		)
		presentScreen(
			vc: responseViewController,
			withBackBtn: false,
			animated: true
		)
	}
}
