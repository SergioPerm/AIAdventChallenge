import Combine
import Foundation
import NetworkClient

@MainActor
final class RAGEvaluationViewModel: ObservableObject {
	@Published private(set) var results: [RAGComparisonResult] = []
	@Published private(set) var currentQuestion = 0
	@Published private(set) var isRunning = false
	@Published private(set) var errorText: String?

	let questions = RAGControlQuestion.all

	private let networkClient: NetworkClient
	private let retrievalService: any RAGRetrievalServicing
	private var evaluationTask: Task<Void, Never>?

	var summary: RAGEvaluationSummary? {
		results.isEmpty ? nil : RAGEvaluationSummary(results: results)
	}

	init(retrievalService: any RAGRetrievalServicing = RAGRetrievalClient()) {
		self.retrievalService = retrievalService
		self.networkClient = NetworkClient(
			downloader: URLSession.shared,
			requestMaker: RequestMaker(host: "api.openai.com")
		)
	}

	func run(
		apiKey: String,
		model: AIAdventModel,
		strategy: RAGChunkStrategy,
		topK: Int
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
					let without = try await self.answerWithoutRAG(
						question: question.question,
						apiKey: key,
						model: model
					)
					let retrieval = try await self.retrievalService.search(
						originalQuestion: question.question,
						retrievalQuery: question.question,
						mode: .withRAG,
						strategy: strategy,
						candidateK: topK,
						topK: topK,
						similarityThreshold: -1
					)
					let withRAG = try await self.answerWithRAG(
						question: question.question,
						retrieval: retrieval,
						apiKey: key,
						model: model
					)
					let scores = try await self.judge(
						question: question,
						withoutRAGAnswer: without.text,
						withRAGAnswer: withRAG.text,
						swapAnswers: index.isMultiple(of: 2),
						apiKey: key,
						model: model
					)
					self.results.append(
						RAGComparisonResult(
							question: question,
							withoutRAGAnswer: without.text,
							withRAGAnswer: withRAG.text,
							retrieval: retrieval,
							withoutRAGScore: scores.without,
							withRAGScore: scores.withRAG,
							withoutRAGDuration: without.duration,
							withRAGDuration: withRAG.duration,
							withoutRAGTokens: without.tokens,
							withRAGTokens: withRAG.tokens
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

	func markdownReport(model: AIAdventModel, strategy: RAGChunkStrategy, topK: Int) -> String {
		let summary = RAGEvaluationSummary(results: results)
		var lines = [
			"# Day 22 — RAG quality comparison",
			"",
			"- Model: `\(model.rawValue)`",
			"- Strategy: `\(strategy.rawValue)`",
			"- Top-K: **\(topK)**",
			"- Questions completed: **\(results.count)/\(questions.count)**",
			"",
			"| Metric | Without RAG | With RAG |",
			"|---|---:|---:|",
			"| Blind judge score | \(summary.withoutRAGScore)/\(summary.maximumScore) | \(summary.withRAGScore)/\(summary.maximumScore) |",
			"| Total answer time | \(String(format: "%.2f", summary.withoutRAGDuration)) s | \(String(format: "%.2f", summary.withRAGDuration)) s |",
			"",
			"Expected sources retrieved: **\(summary.sourceHits)/\(summary.expectedSourceCount)**.",
		]

		for result in results {
			lines.append(contentsOf: [
				"",
				"## \(result.question.id.uppercased()). \(result.question.question)",
				"",
				"**Expectation:** \(result.question.expectation)",
				"",
				"**Expected sources:** \(result.question.expectedSources.map { "`\($0)`" }.joined(separator: ", "))",
				"",
				"**Retrieved:** \(result.retrieval.hits.map { "[S\($0.rank ?? $0.candidateRank)] `\($0.source)` (\(String(format: "%.4f", $0.score)))" }.joined(separator: ", "))",
				"",
				"### Without RAG — \(result.withoutRAGScore.score)/2",
				"",
				result.withoutRAGAnswer,
				"",
				"Judge: \(result.withoutRAGScore.reason)",
				"",
				"### With RAG — \(result.withRAGScore.score)/2",
				"",
				result.withRAGAnswer,
				"",
				"Judge: \(result.withRAGScore.reason)",
			])
		}
		return lines.joined(separator: "\n") + "\n"
	}
}

private extension RAGEvaluationViewModel {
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

	func answerWithoutRAG(
		question: String,
		apiKey: String,
		model: AIAdventModel
	) async throws -> AnswerResult {
		try await request(
			messages: [
				OpenAIChatMessage(
					role: "system",
					content: "Answer the question directly. If you do not know a project-specific fact, say so instead of inventing it."
				),
				OpenAIChatMessage(role: "user", content: question),
			],
			apiKey: apiKey,
			model: model
		)
	}

	func answerWithRAG(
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
			throw RAGEvaluationError.emptyModelResponse
		}
		return AnswerResult(
			text: text,
			duration: Date().timeIntervalSince(startedAt),
			tokens: response.usage?.totalTokens
		)
	}

	func judge(
		question: RAGControlQuestion,
		withoutRAGAnswer: String,
		withRAGAnswer: String,
		swapAnswers: Bool,
		apiKey: String,
		model: AIAdventModel
	) async throws -> (without: RAGJudgeScore, withRAG: RAGJudgeScore) {
		let first = swapAnswers ? withRAGAnswer : withoutRAGAnswer
		let second = swapAnswers ? withoutRAGAnswer : withRAGAnswer
		let prompt = """
		Question: \(question.question)

		Expected answer: \(question.expectation)

		Answer A:
		\(first)

		Answer B:
		\(second)

		Score each answer independently for factual correctness and completeness against the expectation:
		0 = incorrect or missing, 1 = partially correct, 2 = correct and complete.
		Do not reward verbosity or citations by themselves. Return only JSON:
		{"answer_a":{"score":0,"reason":"..."},"answer_b":{"score":0,"reason":"..."}}
		"""
		let response = try await request(
			messages: [
				OpenAIChatMessage(role: "system", content: "You are a strict blind evaluator."),
				OpenAIChatMessage(role: "user", content: prompt),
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
			? (without: secondScore, withRAG: firstScore)
			: (without: firstScore, withRAG: secondScore)
	}

	func decodeJudgePayload(_ text: String) throws -> JudgePayload {
		guard let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}") else {
			throw RAGEvaluationError.invalidJudgeResponse
		}
		let json = String(text[start...end])
		guard let data = json.data(using: .utf8) else {
			throw RAGEvaluationError.invalidJudgeResponse
		}
		do {
			return try JSONDecoder().decode(JudgePayload.self, from: data)
		} catch {
			throw RAGEvaluationError.invalidJudgeResponse
		}
	}
}

private enum RAGEvaluationError: LocalizedError {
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
