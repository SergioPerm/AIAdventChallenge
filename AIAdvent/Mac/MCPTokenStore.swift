import Foundation
import Security

protocol MCPTokenStoring {
	func loadToken() throws -> String?
	func storeToken(_ token: String) throws
}

struct KeychainMCPTokenStore: MCPTokenStoring {
	private let service = "com.sergiolechini.aiadvent.mac.mcp"
	private let account = "github-personal-access-token"

	func loadToken() throws -> String? {
		var query = baseQuery
		query[kSecReturnData as String] = true
		query[kSecMatchLimit as String] = kSecMatchLimitOne

		var result: CFTypeRef?
		let status = SecItemCopyMatching(query as CFDictionary, &result)

		switch status {
			case errSecSuccess:
				guard let data = result as? Data,
					  let token = String(data: data, encoding: .utf8) else {
					throw KeychainError.invalidData
				}
				return token
			case errSecItemNotFound:
				return nil
			default:
				throw KeychainError.status(status)
		}
	}

	func storeToken(_ token: String) throws {
		guard !token.isEmpty else {
			try deleteToken()
			return
		}

		guard let data = token.data(using: .utf8) else {
			throw KeychainError.invalidData
		}

		let attributes = [kSecValueData as String: data]
		let updateStatus = SecItemUpdate(
			baseQuery as CFDictionary,
			attributes as CFDictionary
		)

		switch updateStatus {
			case errSecSuccess:
				return
			case errSecItemNotFound:
				var item = baseQuery
				item[kSecValueData as String] = data
				let addStatus = SecItemAdd(item as CFDictionary, nil)
				guard addStatus == errSecSuccess else {
					throw KeychainError.status(addStatus)
				}
			default:
				throw KeychainError.status(updateStatus)
		}
	}

	private func deleteToken() throws {
		let status = SecItemDelete(baseQuery as CFDictionary)
		guard status == errSecSuccess || status == errSecItemNotFound else {
			throw KeychainError.status(status)
		}
	}

	private var baseQuery: [String: Any] {
		[
			kSecClass as String: kSecClassGenericPassword,
			kSecAttrService as String: service,
			kSecAttrAccount as String: account
		]
	}
}

private enum KeychainError: LocalizedError {
	case invalidData
	case status(OSStatus)

	var errorDescription: String? {
		switch self {
			case .invalidData:
				return "Keychain contains an invalid token"
			case .status(let status):
				return SecCopyErrorMessageString(status, nil) as String?
					?? "Keychain error (\(status))"
		}
	}
}
