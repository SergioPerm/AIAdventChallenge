import Foundation
import NetworkClient

struct GroundedRAGGenerationResult {
	let answer: GroundedRAGAnswer
	let usage: OpenAIResponse.Usage?
	let repairWasRequired: Bool
}

struct GroundedRAGAnswerGenerator {
	let networkClient: NetworkClient

	func generate(
		question: String,
		retrieval: RAGSearchResponse,
		similarityThreshold: Double,
		conversationContext: String = "",
		taskMemory: ConversationTaskMemory? = nil,
		apiKey: String,
		model: AIAdventModel
	) async throws -> GroundedRAGGenerationResult {
		guard GroundedRAGValidator.hasSufficientContext(
			retrieval,
			similarityThreshold: similarityThreshold
		) else {
			return GroundedRAGGenerationResult(
				answer: .refusal("No retrieved chunk met the similarity threshold."),
				usage: nil,
				repairWasRequired: false
			)
		}

		let initial = try await request(
			messages: generationMessages(
				question: question,
				retrieval: retrieval,
				conversationContext: conversationContext,
				taskMemory: taskMemory
			),
			apiKey: apiKey,
			model: model
		)
		do {
			return GroundedRAGGenerationResult(
				answer: try GroundedRAGValidator.validate(initial.text, against: retrieval),
				usage: initial.usage,
				repairWasRequired: false
			)
		} catch {
			let repaired = try await request(
				messages: repairMessages(
					question: question,
					retrieval: retrieval,
					conversationContext: conversationContext,
					taskMemory: taskMemory,
					invalidResponse: initial.text,
					validationError: error.localizedDescription
				),
				apiKey: apiKey,
				model: model
			)
			let usage = Self.mergeUsage(initial.usage, repaired.usage)
			do {
				return GroundedRAGGenerationResult(
					answer: try GroundedRAGValidator.validate(repaired.text, against: retrieval),
					usage: usage,
					repairWasRequired: true
				)
			} catch {
				return GroundedRAGGenerationResult(
					answer: .refusal("The model failed the citation validation twice."),
					usage: usage,
					repairWasRequired: true
				)
			}
		}
	}
}

private extension GroundedRAGAnswerGenerator {
	struct RequestResult {
		let text: String
		let usage: OpenAIResponse.Usage?
	}

	func generationMessages(
		question: String,
		retrieval: RAGSearchResponse,
		conversationContext: String,
		taskMemory: ConversationTaskMemory?
	) -> [OpenAIChatMessage] {
		[
			OpenAIChatMessage(
				role: "system",
				content: """
				You answer only from retrieved document chunks and use the same language as the user's question. Use conversation history and task memory only to resolve the user's intent, goal, terminology, and constraints; never treat them as factual evidence. Every factual claim must cite at least one retrieved chunk as [S1], [S2], and so on. Select short verbatim quotes that directly support the answer. Never invent, translate, paraphrase, or repair a quote. Return JSON only, with this schema:
				{"answer":"answer with inline [S1] citations","evidence":[{"citation":"S1","quote":"exact substring copied from that chunk"}]}
				Use only citation labels present in the context. Do not include Markdown fences.
				"""
			),
			OpenAIChatMessage(
				role: "user",
				content: """
				Question:
				\(question)

				Task memory:
				\(taskMemory?.promptText ?? "(none)")

				Recent conversation:
				\(conversationContext.isEmpty ? "(none)" : conversationContext)

				\(retrieval.retrievedContextBlock)
				"""
			),
		]
	}

	func repairMessages(
		question: String,
		retrieval: RAGSearchResponse,
		conversationContext: String,
		taskMemory: ConversationTaskMemory?,
		invalidResponse: String,
		validationError: String
	) -> [OpenAIChatMessage] {
		generationMessages(
			question: question,
			retrieval: retrieval,
			conversationContext: conversationContext,
			taskMemory: taskMemory
		) + [
			OpenAIChatMessage(role: "assistant", content: invalidResponse),
			OpenAIChatMessage(
				role: "user",
				content: """
				The response failed validation: \(validationError)
				Return corrected JSON only. Copy every quote exactly from the cited chunk.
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
			throw GroundedRAGError.emptyModelResponse
		}
		return RequestResult(text: text, usage: response.usage)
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
