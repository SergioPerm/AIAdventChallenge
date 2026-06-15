import Combine
import Foundation

@MainActor
final class AIAdventRequestViewModel: ObservableObject {
	@Published var apiKey: String = ""
	@Published var selectedModel: AIAdventModel = .simple
	@Published var contextStrategy: ContextStrategy = .slidingWindow
	@Published var inputText: String = ""
	@Published private(set) var messages: [ChatMessage] = []
	@Published private(set) var usageSummary: ChatUsageSummary = .empty
	@Published private(set) var stickyFacts: [StickyFact] = []
	@Published private(set) var branches: [ChatBranch] = [.main]
	@Published private(set) var activeBranchID: String = ChatBranch.mainID
	@Published private(set) var checkpointMessageID: String?
	@Published private(set) var isLoading: Bool = false
	@Published private(set) var errorText: String?

	var canSend: Bool {
		!isLoading
			&& !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
			&& !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
	}

	private let agent: Agent

	init(agent: Agent) {
		self.agent = agent
		bindAgent()
		agent.loadHistory()
	}

	func sendButtonTapped() async {
		let text = inputText
		inputText = ""
		await agent.send(
			text,
			apiKey: apiKey,
			model: selectedModel,
			strategy: contextStrategy
		)
	}

	func clearHistoryButtonTapped() {
		agent.clearHistory()
	}

	func selectBranch(_ branchID: String) {
		agent.setActiveBranch(branchID)
	}

	func saveCheckpointButtonTapped() {
		agent.saveCheckpoint()
	}

	func createBranchesButtonTapped() {
		agent.createBranchesFromCheckpoint()
	}

	private func bindAgent() {
		agent.$messages
			.assign(to: &$messages)

		agent.$usageSummary
			.assign(to: &$usageSummary)

		agent.$stickyFacts
			.assign(to: &$stickyFacts)

		agent.$branches
			.assign(to: &$branches)

		agent.$activeBranchID
			.assign(to: &$activeBranchID)

		agent.$checkpointMessageID
			.assign(to: &$checkpointMessageID)

		agent.$isLoading
			.assign(to: &$isLoading)

		agent.$errorText
			.assign(to: &$errorText)
	}
}
