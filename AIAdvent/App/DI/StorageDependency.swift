import DITranquillity
import GRDB
import PersistentStore
import Utils

final class StorageDependency: DIPart {
	static func load(container: DIContainer) {
		do {
			let dbPool = try DatabasePool(
				path: StockPersistentStore.dbPath,
				configuration: Configuration()
			)

			container.register(FileStorage.init)
				.lifetime(.perRun(.strong))

			container.register {
				StockPersistentStore(pool: dbPool)
			}
			.as(PersistentStore.self)
			.lifetime(.perRun(.strong))
		} catch {
			assertionFailure("Storage dependency error: \(error)")
		}
	}
}
