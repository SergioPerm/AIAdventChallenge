import Foundation
import Combine
import NetworkClient

@MainActor
final class Agent: ObservableObject {
	@Published private(set) var messages: [ChatMessage] = []
	@Published private(set) var usageSummary: ChatUsageSummary = .empty
	@Published private(set) var shortTermSummary: String?
	@Published private(set) var shortTermMemory: [MemoryEntry] = []
	@Published private(set) var workingMemory: [MemoryEntry] = []
	@Published private(set) var longTermMemory: [MemoryEntry] = []
	@Published private(set) var memoryEvents: [MemoryEvent] = []
	@Published private(set) var memoryLayerSettings = MemoryLayerSettings()
	@Published private(set) var assistantPromptSettings = AssistantPromptSettings()
	@Published private(set) var profiles: [UserProfile] = []
	@Published private(set) var activeProfile: UserProfile?
	@Published private(set) var taskState: TaskState?
	@Published private(set) var invariants: [Invariant] = []
	@Published private(set) var activeInvariants: [Invariant] = []
	@Published private(set) var lastPromptPreview: String?
	@Published private(set) var branches: [ChatBranch] = [.main]
	@Published private(set) var activeBranchID = ChatBranch.mainID
	@Published private(set) var checkpointMessageID: String?
	@Published private(set) var isLoading = false
	@Published private(set) var errorText: String?

	private let lastMessagesCount = 5
	private let networkClient: NetworkClient
	private let historyRepository: ChatHistoryRepository
	private let memoryRepository: MemoryRepository
	private let profileRepository: ProfileRepository
	private let taskStateRepository: TaskStateRepository
	private let invariantRepository: InvariantRepository
	private let promptBuilder: PromptBuilder
	private var usageMetrics: [ChatUsageMetrics] = []

	init(
		networkClient: NetworkClient,
		historyRepository: ChatHistoryRepository,
		memoryRepository: MemoryRepository,
		profileRepository: ProfileRepository,
		taskStateRepository: TaskStateRepository,
		invariantRepository: InvariantRepository
	) {
		self.networkClient = networkClient
		self.historyRepository = historyRepository
		self.memoryRepository = memoryRepository
		self.profileRepository = profileRepository
		self.taskStateRepository = taskStateRepository
		self.invariantRepository = invariantRepository
		self.promptBuilder = PromptBuilder(lastMessagesCount: lastMessagesCount)
	}

	func loadHistory() {
		do {
			try historyRepository.ensureMainBranch()
			try profileRepository.ensureDefaultProfiles()
			try invariantRepository.ensureDefaultInvariants()
			branches = try historyRepository.fetchBranches()
			messages = try historyRepository.fetchMessages(branchID: activeBranchID)
			usageMetrics = try historyRepository.fetchUsageMetrics()
			usageSummary = ChatUsageSummary(metrics: usageMetrics)
			try reloadProfiles()
			try reloadTaskState()
			try reloadInvariants()
			try reloadMemory()
		} catch {
			errorText = error.localizedDescription
		}
	}

	func send(
		_ text: String,
		apiKey: String,
		model: AIAdventModel
	) async {
		let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
		let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)

		guard !trimmedText.isEmpty else {
			return
		}

		errorText = nil
		let taskCommand = makeTaskCommand(from: trimmedText)
		let userMessage = ChatMessage(
			role: .user,
			text: trimmedText,
			branchID: activeBranchID
		)
		appendAndSave(userMessage)

		if let taskCommand, handleLocalTaskCommand(taskCommand) {
			return
		}

		guard !key.isEmpty else {
			errorText = "API key is required"
			return
		}

		isLoading = true
		defer {
			isLoading = false
		}

