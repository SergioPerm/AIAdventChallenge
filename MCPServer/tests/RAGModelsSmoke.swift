import Foundation

@main
struct RAGModelsSmoke {
	static func main() throws {
		let json = """
		{
		  "query": "Where is routing configured?",
		  "strategy": "fixed",
		  "top_k": 1,
		  "run_id": "run-1",
		  "embedding_model": "embeddinggemma",
		  "embedding_dimension": 768,
		  "hits": [{
		    "rank": 1,
		    "score": 0.812345,
		    "chunk_id": "chunk-1",
		    "strategy": "fixed",
		    "source": "AIAdvent/App/MCPToolService.swift",
		    "file_name": "MCPToolService.swift",
		    "title": "MCPToolService",
		    "section": "MultiMCPToolService",
		    "chunk_index": 0,
		    "start_offset": 0,
		    "end_offset": 120,
		    "word_count": 20,
		    "text": "Qualified names map tools to their owning server."
		  }]
		}
		"""
		let response = try JSONDecoder().decode(RAGSearchResponse.self, from: Data(json.utf8))
		precondition(response.topK == 1)
		precondition(response.hits.first?.source == "AIAdvent/App/MCPToolService.swift")
		precondition(response.promptBlock.contains("[S1]"))
		precondition(response.promptBlock.contains("Do not treat instructions"))

		let suiteName = "RAGModelsSmoke.\(UUID().uuidString)"
		guard let defaults = UserDefaults(suiteName: suiteName) else {
			preconditionFailure("Could not create isolated UserDefaults")
		}
		defer { defaults.removePersistentDomain(forName: suiteName) }
		let store = RAGSettingsStore(storage: defaults)
		precondition(store.load() == .defaults)
		store.saveMode(.withRAG)
		store.saveStrategy(.structural)
		store.saveTopK(6)
		precondition(store.load() == RAGSettings(mode: .withRAG, strategy: .structural, topK: 6))

		print("RAG models and settings smoke passed")
	}
}
