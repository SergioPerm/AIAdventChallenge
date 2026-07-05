import Foundation

struct RAGSettings: Equatable {
	static let defaults = RAGSettings(mode: .withoutRAG, strategy: .fixed, topK: 4)

	let mode: RAGMode
	let strategy: RAGChunkStrategy
	let topK: Int
}

final class RAGSettingsStore {
	private enum Key {
		static let mode = "rag.mode"
		static let strategy = "rag.strategy"
		static let topK = "rag.topK"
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
		return RAGSettings(mode: mode, strategy: strategy, topK: topK)
	}

	func saveMode(_ value: RAGMode) {
		storage.set(value.rawValue, forKey: Key.mode)
	}

	func saveStrategy(_ value: RAGChunkStrategy) {
		storage.set(value.rawValue, forKey: Key.strategy)
	}

	func saveTopK(_ value: Int) {
		storage.set(min(max(value, 1), 12), forKey: Key.topK)
	}
}
