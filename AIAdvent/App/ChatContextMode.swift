import Foundation

enum ChatContextMode: String, CaseIterable, Codable, Identifiable {
	case fullHistory
	case summarized

	var id: String { rawValue }

	var title: String {
		switch self {
			case .fullHistory:
				return "Full history"
			case .summarized:
				return "Summary + last 5"
		}
	}
}

struct ChatSummary: Codable, Equatable, Identifiable {
	let id: String
	let text: String
	let coveredMessageCount: Int
	let createdAt: Date
	let updatedAt: Date

	init(
		id: String = UUID().uuidString,
		text: String,
		coveredMessageCount: Int,
		createdAt: Date = Date(),
		updatedAt: Date = Date()
	) {
		self.id = id
		self.text = text
		self.coveredMessageCount = coveredMessageCount
		self.createdAt = createdAt
		self.updatedAt = updatedAt
	}
}
