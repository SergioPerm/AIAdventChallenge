import Foundation

struct ChatBranch: Codable, Equatable, Identifiable {
	static let mainID = "main"
	static let main = ChatBranch(
		id: mainID,
		title: "Main",
		checkpointMessageID: nil,
		parentBranchID: nil,
		createdAt: Date(timeIntervalSince1970: 0)
	)

	let id: String
	let title: String
	let checkpointMessageID: String?
	let parentBranchID: String?
	let createdAt: Date

	init(
		id: String = UUID().uuidString,
		title: String,
		checkpointMessageID: String?,
		parentBranchID: String?,
		createdAt: Date = Date()
	) {
		self.id = id
		self.title = title
		self.checkpointMessageID = checkpointMessageID
		self.parentBranchID = parentBranchID
		self.createdAt = createdAt
	}
}
