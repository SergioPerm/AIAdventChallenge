import AppKit
import Combine
import Foundation
import NetworkClient
import SwiftUI
import UniformTypeIdentifiers

struct CitationEvaluationResult: Identifiable, Equatable {
	let question: RAGControlQuestion
	let rewrittenQuery: String
	let retrieval: RAGSearchResponse
	let groundedAnswer: GroundedRAGAnswer
	let support: CitationSupportJudgement
	let duration: TimeInterval
	let tokens: Int?
	let repairWasRequired: Bool

	var id: String { question.id }

	var hasSources: Bool {
		!groundedAnswer.citations.isEmpty && groundedAnswer.citations.allSatisfy {
			!$0.source.isEmpty && !$0.section.isEmpty && !$0.chunkID.isEmpty
		}
	}

	var hasQuotes: Bool {
		!groundedAnswer.citations.isEmpty && groundedAnswer.citations.allSatisfy {
			!$0.quote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
		}
	}

	var quotesAreExact: Bool {
		guard hasQuotes else { return false }
		let hitsByID = Dictionary(uniqueKeysWithValues: retrieval.hits.map { ($0.chunkID, $0) })
		return groundedAnswer.citations.allSatisfy { citation in
			hitsByID[citation.chunkID]?.text.contains(citation.quote) == true
		}
	}

	var hasInlineCitations: Bool {
		!groundedAnswer.citations.isEmpty && groundedAnswer.citations.allSatisfy {
			groundedAnswer.answer.contains("[\($0.label)]")
		}
	}

	var matchedExpectedSources: [String] {
		let actual = Set(groundedAnswer.citations.map(\.source))
		return question.expectedSources.filter(actual.contains)
	}
}

struct CitationSupportJudgement: Equatable {
	let supported: Bool
	let correct: Bool
	let reason: String
}

struct WeakContextCheck: Equatable {
	let question: String
	let threshold: Double
	let highestSimilarity: Double?
	let answer: GroundedRAGAnswer

	var passed: Bool { answer.isRefusal }
}

struct CitationEvaluationSummary: Equatable {
	let completed: Int
	let sourcesPresent: Int
	let quotesPresent: Int
	let exactQuotes: Int
	let inlineCitations: Int
	let semanticallySupported: Int
	let correctAnswers: Int
	let expectedSourceHits: Int
	let expectedSourceCount: Int
	let refusals: Int

	init(results: [CitationEvaluationResult]) {
		completed = results.count
		sourcesPresent = results.filter(\.hasSources).count
		quotesPresent = results.filter(\.hasQuotes).count
		exactQuotes = results.filter(\.quotesAreExact).count
		inlineCitations = results.filter(\.hasInlineCitations).count
		semanticallySupported = results.filter(\.support.supported).count
		correctAnswers = results.filter(\.support.correct).count
		expectedSourceHits = results.reduce(0) { $0 + $1.matchedExpectedSources.count }
		expectedSourceCount = results.reduce(0) { $0 + $1.question.expectedSources.count }
		refusals = results.filter(\.groundedAnswer.isRefusal).count
	}
}

@MainActor
final class CitationEvaluationViewModel: ObservableObject {
	@Published private(set) var results: [CitationEvaluationResult] = []
	@Published private(set) var weakContextCheck: WeakContextCheck?
	@Published private(set) var currentQuestion = 0
	@Published private(set) var isRunning = false
	@Published private(set) var errorText: String?

	let questions = RAGControlQuestion.all

	private let networkClient: NetworkClient
	private let retrievalService: any RAGRetrievalServicing
	private let queryRewriter: RAGQueryRewriter
	private let answerGenerator: GroundedRAGAnswerGenerator
	private var evaluationTask: Task<Void, Never>?

	var summary: CitationEvaluationSummary? {
		results.isEmpty ? nil : CitationEvaluationSummary(results: results)
	}

	init(retrievalService: any RAGRetrievalServicing = RAGRetrievalClient()) {
		let client = NetworkClient(
			downloader: URLSession.shared,
			requestMaker: RequestMaker(host: "api.openai.com")
		)
		networkClient = client
		self.retrievalService = retrievalService
		queryRewriter = RAGQueryRewriter(networkClient: client)
		answerGenerator = GroundedRAGAnswerGenerator(
			openAINetworkClient: client,
			ollamaNetworkClient: client
		)
	}

