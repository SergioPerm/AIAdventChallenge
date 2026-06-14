import Foundation

enum ChatMessageRole: String, Codable {
	case user
	case assistant
}

struct ChatMessage: Codable, Equatable, Identifiable {
	let id: String
	let role: ChatMessageRole
	let text: String
	let createdAt: Date

	init(
		id: String = UUID().uuidString,
		role: ChatMessageRole,
		text: String,
		createdAt: Date = Date()
	) {
		self.id = id
		self.role = role
		self.text = text
		self.createdAt = createdAt
	}
}
