import SwiftUI

struct AIAdventDesktopView: View {
	@StateObject private var viewModel: AIAdventRequestViewModel
	@Environment(\.openWindow) private var openWindow
	@FocusState private var isComposerFocused: Bool
	@State private var scrollTask: Task<Void, Never>?
	@State private var isMemoryPresented = false

	init(viewModel: AIAdventRequestViewModel) {
		_viewModel = StateObject(wrappedValue: viewModel)
	}

	var body: some View {
		NavigationSplitView {
			sidebar
				.navigationSplitViewColumnWidth(min: 260, ideal: 300, max: 360)
		} detail: {
			chatContent
		}
		.toolbar {
			ToolbarItemGroup {
				Button(role: .destructive) {
					viewModel.clearHistoryButtonTapped()
				} label: {
					Label("Clear", systemImage: "trash")
				}
				.disabled(viewModel.isLoading || viewModel.messages.isEmpty)

				Button {
					isMemoryPresented = true
				} label: {
					Label("Memory", systemImage: "brain")
				}

				Button {
					openWindow(id: "document-index")
				} label: {
					Label("Document Index", systemImage: "doc.text.magnifyingglass")
				}
			}
		}
		.sheet(isPresented: $isMemoryPresented) {
			MemoryLayersView(viewModel: viewModel)
				.frame(minWidth: 640, minHeight: 620)
		}
	}
}

