import Foundation

enum AIAdventModel: String, CaseIterable, Codable, Identifiable {
	case simple = "gpt-5.4-mini"
	case balanced = "gpt-5.4"
	case advanced = "gpt-5.5"
	case local = "local-ollama"

	var id: String { rawValue }

	var title: String {
		switch self {
			case .simple:
				return "Simple"
			case .balanced:
				return "Balanced"
			case .advanced:
				return "Advanced"
			case .local:
				return "Day 26"
		}
	}

	var subtitle: String {
		switch self {
			case .local:
				return "Ollama"
			default:
				return rawValue
		}
	}

	var contextLimit: Int {
		switch self {
			case .local:
				return 32_768
			default:
				return 270_000
		}
	}

	var pricing: Pricing {
		switch self {
			case .simple:
				return Pricing(input: 0.75, cachedInput: 0.075, output: 4.50)
			case .balanced:
				return Pricing(input: 2.50, cachedInput: 0.25, output: 15.00)
			case .advanced:
				return Pricing(input: 5.00, cachedInput: 0.50, output: 30.00)
			case .local:
				return Pricing(input: 0, cachedInput: 0, output: 0)
		}
	}
}

enum LLMProvider: String, CaseIterable, Codable, Identifiable {
	case ollama
	case openAI

	var id: String { rawValue }

	var title: String {
		switch self {
			case .ollama:
				return "Ollama"
			case .openAI:
				return "OpenAI"
		}
	}
}

enum ChatMode: String, CaseIterable, Codable, Identifiable {
	case day26LocalLLM
	case day28OllamaRAG
	case day29OptimizedLocalLLM
	case day31DeveloperAssistant
	case day32LocalPRReview
	case day33UserSupportAssistant
	case day34ProjectFileAssistant
	case day35ReleaseReadinessAssistant
	case openAI

	var id: String { rawValue }

	var title: String {
		switch self {
			case .day26LocalLLM:
				return "Day 26 — Local LLM"
			case .day28OllamaRAG:
				return "Day 28 — Ollama + RAG"
			case .day29OptimizedLocalLLM:
				return "Day 29 — Optimized Local LLM"
			case .day31DeveloperAssistant:
				return "Day 31 — Developer Assistant"
			case .day32LocalPRReview:
				return "Day 32 — AI PR Review"
			case .day33UserSupportAssistant:
				return "Day 33 — User Support Assistant"
			case .day34ProjectFileAssistant:
				return "Day 34 — Project File Assistant"
			case .day35ReleaseReadinessAssistant:
				return "Day 35 — Release Readiness"
			case .openAI:
				return "OpenAI"
		}
	}
}

enum OllamaOptimizationProfile: String, CaseIterable, Codable, Identifiable {
	case baseline
	case recommendedRAG
	case control

	var id: String { rawValue }

	var title: String {
		switch self {
			case .baseline:
				return "Baseline · Q4_K_M"
			case .recommendedRAG:
				return "Recommended RAG"
			case .control:
				return "Control · larger context"
		}
	}

	var settings: OllamaGenerationOptions {
		switch self {
			case .baseline:
				return OllamaGenerationOptions(
					temperature: 0.6,
					maxTokens: 768,
					contextWindow: 4096,
					topK: 20,
					topP: 0.95,
					repeatPenalty: 1.0,
					seed: nil,
					thinkingEnabled: true
				)
			case .recommendedRAG:
				return OllamaGenerationOptions(
					temperature: 0.1,
					maxTokens: 384,
					contextWindow: 8192,
					topK: 20,
					topP: 0.90,
					repeatPenalty: 1.05,
					seed: 42,
					thinkingEnabled: false
				)
			case .control:
				return OllamaGenerationOptions(
					temperature: 0.1,
					maxTokens: 768,
					contextWindow: 16_384,
					topK: 20,
					topP: 0.90,
					repeatPenalty: 1.05,
					seed: 42,
					thinkingEnabled: false
				)
		}
	}
}

struct OllamaGenerationOptions: Codable, Equatable, Sendable {
	let temperature: Double
	let maxTokens: Int
	let contextWindow: Int
	let topK: Int
	let topP: Double
	let repeatPenalty: Double
	let seed: Int?
	let thinkingEnabled: Bool
}

extension AIAdventModel {
	struct Pricing {
		let input: Double
		let cachedInput: Double
		let output: Double
	}
}
