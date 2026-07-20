import Foundation

struct AssistantPromptSettings: Codable, Equatable {
	static let defaultSystemInstructions = """
	You are AIAdvent, a helpful assistant.
	Use memory only as context, not as a replacement for the latest user request.
	If memory conflicts with the latest user request, follow the latest user request.
	"""

	var systemInstructions: String
	var updatedAt: Date

	init(
		systemInstructions: String = Self.defaultSystemInstructions,
		updatedAt: Date = Date()
	) {
		self.systemInstructions = systemInstructions
		self.updatedAt = updatedAt
	}
}

struct UserProfile: Codable, Equatable, Identifiable {
	static let developer = UserProfile(
		id: "developer",
		name: "Developer",
		persona: "iOS/macOS developer building an AI assistant.",
		responseStyle: "Short, technical, direct.",
		responseFormat: "Prefer bullet lists, concrete steps, and code-oriented examples.",
		rules: "Do not over-explain obvious details. Mention tradeoffs and risks when relevant.",
		techStack: "Swift, SwiftUI, GRDB, OpenAI API, macOS/iOS.",
		interests: "AI agents, memory layers, personalization, desktop adaptation.",
		createdAt: Date(timeIntervalSince1970: 0),
		updatedAt: Date(timeIntervalSince1970: 0)
	)
	static let beginner = UserProfile(
		id: "beginner",
		name: "Beginner",
		persona: "Beginner learning AI agents and app development.",
		responseStyle: "Friendly, simple, patient.",
		responseFormat: "Prefer step-by-step explanations with small examples.",
		rules: "Avoid jargon unless it is explained. Do not skip setup context.",
		techStack: "Swift, SwiftUI, OpenAI API.",
		interests: "Understanding how assistants remember and adapt.",
		createdAt: Date(timeIntervalSince1970: 0),
		updatedAt: Date(timeIntervalSince1970: 0)
	)

	let id: String
	var name: String
	var persona: String
	var responseStyle: String
	var responseFormat: String
	var rules: String
	var techStack: String
	var interests: String
	let createdAt: Date
	var updatedAt: Date

	init(
		id: String = UUID().uuidString,
		name: String,
		persona: String = "",
		responseStyle: String = "",
		responseFormat: String = "",
		rules: String = "",
		techStack: String = "",
		interests: String = "",
		createdAt: Date = Date(),
		updatedAt: Date = Date()
	) {
		self.id = id
		self.name = name
		self.persona = persona
		self.responseStyle = responseStyle
		self.responseFormat = responseFormat
		self.rules = rules
		self.techStack = techStack
		self.interests = interests
		self.createdAt = createdAt
		self.updatedAt = updatedAt
	}

	var promptText: String {
		let sections = [
			("Name", name),
			("Persona", persona),
			("Response style", responseStyle),
			("Response format", responseFormat),
			("Rules and constraints", rules),
			("Tech stack", techStack),
			("Interests", interests),
		]
			.map { title, value in
				let trimmedValue = value.trimmingCharacters(in: .whitespacesAndNewlines)
				return trimmedValue.isEmpty ? nil : "[\(title)]\n\(trimmedValue)"
			}
			.compactMap { $0 }

		guard !sections.isEmpty else {
			return ""
		}

		return """
		[User profile]
		\(sections.joined(separator: "\n\n"))
		"""
	}
}

enum MemoryLayer: String, Codable, CaseIterable, Identifiable {
	case shortTerm
	case working
	case longTerm

	var id: String { rawValue }

	var title: String {
		switch self {
			case .shortTerm:
				return "Short-term"
			case .working:
				return "Working"
			case .longTerm:
				return "Long-term"
		}
	}
}

enum MemoryEntryKind: String, Codable, CaseIterable, Identifiable {
	case profile
	case preference
	case constraint
	case task
	case decision
	case note
	case knowledge
	case summary

	var id: String { rawValue }

	var title: String {
		switch self {
			case .profile:
				return "Profile"
			case .preference:
				return "Preference"
			case .constraint:
				return "Constraint"
			case .task:
				return "Task"
			case .decision:
				return "Decision"
			case .note:
				return "Note"
			case .knowledge:
				return "Knowledge"
			case .summary:
				return "Summary"
		}
	}
}

struct MemoryEntry: Codable, Equatable, Identifiable {
	let id: String
	let layer: MemoryLayer
	let kind: MemoryEntryKind
	let key: String
	let value: String
	let branchID: String?
	let createdAt: Date
	let updatedAt: Date

	init(
		id: String = UUID().uuidString,
		layer: MemoryLayer,
		kind: MemoryEntryKind,
		key: String,
		value: String,
		branchID: String?,
		createdAt: Date = Date(),
		updatedAt: Date = Date()
	) {
		self.id = id
		self.layer = layer
		self.kind = kind
		self.key = key
		self.value = value
		self.branchID = branchID
		self.createdAt = createdAt
		self.updatedAt = updatedAt
	}
}

enum MemoryEventAction: String, Codable {
	case upsert
	case delete
	case reset
}

struct MemoryEvent: Codable, Equatable, Identifiable {
	let id: String
	let action: MemoryEventAction
	let layer: MemoryLayer
	let kind: MemoryEntryKind?
	let key: String?
	let value: String?
	let branchID: String?
	let createdAt: Date

	init(
		id: String = UUID().uuidString,
		action: MemoryEventAction,
		layer: MemoryLayer,
		kind: MemoryEntryKind? = nil,
		key: String? = nil,
		value: String? = nil,
		branchID: String? = nil,
		createdAt: Date = Date()
	) {
		self.id = id
		self.action = action
		self.layer = layer
		self.kind = kind
		self.key = key
		self.value = value
		self.branchID = branchID
		self.createdAt = createdAt
	}
}

struct MemoryLayerSettings: Equatable {
	var includeShortTermMemory = true
	var includeWorkingMemory = true
	var includeLongTermMemory = true

	func includes(_ layer: MemoryLayer) -> Bool {
		switch layer {
			case .shortTerm:
				return includeShortTermMemory
			case .working:
				return includeWorkingMemory
			case .longTerm:
				return includeLongTermMemory
		}
	}

	mutating func setIncluded(_ isIncluded: Bool, for layer: MemoryLayer) {
		switch layer {
			case .shortTerm:
				includeShortTermMemory = isIncluded
			case .working:
				includeWorkingMemory = isIncluded
			case .longTerm:
				includeLongTermMemory = isIncluded
		}
	}
}
