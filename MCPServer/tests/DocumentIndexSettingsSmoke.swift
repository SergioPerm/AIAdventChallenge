import Foundation

@main
struct DocumentIndexSettingsSmoke {
	static func main() throws {
		let suiteName = "DocumentIndexSettingsSmoke.\(UUID().uuidString)"
		guard let storage = UserDefaults(suiteName: suiteName) else {
			throw SmokeError.cannotCreateDefaults
		}
		defer { storage.removePersistentDomain(forName: suiteName) }

		let firstStore = DocumentIndexSettingsStore(storage: storage)
		firstStore.saveCorpusPath("/tmp/corpus")
		firstStore.saveEmbeddingModel("custom-embedding-model")
		firstStore.saveFixedSizeWords(360)
		firstStore.saveFixedOverlapWords(55)
		firstStore.saveStructuralMaxWords(480)
		firstStore.saveStructuralOverlapWords(65)

		let restored = DocumentIndexSettingsStore(storage: storage).load()
		guard restored
			== DocumentIndexSettings(
				corpusPath: "/tmp/corpus",
				embeddingModel: "custom-embedding-model",
				fixedSizeWords: 360,
				fixedOverlapWords: 55,
				structuralMaxWords: 480,
				structuralOverlapWords: 65
			)
		else {
			throw SmokeError.settingsWereNotRestored
		}

		firstStore.reset()
		guard DocumentIndexSettingsStore(storage: storage).load() == .defaults else {
			throw SmokeError.resetDidNotRestoreDefaults
		}

		print("Document index settings persistence smoke test passed")
	}
}

private enum SmokeError: Error {
	case cannotCreateDefaults
	case settingsWereNotRestored
	case resetDidNotRestoreDefaults
}

