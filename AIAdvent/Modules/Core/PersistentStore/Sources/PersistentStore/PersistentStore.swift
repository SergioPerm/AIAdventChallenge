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
			migrator.registerMigration("createMemoryLayers") { db in
				try db.create(table: "memory_entries", ifNotExists: true) { table in
					table.column("id", .text).primaryKey()
					table.column("layer", .text).notNull()
					table.column("kind", .text).notNull()
					table.column("key", .text).notNull()
					table.column("value", .text).notNull()
					table.column("branchID", .text)
					table.column("createdAt", .double).notNull()
					table.column("updatedAt", .double).notNull()
				}

				try db.create(index: "memory_entries_scope_key", on: "memory_entries", columns: [
					"layer",
					"branchID",
					"key",
				])

				try db.create(table: "memory_events", ifNotExists: true) { table in
					table.column("id", .text).primaryKey()
					table.column("action", .text).notNull()
					table.column("layer", .text).notNull()
					table.column("kind", .text)
					table.column("key", .text)
					table.column("value", .text)
					table.column("branchID", .text)
					table.column("createdAt", .double).notNull()
				}

				try db.create(index: "memory_events_createdAt", on: "memory_events", columns: [
					"createdAt",
				])

				let now = Date().timeIntervalSince1970
				let facts = try Row.fetchAll(db, sql: "SELECT key, value, updatedAt FROM chat_facts")
				for fact in facts {
					let key: String = fact["key"]
					let value: String = fact["value"]
					let updatedAt: Double = fact["updatedAt"]

					try db.execute(
						sql: """
						INSERT OR IGNORE INTO memory_entries
						(id, layer, kind, key, value, branchID, createdAt, updatedAt)
						VALUES (?, ?, ?, ?, ?, NULL, ?, ?)
						""",
						arguments: [
							UUID().uuidString,
							"longTerm",
							"knowledge",
							key,
							value,
							updatedAt,
							updatedAt,
						]
					)
				}

				try db.execute(
					sql: """
					INSERT INTO memory_events
					(id, action, layer, kind, key, value, branchID, createdAt)
					VALUES (?, ?, ?, ?, ?, ?, NULL, ?)
					""",
					arguments: [
						UUID().uuidString,
						"upsert",
						"longTerm",
						"knowledge",
						"migration",
						"Imported existing sticky facts into long-term memory",
						now,
					]
				)
			}
			migrator.registerMigration("createAssistantPromptSettings") { db in
				try db.create(table: "assistant_prompt_settings", ifNotExists: true) { table in
					table.column("id", .text).primaryKey()
					table.column("systemInstructions", .text).notNull()
					table.column("memoryInstructions", .text).notNull()
					table.column("updatedAt", .double).notNull()
				}

				try db.execute(
					sql: """
					INSERT OR IGNORE INTO assistant_prompt_settings
					(id, systemInstructions, memoryInstructions, updatedAt)
					VALUES (?, ?, ?, ?)
					""",
					arguments: [
						"default",
						"""
						You are AIAdvent, a helpful assistant.
						Use memory only as context, not as a replacement for the latest user request.
						If memory conflicts with the latest user request, follow the latest user request.
						""",
						"""
						Memory is split into explicit layers:
						- Short-term memory contains the current dialog state.
						- Working memory contains data for the current task.
						- Long-term memory contains profile, preferences, decisions, and durable knowledge.
						Use only the memory records provided in the prompt. Do not invent missing memory.
						""",
						Date().timeIntervalSince1970,
					]
				)
			}
			migrator.registerMigration("createUserProfiles") { db in
				try db.create(table: "user_profiles", ifNotExists: true) { table in
					table.column("id", .text).primaryKey()
					table.column("name", .text).notNull()
					table.column("persona", .text).notNull()
					table.column("responseStyle", .text).notNull()
					table.column("responseFormat", .text).notNull()
					table.column("rules", .text).notNull()
					table.column("techStack", .text).notNull()
					table.column("interests", .text).notNull()
					table.column("createdAt", .double).notNull()
					table.column("updatedAt", .double).notNull()
				}

				try db.create(table: "app_profile_settings", ifNotExists: true) { table in
					table.column("id", .text).primaryKey()
					table.column("activeProfileID", .text).notNull()
					table.column("updatedAt", .double).notNull()
				}
			}
			migrator.registerMigration("createTaskStates") { db in
				try db.create(table: "task_states", ifNotExists: true) { table in
					table.column("id", .text).primaryKey()
					table.column("userRequest", .text).notNull()
					table.column("stage", .text).notNull()
					table.column("currentStep", .text).notNull()
					table.column("expectedAction", .text).notNull()
					table.column("notes", .text).notNull()
					table.column("isPaused", .boolean).notNull()
					table.column("isCompleted", .boolean).notNull()
					table.column("createdAt", .double).notNull()
					table.column("updatedAt", .double).notNull()
				}

				try db.create(index: "task_states_updatedAt", on: "task_states", columns: [
					"updatedAt",
				])
			}
			migrator.registerMigration("createAssistantInvariants") { db in
				try db.create(table: "assistant_invariants", ifNotExists: true) { table in
					table.column("id", .text).primaryKey()
					table.column("title", .text).notNull()
					table.column("category", .text).notNull()
					table.column("rule", .text).notNull()
					table.column("rationale", .text).notNull()
					table.column("isActive", .boolean).notNull()
					table.column("createdAt", .double).notNull()
					table.column("updatedAt", .double).notNull()
				}

				try db.create(index: "assistant_invariants_active", on: "assistant_invariants", columns: [
					"isActive",
					"category",
					"title",
				])
			}
			migrator.registerMigration("createConversationTaskMemory") { db in
				try db.create(table: "conversation_task_memory", ifNotExists: true) { table in
					table.column("branchID", .text).primaryKey()
					table.column("goal", .text).notNull()
					table.column("clarificationsJSON", .text).notNull()
					table.column("constraintsJSON", .text).notNull()
					table.column("termsJSON", .text).notNull()
					table.column("revision", .integer).notNull()
					table.column("createdAt", .double).notNull()
					table.column("updatedAt", .double).notNull()
				}
			}
			try migrator.migrate(pool)
		} catch {
			assertionFailure("DB migrate error: \(error)")
		}
	}
}
