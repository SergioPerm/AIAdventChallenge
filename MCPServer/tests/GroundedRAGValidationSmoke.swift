import Foundation

@main
struct GroundedRAGValidationSmoke {
	static func main() throws {
		precondition(RAGMode.groundedRAG.usesRetrieval)
		precondition(RAGMode.groundedRAG.usesQueryRewrite)
		precondition(RAGMode.groundedRAG.usesEnhancedRetrieval)
		precondition(RAGMode.groundedRAG.requiresGroundedAnswer)

		let hit = RAGRetrievalHit(
			rank: 1,
			candidateRank: 2,
			score: 0.72,
			similarityScore: 0.61,
			lexicalScore: 0.8,
			metadataScore: 0.5,
			passedThreshold: true,
			filterReason: nil,
			chunkID: "chunk-routing-1",
			strategy: "fixed",
			source: "AIAdvent/App/MCPToolService.swift",
			fileName: "MCPToolService.swift",
			title: "MCPToolService",
			section: "MultiMCPToolService",
			chunkIndex: 0,
			startOffset: 0,
			endOffset: 80,
			wordCount: 12,
			text: "Qualified names map tools to their owning server. Routes preserve the native tool name."
		)
		let retrieval = response(hits: [hit])
		let validJSON = """
		{"answer":"The route preserves the native tool name [S1].","evidence":[{"citation":"S1","quote":"Routes preserve the native tool name."}]}
		"""
		let answer = try GroundedRAGValidator.validate(validJSON, against: retrieval)
		precondition(answer.citations.count == 1)
		precondition(answer.citations[0].source == hit.source)
		precondition(answer.citations[0].section == hit.section)
		precondition(answer.citations[0].chunkID == hit.chunkID)
		precondition(answer.renderedText.contains("Источники"))
		precondition(answer.renderedText.contains("Цитаты"))
		let responseWithRawNewline = """
		{"answer":"The route
		preserves the native tool name [S1].","evidence":[{"citation":"S1","quote":"Routes preserve the native tool name."}]}
		"""
		let repairedAnswer = try GroundedRAGValidator.validate(responseWithRawNewline, against: retrieval)
		precondition(repairedAnswer.citations.count == 1)
		precondition(GroundedRAGValidator.hasSufficientContext(retrieval, similarityThreshold: 0.40))
		precondition(!GroundedRAGValidator.hasSufficientContext(retrieval, similarityThreshold: 0.80))
		precondition(!GroundedRAGValidator.hasSufficientContext(response(hits: []), similarityThreshold: 0.40))

		do {
			_ = try GroundedRAGValidator.validate(
				"""
				{"answer":"Unsupported [S1].","evidence":[{"citation":"S1","quote":"Invented quote."}]}
				""",
				against: retrieval
			)
			preconditionFailure("An invented quote must be rejected")
		} catch GroundedRAGError.quoteNotFound("S1") {
			// Expected.
		}

		let refusal = GroundedRAGAnswer.refusal("weak context")
		precondition(refusal.isRefusal)
		precondition(refusal.citations.isEmpty)
		precondition(refusal.renderedText.contains("Не знаю"))
		print("Grounded RAG validation smoke passed")
	}

	private static func response(hits: [RAGRetrievalHit]) -> RAGSearchResponse {
		RAGSearchResponse(
			query: "routing",
			originalQuery: "How is routing configured?",
			retrievalQuery: "MCP routing configuration",
			retrievalMode: "enhanced",
			strategy: "fixed",
			candidateK: 12,
			topK: 4,
			similarityThreshold: 0.4,
			runID: "run-1",
			embeddingModel: "embeddinggemma",
			embeddingDimension: 768,
			candidateCount: hits.count,
			postThresholdCount: hits.count,
			filteredCount: 0,
			hits: hits,
			filteredOut: []
		)
	}
}