	func run(
		apiKey: String,
		model: AIAdventModel,
		strategy: RAGChunkStrategy,
		candidateK: Int,
		topK: Int,
		similarityThreshold: Double
	) {
		guard !isRunning else { return }
		let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
		guard !key.isEmpty else {
			errorText = "API key is required to run the citation check."
			return
		}

		results = []
		weakContextCheck = nil
		currentQuestion = 0
		errorText = nil
		isRunning = true
		evaluationTask = Task { [weak self] in
			guard let self else { return }
			do {
				for (index, question) in self.questions.enumerated() {
					try Task.checkCancellation()
					self.currentQuestion = index + 1
					let startedAt = Date()
					let rewrite = try await self.queryRewriter.rewrite(
						question: question.question,
						conversationContext: "",
						apiKey: key,
						model: model
					)
					let retrieval = try await self.retrievalService.search(
						originalQuestion: question.question,
						retrievalQuery: rewrite.query,
						mode: .groundedRAG,
						strategy: strategy,
						candidateK: candidateK,
						topK: topK,
						similarityThreshold: similarityThreshold
					)
					let generated = try await self.answerGenerator.generate(
						question: question.question,
						retrieval: retrieval,
						similarityThreshold: similarityThreshold,
						apiKey: key,
						model: model
					)
					let support: CitationSupportJudgement
					if generated.answer.isRefusal {
						support = CitationSupportJudgement(
							supported: false,
							correct: false,
							reason: "Relevant context did not pass validation."
						)
					} else {
						support = try await self.judge(
							question: question,
							answer: generated.answer,
							apiKey: key,
							model: model
						)
					}
					self.results.append(
						CitationEvaluationResult(
							question: question,
							rewrittenQuery: rewrite.query,
							retrieval: retrieval,
							groundedAnswer: generated.answer,
							support: support,
							duration: Date().timeIntervalSince(startedAt),
							tokens: Self.combinedTokens(
								rewrite.usage?.totalTokens,
								generated.usage?.totalTokens
							),
							repairWasRequired: generated.repairWasRequired
						)
					)
				}
				try await self.runWeakContextCheck(
					strategy: strategy,
					candidateK: candidateK,
					topK: topK,
					apiKey: key,
					model: model
				)
			} catch is CancellationError {
				self.errorText = "Citation check cancelled. Completed rows are preserved."
			} catch {
				self.errorText = error.localizedDescription
			}
			self.isRunning = false
			self.evaluationTask = nil
		}
	}

	func cancel() {
		evaluationTask?.cancel()
	}

	func markdownReport(
		model: AIAdventModel,
		strategy: RAGChunkStrategy,
		candidateK: Int,
		topK: Int,
		similarityThreshold: Double
	) -> String {
		let summary = CitationEvaluationSummary(results: results)
		var lines = [
			"# Day 24 — citations, sources and anti-hallucination",
			"",
			"- Model: `\(model.rawValue)`",
			"- Strategy: `\(strategy.rawValue)`",
			"- Candidates before: **\(candidateK)**",
			"- Top-K after: **\(topK)**",
			"- Similarity threshold: **\(String(format: "%.2f", similarityThreshold))**",
			"- Questions completed: **\(summary.completed)/\(questions.count)**",
			"",
			"| Check | Passed |",
			"|---|---:|",
			"| Sources with source + section + chunk_id | \(summary.sourcesPresent)/\(summary.completed) |",
			"| Quotes present | \(summary.quotesPresent)/\(summary.completed) |",
			"| Quotes are exact chunk substrings | \(summary.exactQuotes)/\(summary.completed) |",
			"| Inline citations | \(summary.inlineCitations)/\(summary.completed) |",
			"| Answer meaning supported by quotes | \(summary.semanticallySupported)/\(summary.completed) |",
			"| Correct against expectation | \(summary.correctAnswers)/\(summary.completed) |",
			"| Expected sources used | \(summary.expectedSourceHits)/\(summary.expectedSourceCount) |",
			"| Unexpected refusals | \(summary.refusals) |",
		]

		if let weakContextCheck {
			lines.append(contentsOf: [
				"",
				"## Weak-context check",
				"",
				"- Threshold: **\(String(format: "%.2f", weakContextCheck.threshold))**",
				"- Highest similarity: **\(weakContextCheck.highestSimilarity.map { String(format: "%.4f", $0) } ?? "none")**",
				"- Refusal returned: **\(weakContextCheck.passed ? "yes" : "no")**",
				"",
				weakContextCheck.answer.renderedText,
			])
		}

		for result in results {
			lines.append(contentsOf: [
				"",
				"## \(result.question.id.uppercased()). \(result.question.question)",
				"",
				"**Expectation:** \(result.question.expectation)",
				"",
				"**Expected sources:** \(result.question.expectedSources.map { "`\($0)`" }.joined(separator: ", "))",
				"",
				"**Rewrite:** \(result.rewrittenQuery)",
				"",
				result.groundedAnswer.renderedText,
				"",
				"**Checks:** sources \(result.hasSources ? "yes" : "no"), quotes \(result.hasQuotes ? "yes" : "no"), exact \(result.quotesAreExact ? "yes" : "no"), supported \(result.support.supported ? "yes" : "no"), correct \(result.support.correct ? "yes" : "no").",
				"",
				"Judge: \(result.support.reason)",
			])
		}
		return lines.joined(separator: "\n") + "\n"
	}
}

