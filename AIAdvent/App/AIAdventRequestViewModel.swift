import Combine
import Foundation
#if os(macOS)
import UserNotifications
#endif

@MainActor
final class AIAdventRequestViewModel: ObservableObject {
	@Published var apiKey: String = "" {
		didSet {
			scheduleAutomaticTechDigestCheckAfterAPIKeyChange()
		}
	}
	@Published var selectedModel: AIAdventModel = .simple
	@Published var inputText: String = ""
	@Published private(set) var messages: [ChatMessage] = []
	@Published private(set) var usageSummary: ChatUsageSummary = .empty
	@Published private(set) var shortTermSummary: String?
	@Published private(set) var shortTermMemory: [MemoryEntry] = []
	@Published private(set) var workingMemory: [MemoryEntry] = []
	@Published private(set) var longTermMemory: [MemoryEntry] = []
	@Published private(set) var memoryEvents: [MemoryEvent] = []
	@Published private(set) var memoryLayerSettings: MemoryLayerSettings = MemoryLayerSettings()
	@Published private(set) var assistantPromptSettings: AssistantPromptSettings = AssistantPromptSettings()
	@Published private(set) var profiles: [UserProfile] = []
	@Published private(set) var activeProfile: UserProfile?
	@Published private(set) var taskState: TaskState?
	@Published private(set) var invariants: [Invariant] = []
	@Published private(set) var activeInvariants: [Invariant] = []
	@Published private(set) var lastPromptPreview: String?
	@Published private(set) var branches: [ChatBranch] = [.main]
	@Published private(set) var activeBranchID: String = ChatBranch.mainID
	@Published private(set) var checkpointMessageID: String?
	@Published private(set) var isMCPEnabled: Bool = true
	@Published private(set) var isAutomaticTechDigestEnabled: Bool = false
	@Published private(set) var automaticTechDigestStatus: String = "Off"
	@Published private(set) var isLoading: Bool = false
	@Published private(set) var errorText: String?

	var canSend: Bool {
		!isLoading
			&& !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
			&& !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
	}

	private let agent: Agent
	private var automaticTechDigestTask: Task<Void, Never>?
	private var apiKeyChangeTask: Task<Void, Never>?
	private static let automaticDigestEnabledKey = "techRadar.automaticDigestEnabled"
	private static let lastDeliveredDigestIDKey = "techRadar.lastDeliveredDigestID"
	private static let automaticDigestPollNanoseconds: UInt64 = 15 * 60 * 1_000_000_000

	init(agent: Agent) {
		self.agent = agent
		bindAgent()
		agent.loadHistory()
		isAutomaticTechDigestEnabled = UserDefaults.standard.bool(
			forKey: Self.automaticDigestEnabledKey
		)
		if isAutomaticTechDigestEnabled {
			startAutomaticTechDigestLoop()
		}
	}

	func sendButtonTapped() async {
		let text = inputText
		inputText = ""
		await agent.send(
			text,
			apiKey: apiKey,
			model: selectedModel
		)
	}

	func clearHistoryButtonTapped() {
		agent.clearHistory()
	}

	func selectBranch(_ branchID: String) {
		agent.setActiveBranch(branchID)
	}

	func saveCheckpointButtonTapped() {
		agent.saveCheckpoint()
	}

	func createBranchesButtonTapped() {
		agent.createBranchesFromCheckpoint()
	}

	func setMemoryLayer(_ layer: MemoryLayer, isIncluded: Bool) {
		agent.setMemoryLayer(layer, isIncluded: isIncluded)
	}

	func setMCPEnabled(_ isEnabled: Bool) {
		agent.setMCPEnabled(isEnabled)
	}

