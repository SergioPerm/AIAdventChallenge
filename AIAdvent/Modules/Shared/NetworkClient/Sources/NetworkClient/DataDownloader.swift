//
//  File.swift
//  NetworkClient
//
//  Created by Сергей Лепинин on 19/03/2025.
//

import Foundation

public protocol DataDownloader {
	func httpData(for request: URLRequest) async throws -> Data
}

extension URLSession: DataDownloader {
	public func httpData(for request: URLRequest) async throws -> Data {
		let (data, response) = try await self.data(for: request)
		guard let httpResponse = response as? HTTPURLResponse else {
			throw APIError.invalidResponse
		}

		switch httpResponse.statusCode {
			case 200 ... 299:
				return data
			default:
				throw APIError.statusCode(
					httpResponse.statusCode,
					Self.errorMessage(from: data)
				)
		}
	}

	private static func errorMessage(from data: Data) -> String? {
		if let openAIError = try? JSONDecoder().decode(OpenAIErrorResponse.self, from: data) {
			return openAIError.error.message
		}
		return String(data: data, encoding: .utf8)
	}
}

private struct OpenAIErrorResponse: Decodable {
	let error: ErrorBody

	struct ErrorBody: Decodable {
		let message: String
	}
}
