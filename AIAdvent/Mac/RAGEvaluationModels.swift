import Foundation

struct RAGControlQuestion: Codable, Identifiable, Equatable, Sendable {
	let id: String
	let question: String
	let expectation: String
	let expectedSources: [String]

	private enum CodingKeys: String, CodingKey {
		case id, question, expectation
		case expectedSources = "expected_sources"
	}

	static let all: [RAGControlQuestion] = [
		RAGControlQuestion(
			id: "q01",
			question: "Какие локальные MCP-серверы регистрирует macOS-приложение и на каких портах?",
			expectation: "Research — 8000, Documents — 8001, Workspace — 8002, Indexing — 8003.",
			expectedSources: ["AIAdvent/Mac/AIAdventMacApp.swift"]
		),
		RAGControlQuestion(
			id: "q02",
			question: "Как формируется qualified name MCP-инструмента и как он связывается с сервером?",
			expectation: "Имя строится как serverID + '__' + nativeToolName; route хранит serverID и native tool name.",
			expectedSources: ["AIAdvent/App/MCPToolService.swift"]
		),
		RAGControlQuestion(
			id: "q03",
			question: "Как Agent выполняет несколько последовательных MCP tool calls и каким лимитом они ограничены?",
			expectation: "Agent добавляет assistant tool call и каждый tool result в сообщения, выполняет вызовы последовательно и ограничивает цикл восемью tool-раундами.",
			expectedSources: ["AIAdvent/App/Agent.swift"]
		),
		RAGControlQuestion(
			id: "q04",
			question: "Какие три слоя памяти определены в AIAdvent?",
			expectation: "Short-term, working и long-term memory; они представлены cases shortTerm, working и longTerm.",
			expectedSources: ["AIAdvent/App/MemoryModels.swift"]
		),
		RAGControlQuestion(
			id: "q05",
			question: "Как MemoryRepository обновляет memory entry и фиксирует это изменение?",
			expectation: "В GRDB-транзакции ищется запись по layer, branchID и key, затем record сохраняется и добавляется MemoryEvent с action upsert.",
			expectedSources: ["AIAdvent/App/MemoryRepository.swift"]
		),
		RAGControlQuestion(
			id: "q06",
			question: "Какие параметры Wikipedia API формирует WikipediaSearchClient.search и как метод сортирует raw_pages по полю index?",
			expectation: "Используется Wikipedia API action=query с generator=search, extracts и info; endpoint зависит от language, результаты сортируются по index.",
			expectedSources: ["MCPServer/src/research_mcp_server/search_client.py"]
		),
		RAGControlQuestion(
			id: "q07",
			question: "Как AIAdventDesktopView строит sidebar Section Memory Layers с Toggle для MemoryLayer.allCases и открывает Memory sheet?",
			expectation: "В sidebar секции Memory Layers есть toggle для каждого MemoryLayer; отдельное окно открывается кнопкой Open Memory или toolbar-кнопкой Memory.",
			expectedSources: ["AIAdvent/Mac/AIAdventDesktopView.swift"]
		),
		RAGControlQuestion(
			id: "q08",
			question: "Какие CLI entry points объявлены в Python package проекта?",
			expectation: "Объявлены aiadvent-research-mcp, aiadvent-documents-mcp, aiadvent-workspace-mcp, aiadvent-indexing-mcp и aiadvent-build-index.",
			expectedSources: ["MCPServer/pyproject.toml"]
		),
		RAGControlQuestion(
			id: "q09",
			question: "Каковы значения chunking по умолчанию для fixed и structural стратегий?",
			expectation: "Fixed size — 220 слов с overlap 40; structural max — 320 слов с overlap 30.",
			expectedSources: [
				"AIAdvent/Mac/DocumentIndexSettingsStore.swift",
				"MCPServer/src/indexing_mcp_server/models.py",
			]
		),
		RAGControlQuestion(
			id: "q10",
			question: "В каком формате embeddings сохраняются в локальном SQLite-индексе?",
			expectation: "Нормализованные векторы сохраняются как little-endian Float32 BLOB; рядом хранятся dimension и vector_norm.",
			expectedSources: ["MCPServer/src/indexing_mcp_server/storage.py"]
		),
	]
}

struct RAGJudgeScore: Equatable, Sendable {
	let score: Int
	let reason: String
}

struct RAGComparisonResult: Identifiable, Equatable, Sendable {
	let question: RAGControlQuestion
	let withoutRAGAnswer: String
	let withRAGAnswer: String
	let retrieval: RAGSearchResponse
	let withoutRAGScore: RAGJudgeScore
	let withRAGScore: RAGJudgeScore
	let withoutRAGDuration: TimeInterval
	let withRAGDuration: TimeInterval
	let withoutRAGTokens: Int?
	let withRAGTokens: Int?

	var id: String { question.id }

	var matchedSources: [String] {
		let retrieved = Set(retrieval.hits.map(\.source))
		return question.expectedSources.filter(retrieved.contains)
	}
}

struct RAGEvaluationSummary: Equatable {
	let withoutRAGScore: Int
	let withRAGScore: Int
	let maximumScore: Int
	let sourceHits: Int
	let expectedSourceCount: Int
	let withoutRAGDuration: TimeInterval
	let withRAGDuration: TimeInterval

	init(results: [RAGComparisonResult]) {
		withoutRAGScore = results.reduce(0) { $0 + $1.withoutRAGScore.score }
		withRAGScore = results.reduce(0) { $0 + $1.withRAGScore.score }
		maximumScore = results.count * 2
		sourceHits = results.reduce(0) { $0 + $1.matchedSources.count }
		expectedSourceCount = results.reduce(0) { $0 + $1.question.expectedSources.count }
		withoutRAGDuration = results.reduce(0) { $0 + $1.withoutRAGDuration }
		withRAGDuration = results.reduce(0) { $0 + $1.withRAGDuration }
	}
}
