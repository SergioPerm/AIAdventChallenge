import Foundation
import Combine
import NetworkClient

@MainActor
final class Agent: ObservableObject {
	@Published private(set) var messages: [ChatMessage] = []
	@Published private(set) var usageSummary: ChatUsageSummary = .empty
	@Published private(set) var isLoading = false
	@Published private(set) var errorText: String?

	private let networkClient: NetworkClient
	private let historyRepository: ChatHistoryRepository
	private var usageMetrics: [ChatUsageMetrics] = []

	init(
		networkClient: NetworkClient,
		historyRepository: ChatHistoryRepository
	) {
		self.networkClient = networkClient
		self.historyRepository = historyRepository
	}

	func loadHistory() {
		do {
			messages = try historyRepository.fetchMessages()
			usageMetrics = try historyRepository.fetchUsageMetrics()
			usageSummary = ChatUsageSummary(metrics: usageMetrics)
		} catch {
			errorText = error.localizedDescription
		}
	}

	func send(
		_ text: String,
		apiKey: String,
		model: AIAdventModel
	) async {
		let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
		let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)

		guard !trimmedText.isEmpty else {
			return
		}

		guard !key.isEmpty else {
			errorText = "API key is required"
			return
		}

		errorText = nil
		let userMessage = ChatMessage(role: .user, text: trimmedText)
		appendAndSave(userMessage)
		isLoading = true

		do {
			let requestMessages = messages.map(OpenAIChatMessage.init(message:))
			let response = try await networkClient.makeData(
				from: OpenAIResponseRequest(
					apiKey: key,
					model: model.rawValue,
					messages: requestMessages
				)
			)
			let assistantMessage = ChatMessage(
				role: .assistant,
				text: response.text
			)
			appendAndSave(assistantMessage)

			let metrics = ChatUsageMetrics(
				model: model,
				usage: response.usage
			)
			appendAndSave(metrics)
		} catch {
			errorText = error.localizedDescription
		}

		isLoading = false
	}

	func clearHistory() {
		do {
			try historyRepository.deleteAll()
			messages = []
			usageMetrics = []
			usageSummary = .empty
			errorText = nil
		} catch {
			errorText = error.localizedDescription
		}
	}

	private func appendAndSave(_ message: ChatMessage) {
		messages.append(message)

		do {
			try historyRepository.saveMessage(message)
		} catch {
			errorText = error.localizedDescription
		}
	}

	private func appendAndSave(_ metrics: ChatUsageMetrics) {
		usageMetrics.append(metrics)
		usageSummary = ChatUsageSummary(metrics: usageMetrics)

		do {
			try historyRepository.saveUsageMetrics(metrics)
		} catch {
			errorText = error.localizedDescription
		}
	}
}

private extension OpenAIChatMessage {
	init(message: ChatMessage) {
		self.init(
			role: message.role.rawValue,
			content: message.text
		)
	}
}
