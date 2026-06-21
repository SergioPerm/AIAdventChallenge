//
//  File.swift
//  NetworkClient
//
//  Created by Сергей Лепинин on 19/03/2025.
//

import Foundation
import OrderedCollections

public enum HTTPMethod: String {
	case get = "GET"
	case post = "POST"
	case put = "PUT"
	case delete = "DELETE"
}

public protocol NetworkRequest {
	associatedtype ResultType: Decodable

	var path: String { get }
	var method: HTTPMethod { get }
	var params: OrderedDictionary<String, String>? { get }
	var headers: [String: String]? { get }
	var body: Data? { get }
	var timeoutInterval: TimeInterval { get }
}

public extension NetworkRequest {
	var params: OrderedDictionary<String, String>? { nil }
	var headers: [String: String]? { nil }
	var body: Data? { nil }
	var timeoutInterval: TimeInterval { 60 }
}
