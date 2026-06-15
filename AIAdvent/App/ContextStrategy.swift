import Foundation

enum ContextStrategy: String, CaseIterable, Codable, Identifiable {
	case slidingWindow
	case stickyFacts
	case branching

	var id: String { rawValue }

	var title: String {
		switch self {
			case .slidingWindow:
				return "Sliding Window"
			case .stickyFacts:
				return "Sticky Facts"
			case .branching:
				return "Branching"
		}
	}
}

struct StickyFact: Codable, Equatable, Identifiable {
	let key: String
	let value: String
	let updatedAt: Date

	var id: String { key }

	init(
		key: String,
		value: String,
		updatedAt: Date = Date()
	) {
		self.key = key
		self.value = value
		self.updatedAt = updatedAt
	}
}

struct ChatBranch: Codable, Equatable, Identifiable {
	static let mainID = "main"

	let id: String
	let title: String
	let checkpointMessageID: String?
	let parentBranchID: String?
	let createdAt: Date

	init(
		id: String = UUID().uuidString,
		title: String,
		checkpointMessageID: String? = nil,
		parentBranchID: String? = nil,
		createdAt: Date = Date()
	) {
		self.id = id
		self.title = title
		self.checkpointMessageID = checkpointMessageID
		self.parentBranchID = parentBranchID
		self.createdAt = createdAt
	}

	static var main: ChatBranch {
		ChatBranch(
			id: mainID,
			title: "Main"
		)
	}
}
