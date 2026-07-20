import Foundation

struct DocumentIndexStrategyMetrics: Codable, Equatable {
	let strategy: String
	let chunkCount: Int
	let minWords: Int
	let meanWords: Double
	let medianWords: Double
	let p95Words: Double
	let maxWords: Int
	let textWordsWithOverlap: Int
	let uniqueSections: Int
	let recallAt3: Double
	let mrr: Double
	let top1Accuracy: Double

	private enum CodingKeys: String, CodingKey {
		case strategy
		case chunkCount = "chunk_count"
		case minWords = "min_words"
		case meanWords = "mean_words"
		case medianWords = "median_words"
		case p95Words = "p95_words"
		case maxWords = "max_words"
		case textWordsWithOverlap = "text_words_with_overlap"
		case uniqueSections = "unique_sections"
		case recallAt3 = "recall_at_3"
		case mrr
		case top1Accuracy = "top1_accuracy"
	}
}

struct DocumentIndexBuildResult: Codable, Equatable {
	let runID: String
	let status: String
	let corpusRoot: String
	let documentCount: Int
	let skippedCount: Int
	let totalWords: Int
	let estimatedPages: Double
	let embeddingModel: String
	let embeddingDimension: Int
	let fixed: DocumentIndexStrategyMetrics
	let structural: DocumentIndexStrategyMetrics
	let durationSeconds: Double
	let embeddingSeconds: Double
	let databasePath: String
	let reportPath: String
	let manifestPath: String
	let previewPath: String

	private enum CodingKeys: String, CodingKey {
		case runID = "run_id"
		case status
		case corpusRoot = "corpus_root"
		case documentCount = "document_count"
		case skippedCount = "skipped_count"
		case totalWords = "total_words"
		case estimatedPages = "estimated_pages"
		case embeddingModel = "embedding_model"
		case embeddingDimension = "embedding_dimension"
		case fixed, structural
		case durationSeconds = "duration_seconds"
		case embeddingSeconds = "embedding_seconds"
		case databasePath = "database_path"
		case reportPath = "report_path"
		case manifestPath = "manifest_path"
		case previewPath = "preview_path"
	}
}

struct DocumentIndexSummaryEnvelope: Codable {
	let available: Bool
	let message: String
	let latest: DocumentIndexBuildResult?
}

struct DocumentIndexChunkPreview: Codable, Identifiable, Equatable {
	let chunkID: String
	let strategy: String
	let source: String
	let fileName: String
	let title: String
	let section: String
	let chunkIndex: Int
	let startOffset: Int
	let endOffset: Int
	let wordCount: Int
	let charCount: Int
	let text: String

	var id: String { chunkID }

	private enum CodingKeys: String, CodingKey {
		case chunkID = "chunk_id"
		case strategy, source
		case fileName = "file_name"
		case title, section
		case chunkIndex = "chunk_index"
		case startOffset = "start_offset"
		case endOffset = "end_offset"
		case wordCount = "word_count"
		case charCount = "char_count"
		case text
	}
}

struct DocumentIndexChunkPreviewEnvelope: Codable {
	let strategy: String
	let chunks: [DocumentIndexChunkPreview]
}

struct DocumentIndexSourceSummary: Codable, Identifiable, Equatable {
	let source: String
	let title: String
	let fixedChunkCount: Int
	let structuralChunkCount: Int

	var id: String { source }

	private enum CodingKeys: String, CodingKey {
		case source, title
		case fixedChunkCount = "fixed_chunk_count"
		case structuralChunkCount = "structural_chunk_count"
	}
}

struct DocumentIndexSourceListEnvelope: Codable {
	let sources: [DocumentIndexSourceSummary]
}

extension JSONDecoder {
	static var documentIndexDecoder: JSONDecoder {
		JSONDecoder()
	}
}
