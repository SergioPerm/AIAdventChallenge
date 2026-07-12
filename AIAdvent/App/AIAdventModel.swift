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
	case openAI

	var id: String { rawValue }

	var title: String {
		switch self {
			case .day26LocalLLM:
				return "Day 26 — Local LLM"
			case .day28OllamaRAG:
				return "Day 28 — Ollama + RAG"
			case .openAI:
				return "OpenAI"
		}
	}
}

extension AIAdventModel {
	struct Pricing {
		let input: Double
		let cachedInput: Double
		let output: Double
	}
}
