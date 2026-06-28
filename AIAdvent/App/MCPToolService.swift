import Foundation

enum JSONValue: Codable, Equatable, Sendable {
	case null
	case bool(Bool)
	case int(Int)
	case double(Double)
	case string(String)
	case array([JSONValue])
	case object([String: JSONValue])

	init(from decoder: Decoder) throws {
		let container = try decoder.singleValueContainer()

		if container.decodeNil() {
			self = .null
		} else if let value = try? container.decode(Bool.self) {
			self = .bool(value)
		} else if let value = try? container.decode(Int.self) {
			self = .int(value)
		} else if let value = try? container.decode(Double.self) {
			self = .double(value)
		} else if let value = try? container.decode(String.self) {
			self = .string(value)
		} else if let value = try? container.decode([JSONValue].self) {
			self = .array(value)
		} else if let value = try? container.decode([String: JSONValue].self) {
			self = .object(value)
		} else {
			throw DecodingError.dataCorruptedError(
				in: container,
				debugDescription: "Unsupported JSON value"
			)
		}
	}

	func encode(to encoder: Encoder) throws {
		var container = encoder.singleValueContainer()

		switch self {
			case .null:
				try container.encodeNil()
			case let .bool(value):
				try container.encode(value)
			case let .int(value):
				try container.encode(value)
			case let .double(value):
				try container.encode(value)
			case let .string(value):
				try container.encode(value)
			case let .array(value):
				try container.encode(value)
			case let .object(value):
				try container.encode(value)
		}
	}
}

struct AgentTool: Equatable, Sendable {
	let name: String
	let description: String
	let inputSchema: JSONValue
}

protocol MCPToolServicing: Sendable {
	func availableTools() async throws -> [AgentTool]
	func callTool(name: String, argumentsJSON: String) async throws -> String
	func disconnect() async
}
