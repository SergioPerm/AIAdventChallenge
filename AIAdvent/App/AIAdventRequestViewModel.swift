import Combine
import Foundation

@MainActor
final class AIAdventRequestViewModel: ObservableObject {
	@Published var apiKey: String = ""
	@Published var inputText: String = ""
	@Published private(set) var messages: [ChatMessage] = []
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
		await agent.send(text, apiKey: apiKey)
	}

	private func bindAgent() {
		agent.$messages
			.assign(to: &$messages)

		agent.$isLoading
			.assign(to: &$isLoading)

		agent.$errorText
			.assign(to: &$errorText)
	}
}
