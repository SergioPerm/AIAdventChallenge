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

	func fetchUsageMetrics() throws -> [ChatUsageMetrics] {
		try store.reader.read { db in
			try ChatUsageMetricsRecord
				.order(Column("createdAt"), Column("id"))
				.fetchAll(db)
				.compactMap(ChatUsageMetrics.init(record:))
		}
	}

	func fetchSummary() throws -> ChatSummary? {
		try store.reader.read { db in
			try ChatSummaryRecord
				.order(Column("updatedAt").desc)
				.fetchOne(db)
				.flatMap(ChatSummary.init(record:))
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

	func saveSummary(_ summary: ChatSummary) throws {
		try store.writer.write { db in
			_ = try ChatSummaryRecord.deleteAll(db)
			try ChatSummaryRecord(summary: summary).insert(db)
		}
	}

	func deleteAll() throws {
		try store.writer.write { db in
			_ = try ChatMessageRecord.deleteAll(db)
			_ = try ChatUsageMetricsRecord.deleteAll(db)
			_ = try ChatSummaryRecord.deleteAll(db)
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

private struct ChatSummaryRecord: Codable, FetchableRecord, PersistableRecord {
	static let databaseTableName = "chat_summaries"

	let id: String
	let text: String
	let coveredMessageCount: Int
	let createdAt: TimeInterval
	let updatedAt: TimeInterval

	init(summary: ChatSummary) {
		id = summary.id
		text = summary.text
		coveredMessageCount = summary.coveredMessageCount
		createdAt = summary.createdAt.timeIntervalSince1970
		updatedAt = summary.updatedAt.timeIntervalSince1970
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

private extension ChatSummary {
	init?(record: ChatSummaryRecord) {
		self.init(
			id: record.id,
			text: record.text,
			coveredMessageCount: record.coveredMessageCount,
			createdAt: Date(timeIntervalSince1970: record.createdAt),
			updatedAt: Date(timeIntervalSince1970: record.updatedAt)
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
