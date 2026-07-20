import Foundation

private actor FakeMCPServerClient: MCPServerClientServicing {
	struct Call: Equatable, Sendable {
		let name: String
		let argumentsJSON: String
	}

	private let tools: [AgentTool]
	private var calls: [Call] = []
	private var disconnected = false

	init(toolNames: [String]) {
		tools = toolNames.map { name in
			AgentTool(
				name: name,
				description: "Fake \(name)",
				inputSchema: .object(["type": .string("object")])
			)
		}
	}

	func availableTools() -> [AgentTool] {
		tools
	}

	func callTool(name: String, argumentsJSON: String) -> String {
		calls.append(Call(name: name, argumentsJSON: argumentsJSON))
		return "result:\(name)"
	}

	func disconnect() {
		disconnected = true
	}

	func recordedCalls() -> [Call] {
		calls
	}

	func wasDisconnected() -> Bool {
		disconnected
	}
}

@main
private enum MCPToolRouterSmoke {
	static func main() async throws {
		let researchClient = FakeMCPServerClient(toolNames: ["search"])
		let documentsClient = FakeMCPServerClient(toolNames: ["search", "compare"])
		let workspaceClient = FakeMCPServerClient(toolNames: ["save_markdown"])
		let clients: [String: any MCPServerClientServicing] = [
			"research": researchClient,
			"documents": documentsClient,
			"workspace": workspaceClient,
		]

		let configurations = [
			MCPServerConfiguration(
				id: "research",
				title: "Research MCP",
				endpoint: URL(string: "http://127.0.0.1:8000/mcp")!
			),
			MCPServerConfiguration(
				id: "documents",
				title: "Documents MCP",
				endpoint: URL(string: "http://127.0.0.1:8001/mcp")!
			),
			MCPServerConfiguration(
				id: "workspace",
				title: "Workspace MCP",
				endpoint: URL(string: "http://127.0.0.1:8002/mcp")!
			),
		]
		let service = try MultiMCPToolService(
			configurations: configurations,
			clientFactory: { configuration in
				clients[configuration.id]!
			}
		)

		let tools = try await service.availableTools()
		precondition(
			tools.map(\.name) == [
				"research__search",
				"documents__search",
				"documents__compare",
				"workspace__save_markdown",
			]
		)

		let route = await service.route(for: "documents__compare")
		precondition(
			route == MCPToolRoute(
				serverID: "documents",
				nativeToolName: "compare"
			)
		)

		let result = try await service.callTool(
			name: "documents__compare",
			argumentsJSON: "{\"contents\":[\"a\",\"b\"]}"
		)
		precondition(result == "result:compare")
		let documentCalls = await documentsClient.recordedCalls()
		let researchCalls = await researchClient.recordedCalls()
		precondition(
			documentCalls == [
				FakeMCPServerClient.Call(
					name: "compare",
					argumentsJSON: "{\"contents\":[\"a\",\"b\"]}"
				)
			]
		)
		precondition(researchCalls.isEmpty)

		let projectOnlyTools = try await service.availableTools(forServerID: "workspace")
		precondition(projectOnlyTools.map(\.name) == ["workspace__save_markdown"])
		let workspaceRoute = await service.route(for: "workspace__save_markdown")
		precondition(
			workspaceRoute == MCPToolRoute(
				serverID: "workspace",
				nativeToolName: "save_markdown"
			)
		)

		do {
			_ = try await service.callTool(name: "unknown__tool", argumentsJSON: "{}")
			preconditionFailure("Unknown qualified tool must fail before a client call")
		} catch MultiMCPToolServiceError.unknownTool("unknown__tool") {
			// Expected.
		}

		await service.disconnect()
		let researchDisconnected = await researchClient.wasDisconnected()
		let documentsDisconnected = await documentsClient.wasDisconnected()
		let workspaceDisconnected = await workspaceClient.wasDisconnected()
		precondition(researchDisconnected && documentsDisconnected && workspaceDisconnected)

		do {
			_ = try MultiMCPToolService(
				configurations: [configurations[0], configurations[0]],
				clientFactory: { _ in researchClient }
			)
			preconditionFailure("Duplicate server IDs must fail during registration")
		} catch MultiMCPToolServiceError.duplicateServerID("research") {
			// Expected.
		}

		print("MCP router smoke test passed")
	}
}