	func setAutomaticTechDigestEnabled(_ isEnabled: Bool) {
		isAutomaticTechDigestEnabled = isEnabled
		UserDefaults.standard.set(isEnabled, forKey: Self.automaticDigestEnabledKey)
		automaticTechDigestTask?.cancel()
		automaticTechDigestTask = nil
		apiKeyChangeTask?.cancel()
		apiKeyChangeTask = nil

		guard isEnabled else {
			automaticTechDigestStatus = "Off"
			return
		}

		automaticTechDigestStatus = apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
			? "Waiting for an OpenAI API key"
			: "Waiting for the next check"
		requestNotificationAuthorization()
		startAutomaticTechDigestLoop()
	}

	func checkAutomaticTechDigestNow() async {
		guard isAutomaticTechDigestEnabled else {
			return
		}
		guard !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
			automaticTechDigestStatus = "Waiting for an OpenAI API key"
			return
		}
		guard isMCPEnabled else {
			automaticTechDigestStatus = "Waiting for MCP to be enabled"
			return
		}
		guard !isLoading else {
			automaticTechDigestStatus = "Waiting for the current request"
			return
		}

		automaticTechDigestStatus = "Checking Tech Radar…"
		let lastDigestID = UserDefaults.standard.string(
			forKey: Self.lastDeliveredDigestIDKey
		)
		do {
			guard let delivery = try await agent.generateScheduledTechDigest(
				apiKey: apiKey,
				model: selectedModel,
				lastDeliveredDigestID: lastDigestID
			) else {
				automaticTechDigestStatus = "No new ready digest · \(Self.shortTime.string(from: Date()))"
				return
			}
			UserDefaults.standard.set(
				delivery.digestID,
				forKey: Self.lastDeliveredDigestIDKey
			)
			automaticTechDigestStatus = "Delivered · \(Self.shortTime.string(from: Date()))"
			postTechDigestNotification(delivery)
		} catch {
			automaticTechDigestStatus = "Check failed: \(error.localizedDescription)"
		}
	}

	func saveAssistantPromptSettings(systemInstructions: String) {
		agent.saveAssistantPromptSettings(systemInstructions: systemInstructions)
	}

	func resetAssistantPromptSettings() {
		agent.resetAssistantPromptSettings()
	}

	func selectProfile(_ profileID: String) {
		agent.setActiveProfile(profileID)
	}

	func createProfile() {
		agent.createProfile()
	}

	func saveProfile(_ profile: UserProfile) {
		agent.saveProfile(profile)
	}

	func deleteActiveProfile() {
		agent.deleteActiveProfile()
	}

	func startTask(_ request: String) {
		agent.startTask(request)
	}

	func saveTaskState(
		currentStep: String,
		expectedAction: String,
		notes: String
	) {
		agent.saveTaskState(
			currentStep: currentStep,
			expectedAction: expectedAction,
			notes: notes
		)
	}

	func pauseTask() {
		agent.pauseTask()
	}

	func resumeTask() {
		agent.resumeTask()
	}

	func advanceTaskStage() {
		agent.advanceTaskStage()
	}

	func transitionTask(to stage: TaskStage) {
		agent.transitionTask(to: stage)
	}

	func reworkTask() {
		agent.reworkTask()
	}

	func completeTask() {
		agent.completeTask()
	}

	func saveInvariant(
		title: String,
		category: InvariantCategory,
		rule: String,
		rationale: String,
		isActive: Bool
	) {
		agent.saveInvariant(
			title: title,
			category: category,
			rule: rule,
			rationale: rationale,
			isActive: isActive
		)
	}

	func setInvariant(_ invariant: Invariant, isActive: Bool) {
		agent.setInvariant(invariant, isActive: isActive)
	}

	func deleteInvariant(_ invariant: Invariant) {
		agent.deleteInvariant(invariant)
	}

	func saveMemoryEntry(
		layer: MemoryLayer,
		kind: MemoryEntryKind,
		key: String,
		value: String
	) {
		agent.saveMemoryEntry(
			layer: layer,
			kind: kind,
			key: key,
			value: value
		)
	}

	func saveMessageToMemory(_ message: ChatMessage, layer: MemoryLayer) {
		agent.saveMessageToMemory(message, layer: layer)
	}

	func deleteMemoryEntry(_ entry: MemoryEntry) {
		agent.deleteMemoryEntry(entry)
	}

	func resetMemoryLayer(_ layer: MemoryLayer) {
		agent.resetMemoryLayer(layer)
	}

	private func bindAgent() {
		agent.$messages
			.assign(to: &$messages)

		agent.$usageSummary
			.assign(to: &$usageSummary)

		agent.$shortTermSummary
			.assign(to: &$shortTermSummary)

		agent.$shortTermMemory
			.assign(to: &$shortTermMemory)

		agent.$workingMemory
			.assign(to: &$workingMemory)

		agent.$longTermMemory
			.assign(to: &$longTermMemory)

		agent.$memoryEvents
			.assign(to: &$memoryEvents)

		agent.$memoryLayerSettings
			.assign(to: &$memoryLayerSettings)

		agent.$assistantPromptSettings
			.assign(to: &$assistantPromptSettings)

		agent.$profiles
			.assign(to: &$profiles)

		agent.$activeProfile
			.assign(to: &$activeProfile)

		agent.$taskState
			.assign(to: &$taskState)

		agent.$invariants
			.assign(to: &$invariants)

		agent.$activeInvariants
			.assign(to: &$activeInvariants)

		agent.$lastPromptPreview
			.assign(to: &$lastPromptPreview)

		agent.$branches
			.assign(to: &$branches)

		agent.$activeBranchID
			.assign(to: &$activeBranchID)

		agent.$checkpointMessageID
			.assign(to: &$checkpointMessageID)

		agent.$isMCPEnabled
			.assign(to: &$isMCPEnabled)

		agent.$isLoading
			.assign(to: &$isLoading)

		agent.$errorText
			.assign(to: &$errorText)
	}

	private func startAutomaticTechDigestLoop() {
		automaticTechDigestTask = Task { @MainActor [weak self] in
			while !Task.isCancelled {
				guard let self else {
					return
				}
				await self.checkAutomaticTechDigestNow()
				do {
					try await Task.sleep(nanoseconds: Self.automaticDigestPollNanoseconds)
				} catch {
					return
				}
			}
		}
	}

	private func scheduleAutomaticTechDigestCheckAfterAPIKeyChange() {
		guard isAutomaticTechDigestEnabled else {
			return
		}

		apiKeyChangeTask?.cancel()
		guard !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
			automaticTechDigestStatus = "Waiting for an OpenAI API key"
			return
		}

		automaticTechDigestStatus = "API key added · checking soon…"
		apiKeyChangeTask = Task { @MainActor [weak self] in
			do {
				try await Task.sleep(nanoseconds: 600_000_000)
			} catch {
				return
			}
			guard let self, !Task.isCancelled else {
				return
			}
			await self.checkAutomaticTechDigestNow()
		}
	}

	private func requestNotificationAuthorization() {
		#if os(macOS)
		Task {
			_ = try? await UNUserNotificationCenter.current().requestAuthorization(
				options: [.alert, .sound]
			)
		}
		#endif
	}

	private func postTechDigestNotification(_ delivery: ScheduledTechDigestDelivery) {
		#if os(macOS)
		let content = UNMutableNotificationContent()
		content.title = "AIAdvent Tech Radar"
		content.body = String(delivery.text.prefix(180))
		content.sound = .default
		let request = UNNotificationRequest(
			identifier: delivery.digestID,
			content: content,
			trigger: nil
		)
		Task {
			try? await UNUserNotificationCenter.current().add(request)
		}
		#endif
	}

	private static let shortTime: DateFormatter = {
		let formatter = DateFormatter()
		formatter.dateStyle = .none
		formatter.timeStyle = .short
		return formatter
	}()
}
