import Foundation

actor RAGRetrievalClient: RAGRetrievalServicing {
	private let endpoint: URL

	init(endpoint: URL = URL(string: "http://127.0.0.1:8003/mcp")!) {
		self.endpoint = endpoint
	}

	func search(
		question: String,
		strategy: RAGChunkStrategy,
		topK: Int
	) async throws -> RAGSearchResponse {
		let data = try JSONSerialization.data(
			withJSONObject: [
				"question": question,
				"strategy": strategy.rawValue,
				"top_k": min(max(topK, 1), 12),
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
