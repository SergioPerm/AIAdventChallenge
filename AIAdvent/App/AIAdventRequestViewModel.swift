import Combine
import Foundation
import NetworkClient

enum AIAdventExpert: String, CaseIterable, Identifiable {
	case analyst
	case engineer
	case critic

	var id: String { rawValue }

	var title: String {
		switch self {
			case .analyst:
				return "Аналитик"
			case .engineer:
				return "Инженер"
			case .critic:
				return "Критик"
		}
	}
}

struct AIAdventRequestConfiguration {
	let promptText: String
	let isStepByStepEnabled: Bool
	let selectedExperts: Set<AIAdventExpert>

	var title: String {
		var enabledOptions: [String] = []

		if isStepByStepEnabled {
			enabledOptions.append("Пошаговое решение")
		}

		if !selectedExperts.isEmpty {
			enabledOptions.append("Группа экспертов")
		}

		return enabledOptions.isEmpty ? "Базовый запрос" : enabledOptions.joined(separator: " + ")
	}

	var prompt: String {
		var result = promptText.trimmingCharacters(in: .whitespacesAndNewlines)

		if isStepByStepEnabled {
			result += " - решай пошагово!"
		}

		if !selectedExperts.isEmpty {
			let experts = AIAdventExpert.allCases
				.filter { selectedExperts.contains($0) }
				.map { $0.title.lowercased() }
				.joined(separator: ", ")

			result += """


			Я хочу, чтобы ты использовал группу экспертов: \(experts). Получи решение от каждого выбранного эксперта.
			"""
		}

		return result
	}
}

@MainActor
final class AIAdventRequestViewModel: ObservableObject {
	@Published var apiKey: String = ""
	@Published var promptText: String = ""
	@Published var isBaseRequestSelected: Bool = true
	@Published var isStepByStepEnabled: Bool = false
	@Published var selectedExperts: Set<AIAdventExpert> = []
	@Published private(set) var isLoading: Bool = false
	@Published private(set) var errorText: String?

	var onResponseReceived: (@MainActor (String, String) -> Void)?

	private let networkClient: NetworkClient

	init(networkClient: NetworkClient) {
		self.networkClient = networkClient
	}

	func requestButtonTapped() async {
		let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
		let configuration = AIAdventRequestConfiguration(
			promptText: promptText,
			isStepByStepEnabled: isStepByStepEnabled,
			selectedExperts: selectedExperts
		)
		guard !key.isEmpty else {
			errorText = "Введите API key"
			return
		}

		guard !configuration.prompt.isEmpty else {
			errorText = "Введите промпт"
			return
		}

		isLoading = true
		errorText = nil

		do {
			let response = try await networkClient.makeData(
				from: OpenAIResponseRequest(
					apiKey: key,
					prompt: configuration.prompt,
					temperature: nil,
					topP: nil,
					maxOutputTokens: nil,
					stopSequences: nil,
					responseFormat: nil
				)
			)
			onResponseReceived?(response.text, configuration.title)
		} catch {
			errorText = error.localizedDescription
		}

		isLoading = false
	}

	func selectBaseRequest() {
		isBaseRequestSelected = true
		isStepByStepEnabled = false
		selectedExperts.removeAll()
	}

	func toggleStepByStep() {
		isStepByStepEnabled.toggle()
		updateBaseRequestSelection()
	}

	func toggleExpert(_ expert: AIAdventExpert) {
		if selectedExperts.contains(expert) {
			selectedExperts.remove(expert)
		} else {
			selectedExperts.insert(expert)
		}
		updateBaseRequestSelection()
	}

	private func updateBaseRequestSelection() {
		isBaseRequestSelected = !isStepByStepEnabled && selectedExperts.isEmpty
	}
}
