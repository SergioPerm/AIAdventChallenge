import Combine
import Foundation
import NetworkClient

enum AIAdventRequestOption: String, CaseIterable, Identifiable {
	case format
	case length
	case stop
	case lowTopP

	var id: String { rawValue }

	var title: String {
		switch self {
			case .format:
				return "Format"
			case .length:
				return "Length"
			case .stop:
				return "Stop"
			case .lowTopP:
				return "Low top_p"
		}
	}
}

struct AIAdventRequestConfiguration {
	let options: Set<AIAdventRequestOption>
	let stopSequence: String

	var title: String {
		guard !options.isEmpty else {
			return "Base"
		}
		return AIAdventRequestOption.allCases
			.filter { options.contains($0) }
			.map(\.title)
			.joined(separator: " + ")
	}

	var temperature: Double? {
		options.isEmpty ? 1 : 0.7
	}

	var topP: Double? {
		options.contains(.lowTopP) ? 0.3 : 1
	}

	var maxOutputTokens: Int? {
		options.contains(.length) ? 40 : nil
	}

	var stopSequences: [String]? {
		options.contains(.stop) ? [resolvedStopSequence] : nil
	}

	var responseFormat: OpenAIResponseFormat? {
		options.contains(.format) && !options.contains(.stop) ? .welcomeSchema : nil
	}

	func prompt(from basePrompt: String) -> String {
		var promptParts = [options.contains(.stop) ? stopPrompt : basePrompt]

		if options.contains(.format) && options.contains(.stop) {
			promptParts.append("""
			Response format:
			Title: <one short title>
			Bullets:
			- <first bullet>
			- <second bullet>
			""")
		}

		if options.contains(.length) {
			promptParts.append("Length limit: maximum 60 words.")
		}

		return promptParts.joined(separator: "\n\n")
	}

	private var stopPrompt: String {
		"""
		Write exactly three short sentences about the AI Advent Challenge.
		After the third sentence, write \(resolvedStopSequence) on a new line.
		Do not write anything after \(resolvedStopSequence).
		"""
	}

	private var resolvedStopSequence: String {
		let trimmedStopSequence = stopSequence.trimmingCharacters(in: .whitespacesAndNewlines)
		return trimmedStopSequence.isEmpty ? "END" : trimmedStopSequence
	}
}

@MainActor
final class AIAdventRequestViewModel: ObservableObject {
	@Published var apiKey: String = ""
	@Published var selectedOptions: Set<AIAdventRequestOption> = []
	@Published var stopSequence: String = "END"
	@Published private(set) var isLoading: Bool = false
	@Published private(set) var errorText: String?

	var onResponseReceived: (@MainActor (String, String) -> Void)?

	private let networkClient: NetworkClient
	private let prompt = "Create a concise welcome message for an AI Advent Challenge app. Keep it friendly and practical."

	init(networkClient: NetworkClient) {
		self.networkClient = networkClient
	}

	func requestButtonTapped() async {
		let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
		let configuration = AIAdventRequestConfiguration(
			options: selectedOptions,
			stopSequence: stopSequence
		)
		guard !key.isEmpty else {
			errorText = "API key is required"
			return
		}

		isLoading = true
		errorText = nil

		do {
			let response = try await networkClient.makeData(
				from: OpenAIResponseRequest(
					apiKey: key,
					prompt: configuration.prompt(from: prompt),
					temperature: configuration.temperature,
					topP: configuration.topP,
					maxOutputTokens: configuration.maxOutputTokens,
					stopSequences: configuration.stopSequences,
					responseFormat: configuration.responseFormat
				)
			)
			onResponseReceived?(response.text, configuration.title)
		} catch {
			errorText = error.localizedDescription
		}

		isLoading = false
	}

	func selectBaseMode() {
		selectedOptions.removeAll()
	}

	func toggleOption(_ option: AIAdventRequestOption) {
		if selectedOptions.contains(option) {
			selectedOptions.remove(option)
		} else {
			selectedOptions.insert(option)
		}
	}
}
