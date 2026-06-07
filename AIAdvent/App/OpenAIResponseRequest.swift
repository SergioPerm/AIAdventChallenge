import Foundation
import NetworkClient

struct OpenAIResponseRequest: NetworkRequest {
	typealias ResultType = OpenAIResponse

	let apiKey: String
	let model: String
	let prompt: String
	let temperature: Double?
	let topP: Double?
	let maxOutputTokens: Int?
	let stopSequences: [String]?
	let responseFormat: OpenAIResponseFormat?

	init(
		apiKey: String,
		model: String,
		prompt: String,
		temperature: Double? = nil,
		topP: Double? = nil,
		maxOutputTokens: Int? = nil,
		stopSequences: [String]? = nil,
		responseFormat: OpenAIResponseFormat? = nil
	) {
		self.apiKey = apiKey
		self.model = model
		self.prompt = prompt
		self.temperature = temperature
		self.topP = topP
		self.maxOutputTokens = maxOutputTokens
		self.stopSequences = stopSequences
		self.responseFormat = responseFormat
	}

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
				model: model,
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

		func encode(to encoder: Encoder) throws {
			var container = encoder.container(keyedBy: CodingKeys.self)
			try container.encode(model, forKey: .model)
			try container.encode(messages, forKey: .messages)
			try container.encodeIfPresent(temperature, forKey: .temperature)
			try container.encodeIfPresent(topP, forKey: .topP)
			try container.encodeIfPresent(maxOutputTokens, forKey: .maxOutputTokens)
			try container.encodeIfPresent(stopSequences, forKey: .stopSequences)
			try container.encodeIfPresent(responseFormat, forKey: .responseFormat)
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