private extension AIAdventDesktopView {
	var sidebar: some View {
		List {
			Section("Request") {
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
				.disabled(viewModel.isLoading)

				if viewModel.selectedChatMode == .day29OptimizedLocalLLM {
					TextField("Ollama model", text: $viewModel.ollamaModel)
						.disabled(viewModel.isLoading)

					Picker("Profile", selection: Binding(
						get: { viewModel.ollamaOptimizationProfile },
						set: { viewModel.selectOllamaOptimizationProfile($0) }
					)) {
						ForEach(OllamaOptimizationProfile.allCases) { profile in
							Text(profile.title).tag(profile)
						}
					}

					Stepper(
						value: $viewModel.ollamaTemperature,
						in: 0...2,
						step: 0.1
					) {
						Text("Temperature: \(viewModel.ollamaTemperature, specifier: "%.1f")")
					}
					Stepper(
						value: $viewModel.ollamaMaxTokens,
						in: 64...4_096,
						step: 64
					) {
						Text("Max tokens: \(viewModel.ollamaMaxTokens)")
					}
					Stepper(
						value: $viewModel.ollamaContextWindow,
						in: 2_048...32_768,
						step: 2_048
					) {
						Text("Context: \(viewModel.ollamaContextWindow)")
					}
					Toggle("Thinking", isOn: $viewModel.ollamaThinkingEnabled)
					.toggleStyle(.checkbox)
					Text("Quantization: Q4_K_M · seed \(viewModel.ollamaSeed.map(String.init) ?? "random")")
						.font(.caption)
						.foregroundStyle(.secondary)
				} else if viewModel.selectedChatMode == .day28OllamaRAG {
					Picker("Generation", selection: $viewModel.selectedProvider) {
						ForEach(LLMProvider.allCases) { provider in
							Text(provider.title).tag(provider)
						}
					}
					.disabled(viewModel.isLoading)

					if viewModel.selectedProvider == .openAI {
						Picker("Model", selection: $viewModel.selectedModel) {
							ForEach(AIAdventModel.allCases.filter { $0 != .local }) { model in
								Text(model.title).tag(model)
							}
						}
						SecureField("API key", text: $viewModel.apiKey)
							.platformPasswordInput()
					} else {
						TextField("Ollama model", text: $viewModel.ollamaModel)
							.disabled(viewModel.isLoading)
					}
				} else if viewModel.selectedProvider == .openAI {
					Picker("Model", selection: $viewModel.selectedModel) {
						ForEach(AIAdventModel.allCases.filter { $0 != .local }) { model in
							Text(model.title)
								.tag(model)
						}
					}
					.disabled(viewModel.isLoading)

					SecureField("API key", text: $viewModel.apiKey)
						.platformPasswordInput()
				} else {
					TextField("Ollama model", text: $viewModel.ollamaModel)
						.disabled(viewModel.isLoading)

					Button {
						Task { await viewModel.checkOllamaConnection() }
					} label: {
						if viewModel.isCheckingOllama {
							ProgressView()
						} else {
							Text("Check Ollama")
						}
					}
					.disabled(viewModel.isLoading || viewModel.isCheckingOllama)

					Text(viewModel.ollamaConnectionStatus ?? "Local endpoint: http://127.0.0.1:11434")
						.font(.caption)
						.foregroundStyle(.secondary)
				}

				Picker(
					"Profile",
					selection: Binding(
						get: { viewModel.activeProfile?.id ?? "" },
						set: { viewModel.selectProfile($0) }
					)
				) {
					ForEach(viewModel.profiles) { profile in
						Text(profile.name).tag(profile.id)
					}
				}
				.disabled(viewModel.profiles.isEmpty)
			}

			Section("RAG") {
				Picker("Answer mode", selection: $viewModel.ragMode) {
					ForEach(availableRAGModes) { mode in
						Text(mode.title).tag(mode)
					}
				}
				.disabled(viewModel.isLoading)

				if viewModel.ragMode.usesRetrieval {
					Picker("Chunks", selection: $viewModel.ragStrategy) {
						ForEach(RAGChunkStrategy.allCases) { strategy in
							Text(strategy.title).tag(strategy)
						}
					}
					.disabled(viewModel.isLoading)

					Group {
						if viewModel.ragMode.usesEnhancedRetrieval {
							Stepper(
							value: $viewModel.ragCandidateK,
							in: viewModel.ragTopK...50
							) {
								Text("Candidates before: \(viewModel.ragCandidateK)")
							}
							Stepper(
							value: $viewModel.ragTopK,
							in: 1...min(12, viewModel.ragCandidateK)
							) {
								Text("Top-K after: \(viewModel.ragTopK)")
							}
							Stepper(
							value: $viewModel.ragSimilarityThreshold,
							in: 0...0.8,
							step: 0.01
							) {
								Text("Similarity ≥ \(viewModel.ragSimilarityThreshold, specifier: "%.2f")")
							}
						} else {
							Stepper(value: $viewModel.ragTopK, in: 1...12) {
								Text("Top-K: \(viewModel.ragTopK)")
							}
						}
					}
					.disabled(viewModel.isLoading)

					Text(
						viewModel.ragMode.usesConversationTaskMemory
							? "Each turn updates the saved goal, clarifications, constraints, and terms before grounded retrieval."
							: viewModel.ragMode.requiresGroundedAnswer
							? "Every answer is validated against exact quotes and chunk metadata; weak context returns Не знаю."
							: viewModel.ragMode.usesEnhancedRetrieval
								? "OpenAI rewrites the query; Ollama retrieves candidates; threshold and heuristic reranking select the final context."
								: "The original question is embedded locally and top cosine matches are sent to the LLM."
					)
						.font(.caption)
						.foregroundStyle(.secondary)
				}

				if viewModel.ragMode == .ollamaRAG {
					Button {
						Task { await viewModel.checkLocalRAGConnection() }
					} label: {
						if viewModel.isCheckingLocalRAG {
							ProgressView()
						} else {
							Text("Check local RAG")
						}
					}
					.disabled(viewModel.isLoading || viewModel.isCheckingLocalRAG)

					Text(
						viewModel.localRAGConnectionStatus
							?? (
								viewModel.selectedProvider == .ollama
									? "Fully local: embeddinggemma → SQLite index → qwen3:8b"
									: "Local retrieval + cloud generation: embeddinggemma → SQLite index → OpenAI"
							)
					)
					.font(.caption)
					.foregroundStyle(.secondary)
				}

				Button("Open 10-question comparison") {
					openWindow(id: "rag-evaluation")
				}

				Button("Open reranking comparison") {
					openWindow(id: "reranking-evaluation")
				}

				Button("Open citation check") {
					openWindow(id: "citation-evaluation")
				}

				Button("Open memory chat check") {
					openWindow(id: "memory-chat-evaluation")
				}
			}

			if viewModel.selectedProvider == .openAI,
				viewModel.selectedChatMode != .day28OllamaRAG {
			Section("MCP") {
				Toggle(
					"Use MCP orchestration",
					isOn: Binding(
						get: { viewModel.isMCPEnabled },
						set: { viewModel.setMCPEnabled($0) }
					)
				)
				.toggleStyle(.checkbox)
				.disabled(viewModel.isLoading)

				Text("research · :8000")
					.font(.caption.monospaced())
					.foregroundStyle(.secondary)
				Text("documents · :8001")
					.font(.caption.monospaced())
					.foregroundStyle(.secondary)
				Text("workspace · :8002")
					.font(.caption.monospaced())
					.foregroundStyle(.secondary)
				Text("indexing · :8003")
					.font(.caption.monospaced())
					.foregroundStyle(.secondary)
				Text("support CRM · :8005")
					.font(.caption.monospaced())
					.foregroundStyle(.secondary)
				Text("project files · :8006")
					.font(.caption.monospaced())
					.foregroundStyle(.secondary)
				Text("release prep · :8007")
					.font(.caption.monospaced())
					.foregroundStyle(.secondary)

				Text(
					viewModel.selectedChatMode == .day33UserSupportAssistant
						? "Support mode always loads the selected ticket from Support CRM MCP before grounded retrieval."
						: "The model selects tools; the client routes each call to its owning server."
				)
					.font(.caption)
					.foregroundStyle(.secondary)
			}

			if viewModel.selectedChatMode == .day33UserSupportAssistant {
				Section("Support Assistant") {
					Text("Use /support <ticket-id> <question>. Example: /support SUP-1003 Почему не проходит авторизация OpenAI?")
						.font(.caption)
						.textSelection(.enabled)
				}
			}

			if viewModel.selectedChatMode == .day34ProjectFileAssistant {
				Section("Project File Assistant") {
					Text("Give a goal, not a path. Example: Проверь согласованность MCP-конфигурации и подготовь отчёт.")
						.font(.caption)
						.textSelection(.enabled)
					Text("The assistant may write Markdown only to docs/generated/ and returns a unified diff.")
						.font(.caption2)
						.foregroundStyle(.secondary)
				}
			}

			if viewModel.selectedChatMode == .day35ReleaseReadinessAssistant {
				Section("Release Readiness Assistant") {
					Text("Example: Подготовь release package для текущей версии и укажи, что блокирует публикацию.")
						.font(.caption)
						.textSelection(.enabled)
					Text("It collects Git and app-version facts, runs fixed local checks, then writes a report only to docs/generated/.")
						.font(.caption2)
						.foregroundStyle(.secondary)
				}
			}
			}

			if !viewModel.mcpExecutionTrace.isEmpty {
				Section("Last MCP Flow") {
					ForEach(viewModel.mcpExecutionTrace) { event in
						HStack(spacing: 6) {
							Image(
								systemName: event.status == .succeeded
									? "checkmark.circle.fill"
									: "xmark.circle.fill"
							)
							.foregroundStyle(event.status == .succeeded ? .green : .red)

							VStack(alignment: .leading, spacing: 1) {
								Text("\(event.id). \(event.serverID) / \(event.nativeToolName)")
									.font(.caption.monospaced())
								Text("round \(event.round) · \(event.durationMilliseconds) ms")
									.font(.caption2)
									.foregroundStyle(.secondary)
							}
						}
					}
				}
			}

			if let retrieval = viewModel.lastRetrieval {
				Section("Last Retrieval") {
					Text("\(retrieval.retrievalMode) · \(retrieval.strategy) · \(retrieval.embeddingModel)")
						.font(.caption.monospaced())
						.foregroundStyle(.secondary)
					Text("\(retrieval.candidateCount) candidates → \(retrieval.postThresholdCount) passed → \(retrieval.hits.count) final")
						.font(.caption.monospacedDigit())

					if retrieval.originalQuery != retrieval.retrievalQuery {
						Text("Rewrite: \(retrieval.retrievalQuery)")
							.font(.caption)
							.foregroundStyle(.blue)
							.textSelection(.enabled)
					}

					ForEach(retrieval.hits) { hit in
						VStack(alignment: .leading, spacing: 3) {
							HStack {
								Text("S\(hit.rank ?? hit.candidateRank)")
									.font(.caption.bold().monospaced())
								Spacer()
								Text("final \(hit.score, specifier: "%.4f")")
									.font(.caption.monospacedDigit())
							}
							Text("cos \(hit.similarityScore, specifier: "%.4f") · lex \(hit.lexicalScore, specifier: "%.3f") · meta \(hit.metadataScore, specifier: "%.3f")")
								.font(.caption2.monospacedDigit())
								.foregroundStyle(.secondary)
							Text(hit.source)
								.font(.caption)
								.lineLimit(2)
							Text(hit.section)
								.font(.caption2)
								.foregroundStyle(.secondary)
								.lineLimit(2)
						}
						.help(hit.text)
					}

					if !retrieval.filteredOut.isEmpty {
						DisclosureGroup("Filtered out: \(retrieval.filteredOut.count)") {
							ForEach(retrieval.filteredOut) { hit in
								VStack(alignment: .leading, spacing: 2) {
									Text("#\(hit.candidateRank) · \(hit.source)")
										.font(.caption)
									Text(hit.filterReason ?? "Filtered")
										.font(.caption2)
										.foregroundStyle(.secondary)
								}
							}
						}
					}
				}
			}

			if let grounded = viewModel.lastGroundedAnswer {
				Section("Grounding Check") {
					Label(
						grounded.isRefusal ? "Не знаю" : "Validated",
						systemImage: grounded.isRefusal
							? "questionmark.circle.fill"
							: "checkmark.shield.fill"
					)
					.foregroundStyle(grounded.isRefusal ? .orange : .green)
					if grounded.isRefusal {
						Text(grounded.refusalReason ?? "Weak context")
							.font(.caption)
							.foregroundStyle(.secondary)
					} else {
						Text("\(grounded.citations.count) exact quote(s) validated")
							.font(.caption.monospacedDigit())
						ForEach(grounded.citations) { citation in
							Text("\(citation.label) · \(citation.chunkID)")
								.font(.caption2.monospaced())
						}
					}
				}
			}

			if let memory = viewModel.conversationTaskMemory {
				Section("Task Memory") {
					LabeledContent("Revision", value: String(memory.revision))
					VStack(alignment: .leading, spacing: 3) {
						Text("Goal").font(.caption.weight(.semibold))
						Text(memory.goal).font(.caption).textSelection(.enabled)
					}
					DisclosureGroup("Clarifications: \(memory.clarifications.count)") {
						ForEach(memory.clarifications, id: \.self) { Text("• \($0)").font(.caption) }
					}
					DisclosureGroup("Constraints: \(memory.constraints.count)") {
						ForEach(memory.constraints, id: \.self) { Text("• \($0)").font(.caption) }
					}
					DisclosureGroup("Terms: \(memory.terms.count)") {
						ForEach(memory.terms) { term in
							Text("\(term.term) = \(term.meaning)").font(.caption)
						}
					}
					Button("Reset task memory", role: .destructive) {
						viewModel.resetConversationTaskMemory()
					}
				}
			}

			Section("Memory Layers") {
					ForEach(MemoryLayer.allCases) { layer in
						Toggle(
							layer.title,
							isOn: Binding(
								get: { viewModel.memoryLayerSettings.includes(layer) },
								set: { viewModel.setMemoryLayer(layer, isIncluded: $0) }
							)
						)
					}

					Button("Open Memory") {
						isMemoryPresented = true
					}
			}

			Section("Document Index") {
				Button("Build or inspect index") {
					openWindow(id: "document-index")
				}
			}

			Section("Usage") {
					DesktopMetricRow(title: "Request", value: tokenText(viewModel.usageSummary.lastMetrics?.inputTokens))
					DesktopMetricRow(title: "Response", value: tokenText(viewModel.usageSummary.lastMetrics?.outputTokens))
					DesktopMetricRow(title: "Last total", value: tokenText(viewModel.usageSummary.lastMetrics?.totalTokens))
					DesktopMetricRow(title: "Dialog total", value: tokenText(viewModel.usageSummary.accumulatedTotalTokens))
					DesktopMetricRow(title: "Cost", value: costText(viewModel.usageSummary.accumulatedCost))
					DesktopMetricRow(title: "Context", value: contextText)
					DesktopMetricRow(title: "Memory", value: memoryText)
					DesktopMetricRow(title: "Profile", value: activeProfileText)
					DesktopMetricRow(title: "Task", value: activeTaskText)
					DesktopMetricRow(title: "Invariants", value: invariantsText)

					if let warningText = viewModel.usageSummary.contextWarningText {
						Text(warningText)
							.font(.caption)
							.foregroundStyle(.orange)
					}
			}
		}
		.navigationTitle("AIAdvent")
	}

