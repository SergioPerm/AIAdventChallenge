import Foundation
import GRDB
import PersistentStore

final class ChatHistoryRepository {
	private let store: PersistentStore

	init(store: PersistentStore) {
		self.store = store
	}

	func fetchMessages() throws -> [ChatMessage] {
		try store.reader.read { db in
			try ChatMessageRecord
				.order(Column("createdAt"), Column("id"))
				.fetchAll(db)
				.compactMap(ChatMessage.init(record:))
		}
	}

	func saveMessage(_ message: ChatMessage) throws {
		try store.writer.write { db in
			try ChatMessageRecord(message: message).insert(db)
		}
	}

	func deleteAll() throws {
		try store.writer.write { db in
			_ = try ChatMessageRecord.deleteAll(db)
		}
	}
}

private struct ChatMessageRecord: Codable, FetchableRecord, PersistableRecord {
	static let databaseTableName = "chat_messages"

	let id: String
	let role: String
	let text: String
	let createdAt: TimeInterval

	init(message: ChatMessage) {
		id = message.id
		role = message.role.rawValue
		text = message.text
		createdAt = message.createdAt.timeIntervalSince1970
	}
}

private extension ChatMessage {
	init?(record: ChatMessageRecord) {
		guard let role = ChatMessageRole(rawValue: record.role) else {
			return nil
		}

		self.init(
			id: record.id,
			role: role,
			text: record.text,
			createdAt: Date(timeIntervalSince1970: record.createdAt)
		)
	}
}
