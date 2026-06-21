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
