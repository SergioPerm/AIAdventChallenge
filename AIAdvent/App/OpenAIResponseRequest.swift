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
	let responseFormat: OpenAIResponseFormat?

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
				stopSequences: stopSequences,
				responseFormat: responseFormat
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
		let responseFormat: OpenAIResponseFormat?

		private enum CodingKeys: String, CodingKey {
			case model
			case messages
			case temperature
			case topP = "top_p"
			case maxOutputTokens = "max_completion_tokens"
			case stopSequences = "stop"
			case responseFormat = "response_format"
		}
	}

	struct Message: Encodable {
		let role: String
		let content: String
	}
}

struct OpenAIResponseFormat: Encodable {
	let type: String
	let jsonSchema: JSONSchema

	private enum CodingKeys: String, CodingKey {
		case type
		case jsonSchema = "json_schema"
	}

	static var welcomeSchema: OpenAIResponseFormat {
		OpenAIResponseFormat(
			type: "json_schema",
			jsonSchema: JSONSchema(
				name: "welcome_response",
				strict: true,
				schema: Schema(
					type: "object",
					properties: [
						"title": Property(type: "string", items: nil, minItems: nil, maxItems: nil),
						"bullets": Property(
							type: "array",
							items: ArrayItem(type: "string"),
							minItems: 2,
							maxItems: 2
						)
					],
					required: [
						"title",
						"bullets"
					],
					additionalProperties: false
				)
			)
		)
	}

	struct JSONSchema: Encodable {
		let name: String
		let strict: Bool
		let schema: Schema
	}

	struct Schema: Encodable {
		let type: String
		let properties: [String: Property]
		let required: [String]
		let additionalProperties: Bool

		private enum CodingKeys: String, CodingKey {
			case type
			case properties
			case required
			case additionalProperties = "additionalProperties"
		}
	}

	struct Property: Encodable {
		let type: String
		let items: ArrayItem?
		let minItems: Int?
		let maxItems: Int?
	}

	struct ArrayItem: Encodable {
		let type: String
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
