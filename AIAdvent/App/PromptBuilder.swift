import Foundation

struct PromptBuildResult {
	let messages: [OpenAIChatMessage]
	let preview: String
}

struct PromptBuilder {
	private static let previewCharacterLimit = 8_000

	static let memoryUsageRules = """
	[Memory usage rules]
	Memory is split into explicit layers:
	- Short-term memory contains the current dialog state.
	- Working memory contains data for the current task.
	- Long-term memory contains profile, preferences, decisions, and durable knowledge.
	Use only the memory records provided in the prompt. Do not invent missing memory.
	"""

	let lastMessagesCount: Int

	func build(
		assistantPromptSettings: AssistantPromptSettings,
		activeProfile: UserProfile?,
		taskState: TaskState?,
		activeInvariants: [Invariant],
		settings: MemoryLayerSettings,
		longTermMemory: [MemoryEntry],
		workingMemory: [MemoryEntry],
		shortTermNotes: [MemoryEntry],
		shortTermSummary: String?,
		messages: [ChatMessage],
		additionalUserMessage: String? = nil,
		ragContext: RAGSearchResponse? = nil
	) -> PromptBuildResult {
		let systemText = makeSystemText(
			assistantPromptSettings: assistantPromptSettings,
			activeProfile: activeProfile,
			taskState: taskState,
			activeInvariants: activeInvariants,
			settings: settings,
			longTermMemory: longTermMemory,
			workingMemory: workingMemory,
			shortTermNotes: shortTermNotes,
			shortTermSummary: shortTermSummary,
			ragContext: ragContext
		)
		let recentMessages: [OpenAIChatMessage]
		if ragContext != nil {
			recentMessages = messages.suffix(1).map(OpenAIChatMessage.init(message:))
		} else {
			recentMessages = settings.includeShortTermMemory
				? messages.suffix(lastMessagesCount).map(OpenAIChatMessage.init(message:))
				: messages.suffix(1).map(OpenAIChatMessage.init(message:))
		}
		let additionalMessages = additionalUserMessage.map {
			[OpenAIChatMessage(role: "user", content: $0)]
		} ?? []
		let requestMessages = [
			OpenAIChatMessage(role: "system", content: systemText),
		] + recentMessages + additionalMessages

		return PromptBuildResult(
			messages: requestMessages,
			preview: makePreview(
				systemText: systemText,
				recentMessages: Array(recentMessages) + additionalMessages
			)
		)
	}

	private func makeSystemText(
		assistantPromptSettings: AssistantPromptSettings,
		activeProfile: UserProfile?,
		taskState: TaskState?,
		activeInvariants: [Invariant],
		settings: MemoryLayerSettings,
		longTermMemory: [MemoryEntry],
		workingMemory: [MemoryEntry],
		shortTermNotes: [MemoryEntry],
		shortTermSummary: String?,
		ragContext: RAGSearchResponse?
	) -> String {
		var sections = [
			assistantPromptSettings.systemInstructions,
			activeProfile?.promptText ?? "",
			taskState?.promptText ?? "",
			makeInvariantBlock(activeInvariants),
			Self.memoryUsageRules,
		]

		if settings.includeLongTermMemory {
			sections.append(makeMemoryBlock(title: "Long-term memory", entries: longTermMemory))
		}

		if settings.includeWorkingMemory {
			sections.append(makeMemoryBlock(title: "Working memory", entries: workingMemory))
		}

		if settings.includeShortTermMemory {
			if let shortTermSummary, !shortTermSummary.isEmpty {
				sections.append(
					"""
					[Short-term summary]
					\(shortTermSummary)
					"""
				)
			}

			sections.append(makeMemoryBlock(title: "Short-term notes", entries: shortTermNotes))
		}

		if let ragContext {
			sections.append(ragContext.promptBlock)
		}

		return sections
			.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
			.joined(separator: "\n\n")
	}

	private func makeMemoryBlock(title: String, entries: [MemoryEntry]) -> String {
		guard !entries.isEmpty else {
			return ""
		}

		let lines = entries
			.sorted { lhs, rhs in
				if lhs.kind.rawValue == rhs.kind.rawValue {
					return lhs.key < rhs.key
				}
				return lhs.kind.rawValue < rhs.kind.rawValue
			}
			.map { "- [\($0.kind.title)] \($0.key): \($0.value)" }
			.joined(separator: "\n")

		return """
		[\(title)]
		\(lines)
		"""
	}

	private func makeInvariantBlock(_ invariants: [Invariant]) -> String {
		guard !invariants.isEmpty else {
			return ""
		}

		let lines = invariants
			.sorted { lhs, rhs in
				if lhs.category.rawValue == rhs.category.rawValue {
					return lhs.title < rhs.title
				}
				return lhs.category.rawValue < rhs.category.rawValue
			}
			.map(\.promptLine)
			.joined(separator: "\n")

		return """
		[Invariants]
		These rules are mandatory. Before proposing a solution, check them explicitly.
		If the user asks for something that violates an invariant:
		- refuse the conflicting part;
		- name the invariant that blocks it;
		- briefly explain why;
		- offer the closest allowed alternative.

		\(lines)
		"""
	}

	private func makePreview(systemText: String, recentMessages: [OpenAIChatMessage]) -> String {
		var preview = ""
		var omittedCount = 0

		appendPreview("[system]\n", to: &preview, omittedCount: &omittedCount)
		appendPreview(systemText, to: &preview, omittedCount: &omittedCount)

		for message in recentMessages {
			appendPreview("\n\n[\(message.role)]\n", to: &preview, omittedCount: &omittedCount)
			appendPreview(message.content ?? "", to: &preview, omittedCount: &omittedCount)
		}

		guard omittedCount > 0 else {
			return preview
		}

		return """
		\(preview)

		[Prompt preview truncated: \(omittedCount) characters omitted. The full prompt is still sent to the model.]
		"""
	}

	private func appendPreview(_ text: String, to preview: inout String, omittedCount: inout Int) {
		guard preview.count < Self.previewCharacterLimit else {
			omittedCount += text.count
			return
		}

		let remainingCount = Self.previewCharacterLimit - preview.count
		if text.count <= remainingCount {
			preview.append(text)
			return
		}

		let index = text.index(text.startIndex, offsetBy: remainingCount)
		preview.append(contentsOf: text[..<index])
		omittedCount += text.distance(from: index, to: text.endIndex)
	}
}

private extension OpenAIChatMessage {
	init(message: ChatMessage) {
		self.init(
			role: message.role.rawValue,
			content: message.text
		)
	}
}
