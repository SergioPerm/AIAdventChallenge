import Foundation
import NetworkClient

struct OpenAIResponseRequest: NetworkRequest {
	typealias ResultType = OpenAIResponse

	let apiKey: String
	let prompt: String
	let temperature: Double?
	let topP: Double?
	let maxOutputTokens: Int?
	let stopSequences: [String]?

	var path: String { "/v1/chat/completions" }
	var method: HTTPMethod { .post }
	var headers: [String: String]? {
		[
			"Authorization": "Bearer \(apiKey)",
			"Content-Type": "application/json"
		]
	}
	var body: Data? {
		try? JSONEncoder().encode(
			Body(
				model: "gpt-4o-mini",
				messages: [
					.init(
						role: "user",
						content: prompt
					)
				],
				temperature: temperature,
				topP: topP,
				maxOutputTokens: maxOutputTokens,
				stopSequences: stopSequences
			)
		)
	}
}

private extension OpenAIResponseRequest {
	struct Body: Encodable {
		let model: String
		let messages: [Message]
		let temperature: Double?
		let topP: Double?
		let maxOutputTokens: Int?
		let stopSequences: [String]?

		private enum CodingKeys: String, CodingKey {
			case model
			case messages
			case temperature
			case topP = "top_p"
			case maxOutputTokens = "max_completion_tokens"
			case stopSequences = "stop"
		}
	}

	struct Message: Encodable {
		let role: String
		let content: String
	}
}

struct OpenAIResponse: Decodable {
	let choices: [Choice]?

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
}
