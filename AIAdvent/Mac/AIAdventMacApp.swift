import GRDB
import NetworkClient
import PersistentStore
import SwiftUI

@main
struct AIAdventMacApp: App {
	@StateObject private var container = AIAdventMacContainer()

	var body: some Scene {
		WindowGroup {
			Group {
				if let viewModel = container.viewModel {
					AIAdventDesktopView(
						viewModel: viewModel,
						mcpViewModel: container.mcpViewModel
					)
				} else {
					MacStartupErrorView(errorText: container.startupErrorText)
				}
			}
			.frame(minWidth: 960, minHeight: 640)
		}
		.commands {
			CommandGroup(replacing: .newItem) { }
		}
	}
}

@MainActor
private final class AIAdventMacContainer: ObservableObject {
	@Published private(set) var viewModel: AIAdventRequestViewModel?
	@Published private(set) var startupErrorText: String?
	let mcpViewModel: MCPViewModel

	init() {
		mcpViewModel = MCPViewModel(
			tokenStore: KeychainMCPTokenStore(),
			clientService: SwiftMCPClientService()
		)

		do {
			let dbPool = try DatabasePool(
				path: StockPersistentStore.dbPath,
				configuration: Configuration()
			)
			let store = StockPersistentStore(pool: dbPool)
			store.migrateIfNeeded()

			let networkClient = NetworkClient(
				downloader: URLSession.shared,
				requestMaker: RequestMaker(host: "api.openai.com")
			)
			let historyRepository = ChatHistoryRepository(store: store)
			let memoryRepository = MemoryRepository(store: store)
			let profileRepository = ProfileRepository(store: store)
			let taskStateRepository = TaskStateRepository(store: store)
			let invariantRepository = InvariantRepository(store: store)
			let agent = Agent(
				networkClient: networkClient,
				historyRepository: historyRepository,
				memoryRepository: memoryRepository,
				profileRepository: profileRepository,
				taskStateRepository: taskStateRepository,
				invariantRepository: invariantRepository
			)
			viewModel = AIAdventRequestViewModel(agent: agent)
		} catch {
			startupErrorText = error.localizedDescription
		}
	}
}

private struct MacStartupErrorView: View {
	let errorText: String?

	var body: some View {
		VStack(spacing: 12) {
			Image(systemName: "exclamationmark.triangle")
				.font(.system(size: 36))
				.foregroundStyle(.orange)

			Text("AIAdvent cannot start")
				.font(.title3.weight(.semibold))

			Text(errorText ?? "Unknown startup error")
				.font(.body)
				.foregroundStyle(.secondary)
				.multilineTextAlignment(.center)
				.frame(maxWidth: 520)
		}
		.padding(32)
		.frame(maxWidth: .infinity, maxHeight: .infinity)
		.background(Color.appBackground)
	}
}
