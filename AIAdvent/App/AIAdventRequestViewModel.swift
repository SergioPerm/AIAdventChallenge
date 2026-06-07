import Combine
import Foundation
import NetworkClient

enum AIAdventModel: String, CaseIterable, Identifiable {
	case simple = "gpt-5.4-nano"
	case balanced = "gpt-5.4-mini"
	case advanced = "gpt-5.5"

	var id: String { rawValue }

	var title: String {
		switch self {
			case .simple:
				return "Simple"
			case .balanced:
				return "Balanced"
			case .advanced:
				return "Advanced"
		}
	}

	var subtitle: String {
		switch self {
			case .simple:
				return "gpt-5.4-nano"
			case .balanced:
				return "gpt-5.4-mini"
			case .advanced:
				return "gpt-5.5"
		}
	}

	var pricing: Pricing {
		switch self {
			case .simple:
				return Pricing(input: 0.20, cachedInput: 0.02, output: 1.25)
			case .balanced:
				return Pricing(input: 0.75, cachedInput: 0.075, output: 4.50)
			case .advanced:
				return Pricing(input: 5.00, cachedInput: 0.50, output: 30.00)
		}
	}

	struct Pricing {
		let input: Double
		let cachedInput: Double
		let output: Double
	}
}

struct AIAdventResponseMetrics {
	let responseTime: TimeInterval
	let inputTokens: Int?
	let cachedInputTokens: Int?
	let outputTokens: Int?
	let totalTokens: Int?
	let estimatedCost: Double?

	init(
		responseTime: TimeInterval,
		usage: OpenAIResponse.Usage?,
		model: AIAdventModel
	) {
		self.responseTime = responseTime
		inputTokens = usage?.inputTokens
		cachedInputTokens = usage?.cachedInputTokens
		outputTokens = usage?.outputTokens
		totalTokens = usage?.totalTokens

		if let inputTokens = usage?.inputTokens, let outputTokens = usage?.outputTokens {
			let cachedInputTokens = min(usage?.cachedInputTokens ?? 0, inputTokens)
			let uncachedInputTokens = max(inputTokens - cachedInputTokens, 0)
			let pricing = model.pricing
			estimatedCost = (
				Double(uncachedInputTokens) * pricing.input +
				Double(cachedInputTokens) * pricing.cachedInput +
				Double(outputTokens) * pricing.output
			) / 1_000_000
		} else {
			estimatedCost = nil
		}
	}
}

struct AIAdventResponseResult {
	let text: String
	let model: AIAdventModel
	let metrics: AIAdventResponseMetrics
}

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
		options.contains(.length) ? 60 : nil
	}

	var stopSequences: [String]? {
		options.contains(.stop) ? [resolvedStopSequence] : nil
	}

	var responseFormat: OpenAIResponseFormat? {
		options.contains(.format) ? .welcomeSchema : nil
	}

	func prompt(from basePrompt: String) -> String {
		var promptParts = [basePrompt]

		if options.contains(.length) {
			promptParts.append("Length limit: maximum 30 words.")
		}

		if options.contains(.stop) {
			promptParts.append("""
			Completion rule:
			After your final sentence, output \(resolvedStopSequence) on a new line.
			Do not write anything after \(resolvedStopSequence).
			""")
		}

		return promptParts.joined(separator: "\n\n")
	}

	private var resolvedStopSequence: String {
		let trimmedStopSequence = stopSequence.trimmingCharacters(in: .whitespacesAndNewlines)
		return trimmedStopSequence.isEmpty ? "END" : trimmedStopSequence
	}
}

@MainActor
final class AIAdventRequestViewModel: ObservableObject {
	@Published var apiKey: String = ""
	@Published var selectedModel: AIAdventModel = .simple
	@Published var prompt: String
	@Published private(set) var isLoading: Bool = false
	@Published private(set) var errorText: String?

	var onResponseReceived: (@MainActor (AIAdventResponseResult) -> Void)?

	private let networkClient: NetworkClient
	private let defaultPrompt = """
	Ты помогаешь оценить качество модели для приложения AI Advent Challenge.
	Составь практический 7-дневный мини-челлендж для iOS-разработчиков, которые учатся использовать AI API.

	Верни ответ на русском языке с такими точными разделами:
	1. Короткая концепция
	2. План по дням
	3. Критерии оценки
	4. Риски и как их снизить

	Держи общий объем ответа в пределах 250-350 слов. Сделай план достаточно конкретным, чтобы можно было сравнить ясность, структуру и пользу ответов разных моделей.
	"""

	init(networkClient: NetworkClient) {
		self.networkClient = networkClient
		prompt = defaultPrompt
	}

	func requestButtonTapped() async {
		let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
		let model = selectedModel
		let prompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
		guard !key.isEmpty else {
			errorText = "API key is required"
			return
		}
		guard !prompt.isEmpty else {
			errorText = "Prompt is required"
			return
		}

		isLoading = true
		errorText = nil

		do {
			let startTime = Date()
			let response = try await networkClient.makeData(
				from: OpenAIResponseRequest(
					apiKey: key,
					model: model.rawValue,
					prompt: prompt
				)
			)
			let metrics = AIAdventResponseMetrics(
				responseTime: Date().timeIntervalSince(startTime),
				usage: response.usage,
				model: model
			)
			onResponseReceived?(
				AIAdventResponseResult(
					text: response.text,
					model: model,
					metrics: metrics
				)
			)
		} catch {
			errorText = error.localizedDescription
		}

		isLoading = false
	}
}