		do {
			try updateShortTermSummaryIfNeeded()
			let requestText = try prepareTaskCommandForModelIfNeeded(taskCommand) ?? trimmedText
			try saveLongTermMemoryDirectiveIfNeeded(from: requestText)
			try reloadMemory()
			let prompt = makeRequestMessages(additionalUserMessage: taskCommand == nil ? nil : requestText)
			lastPromptPreview = prompt.preview
			let response = try await networkClient.makeData(
				from: OpenAIResponseRequest(
					apiKey: key,
					model: model.rawValue,
					messages: prompt.messages
				)
			)
			let assistantMessage = ChatMessage(
				role: .assistant,
				text: response.text,
				branchID: activeBranchID
			)
			appendAndSave(assistantMessage)

			let metrics = ChatUsageMetrics(
				model: model,
				usage: response.usage
			)
			appendAndSave(metrics)
		} catch {
			errorText = makeUserFacingErrorText(from: error)
		}
	}

	func clearHistory() {
		do {
			try memoryRepository.reset(layer: .shortTerm, branchID: activeBranchID)
			try memoryRepository.reset(layer: .working, branchID: activeBranchID)
			try historyRepository.deleteAll()
			try historyRepository.ensureMainBranch()
			messages = []
			usageMetrics = []
			usageSummary = .empty
			shortTermSummary = nil
			shortTermMemory = []
			workingMemory = []
			branches = [.main]
			activeBranchID = ChatBranch.mainID
			checkpointMessageID = nil
			errorText = nil
			try reloadMemory()
		} catch {
			errorText = error.localizedDescription
		}
	}

	func setActiveBranch(_ branchID: String) {
		guard activeBranchID != branchID else {
			return
		}

		activeBranchID = branchID
		checkpointMessageID = nil

		do {
			messages = try historyRepository.fetchMessages(branchID: branchID)
			try reloadMemory()
		} catch {
			errorText = error.localizedDescription
		}
	}

	func setMemoryLayer(_ layer: MemoryLayer, isIncluded: Bool) {
		memoryLayerSettings.setIncluded(isIncluded, for: layer)
		lastPromptPreview = makeRequestMessages().preview
	}

	func saveAssistantPromptSettings(systemInstructions: String) {
		let normalizedSystemInstructions = normalizedPromptText(
			systemInstructions,
			fallback: AssistantPromptSettings.defaultSystemInstructions
		)
		let settings = AssistantPromptSettings(
			systemInstructions: normalizedSystemInstructions
		)

		do {
			try memoryRepository.saveAssistantPromptSettings(settings)
			assistantPromptSettings = settings
			lastPromptPreview = makeRequestMessages().preview
			errorText = nil
		} catch {
			errorText = error.localizedDescription
		}
	}

	func resetAssistantPromptSettings() {
		let settings = AssistantPromptSettings()

		do {
			try memoryRepository.saveAssistantPromptSettings(settings)
			assistantPromptSettings = settings
			lastPromptPreview = makeRequestMessages().preview
			errorText = nil
		} catch {
			errorText = error.localizedDescription
		}
	}

	func setActiveProfile(_ profileID: String) {
		do {
			try profileRepository.setActiveProfile(id: profileID)
			try reloadProfiles()
			lastPromptPreview = makeRequestMessages().preview
			errorText = nil
		} catch {
			errorText = error.localizedDescription
		}
	}

	func createProfile() {
		let profile = UserProfile(
			name: "New profile",
			persona: "Describe this user.",
			responseStyle: "Describe the preferred tone.",
			responseFormat: "Describe the preferred answer format.",
			rules: "Describe constraints and boundaries.",
			techStack: "",
			interests: ""
		)

		do {
			try profileRepository.saveProfile(profile)
			try profileRepository.setActiveProfile(id: profile.id)
			try reloadProfiles()
			lastPromptPreview = makeRequestMessages().preview
			errorText = nil
		} catch {
			errorText = error.localizedDescription
		}
	}

	func saveProfile(_ profile: UserProfile) {
		let trimmedName = profile.name.trimmingCharacters(in: .whitespacesAndNewlines)
		guard !trimmedName.isEmpty else {
			errorText = "Profile name is required"
			return
		}

		var normalizedProfile = profile
		normalizedProfile.name = trimmedName

		do {
			try profileRepository.saveProfile(normalizedProfile)
			try reloadProfiles()
			lastPromptPreview = makeRequestMessages().preview
			errorText = nil
		} catch {
			errorText = error.localizedDescription
		}
	}

	func deleteActiveProfile() {
		guard let activeProfile else {
			return
		}

		do {
			try profileRepository.deleteProfile(id: activeProfile.id)
			try reloadProfiles()
			lastPromptPreview = makeRequestMessages().preview
			errorText = nil
		} catch {
			errorText = error.localizedDescription
		}
	}

	func startTask(_ request: String) {
		let trimmedRequest = request.trimmingCharacters(in: .whitespacesAndNewlines)
		guard !trimmedRequest.isEmpty else {
			errorText = "Task request is required"
			return
		}

		do {
			taskState = try taskStateRepository.startTask(request: trimmedRequest)
			lastPromptPreview = makeRequestMessages().preview
			errorText = nil
		} catch {
			errorText = error.localizedDescription
		}
	}

	func saveTaskState(
		stage: TaskStage,
		currentStep: String,
		expectedAction: String,
		notes: String
	) {
		guard var taskState else {
			errorText = "No task state to save"
			return
		}

		taskState.stage = stage
		taskState.currentStep = normalizedPromptText(
			currentStep,
			fallback: stage.defaultCurrentStep
		)
		taskState.expectedAction = normalizedPromptText(
			expectedAction,
			fallback: stage.defaultExpectedAction
		)
		taskState.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)

		do {
			try taskStateRepository.saveTaskState(taskState)
			try reloadTaskState()
			lastPromptPreview = makeRequestMessages().preview
			errorText = nil
		} catch {
			errorText = error.localizedDescription
		}
	}

	func pauseTask() {
		guard let taskState else {
			errorText = "No task state to pause"
			return
		}

		do {
			self.taskState = try taskStateRepository.pauseTask(taskState)
			lastPromptPreview = makeRequestMessages().preview
			errorText = nil
		} catch {
			errorText = error.localizedDescription
		}
	}

	func resumeTask() {
		guard let taskState else {
			errorText = "No task state to resume"
			return
		}

		do {
			self.taskState = try taskStateRepository.resumeTask(taskState)
			lastPromptPreview = makeRequestMessages().preview
			errorText = nil
		} catch {
			errorText = error.localizedDescription
		}
	}

	func completeTask() {
		guard let taskState else {
			errorText = "No task state to complete"
			return
		}

		do {
			self.taskState = try taskStateRepository.completeTask(taskState)
			lastPromptPreview = makeRequestMessages().preview
			errorText = nil
		} catch {
			errorText = error.localizedDescription
		}
	}

	func saveInvariant(
		title: String,
		category: InvariantCategory,
		rule: String,
		rationale: String,
		isActive: Bool
	) {
		let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
		let trimmedRule = rule.trimmingCharacters(in: .whitespacesAndNewlines)

		guard !trimmedTitle.isEmpty, !trimmedRule.isEmpty else {
			errorText = "Invariant title and rule are required"
			return
		}

		do {
			try invariantRepository.saveInvariant(
				Invariant(
					title: trimmedTitle,
					category: category,
					rule: trimmedRule,
					rationale: rationale.trimmingCharacters(in: .whitespacesAndNewlines),
					isActive: isActive
				)
			)
			try reloadInvariants()
			lastPromptPreview = makeRequestMessages().preview
			errorText = nil
		} catch {
			errorText = error.localizedDescription
		}
	}

	func setInvariant(_ invariant: Invariant, isActive: Bool) {
		do {
			try invariantRepository.setInvariant(invariant, isActive: isActive)
			try reloadInvariants()
			lastPromptPreview = makeRequestMessages().preview
			errorText = nil
		} catch {
			errorText = error.localizedDescription
		}
	}

	func deleteInvariant(_ invariant: Invariant) {
		do {
			try invariantRepository.deleteInvariant(invariant)
			try reloadInvariants()
			lastPromptPreview = makeRequestMessages().preview
			errorText = nil
		} catch {
			errorText = error.localizedDescription
		}
	}

	func saveMemoryEntry(
		layer: MemoryLayer,
		kind: MemoryEntryKind,
		key: String,
		value: String
	) {
		let trimmedKey = key.trimmingCharacters(in: .whitespacesAndNewlines)
		let trimmedValue = value.trimmingCharacters(in: .whitespacesAndNewlines)

		guard !trimmedKey.isEmpty, !trimmedValue.isEmpty else {
			errorText = "Memory key and value are required"
			return
		}

		do {
			try memoryRepository.upsertEntry(
				MemoryEntry(
					layer: layer,
					kind: kind,
					key: trimmedKey,
					value: trimmedValue,
					branchID: branchID(for: layer)
				)
			)
			try reloadMemory()
			lastPromptPreview = makeRequestMessages().preview
			errorText = nil
		} catch {
			errorText = error.localizedDescription
		}
	}

	func saveMessageToMemory(_ message: ChatMessage, layer: MemoryLayer) {
		let kind: MemoryEntryKind
		switch layer {
			case .shortTerm:
				kind = .note
			case .working:
				kind = .task
			case .longTerm:
				kind = .knowledge
		}

		saveMemoryEntry(
			layer: layer,
			kind: kind,
			key: "\(message.role.rawValue)-\(message.createdAt.formatted(date: .omitted, time: .shortened))",
			value: message.text
		)
	}

	func deleteMemoryEntry(_ entry: MemoryEntry) {
		do {
			try memoryRepository.deleteEntry(entry)
			try reloadMemory()
			lastPromptPreview = makeRequestMessages().preview
		} catch {
			errorText = error.localizedDescription
		}
	}

	func resetMemoryLayer(_ layer: MemoryLayer) {
		do {
			try memoryRepository.reset(layer: layer, branchID: branchID(for: layer))
			try reloadMemory()
			lastPromptPreview = makeRequestMessages().preview
		} catch {
			errorText = error.localizedDescription
		}
	}

	func saveCheckpoint() {
		checkpointMessageID = messages.last?.id
	}

	func createBranchesFromCheckpoint() {
		guard let checkpointMessageID else {
			return
		}

		do {
			let branchA = ChatBranch(
				title: "Branch A",
				checkpointMessageID: checkpointMessageID,
				parentBranchID: activeBranchID
			)
			let branchB = ChatBranch(
				title: "Branch B",
				checkpointMessageID: checkpointMessageID,
				parentBranchID: activeBranchID
			)
			try historyRepository.createBranch(
				branchA,
				from: activeBranchID,
				through: checkpointMessageID
			)
			try historyRepository.createBranch(
				branchB,
				from: activeBranchID,
				through: checkpointMessageID
			)
			branches = try historyRepository.fetchBranches()
			setActiveBranch(branchA.id)
		} catch {
			errorText = error.localizedDescription
		}
	}

	private func appendAndSave(_ message: ChatMessage) {
		messages.append(message)

		do {
			try historyRepository.saveMessage(message)
		} catch {
			errorText = error.localizedDescription
		}
	}

	private func appendAndSave(_ metrics: ChatUsageMetrics) {
		usageMetrics.append(metrics)
		usageSummary = ChatUsageSummary(metrics: usageMetrics)

		do {
			try historyRepository.saveUsageMetrics(metrics)
		} catch {
			errorText = error.localizedDescription
		}
	}

	private func makeTaskCommand(from text: String) -> TaskCommand? {
		let normalizedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
		guard normalizedText.lowercased().hasPrefix("/task") else {
			return nil
		}

		let commandText = normalizedText.dropFirst("/task".count)
			.trimmingCharacters(in: .whitespacesAndNewlines)
		let name = commandText
			.components(separatedBy: .whitespacesAndNewlines)
			.first?
			.lowercased() ?? "state"
		let argument = commandText.dropFirst(name.count)
			.trimmingCharacters(in: .whitespacesAndNewlines)

		return TaskCommand(name: name, argument: argument)
	}

	private func handleLocalTaskCommand(_ command: TaskCommand) -> Bool {
		switch command.name {
			case "state":
				appendAndSave(ChatMessage(
					role: .assistant,
					text: renderTaskCommandResponse(prefix: "Current task state."),
					branchID: activeBranchID
				))
				return true
			case "pause":
				pauseTask()
				appendAndSave(ChatMessage(
					role: .assistant,
					text: renderTaskCommandResponse(prefix: "Task paused."),
					branchID: activeBranchID
				))
				return true
			case "done":
				completeTask()
				appendAndSave(ChatMessage(
					role: .assistant,
					text: renderTaskCommandResponse(prefix: "Task marked as done."),
					branchID: activeBranchID
				))
				return true
			case "start", "resume":
				return false
			default:
				appendAndSave(ChatMessage(
					role: .assistant,
					text: """
					Unknown task command. Available commands:
					/task start <request>
					/task state
					/task pause
					/task resume
					/task done
					""",
					branchID: activeBranchID
				))
				return true
		}
	}

	private func prepareTaskCommandForModelIfNeeded(_ command: TaskCommand?) throws -> String? {
		guard let command else {
			return nil
		}

		switch command.name {
			case "start":
				guard !command.argument.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
					throw TaskCommandError.missingTaskRequest
				}
				startTask(command.argument)
				return "Start the saved task now. Work on the current task stage using the task state."
			case "resume":
				guard taskState != nil else {
					throw TaskCommandError.noSavedTask
				}
				resumeTask()
				return "Resume the saved task now. Continue from the current task stage without asking the user to repeat the task."
			default:
				return nil
		}
	}

	private func renderTaskCommandResponse(prefix: String) -> String {
		guard let taskState else {
			return "\(prefix)\nNo task state is saved yet."
		}

		return """
		\(prefix)
		Stage: \(taskState.stage.title)
		Current step: \(taskState.currentStep)
		Expected action: \(taskState.expectedAction)
		Paused: \(taskState.isPaused ? "yes" : "no")
		Request: \(taskState.userRequest)
		"""
	}

	private func makeRequestMessages(additionalUserMessage: String? = nil) -> PromptBuildResult {
		promptBuilder.build(
			assistantPromptSettings: assistantPromptSettings,
			activeProfile: activeProfile,
			taskState: taskState,
			activeInvariants: activeInvariants,
			settings: memoryLayerSettings,
			longTermMemory: longTermMemory,
			workingMemory: workingMemory,
			shortTermNotes: shortTermMemory,
			shortTermSummary: shortTermSummary,
			messages: messages,
			additionalUserMessage: additionalUserMessage
		)
	}

	private func reloadProfiles() throws {
		profiles = try profileRepository.fetchProfiles()
		activeProfile = try profileRepository.fetchActiveProfile()
	}

	private func reloadTaskState() throws {
		taskState = try taskStateRepository.fetchLatestTaskState()
	}

	private func reloadInvariants() throws {
		invariants = try invariantRepository.fetchInvariants()
		activeInvariants = try invariantRepository.fetchActiveInvariants()
	}

	private func reloadMemory() throws {
		assistantPromptSettings = try memoryRepository.fetchAssistantPromptSettings()
		shortTermSummary = try historyRepository.fetchSummary(branchID: activeBranchID)
		shortTermMemory = try memoryRepository.fetchEntries(layer: .shortTerm, branchID: activeBranchID)
		workingMemory = try memoryRepository.fetchEntries(layer: .working, branchID: activeBranchID)
		longTermMemory = try memoryRepository.fetchEntries(layer: .longTerm, branchID: nil)
		memoryEvents = try memoryRepository.fetchRecentEvents()
	}

	private func branchID(for layer: MemoryLayer) -> String? {
		switch layer {
			case .shortTerm, .working:
				return activeBranchID
			case .longTerm:
				return nil
		}
	}

	private func updateShortTermSummaryIfNeeded() throws {
		guard messages.count > lastMessagesCount + 4 else {
			return
		}

		let coveredMessages = messages.dropLast(lastMessagesCount)
		let summary = coveredMessages
			.suffix(8)
			.map { "\($0.role.rawValue): \($0.text)" }
			.joined(separator: "\n")
		try historyRepository.saveSummary(
			summary,
			branchID: activeBranchID,
			coveredMessageCount: coveredMessages.count
		)
		shortTermSummary = summary
	}

	private func saveLongTermMemoryDirectiveIfNeeded(from text: String) throws {
		guard let directive = makeLongTermMemoryDirective(from: text) else {
			return
		}

		try memoryRepository.upsertEntry(
			MemoryEntry(
				layer: .longTerm,
				kind: directive.kind,
				key: directive.key,
				value: directive.value,
				branchID: nil
			)
		)
	}

	private func makeLongTermMemoryDirective(from text: String) -> MemoryDirective? {
		let triggers = [
			"запомни",
			"remember",
			"сохрани в память",
			"запиши в память",
		]
		let triggerRange = triggers
			.compactMap { trigger in
				text.range(of: trigger, options: [.caseInsensitive, .diacriticInsensitive])
			}
			.sorted { lhs, rhs in
				text.distance(from: text.startIndex, to: lhs.lowerBound) < text.distance(from: text.startIndex, to: rhs.lowerBound)
			}
			.first

		guard let triggerRange else {
			return nil
		}

		var value = String(text[triggerRange.upperBound...])
			.trimmingCharacters(in: .whitespacesAndNewlines)
			.trimmingCharacters(in: CharacterSet(charactersIn: ":,-–—.; "))
		value = stripMemoryPrefix(from: value)

		guard !value.isEmpty else {
			return nil
		}

		let kind = classifyLongTermMemory(value)
		return MemoryDirective(
			kind: kind,
			key: makeMemoryKey(kind: kind, value: value),
			value: value
		)
	}

	private func stripMemoryPrefix(from text: String) -> String {
		let prefixes = [
			"что ",
			"that ",
		]
		var result = text

		for prefix in prefixes {
			if result.range(of: prefix, options: [.caseInsensitive, .anchored]) != nil {
				result.removeFirst(prefix.count)
				break
			}
		}

		return result.trimmingCharacters(in: .whitespacesAndNewlines)
	}

	private func classifyLongTermMemory(_ value: String) -> MemoryEntryKind {
		let lowercasedValue = value.lowercased()

		if lowercasedValue.contains("предпоч") ||
			lowercasedValue.contains("люблю") ||
			lowercasedValue.contains("нрав") ||
			lowercasedValue.contains("prefer") ||
			lowercasedValue.contains("like") {
			return .preference
		}

		if lowercasedValue.contains("меня зовут") ||
			lowercasedValue.contains("мой ") ||
			lowercasedValue.contains("моя ") ||
			lowercasedValue.contains("мне ") ||
			lowercasedValue.contains("my ") ||
			lowercasedValue.contains("i am ") {
			return .profile
		}

		return .knowledge
	}

	private func makeMemoryKey(kind: MemoryEntryKind, value: String) -> String {
		let words = value
			.components(separatedBy: CharacterSet.alphanumerics.inverted)
			.filter { !$0.isEmpty }
			.prefix(4)
			.joined(separator: "-")
			.lowercased()
		let suffix = words.isEmpty ? "\(Int(Date().timeIntervalSince1970))" : words

		return "remember-\(kind.rawValue)-\(suffix)"
	}

	private func normalizedPromptText(_ text: String, fallback: String) -> String {
		let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
		return trimmed.isEmpty ? fallback : trimmed
	}

	private func makeUserFacingErrorText(from error: Error) -> String {
		if let urlError = error as? URLError, urlError.code == .timedOut {
			return "Request timed out. Check the connection or try a shorter prompt."
		}

		return error.localizedDescription
	}

}

private struct MemoryDirective {
	let kind: MemoryEntryKind
	let key: String
	let value: String
}

private struct TaskCommand {
	let name: String
	let argument: String
}

private enum TaskCommandError: LocalizedError {
	case missingTaskRequest
	case noSavedTask

	var errorDescription: String? {
		switch self {
			case .missingTaskRequest:
				return "Task request is required. Use /task start <request>."
			case .noSavedTask:
				return "No saved task to resume."
		}
	}
}
