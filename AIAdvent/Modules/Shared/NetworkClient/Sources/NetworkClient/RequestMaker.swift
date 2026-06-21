//
//  File.swift
//  NetworkClient
//
//  Created by Сергей Лепинин on 19/03/2025.
//

import Foundation

public final class RequestMaker {
	private let host: String

	public init(host: String) {
		self.host = host
	}
	
	public func makeRequest(from networkRequest: any NetworkRequest) throws -> URLRequest {
		let url = try makeUrl(from: networkRequest)
		var request = URLRequest(url: url)
		request.httpMethod = networkRequest.method.rawValue
		request.timeoutInterval = networkRequest.timeoutInterval
		networkRequest.headers?.forEach {
			request.setValue($0.value, forHTTPHeaderField: $0.key)
		}
		request.httpBody = networkRequest.body

		return request
	}

	private func makeUrl(from networkRequest: any NetworkRequest) throws -> URL {
		var components = URLComponents()
		components.scheme = "https"
		components.host = host
		components.path = networkRequest.path

		if let params = networkRequest.params, networkRequest.method == .get {
			var queryItems: [URLQueryItem] = []
			params.forEach {
				queryItems.append(.init(name: $0.key, value: $0.value))
			}
			components.queryItems = queryItems
		}

		guard let url = components.url else {
			throw APIError.invalidUrl
		}
		return url
	}
}
