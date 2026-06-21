import Foundation
import GRDB
import PersistentStore

final class InvariantRepository {
	private let store: PersistentStore

	init(store: PersistentStore) {
		self.store = store
	}

	func ensureDefaultInvariants() throws {
		try store.writer.write { db in
			let count = try InvariantRecord.fetchCount(db)
			guard count == 0 else {
				return
			}

			for invariant in Invariant.seedInvariants {
				try InvariantRecord(invariant: invariant).insert(db)
			}
		}
	}

	func fetchInvariants() throws -> [Invariant] {
		try store.reader.read { db in
			try InvariantRecord
				.order(Column("category"), Column("title"))
				.fetchAll(db)
				.compactMap(Invariant.init(record:))
		}
	}

	func fetchActiveInvariants() throws -> [Invariant] {
		try store.reader.read { db in
			try InvariantRecord
				.filter(Column("isActive") == true)
				.order(Column("category"), Column("title"))
				.fetchAll(db)
				.compactMap(Invariant.init(record:))
		}
	}

	func saveInvariant(_ invariant: Invariant) throws {
		try store.writer.write { db in
			var updatedInvariant = invariant
			updatedInvariant.updatedAt = Date()
			try InvariantRecord(invariant: updatedInvariant).save(db)
		}
	}

	func deleteInvariant(_ invariant: Invariant) throws {
		try store.writer.write { db in
			_ = try InvariantRecord.deleteOne(db, key: invariant.id)
		}
	}

	func setInvariant(_ invariant: Invariant, isActive: Bool) throws {
		var updatedInvariant = invariant
		updatedInvariant.isActive = isActive
		try saveInvariant(updatedInvariant)
	}
}

private struct InvariantRecord: Codable, FetchableRecord, PersistableRecord {
	static let databaseTableName = "assistant_invariants"

	let id: String
	let title: String
	let category: String
	let rule: String
	let rationale: String
	let isActive: Bool
	let createdAt: TimeInterval
	let updatedAt: TimeInterval

	init(invariant: Invariant) {
		id = invariant.id
		title = invariant.title
		category = invariant.category.rawValue
		rule = invariant.rule
		rationale = invariant.rationale
		isActive = invariant.isActive
		createdAt = invariant.createdAt.timeIntervalSince1970
		updatedAt = invariant.updatedAt.timeIntervalSince1970
	}
}

private extension Invariant {
	init?(record: InvariantRecord) {
		guard let category = InvariantCategory(rawValue: record.category) else {
			return nil
		}

		self.init(
			id: record.id,
			title: record.title,
			category: category,
			rule: record.rule,
			rationale: record.rationale,
			isActive: record.isActive,
			createdAt: Date(timeIntervalSince1970: record.createdAt),
			updatedAt: Date(timeIntervalSince1970: record.updatedAt)
		)
	}
}
