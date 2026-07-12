import Combine
import Foundation

@MainActor
final class AIAdventRequestViewModel: ObservableObject {
	@Published var apiKey: String = ""
	@Published var selectedModel: AIAdventModel = .simple
	@Published var selectedChatMode: ChatMode {
		didSet { UserDefaults.standard.set(selectedChatMode.rawValue, forKey: "chat.mode") }
	}
	@Published var selectedProvider: LLMProvider {
		didSet { UserDefaults.standard.set(selectedProvider.rawValue, forKey: "llm.provider") }
	}
	@Published var ollamaModel: String {
		didSet { UserDefaults.standard.set(ollamaModel, forKey: "ollama.chatModel") }
	}
	@Published private(set) var ollamaConnectionStatus: String?
	@Published private(set) var isCheckingOllama = false
	@Published private(set) var localRAGConnectionStatus: String?
	@Published private(set) var isCheckingLocalRAG = false
	@Published var inputText: String = ""
	@Published var ragMode: RAGMode {
		didSet { ragSettingsStore.saveMode(ragMode) }
	}
	@Published var ragStrategy: RAGChunkStrategy {
		didSet { ragSettingsStore.saveStrategy(ragStrategy) }
	}
	@Published var ragCandidateK: Int {
		didSet {
			if ragCandidateK < ragTopK {
				ragCandidateK = ragTopK
				return
			}
			ragSettingsStore.saveCandidateK(ragCandidateK)
		}
	}
	@Published var ragTopK: Int {
		didSet {
			if ragTopK > ragCandidateK {
				ragCandidateK = ragTopK
			}
			ragSettingsStore.saveTopK(ragTopK)
		}
	}
	@Published var ragSimilarityThreshold: Double {
		didSet { ragSettingsStore.saveSimilarityThreshold(ragSimilarityThreshold) }
	}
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
	@Published private(set) var mcpExecutionTrace: [MCPToolExecutionEvent] = []
	@Published private(set) var lastRetrieval: RAGSearchResponse?
	@Published private(set) var lastGroundedAnswer: GroundedRAGAnswer?
	@Published private(set) var conversationTaskMemory: ConversationTaskMemory?
	@Published private(set) var isLoading: Bool = false
	@Published private(set) var errorText: String?

	var canSend: Bool {
		!isLoading
			&& !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
			&& (
				selectedProvider == .ollama
					? !ollamaModel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
					: !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
			)
	}

	private let agent: Agent
	private let ragSettingsStore: RAGSettingsStore

	init(agent: Agent, ragSettingsStore: RAGSettingsStore = RAGSettingsStore()) {
		self.agent = agent
		self.ragSettingsStore = ragSettingsStore
		let storedProvider = UserDefaults.standard.string(forKey: "llm.provider")
			.flatMap(LLMProvider.init(rawValue:)) ?? .ollama
		selectedProvider = storedProvider
		ollamaModel = UserDefaults.standard.string(forKey: "ollama.chatModel") ?? "qwen3:8b"
		selectedChatMode = UserDefaults.standard.string(forKey: "chat.mode")
			.flatMap(ChatMode.init(rawValue:))
			?? (storedProvider == .openAI ? .openAI : .day26LocalLLM)
		let settings = ragSettingsStore.load()
		ragMode = settings.mode
		ragStrategy = settings.strategy
		ragCandidateK = settings.candidateK
		ragTopK = settings.topK
		ragSimilarityThreshold = settings.similarityThreshold
		applySelectedChatMode()
		bindAgent()
		agent.loadHistory()
	}

	func sendButtonTapped() async {
		let text = inputText
		inputText = ""
		await agent.send(
			text,
			apiKey: apiKey,
			model: selectedModel,
			provider: selectedProvider,
			ollamaModel: ollamaModel.trimmingCharacters(in: .whitespacesAndNewlines),
			ragMode: ragMode,
			ragStrategy: ragStrategy,
			ragCandidateK: ragCandidateK,
			ragTopK: ragTopK,
			ragSimilarityThreshold: ragSimilarityThreshold
		)
	}

	func checkOllamaConnection() async {
		isCheckingOllama = true
		defer { isCheckingOllama = false }
		ollamaConnectionStatus = await agent.ollamaConnectionStatus(
			model: ollamaModel.trimmingCharacters(in: .whitespacesAndNewlines)
		)
	}

	func selectChatMode(_ mode: ChatMode) {
		selectedChatMode = mode
		applySelectedChatMode()
	}

	func checkLocalRAGConnection() async {
		isCheckingLocalRAG = true
		defer { isCheckingLocalRAG = false }
		localRAGConnectionStatus = await agent.localRAGConnectionStatus(strategy: ragStrategy)
	}

	private func applySelectedChatMode() {
		switch selectedChatMode {
			case .day26LocalLLM:
				selectedProvider = .ollama
				if ragMode == .ollamaRAG {
					ragMode = .withoutRAG
				}
			case .day28OllamaRAG:
				ragMode = .ollamaRAG
			case .openAI:
				selectedProvider = .openAI
				if ragMode == .ollamaRAG {
					ragMode = .withoutRAG
				}
		}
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

	func resetConversationTaskMemory() {
		agent.resetConversationTaskMemory()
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

		agent.$mcpExecutionTrace
			.assign(to: &$mcpExecutionTrace)

		agent.$lastRetrieval
			.assign(to: &$lastRetrieval)

		agent.$lastGroundedAnswer
			.assign(to: &$lastGroundedAnswer)

		agent.$conversationTaskMemory
			.assign(to: &$conversationTaskMemory)

		agent.$isLoading
			.assign(to: &$isLoading)

		agent.$errorText
			.assign(to: &$errorText)
	}

}
