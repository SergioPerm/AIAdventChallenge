import Foundation
import GRDB
import PersistentStore

final class MemoryRepository {
	private let store: PersistentStore

	init(store: PersistentStore) {
		self.store = store
	}

	func fetchEntries(layer: MemoryLayer, branchID: String?) throws -> [MemoryEntry] {
		try store.reader.read { db in
			try MemoryEntryRecord
				.filter(Column("layer") == layer.rawValue)
				.filter(scopeFilter(branchID: branchID))
				.order(Column("updatedAt").desc, Column("key"))
				.fetchAll(db)
				.compactMap(MemoryEntry.init(record:))
		}
	}

	func fetchRecentEvents(limit: Int = 30) throws -> [MemoryEvent] {
		try store.reader.read { db in
			try MemoryEventRecord
				.order(Column("createdAt").desc, Column("id"))
				.limit(limit)
				.fetchAll(db)
				.compactMap(MemoryEvent.init(record:))
		}
	}

	func fetchAssistantPromptSettings() throws -> AssistantPromptSettings {
		try store.reader.read { db in
			try AssistantPromptSettingsRecord
				.fetchOne(db, key: AssistantPromptSettingsRecord.defaultID)
				.map(AssistantPromptSettings.init(record:)) ?? AssistantPromptSettings()
		}
	}

	func saveAssistantPromptSettings(_ settings: AssistantPromptSettings) throws {
		try store.writer.write { db in
			try AssistantPromptSettingsRecord(settings: settings).save(db)
		}
	}

	func upsertEntry(_ entry: MemoryEntry) throws {
		try store.writer.write { db in
			let existing = try MemoryEntryRecord
				.filter(Column("layer") == entry.layer.rawValue)
				.filter(scopeFilter(branchID: entry.branchID))
				.filter(Column("key") == entry.key)
				.fetchOne(db)

			let record = MemoryEntryRecord(
				entry: entry,
				id: existing?.id ?? entry.id,
				createdAt: existing?.createdAt ?? entry.createdAt.timeIntervalSince1970
			)
			try record.save(db)
			try MemoryEventRecord(
				event: MemoryEvent(
					action: .upsert,
					layer: entry.layer,
					kind: entry.kind,
					key: entry.key,
					value: entry.value,
					branchID: entry.branchID
				)
			).insert(db)
		}
	}

	func deleteEntry(_ entry: MemoryEntry) throws {
		try store.writer.write { db in
			try MemoryEntryRecord.deleteOne(db, key: entry.id)
			try MemoryEventRecord(
				event: MemoryEvent(
					action: .delete,
					layer: entry.layer,
					kind: entry.kind,
					key: entry.key,
					value: entry.value,
					branchID: entry.branchID
				)
			).insert(db)
		}
	}

	func reset(layer: MemoryLayer, branchID: String?) throws {
		try store.writer.write { db in
			_ = try MemoryEntryRecord
				.filter(Column("layer") == layer.rawValue)
				.filter(scopeFilter(branchID: branchID))
				.deleteAll(db)
			try MemoryEventRecord(
				event: MemoryEvent(
					action: .reset,
					layer: layer,
					branchID: branchID
				)
			).insert(db)
		}
	}
}

private struct AssistantPromptSettingsRecord: Codable, FetchableRecord, PersistableRecord {
	static let databaseTableName = "assistant_prompt_settings"
	static let defaultID = "default"

	let id: String
	let systemInstructions: String
	let memoryInstructions: String
	let updatedAt: TimeInterval

	init(settings: AssistantPromptSettings) {
		id = Self.defaultID
		systemInstructions = settings.systemInstructions
		memoryInstructions = PromptBuilder.memoryUsageRules
		updatedAt = settings.updatedAt.timeIntervalSince1970
	}
}

private func scopeFilter(branchID: String?) -> SQLSpecificExpressible {
	if let branchID {
		return Column("branchID") == branchID
	}

	return Column("branchID") == nil
}

private struct MemoryEntryRecord: Codable, FetchableRecord, PersistableRecord {
	static let databaseTableName = "memory_entries"

	let id: String
	let layer: String
	let kind: String
	let key: String
	let value: String
	let branchID: String?
	let createdAt: TimeInterval
	let updatedAt: TimeInterval

	init(entry: MemoryEntry, id: String? = nil, createdAt: TimeInterval? = nil) {
		self.id = id ?? entry.id
		layer = entry.layer.rawValue
		kind = entry.kind.rawValue
		key = entry.key
		value = entry.value
		branchID = entry.branchID
		self.createdAt = createdAt ?? entry.createdAt.timeIntervalSince1970
		updatedAt = entry.updatedAt.timeIntervalSince1970
	}
}

private struct MemoryEventRecord: Codable, FetchableRecord, PersistableRecord {
	static let databaseTableName = "memory_events"

	let id: String
	let action: String
	let layer: String
	let kind: String?
	let key: String?
	let value: String?
	let branchID: String?
	let createdAt: TimeInterval

	init(event: MemoryEvent) {
		id = event.id
		action = event.action.rawValue
		layer = event.layer.rawValue
		kind = event.kind?.rawValue
		key = event.key
		value = event.value
		branchID = event.branchID
		createdAt = event.createdAt.timeIntervalSince1970
	}
}

private extension AssistantPromptSettings {
	init(record: AssistantPromptSettingsRecord) {
		self.init(
			systemInstructions: record.systemInstructions,
			updatedAt: Date(timeIntervalSince1970: record.updatedAt)
		)
	}
}

private extension MemoryEntry {
	init?(record: MemoryEntryRecord) {
		guard let layer = MemoryLayer(rawValue: record.layer),
			  let kind = MemoryEntryKind(rawValue: record.kind) else {
			return nil
		}

		self.init(
			id: record.id,
			layer: layer,
			kind: kind,
			key: record.key,
			value: record.value,
			branchID: record.branchID,
			createdAt: Date(timeIntervalSince1970: record.createdAt),
			updatedAt: Date(timeIntervalSince1970: record.updatedAt)
		)
	}
}

private extension MemoryEvent {
	init?(record: MemoryEventRecord) {
		guard let action = MemoryEventAction(rawValue: record.action),
			  let layer = MemoryLayer(rawValue: record.layer) else {
			return nil
		}

		let kind = record.kind.flatMap(MemoryEntryKind.init(rawValue:))
		self.init(
			id: record.id,
			action: action,
			layer: layer,
			kind: kind,
			key: record.key,
			value: record.value,
			branchID: record.branchID,
			createdAt: Date(timeIntervalSince1970: record.createdAt)
		)
	}
}
