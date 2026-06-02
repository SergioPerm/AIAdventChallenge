import Combine
import Foundation
import NetworkClient

@MainActor
final class AIAdventRequestViewModel: ObservableObject {
	@Published var apiKey: String = ""
	@Published private(set) var isLoading: Bool = false
	@Published private(set) var errorText: String?

	var onResponseReceived: (@MainActor (String) -> Void)?

	private let networkClient: NetworkClient
	private let prompt = "Create a concise welcome message for an AI Advent Challenge app. Keep it friendly and practical."

	init(networkClient: NetworkClient) {
		self.networkClient = networkClient
	}

	func requestButtonTapped() async {
		let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
		guard !key.isEmpty else {
			errorText = "API key is required"
			return
		}

		isLoading = true
		errorText = nil

		do {
			let response = try await networkClient.makeData(
				from: OpenAIResponseRequest(
					apiKey: key,
					prompt: prompt
				)
			)
			onResponseReceived?(response.text)
		} catch {
			errorText = error.localizedDescription
		}

		isLoading = false
	}
}
