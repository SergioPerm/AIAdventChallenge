import Combine
import Foundation
import NetworkClient

@MainActor
final class RerankingEvaluationViewModel: ObservableObject {
	@Published private(set) var results: [RerankingComparisonResult] = []
	@Published private(set) var currentQuestion = 0
	@Published private(set) var isRunning = false
	@Published private(set) var errorText: String?

	let questions = RAGControlQuestion.all

	private let networkClient: NetworkClient
	private let retrievalService: any RAGRetrievalServicing
	private let queryRewriter: RAGQueryRewriter
	private var evaluationTask: Task<Void, Never>?

	var summary: RerankingEvaluationSummary? {
		results.isEmpty ? nil : RerankingEvaluationSummary(results: results)
	}

	init(retrievalService: any RAGRetrievalServicing = RAGRetrievalClient()) {
		let client = NetworkClient(
			downloader: URLSession.shared,
			requestMaker: RequestMaker(host: "api.openai.com")
		)
		self.networkClient = client
		self.retrievalService = retrievalService
		self.queryRewriter = RAGQueryRewriter(networkClient: client)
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
			errorText = "API key is required to run the comparison."
			return
		}

		results = []
		currentQuestion = 0
		errorText = nil
		isRunning = true
		evaluationTask = Task { [weak self] in
			guard let self else { return }
			do {
				for (index, question) in self.questions.enumerated() {
					try Task.checkCancellation()
					self.currentQuestion = index + 1
					let basicRetrieval = try await self.retrievalService.search(
						originalQuestion: question.question,
						retrievalQuery: question.question,
						mode: .withRAG,
						strategy: strategy,
						candidateK: topK,
						topK: topK,
						similarityThreshold: -1
					)
					let basicAnswer = try await self.answer(
						question: question.question,
						retrieval: basicRetrieval,
						apiKey: key,
						model: model
					)
					let rewrite = try await self.queryRewriter.rewrite(
						question: question.question,
						conversationContext: "",
						apiKey: key,
						model: model
					)
					let enhancedRetrieval = try await self.retrievalService.search(
						originalQuestion: question.question,
						retrievalQuery: rewrite.query,
						mode: .enhancedRAG,
						strategy: strategy,
						candidateK: candidateK,
						topK: topK,
						similarityThreshold: similarityThreshold
					)
					let enhancedAnswer = try await self.answer(
						question: question.question,
						retrieval: enhancedRetrieval,
						apiKey: key,
						model: model
					)
					let scores = try await self.judge(
						question: question,
						basicAnswer: basicAnswer.text,
						enhancedAnswer: enhancedAnswer.text,
						swapAnswers: index.isMultiple(of: 2),
						apiKey: key,
						model: model
					)
					self.results.append(
						RerankingComparisonResult(
							question: question,
							rewrittenQuery: rewrite.query,
							rewriteDuration: rewrite.duration,
							rewriteTokens: rewrite.usage?.totalTokens,
							basicRetrieval: basicRetrieval,
							enhancedRetrieval: enhancedRetrieval,
							basicAnswer: basicAnswer.text,
							enhancedAnswer: enhancedAnswer.text,
							basicScore: scores.basic,
							enhancedScore: scores.enhanced,
							basicDuration: basicAnswer.duration,
							enhancedDuration: enhancedAnswer.duration,
							basicTokens: basicAnswer.tokens,
							enhancedTokens: combinedTokens(
								rewrite.usage?.totalTokens,
								enhancedAnswer.tokens
							)
						)
					)
				}
			} catch is CancellationError {
				self.errorText = "Evaluation cancelled. Completed rows are preserved."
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
		let summary = RerankingEvaluationSummary(results: results)
		var lines = [
			"# Day 23 — query rewrite and reranking comparison",
			"",
			"- Model: `\(model.rawValue)`",
			"- Strategy: `\(strategy.rawValue)`",
			"- Candidates before: **\(candidateK)**",
			"- Similarity threshold: **\(String(format: "%.2f", similarityThreshold))**",
			"- Top-K after: **\(topK)**",
			"- Questions completed: **\(results.count)/\(questions.count)**",
			"",
			"| Metric | Basic RAG | Enhanced RAG |",
			"|---|---:|---:|",
			"| Blind judge score | \(summary.basicScore)/\(summary.maximumScore) | \(summary.enhancedScore)/\(summary.maximumScore) |",
			"| Expected sources | \(summary.basicSourceHits)/\(summary.expectedSourceCount) | \(summary.enhancedSourceHits)/\(summary.expectedSourceCount) |",
			"| MRR | \(String(format: "%.4f", summary.basicMRR)) | \(String(format: "%.4f", summary.enhancedMRR)) |",
			"| Answer + rewrite time | \(String(format: "%.2f", summary.basicDuration)) s | \(String(format: "%.2f", summary.enhancedDuration)) s |",
			"| Tokens | \(summary.basicTokens) | \(summary.enhancedTokens) |",
			"",
			"Enhanced flow: **\(summary.candidatesBefore) candidates → \(summary.passedThreshold) passed threshold → \(summary.finalChunks) final**.",
			"Expected sources present before filtering: **\(summary.candidateSourceHits)/\(summary.expectedSourceCount)**.",
			"Filtered candidates: **\(summary.filteredChunks)**. Empty contexts: **\(summary.emptyContextCount)**.",
		]

		for result in results {
			lines.append(contentsOf: [
				"",
				"## \(result.question.id.uppercased()). \(result.question.question)",
				"",
				"**Expectation:** \(result.question.expectation)",
				"",
				"**Rewrite:** \(result.rewrittenQuery)",
				"",
				"**Basic sources:** \(sourceText(result.basicRetrieval))",
				"",
				"**Enhanced sources:** \(sourceText(result.enhancedRetrieval))",
				"",
				"### Basic RAG — \(result.basicScore.score)/2",
				"",
				result.basicAnswer,
				"",
				"Judge: \(result.basicScore.reason)",
				"",
				"### Enhanced RAG — \(result.enhancedScore.score)/2",
				"",
				result.enhancedAnswer,
				"",
				"Judge: \(result.enhancedScore.reason)",
			])
		}
		return lines.joined(separator: "\n") + "\n"
	}
}

private extension RerankingEvaluationViewModel {
	struct AnswerResult {
		let text: String
		let duration: TimeInterval
		let tokens: Int?
	}

