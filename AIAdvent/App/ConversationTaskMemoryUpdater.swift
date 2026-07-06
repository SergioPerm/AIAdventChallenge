import Foundation
import NetworkClient

struct ConversationTaskMemoryUpdateResult {
	let memory: ConversationTaskMemory
	let searchQuery: String
	let usage: OpenAIResponse.Usage?
	let repairWasRequired: Bool
}

struct ConversationTaskMemoryUpdater {
	let networkClient: NetworkClient

	func update(
		latestUserMessage: String,
		conversationContext: String,
		previous: ConversationTaskMemory?,
		branchID: String,
		apiKey: String,
		model: AIAdventModel
	) async throws -> ConversationTaskMemoryUpdateResult {
		let initial = try await request(
			messages: messages(
				latestUserMessage: latestUserMessage,
				conversationContext: conversationContext,
				previous: previous
			),
			apiKey: apiKey,
			model: model
		)
		do {
			return try Self.makeResult(
				from: initial.text,
				previous: previous,
				branchID: branchID,
				latestUserMessage: latestUserMessage,
				usage: initial.usage,
				repairWasRequired: false
			)
		} catch {
			let repaired = try await request(
				messages: messages(
					latestUserMessage: latestUserMessage,
					conversationContext: conversationContext,
					previous: previous
				) + [
					OpenAIChatMessage(role: "assistant", content: initial.text),
					OpenAIChatMessage(
						role: "user",
						content: "The JSON is invalid: \(error.localizedDescription). Return corrected JSON only."
					),
				],
				apiKey: apiKey,
				model: model
			)
			let usage = Self.mergeUsage(initial.usage, repaired.usage)
			do {
				return try Self.makeResult(
					from: repaired.text,
					previous: previous,
					branchID: branchID,
					latestUserMessage: latestUserMessage,
					usage: usage,
					repairWasRequired: true
				)
			} catch {
				return Self.fallbackResult(
					latestUserMessage: latestUserMessage,
					previous: previous,
					branchID: branchID,
					usage: usage
				)
			}
		}
	}
}

private extension ConversationTaskMemoryUpdater {
	static func makeResult(
		from responseText: String,
		previous: ConversationTaskMemory?,
		branchID: String,
		latestUserMessage: String,
		usage: OpenAIResponse.Usage? = nil,
		repairWasRequired: Bool = false,
		now: Date = Date()
	) throws -> ConversationTaskMemoryUpdateResult {
		let reduction = try ConversationTaskMemoryReducer.reduce(
			responseText: responseText,
			previous: previous,
			branchID: branchID,
			latestUserMessage: latestUserMessage,
			now: now
		)
		return ConversationTaskMemoryUpdateResult(
			memory: reduction.memory,
			searchQuery: reduction.searchQuery,
			usage: usage,
			repairWasRequired: repairWasRequired
		)
	}
}

private extension ConversationTaskMemoryUpdater {
	struct RequestResult {
		let text: String
		let usage: OpenAIResponse.Usage?
	}

	func messages(
		latestUserMessage: String,
		conversationContext: String,
		previous: ConversationTaskMemory?
	) -> [OpenAIChatMessage] {
		[
			OpenAIChatMessage(
				role: "system",
				content: """
				Maintain compact task memory for a multi-turn RAG chat and produce the standalone query used for document retrieval. Return JSON only:
				{"search_query":"standalone semantic-search query","goal":"current dialog goal","clarifications":["confirmed detail"],"constraints":["active constraint"],"terms":[{"term":"fixed term","meaning":"meaning agreed with the user"}]}
				The output is the complete current state, not a delta. Preserve prior facts unless the latest user message explicitly changes them. Do not invent details. Keep exact filenames, identifiers, numbers, and user-defined terms. The search query must resolve pronouns using the conversation and memory, but must focus on the latest question. Do not answer the question.
				"""
			),
			OpenAIChatMessage(
				role: "user",
				content: """
				Previous memory:
				\(previous?.promptText ?? "(none)")

				Recent conversation:
				\(conversationContext.isEmpty ? "(none)" : conversationContext)

				Latest user message:
				\(latestUserMessage)
				"""
			),
		]
	}

	func request(
		messages: [OpenAIChatMessage],
		apiKey: String,
		model: AIAdventModel
	) async throws -> RequestResult {
		let response = try await networkClient.makeData(
			from: OpenAIResponseRequest(
				apiKey: apiKey,
				model: model.rawValue,
				messages: messages
			)
		)
		guard let text = response.message?.content,
			!text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
		else {
			throw ConversationTaskMemoryError.emptyModelResponse
		}
		return RequestResult(text: text, usage: response.usage)
	}

	static func fallbackResult(
		latestUserMessage: String,
		previous: ConversationTaskMemory?,
		branchID: String,
		usage: OpenAIResponse.Usage?
	) -> ConversationTaskMemoryUpdateResult {
		let message = ConversationTaskMemoryReducer.limited(latestUserMessage, limit: 600)
		let goal = previous?.goal.trimmingCharacters(in: .whitespacesAndNewlines)
		let preservedGoal = goal.flatMap { $0.isEmpty ? nil : $0 } ?? message
		let memory = ConversationTaskMemory(
			branchID: branchID,
			goal: preservedGoal,
			clarifications: previous?.clarifications ?? [],
			constraints: previous?.constraints ?? [],
			terms: previous?.terms ?? [],
			revision: (previous?.revision ?? 0) + 1,
			createdAt: previous?.createdAt ?? Date(),
			updatedAt: Date()
		)
		let query = [message, previous?.searchContext ?? ""]
			.filter { !$0.isEmpty }
			.joined(separator: "\n")
		return ConversationTaskMemoryUpdateResult(
			memory: memory,
			searchQuery: query,
			usage: usage,
			repairWasRequired: true
		)
	}

	static func mergeUsage(
		_ first: OpenAIResponse.Usage?,
		_ second: OpenAIResponse.Usage?
	) -> OpenAIResponse.Usage? {
		guard let first else { return second }
		guard let second else { return first }
		return first.adding(second)
	}
}
