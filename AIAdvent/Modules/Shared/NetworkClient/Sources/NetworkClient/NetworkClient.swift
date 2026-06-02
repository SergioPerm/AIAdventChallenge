//
//  File.swift
//  NetworkClient
//
//  Created by Сергей Лепинин on 19/03/2025.
//

import Foundation

public final class NetworkClient {
	private let downloader: any DataDownloader
	private let requestMaker: RequestMaker

	private lazy var decoder: JSONDecoder = {
		let aDecoder = JSONDecoder()
		aDecoder.dateDecodingStrategy = .millisecondsSince1970
		return aDecoder
	}()

	public init(
		downloader: any DataDownloader,
		requestMaker: RequestMaker
	) {
		self.downloader = downloader
		self.requestMaker = requestMaker
	}
}

extension NetworkClient {
	@discardableResult
	public func data(from endpoint: any NetworkRequest) async throws -> Data {
		let request = try requestMaker.makeRequest(from: endpoint)
		return try await downloader.httpData(for: request)
	}

	public func data<T: Decodable>(from endpoint: any NetworkRequest) async throws -> T {
		let request = try requestMaker.makeRequest(from: endpoint)
		let data = try await downloader.httpData(for: request)
		return try decoder.decode(from: data)
	}

	public func makeData<R: NetworkRequest>(from request: R) async throws -> R.ResultType {
		let urlRequest = try requestMaker.makeRequest(from: request)
		let data = try await downloader.httpData(for: urlRequest)
		return try decoder.decode(from: data)
	}
}
