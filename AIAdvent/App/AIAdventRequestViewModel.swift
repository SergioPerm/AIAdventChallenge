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
	@Published var ollamaOptimizationProfile: OllamaOptimizationProfile {
		didSet { UserDefaults.standard.set(ollamaOptimizationProfile.rawValue, forKey: "ollama.optimization.profile") }
	}
	@Published var ollamaTemperature: Double {
		didSet { UserDefaults.standard.set(ollamaTemperature, forKey: "ollama.optimization.temperature") }
	}
	@Published var ollamaMaxTokens: Int {
		didSet { UserDefaults.standard.set(ollamaMaxTokens, forKey: "ollama.optimization.maxTokens") }
	}
	@Published var ollamaContextWindow: Int {
		didSet { UserDefaults.standard.set(ollamaContextWindow, forKey: "ollama.optimization.contextWindow") }
	}
	@Published var ollamaSeed: Int? {
		didSet { UserDefaults.standard.set(ollamaSeed ?? -1, forKey: "ollama.optimization.seed") }
	}
	@Published var ollamaThinkingEnabled: Bool {
		didSet { UserDefaults.standard.set(ollamaThinkingEnabled, forKey: "ollama.optimization.thinking") }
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
		let storedProfile = UserDefaults.standard.string(forKey: "ollama.optimization.profile")
			.flatMap(OllamaOptimizationProfile.init(rawValue:)) ?? .recommendedRAG
		let profileDefaults = storedProfile.settings
		ollamaOptimizationProfile = storedProfile
		ollamaTemperature = UserDefaults.standard.object(forKey: "ollama.optimization.temperature") as? Double
			?? profileDefaults.temperature
		ollamaMaxTokens = UserDefaults.standard.object(forKey: "ollama.optimization.maxTokens") as? Int
			?? profileDefaults.maxTokens
		ollamaContextWindow = UserDefaults.standard.object(forKey: "ollama.optimization.contextWindow") as? Int
			?? profileDefaults.contextWindow
		let storedSeed = UserDefaults.standard.object(forKey: "ollama.optimization.seed") as? Int
		ollamaSeed = storedSeed == nil || storedSeed == -1 ? profileDefaults.seed : storedSeed
		ollamaThinkingEnabled = UserDefaults.standard.object(forKey: "ollama.optimization.thinking") as? Bool
			?? profileDefaults.thinkingEnabled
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
			ollamaOptions: selectedChatMode == .day29OptimizedLocalLLM ? ollamaGenerationOptions : nil,
			ragMode: ragMode,
			ragStrategy: ragStrategy,
			ragCandidateK: ragCandidateK,
			ragTopK: ragTopK,
			ragSimilarityThreshold: ragSimilarityThreshold,
			fileAssistantEnabled: selectedChatMode == .day34ProjectFileAssistant,
			releaseAssistantEnabled: selectedChatMode == .day35ReleaseReadinessAssistant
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

	func selectOllamaOptimizationProfile(_ profile: OllamaOptimizationProfile) {
		ollamaOptimizationProfile = profile
		let settings = profile.settings
		ollamaTemperature = settings.temperature
		ollamaMaxTokens = settings.maxTokens
		ollamaContextWindow = settings.contextWindow
		ollamaSeed = settings.seed
		ollamaThinkingEnabled = settings.thinkingEnabled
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
			if ragMode == .ollamaRAG || ragMode == .developerAssistant || ragMode == .pullRequestReview || ragMode == .supportAssistant {
					ragMode = .withoutRAG
				}
			case .day28OllamaRAG:
				ragMode = .ollamaRAG
			case .day29OptimizedLocalLLM:
				selectedProvider = .ollama
				if ollamaModel == "qwen3:8b" {
					ollamaModel = "day29-qwen3-rag"
				}
				ragMode = .ollamaRAG
			case .day31DeveloperAssistant:
				selectedProvider = .ollama
				ragMode = .developerAssistant
			case .day32LocalPRReview:
				selectedProvider = .openAI
				ragMode = .pullRequestReview
			case .day33UserSupportAssistant:
				selectedProvider = .openAI
				ragMode = .supportAssistant
			case .day34ProjectFileAssistant:
				selectedProvider = .openAI
				ragMode = .withoutRAG
			case .day35ReleaseReadinessAssistant:
				selectedProvider = .openAI
				ragMode = .withoutRAG
			case .openAI:
				selectedProvider = .openAI
				if ragMode == .ollamaRAG || ragMode == .developerAssistant || ragMode == .pullRequestReview || ragMode == .supportAssistant {
					ragMode = .withoutRAG
				}
		}
	}

	private var ollamaGenerationOptions: OllamaGenerationOptions {
		OllamaGenerationOptions(
			temperature: min(max(ollamaTemperature, 0), 2),
			maxTokens: min(max(ollamaMaxTokens, 64), 4_096),
			contextWindow: min(max(ollamaContextWindow, 2_048), 32_768),
			topK: ollamaOptimizationProfile.settings.topK,
			topP: ollamaOptimizationProfile.settings.topP,
			repeatPenalty: ollamaOptimizationProfile.settings.repeatPenalty,
			seed: ollamaSeed,
			thinkingEnabled: ollamaThinkingEnabled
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
