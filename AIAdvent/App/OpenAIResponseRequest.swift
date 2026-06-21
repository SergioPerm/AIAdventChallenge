import Foundation
import NetworkClient

struct OpenAIResponseRequest: NetworkRequest {
	typealias ResultType = OpenAIResponse

	let apiKey: String
	let model: String
	let messages: [OpenAIChatMessage]

	var path: String { "/v1/chat/completions" }
	var method: HTTPMethod { .post }
	var timeoutInterval: TimeInterval { 60 }
	var headers: [String: String]? {
		[
			"Authorization": "Bearer \(apiKey)",
			"Content-Type": "application/json"
		]
	}
	var body: Data? {
		try? JSONEncoder().encode(
			Body(
				model: model,
				messages: messages
			)
		)
	}
}

struct OpenAIChatMessage: Encodable {
	let role: String
	let content: String
}

private extension OpenAIResponseRequest {
	struct Body: Encodable {
		let model: String
		let messages: [OpenAIChatMessage]
	}
}

struct OpenAIResponse: Decodable {
	let choices: [Choice]?
	let usage: Usage?

	var text: String {
		guard let content = choices?.first?.message.content, !content.isEmpty else {
			return "Empty response"
		}
		return content
	}
}

extension OpenAIResponse {
	struct Choice: Decodable {
		let message: Message
	}

	struct Message: Decodable {
		let content: String
	}

	struct Usage: Decodable {
		let inputTokens: Int?
		let outputTokens: Int?
		let totalTokens: Int?
		let promptTokensDetails: PromptTokensDetails?

		var cachedInputTokens: Int? {
			promptTokensDetails?.cachedTokens
		}

		private enum CodingKeys: String, CodingKey {
			case inputTokens = "prompt_tokens"
			case outputTokens = "completion_tokens"
			case totalTokens = "total_tokens"
			case promptTokensDetails = "prompt_tokens_details"
		}
	}

	struct PromptTokensDetails: Decodable {
		let cachedTokens: Int?

		private enum CodingKeys: String, CodingKey {
			case cachedTokens = "cached_tokens"
		}
	}
}
