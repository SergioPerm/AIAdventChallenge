import Foundation
import GRDB
import PersistentStore

final class ChatHistoryRepository {
	private let store: PersistentStore

	init(store: PersistentStore) {
		self.store = store
	}

	func fetchMessages(branchID: String = ChatBranch.mainID) throws -> [ChatMessage] {
		try store.reader.read { db in
			try ChatMessageRecord
				.filter(Column("branchID") == branchID)
				.order(Column("createdAt"), Column("id"))
				.fetchAll(db)
				.compactMap(ChatMessage.init(record:))
		}
	}

	func fetchUsageMetrics() throws -> [ChatUsageMetrics] {
		try store.reader.read { db in
			try ChatUsageMetricsRecord
				.order(Column("createdAt"), Column("id"))
				.fetchAll(db)
				.compactMap(ChatUsageMetrics.init(record:))
		}
	}

	func fetchFacts() throws -> [StickyFact] {
		try store.reader.read { db in
			try StickyFactRecord
				.order(Column("key"))
				.fetchAll(db)
				.map(StickyFact.init(record:))
		}
	}

	func fetchBranches() throws -> [ChatBranch] {
		try store.reader.read { db in
			let branches = try ChatBranchRecord
				.order(Column("createdAt"), Column("id"))
				.fetchAll(db)
				.map(ChatBranch.init(record:))

			return branches.isEmpty ? [.main] : branches
		}
	}

	func ensureMainBranch() throws {
		try store.writer.write { db in
			if try ChatBranchRecord.fetchOne(db, key: ChatBranch.mainID) == nil {
				try ChatBranchRecord(branch: .main).insert(db)
			}
		}
	}

	func saveMessage(_ message: ChatMessage) throws {
		try store.writer.write { db in
			try ChatMessageRecord(message: message).insert(db)
		}
	}

	func saveUsageMetrics(_ metrics: ChatUsageMetrics) throws {
		try store.writer.write { db in
			try ChatUsageMetricsRecord(metrics: metrics).insert(db)
		}
	}

	func saveFacts(_ facts: [StickyFact]) throws {
		try store.writer.write { db in
			for fact in facts {
				try StickyFactRecord(fact: fact).save(db)
			}
		}
	}

	func saveBranch(_ branch: ChatBranch) throws {
		try store.writer.write { db in
			try ChatBranchRecord(branch: branch).save(db)
		}
	}

	func createBranch(
		_ branch: ChatBranch,
		from sourceBranchID: String,
		through checkpointMessageID: String
	) throws {
		try store.writer.write { db in
			try ChatBranchRecord(branch: branch).save(db)
			let sourceRecords = try ChatMessageRecord
				.filter(Column("branchID") == sourceBranchID)
				.order(Column("createdAt"), Column("id"))
				.fetchAll(db)

			for record in sourceRecords {
				let copiedRecord = record.copy(
					id: UUID().uuidString,
					branchID: branch.id
				)
				try copiedRecord.insert(db)

				if record.id == checkpointMessageID {
					break
				}
			}
		}
	}

	func deleteAll() throws {
		try store.writer.write { db in
			_ = try ChatMessageRecord.deleteAll(db)
			_ = try ChatUsageMetricsRecord.deleteAll(db)
			try db.execute(sql: "DELETE FROM chat_summaries")
			_ = try StickyFactRecord.deleteAll(db)
			_ = try ChatBranchRecord.deleteAll(db)
		}
	}
}

private struct ChatMessageRecord: Codable, FetchableRecord, PersistableRecord {
	static let databaseTableName = "chat_messages"

	let id: String
	let role: String
	let text: String
	let branchID: String
	let createdAt: TimeInterval

	init(message: ChatMessage) {
		id = message.id
		role = message.role.rawValue
		text = message.text
		branchID = message.branchID
		createdAt = message.createdAt.timeIntervalSince1970
	}

	func copy(id: String, branchID: String) -> ChatMessageRecord {
		ChatMessageRecord(
			id: id,
			role: role,
			text: text,
			branchID: branchID,
			createdAt: createdAt
		)
	}

	private init(
		id: String,
		role: String,
		text: String,
		branchID: String,
		createdAt: TimeInterval
	) {
		self.id = id
		self.role = role
		self.text = text
		self.branchID = branchID
		self.createdAt = createdAt
	}
}

private struct ChatUsageMetricsRecord: Codable, FetchableRecord, PersistableRecord {
	static let databaseTableName = "chat_usage_metrics"

	let id: String
	let model: String
	let inputTokens: Int?
	let cachedInputTokens: Int?
	let outputTokens: Int?
	let totalTokens: Int?
	let estimatedCost: Double?
	let createdAt: TimeInterval

	init(metrics: ChatUsageMetrics) {
		id = metrics.id
		model = metrics.model.rawValue
		inputTokens = metrics.inputTokens
		cachedInputTokens = metrics.cachedInputTokens
		outputTokens = metrics.outputTokens
		totalTokens = metrics.totalTokens
		estimatedCost = metrics.estimatedCost
		createdAt = metrics.createdAt.timeIntervalSince1970
	}
}

private struct StickyFactRecord: Codable, FetchableRecord, PersistableRecord {
	static let databaseTableName = "chat_facts"

	let key: String
	let value: String
	let updatedAt: TimeInterval

	init(fact: StickyFact) {
		key = fact.key
		value = fact.value
		updatedAt = fact.updatedAt.timeIntervalSince1970
	}
}

private struct ChatBranchRecord: Codable, FetchableRecord, PersistableRecord {
	static let databaseTableName = "chat_branches"

	let id: String
	let title: String
	let checkpointMessageID: String?
	let parentBranchID: String?
	let createdAt: TimeInterval

	init(branch: ChatBranch) {
		id = branch.id
		title = branch.title
		checkpointMessageID = branch.checkpointMessageID
		parentBranchID = branch.parentBranchID
		createdAt = branch.createdAt.timeIntervalSince1970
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
			branchID: record.branchID,
			createdAt: Date(timeIntervalSince1970: record.createdAt)
		)
	}
}

private extension StickyFact {
	init(record: StickyFactRecord) {
		self.init(
			key: record.key,
			value: record.value,
			updatedAt: Date(timeIntervalSince1970: record.updatedAt)
		)
	}
}

private extension ChatBranch {
	init(record: ChatBranchRecord) {
		self.init(
			id: record.id,
			title: record.title,
			checkpointMessageID: record.checkpointMessageID,
			parentBranchID: record.parentBranchID,
			createdAt: Date(timeIntervalSince1970: record.createdAt)
		)
	}
}

private extension ChatUsageMetrics {
	init?(record: ChatUsageMetricsRecord) {
		guard let model = AIAdventModel(rawValue: record.model) else {
			return nil
		}

		self.init(
			id: record.id,
			model: model,
			inputTokens: record.inputTokens,
			cachedInputTokens: record.cachedInputTokens,
			outputTokens: record.outputTokens,
			totalTokens: record.totalTokens,
			estimatedCost: record.estimatedCost,
			createdAt: Date(timeIntervalSince1970: record.createdAt)
		)
	}
}
