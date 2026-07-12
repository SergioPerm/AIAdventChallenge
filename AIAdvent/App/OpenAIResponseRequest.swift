import Foundation
import NetworkClient

struct OpenAIResponseRequest: NetworkRequest {
	typealias ResultType = OpenAIResponse

	let apiKey: String?
	let model: String
	let messages: [OpenAIChatMessage]
	let tools: [AgentTool]

	init(
		apiKey: String?,
		model: String,
		messages: [OpenAIChatMessage],
		tools: [AgentTool] = []
	) {
		self.apiKey = apiKey
		self.model = model
		self.messages = messages
		self.tools = tools
	}

	var path: String { "/v1/chat/completions" }
	var method: HTTPMethod { .post }
	var timeoutInterval: TimeInterval { 60 }
	var headers: [String: String]? {
		var headers = ["Content-Type": "application/json"]
		if let apiKey, !apiKey.isEmpty {
			headers["Authorization"] = "Bearer \(apiKey)"
		}
		return headers
	}
	var body: Data? {
		try? JSONEncoder().encode(
			Body(
				model: model,
				messages: messages,
				tools: tools.isEmpty ? nil : tools.map(OpenAIToolDefinition.init),
				toolChoice: tools.isEmpty ? nil : "auto",
				parallelToolCalls: tools.isEmpty ? nil : false
			)
		)
	}
}

struct OllamaTagsRequest: NetworkRequest {
	typealias ResultType = OllamaTagsResponse

	var path: String { "/api/tags" }
	var method: HTTPMethod { .get }
}

struct OllamaTagsResponse: Decodable {
	let models: [Model]

	struct Model: Decodable {
		let name: String
	}
}

struct OpenAIChatMessage: Encodable {
	let role: String
	let content: String?
	let toolCalls: [OpenAIToolCall]?
	let toolCallID: String?

	init(role: String, content: String) {
		self.role = role
		self.content = content
		self.toolCalls = nil
		self.toolCallID = nil
	}

	static func assistantToolCall(
		content: String?,
		toolCalls: [OpenAIToolCall]
	) -> OpenAIChatMessage {
		OpenAIChatMessage(
			role: "assistant",
			content: content,
			toolCalls: toolCalls,
			toolCallID: nil
		)
	}

	static func toolResult(
		toolCallID: String,
		content: String
	) -> OpenAIChatMessage {
		OpenAIChatMessage(
			role: "tool",
			content: content,
			toolCalls: nil,
			toolCallID: toolCallID
		)
	}

	private init(
		role: String,
		content: String?,
		toolCalls: [OpenAIToolCall]?,
		toolCallID: String?
	) {
		self.role = role
		self.content = content
		self.toolCalls = toolCalls
		self.toolCallID = toolCallID
	}

	private enum CodingKeys: String, CodingKey {
		case role
		case content
		case toolCalls = "tool_calls"
		case toolCallID = "tool_call_id"
	}
}

struct OpenAIToolCall: Codable, Equatable {
	let id: String
	let type: String
	let function: Function

	struct Function: Codable, Equatable {
		let name: String
		let arguments: String
	}
}

private struct OpenAIToolDefinition: Encodable {
	let type = "function"
	let function: Function

	init(tool: AgentTool) {
		function = Function(
			name: tool.name,
			description: tool.description,
			parameters: tool.inputSchema
		)
	}

	struct Function: Encodable {
		let name: String
		let description: String
		let parameters: JSONValue
	}
}

private extension OpenAIResponseRequest {
	struct Body: Encodable {
		let model: String
		let messages: [OpenAIChatMessage]
		let tools: [OpenAIToolDefinition]?
		let toolChoice: String?
		let parallelToolCalls: Bool?

		private enum CodingKeys: String, CodingKey {
			case model
			case messages
			case tools
			case toolChoice = "tool_choice"
			case parallelToolCalls = "parallel_tool_calls"
		}
	}
}

struct OpenAIResponse: Decodable {
	let choices: [Choice]?
	let usage: Usage?

	var message: Message? {
		choices?.first?.message
	}

	var text: String {
		guard let content = message?.content, !content.isEmpty else {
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
		let content: String?
		let toolCalls: [OpenAIToolCall]?

		private enum CodingKeys: String, CodingKey {
			case content
			case toolCalls = "tool_calls"
		}
	}

	struct Usage: Decodable {
		let inputTokens: Int?
		let outputTokens: Int?
		let totalTokens: Int?
		let promptTokensDetails: PromptTokensDetails?

		var cachedInputTokens: Int? {
			promptTokensDetails?.cachedTokens
		}

		func adding(_ other: Usage?) -> Usage {
			guard let other else {
				return self
			}

			return Usage(
				inputTokens: (inputTokens ?? 0) + (other.inputTokens ?? 0),
				outputTokens: (outputTokens ?? 0) + (other.outputTokens ?? 0),
				totalTokens: (totalTokens ?? 0) + (other.totalTokens ?? 0),
				promptTokensDetails: PromptTokensDetails(
					cachedTokens: (cachedInputTokens ?? 0) + (other.cachedInputTokens ?? 0)
				)
			)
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
