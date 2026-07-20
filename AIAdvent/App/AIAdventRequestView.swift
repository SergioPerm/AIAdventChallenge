import SwiftUI

struct AIAdventRequestView: View {
	@StateObject private var viewModel: AIAdventRequestViewModel
	@State private var scrollTask: Task<Void, Never>?
	@State private var isMemoryPresented = false

	init(viewModel: AIAdventRequestViewModel) {
		_viewModel = StateObject(wrappedValue: viewModel)
	}

	var body: some View {
		VStack(spacing: 0) {
			header
			metricsPanel

			ScrollViewReader { proxy in
				ScrollView {
					LazyVStack(spacing: 12) {
						ForEach(viewModel.messages) { message in
							ChatMessageRow(message: message)
								.contextMenu {
									Button("Save to short-term") {
										viewModel.saveMessageToMemory(message, layer: .shortTerm)
									}
									Button("Save to working") {
										viewModel.saveMessageToMemory(message, layer: .working)
									}
									Button("Save to long-term") {
										viewModel.saveMessageToMemory(message, layer: .longTerm)
									}
								}
								.id(message.id)
						}
					}
					.padding(.horizontal, 16)
					.padding(.vertical, 18)
				}
				.onAppear {
					scrollToBottom(proxy)
				}
				.onChange(of: viewModel.messages.count) { _ in
					scrollToBottom(proxy)
				}
			}

			if let errorText = viewModel.errorText {
				Text(errorText)
					.font(.footnote)
					.foregroundStyle(.red)
					.frame(maxWidth: .infinity, alignment: .leading)
					.padding(.horizontal, 16)
					.padding(.bottom, 8)
			}

			inputBar
		}
		.background(Color.appBackground)
		.sheet(isPresented: $isMemoryPresented) {
			MemoryLayersView(viewModel: viewModel)
		}
	}
}

private extension AIAdventRequestView {
	var header: some View {
		VStack(spacing: 12) {
			HStack {
				Text("AI Agent")
					.font(.headline)

				Spacer()

				Button {
					viewModel.clearHistoryButtonTapped()
				} label: {
					Image(systemName: "trash")
						.imageScale(.medium)
						.frame(width: 32, height: 32)
				}
				.buttonStyle(.plain)
				.foregroundStyle(.red)
				.disabled(viewModel.isLoading || viewModel.messages.isEmpty)

				Button {
					isMemoryPresented = true
				} label: {
					Image(systemName: "brain")
						.imageScale(.medium)
						.frame(width: 32, height: 32)
				}
				.buttonStyle(.bordered)

				Picker(
					"Mode",
					selection: Binding(
						get: { viewModel.selectedChatMode },
						set: { viewModel.selectChatMode($0) }
					)
				) {
					ForEach(ChatMode.allCases) { mode in
						Text(mode.title).tag(mode)
					}
				}
				.pickerStyle(.menu)
				.disabled(viewModel.isLoading)
			}

			if viewModel.selectedChatMode == .day29OptimizedLocalLLM {
				Picker("Profile", selection: Binding(
					get: { viewModel.ollamaOptimizationProfile },
					set: { viewModel.selectOllamaOptimizationProfile($0) }
				)) {
					ForEach(OllamaOptimizationProfile.allCases) { profile in
						Text(profile.title).tag(profile)
					}
				}
				Text("Q4_K_M · temperature \(viewModel.ollamaTemperature, specifier: "%.1f") · max \(viewModel.ollamaMaxTokens) · context \(viewModel.ollamaContextWindow)")
					.font(.caption)
					.foregroundStyle(.secondary)
			} else if viewModel.selectedChatMode == .day28OllamaRAG {
				Picker("Generation", selection: $viewModel.selectedProvider) {
					ForEach(LLMProvider.allCases) { provider in
						Text(provider.title).tag(provider)
					}
				}
				.pickerStyle(.menu)
				.disabled(viewModel.isLoading)
			}

			if viewModel.selectedProvider == .openAI {
				Picker("Model", selection: $viewModel.selectedModel) {
					ForEach(AIAdventModel.allCases.filter { $0 != .local }) { model in
						Text("\(model.title) · \(model.subtitle)")
							.tag(model)
					}
				}
				.pickerStyle(.menu)
				.disabled(viewModel.isLoading)

				SecureField("API key", text: $viewModel.apiKey)
					.platformPasswordInput()
					.padding(.horizontal, 12)
					.frame(height: 44)
					.background(Color.appSecondaryBackground)
					.clipShape(RoundedRectangle(cornerRadius: 8))
			} else {
				HStack(spacing: 10) {
					TextField("Ollama model", text: $viewModel.ollamaModel)
						.textFieldStyle(.plain)
						.padding(.horizontal, 12)
						.frame(height: 40)
						.background(Color.appSecondaryBackground)
						.clipShape(RoundedRectangle(cornerRadius: 8))

					Button {
						Task { await viewModel.checkOllamaConnection() }
					} label: {
						if viewModel.isCheckingOllama {
							ProgressView()
						} else {
							Text("Check Ollama")
						}
					}
					.buttonStyle(.bordered)
					.disabled(viewModel.isLoading || viewModel.isCheckingOllama)
				}

				Text(viewModel.ollamaConnectionStatus ?? "Local endpoint: http://127.0.0.1:11434")
					.font(.caption)
					.foregroundStyle(.secondary)
					.frame(maxWidth: .infinity, alignment: .leading)
			}
		}
		.padding(16)
		.background(Color.appBackground)
		.overlay(alignment: .bottom) {
			Divider()
		}
	}

