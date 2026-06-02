//
//  File.swift
//  NetworkClient
//
//  Created by Сергей Лепинин on 19/03/2025.
//

import Foundation

extension JSONDecoder {
	func decode<T: Decodable>(from data: Data) throws -> T {
		do {
//			let testStr = String(data: data, encoding: .utf8)
//			print("Check string \(String(describing: testStr))")
			return try self.decode(T.self, from: data)
		} catch let DecodingError.dataCorrupted(context) {
			print(context)
			throw APIError.decoding
		} catch let DecodingError.keyNotFound(key, context) {
			print("Key '\(key)' not found:", context.debugDescription)
			print("codingPath:", context.codingPath)
			throw APIError.decoding
		} catch let DecodingError.valueNotFound(value, context) {
			print("Value '\(value)' not found:", context.debugDescription)
			print("codingPath:", context.codingPath)
			throw APIError.decoding
		} catch let DecodingError.typeMismatch(type, context) {
			print("Type '\(type)' mismatch:", context.debugDescription)
			print("codingPath:", context.codingPath)
			throw APIError.decoding
		} catch {
			print("error: ", error)
			throw APIError.decoding
		}
	}
}
