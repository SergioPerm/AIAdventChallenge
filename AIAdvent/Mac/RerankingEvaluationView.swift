import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct RerankingEvaluationView: View {
	@ObservedObject var agentViewModel: AIAdventRequestViewModel
	@StateObject private var viewModel = RerankingEvaluationViewModel()

	var body: some View {
		VStack(spacing: 0) {
			header
			Divider()
			content
		}
		.frame(minWidth: 980, minHeight: 700)
		.background(Color.appBackground)
	}
}

private extension RerankingEvaluationView {
	var header: some View {
		VStack(alignment: .leading, spacing: 12) {
			HStack(alignment: .top, spacing: 16) {
				VStack(alignment: .leading, spacing: 3) {
					Text("Day 23 · Basic vs Enhanced RAG")
						.font(.title2.weight(.semibold))
					Text("Original query + cosine top-K compared with rewrite + candidate filtering + heuristic reranking.")
						.foregroundStyle(.secondary)
				}
				Spacer()
				if viewModel.isRunning {
					Button("Cancel", role: .destructive) { viewModel.cancel() }
				} else {
					Button("Run comparison") { runComparison() }
						.buttonStyle(.borderedProminent)
				}
				Button("Export Markdown") { exportReport() }
					.disabled(viewModel.results.isEmpty || viewModel.isRunning)
			}

			HStack(spacing: 16) {
				Picker("Model", selection: $agentViewModel.selectedModel) {
					ForEach(AIAdventModel.allCases.filter { $0 != .local }) { Text($0.title).tag($0) }
				}
				.frame(width: 180)
				Picker("Chunks", selection: $agentViewModel.ragStrategy) {
					ForEach(RAGChunkStrategy.allCases) { Text($0.title).tag($0) }
				}
				.frame(width: 220)
				Stepper(
					"Before: \(agentViewModel.ragCandidateK)",
					value: $agentViewModel.ragCandidateK,
					in: agentViewModel.ragTopK...50
				)
				Stepper(
					"After: \(agentViewModel.ragTopK)",
					value: $agentViewModel.ragTopK,
					in: 1...min(12, agentViewModel.ragCandidateK)
				)
				Stepper(
					"Threshold: \(agentViewModel.ragSimilarityThreshold, specifier: "%.2f")",
					value: $agentViewModel.ragSimilarityThreshold,
					in: 0...0.8,
					step: 0.01
				)
				SecureField("OpenAI API key", text: $agentViewModel.apiKey)
					.textFieldStyle(.roundedBorder)
					.frame(maxWidth: 260)
			}
			.disabled(viewModel.isRunning)

			if viewModel.isRunning {
				ProgressView(
					value: Double(viewModel.currentQuestion - 1),
					total: Double(viewModel.questions.count)
				) {
					Text("Question \(viewModel.currentQuestion) of \(viewModel.questions.count) · 4 model calls per question")
				}
			}
		}
		.padding(20)
	}

	@ViewBuilder
	var content: some View {
		VStack(spacing: 0) {
			if let errorText = viewModel.errorText {
				Text(errorText)
					.foregroundStyle(.red)
					.frame(maxWidth: .infinity, alignment: .leading)
					.padding(12)
				Divider()
			}
			ScrollView {
				LazyVStack(alignment: .leading, spacing: 16) {
					if let summary = viewModel.summary {
						summaryCard(summary)
					}
					ForEach(viewModel.questions) { question in
						if let result = viewModel.results.first(where: { $0.id == question.id }) {
							resultCard(result)
						} else {
							pendingCard(question)
						}
					}
				}
				.padding(20)
			}
		}
	}

	func summaryCard(_ summary: RerankingEvaluationSummary) -> some View {
		GroupBox("Comparison summary") {
			HStack(spacing: 32) {
				metric("Basic score", "\(summary.basicScore)/\(summary.maximumScore)")
				metric("Enhanced score", "\(summary.enhancedScore)/\(summary.maximumScore)")
				metric("Basic sources", "\(summary.basicSourceHits)/\(summary.expectedSourceCount)")
				metric("Before filter", "\(summary.candidateSourceHits)/\(summary.expectedSourceCount)")
				metric("Enhanced sources", "\(summary.enhancedSourceHits)/\(summary.expectedSourceCount)")
				metric(
					"MRR B/E",
					"\(String(format: "%.2f", summary.basicMRR))/\(String(format: "%.2f", summary.enhancedMRR))"
				)
				metric("Enhanced flow", "\(summary.candidatesBefore)→\(summary.passedThreshold)→\(summary.finalChunks)")
				metric("Tokens B/E", "\(summary.basicTokens)/\(summary.enhancedTokens)")
				metric("Empty context", "\(summary.emptyContextCount)")
				Spacer()
			}
			.padding(8)
		}
	}