	var metricsPanel: some View {
		VStack(alignment: .leading, spacing: 8) {
			HStack(spacing: 12) {
				MetricColumn(title: "Request", value: lastInputTokensText)
				MetricColumn(title: "Response", value: lastOutputTokensText)
				MetricColumn(title: "Last total", value: lastTotalTokensText)
			}

			HStack(spacing: 12) {
				MetricColumn(title: "Dialog total", value: accumulatedTokensText)
				MetricColumn(title: "Cost", value: accumulatedCostText)
				MetricColumn(title: "Context", value: contextText)
			}

			HStack(spacing: 12) {
				MetricColumn(title: "Layers", value: includedLayersText)
				MetricColumn(title: "Memory", value: memoryText)
				MetricColumn(title: "Profile", value: activeProfileText)
			}

			HStack(spacing: 12) {
				MetricColumn(title: "Task", value: activeTaskText)
				MetricColumn(title: "Task state", value: taskStatusText)
				MetricColumn(title: "Invariants", value: invariantsText)
			}

			if let warningText = viewModel.usageSummary.contextWarningText {
				Text(warningText)
					.font(.caption)
					.foregroundStyle(.orange)
					.frame(maxWidth: .infinity, alignment: .leading)
			}
		}
		.padding(.horizontal, 16)
		.padding(.vertical, 10)
		.background(Color.appSecondaryBackground)
		.overlay(alignment: .bottom) {
			Divider()
		}
	}

	var inputBar: some View {
		HStack(alignment: .bottom, spacing: 10) {
			TextField("Message or /help <project question>", text: $viewModel.inputText)
				.textFieldStyle(.plain)
				.padding(.horizontal, 12)
				.frame(height: 40)
				.background(Color.appSecondaryBackground)
				.clipShape(RoundedRectangle(cornerRadius: 8))
				.disabled(viewModel.isLoading)

			Button {
				Task {
					await viewModel.sendButtonTapped()
				}
			} label: {
				Group {
					if viewModel.isLoading {
						ProgressView()
							.tint(.white)
					} else {
						Image(systemName: "paperplane.fill")
							.imageScale(.medium)
					}
				}
				.frame(width: 40, height: 40)
			}
			.buttonStyle(.borderedProminent)
			.disabled(!viewModel.canSend)
		}
		.padding(16)
		.background(Color.appBackground)
		.overlay(alignment: .top) {
			Divider()
		}
	}

