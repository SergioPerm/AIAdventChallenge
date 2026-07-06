import Foundation
import GRDB
import PersistentStore

final class ConversationTaskMemoryRepository {
	private let store: PersistentStore

	init(store: PersistentStore) {
		self.store = store
	}

	func fetch(branchID: String) throws -> ConversationTaskMemory? {
		try store.reader.read { db in
			try ConversationTaskMemoryRecord
				.fetchOne(db, key: branchID)
				.flatMap(ConversationTaskMemory.init(record:))
		}
	}

	func save(_ memory: ConversationTaskMemory) throws {
		try store.writer.write { db in
			try ConversationTaskMemoryRecord(memory: memory).save(db)
		}
	}

	func delete(branchID: String) throws {
		try store.writer.write { db in
			_ = try ConversationTaskMemoryRecord.deleteOne(db, key: branchID)
		}
	}

	func deleteAll() throws {
		try store.writer.write { db in
			_ = try ConversationTaskMemoryRecord.deleteAll(db)
		}
	}

	func copy(from sourceBranchID: String, to targetBranchID: String) throws {
		guard let source = try fetch(branchID: sourceBranchID) else { return }
		let copy = ConversationTaskMemory(
			branchID: targetBranchID,
			goal: source.goal,
			clarifications: source.clarifications,
			constraints: source.constraints,
			terms: source.terms,
			revision: source.revision,
			createdAt: Date(),
			updatedAt: Date()
		)
		try save(copy)
	}
}

private struct ConversationTaskMemoryRecord: Codable, FetchableRecord, PersistableRecord {
	static let databaseTableName = "conversation_task_memory"

	let branchID: String
	let goal: String
	let clarificationsJSON: String
	let constraintsJSON: String
	let termsJSON: String
	let revision: Int
	let createdAt: TimeInterval
	let updatedAt: TimeInterval

	init(memory: ConversationTaskMemory) throws {
		branchID = memory.branchID
		goal = memory.goal
		clarificationsJSON = try Self.encode(memory.clarifications)
		constraintsJSON = try Self.encode(memory.constraints)
		termsJSON = try Self.encode(memory.terms)
		revision = memory.revision
		createdAt = memory.createdAt.timeIntervalSince1970
		updatedAt = memory.updatedAt.timeIntervalSince1970
	}

	static func encode<T: Encodable>(_ value: T) throws -> String {
		let data = try JSONEncoder().encode(value)
		guard let string = String(data: data, encoding: .utf8) else {
			throw CocoaError(.fileWriteInapplicableStringEncoding)
		}
		return string
	}
}

private extension ConversationTaskMemory {
	init?(record: ConversationTaskMemoryRecord) {
		guard let clarifications = try? JSONDecoder().decode(
			[String].self,
			from: Data(record.clarificationsJSON.utf8)
		), let constraints = try? JSONDecoder().decode(
			[String].self,
			from: Data(record.constraintsJSON.utf8)
		), let terms = try? JSONDecoder().decode(
			[ConversationTerm].self,
			from: Data(record.termsJSON.utf8)
		) else {
			return nil
		}
		self.init(
			branchID: record.branchID,
			goal: record.goal,
			clarifications: clarifications,
			constraints: constraints,
			terms: terms,
			revision: record.revision,
			createdAt: Date(timeIntervalSince1970: record.createdAt),
			updatedAt: Date(timeIntervalSince1970: record.updatedAt)
		)
	}
}
