import Combine
import Foundation

@MainActor
final class AIAdventRequestViewModel: ObservableObject {
	@Published var apiKey: String = ""
	@Published var selectedModel: AIAdventModel = .simple
	@Published var contextMode: ChatContextMode = .fullHistory
	@Published var inputText: String = ""
	@Published private(set) var messages: [ChatMessage] = []
	@Published private(set) var usageSummary: ChatUsageSummary = .empty
	@Published private(set) var chatSummary: ChatSummary?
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
			contextMode: contextMode
		)
	}

	func clearHistoryButtonTapped() {
		agent.clearHistory()
	}

	private func bindAgent() {
		agent.$messages
			.assign(to: &$messages)

		agent.$usageSummary
			.assign(to: &$usageSummary)

		agent.$chatSummary
			.assign(to: &$chatSummary)

		agent.$isLoading
			.assign(to: &$isLoading)

		agent.$errorText
			.assign(to: &$errorText)
	}
}
