import Foundation

@main
struct ConversationTaskMemorySmoke {
	static func main() throws {
		precondition(RAGMode.memoryRAG.usesRetrieval)
		precondition(RAGMode.memoryRAG.usesEnhancedRetrieval)
		precondition(RAGMode.memoryRAG.requiresGroundedAnswer)
		precondition(RAGMode.memoryRAG.usesConversationTaskMemory)

		let first = try run(
			branchID: "scenario-chunking",
			steps: chunkingScenario,
			expectedGoalTerm: "стратегию разбиения",
			expectedConstraintTerms: ["локальный", "четырёх", "embeddinggemma"],
			expectedTerms: ["F", "S"]
		)
		let second = try run(
			branchID: "scenario-mcp",
			steps: mcpScenario,
			expectedGoalTerm: "MCP",
			expectedConstraintTerms: ["iOS", "четыре", "последовательно"],
			expectedTerms: ["владелец", "маршрут"]
		)
		precondition(first.revision == 10)
		precondition(second.revision == 10)
		print("Conversation task memory: 2 scenarios × 10 turns passed")
	}

	private static func run(
		branchID: String,
		steps: [Step],
		expectedGoalTerm: String,
		expectedConstraintTerms: [String],
		expectedTerms: [String]
	) throws -> ConversationTaskMemory {
		precondition(steps.count == 10)
		var memory: ConversationTaskMemory?
		var answersWithSources = 0
		for step in steps {
			let reduction = try ConversationTaskMemoryReducer.reduce(
				responseText: try payload(for: step),
				previous: memory,
				branchID: branchID,
				latestUserMessage: step.message,
				now: Date(timeIntervalSince1970: TimeInterval((memory?.revision ?? 0) + 1))
			)
			memory = reduction.memory
			precondition(!reduction.searchQuery.isEmpty)
			let grounded = try GroundedRAGValidator.validate(
				"""
				{"answer":"Ответ продолжает текущую задачу [S1].","evidence":[{"citation":"S1","quote":"The project documentation provides the requested implementation details."}]}
				""",
				against: retrievalResponse()
			)
			precondition(!grounded.citations.isEmpty)
			precondition(grounded.renderedText.contains("Источники"))
			answersWithSources += 1
		}

		guard let memory else { preconditionFailure("Scenario produced no memory") }
		precondition(answersWithSources == 10)
		precondition(memory.goal.localizedCaseInsensitiveContains(expectedGoalTerm))
		let constraintText = memory.constraints.joined(separator: " ")
		for term in expectedConstraintTerms {
			precondition(constraintText.localizedCaseInsensitiveContains(term))
		}
		let actualTerms = memory.terms.map(\.term)
		for term in expectedTerms {
			precondition(actualTerms.contains { $0.caseInsensitiveCompare(term) == .orderedSame })
		}
		return memory
	}

	private static func payload(for step: Step) throws -> String {
		let data = try JSONEncoder().encode(
			Payload(
				searchQuery: step.searchQuery,
				goal: step.goal,
				clarifications: step.clarifications,
				constraints: step.constraints,
				terms: step.terms
			)
		)
		return String(decoding: data, as: UTF8.self)
	}

	private static func retrievalResponse() -> RAGSearchResponse {
		let hit = RAGRetrievalHit(
			rank: 1,
			candidateRank: 1,
			score: 0.7,
			similarityScore: 0.6,
			lexicalScore: 0.5,
			metadataScore: 0.5,
			passedThreshold: true,
			filterReason: nil,
			chunkID: "scenario-chunk",
			strategy: "fixed",
			source: "README.md",
			fileName: "README.md",
			title: "AIAdvent",
			section: "Implementation",
			chunkIndex: 0,
			startOffset: 0,
			endOffset: 80,
			wordCount: 9,
			text: "The project documentation provides the requested implementation details."
		)
		return RAGSearchResponse(
			query: "query",
			originalQuery: "question",
			retrievalQuery: "standalone query",
			retrievalMode: "enhanced",
			strategy: "fixed",
			candidateK: 12,
			topK: 4,
			similarityThreshold: 0.4,
			runID: "run",
			embeddingModel: "embeddinggemma",
			embeddingDimension: 768,
			candidateCount: 1,
			postThresholdCount: 1,
			filteredCount: 0,
			hits: [hit],
			filteredOut: []
		)
	}

