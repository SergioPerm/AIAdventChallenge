import AppKit
import Foundation

@MainActor
final class DocumentIndexViewModel: ObservableObject {
	@Published var corpusPath: String {
		didSet { settingsStore.saveCorpusPath(corpusPath) }
	}
	@Published var embeddingModel: String {
		didSet { settingsStore.saveEmbeddingModel(embeddingModel) }
	}
	@Published var fixedSizeWords: Int {
		didSet { settingsStore.saveFixedSizeWords(fixedSizeWords) }
	}
	@Published var fixedOverlapWords: Int {
		didSet { settingsStore.saveFixedOverlapWords(fixedOverlapWords) }
	}
	@Published var structuralMaxWords: Int {
		didSet { settingsStore.saveStructuralMaxWords(structuralMaxWords) }
	}
	@Published var structuralOverlapWords: Int {
		didSet { settingsStore.saveStructuralOverlapWords(structuralOverlapWords) }
	}
	@Published private(set) var isBuilding = false
	@Published private(set) var result: DocumentIndexBuildResult?
	@Published private(set) var previews: [DocumentIndexChunkPreview] = []
	@Published private(set) var sourceSummaries: [DocumentIndexSourceSummary] = []
	@Published private(set) var selectedComparisonSource = ""
	@Published private(set) var isLoadingComparison = false
	@Published private(set) var errorText: String?

	private let endpoint = URL(string: "http://127.0.0.1:8003/mcp")!
	private let settingsStore: DocumentIndexSettingsStore
	private var buildTask: Task<Void, Never>?
	private var comparisonTask: Task<Void, Never>?

	var fixedPreviews: [DocumentIndexChunkPreview] {
		previews.filter { $0.strategy == "fixed" }
	}

	var structuralPreviews: [DocumentIndexChunkPreview] {
		previews.filter { $0.strategy == "structural" }
	}

	init(settingsStore: DocumentIndexSettingsStore = DocumentIndexSettingsStore()) {
		self.settingsStore = settingsStore
		let settings = settingsStore.load()
		corpusPath = settings.corpusPath
		embeddingModel = settings.embeddingModel
		fixedSizeWords = settings.fixedSizeWords
		fixedOverlapWords = settings.fixedOverlapWords
		structuralMaxWords = settings.structuralMaxWords
		structuralOverlapWords = settings.structuralOverlapWords
	}

	var canBuild: Bool {
		!isBuilding
			&& !corpusPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
			&& fixedSizeWords > fixedOverlapWords
			&& structuralMaxWords > structuralOverlapWords
	}

	func chooseCorpusFolder() {
		let panel = NSOpenPanel()
		panel.title = "Choose document corpus"
		panel.prompt = "Choose"
		panel.canChooseDirectories = true
		panel.canChooseFiles = false
		panel.allowsMultipleSelection = false
		guard panel.runModal() == .OK, let url = panel.url else {
			return
		}
		do {
			try settingsStore.saveCorpusURL(url)
			corpusPath = url.standardizedFileURL.path
			errorText = nil
		} catch {
			corpusPath = url.standardizedFileURL.path
			errorText = "The path was saved, but macOS could not create a folder-access bookmark: \(error.localizedDescription)"
		}
	}

	func buildIndex() {
		guard canBuild else {
			return
		}
		isBuilding = true
		errorText = nil
		previews = []
		buildTask = Task { [weak self] in
			guard let self else { return }
			let scopedURL = self.settingsStore.resolveCorpusURL(matching: self.corpusPath)
			let isAccessingScopedResource = scopedURL?.startAccessingSecurityScopedResource() == true
			defer {
				if isAccessingScopedResource {
					scopedURL?.stopAccessingSecurityScopedResource()
				}
			}
			do {
				let arguments = try self.buildArgumentsJSON()
				let text = try await self.callTool(name: "build_index", argumentsJSON: arguments)
				try Task.checkCancellation()
				self.result = try JSONDecoder.documentIndexDecoder.decode(
					DocumentIndexBuildResult.self,
					from: Data(text.utf8)
				)
				try await self.loadComparison()
			} catch is CancellationError {
				self.errorText = "Index build was cancelled. A partial run was not activated."
			} catch {
				self.errorText = error.localizedDescription
			}
			self.isBuilding = false
			self.buildTask = nil
		}
	}

	func cancelBuild() {
		buildTask?.cancel()
	}

