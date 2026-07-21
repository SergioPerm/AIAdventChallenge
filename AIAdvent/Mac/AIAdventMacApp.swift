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
					AIAdventDesktopView(viewModel: viewModel)
				} else {
					MacStartupErrorView(errorText: container.startupErrorText)
				}
			}
			.frame(minWidth: 960, minHeight: 640)
		}
		.commands {
			CommandGroup(replacing: .newItem) { }
		}

		Window("Document Index", id: "document-index") {
			DocumentIndexView()
		}
		.defaultSize(width: 1_100, height: 820)
		.windowResizability(.contentSize)

		Window("RAG Evaluation", id: "rag-evaluation") {
			if let viewModel = container.viewModel {
				RAGEvaluationView(agentViewModel: viewModel)
			} else {
				MacStartupErrorView(errorText: container.startupErrorText)
			}
		}
		.defaultSize(width: 1_180, height: 820)
		.windowResizability(.contentSize)

		Window("Reranking Evaluation", id: "reranking-evaluation") {
			if let viewModel = container.viewModel {
				RerankingEvaluationView(agentViewModel: viewModel)
			} else {
				MacStartupErrorView(errorText: container.startupErrorText)
			}
		}
		.defaultSize(width: 1_240, height: 860)
		.windowResizability(.contentSize)

		Window("Citation Verification", id: "citation-evaluation") {
			if let viewModel = container.viewModel {
				CitationEvaluationView(agentViewModel: viewModel)
			} else {
				MacStartupErrorView(errorText: container.startupErrorText)
			}
		}
		.defaultSize(width: 1_280, height: 880)
		.windowResizability(.contentSize)

		Window("Memory RAG Scenarios", id: "memory-chat-evaluation") {
			if let viewModel = container.viewModel {
				MemoryChatEvaluationView(agentViewModel: viewModel)
			} else {
				MacStartupErrorView(errorText: container.startupErrorText)
			}
		}
		.defaultSize(width: 1_280, height: 900)
		.windowResizability(.contentSize)
	}
}

@MainActor
private final class AIAdventMacContainer: ObservableObject {
	@Published private(set) var viewModel: AIAdventRequestViewModel?
	@Published private(set) var startupErrorText: String?

	init() {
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
			let conversationTaskMemoryRepository = ConversationTaskMemoryRepository(store: store)
			let invariantRepository = InvariantRepository(store: store)
			let mcpToolService = try MultiMCPToolService(
				configurations: [
					MCPServerConfiguration(
						id: "research",
						title: "Research MCP",
						endpoint: URL(string: "http://127.0.0.1:8000/mcp")!
					),
					MCPServerConfiguration(
						id: "documents",
						title: "Documents MCP",
						endpoint: URL(string: "http://127.0.0.1:8001/mcp")!
					),
					MCPServerConfiguration(
						id: "workspace",
						title: "Workspace MCP",
						endpoint: URL(string: "http://127.0.0.1:8002/mcp")!
					),
					MCPServerConfiguration(
						id: "indexing",
						title: "Document Indexing MCP",
						endpoint: URL(string: "http://127.0.0.1:8003/mcp")!
					),
					MCPServerConfiguration(
						id: "project",
						title: "Project MCP",
						endpoint: URL(string: "http://127.0.0.1:8004/mcp")!
					),
					MCPServerConfiguration(
						id: "support",
						title: "Support CRM MCP",
						endpoint: URL(string: "http://127.0.0.1:8005/mcp")!
					),
					MCPServerConfiguration(
						id: "project-files",
						title: "Project File MCP",
						endpoint: URL(string: "http://127.0.0.1:8006/mcp")!
					),
					MCPServerConfiguration(
						id: "release-prep",
						title: "Release Prep MCP",
						endpoint: URL(string: "http://127.0.0.1:8007/mcp")!
					),
				],
				clientFactory: { configuration in
					SwiftMCPClientService(endpoint: configuration.endpoint)
				}
			)
			let agent = Agent(
				networkClient: networkClient,
				historyRepository: historyRepository,
				memoryRepository: memoryRepository,
				profileRepository: profileRepository,
				taskStateRepository: taskStateRepository,
				conversationTaskMemoryRepository: conversationTaskMemoryRepository,
				invariantRepository: invariantRepository,
				mcpToolService: mcpToolService,
				ragRetrievalService: RAGRetrievalClient()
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