	private struct Payload: Encodable {
		let searchQuery: String
		let goal: String
		let clarifications: [String]
		let constraints: [String]
		let terms: [ConversationTerm]

		private enum CodingKeys: String, CodingKey {
			case searchQuery = "search_query"
			case goal, clarifications, constraints, terms
		}
	}

	private struct Step {
		let message: String
		let searchQuery: String
		let goal: String
		let clarifications: [String]
		let constraints: [String]
		let terms: [ConversationTerm]
	}

	private static let chunkingGoal = "Выбрать стратегию разбиения документов для проектного RAG"
	private static let chunkingScenario: [Step] = [
		Step(message: "Сравним два способа разбиения.", searchQuery: "fixed structural chunking", goal: chunkingGoal, clarifications: [], constraints: [], terms: []),
		Step(message: "Работаем только с локальным проектом.", searchQuery: "local project document index chunking", goal: chunkingGoal, clarifications: ["База — текущий проект"], constraints: ["Использовать только локальный индекс"], terms: []),
		Step(message: "Главное — точный поиск функций.", searchQuery: "chunking exact function retrieval", goal: chunkingGoal, clarifications: ["Приоритет — точный поиск функций"], constraints: ["Использовать только локальный индекс"], terms: []),
		Step(message: "В ответе не больше четырёх чанков.", searchQuery: "chunking top 4 context", goal: chunkingGoal, clarifications: ["Приоритет — точный поиск функций"], constraints: ["Использовать только локальный индекс", "Передавать не больше четырёх чанков"], terms: []),
		Step(message: "Fixed называем F.", searchQuery: "fixed chunking defaults", goal: chunkingGoal, clarifications: ["Приоритет — точный поиск функций"], constraints: ["Использовать только локальный индекс", "Передавать не больше четырёх чанков"], terms: [ConversationTerm(term: "F", meaning: "fixed-size strategy")]),
		Step(message: "Structural называем S.", searchQuery: "structural chunking defaults", goal: chunkingGoal, clarifications: ["Приоритет — точный поиск функций"], constraints: ["Использовать только локальный индекс", "Передавать не больше четырёх чанков"], terms: [ConversationTerm(term: "F", meaning: "fixed-size strategy"), ConversationTerm(term: "S", meaning: "structure-aware strategy")]),
		Step(message: "Какие у них размеры?", searchQuery: "fixed structural default size overlap", goal: chunkingGoal, clarifications: ["Приоритет — точный поиск функций"], constraints: ["Использовать только локальный индекс", "Передавать не больше четырёх чанков"], terms: [ConversationTerm(term: "F", meaning: "fixed-size strategy"), ConversationTerm(term: "S", meaning: "structure-aware strategy")]),
		Step(message: "Модель векторов не меняем.", searchQuery: "embeddinggemma chunking index", goal: chunkingGoal, clarifications: ["Приоритет — точный поиск функций"], constraints: ["Использовать только локальный индекс", "Передавать не больше четырёх чанков", "Не менять embeddinggemma"], terms: [ConversationTerm(term: "F", meaning: "fixed-size strategy"), ConversationTerm(term: "S", meaning: "structure-aware strategy")]),
		Step(message: "Задержка менее важна, чем точность.", searchQuery: "chunking retrieval accuracy tradeoffs", goal: chunkingGoal, clarifications: ["Приоритет — точный поиск функций", "Точность важнее задержки"], constraints: ["Использовать только локальный индекс", "Передавать не больше четырёх чанков", "Не менять embeddinggemma"], terms: [ConversationTerm(term: "F", meaning: "fixed-size strategy"), ConversationTerm(term: "S", meaning: "structure-aware strategy")]),
		Step(message: "Дай итоговую рекомендацию.", searchQuery: "fixed structural recommendation exact function retrieval", goal: chunkingGoal, clarifications: ["Приоритет — точный поиск функций", "Точность важнее задержки"], constraints: ["Использовать только локальный индекс", "Передавать не больше четырёх чанков", "Не менять embeddinggemma"], terms: [ConversationTerm(term: "F", meaning: "fixed-size strategy"), ConversationTerm(term: "S", meaning: "structure-aware strategy")]),
	]

