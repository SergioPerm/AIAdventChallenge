import AppKit
import Combine
import Foundation
import NetworkClient
import SwiftUI
import UniformTypeIdentifiers

struct MemoryChatScenario: Identifiable, Equatable {
	let id: String
	let title: String
	let description: String
	let messages: [String]
	let expectedMemoryTerms: [String]
	let expectedDefinedTerms: [String]

	static let all: [MemoryChatScenario] = [
		MemoryChatScenario(
			id: "chunking",
			title: "Выбор способа разбиения",
			description: "Цель, ограничения, обозначения F/S и итоговая рекомендация.",
			messages: [
				"Хочу выбрать способ разбиения документов для RAG. Какие два варианта реализованы в проекте?",
				"Работаем только с локальной базой проекта. Где задаются настройки этих вариантов?",
				"Главное — точно находить функции и типы. Какой вариант лучше сохраняет структуру кода?",
				"В ответ модели передаём не больше четырёх чанков. Где настраивается это ограничение?",
				"Будем называть fixed-size буквой F. Какие у F значения размера и перекрытия по умолчанию?",
				"Structure-aware называем S. Какие значения размера и перекрытия установлены у S?",
				"Сравни F и S по способу формирования чанков, сохрани наши обозначения.",
				"Модель embeddinggemma менять нельзя. Где она используется при поиске?",
				"Задержка менее важна, чем точность. Какие измерения качества есть в проекте?",
				"С учётом всей нашей цели и ограничений дай итоговую рекомендацию между F и S.",
			],
			expectedMemoryTerms: ["локаль", "четыр", "embeddinggemma"],
			expectedDefinedTerms: ["F", "S"]
		),
		MemoryChatScenario(
			id: "mcp",
			title: "Архитектура MCP",
			description: "Цель, четыре сервера, последовательные вызовы и пользовательские термины.",
			messages: [
				"Хочу подготовить объяснение архитектуры MCP в macOS-клиенте. С каких компонентов начать?",
				"Рассматриваем только macOS-приложение. Где регистрируются локальные серверы?",
				"Нужно обязательно показать все четыре сервера. Как они называются и какие у них порты?",
				"Сервер, которому принадлежит инструмент, будем называть владельцем. Где хранится владелец?",
				"Как строится полное имя инструмента и зачем оно нужно?",
				"Связь полного имени с владельцем назовём маршрутом. Из каких данных состоит маршрут?",
				"Вызовы нужно описывать последовательно. Как Agent выполняет несколько инструментов?",
				"Какой предел числа раундов установлен и где он задан?",
				"Источники нужны в каждом ответе. Какие файлы подтверждают регистрацию и маршрутизацию?",
				"Собери итоговую схему, не теряя цель, четыре сервера, последовательность, владельца и маршрут.",
			],
			expectedMemoryTerms: ["macOS", "четыр", "последователь"],
			expectedDefinedTerms: ["владелец", "маршрут"]
		),
	]
}

struct MemoryChatTurnResult: Identifiable, Equatable {
	let id = UUID()
	let number: Int
	let userMessage: String
	let searchQuery: String
	let memory: ConversationTaskMemory
	let retrieval: RAGSearchResponse
	let answer: GroundedRAGAnswer
	let duration: TimeInterval

	var hasSources: Bool { !answer.isRefusal && !answer.citations.isEmpty }
	var hasQuotes: Bool { hasSources && answer.citations.allSatisfy { !$0.quote.isEmpty } }
}

struct MemoryChatScenarioResult: Identifiable, Equatable {
	let scenario: MemoryChatScenario
	let turns: [MemoryChatTurnResult]