	var chatContent: some View {
		VStack(spacing: 0) {
			chatHeader
			messagesView
			errorView
			composer
		}
		.background(Color.appBackground)
	}

	var chatHeader: some View {
		HStack(spacing: 12) {
			VStack(alignment: .leading, spacing: 2) {
				Text("AI Agent")
					.font(.headline)
					Text("\(activeModelTitle) · \(activeModeTitle) · \(activeProfileText) · task \(activeTaskText) · memory \(includedLayersText)")
					.font(.caption)
					.foregroundStyle(.secondary)
			}

			Spacer()

			if viewModel.isLoading {
				ProgressView()
					.controlSize(.small)
			}
		}
		.padding(.horizontal, 24)
		.padding(.vertical, 14)
		.background(Color.appBackground)
		.overlay(alignment: .bottom) {
			Divider()
		}
	}

	var messagesView: some View {
		ScrollViewReader { proxy in
			ScrollView {
				LazyVStack(spacing: 12) {
					if viewModel.messages.isEmpty {
						emptyState
					} else {
						ForEach(viewModel.messages) { message in
							DesktopChatMessageRow(message: message)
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
				}
				.padding(.horizontal, 24)
				.padding(.vertical, 18)
				.frame(maxWidth: 920)
				.frame(maxWidth: .infinity)
			}
			.onAppear {
				isComposerFocused = true
				scrollToBottom(proxy)
			}
			.onChange(of: viewModel.messages.count) { _ in
				scrollToBottom(proxy)
			}
		}
	}

	var emptyState: some View {
		VStack(spacing: 10) {
			Image(systemName: "message")
				.font(.system(size: 30))
				.foregroundStyle(.secondary)
			Text("Start a conversation")
				.font(.title3.weight(.semibold))
			Text(
				viewModel.selectedProvider == .ollama
					? "Choose the local Ollama model and send the first message."
					: "Choose a model, paste the API key, and send the first message."
			)
				.foregroundStyle(.secondary)
		}
		.multilineTextAlignment(.center)
		.frame(maxWidth: .infinity, minHeight: 360)
	}

	@ViewBuilder
	var errorView: some View {
		if let errorText = viewModel.errorText {
			Text(errorText)
				.font(.footnote)
				.foregroundStyle(.red)
				.frame(maxWidth: .infinity, alignment: .leading)
				.padding(.horizontal, 24)
				.padding(.vertical, 8)
				.background(Color.appBackground)
		}
	}

	var composer: some View {
		HStack(alignment: .bottom, spacing: 10) {
			TextField("Message or /help <project question>", text: $viewModel.inputText, axis: .vertical)
				.textFieldStyle(.plain)
				.lineLimit(1...6)
				.padding(.horizontal, 12)
				.padding(.vertical, 9)
				.background(Color.appSecondaryBackground)
				.clipShape(RoundedRectangle(cornerRadius: 8))
				.focused($isComposerFocused)
				.disabled(viewModel.isLoading)
				.onSubmit {
					sendMessage()
				}

			Button {
				sendMessage()
			} label: {
				if viewModel.isLoading {
					ProgressView()
						.controlSize(.small)
						.frame(width: 34, height: 34)
				} else {
					Image(systemName: "paperplane.fill")
						.frame(width: 34, height: 34)
				}
			}
			.buttonStyle(.borderedProminent)
			.disabled(!viewModel.canSend)
			.keyboardShortcut(.return, modifiers: .command)
		}
		.padding(.horizontal, 24)
		.padding(.vertical, 14)
		.background(Color.appBackground)
		.overlay(alignment: .top) {
			Divider()
		}
	}

	func sendMessage() {
		guard viewModel.canSend else {
			return
		}

		Task {
			await viewModel.sendButtonTapped()
			isComposerFocused = true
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

	var contextText: String {
		guard let lastMetrics = viewModel.usageSummary.lastMetrics,
			  let inputTokens = lastMetrics.inputTokens else {
			return "-"
		}

		let percent = Double(inputTokens) / Double(lastMetrics.model.contextLimit) * 100
		return String(format: "%.1f%%", percent)
	}

	var availableRAGModes: [RAGMode] {
		if viewModel.selectedChatMode == .day28OllamaRAG || viewModel.selectedChatMode == .day29OptimizedLocalLLM {
			return [.ollamaRAG]
		}
		if viewModel.selectedChatMode == .day31DeveloperAssistant {
			return [.developerAssistant]
		}
		if viewModel.selectedChatMode == .day32LocalPRReview {
			return [.pullRequestReview]
		}

		return viewModel.selectedProvider == .ollama
			? [.withoutRAG]
			: RAGMode.allCases
	}

	var activeModelTitle: String {
		viewModel.selectedProvider == .ollama
			? viewModel.ollamaModel
			: viewModel.selectedModel.title
	}

	var activeModeTitle: String {
		viewModel.selectedChatMode == .day29OptimizedLocalLLM
			? "Day 29 — Optimized Local LLM"
			: viewModel.selectedChatMode == .day31DeveloperAssistant
			? "Day 31 — Developer Assistant"
			: viewModel.selectedChatMode == .day32LocalPRReview
			? "Day 32 — AI PR Review"
			: viewModel.ragMode == .ollamaRAG
			? viewModel.ragMode.title
			: viewModel.selectedProvider == .ollama ? "Day 26 — Local LLM" : viewModel.ragMode.title
	}

	var memoryText: String {
		let count = viewModel.shortTermMemory.count + viewModel.workingMemory.count + viewModel.longTermMemory.count
		return "\(count) items"
	}

	var activeProfileText: String {
		viewModel.activeProfile?.name ?? "No profile"
	}

	var activeTaskText: String {
		guard let taskState = viewModel.taskState else {
			return "off"
		}

		if taskState.isPaused {
			return "\(taskState.stage.title) paused"
		}

		return taskState.isCompleted ? "Done" : taskState.stage.title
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

private struct DesktopMetricRow: View {
	let title: String
	let value: String

	var body: some View {
		HStack {
			Text(title)
				.foregroundStyle(.secondary)
			Spacer()
			Text(value)
				.font(.body.monospacedDigit())
				.lineLimit(1)
		}
	}
}

private struct DesktopChatMessageRow: View {
	let message: ChatMessage

	private var isUserMessage: Bool {
		message.role == .user
	}

	var body: some View {
		HStack(alignment: .bottom) {
			if isUserMessage {
				Spacer(minLength: 120)
			}

			VStack(alignment: .leading, spacing: 6) {
				Text(isUserMessage ? "You" : "Assistant")
					.font(.caption.weight(.semibold))
					.foregroundStyle(isUserMessage ? .white.opacity(0.82) : .secondary)

				Text(message.text)
					.textSelection(.enabled)
					.font(.body)
					.foregroundStyle(isUserMessage ? .white : .primary)
			}
			.padding(.horizontal, 14)
			.padding(.vertical, 10)
			.background(isUserMessage ? Color.accentColor : Color.appSecondaryBackground)
			.clipShape(RoundedRectangle(cornerRadius: 8))
			.frame(maxWidth: 680, alignment: isUserMessage ? .trailing : .leading)

			if !isUserMessage {
				Spacer(minLength: 120)
			}
		}
	}
}
