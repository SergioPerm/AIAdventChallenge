//
//  File.swift
//  NetworkClient
//
//  Created by Сергей Лепинин on 19/03/2025.
//

import Foundation

public enum APIError: Error, LocalizedError {
	case networkError(Error)
	case decoding
	case invalidUrl
	case invalidResponse
	case statusCode(Int, String?)

	public var errorDescription: String? {
		switch self {
			case .networkError(let error):
				return error.localizedDescription
			case .decoding:
				return "Failed to decode server response."
			case .invalidUrl:
				return "Invalid request URL."
			case .invalidResponse:
				return "Invalid server response."
			case .statusCode(let statusCode, let message):
				if let message, !message.isEmpty {
					return message
				}
				return "Request failed with status code \(statusCode)."
		}
	}
}