	var id: String { scenario.id }
	var finalMemory: ConversationTaskMemory? { turns.last?.memory }
	var answersWithSources: Int { turns.filter(\.hasSources).count }
	var answersWithQuotes: Int { turns.filter(\.hasQuotes).count }
	var noRefusals: Bool { turns.allSatisfy { !$0.answer.isRefusal } }
	var memoryRevisionPassed: Bool { finalMemory?.revision == scenario.messages.count }
	var expectedMemoryTermsFound: [String] {
		guard let text = finalMemory?.promptText else { return [] }
		return scenario.expectedMemoryTerms.filter {
			text.localizedCaseInsensitiveContains($0)
		}
	}
	var expectedDefinedTermsFound: [String] {
		let actual = finalMemory?.terms.map(\.term) ?? []
		return scenario.expectedDefinedTerms.filter { expected in
			actual.contains { $0.caseInsensitiveCompare(expected) == .orderedSame }
		}
	}
	var memoryTermsPassed: Bool {
		expectedMemoryTermsFound.count == scenario.expectedMemoryTerms.count
			&& expectedDefinedTermsFound.count == scenario.expectedDefinedTerms.count
	}
	var passed: Bool {
		answersWithSources == scenario.messages.count
			&& answersWithQuotes == scenario.messages.count
			&& noRefusals
			&& memoryRevisionPassed
			&& memoryTermsPassed
	}
}

@MainActor
final class MemoryChatEvaluationViewModel: ObservableObject {
	@Published private(set) var results: [MemoryChatScenarioResult] = []
	@Published private(set) var currentScenario = 0
	@Published private(set) var currentTurn = 0
	@Published private(set) var isRunning = false
	@Published private(set) var errorText: String?

	let scenarios = MemoryChatScenario.all

	private let updater: ConversationTaskMemoryUpdater
	private let retrievalService: any RAGRetrievalServicing
	private let answerGenerator: GroundedRAGAnswerGenerator
	private var task: Task<Void, Never>?

	init(retrievalService: any RAGRetrievalServicing = RAGRetrievalClient()) {
		let client = NetworkClient(
			downloader: URLSession.shared,
			requestMaker: RequestMaker(host: "api.openai.com")
		)
		updater = ConversationTaskMemoryUpdater(networkClient: client)
		self.retrievalService = retrievalService
		answerGenerator = GroundedRAGAnswerGenerator(
			openAINetworkClient: client,
			ollamaNetworkClient: client
		)
	}

	func runAll(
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
			errorText = "API key is required to run the long scenarios."
			return
		}

		results = []
		currentScenario = 0
		currentTurn = 0
		errorText = nil
		isRunning = true
		task = Task { [weak self] in
			guard let self else { return }
			do {
				for (scenarioIndex, scenario) in self.scenarios.enumerated() {
					try Task.checkCancellation()
					self.currentScenario = scenarioIndex + 1
					let result = try await self.runScenario(
						scenario,
						apiKey: key,
						model: model,
						strategy: strategy,
						candidateK: candidateK,
						topK: topK,
						similarityThreshold: similarityThreshold
					)
					self.results.append(result)
				}
			} catch is CancellationError {
				self.errorText = "Long-scenario check cancelled. Completed scenarios are preserved."
			} catch {
				self.errorText = error.localizedDescription
			}
			self.isRunning = false
			self.task = nil
		}
	}

	func cancel() {
		task?.cancel()
	}

	func markdownReport(
		model: AIAdventModel,
		strategy: RAGChunkStrategy,
		candidateK: Int,
		topK: Int,
		similarityThreshold: Double
	) -> String {
		let totalTurns = results.reduce(0) { $0 + $1.turns.count }
		let sourceTurns = results.reduce(0) { $0 + $1.answersWithSources }
		let quoteTurns = results.reduce(0) { $0 + $1.answersWithQuotes }
		var lines = [
			"# Day 25 — Memory RAG chat long scenarios",
			"",
			"- Model: `\(model.rawValue)`",
			"- Strategy: `\(strategy.rawValue)`",
			"- Retrieval: **\(candidateK) → threshold \(String(format: "%.2f", similarityThreshold)) → \(topK)**",
			"- Scenarios completed: **\(results.count)/\(scenarios.count)**",
			"- Answers with sources: **\(sourceTurns)/\(totalTurns)**",
			"- Answers with quotes: **\(quoteTurns)/\(totalTurns)**",
		]

		for result in results {
			lines.append(contentsOf: [
				"",
				"## \(result.scenario.title) — \(result.passed ? "PASS" : "FAIL")",
				"",
				"- Turns with sources: **\(result.answersWithSources)/\(result.turns.count)**",
				"- Turns with quotes: **\(result.answersWithQuotes)/\(result.turns.count)**",
				"- Final revision: **\(result.finalMemory?.revision ?? 0)/\(result.scenario.messages.count)**",
				"- Expected memory values: **\(result.expectedMemoryTermsFound.count)/\(result.scenario.expectedMemoryTerms.count)**",
				"- Defined terms preserved: **\(result.expectedDefinedTermsFound.count)/\(result.scenario.expectedDefinedTerms.count)**",
				"",
				result.finalMemory?.promptText ?? "No final memory",
			])
			for turn in result.turns {
				lines.append(contentsOf: [
					"",
					"### Turn \(turn.number)",
					"",
					"**User:** \(turn.userMessage)",
					"",
					"**Search query:** \(turn.searchQuery)",
					"",
					turn.answer.renderedText,
				])
			}
		}
		return lines.joined(separator: "\n") + "\n"
	}
}

