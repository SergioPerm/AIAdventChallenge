import Foundation
import Combine
import NetworkClient

@MainActor
final class Agent: ObservableObject {
	@Published private(set) var messages: [ChatMessage] = []
	@Published private(set) var usageSummary: ChatUsageSummary = .empty
	@Published private(set) var chatSummary: ChatSummary?
	@Published private(set) var isLoading = false
	@Published private(set) var errorText: String?

	private let lastMessagesCount = 5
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
			chatSummary = try historyRepository.fetchSummary()
		} catch {
			errorText = error.localizedDescription
		}
	}

	func send(
		_ text: String,
		apiKey: String,
		model: AIAdventModel,
		contextMode: ChatContextMode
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
			let requestMessages = try await makeRequestMessages(
				apiKey: key,
				model: model,
				contextMode: contextMode
			)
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
			chatSummary = nil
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

	private func makeRequestMessages(
		apiKey: String,
		model: AIAdventModel,
		contextMode: ChatContextMode
	) async throws -> [OpenAIChatMessage] {
		switch contextMode {
			case .fullHistory:
				return messages.map(OpenAIChatMessage.init(message:))
			case .summarized:
				let summary = try await updateSummaryIfNeeded(
					apiKey: apiKey,
					model: model
				)
				let recentMessages = messages.suffix(lastMessagesCount).map(OpenAIChatMessage.init(message:))

				guard let summary, !summary.text.isEmpty else {
					return recentMessages
				}

				return [
					OpenAIChatMessage(
						role: "system",
						content: """
						Use this summary as prior conversation context. It replaces older chat messages:
						\(summary.text)
						"""
					)
				] + recentMessages
		}
	}

	private func updateSummaryIfNeeded(
		apiKey: String,
		model: AIAdventModel
	) async throws -> ChatSummary? {
		let summaryCutoff = max(messages.count - lastMessagesCount, 0)
		guard summaryCutoff > 0 else {
			return chatSummary
		}

		let coveredMessageCount = min(chatSummary?.coveredMessageCount ?? 0, summaryCutoff)
		guard coveredMessageCount < summaryCutoff else {
			return chatSummary
		}

		let messagesToSummarize = Array(messages[coveredMessageCount..<summaryCutoff])
		let summaryText = try await requestSummary(
			apiKey: apiKey,
			model: model,
			previousSummary: chatSummary?.text,
			messages: messagesToSummarize
		)
		let summary = ChatSummary(
			id: chatSummary?.id ?? UUID().uuidString,
			text: summaryText,
			coveredMessageCount: summaryCutoff,
			createdAt: chatSummary?.createdAt ?? Date()
		)
		try historyRepository.saveSummary(summary)
		chatSummary = summary
		return summary
	}

	private func requestSummary(
		apiKey: String,
		model: AIAdventModel,
		previousSummary: String?,
		messages: [ChatMessage]
	) async throws -> String {
		var promptParts: [String] = [
			"""
			Summarize the conversation context for future LLM requests.
			Keep facts, user preferences, decisions, unresolved tasks, and constraints.
			Do not add new facts. Keep it concise but useful.
			"""
		]

		if let previousSummary, !previousSummary.isEmpty {
			promptParts.append("""
			Previous summary:
			\(previousSummary)
			""")
		}

		let newMessages = messages
			.map { "\($0.role.rawValue): \($0.text)" }
			.joined(separator: "\n\n")
		promptParts.append("""
		New messages to fold into the summary:
		\(newMessages)
		""")

		let response = try await networkClient.makeData(
			from: OpenAIResponseRequest(
				apiKey: apiKey,
				model: model.rawValue,
				messages: [
					OpenAIChatMessage(
						role: "user",
						content: promptParts.joined(separator: "\n\n")
					)
				]
			)
		)
		appendAndSave(
			ChatUsageMetrics(
				model: model,
				usage: response.usage
			)
		)
		return response.text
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
