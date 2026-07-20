import SwiftUI

struct DocumentIndexView: View {
	@StateObject private var viewModel = DocumentIndexViewModel()
	@Environment(\.dismiss) private var dismiss

	var body: some View {
		NavigationStack {
			ScrollView {
				VStack(alignment: .leading, spacing: 20) {
					configuration
					buildControls
					if let errorText = viewModel.errorText {
						Text(errorText)
							.font(.callout)
							.foregroundStyle(.red)
							.textSelection(.enabled)
					}
					if let result = viewModel.result {
						resultView(result)
					}
				}
				.padding(24)
			}
			.navigationTitle("Document Index")
			.toolbar {
				ToolbarItem(placement: .cancellationAction) {
					Button("Close") { dismiss() }
				}
				ToolbarItem {
					Button("Load Latest") { viewModel.loadLatest() }
						.disabled(viewModel.isBuilding)
				}
			}
		}
		.frame(
			minWidth: 760,
			idealWidth: 1_100,
			maxWidth: .infinity,
			minHeight: 620,
			idealHeight: 820,
			maxHeight: .infinity
		)
	}
}

private extension DocumentIndexView {
	var configuration: some View {
		GroupBox("Corpus and embeddings") {
			VStack(alignment: .leading, spacing: 12) {
				HStack {
					TextField("Choose a corpus folder", text: $viewModel.corpusPath)
						.textFieldStyle(.roundedBorder)
					Button("Choose…") { viewModel.chooseCorpusFolder() }
				}
				TextField("Ollama model", text: $viewModel.embeddingModel)
					.textFieldStyle(.roundedBorder)
				Text("Supported: Markdown, text, Swift, Python, TOML and text-based PDF. Ollama must be running on port 11434.")
					.font(.caption)
					.foregroundStyle(.secondary)
				Text("The folder, model and all chunking parameters are saved automatically.")
					.font(.caption)
					.foregroundStyle(.secondary)
			}
			.padding(8)
		}
	}

	var buildControls: some View {
		GroupBox("Chunking") {
			VStack(alignment: .leading, spacing: 12) {
				HStack(spacing: 24) {
					Stepper("Fixed size: \(viewModel.fixedSizeWords)", value: $viewModel.fixedSizeWords, in: 50...1_000, step: 10)
					Stepper("Overlap: \(viewModel.fixedOverlapWords)", value: $viewModel.fixedOverlapWords, in: 0...300, step: 5)
				}
				HStack(spacing: 24) {
					Stepper("Structural max: \(viewModel.structuralMaxWords)", value: $viewModel.structuralMaxWords, in: 50...1_500, step: 10)
					Stepper("Sub-split overlap: \(viewModel.structuralOverlapWords)", value: $viewModel.structuralOverlapWords, in: 0...300, step: 5)
				}
				HStack {
					Button("Build both indexes") { viewModel.buildIndex() }
						.buttonStyle(.borderedProminent)
						.disabled(!viewModel.canBuild)
					if viewModel.isBuilding {
						ProgressView("Loading, chunking, embedding and evaluating…")
							.controlSize(.small)
						Spacer()
						Button("Cancel", role: .destructive) { viewModel.cancelBuild() }
					}
					Spacer()
					Button("Reset defaults", role: .destructive) {
						viewModel.resetSettings()
					}
					.disabled(viewModel.isBuilding)
				}
			}
			.padding(8)
		}
	}