	func pendingCard(_ question: RAGControlQuestion) -> some View {
		GroupBox("\(question.id.uppercased()) · pending") {
			VStack(alignment: .leading, spacing: 6) {
				Text(question.question).font(.headline)
				Text("Expectation: \(question.expectation)").foregroundStyle(.secondary)
				Text(question.expectedSources.joined(separator: ", "))
					.font(.caption.monospaced())
			}
			.frame(maxWidth: .infinity, alignment: .leading)
			.padding(8)
		}
	}

	func resultCard(_ result: RerankingComparisonResult) -> some View {
		GroupBox("\(result.question.id.uppercased()) · Basic \(result.basicMatchedSources.count)/\(result.question.expectedSources.count) · Enhanced \(result.enhancedMatchedSources.count)/\(result.question.expectedSources.count)") {
			VStack(alignment: .leading, spacing: 12) {
				Text(result.question.question).font(.headline)
				Text("Rewrite: \(result.rewrittenQuery)")
					.foregroundStyle(.blue)
					.textSelection(.enabled)
				Text(
					"Enhanced: \(result.enhancedRetrieval.candidateCount) candidates → "
						+ "\(result.enhancedRetrieval.postThresholdCount) passed → "
						+ "\(result.enhancedRetrieval.hits.count) final · "
						+ "\(result.enhancedRetrieval.filteredCount) filtered"
				)
				.font(.caption.monospacedDigit())

				HStack(alignment: .top, spacing: 14) {
					answerColumn(
						title: "Basic RAG",
						answer: result.basicAnswer,
						score: result.basicScore,
						retrieval: result.basicRetrieval,
						duration: result.basicDuration,
						tokens: result.basicTokens
					)
					answerColumn(
						title: "Enhanced RAG",
						answer: result.enhancedAnswer,
						score: result.enhancedScore,
						retrieval: result.enhancedRetrieval,
						duration: result.rewriteDuration + result.enhancedDuration,
						tokens: result.enhancedTokens
					)
				}

				DisclosureGroup("Filtered candidates") {
					ForEach(result.enhancedRetrieval.filteredOut) { hit in
						Text("#\(hit.candidateRank) \(hit.source) · \(hit.filterReason ?? "filtered")")
							.font(.caption.monospaced())
					}
				}
			}
			.padding(8)
		}
	}

	func answerColumn(
		title: String,
		answer: String,
		score: RAGJudgeScore,
		retrieval: RAGSearchResponse,
		duration: TimeInterval,
		tokens: Int?
	) -> some View {
		VStack(alignment: .leading, spacing: 7) {
			HStack {
				Text(title).font(.headline)
				Spacer()
				Text("\(score.score)/2").font(.headline.monospacedDigit())
			}
			Text(answer).textSelection(.enabled)
			Text(score.reason).font(.caption).foregroundStyle(.secondary)
			Text("\(String(format: "%.2f", duration)) s · \(tokens.map(String.init) ?? "-") tokens")
				.font(.caption2.monospaced())
				.foregroundStyle(.secondary)
			ForEach(retrieval.hits) { hit in
				Text(
					"S\(hit.rank ?? hit.candidateRank) \(hit.source) · cos \(String(format: "%.3f", hit.similarityScore)) · final \(String(format: "%.3f", hit.score))"
				)
				.font(.caption2.monospaced())
			}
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

	func runComparison() {
		viewModel.run(
			apiKey: agentViewModel.apiKey,
			model: agentViewModel.selectedModel,
			strategy: agentViewModel.ragStrategy,
			candidateK: agentViewModel.ragCandidateK,
			topK: agentViewModel.ragTopK,
			similarityThreshold: agentViewModel.ragSimilarityThreshold
		)
	}

	func exportReport() {
		let panel = NSSavePanel()
		panel.title = "Export reranking comparison"
		panel.nameFieldStringValue = "reranking-comparison.md"
		panel.allowedContentTypes = [.plainText]
		guard panel.runModal() == .OK, let url = panel.url else { return }
		let report = viewModel.markdownReport(
			model: agentViewModel.selectedModel,
			strategy: agentViewModel.ragStrategy,
			candidateK: agentViewModel.ragCandidateK,
			topK: agentViewModel.ragTopK,
			similarityThreshold: agentViewModel.ragSimilarityThreshold
		)
		try? report.write(to: url, atomically: true, encoding: .utf8)
	}
}
