import Foundation
import MCP

enum MCPClientServiceError: LocalizedError {
	case invalidArguments
	case invalidToolSchema(String)
	case toolFailed(String)

	var errorDescription: String? {
		switch self {
			case .invalidArguments:
				return "The model returned invalid JSON arguments for the MCP tool."
			case let .invalidToolSchema(name):
				return "MCP returned an invalid input schema for tool \(name)."
			case let .toolFailed(message):
				return message
		}
	}
}

actor SwiftMCPClientService: MCPToolServicing {
	static let defaultEndpoint = URL(string: "http://127.0.0.1:8000/mcp")!

	private let endpoint: URL
	private var client: Client?

	init(endpoint: URL = SwiftMCPClientService.defaultEndpoint) {
		self.endpoint = endpoint
	}

	func availableTools() async throws -> [AgentTool] {
		let client = try await connectedClient()
		var tools: [Tool] = []
		var cursor: String?

		repeat {
			let page = try await client.listTools(cursor: cursor)
			tools.append(contentsOf: page.tools)
			cursor = page.nextCursor
		} while cursor != nil

		return try tools.map { tool in
			let encodedSchema = try JSONEncoder().encode(tool.inputSchema)
			guard let schema = try? JSONDecoder().decode(JSONValue.self, from: encodedSchema) else {
				throw MCPClientServiceError.invalidToolSchema(tool.name)
			}

			return AgentTool(
				name: tool.name,
				description: tool.description ?? "",
				inputSchema: schema
			)
		}
	}

	func callTool(name: String, argumentsJSON: String) async throws -> String {
		guard let data = argumentsJSON.data(using: .utf8),
			let arguments = try? JSONDecoder().decode([String: Value].self, from: data)
		else {
			throw MCPClientServiceError.invalidArguments
		}

		let client = try await connectedClient()
		let result = try await client.callTool(name: name, arguments: arguments)
		let text = try toolResultText(from: result.content)

		if result.isError == true {
			throw MCPClientServiceError.toolFailed(
				text.isEmpty ? "MCP tool \(name) failed." : text
			)
		}

		return text
	}

	func disconnect() async {
		guard let client else {
			return
		}

		await client.disconnect()
		self.client = nil
	}

	private func connectedClient() async throws -> Client {
		if let client {
			return client
		}

		let client = Client(
			name: "AIAdvent",
			version: "1.0.0",
			title: "AIAdvent Agent"
		)
		let transport = HTTPClientTransport(
			endpoint: endpoint,
			streaming: false
		)

		do {
			try await client.connect(transport: transport)
			self.client = client
			return client
		} catch {
			await client.disconnect()
			throw error
		}
	}

	private func toolResultText(from content: [Tool.Content]) throws -> String {
		let textParts = content.compactMap { item -> String? in
			guard case let .text(text, _, _) = item else {
				return nil
			}
			return text
		}

		if !textParts.isEmpty {
			return textParts.joined(separator: "\n")
		}

		let encoder = JSONEncoder()
		encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
		return String(data: try encoder.encode(content), encoding: .utf8) ?? ""
	}
}
