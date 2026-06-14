import Foundation

enum AIAdventModel: String, CaseIterable, Codable, Identifiable {
	case simple = "gpt-5.4-mini"
	case balanced = "gpt-5.4"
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
		rawValue
	}

	var contextLimit: Int {
		270_000
	}

	var pricing: Pricing {
		switch self {
			case .simple:
				return Pricing(input: 0.75, cachedInput: 0.075, output: 4.50)
			case .balanced:
				return Pricing(input: 2.50, cachedInput: 0.25, output: 15.00)
			case .advanced:
				return Pricing(input: 5.00, cachedInput: 0.50, output: 30.00)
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
