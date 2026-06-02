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
			try DatabaseMigrator().migrate(pool)
		} catch {
			assertionFailure("DB migrate error: \(error)")
		}
	}
}
