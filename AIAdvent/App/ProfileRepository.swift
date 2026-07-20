import Foundation
import GRDB
import PersistentStore

final class ProfileRepository {
	private let store: PersistentStore

	init(store: PersistentStore) {
		self.store = store
	}

	func ensureDefaultProfiles() throws {
		try store.writer.write { db in
			let profilesCount = try UserProfileRecord.fetchCount(db)
			if profilesCount == 0 {
				try UserProfileRecord(profile: .developer).insert(db)
				try UserProfileRecord(profile: .beginner).insert(db)
			}

			if try ProfileSettingsRecord.fetchOne(db, key: ProfileSettingsRecord.defaultID) == nil {
				let activeProfileID = try UserProfileRecord
					.order(Column("name"))
					.fetchOne(db)?
					.id ?? UserProfile.developer.id
				try ProfileSettingsRecord(activeProfileID: activeProfileID).insert(db)
			}
		}
	}

	func fetchProfiles() throws -> [UserProfile] {
		try store.reader.read { db in
			try UserProfileRecord
				.order(Column("name"))
				.fetchAll(db)
				.map(UserProfile.init(record:))
		}
	}

	func fetchActiveProfile() throws -> UserProfile? {
		try store.reader.read { db in
			guard let activeProfileID = try ProfileSettingsRecord
				.fetchOne(db, key: ProfileSettingsRecord.defaultID)?
				.activeProfileID else {
				return nil
			}

			return try UserProfileRecord
				.fetchOne(db, key: activeProfileID)
				.map(UserProfile.init(record:))
		}
	}

	func saveProfile(_ profile: UserProfile) throws {
		try store.writer.write { db in
			var updatedProfile = profile
			updatedProfile.updatedAt = Date()
			try UserProfileRecord(profile: updatedProfile).save(db)
		}
	}

	func setActiveProfile(id: String) throws {
		try store.writer.write { db in
			guard try UserProfileRecord.fetchOne(db, key: id) != nil else {
				return
			}

			try ProfileSettingsRecord(activeProfileID: id).save(db)
		}
	}

	func deleteProfile(id: String) throws {
		try store.writer.write { db in
			let profilesCount = try UserProfileRecord.fetchCount(db)
			guard profilesCount > 1 else {
				return
			}

			try UserProfileRecord.deleteOne(db, key: id)

			let settings = try ProfileSettingsRecord.fetchOne(db, key: ProfileSettingsRecord.defaultID)
			if settings?.activeProfileID == id,
			   let nextProfileID = try UserProfileRecord.order(Column("name")).fetchOne(db)?.id {
				try ProfileSettingsRecord(activeProfileID: nextProfileID).save(db)
			}
		}
	}
}

private struct UserProfileRecord: Codable, FetchableRecord, PersistableRecord {
	static let databaseTableName = "user_profiles"

	let id: String
	let name: String
	let persona: String
	let responseStyle: String
	let responseFormat: String
	let rules: String
	let techStack: String
	let interests: String
	let createdAt: TimeInterval
	let updatedAt: TimeInterval

	init(profile: UserProfile) {
		id = profile.id
		name = profile.name
		persona = profile.persona
		responseStyle = profile.responseStyle
		responseFormat = profile.responseFormat
		rules = profile.rules
		techStack = profile.techStack
		interests = profile.interests
		createdAt = profile.createdAt.timeIntervalSince1970
		updatedAt = profile.updatedAt.timeIntervalSince1970
	}
}

private struct ProfileSettingsRecord: Codable, FetchableRecord, PersistableRecord {
	static let databaseTableName = "app_profile_settings"
	static let defaultID = "default"

	let id: String
	let activeProfileID: String
	let updatedAt: TimeInterval

	init(activeProfileID: String) {
		id = Self.defaultID
		self.activeProfileID = activeProfileID
		updatedAt = Date().timeIntervalSince1970
	}
}

private extension UserProfile {
	init(record: UserProfileRecord) {
		self.init(
			id: record.id,
			name: record.name,
			persona: record.persona,
			responseStyle: record.responseStyle,
			responseFormat: record.responseFormat,
			rules: record.rules,
			techStack: record.techStack,
			interests: record.interests,
			createdAt: Date(timeIntervalSince1970: record.createdAt),
			updatedAt: Date(timeIntervalSince1970: record.updatedAt)
		)
	}
}
