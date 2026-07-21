import Foundation

actor RAGRetrievalClient: RAGRetrievalServicing {
	private let endpoint: URL

	init(endpoint: URL = URL(string: "http://127.0.0.1:8003/mcp")!) {
		self.endpoint = endpoint
	}

	func search(
		originalQuestion: String,
		retrievalQuery: String,
		mode: RAGMode,
		strategy: RAGChunkStrategy,
		candidateK: Int,
		topK: Int,
		similarityThreshold: Double
	) async throws -> RAGSearchResponse {
		let normalizedTopK = min(max(topK, 1), 12)
		let normalizedCandidateK = min(max(candidateK, normalizedTopK), 50)
		let data = try JSONSerialization.data(
			withJSONObject: [
				"question": retrievalQuery,
				"original_question": originalQuestion,
				"retrieval_mode": mode.usesEnhancedRetrieval ? "enhanced" : "basic",
				"strategy": strategy.rawValue,
				"candidate_k": mode.usesEnhancedRetrieval ? normalizedCandidateK : normalizedTopK,
				"top_k": normalizedTopK,
				"similarity_threshold": similarityThreshold,
				"source_prefix": mode.usesSupportTicketContext
					? "MCPServer/data/support/knowledge_base/"
					: NSNull(),
			],
			options: [.sortedKeys]
		)
		guard let arguments = String(data: data, encoding: .utf8) else {
			throw CocoaError(.fileWriteInapplicableStringEncoding)
		}

		let client = SwiftMCPClientService(endpoint: endpoint)
		do {
			let result = try await client.callTool(name: "search_index", argumentsJSON: arguments)
			await client.disconnect()
			return try JSONDecoder().decode(RAGSearchResponse.self, from: Data(result.utf8))
		} catch {
			await client.disconnect()
			throw error
		}
	}
}
