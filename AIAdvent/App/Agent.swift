import Foundation
import Combine
import NetworkClient

@MainActor
final class Agent: ObservableObject {
	@Published private(set) var messages: [ChatMessage] = []
	@Published private(set) var isLoading = false
	@Published private(set) var errorText: String?

	private let networkClient: NetworkClient
	private let historyRepository: ChatHistoryRepository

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
		} catch {
			errorText = error.localizedDescription
		}
	}

	func send(_ text: String, apiKey: String) async {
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
			let response = try await networkClient.makeData(
				from: OpenAIResponseRequest(
					apiKey: key,
					prompt: trimmedText
				)
			)
			let assistantMessage = ChatMessage(
				role: .assistant,
				text: response.text
			)
			appendAndSave(assistantMessage)
		} catch {
			errorText = error.localizedDescription
		}

		isLoading = false
	}

	private func appendAndSave(_ message: ChatMessage) {
		messages.append(message)

		do {
			try historyRepository.saveMessage(message)
		} catch {
			errorText = error.localizedDescription
		}
	}
}
