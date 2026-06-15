import Foundation
import Combine
import NetworkClient

@MainActor
final class Agent: ObservableObject {
	@Published private(set) var messages: [ChatMessage] = []
	@Published private(set) var usageSummary: ChatUsageSummary = .empty
	@Published private(set) var stickyFacts: [StickyFact] = []
	@Published private(set) var branches: [ChatBranch] = [.main]
	@Published private(set) var activeBranchID = ChatBranch.mainID
	@Published private(set) var checkpointMessageID: String?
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
			try historyRepository.ensureMainBranch()
			branches = try historyRepository.fetchBranches()
			messages = try historyRepository.fetchMessages(branchID: activeBranchID)
			usageMetrics = try historyRepository.fetchUsageMetrics()
			usageSummary = ChatUsageSummary(metrics: usageMetrics)
			stickyFacts = try historyRepository.fetchFacts()
		} catch {
			errorText = error.localizedDescription
		}
	}

	func send(
		_ text: String,
		apiKey: String,
		model: AIAdventModel,
		strategy: ContextStrategy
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
		let userMessage = ChatMessage(
			role: .user,
			text: trimmedText,
			branchID: activeBranchID
		)
		appendAndSave(userMessage)
		isLoading = true

		do {
			if strategy == .stickyFacts {
				try await updateStickyFacts(
					apiKey: key,
					model: model,
					userMessage: userMessage
				)
			}

			let requestMessages = makeRequestMessages(strategy: strategy)
			let response = try await networkClient.makeData(
				from: OpenAIResponseRequest(
					apiKey: key,
					model: model.rawValue,
					messages: requestMessages
				)
			)
			let assistantMessage = ChatMessage(
				role: .assistant,
				text: response.text,
				branchID: activeBranchID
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
			try historyRepository.ensureMainBranch()
			messages = []
			usageMetrics = []
			usageSummary = .empty
			stickyFacts = []
			branches = [.main]
			activeBranchID = ChatBranch.mainID
			checkpointMessageID = nil
			errorText = nil
		} catch {
			errorText = error.localizedDescription
		}
	}

	func setActiveBranch(_ branchID: String) {
		guard activeBranchID != branchID else {
			return
		}

		activeBranchID = branchID
		checkpointMessageID = nil

		do {
			messages = try historyRepository.fetchMessages(branchID: branchID)
		} catch {
			errorText = error.localizedDescription
		}
	}

	func saveCheckpoint() {
		checkpointMessageID = messages.last?.id
	}

	func createBranchesFromCheckpoint() {
		guard let checkpointMessageID else {
			return
		}

		do {
			let branchA = ChatBranch(
				title: "Branch A",
				checkpointMessageID: checkpointMessageID,
				parentBranchID: activeBranchID
			)
			let branchB = ChatBranch(
				title: "Branch B",
				checkpointMessageID: checkpointMessageID,
				parentBranchID: activeBranchID
			)
			try historyRepository.createBranch(
				branchA,
				from: activeBranchID,
				through: checkpointMessageID
			)
			try historyRepository.createBranch(
				branchB,
				from: activeBranchID,
				through: checkpointMessageID
			)
			branches = try historyRepository.fetchBranches()
			setActiveBranch(branchA.id)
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

	private func makeRequestMessages(strategy: ContextStrategy) -> [OpenAIChatMessage] {
		switch strategy {
			case .slidingWindow:
				return messages.suffix(lastMessagesCount).map(OpenAIChatMessage.init(message:))
			case .stickyFacts:
				let recentMessages = messages.suffix(lastMessagesCount).map(OpenAIChatMessage.init(message:))
				guard !stickyFacts.isEmpty else {
					return recentMessages
				}

				return [
					OpenAIChatMessage(
						role: "system",
						content: """
						Known sticky facts from previous conversation:
						\(factsText)
						"""
					)
				] + recentMessages
			case .branching:
				return messages.map(OpenAIChatMessage.init(message:))
		}
	}

	private func updateStickyFacts(
		apiKey: String,
		model: AIAdventModel,
		userMessage: ChatMessage
	) async throws {
		let response = try await networkClient.makeData(
			from: OpenAIResponseRequest(
				apiKey: apiKey,
				model: model.rawValue,
				messages: [
					OpenAIChatMessage(
						role: "user",
						content: """
						Update sticky key-value memory from the latest user message.
						Return only a JSON object with string keys and string values.
						Keep important goal, constraints, preferences, decisions, agreements, names, and project facts.
						Do not include unimportant temporary wording.

						Existing facts:
						\(factsText.isEmpty ? "{}" : factsText)

						Latest user message:
						\(userMessage.text)
						"""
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

		let updatedFacts = parseFacts(from: response.text)
		guard !updatedFacts.isEmpty else {
			return
		}

		let currentFactsByKey = Dictionary(
			uniqueKeysWithValues: stickyFacts.map { ($0.key, $0) }
		)
		let mergedFacts = updatedFacts.map { key, value in
			StickyFact(
				key: key,
				value: value,
				updatedAt: Date()
			)
		}
		let untouchedFacts = currentFactsByKey
			.filter { key, _ in updatedFacts[key] == nil }
			.map(\.value)
		let facts = (untouchedFacts + mergedFacts)
			.sorted { $0.key < $1.key }
		try historyRepository.saveFacts(facts)
		stickyFacts = facts
	}

	private var factsText: String {
		stickyFacts
			.map { "\($0.key): \($0.value)" }
			.joined(separator: "\n")
	}

	private func parseFacts(from text: String) -> [String: String] {
		let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
		let jsonText: String

		if let startIndex = trimmed.firstIndex(of: "{"),
		   let endIndex = trimmed.lastIndex(of: "}") {
			jsonText = String(trimmed[startIndex...endIndex])
		} else {
			jsonText = trimmed
		}

		guard let data = jsonText.data(using: .utf8),
			  let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
			return [:]
		}

		return object.reduce(into: [:]) { result, item in
			let key = item.key.trimmingCharacters(in: .whitespacesAndNewlines)
			let value: String

			if let stringValue = item.value as? String {
				value = stringValue
			} else {
				value = String(describing: item.value)
			}

			let trimmedValue = value.trimmingCharacters(in: .whitespacesAndNewlines)
			if !key.isEmpty, !trimmedValue.isEmpty {
				result[key] = trimmedValue
			}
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
