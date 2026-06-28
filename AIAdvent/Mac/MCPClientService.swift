import Foundation
import MCP

struct MCPConnectionConfiguration: Sendable {
	let endpoint: URL
	let accessToken: String
	let toolsets: String
	let isReadOnly: Bool
}

struct MCPToolInfo: Identifiable, Equatable, Sendable {
	var id: String { name }

	let name: String
	let title: String?
	let description: String?
}

protocol MCPClientServicing: Sendable {
	func connectAndListTools(
		configuration: MCPConnectionConfiguration
	) async throws -> [MCPToolInfo]
	func disconnect() async
}

actor SwiftMCPClientService: MCPClientServicing {
	private var client: Client?

	func connectAndListTools(
		configuration: MCPConnectionConfiguration
	) async throws -> [MCPToolInfo] {
		await disconnect()

		let client = Client(
			name: "AIAdvent",
			version: "1.0.0",
			title: "AIAdvent MCP Inspector"
		)
		let accessToken = configuration.accessToken
		let toolsets = configuration.toolsets
		let isReadOnly = configuration.isReadOnly
		let transport = HTTPClientTransport(
			endpoint: configuration.endpoint,
			streaming: true,
			requestModifier: { request in
				var request = request
				request.setValue(
					"Bearer \(accessToken)",
					forHTTPHeaderField: "Authorization"
				)

				if !toolsets.isEmpty {
					request.setValue(toolsets, forHTTPHeaderField: "X-MCP-Toolsets")
				}

				request.setValue(
					isReadOnly ? "true" : "false",
					forHTTPHeaderField: "X-MCP-Readonly"
				)
				return request
			}
		)

		do {
			try await client.connect(transport: transport)
			let tools = try await fetchAllTools(client: client)
			self.client = client
			return tools.map {
				MCPToolInfo(
					name: $0.name,
					title: $0.title,
					description: $0.description
				)
			}
		} catch {
			await client.disconnect()
			throw error
		}
	}

	func disconnect() async {
		guard let client else {
			return
		}

		await client.disconnect()
		self.client = nil
	}

	private func fetchAllTools(client: Client) async throws -> [Tool] {
		var tools: [Tool] = []
		var cursor: String?

		repeat {
			let page = try await client.listTools(cursor: cursor)
			tools.append(contentsOf: page.tools)
			cursor = page.nextCursor
		} while cursor != nil

		return tools
	}
}