private extension CitationEvaluationViewModel {
	struct JudgePayload: Decodable {
		let supported: Bool
		let correct: Bool
		let reason: String
	}

	func judge(
		question: RAGControlQuestion,
		answer: GroundedRAGAnswer,
		apiKey: String,
		model: AIAdventModel
	) async throws -> CitationSupportJudgement {
		let evidence = answer.citations.map {
			"[\($0.label)] \($0.quote)"
		}.joined(separator: "\n\n")
		let response = try await networkClient.makeData(
			from: OpenAIResponseRequest(
				apiKey: apiKey,
				model: model.rawValue,
				messages: [
					OpenAIChatMessage(
						role: "system",
						content: "You are a strict evidence-grounding evaluator. Return JSON only."
					),
					OpenAIChatMessage(
						role: "user",
						content: """
						Question: \(question.question)
						Expected answer: \(question.expectation)

						Answer:
						\(answer.answer)

						Verified verbatim quotes:
						\(evidence)

						Set supported=true only if the meaning of every factual claim in the answer follows from the quotes. Set correct=true only if the answer also matches the expected answer. Return:
						{"supported":true,"correct":true,"reason":"short reason"}
						"""
					),
				]
			)
		)
		guard let text = response.message?.content,
			let start = text.firstIndex(of: "{"),
			let end = text.lastIndex(of: "}")
		else {
			return CitationSupportJudgement(
				supported: false,
				correct: false,
				reason: "The support judge returned no valid JSON."
			)
		}
		guard let payload = try? JSONDecoder().decode(
			JudgePayload.self,
			from: Data(text[start...end].utf8)
		) else {
			return CitationSupportJudgement(
				supported: false,
				correct: false,
				reason: "The support judge returned no valid JSON."
			)
		}
		return CitationSupportJudgement(
			supported: payload.supported,
			correct: payload.correct,
			reason: payload.reason
		)
	}

	func runWeakContextCheck(
		strategy: RAGChunkStrategy,
		candidateK: Int,
		topK: Int,
		apiKey: String,
		model: AIAdventModel
	) async throws {
		let question = "Какие параметры посадочной траектории корабля на Марс рассчитывает этот проект?"
		let threshold = 0.80
		let retrieval = try await retrievalService.search(
			originalQuestion: question,
			retrievalQuery: question,
			mode: .groundedRAG,
			strategy: strategy,
			candidateK: candidateK,
			topK: topK,
			similarityThreshold: threshold
		)
		let generated = try await answerGenerator.generate(
			question: question,
			retrieval: retrieval,
			similarityThreshold: threshold,
			apiKey: apiKey,
			model: model
		)
		let highest = (retrieval.hits + retrieval.filteredOut).map(\.similarityScore).max()
		weakContextCheck = WeakContextCheck(
			question: question,
			threshold: threshold,
			highestSimilarity: highest,
			answer: generated.answer
		)
	}

	static func combinedTokens(_ first: Int?, _ second: Int?) -> Int? {
		guard first != nil || second != nil else { return nil }
		return (first ?? 0) + (second ?? 0)
	}
}

struct CitationEvaluationView: View {
	@ObservedObject var agentViewModel: AIAdventRequestViewModel
	@StateObject private var viewModel = CitationEvaluationViewModel()

	var body: some View {
		VStack(spacing: 0) {
			header
			Divider()
			content
		}
		.frame(minWidth: 1_000, minHeight: 720)
		.background(Color.appBackground)
	}
}

