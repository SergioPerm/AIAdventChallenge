import Foundation
import NetworkClient

struct RAGQueryRewriteResult {
	let query: String
	let usage: OpenAIResponse.Usage?
	let duration: TimeInterval
}

struct RAGQueryRewriter {
	let networkClient: NetworkClient

	func rewrite(
		question: String,
		conversationContext: String,
		apiKey: String,
		model: AIAdventModel
	) async throws -> RAGQueryRewriteResult {
		let prompt = """
		Rewrite the latest user question as one concise, standalone semantic-search query.
		Preserve exact filenames, type names, function names, identifiers, numbers, and product names.
		Resolve references using the conversation context when possible.
		Do not answer the question. Return only the rewritten query without quotes or explanation.

		Conversation context:
		\(conversationContext.isEmpty ? "(none)" : conversationContext)

		Latest question:
		\(question)
		"""
		let startedAt = Date()
		let response = try await networkClient.makeData(
			from: OpenAIResponseRequest(
				apiKey: apiKey,
				model: model.rawValue,
				messages: [
					OpenAIChatMessage(
						role: "system",
						content: "You rewrite questions for document retrieval. Output one search query only."
					),
					OpenAIChatMessage(role: "user", content: prompt),
				]
			)
		)
		guard let content = response.message?.content else {
			throw RAGQueryRewriteError.emptyResponse
		}
		let query = normalize(content)
		guard !query.isEmpty else {
			throw RAGQueryRewriteError.emptyResponse
		}
		return RAGQueryRewriteResult(
			query: query,
			usage: response.usage,
			duration: Date().timeIntervalSince(startedAt)
		)
	}

	private func normalize(_ value: String) -> String {
		var result = value.trimmingCharacters(in: .whitespacesAndNewlines)
		if result.hasPrefix("```") && result.hasSuffix("```") {
			result = result
				.replacingOccurrences(of: "```text", with: "")
				.replacingOccurrences(of: "```", with: "")
				.trimmingCharacters(in: .whitespacesAndNewlines)
		}
		if result.count >= 2,
			(result.hasPrefix("\"") && result.hasSuffix("\"")
				|| result.hasPrefix("'") && result.hasSuffix("'"))
		{
			result.removeFirst()
			result.removeLast()
		}
		return result
	}
}

private enum RAGQueryRewriteError: LocalizedError {
	case emptyResponse

	var errorDescription: String? {
		"The model returned an empty query rewrite. Enhanced RAG was not executed."
	}
}