	func scrollToBottom(_ proxy: ScrollViewProxy) {
		guard let lastMessageID = viewModel.messages.last?.id else {
			return
		}

		scrollTask?.cancel()
		scrollTask = Task { @MainActor in
			try? await Task.sleep(nanoseconds: 80_000_000)

			guard !Task.isCancelled else {
				return
			}

			proxy.scrollTo(lastMessageID, anchor: .bottom)
		}
	}

	var lastInputTokensText: String {
		tokenText(viewModel.usageSummary.lastMetrics?.inputTokens)
	}

	var lastOutputTokensText: String {
		tokenText(viewModel.usageSummary.lastMetrics?.outputTokens)
	}

	var lastTotalTokensText: String {
		tokenText(viewModel.usageSummary.lastMetrics?.totalTokens)
	}

	var accumulatedTokensText: String {
		tokenText(viewModel.usageSummary.accumulatedTotalTokens)
	}

	var accumulatedCostText: String {
		costText(viewModel.usageSummary.accumulatedCost)
	}

	var contextText: String {
		guard let lastMetrics = viewModel.usageSummary.lastMetrics,
			  let inputTokens = lastMetrics.inputTokens else {
			return "-"
		}

		let percent = Double(inputTokens) / Double(lastMetrics.model.contextLimit) * 100
		return String(format: "%.1f%%", percent)
	}

	var memoryText: String {
		let count = viewModel.shortTermMemory.count + viewModel.workingMemory.count + viewModel.longTermMemory.count
		return "\(count) items"
	}

	var activeProfileText: String {
		viewModel.activeProfile?.name ?? "off"
	}

	var activeTaskText: String {
		viewModel.taskState?.stage.title ?? "off"
	}

	var taskStatusText: String {
		guard let taskState = viewModel.taskState else {
			return "-"
		}

		if taskState.isPaused {
			return "paused"
		}

		return taskState.isCompleted ? "done" : "active"
	}

	var taskExpectedText: String {
		guard let expectedAction = viewModel.taskState?.expectedAction,
			  !expectedAction.isEmpty else {
			return "-"
		}

		return expectedAction
	}

	var invariantsText: String {
		"\(viewModel.activeInvariants.count) active"
	}

	var includedLayersText: String {
		let layers = MemoryLayer.allCases
			.filter { viewModel.memoryLayerSettings.includes($0) }
			.map {
				switch $0 {
					case .shortTerm:
						return "S"
					case .working:
						return "W"
					case .longTerm:
						return "L"
				}
			}
			.joined(separator: "/")
		return layers.isEmpty ? "off" : layers
	}

	func tokenText(_ value: Int?) -> String {
		guard let value else {
			return "-"
		}

		return value.formatted()
	}

	func costText(_ value: Double) -> String {
		if value == 0 {
			return "-"
		}

		if value >= 0.01 {
			return String(format: "$%.4f", value)
		}

		return String(format: "$%.6f", value)
	}
}

private struct MetricColumn: View {
	let title: String
	let value: String

	var body: some View {
		VStack(alignment: .leading, spacing: 2) {
			Text(title)
				.font(.caption2)
				.foregroundStyle(.secondary)
				.lineLimit(1)

			Text(value)
				.font(.caption.monospacedDigit())
				.foregroundStyle(.primary)
				.lineLimit(1)
				.minimumScaleFactor(0.75)
		}
		.frame(maxWidth: .infinity, alignment: .leading)
	}
}

private struct ChatMessageRow: View {
	let message: ChatMessage

	private var isUserMessage: Bool {
		message.role == .user
	}

	var body: some View {
		HStack(alignment: .bottom) {
			if isUserMessage {
				Spacer(minLength: 44)
			}

			Text(message.text)
				.font(.body)
				.foregroundStyle(isUserMessage ? .white : .primary)
				.padding(.horizontal, 14)
				.padding(.vertical, 10)
				.background(isUserMessage ? Color.accentColor : Color.appSecondaryBackground)
				.clipShape(RoundedRectangle(cornerRadius: 8))
				.frame(maxWidth: .infinity, alignment: isUserMessage ? .trailing : .leading)

			if !isUserMessage {
				Spacer(minLength: 44)
			}
		}
	}
}