private extension CitationEvaluationView {
	var header: some View {
		VStack(alignment: .leading, spacing: 12) {
			HStack(alignment: .top, spacing: 16) {
				VStack(alignment: .leading, spacing: 3) {
					Text("Day 24 · Sources, quotes and anti-hallucination")
						.font(.title2.weight(.semibold))
					Text("Ten grounded answers plus a weak-context refusal check.")
						.foregroundStyle(.secondary)
				}
				Spacer()
				if viewModel.isRunning {
					Button("Cancel", role: .destructive) { viewModel.cancel() }
				} else {
					Button("Run 10 checks") { runChecks() }
						.buttonStyle(.borderedProminent)
				}
				Button("Export Markdown") { exportReport() }
					.disabled(viewModel.results.isEmpty || viewModel.isRunning)
			}

			HStack(spacing: 14) {
				Picker("Model", selection: $agentViewModel.selectedModel) {
					ForEach(AIAdventModel.allCases.filter { $0 != .local }) { Text($0.title).tag($0) }
				}
				.frame(width: 180)
				Picker("Chunks", selection: $agentViewModel.ragStrategy) {
					ForEach(RAGChunkStrategy.allCases) { Text($0.title).tag($0) }
				}
				.frame(width: 210)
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
					.frame(maxWidth: 250)
			}
			.disabled(viewModel.isRunning)

			if viewModel.isRunning {
				ProgressView(
					value: Double(max(0, viewModel.currentQuestion - 1)),
					total: Double(viewModel.questions.count)
				) {
					Text("Question \(viewModel.currentQuestion) of \(viewModel.questions.count)")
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
					if let weakContextCheck = viewModel.weakContextCheck {
						weakContextCard(weakContextCheck)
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

	func summaryCard(_ summary: CitationEvaluationSummary) -> some View {
		GroupBox("Verification summary") {
			HStack(spacing: 26) {
				metric("Sources", "\(summary.sourcesPresent)/\(summary.completed)")
				metric("Quotes", "\(summary.quotesPresent)/\(summary.completed)")
				metric("Exact", "\(summary.exactQuotes)/\(summary.completed)")
				metric("Inline", "\(summary.inlineCitations)/\(summary.completed)")
				metric("Supported", "\(summary.semanticallySupported)/\(summary.completed)")
				metric("Correct", "\(summary.correctAnswers)/\(summary.completed)")
				metric("Expected sources", "\(summary.expectedSourceHits)/\(summary.expectedSourceCount)")
				metric("Refusals", "\(summary.refusals)")
				Spacer()
			}
			.padding(8)
		}
	}

	func weakContextCard(_ check: WeakContextCheck) -> some View {
		GroupBox("Weak-context rule") {
			VStack(alignment: .leading, spacing: 7) {
				Label(
					check.passed ? "Passed: assistant returned «Не знаю»" : "Failed: answer was generated",
					systemImage: check.passed ? "checkmark.shield.fill" : "exclamationmark.triangle.fill"
				)
				.foregroundStyle(check.passed ? .green : .red)
				Text(check.question)
				Text(
					"threshold \(check.threshold, specifier: "%.2f") · highest similarity \(check.highestSimilarity.map { String(format: "%.4f", $0) } ?? "none")"
				)
				.font(.caption.monospaced())
				.foregroundStyle(.secondary)
				Text(check.answer.renderedText).textSelection(.enabled)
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

	func resultCard(_ result: CitationEvaluationResult) -> some View {
		GroupBox("\(result.question.id.uppercased()) · \(result.support.supported ? "supported" : "not supported")") {
			VStack(alignment: .leading, spacing: 10) {
				Text(result.question.question).font(.headline)
				Text("Rewrite: \(result.rewrittenQuery)")
					.foregroundStyle(.blue)
					.textSelection(.enabled)
				HStack(spacing: 8) {
					badge("source", result.hasSources)
					badge("quote", result.hasQuotes)
					badge("exact", result.quotesAreExact)
					badge("inline", result.hasInlineCitations)
					badge("meaning", result.support.supported)
					badge("correct", result.support.correct)
					if result.repairWasRequired {
						Text("repaired").font(.caption.bold()).foregroundStyle(.orange)
					}
					Spacer()
					Text("\(String(format: "%.2f", result.duration)) s · \(result.tokens.map(String.init) ?? "-") tokens")
						.font(.caption2.monospaced())
				}
				Text(result.groundedAnswer.renderedText)
					.textSelection(.enabled)
					.padding(12)
					.frame(maxWidth: .infinity, alignment: .leading)
					.background(Color.appSecondaryBackground)
					.clipShape(RoundedRectangle(cornerRadius: 8))
				Text("Judge: \(result.support.reason)")
					.font(.caption)
					.foregroundStyle(.secondary)
			}
			.padding(8)
		}
	}

	func badge(_ title: String, _ passed: Bool) -> some View {
		Label(title, systemImage: passed ? "checkmark.circle.fill" : "xmark.circle.fill")
			.font(.caption.bold())
			.foregroundStyle(passed ? .green : .red)
	}

	func metric(_ title: String, _ value: String) -> some View {
		VStack(alignment: .leading, spacing: 2) {
			Text(title).font(.caption).foregroundStyle(.secondary)
			Text(value).font(.title3.monospacedDigit().weight(.semibold))
		}
	}

	func runChecks() {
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
		panel.title = "Export citation verification"
		panel.nameFieldStringValue = "citation-verification.md"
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
