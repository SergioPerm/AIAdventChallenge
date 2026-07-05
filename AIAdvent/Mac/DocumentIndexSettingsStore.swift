import Foundation

struct DocumentIndexSettings: Equatable {
	static let defaults = DocumentIndexSettings(
		corpusPath: "",
		embeddingModel: "embeddinggemma",
		fixedSizeWords: 220,
		fixedOverlapWords: 40,
		structuralMaxWords: 320,
		structuralOverlapWords: 30
	)

	let corpusPath: String
	let embeddingModel: String
	let fixedSizeWords: Int
	let fixedOverlapWords: Int
	let structuralMaxWords: Int
	let structuralOverlapWords: Int
}

final class DocumentIndexSettingsStore {
	private enum Key {
		static let corpusPath = "documentIndex.corpusPath"
		static let corpusBookmark = "documentIndex.corpusBookmark"
		static let corpusBookmarkUsesSecurityScope = "documentIndex.corpusBookmarkUsesSecurityScope"
		static let embeddingModel = "documentIndex.embeddingModel"
		static let fixedSizeWords = "documentIndex.fixedSizeWords"
		static let fixedOverlapWords = "documentIndex.fixedOverlapWords"
		static let structuralMaxWords = "documentIndex.structuralMaxWords"
		static let structuralOverlapWords = "documentIndex.structuralOverlapWords"

		static let all = [
			corpusPath,
			corpusBookmark,
			corpusBookmarkUsesSecurityScope,
			embeddingModel,
			fixedSizeWords,
			fixedOverlapWords,
			structuralMaxWords,
			structuralOverlapWords,
		]
	}

	private let storage: UserDefaults

	init(storage: UserDefaults = .standard) {
		self.storage = storage
	}

	func load() -> DocumentIndexSettings {
		let defaults = DocumentIndexSettings.defaults
		let storedModel = storage.string(forKey: Key.embeddingModel)?
			.trimmingCharacters(in: .whitespacesAndNewlines)
		let restoredURL = resolveCorpusURL()

		return DocumentIndexSettings(
			corpusPath: restoredURL?.path
				?? storage.string(forKey: Key.corpusPath)
				?? defaults.corpusPath,
			embeddingModel: storedModel?.isEmpty == false
				? storedModel!
				: defaults.embeddingModel,
			fixedSizeWords: integer(forKey: Key.fixedSizeWords, default: defaults.fixedSizeWords),
			fixedOverlapWords: integer(forKey: Key.fixedOverlapWords, default: defaults.fixedOverlapWords),
			structuralMaxWords: integer(
				forKey: Key.structuralMaxWords,
				default: defaults.structuralMaxWords
			),
			structuralOverlapWords: integer(
				forKey: Key.structuralOverlapWords,
				default: defaults.structuralOverlapWords
			)
		)
	}

	func saveCorpusPath(_ path: String) {
		let normalizedPath = path.trimmingCharacters(in: .whitespacesAndNewlines)
		let previousPath = storage.string(forKey: Key.corpusPath) ?? ""
		storage.set(normalizedPath, forKey: Key.corpusPath)
		if previousPath != normalizedPath {
			storage.removeObject(forKey: Key.corpusBookmark)
			storage.removeObject(forKey: Key.corpusBookmarkUsesSecurityScope)
		}
	}

	func saveCorpusURL(_ url: URL) throws {
		let standardizedURL = url.standardizedFileURL
		storage.set(standardizedURL.path, forKey: Key.corpusPath)

		let bookmark: Data
		let usesSecurityScope: Bool
		do {
			bookmark = try standardizedURL.bookmarkData(
				options: [.withSecurityScope],
				includingResourceValuesForKeys: nil,
				relativeTo: nil
			)
			usesSecurityScope = true
		} catch {
			bookmark = try standardizedURL.bookmarkData(
				options: [.minimalBookmark],
				includingResourceValuesForKeys: nil,
				relativeTo: nil
			)
			usesSecurityScope = false
		}

		storage.set(bookmark, forKey: Key.corpusBookmark)
		storage.set(usesSecurityScope, forKey: Key.corpusBookmarkUsesSecurityScope)
	}

	func resolveCorpusURL(matching path: String? = nil) -> URL? {
		guard let data = storage.data(forKey: Key.corpusBookmark) else {
			return nil
		}

		var isStale = false
		let usesSecurityScope = storage.bool(forKey: Key.corpusBookmarkUsesSecurityScope)
		let options: URL.BookmarkResolutionOptions = usesSecurityScope
			? [.withSecurityScope]
			: []

		guard let url = try? URL(
			resolvingBookmarkData: data,
			options: options,
			relativeTo: nil,
			bookmarkDataIsStale: &isStale
		) else {
			return nil
		}

		if let path,
			url.standardizedFileURL.path
				!= URL(fileURLWithPath: path).standardizedFileURL.path
		{
			return nil
		}

		if isStale {
			try? saveCorpusURL(url)
		}
		return url
	}

	func saveEmbeddingModel(_ value: String) {
		storage.set(value, forKey: Key.embeddingModel)
	}

	func saveFixedSizeWords(_ value: Int) {
		storage.set(value, forKey: Key.fixedSizeWords)
	}

	func saveFixedOverlapWords(_ value: Int) {
		storage.set(value, forKey: Key.fixedOverlapWords)
	}

	func saveStructuralMaxWords(_ value: Int) {
		storage.set(value, forKey: Key.structuralMaxWords)
	}

	func saveStructuralOverlapWords(_ value: Int) {
		storage.set(value, forKey: Key.structuralOverlapWords)
	}

	func reset() {
		Key.all.forEach(storage.removeObject(forKey:))
	}

	private func integer(forKey key: String, default defaultValue: Int) -> Int {
		guard storage.object(forKey: key) != nil else {
			return defaultValue
		}
		return storage.integer(forKey: key)
	}
}

