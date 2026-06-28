import Combine
import Foundation

enum MCPConnectionState {
	case disconnected
	case connecting
	case connected
}

@MainActor
final class MCPViewModel: ObservableObject {
	@Published var serverURL = "https://api.githubcopilot.com/mcp/"
	@Published var personalAccessToken = "" {
		didSet {
			scheduleTokenSave()
		}
	}
	@Published var toolsets = "context,repos"
	@Published var isReadOnly = true
	@Published private(set) var isTokenStored = false
	@Published private(set) var keychainErrorText: String?
	@Published private(set) var connectionState: MCPConnectionState = .disconnected
	@Published private(set) var logLines = [
		"Ready to connect to GitHub MCP."
	]
	@Published private(set) var tools: [MCPToolInfo] = []

	var canTestConnection: Bool {
		connectionState != .connecting
			&& validatedServerURL != nil
			&& !personalAccessToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
	}

	private let tokenStore: any MCPTokenStoring
	private let clientService: any MCPClientServicing
	private var didLoadToken = false
	private var tokenSaveTask: Task<Void, Never>?
	private var connectionTask: Task<Void, Never>?

	init(
		tokenStore: any MCPTokenStoring,
		clientService: any MCPClientServicing
	) {
		self.tokenStore = tokenStore
		self.clientService = clientService
	}

	func loadToken() {
		guard !didLoadToken else {
			return
		}

		do {
			if let token = try tokenStore.loadToken() {
				personalAccessToken = token
				isTokenStored = true
			}
			keychainErrorText = nil
		} catch {
			keychainErrorText = error.localizedDescription
		}

		didLoadToken = true
	}

	func flushToken() {
		tokenSaveTask?.cancel()
		storeToken(personalAccessToken)
	}

	func testConnection() {
		guard let endpoint = validatedServerURL, canTestConnection else {
			return
		}

		flushToken()
		connectionTask?.cancel()
		connectionState = .connecting
		tools = []

		let normalizedToolsets = toolsets
			.split(separator: ",")
			.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
			.filter { !$0.isEmpty }
			.joined(separator: ",")
		let configuration = MCPConnectionConfiguration(
			endpoint: endpoint,
			accessToken: personalAccessToken.trimmingCharacters(in: .whitespacesAndNewlines),
			toolsets: normalizedToolsets,
			isReadOnly: isReadOnly
		)

		logLines = [
			"Connecting to \(endpoint.absoluteString)",
			"Toolsets: \(normalizedToolsets.isEmpty ? "GitHub defaults" : normalizedToolsets)",
			"Read-only: \(isReadOnly ? "enabled" : "disabled")",
			"Starting MCP initialize handshake..."
		]

		connectionTask = Task { @MainActor [weak self, clientService] in
			do {
				let tools = try await clientService.connectAndListTools(
					configuration: configuration
				)

				guard !Task.isCancelled, let self else {
					return
				}

				self.tools = tools
				self.connectionState = .connected
				self.logLines.append("MCP handshake completed.")
				self.logLines.append("Received \(tools.count) tools:")
				self.logLines.append(contentsOf: tools.map { tool in
					if let title = tool.title, title != tool.name {
						return "• \(tool.name) — \(title)"
					}
					return "• \(tool.name)"
				})
			} catch is CancellationError {
				guard let self else {
					return
				}

				self.connectionState = .disconnected
				self.logLines.append("Connection cancelled.")
			} catch {
				guard let self else {
					return
				}

				self.connectionState = .disconnected
				self.logLines.append("Connection failed: \(error.localizedDescription)")
			}
		}
	}

	private var validatedServerURL: URL? {
		guard let url = URL(
			string: serverURL.trimmingCharacters(in: .whitespacesAndNewlines)
		), url.scheme == "https", url.host != nil else {
			return nil
		}

		return url
	}

	private func scheduleTokenSave() {
		guard didLoadToken else {
			return
		}

		tokenSaveTask?.cancel()
		let token = personalAccessToken
		tokenSaveTask = Task { @MainActor [weak self] in
			try? await Task.sleep(nanoseconds: 400_000_000)

			guard !Task.isCancelled else {
				return
			}

			self?.storeToken(token)
		}
	}

	private func storeToken(_ token: String) {
		guard didLoadToken else {
			return
		}

		do {
			try tokenStore.storeToken(token)
			isTokenStored = !token.isEmpty
			keychainErrorText = nil
		} catch {
			keychainErrorText = error.localizedDescription
		}
	}
}
