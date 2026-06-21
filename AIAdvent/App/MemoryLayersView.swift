import SwiftUI

struct MemoryLayersView: View {
	@ObservedObject var viewModel: AIAdventRequestViewModel

	@State private var selectedLayer: MemoryLayer = .working
	@State private var selectedKind: MemoryEntryKind = .task
	@State private var keyText = ""
	@State private var valueText = ""
	@State private var systemInstructionsText = ""

	var body: some View {
		NavigationStack {
			List {
				layerToggles
				assistantInstructionsSection
				addEntrySection
				memorySection(title: "Short-term", layer: .shortTerm, entries: viewModel.shortTermMemory)
				memorySection(title: "Working", layer: .working, entries: viewModel.workingMemory)
				memorySection(title: "Long-term", layer: .longTerm, entries: viewModel.longTermMemory)
				eventsSection
				promptPreviewSection
			}
			.navigationTitle("Memory Layers")
			.onAppear {
				loadDraftInstructions()
			}
			.onChange(of: viewModel.assistantPromptSettings) { _ in
				loadDraftInstructions()
			}
		}
	}
}

private extension MemoryLayersView {
	var layerToggles: some View {
		Section("Included in prompt") {
			ForEach(MemoryLayer.allCases) { layer in
				Toggle(
					layer.title,
					isOn: Binding(
						get: { viewModel.memoryLayerSettings.includes(layer) },
						set: { viewModel.setMemoryLayer(layer, isIncluded: $0) }
					)
				)
			}
		}
	}

	var assistantInstructionsSection: some View {
		Section {
			VStack(alignment: .leading, spacing: 8) {
				Text("System instructions")
					.font(.caption.weight(.semibold))
					.foregroundStyle(.secondary)

				TextEditor(text: $systemInstructionsText)
					.font(.system(.caption, design: .monospaced))
					.frame(minHeight: 110)
			}

			HStack {
				Button("Save instructions") {
					viewModel.saveAssistantPromptSettings(systemInstructions: systemInstructionsText)
				}

				Spacer()

				Button("Reset defaults", role: .destructive) {
					viewModel.resetAssistantPromptSettings()
				}
			}
		} header: {
			Text("Assistant instructions")
		} footer: {
			Text("Stored separately from memory. Memory layer rules are handled internally by the prompt builder.")
		}
	}

	var addEntrySection: some View {
		Section("Save explicitly") {
			Picker("Layer", selection: $selectedLayer) {
				ForEach(MemoryLayer.allCases) { layer in
					Text(layer.title).tag(layer)
				}
			}

			Picker("Kind", selection: $selectedKind) {
				ForEach(MemoryEntryKind.allCases) { kind in
					Text(kind.title).tag(kind)
				}
			}

			TextField("Key", text: $keyText)
			TextField("Value", text: $valueText, axis: .vertical)
				.lineLimit(2...5)

			Button("Save to \(selectedLayer.title)") {
				viewModel.saveMemoryEntry(
					layer: selectedLayer,
					kind: selectedKind,
					key: keyText,
					value: valueText
				)
				keyText = ""
				valueText = ""
			}
			.disabled(
				keyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
				valueText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
			)
		}
	}

	func memorySection(title: String, layer: MemoryLayer, entries: [MemoryEntry]) -> some View {
		Section {
			if layer == .shortTerm, let summary = viewModel.shortTermSummary, !summary.isEmpty {
				VStack(alignment: .leading, spacing: 6) {
					Text("Summary")
						.font(.caption)
						.foregroundStyle(.secondary)
					Text(summary)
						.textSelection(.enabled)
				}
			}

			if entries.isEmpty {
				Text("No saved entries")
					.foregroundStyle(.secondary)
			} else {
				ForEach(entries) { entry in
					MemoryEntryRow(entry: entry) {
						viewModel.deleteMemoryEntry(entry)
					}
				}
			}

			Button(role: .destructive) {
				viewModel.resetMemoryLayer(layer)
			} label: {
				Text("Reset \(title)")
			}
			.disabled(entries.isEmpty && !(layer == .shortTerm && viewModel.shortTermSummary != nil))
		} header: {
			Text(title)
		} footer: {
			Text(footerText(for: layer))
		}
	}

	var eventsSection: some View {
		Section("Memory events") {
			if viewModel.memoryEvents.isEmpty {
				Text("No events yet")
					.foregroundStyle(.secondary)
			} else {
				ForEach(viewModel.memoryEvents) { event in
					VStack(alignment: .leading, spacing: 3) {
						Text("\(event.action.rawValue) · \(event.layer.title)")
							.font(.caption.weight(.semibold))
						Text([event.kind?.title, event.key].compactMap { $0 }.joined(separator: " · "))
							.font(.caption)
							.foregroundStyle(.secondary)
					}
				}
			}
		}
	}

	var promptPreviewSection: some View {
		Section("Prompt preview") {
			Text(viewModel.lastPromptPreview ?? "Send a message or toggle a layer to build a preview.")
				.font(.system(.caption, design: .monospaced))
				.textSelection(.enabled)
		}
	}

	func footerText(for layer: MemoryLayer) -> String {
		switch layer {
			case .shortTerm:
				return "Current branch notes plus recent dialog window and optional summary."
			case .working:
				return "Current task state scoped to the active branch."
			case .longTerm:
				return "Global profile, preferences, decisions, and durable knowledge."
		}
	}

	func loadDraftInstructions() {
		systemInstructionsText = viewModel.assistantPromptSettings.systemInstructions
	}
}

private struct MemoryEntryRow: View {
	let entry: MemoryEntry
	let onDelete: () -> Void

	var body: some View {
		VStack(alignment: .leading, spacing: 4) {
			HStack {
				Text(entry.key)
					.font(.body.weight(.semibold))
				Spacer()
				Text(entry.kind.title)
					.font(.caption)
					.foregroundStyle(.secondary)
			}

			Text(entry.value)
				.foregroundStyle(.primary)
				.textSelection(.enabled)

			Button(role: .destructive, action: onDelete) {
				Text("Delete")
			}
			.buttonStyle(.borderless)
			.font(.caption)
		}
		.padding(.vertical, 4)
	}
}