private extension MemoryChatEvaluationViewModel {
	func runScenario(
		_ scenario: MemoryChatScenario,
		apiKey: String,
		model: AIAdventModel,
		strategy: RAGChunkStrategy,
		candidateK: Int,
		topK: Int,
		similarityThreshold: Double
	) async throws -> MemoryChatScenarioResult {
		var memory: ConversationTaskMemory?
		var conversation: [(role: String, text: String)] = []
		var turns: [MemoryChatTurnResult] = []
		let branchID = "evaluation-\(scenario.id)-\(UUID().uuidString)"

		for (index, message) in scenario.messages.enumerated() {
			try Task.checkCancellation()
			currentTurn = index + 1
			let startedAt = Date()
			let context = Self.contextText(conversation)
			let update = try await updater.update(
				latestUserMessage: message,
				conversationContext: context,
				previous: memory,
				branchID: branchID,
				apiKey: apiKey,
				model: model
			)
			memory = update.memory
			let retrieval = try await retrievalService.search(
				originalQuestion: message,
				retrievalQuery: update.searchQuery,
				mode: .memoryRAG,
				strategy: strategy,
				candidateK: candidateK,
				topK: topK,
				similarityThreshold: similarityThreshold
			)
			let generated = try await answerGenerator.generate(
				question: message,
				retrieval: retrieval,
				similarityThreshold: similarityThreshold,
				conversationContext: context,
				taskMemory: memory,
				apiKey: apiKey,
				model: model
			)
			conversation.append(("user", message))
			conversation.append(("assistant", generated.answer.renderedText))
			turns.append(
				MemoryChatTurnResult(
					number: index + 1,
					userMessage: message,
					searchQuery: update.searchQuery,
					memory: update.memory,
					retrieval: retrieval,
					answer: generated.answer,
					duration: Date().timeIntervalSince(startedAt)
				)
			)
		}
		return MemoryChatScenarioResult(scenario: scenario, turns: turns)
	}

	static func contextText(_ conversation: [(role: String, text: String)]) -> String {
		conversation.suffix(8).map { item in
			let text = item.text.count <= 1_000 ? item.text : String(item.text.prefix(1_000))
			return "\(item.role): \(text)"
		}.joined(separator: "\n")
	}
}

struct MemoryChatEvaluationView: View {
	@ObservedObject var agentViewModel: AIAdventRequestViewModel
	@StateObject private var viewModel = MemoryChatEvaluationViewModel()

	var body: some View {
		VStack(spacing: 0) {
			header
			Divider()
			content
		}
		.frame(minWidth: 1_020, minHeight: 740)
		.background(Color.appBackground)
	}
}