	@ViewBuilder
	func resultView(_ result: DocumentIndexBuildResult) -> some View {
		GroupBox("Latest completed index") {
			VStack(alignment: .leading, spacing: 12) {
				Text("\(result.documentCount) documents · \(result.totalWords) words · ~\(result.estimatedPages, specifier: "%.1f") pages")
				Text("\(result.embeddingModel) · \(result.embeddingDimension) dimensions · \(result.durationSeconds, specifier: "%.2f") s")
					.foregroundStyle(.secondary)

				Grid(alignment: .leading, horizontalSpacing: 20, verticalSpacing: 7) {
					GridRow {
						Text("Strategy").bold()
						Text("Chunks").bold()
						Text("Mean words").bold()
						Text("Recall@3").bold()
						Text("MRR").bold()
					}
					metricRow(result.fixed)
					metricRow(result.structural)
				}
				Text("The table compares the whole corpus. Recall@3 and MRR measure which strategy retrieves the expected source more accurately.")
					.font(.caption)
					.foregroundStyle(.secondary)

				Button("Show artifacts in Finder") { viewModel.revealArtifacts() }
			}
			.padding(8)
		}

		if !viewModel.sourceSummaries.isEmpty {
			GroupBox("Side-by-side chunking comparison") {
				VStack(alignment: .leading, spacing: 14) {
					Picker(
						"Compare one source file",
						selection: Binding(
							get: { viewModel.selectedComparisonSource },
							set: { viewModel.selectComparisonSource($0) }
						)
					) {
						ForEach(viewModel.sourceSummaries) { source in
							Text("\(source.source)  ·  \(source.fixedChunkCount) fixed / \(source.structuralChunkCount) structural")
								.tag(source.source)
						}
					}
					.pickerStyle(.menu)

					Text("Both columns show the same file. Compare where each chunk starts and ends, its size, and whether the section/declaration remains intact.")
						.font(.caption)
						.foregroundStyle(.secondary)

					if viewModel.isLoadingComparison {
						ProgressView("Loading chunks…")
							.controlSize(.small)
					} else {
						HStack(alignment: .top, spacing: 16) {
							strategyColumn(
								title: "Fixed-size",
								subtitle: "Equal windows with overlap",
								color: .blue,
								chunks: viewModel.fixedPreviews
							)
							Divider()
							strategyColumn(
								title: "Structure-aware",
								subtitle: "Headings and code declarations",
								color: .purple,
								chunks: viewModel.structuralPreviews
							)
						}
					}
				}
				.padding(8)
			}
		}
	}

	func metricRow(_ metrics: DocumentIndexStrategyMetrics) -> some View {
		GridRow {
			Text(metrics.strategy.capitalized)
			Text("\(metrics.chunkCount)")
			Text(metrics.meanWords, format: .number.precision(.fractionLength(1)))
			Text(metrics.recallAt3, format: .percent.precision(.fractionLength(1)))
			Text(metrics.mrr, format: .number.precision(.fractionLength(3)))
		}
	}

	func strategyColumn(
		title: String,
		subtitle: String,
		color: Color,
		chunks: [DocumentIndexChunkPreview]
	) -> some View {
		VStack(alignment: .leading, spacing: 10) {
			Text("\(title) · \(chunks.count) chunks")
				.font(.headline)
				.foregroundStyle(color)
			Text(subtitle)
				.font(.caption)
				.foregroundStyle(.secondary)

			ForEach(chunks) { chunk in
				chunkCard(chunk, color: color)
			}
		}
		.frame(maxWidth: .infinity, alignment: .topLeading)
	}

	func chunkCard(_ chunk: DocumentIndexChunkPreview, color: Color) -> some View {
		VStack(alignment: .leading, spacing: 6) {
			HStack {
				Text("Chunk #\(chunk.chunkIndex + 1)")
					.font(.caption.weight(.semibold))
				Spacer()
				Text("\(chunk.wordCount) words · \(chunk.charCount) chars")
					.font(.caption2.monospaced())
					.foregroundStyle(.secondary)
			}
			Text(chunk.section)
				.font(.caption.monospaced().weight(.medium))
			Text("range [\(chunk.startOffset), \(chunk.endOffset)) · \(chunk.chunkID)")
				.font(.caption2.monospaced())
				.foregroundStyle(.secondary)
			Text(chunk.text)
				.font(.caption.monospaced())
				.lineLimit(12)
				.textSelection(.enabled)
		}
		.padding(10)
		.background(color.opacity(0.08))
		.overlay {
			RoundedRectangle(cornerRadius: 8)
				.stroke(color.opacity(0.25), lineWidth: 1)
		}
		.clipShape(RoundedRectangle(cornerRadius: 8))
	}
}
