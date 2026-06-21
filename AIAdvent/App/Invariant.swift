import Foundation

enum InvariantCategory: String, Codable, CaseIterable, Identifiable {
	case architecture
	case technicalDecision
	case stackRestriction
	case businessRule
	case security
	case quality

	var id: String { rawValue }

	var title: String {
		switch self {
			case .architecture:
				return "Architecture"
			case .technicalDecision:
				return "Technical decision"
			case .stackRestriction:
				return "Stack restriction"
			case .businessRule:
				return "Business rule"
			case .security:
				return "Security"
			case .quality:
				return "Quality"
		}
	}
}

struct Invariant: Codable, Equatable, Identifiable {
	static let seedInvariants = [
		Invariant(
			id: "persistence-grdb-sqlite",
			title: "Persistence stack",
			category: .technicalDecision,
			rule: "Use GRDB and SQLite for local persistence. Do not propose Realm or Core Data for this project.",
			rationale: "The app already uses GRDB migrations and repositories.",
			isActive: true,
			createdAt: Date(timeIntervalSince1970: 0),
			updatedAt: Date(timeIntervalSince1970: 0)
		),
		Invariant(
			id: "memory-layers-separated",
			title: "Separated memory layers",
			category: .architecture,
			rule: "Keep short-term, working, long-term memory, profiles, task state, and invariants as separate concepts.",
			rationale: "The training tasks require explicit layers with visible responsibilities.",
			isActive: true,
			createdAt: Date(timeIntervalSince1970: 0),
			updatedAt: Date(timeIntervalSince1970: 0)
		),
		Invariant(
			id: "no-context-strategy-ui",
			title: "No ContextStrategy UI",
			category: .architecture,
			rule: "Do not reintroduce ContextStrategy or strategy pickers into UI or prompt assembly.",
			rationale: "Memory layers replaced the old strategy selector.",
			isActive: true,
			createdAt: Date(timeIntervalSince1970: 0),
			updatedAt: Date(timeIntervalSince1970: 0)
		),
	]

	let id: String
	var title: String
	var category: InvariantCategory
	var rule: String
	var rationale: String
	var isActive: Bool
	let createdAt: Date
	var updatedAt: Date

	init(
		id: String = UUID().uuidString,
		title: String,
		category: InvariantCategory,
		rule: String,
		rationale: String = "",
		isActive: Bool = true,
		createdAt: Date = Date(),
		updatedAt: Date = Date()
	) {
		self.id = id
		self.title = title
		self.category = category
		self.rule = rule
		self.rationale = rationale
		self.isActive = isActive
		self.createdAt = createdAt
		self.updatedAt = updatedAt
	}

	var promptLine: String {
		let rationaleText = rationale.trimmingCharacters(in: .whitespacesAndNewlines)
		let suffix = rationaleText.isEmpty ? "" : " Rationale: \(rationaleText)"
		return "- [\(category.title)] \(title): \(rule)\(suffix)"
	}
}
