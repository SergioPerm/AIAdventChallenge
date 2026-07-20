import DI
import NetworkClient
import PersistentStore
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
		let store: PersistentStore = AppDI.resolve()
		let historyRepository = ChatHistoryRepository(store: store)
		let memoryRepository = MemoryRepository(store: store)
		let profileRepository = ProfileRepository(store: store)
		let taskStateRepository = TaskStateRepository(store: store)
		let conversationTaskMemoryRepository = ConversationTaskMemoryRepository(store: store)
		let invariantRepository = InvariantRepository(store: store)
		let agent = Agent(
			networkClient: networkClient,
			historyRepository: historyRepository,
			memoryRepository: memoryRepository,
			profileRepository: profileRepository,
			taskStateRepository: taskStateRepository,
			conversationTaskMemoryRepository: conversationTaskMemoryRepository,
			invariantRepository: invariantRepository
		)
		let viewModel = AIAdventRequestViewModel(agent: agent)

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
}