	struct JudgePayload: Decodable {
		let answerA: JudgeItem
		let answerB: JudgeItem

		private enum CodingKeys: String, CodingKey {
			case answerA = "answer_a"
			case answerB = "answer_b"
		}
	}

	struct JudgeItem: Decodable {
		let score: Int
		let reason: String
	}

	func answer(
		question: String,
		retrieval: RAGSearchResponse,
		apiKey: String,
		model: AIAdventModel
	) async throws -> AnswerResult {
		try await request(
			messages: [
				OpenAIChatMessage(role: "system", content: retrieval.promptBlock),
				OpenAIChatMessage(role: "user", content: question),
			],
			apiKey: apiKey,
			model: model
		)
	}

	func request(
		messages: [OpenAIChatMessage],
		apiKey: String,
		model: AIAdventModel
	) async throws -> AnswerResult {
		let startedAt = Date()
		let response = try await networkClient.makeData(
			from: OpenAIResponseRequest(
				apiKey: apiKey,
				model: model.rawValue,
				messages: messages
			)
		)
		guard let text = response.message?.content,
			!text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
		else {
			throw RerankingEvaluationError.emptyModelResponse
		}
		return AnswerResult(
			text: text,
			duration: Date().timeIntervalSince(startedAt),
			tokens: response.usage?.totalTokens
		)
	}

	func judge(
		question: RAGControlQuestion,
		basicAnswer: String,
		enhancedAnswer: String,
		swapAnswers: Bool,
		apiKey: String,
		model: AIAdventModel
	) async throws -> (basic: RAGJudgeScore, enhanced: RAGJudgeScore) {
		let first = swapAnswers ? enhancedAnswer : basicAnswer
		let second = swapAnswers ? basicAnswer : enhancedAnswer
		let response = try await request(
			messages: [
				OpenAIChatMessage(role: "system", content: "You are a strict blind evaluator."),
				OpenAIChatMessage(
					role: "user",
					content: """
					Question: \(question.question)
					Expected answer: \(question.expectation)

					Answer A:
					\(first)

					Answer B:
					\(second)

					Score each answer independently: 0 = incorrect or missing, 1 = partially correct, 2 = correct and complete.
					Do not reward citations by themselves. Return only JSON:
					{"answer_a":{"score":0,"reason":"..."},"answer_b":{"score":0,"reason":"..."}}
					"""
				),
			],
			apiKey: apiKey,
			model: model
		)
		let payload = try decodeJudgePayload(response.text)
		let firstScore = RAGJudgeScore(
			score: min(max(payload.answerA.score, 0), 2),
			reason: payload.answerA.reason
		)
		let secondScore = RAGJudgeScore(
			score: min(max(payload.answerB.score, 0), 2),
			reason: payload.answerB.reason
		)
		return swapAnswers
			? (basic: secondScore, enhanced: firstScore)
			: (basic: firstScore, enhanced: secondScore)
	}

	func decodeJudgePayload(_ text: String) throws -> JudgePayload {
		guard let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}") else {
			throw RerankingEvaluationError.invalidJudgeResponse
		}
		let data = Data(text[start...end].utf8)
		do {
			return try JSONDecoder().decode(JudgePayload.self, from: data)
		} catch {
			throw RerankingEvaluationError.invalidJudgeResponse
		}
	}

	func sourceText(_ retrieval: RAGSearchResponse) -> String {
		retrieval.hits.map {
			"[S\($0.rank ?? $0.candidateRank)] `\($0.source)` "
				+ "(cos \(String(format: "%.4f", $0.similarityScore)), final \(String(format: "%.4f", $0.score)))"
		}.joined(separator: ", ")
	}

	func combinedTokens(_ first: Int?, _ second: Int?) -> Int? {
		guard first != nil || second != nil else { return nil }
		return (first ?? 0) + (second ?? 0)
	}
}

private enum RerankingEvaluationError: LocalizedError {
	case emptyModelResponse
	case invalidJudgeResponse

	var errorDescription: String? {
		switch self {
			case .emptyModelResponse:
				return "The model returned an empty evaluation response."
			case .invalidJudgeResponse:
				return "The blind judge returned invalid JSON. Run the comparison again."
		}
	}
}
