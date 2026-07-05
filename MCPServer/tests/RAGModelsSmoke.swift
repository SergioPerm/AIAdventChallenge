import Foundation

@main
struct RAGModelsSmoke {
	static func main() throws {
		let json = """
		{
		  "query": "Where is routing configured?",
		  "original_query": "Where is routing configured?",
		  "retrieval_query": "MCP routing configuration",
		  "retrieval_mode": "enhanced",
		  "strategy": "fixed",
		  "candidate_k": 12,
		  "top_k": 1,
		  "similarity_threshold": 0.4,
		  "run_id": "run-1",
		  "embedding_model": "embeddinggemma",
		  "embedding_dimension": 768,
		  "candidate_count": 12,
		  "post_threshold_count": 5,
		  "filtered_count": 11,
		  "hits": [{
		    "rank": 1,
		    "candidate_rank": 2,
		    "score": 0.712345,
		    "similarity_score": 0.612345,
		    "lexical_score": 0.8,
		    "metadata_score": 0.5,
		    "passed_threshold": true,
		    "filter_reason": null,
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
		  }],
		  "filtered_out": []
		}
		"""
		let response = try JSONDecoder().decode(RAGSearchResponse.self, from: Data(json.utf8))
		precondition(response.topK == 1)
		precondition(response.candidateK == 12)
		precondition(response.retrievalQuery == "MCP routing configuration")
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
		store.saveCandidateK(16)
		store.saveTopK(6)
		store.saveSimilarityThreshold(0.42)
		precondition(
			store.load() == RAGSettings(
				mode: .withRAG,
				strategy: .structural,
				candidateK: 16,
				topK: 6,
				similarityThreshold: 0.42
			)
		)

		print("RAG models and settings smoke passed")
	}
}
