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

struct MCPServerConfiguration: Equatable, Sendable {
	let id: String
	let title: String
	let endpoint: URL
}

struct MCPToolRoute: Equatable, Sendable {
	let serverID: String
	let nativeToolName: String
}

enum MCPToolExecutionStatus: String, Equatable, Sendable {
	case succeeded
	case failed
}

struct MCPToolExecutionEvent: Identifiable, Equatable, Sendable {
	let id: Int
	let round: Int
	let qualifiedToolName: String
	let serverID: String
	let nativeToolName: String
	let status: MCPToolExecutionStatus
	let durationMilliseconds: Int
	let errorMessage: String?
}

protocol MCPToolServicing: Sendable {
	func availableTools() async throws -> [AgentTool]
	func availableTools(forServerID serverID: String) async throws -> [AgentTool]
	func route(for qualifiedToolName: String) async -> MCPToolRoute?
	func callTool(name: String, argumentsJSON: String) async throws -> String
	func disconnect() async
}

protocol MCPServerClientServicing: Sendable {
	func availableTools() async throws -> [AgentTool]
	func callTool(name: String, argumentsJSON: String) async throws -> String
	func disconnect() async
}

enum MultiMCPToolServiceError: LocalizedError {
	case duplicateServerID(String)
	case invalidServerID(String)
	case duplicateQualifiedTool(String)
	case unavailableServer(String, URL, String)
	case unknownTool(String)
	case toolCallFailed(String, String, String)

	var errorDescription: String? {
		switch self {
			case let .duplicateServerID(id):
				return "MCP server ID is registered more than once: \(id)."
			case let .invalidServerID(id):
				return "Invalid MCP server ID \(id). Use letters, numbers, hyphens, or underscores without '__'."
			case let .duplicateQualifiedTool(name):
				return "MCP tool is registered more than once: \(name)."
			case let .unavailableServer(title, endpoint, details):
				return "Cannot connect to \(title) at \(endpoint.absoluteString). Details: \(details)"
			case let .unknownTool(name):
				return "No MCP server owns tool \(name)."
			case let .toolCallFailed(serverID, toolName, details):
				return "MCP tool \(serverID)/\(toolName) failed. Details: \(details)"
		}
	}
}

actor MultiMCPToolService: MCPToolServicing {
	typealias ClientFactory = @Sendable (MCPServerConfiguration) -> any MCPServerClientServicing

	private let configurations: [MCPServerConfiguration]
	private let clients: [String: any MCPServerClientServicing]
	private var routes: [String: MCPToolRoute] = [:]

	init(
		configurations: [MCPServerConfiguration],
		clientFactory: ClientFactory
	) throws {
		var knownServerIDs: Set<String> = []
		var clients: [String: any MCPServerClientServicing] = [:]

		for configuration in configurations {
			guard Self.isValidServerID(configuration.id) else {
				throw MultiMCPToolServiceError.invalidServerID(configuration.id)
			}
			guard knownServerIDs.insert(configuration.id).inserted else {
				throw MultiMCPToolServiceError.duplicateServerID(configuration.id)
			}
			clients[configuration.id] = clientFactory(configuration)
		}

		self.configurations = configurations
		self.clients = clients
	}

	func availableTools() async throws -> [AgentTool] {
		try await discoverTools(for: configurations)
	}

	func availableTools(forServerID serverID: String) async throws -> [AgentTool] {
		guard let configuration = configurations.first(where: { $0.id == serverID }) else {
			throw MultiMCPToolServiceError.unknownTool(serverID)
		}
		return try await discoverTools(for: [configuration])
	}

	private func discoverTools(
		for selectedConfigurations: [MCPServerConfiguration]
	) async throws -> [AgentTool] {
		routes = [:]
		var aggregatedTools: [AgentTool] = []
		var discoveredRoutes: [String: MCPToolRoute] = [:]

		for configuration in selectedConfigurations {
			guard let client = clients[configuration.id] else {
				continue
			}

			let serverTools: [AgentTool]
			do {
				serverTools = try await client.availableTools()
			} catch {
				throw MultiMCPToolServiceError.unavailableServer(
					configuration.title,
					configuration.endpoint,
					error.localizedDescription
				)
			}

			for tool in serverTools {
				let qualifiedName = Self.qualifiedName(
					serverID: configuration.id,
					nativeToolName: tool.name
				)
				guard discoveredRoutes[qualifiedName] == nil else {
					throw MultiMCPToolServiceError.duplicateQualifiedTool(qualifiedName)
				}

				discoveredRoutes[qualifiedName] = MCPToolRoute(
					serverID: configuration.id,
					nativeToolName: tool.name
				)
				aggregatedTools.append(
					AgentTool(
						name: qualifiedName,
						description: "Server \(configuration.title): \(tool.description)",
						inputSchema: tool.inputSchema
					)
				)
			}
		}

		routes = discoveredRoutes
		return aggregatedTools
	}

	func route(for qualifiedToolName: String) -> MCPToolRoute? {
		routes[qualifiedToolName]
	}

	func callTool(name: String, argumentsJSON: String) async throws -> String {
		guard let route = routes[name], let client = clients[route.serverID] else {
			throw MultiMCPToolServiceError.unknownTool(name)
		}

		do {
			return try await client.callTool(
				name: route.nativeToolName,
				argumentsJSON: argumentsJSON
			)
		} catch {
			throw MultiMCPToolServiceError.toolCallFailed(
				route.serverID,
				route.nativeToolName,
				error.localizedDescription
			)
		}
	}

	func disconnect() async {
		for client in clients.values {
			await client.disconnect()
		}
		routes = [:]
	}

	private static func qualifiedName(serverID: String, nativeToolName: String) -> String {
		"\(serverID)__\(nativeToolName)"
	}

	private static func isValidServerID(_ id: String) -> Bool {
		guard !id.isEmpty, !id.contains("__") else {
			return false
		}

		return id.allSatisfy { character in
			character.isASCII
				&& (character.isLetter
					|| character.isNumber
					|| character == "-"
					|| character == "_")
		}
	}
}