private extension MemoryChatEvaluationView {
	var header: some View {
		VStack(alignment: .leading, spacing: 12) {
			HStack(alignment: .top, spacing: 16) {
				VStack(alignment: .leading, spacing: 3) {
					Text("Day 25 · Memory RAG long scenarios")
						.font(.title2.weight(.semibold))
					Text("Two isolated 10-turn chats. Every turn updates task memory, retrieves context, and validates sources.")
						.foregroundStyle(.secondary)
				}
				Spacer()
				if viewModel.isRunning {
					Button("Cancel", role: .destructive) { viewModel.cancel() }
				} else {
					Button("Run both scenarios") { runAll() }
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
				Text("\(agentViewModel.ragCandidateK) → \(agentViewModel.ragTopK) · ≥ \(agentViewModel.ragSimilarityThreshold, specifier: "%.2f")")
					.font(.caption.monospaced())
				SecureField("OpenAI API key", text: $agentViewModel.apiKey)
					.textFieldStyle(.roundedBorder)
					.frame(maxWidth: 270)
			}
			.disabled(viewModel.isRunning)

			if viewModel.isRunning {
				ProgressView(
					value: Double((viewModel.currentScenario - 1) * 10 + viewModel.currentTurn),
					total: 20
				) {
					Text("Scenario \(viewModel.currentScenario) of 2 · turn \(viewModel.currentTurn) of 10")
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
					if !viewModel.results.isEmpty { summary }
					ForEach(viewModel.scenarios) { scenario in
						if let result = viewModel.results.first(where: { $0.id == scenario.id }) {
							resultCard(result)
						} else {
							pendingCard(scenario)
						}
					}
				}
				.padding(20)
			}
		}
	}

	var summary: some View {
		let turns = viewModel.results.reduce(0) { $0 + $1.turns.count }
		let sources = viewModel.results.reduce(0) { $0 + $1.answersWithSources }
		let quotes = viewModel.results.reduce(0) { $0 + $1.answersWithQuotes }
		return GroupBox("Summary") {
			HStack(spacing: 30) {
				metric("Scenarios", "\(viewModel.results.filter(\.passed).count)/2")
				metric("Sources", "\(sources)/\(turns)")
				metric("Quotes", "\(quotes)/\(turns)")
				metric("Turns", "\(turns)/20")
				Spacer()
			}.padding(8)
		}
	}

	func pendingCard(_ scenario: MemoryChatScenario) -> some View {
		GroupBox("\(scenario.title) · pending") {
			VStack(alignment: .leading, spacing: 6) {
				Text(scenario.description)
				Text("10 messages · expected memory: \((scenario.expectedMemoryTerms + scenario.expectedDefinedTerms).joined(separator: ", "))")
					.font(.caption.monospaced())
					.foregroundStyle(.secondary)
			}.frame(maxWidth: .infinity, alignment: .leading).padding(8)
		}
	}

	func resultCard(_ result: MemoryChatScenarioResult) -> some View {
		GroupBox("\(result.scenario.title) · \(result.passed ? "PASS" : "FAIL")") {
			VStack(alignment: .leading, spacing: 10) {
				HStack(spacing: 10) {
					badge("sources \(result.answersWithSources)/10", result.answersWithSources == 10)
					badge("quotes \(result.answersWithQuotes)/10", result.answersWithQuotes == 10)
					badge("revision \(result.finalMemory?.revision ?? 0)/10", result.memoryRevisionPassed)
					badge(
						"memory \(result.expectedMemoryTermsFound.count + result.expectedDefinedTermsFound.count)/\(result.scenario.expectedMemoryTerms.count + result.scenario.expectedDefinedTerms.count)",
						result.memoryTermsPassed
					)
				}
				if let memory = result.finalMemory {
					DisclosureGroup("Final task memory") {
						Text(memory.promptText).font(.caption.monospaced()).textSelection(.enabled)
					}
				}
				ForEach(result.turns) { turn in
					DisclosureGroup("Turn \(turn.number) · \(turn.hasSources ? "sources ✓" : "no sources")") {
						VStack(alignment: .leading, spacing: 7) {
							Text(turn.userMessage).font(.headline)
							Text("Search: \(turn.searchQuery)").font(.caption).foregroundStyle(.blue)
							Text("Memory revision \(turn.memory.revision) · \(String(format: "%.2f", turn.duration)) s")
								.font(.caption2.monospaced()).foregroundStyle(.secondary)
							Text(turn.answer.renderedText).textSelection(.enabled)
						}.padding(.vertical, 5)
					}
				}
			}.padding(8)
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

	func runAll() {
		viewModel.runAll(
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
		panel.title = "Export memory chat scenarios"
		panel.nameFieldStringValue = "memory-rag-long-scenarios.md"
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