	private static let mcpGoal = "Подготовить объяснение архитектуры MCP для macOS-клиента"
	private static let mcpScenario: [Step] = [
		Step(message: "Разберём архитектуру MCP.", searchQuery: "MCP architecture macOS", goal: mcpGoal, clarifications: [], constraints: [], terms: []),
		Step(message: "Интересует только macOS-клиент.", searchQuery: "macOS MCP client architecture", goal: mcpGoal, clarifications: ["Платформа — macOS"], constraints: ["Не описывать iOS"], terms: []),
		Step(message: "Сколько локальных серверов?", searchQuery: "local MCP servers ports", goal: mcpGoal, clarifications: ["Платформа — macOS"], constraints: ["Не описывать iOS", "Показать четыре локальных сервера"], terms: []),
		Step(message: "Владельцем называем сервер инструмента.", searchQuery: "MCP tool owning server", goal: mcpGoal, clarifications: ["Платформа — macOS"], constraints: ["Не описывать iOS", "Показать четыре локальных сервера"], terms: [ConversationTerm(term: "владелец", meaning: "сервер, которому принадлежит инструмент")]),
		Step(message: "Как строится имя инструмента?", searchQuery: "MCP qualified tool name serverID nativeToolName", goal: mcpGoal, clarifications: ["Платформа — macOS"], constraints: ["Не описывать iOS", "Показать четыре локальных сервера"], terms: [ConversationTerm(term: "владелец", meaning: "сервер, которому принадлежит инструмент")]),
		Step(message: "Маршрут — это связь имени с владельцем.", searchQuery: "MCP tool route owning server", goal: mcpGoal, clarifications: ["Платформа — macOS"], constraints: ["Не описывать iOS", "Показать четыре локальных сервера"], terms: [ConversationTerm(term: "владелец", meaning: "сервер, которому принадлежит инструмент"), ConversationTerm(term: "маршрут", meaning: "связь имени инструмента с сервером-владельцем")]),
		Step(message: "Вызовы должны быть последовательными.", searchQuery: "Agent sequential MCP tool calls", goal: mcpGoal, clarifications: ["Платформа — macOS"], constraints: ["Не описывать iOS", "Показать четыре локальных сервера", "Описывать вызовы последовательно"], terms: [ConversationTerm(term: "владелец", meaning: "сервер, которому принадлежит инструмент"), ConversationTerm(term: "маршрут", meaning: "связь имени инструмента с сервером-владельцем")]),
		Step(message: "Какой лимит раундов?", searchQuery: "Agent maximum MCP tool rounds", goal: mcpGoal, clarifications: ["Платформа — macOS", "Нужно указать лимит раундов"], constraints: ["Не описывать iOS", "Показать четыре локальных сервера", "Описывать вызовы последовательно"], terms: [ConversationTerm(term: "владелец", meaning: "сервер, которому принадлежит инструмент"), ConversationTerm(term: "маршрут", meaning: "связь имени инструмента с сервером-владельцем")]),
		Step(message: "Источники нужны в каждом ответе.", searchQuery: "MCP architecture source citations", goal: mcpGoal, clarifications: ["Платформа — macOS", "Нужно указать лимит раундов"], constraints: ["Не описывать iOS", "Показать четыре локальных сервера", "Описывать вызовы последовательно", "Всегда выводить источники"], terms: [ConversationTerm(term: "владелец", meaning: "сервер, которому принадлежит инструмент"), ConversationTerm(term: "маршрут", meaning: "связь имени инструмента с сервером-владельцем")]),
		Step(message: "Собери итоговую схему.", searchQuery: "macOS MCP servers qualified names routes sequential tool calls", goal: mcpGoal, clarifications: ["Платформа — macOS", "Нужно указать лимит раундов"], constraints: ["Не описывать iOS", "Показать четыре локальных сервера", "Описывать вызовы последовательно", "Всегда выводить источники"], terms: [ConversationTerm(term: "владелец", meaning: "сервер, которому принадлежит инструмент"), ConversationTerm(term: "маршрут", meaning: "связь имени инструмента с сервером-владельцем")]),
	]
}
