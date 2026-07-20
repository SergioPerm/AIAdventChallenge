import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct RAGEvaluationView: View {
	@ObservedObject var agentViewModel: AIAdventRequestViewModel
	@StateObject private var viewModel = RAGEvaluationViewModel()

	var body: some View {
		VStack(spacing: 0) {
			header
			Divider()
			content
		}
		.frame(minWidth: 900, minHeight: 680)
		.background(Color.appBackground)
	}
}

private extension RAGEvaluationView {
	var header: some View {
		VStack(alignment: .leading, spacing: 12) {
			HStack(alignment: .top, spacing: 16) {
				VStack(alignment: .leading, spacing: 3) {
					Text("10-question RAG comparison")
						.font(.title2.weight(.semibold))
					Text("The same model answers every question without context and with retrieved context. A blind judge scores both answers from 0 to 2.")
						.foregroundStyle(.secondary)
				}
				Spacer()
				if viewModel.isRunning {
					Button("Cancel", role: .destructive) {
						viewModel.cancel()
					}
				} else {
					Button("Run comparison") {
						viewModel.run(
							apiKey: agentViewModel.apiKey,
							model: agentViewModel.selectedModel,
							strategy: agentViewModel.ragStrategy,
							topK: agentViewModel.ragTopK
						)
					}
					.buttonStyle(.borderedProminent)
				}
				Button("Export Markdown") {
					exportReport()
				}
				.disabled(viewModel.results.isEmpty || viewModel.isRunning)
			}

			HStack(spacing: 16) {
				Picker("Model", selection: $agentViewModel.selectedModel) {
					ForEach(AIAdventModel.allCases.filter { $0 != .local }) { model in
						Text(model.title).tag(model)
					}
				}
				.frame(width: 190)

				Picker("Chunks", selection: $agentViewModel.ragStrategy) {
					ForEach(RAGChunkStrategy.allCases) { strategy in
						Text(strategy.title).tag(strategy)
					}
				}
				.frame(width: 230)

				Stepper("Top-K: \(agentViewModel.ragTopK)", value: $agentViewModel.ragTopK, in: 1...12)
				SecureField("OpenAI API key", text: $agentViewModel.apiKey)
					.textFieldStyle(.roundedBorder)
					.frame(maxWidth: 300)
			}
			.disabled(viewModel.isRunning)

			if viewModel.isRunning {
				ProgressView(
					value: Double(viewModel.currentQuestion - 1),
					total: Double(viewModel.questions.count)
				) {
					Text("Question \(viewModel.currentQuestion) of \(viewModel.questions.count) · 3 model calls per question")
				}
			}
		}
		.padding(20)
	}

	@ViewBuilder
	var content: some View {
		if let errorText = viewModel.errorText {
			VStack(spacing: 0) {
				Text(errorText)
					.foregroundStyle(.red)
					.frame(maxWidth: .infinity, alignment: .leading)
					.padding(.horizontal, 20)
					.padding(.vertical, 10)
				Divider()
				resultsScrollView
			}
		} else {
			resultsScrollView
		}
	}

	var resultsScrollView: some View {
		ScrollView {
			LazyVStack(alignment: .leading, spacing: 16) {
				if let summary = viewModel.summary {
					summaryCard(summary)
				}

				ForEach(viewModel.questions) { question in
					if let result = viewModel.results.first(where: { $0.id == question.id }) {
						resultCard(result)
					} else {
						questionCard(question)
					}
				}
			}
			.padding(20)
		}
	}

	func summaryCard(_ summary: RAGEvaluationSummary) -> some View {
		GroupBox("Quality summary") {
			HStack(spacing: 36) {
				metric("Without RAG", "\(summary.withoutRAGScore)/\(summary.maximumScore)")
				metric("With RAG", "\(summary.withRAGScore)/\(summary.maximumScore)")
				metric("Expected sources", "\(summary.sourceHits)/\(summary.expectedSourceCount)")
				metric("Without time", String(format: "%.1f s", summary.withoutRAGDuration))
				metric("With time", String(format: "%.1f s", summary.withRAGDuration))
				Spacer()
			}
			.padding(8)
		}
	}

