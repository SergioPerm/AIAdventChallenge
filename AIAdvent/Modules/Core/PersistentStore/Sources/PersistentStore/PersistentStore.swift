import Foundation
import GRDB

public protocol PersistentStore: Sendable {
	var writer: any DatabaseWriter { get }
	var reader: any DatabaseReader { get }

	func migrateIfNeeded()
}

public final class StockPersistentStore: @unchecked Sendable {
	private let pool: DatabasePool

	public init(pool: DatabasePool) {
		self.pool = pool
	}
}

extension StockPersistentStore: PersistentStore {
	public static var dbPath: String {
		let path = NSSearchPathForDirectoriesInDomains(
			.documentDirectory,
			.userDomainMask,
			true
		).first!
		return "\(path)/db.sqlite3"
	}

	public var writer: any DatabaseWriter {
		pool
	}

	public var reader: any DatabaseReader {
		pool
	}

	public func migrateIfNeeded() {
		do {
			var migrator = DatabaseMigrator()
			migrator.registerMigration("createChatMessages") { db in
				try db.create(table: "chat_messages", ifNotExists: true) { table in
					table.column("id", .text).primaryKey()
					table.column("role", .text).notNull()
					table.column("text", .text).notNull()
					table.column("createdAt", .double).notNull()
				}
			}
			migrator.registerMigration("addBranchIDToChatMessages") { db in
				try db.alter(table: "chat_messages") { table in
					table.add(column: "branchID", .text).notNull().defaults(to: "main")
				}
			}
			migrator.registerMigration("createChatUsageMetrics") { db in
				try db.create(table: "chat_usage_metrics", ifNotExists: true) { table in
					table.column("id", .text).primaryKey()
					table.column("model", .text).notNull()
					table.column("inputTokens", .integer)
					table.column("cachedInputTokens", .integer)
					table.column("outputTokens", .integer)
					table.column("totalTokens", .integer)
					table.column("estimatedCost", .double)
					table.column("createdAt", .double).notNull()
				}
			}
			migrator.registerMigration("createChatSummaries") { db in
				try db.create(table: "chat_summaries", ifNotExists: true) { table in
					table.column("id", .text).primaryKey()
					table.column("text", .text).notNull()
					table.column("coveredMessageCount", .integer).notNull()
					table.column("createdAt", .double).notNull()
					table.column("updatedAt", .double).notNull()
				}
			}
			migrator.registerMigration("createStickyFactsAndBranches") { db in
				try db.create(table: "chat_facts", ifNotExists: true) { table in
					table.column("key", .text).primaryKey()
					table.column("value", .text).notNull()
					table.column("updatedAt", .double).notNull()
				}

				try db.create(table: "chat_branches", ifNotExists: true) { table in
					table.column("id", .text).primaryKey()
					table.column("title", .text).notNull()
					table.column("checkpointMessageID", .text)
					table.column("parentBranchID", .text)
					table.column("createdAt", .double).notNull()
				}
			}
			try migrator.migrate(pool)
		} catch {
			assertionFailure("DB migrate error: \(error)")
		}
	}
}
