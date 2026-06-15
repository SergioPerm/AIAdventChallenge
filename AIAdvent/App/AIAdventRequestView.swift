import SwiftUI

struct AIAdventRequestView: View {
	@StateObject private var viewModel: AIAdventRequestViewModel
	@State private var scrollTask: Task<Void, Never>?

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
		.background(Color(.systemBackground))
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

				Picker("Model", selection: $viewModel.selectedModel) {
					ForEach(AIAdventModel.allCases) { model in
						Text("\(model.title) · \(model.subtitle)")
							.tag(model)
					}
				}
				.pickerStyle(.menu)
				.disabled(viewModel.isLoading)
			}

			Picker("Strategy", selection: $viewModel.contextStrategy) {
				ForEach(ContextStrategy.allCases) { strategy in
					Text(strategy.title)
						.tag(strategy)
				}
			}
			.pickerStyle(.segmented)
			.disabled(viewModel.isLoading)

			if viewModel.contextStrategy == .branching {
				branchControls
			}

			SecureField("API key", text: $viewModel.apiKey)
				.textInputAutocapitalization(.never)
				.autocorrectionDisabled()
				.textContentType(.password)
				.padding(.horizontal, 12)
				.frame(height: 44)
				.background(Color(.secondarySystemBackground))
				.clipShape(RoundedRectangle(cornerRadius: 8))
		}
		.padding(16)
		.background(Color(.systemBackground))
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
				MetricColumn(title: "Strategy", value: viewModel.contextStrategy.title)
				MetricColumn(title: "Memory", value: memoryText)
				MetricColumn(title: "Context", value: strategyContextText)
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
		.background(Color(.secondarySystemBackground))
		.overlay(alignment: .bottom) {
			Divider()
		}
	}

	var branchControls: some View {
		HStack(spacing: 8) {
			Picker(
				"Branch",
				selection: Binding(
					get: { viewModel.activeBranchID },
					set: { viewModel.selectBranch($0) }
				)
			) {
				ForEach(viewModel.branches) { branch in
					Text(branch.title)
						.tag(branch.id)
				}
			}
			.pickerStyle(.menu)
			.disabled(viewModel.isLoading)

			Button {
				viewModel.saveCheckpointButtonTapped()
			} label: {
				Image(systemName: "mappin.and.ellipse")
					.imageScale(.medium)
					.frame(width: 32, height: 32)
			}
			.buttonStyle(.bordered)
			.disabled(viewModel.isLoading || viewModel.messages.isEmpty)

			Button {
				viewModel.createBranchesButtonTapped()
			} label: {
				Image(systemName: "arrow.triangle.branch")
					.imageScale(.medium)
					.frame(width: 32, height: 32)
			}
			.buttonStyle(.bordered)
			.disabled(viewModel.isLoading || viewModel.checkpointMessageID == nil)
		}
	}

	var inputBar: some View {
		HStack(alignment: .bottom, spacing: 10) {
			TextField("Message", text: $viewModel.inputText)
				.textFieldStyle(.plain)
				.padding(.horizontal, 12)
				.frame(height: 40)
				.background(Color(.secondarySystemBackground))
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
		.background(Color(.systemBackground))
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
		switch viewModel.contextStrategy {
			case .slidingWindow:
				return "-"
			case .stickyFacts:
				return "\(viewModel.stickyFacts.count) facts"
			case .branching:
				return activeBranchTitle
		}
	}

	var strategyContextText: String {
		switch viewModel.contextStrategy {
			case .slidingWindow:
				return "last 5"
			case .stickyFacts:
				return "facts + 5"
			case .branching:
				return "branch"
		}
	}

	var activeBranchTitle: String {
		viewModel.branches.first { $0.id == viewModel.activeBranchID }?.title ?? "Main"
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
				.background(isUserMessage ? Color.accentColor : Color(.secondarySystemBackground))
				.clipShape(RoundedRectangle(cornerRadius: 8))
				.frame(maxWidth: .infinity, alignment: isUserMessage ? .trailing : .leading)

			if !isUserMessage {
				Spacer(minLength: 44)
			}
		}
	}
}
