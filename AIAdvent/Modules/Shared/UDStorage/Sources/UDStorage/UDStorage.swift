// The Swift Programming Language
// https://docs.swift.org/swift-book

import Foundation


public protocol Storage {
	func set<T: Codable>(_ value: T, key: String) throws
	func get<T: Codable>(key: String) -> T?

	func removeValue(for key: String)
}

public final class UserDefaultsStorage: Storage {
	let storage: UserDefaults

	public convenience init(groupIdentifier: String? = nil) {
		if let groupIdentifier = groupIdentifier {
			let sharedDefaults = UserDefaults(suiteName: groupIdentifier)
			if sharedDefaults == nil {
				let message = "Can't initialize defaults with name: \(groupIdentifier)"
				assertionFailure(message)
			}
			self.init(sharedDefaults ?? .standard)
		} else {
			self.init(UserDefaults.standard)
		}
	}

	init(_ userDefaults: UserDefaults) {
		self.storage = userDefaults
	}

	public func get<T: Codable>(key: String) -> T? {
		guard T.self == URL.self else {
			do {
				return try storage.get(objectType: T.self, forKey: key)
			} catch {
				return nil
			}
		}

		return storage.url(forKey: key) as? T
	}

	public func set<T: Codable>(_ value: T, key: String) {
		if T.self == Bool.self, let boolValue = value as? Bool {
			storage.set(boolValue, forKey: key)
		} else if T.self == Double.self, let doubleValue = value as? Double {
			storage.set(doubleValue, forKey: key)
		} else if T.self == Float.self, let floatValue = value as? Float {
			storage.set(floatValue, forKey: key)
		} else if T.self == Int.self, let intValue = value as? Int {
			storage.set(intValue, forKey: key)
		} else if T.self == URL.self {
			storage.set(value as? URL, forKey: key)
		} else {
			storage.set(object: value, forKey: key)
		}
	}

	public func removeValue(for key: String) {
		storage.removeObject(forKey: key)
	}
}


extension UserDefaults {
	func set<T: Codable>(object: T, forKey: String) {
		do {
			let jsonData = try JSONEncoder().encode(object)
			set(jsonData, forKey: forKey)
		} catch {
			set(object, forKey: forKey)
		}
	}

	func get<T: Codable>(objectType: T.Type, forKey: String) throws -> T? {
		guard let result = value(forKey: forKey) else { return nil }
		if let result = (result as? Data) {
			return try JSONDecoder().decode(objectType, from: result)
		} else if (result as? T) != nil {
			return result as? T
		}
		return nil
	}
}
