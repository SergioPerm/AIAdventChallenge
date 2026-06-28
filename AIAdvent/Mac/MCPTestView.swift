import SwiftUI

struct MCPTestView: View {
	@ObservedObject var viewModel: MCPViewModel

	var body: some View {
		VStack(spacing: 0) {
			header

			VStack(alignment: .leading, spacing: 18) {
				configuration

				Text("Connection log")
					.font(.headline)

				ScrollView {
					Text(viewModel.logLines.joined(separator: "\n"))
						.font(.body.monospaced())
						.textSelection(.enabled)
						.frame(maxWidth: .infinity, alignment: .topLeading)
						.padding(16)
				}
				.background(Color.appSecondaryBackground)
				.clipShape(RoundedRectangle(cornerRadius: 8))
				.overlay {
					RoundedRectangle(cornerRadius: 8)
						.stroke(Color.secondary.opacity(0.2))
				}

				HStack {
					Spacer()

					Button("Test MCP") {
						viewModel.testConnection()
					}
					.buttonStyle(.borderedProminent)
					.controlSize(.large)
					.disabled(!viewModel.canTestConnection)
					.help("Connect to GitHub MCP and request the available tools")
				}
			}
			.padding(24)
			.frame(maxWidth: 920, maxHeight: .infinity)
			.frame(maxWidth: .infinity)
		}
		.background(Color.appBackground)
		.onAppear(perform: viewModel.loadToken)
		.onDisappear(perform: viewModel.flushToken)
	}

	private var configuration: some View {
		GroupBox("GitHub MCP configuration") {
			VStack(spacing: 12) {
				configurationRow("Server URL") {
					TextField("Server URL", text: $viewModel.serverURL)
						.textFieldStyle(.roundedBorder)
				}

				configurationRow("Personal access token") {
					VStack(alignment: .leading, spacing: 4) {
						SecureField("GitHub PAT", text: $viewModel.personalAccessToken)
							.textFieldStyle(.roundedBorder)
							.platformPasswordInput()

						if let errorText = viewModel.keychainErrorText {
							Label(errorText, systemImage: "exclamationmark.triangle.fill")
								.font(.caption)
								.foregroundStyle(.red)
						} else {
							Label(
								viewModel.isTokenStored ? "Stored in macOS Keychain" : "Will be stored in macOS Keychain",
								systemImage: "lock.fill"
							)
							.font(.caption)
							.foregroundStyle(.secondary)
						}
					}
				}

				configurationRow("Toolsets") {
					VStack(alignment: .leading, spacing: 4) {
						TextField("Comma-separated toolsets", text: $viewModel.toolsets)
							.textFieldStyle(.roundedBorder)
						Text("Use context,repos for the initial read-only connection test")
							.font(.caption)
							.foregroundStyle(.secondary)
					}
				}

				configurationRow("Access") {
					Toggle("Read-only", isOn: $viewModel.isReadOnly)
						.toggleStyle(.switch)
				}
			}
			.padding(.top, 6)
		}
		.disabled(viewModel.connectionState == .connecting)
	}

	private func configurationRow<Content: View>(
		_ title: String,
		@ViewBuilder content: () -> Content
	) -> some View {
		HStack(alignment: .firstTextBaseline, spacing: 12) {
			Text(title)
				.foregroundStyle(.secondary)
				.frame(width: 150, alignment: .leading)

			content()
				.frame(maxWidth: .infinity, alignment: .leading)
		}
	}

	private var header: some View {
		HStack(spacing: 12) {
			VStack(alignment: .leading, spacing: 2) {
				Text("GitHub MCP Inspector")
					.font(.headline)
				Text("Connect to GitHub's remote server and inspect its available tools")
					.font(.caption)
					.foregroundStyle(.secondary)
			}

			Spacer()

			Label(connectionTitle, systemImage: "circle.fill")
				.font(.caption.weight(.medium))
				.foregroundStyle(connectionColor)
				.padding(.horizontal, 10)
				.padding(.vertical, 6)
				.background(Color.appSecondaryBackground)
				.clipShape(Capsule())
		}
		.padding(.horizontal, 24)
		.padding(.vertical, 14)
		.overlay(alignment: .bottom) {
			Divider()
		}
	}

	private var connectionTitle: String {
		switch viewModel.connectionState {
			case .disconnected:
				return "Not connected"
			case .connecting:
				return "Connecting"
			case .connected:
				return "Connected"
		}
	}

	private var connectionColor: Color {
		switch viewModel.connectionState {
			case .disconnected:
				return .secondary
			case .connecting:
				return .orange
			case .connected:
				return .green
		}
	}
}
