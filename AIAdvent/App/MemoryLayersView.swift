import SwiftUI

struct MemoryLayersView: View {
	@ObservedObject var viewModel: AIAdventRequestViewModel

	@State private var selectedLayer: MemoryLayer = .working
	@State private var selectedKind: MemoryEntryKind = .task
	@State private var keyText = ""
	@State private var valueText = ""
	@State private var systemInstructionsText = ""
	@State private var profileNameText = ""
	@State private var profilePersonaText = ""
	@State private var profileStyleText = ""
	@State private var profileFormatText = ""
	@State private var profileRulesText = ""
	@State private var profileStackText = ""
	@State private var profileInterestsText = ""
	@State private var taskRequestText = ""
	@State private var taskCurrentStepText = ""
	@State private var taskExpectedActionText = ""
	@State private var taskNotesText = ""
	@State private var invariantTitleText = ""
	@State private var selectedInvariantCategory: InvariantCategory = .technicalDecision
	@State private var invariantRuleText = ""
	@State private var invariantRationaleText = ""
	@State private var invariantIsActive = true

	var body: some View {
		NavigationStack {
			List {
				layerToggles
				profilesSection
				taskStateSection
				invariantsSection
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
				loadDraftProfile()
				loadDraftTaskState()
			}
			.onChange(of: viewModel.assistantPromptSettings) { _ in
				loadDraftInstructions()
			}
			.onChange(of: viewModel.activeProfile) { _ in
				loadDraftProfile()
			}
			.onChange(of: viewModel.taskState) { _ in
				loadDraftTaskState()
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

	var profilesSection: some View {
		Section {
			Picker(
				"Active profile",
				selection: Binding(
					get: { viewModel.activeProfile?.id ?? "" },
					set: { viewModel.selectProfile($0) }
				)
			) {
				ForEach(viewModel.profiles) { profile in
					Text(profile.name).tag(profile.id)
				}
			}
			.disabled(viewModel.profiles.isEmpty)

			profileField("Name", text: $profileNameText, lineLimit: 1...1)
			profileField("Persona", text: $profilePersonaText)
			profileField("Style", text: $profileStyleText)
			profileField("Format", text: $profileFormatText)
			profileField("Rules", text: $profileRulesText)
			profileField("Tech stack", text: $profileStackText)
			profileField("Interests", text: $profileInterestsText)

			HStack {
				Button("Save profile") {
					saveDraftProfile()
				}
				.disabled(viewModel.activeProfile == nil || profileNameText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

				Spacer()

				Button("New") {
					viewModel.createProfile()
				}

				Button("Delete", role: .destructive) {
					viewModel.deleteActiveProfile()
				}
				.disabled(viewModel.profiles.count <= 1)
			}
		} header: {
			Text("Profiles")
		} footer: {
			Text("The active profile is injected into every request independently from memory layer toggles.")
		}
	}

	var taskStateSection: some View {
		Section {
			TextField("Task request", text: $taskRequestText, axis: .vertical)
				.lineLimit(2...5)

			if let taskState = viewModel.taskState {
				LabeledContent("Status", value: taskState.isPaused ? "Paused" : taskState.isCompleted ? "Completed" : "Active")
				LabeledContent("Stage", value: taskState.stage.title)
				LabeledContent("Allowed next", value: allowedTransitionsText(for: taskState))

				TextField("Current step", text: $taskCurrentStepText, axis: .vertical)
					.lineLimit(1...3)
				TextField("Expected action", text: $taskExpectedActionText, axis: .vertical)
					.lineLimit(2...4)
				TextField("Notes", text: $taskNotesText, axis: .vertical)
					.lineLimit(2...5)

				HStack {
					Button("Save state") {
						viewModel.saveTaskState(
							currentStep: taskCurrentStepText,
							expectedAction: taskExpectedActionText,
							notes: taskNotesText
						)
					}

					Spacer()

					Button("Next stage") {
						viewModel.advanceTaskStage()
					}
					.disabled(taskState.isPaused || taskState.isCompleted || taskState.stage.defaultNextStage == nil)

					if taskState.stage == .validation {
						Button("Rework") {
							viewModel.reworkTask()
						}
						.disabled(taskState.isPaused || taskState.isCompleted)
					}

					Button("Pause") {
						viewModel.pauseTask()
					}
					.disabled(taskState.isPaused || taskState.isCompleted)

					Button("Resume") {
						viewModel.resumeTask()
					}
					.disabled(!taskState.isPaused || taskState.isCompleted)

					Button("Done") {
						viewModel.completeTask()
					}
					.disabled(taskState.isPaused || taskState.isCompleted || !taskState.stage.canTransition(to: .done))
				}
			}

			Button(viewModel.taskState == nil ? "Start task" : "Start new task") {
				viewModel.startTask(taskRequestText)
			}
			.disabled(taskRequestText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
		} header: {
			Text("Task State")
		} footer: {
			Text("Task lifecycle is controlled by explicit transitions. The assistant cannot skip required stages.")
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

	var invariantsSection: some View {
		Section {
			Picker("Category", selection: $selectedInvariantCategory) {
				ForEach(InvariantCategory.allCases) { category in
					Text(category.title).tag(category)
				}
			}

			TextField("Title", text: $invariantTitleText)
			TextField("Rule", text: $invariantRuleText, axis: .vertical)
				.lineLimit(2...5)
			TextField("Rationale", text: $invariantRationaleText, axis: .vertical)
				.lineLimit(2...4)
			Toggle("Active", isOn: $invariantIsActive)

			Button("Save invariant") {
				viewModel.saveInvariant(
					title: invariantTitleText,
					category: selectedInvariantCategory,
					rule: invariantRuleText,
					rationale: invariantRationaleText,
					isActive: invariantIsActive
				)
				invariantTitleText = ""
				invariantRuleText = ""
				invariantRationaleText = ""
				invariantIsActive = true
			}
			.disabled(
				invariantTitleText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
				invariantRuleText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
			)

			if viewModel.invariants.isEmpty {
				Text("No invariants yet")
					.foregroundStyle(.secondary)
			} else {
				ForEach(viewModel.invariants) { invariant in
					InvariantRow(
						invariant: invariant,
						onToggle: { isActive in
							viewModel.setInvariant(invariant, isActive: isActive)
						},
						onDelete: {
							viewModel.deleteInvariant(invariant)
						}
					)
				}
			}
		} header: {
			Text("Invariants")
		} footer: {
			Text("Active invariants are mandatory and are injected into every prompt. They are stronger than memory and profile preferences.")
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

	func loadDraftProfile() {
		guard let activeProfile = viewModel.activeProfile else {
			profileNameText = ""
			profilePersonaText = ""
			profileStyleText = ""
			profileFormatText = ""
			profileRulesText = ""
			profileStackText = ""
			profileInterestsText = ""
			return
		}

		profileNameText = activeProfile.name
		profilePersonaText = activeProfile.persona
		profileStyleText = activeProfile.responseStyle
		profileFormatText = activeProfile.responseFormat
		profileRulesText = activeProfile.rules
		profileStackText = activeProfile.techStack
		profileInterestsText = activeProfile.interests
	}

	func loadDraftTaskState() {
		guard let taskState = viewModel.taskState else {
			taskCurrentStepText = TaskStage.planning.defaultCurrentStep
			taskExpectedActionText = TaskStage.planning.defaultExpectedAction
			taskNotesText = ""
			return
		}

		taskRequestText = taskState.userRequest
		taskCurrentStepText = taskState.currentStep
		taskExpectedActionText = taskState.expectedAction
		taskNotesText = taskState.notes
	}

	func allowedTransitionsText(for taskState: TaskState) -> String {
		let stages = taskState.stage.allowedNextStages
		return stages.isEmpty ? "none" : stages.map(\.title).joined(separator: ", ")
	}

	func saveDraftProfile() {
		guard let activeProfile = viewModel.activeProfile else {
			return
		}

		let updatedProfile = UserProfile(
			id: activeProfile.id,
			name: profileNameText,
			persona: profilePersonaText,
			responseStyle: profileStyleText,
			responseFormat: profileFormatText,
			rules: profileRulesText,
			techStack: profileStackText,
			interests: profileInterestsText,
			createdAt: activeProfile.createdAt
		)
		viewModel.saveProfile(updatedProfile)
	}

	func profileField(
		_ title: String,
		text: Binding<String>,
		lineLimit: ClosedRange<Int> = 2...4
	) -> some View {
		VStack(alignment: .leading, spacing: 6) {
			Text(title)
				.font(.caption.weight(.semibold))
				.foregroundStyle(.secondary)
			TextField(title, text: text, axis: .vertical)
				.lineLimit(lineLimit)
		}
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

private struct InvariantRow: View {
	let invariant: Invariant
	let onToggle: (Bool) -> Void
	let onDelete: () -> Void

	var body: some View {
		VStack(alignment: .leading, spacing: 6) {
			HStack(alignment: .top) {
				VStack(alignment: .leading, spacing: 3) {
					Text(invariant.title)
						.font(.body.weight(.semibold))
					Text(invariant.category.title)
						.font(.caption)
						.foregroundStyle(.secondary)
				}

				Spacer()

				Toggle(
					"Active",
					isOn: Binding(
						get: { invariant.isActive },
						set: onToggle
					)
				)
				.labelsHidden()
			}

			Text(invariant.rule)
				.textSelection(.enabled)

			if !invariant.rationale.isEmpty {
				Text(invariant.rationale)
					.font(.caption)
					.foregroundStyle(.secondary)
					.textSelection(.enabled)
			}

			Button(role: .destructive, action: onDelete) {
				Text("Delete")
			}
			.buttonStyle(.borderless)
			.font(.caption)
		}
		.padding(.vertical, 4)
	}
}