	func loadLatest() {
		guard !isBuilding else { return }
		buildTask = Task { [weak self] in
			guard let self else { return }
			do {
				let text = try await self.callTool(name: "get_index_summary", argumentsJSON: "{}")
				let envelope = try JSONDecoder.documentIndexDecoder.decode(
					DocumentIndexSummaryEnvelope.self,
					from: Data(text.utf8)
				)
				self.result = envelope.latest
				if envelope.latest != nil {
					try await self.loadComparison()
				}
			} catch {
				self.errorText = error.localizedDescription
			}
			self.buildTask = nil
		}
	}

	func revealArtifacts() {
		guard let result else { return }
		NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: result.databasePath)])
	}

	func selectComparisonSource(_ source: String) {
		guard source != selectedComparisonSource || previews.isEmpty else {
			return
		}
		selectedComparisonSource = source
		comparisonTask?.cancel()
		isLoadingComparison = true
		comparisonTask = Task { [weak self] in
			guard let self else { return }
			do {
				self.previews = try await self.loadPreviews(source: source)
			} catch is CancellationError {
				return
			} catch {
				self.errorText = error.localizedDescription
			}
			self.isLoadingComparison = false
			self.comparisonTask = nil
		}
	}

	func resetSettings() {
		settingsStore.reset()
		let settings = DocumentIndexSettings.defaults
		corpusPath = settings.corpusPath
		embeddingModel = settings.embeddingModel
		fixedSizeWords = settings.fixedSizeWords
		fixedOverlapWords = settings.fixedOverlapWords
		structuralMaxWords = settings.structuralMaxWords
		structuralOverlapWords = settings.structuralOverlapWords
		errorText = nil
	}

	private func loadComparison() async throws {
		let text = try await callTool(name: "list_index_sources", argumentsJSON: "{\"limit\":500}")
		let envelope = try JSONDecoder.documentIndexDecoder.decode(
			DocumentIndexSourceListEnvelope.self,
			from: Data(text.utf8)
		)
		sourceSummaries = envelope.sources
		let availableSources = Set(envelope.sources.map(\.source))
		if !availableSources.contains(selectedComparisonSource) {
			selectedComparisonSource = recommendedSource(from: envelope.sources)?.source ?? ""
		}
		previews = selectedComparisonSource.isEmpty
			? []
			: try await loadPreviews(source: selectedComparisonSource)
	}

	private func loadPreviews(source: String) async throws -> [DocumentIndexChunkPreview] {
		var allChunks: [DocumentIndexChunkPreview] = []
		for strategy in ["fixed", "structural"] {
			let arguments = try jsonString(
				["strategy": strategy, "limit": 100, "source": source]
			)
			let text = try await callTool(name: "inspect_chunks", argumentsJSON: arguments)
			let envelope = try JSONDecoder.documentIndexDecoder.decode(
				DocumentIndexChunkPreviewEnvelope.self,
				from: Data(text.utf8)
			)
			allChunks.append(contentsOf: envelope.chunks)
		}
		return allChunks
	}

	private func recommendedSource(
		from sources: [DocumentIndexSourceSummary]
	) -> DocumentIndexSourceSummary? {
		let manageable = sources.filter {
			$0.fixedChunkCount != $0.structuralChunkCount
				&& $0.fixedChunkCount <= 12
				&& $0.structuralChunkCount <= 12
		}
		return manageable.max {
			abs($0.fixedChunkCount - $0.structuralChunkCount)
				< abs($1.fixedChunkCount - $1.structuralChunkCount)
		} ?? sources.first
	}

	private func callTool(name: String, argumentsJSON: String) async throws -> String {
		let client = SwiftMCPClientService(endpoint: endpoint)
		do {
			let result = try await client.callTool(name: name, argumentsJSON: argumentsJSON)
			await client.disconnect()
			return result
		} catch {
			await client.disconnect()
			throw error
		}
	}

	private func buildArgumentsJSON() throws -> String {
		try jsonString(
			[
				"corpus_root": corpusPath,
				"embedding_model": embeddingModel,
				"fixed_size_words": fixedSizeWords,
				"fixed_overlap_words": fixedOverlapWords,
				"structural_max_words": structuralMaxWords,
				"structural_overlap_words": structuralOverlapWords,
			]
		)
	}

	private func jsonString(_ object: [String: Any]) throws -> String {
		let data = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
		guard let text = String(data: data, encoding: .utf8) else {
			throw CocoaError(.fileWriteInapplicableStringEncoding)
		}
		return text
	}
}