	func questionCard(_ question: RAGControlQuestion) -> some View {
		GroupBox("\(question.id.uppercased()) · pending") {
			VStack(alignment: .leading, spacing: 8) {
				Text(question.question).font(.headline)
				Text("Expectation: \(question.expectation)")
				Text("Sources: \(question.expectedSources.joined(separator: ", "))")
					.font(.caption.monospaced())
					.foregroundStyle(.secondary)
			}
			.frame(maxWidth: .infinity, alignment: .leading)
			.padding(8)
		}
	}

	func resultCard(_ result: RAGComparisonResult) -> some View {
		GroupBox("\(result.question.id.uppercased()) · sources \(result.matchedSources.count)/\(result.question.expectedSources.count)") {
			VStack(alignment: .leading, spacing: 12) {
				Text(result.question.question).font(.headline)
				Text("Expectation: \(result.question.expectation)")
					.foregroundStyle(.secondary)
				HStack(alignment: .top, spacing: 14) {
					answerColumn(
						title: "Without RAG",
						answer: result.withoutRAGAnswer,
						score: result.withoutRAGScore,
						duration: result.withoutRAGDuration,
						tokens: result.withoutRAGTokens
					)
					answerColumn(
						title: "With RAG",
						answer: result.withRAGAnswer,
						score: result.withRAGScore,
						duration: result.withRAGDuration,
						tokens: result.withRAGTokens
					)
				}
				Text(
					"Retrieved: " + result.retrieval.hits.map {
						"S\($0.rank ?? $0.candidateRank) \($0.source) (\(String(format: "%.4f", $0.score)))"
					}.joined(separator: " · ")
				)
				.font(.caption.monospaced())
				.foregroundStyle(.secondary)
				.textSelection(.enabled)
			}
			.padding(8)
		}
	}

	func answerColumn(
		title: String,
		answer: String,
		score: RAGJudgeScore,
		duration: TimeInterval,
		tokens: Int?
	) -> some View {
		VStack(alignment: .leading, spacing: 7) {
			HStack {
				Text(title).font(.headline)
				Spacer()
				Text("\(score.score)/2")
					.font(.headline.monospacedDigit())
					.foregroundStyle(score.score == 2 ? .green : score.score == 1 ? .orange : .red)
			}
			Text(answer)
				.textSelection(.enabled)
			Text(score.reason)
				.font(.caption)
				.foregroundStyle(.secondary)
			Text("\(String(format: "%.2f", duration)) s · \(tokens.map(String.init) ?? "-") tokens")
				.font(.caption2.monospaced())
				.foregroundStyle(.secondary)
		}
		.padding(12)
		.frame(maxWidth: .infinity, alignment: .leading)
		.background(Color.appSecondaryBackground)
		.clipShape(RoundedRectangle(cornerRadius: 8))
	}

	func metric(_ title: String, _ value: String) -> some View {
		VStack(alignment: .leading, spacing: 2) {
			Text(title).font(.caption).foregroundStyle(.secondary)
			Text(value).font(.title3.monospacedDigit().weight(.semibold))
		}
	}

	func exportReport() {
		let panel = NSSavePanel()
		panel.title = "Export RAG comparison"
		panel.nameFieldStringValue = "rag-comparison.md"
		panel.allowedContentTypes = [.plainText]
		guard panel.runModal() == .OK, let url = panel.url else { return }
		let report = viewModel.markdownReport(
			model: agentViewModel.selectedModel,
			strategy: agentViewModel.ragStrategy,
			topK: agentViewModel.ragTopK
		)
		try? report.write(to: url, atomically: true, encoding: .utf8)
	}
}
