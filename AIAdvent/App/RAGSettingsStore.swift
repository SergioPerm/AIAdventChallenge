import Foundation

struct RAGSettings: Equatable {
	static let defaults = RAGSettings(
		mode: .withoutRAG,
		strategy: .fixed,
		candidateK: 12,
		topK: 4,
		similarityThreshold: 0.40
	)

	let mode: RAGMode
	let strategy: RAGChunkStrategy
	let candidateK: Int
	let topK: Int
	let similarityThreshold: Double
}

final class RAGSettingsStore {
	private enum Key {
		static let mode = "rag.mode"
		static let strategy = "rag.strategy"
		static let candidateK = "rag.candidateK"
		static let topK = "rag.topK"
		static let similarityThreshold = "rag.similarityThreshold"
	}

	private let storage: UserDefaults

	init(storage: UserDefaults = .standard) {
		self.storage = storage
	}

	func load() -> RAGSettings {
		let defaults = RAGSettings.defaults
		let mode = storage.string(forKey: Key.mode).flatMap(RAGMode.init(rawValue:)) ?? defaults.mode
		let strategy = storage.string(forKey: Key.strategy).flatMap(RAGChunkStrategy.init(rawValue:))
			?? defaults.strategy
		let topK = storage.object(forKey: Key.topK) == nil
			? defaults.topK
			: min(max(storage.integer(forKey: Key.topK), 1), 12)
		let candidateK = storage.object(forKey: Key.candidateK) == nil
			? defaults.candidateK
			: min(max(storage.integer(forKey: Key.candidateK), topK), 50)
		let threshold = storage.object(forKey: Key.similarityThreshold) == nil
			? defaults.similarityThreshold
			: min(max(storage.double(forKey: Key.similarityThreshold), -1), 1)
		return RAGSettings(
			mode: mode,
			strategy: strategy,
			candidateK: candidateK,
			topK: topK,
			similarityThreshold: threshold
		)
	}

	func saveMode(_ value: RAGMode) {
		storage.set(value.rawValue, forKey: Key.mode)
	}

	func saveStrategy(_ value: RAGChunkStrategy) {
		storage.set(value.rawValue, forKey: Key.strategy)
	}

	func saveCandidateK(_ value: Int) {
		storage.set(min(max(value, 1), 50), forKey: Key.candidateK)
	}

	func saveTopK(_ value: Int) {
		storage.set(min(max(value, 1), 12), forKey: Key.topK)
	}

	func saveSimilarityThreshold(_ value: Double) {
		storage.set(min(max(value, -1), 1), forKey: Key.similarityThreshold)
	}
}
