import Combine
import Foundation
import NetworkClient

@MainActor
final class AIAdventRequestViewModel: ObservableObject {
	@Published var apiKey: String = ""
	@Published var temperatureText: String = "1"
	@Published var promptText: String = "Придумай 10 необычных способов использовать обычную скрепку. Не используй очевидные варианты вроде скрепления бумаги."
	@Published private(set) var isLoading: Bool = false
	@Published private(set) var errorText: String?

	var onResponseReceived: (@MainActor (String) -> Void)?

	private let networkClient: NetworkClient

	init(networkClient: NetworkClient) {
		self.networkClient = networkClient
	}

	func requestButtonTapped() async {
		let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
		let prompt = promptText.trimmingCharacters(in: .whitespacesAndNewlines)
		guard !key.isEmpty else {
			errorText = "API key is required"
			return
		}
		guard !prompt.isEmpty else {
			errorText = "Prompt is required"
			return
		}
		guard let temperature = temperature else {
			errorText = "Temperature must be a number from 0 to 2"
			return
		}

		isLoading = true
		errorText = nil

		do {
			let response = try await networkClient.makeData(
				from: OpenAIResponseRequest(
					apiKey: key,
					prompt: prompt,
					temperature: temperature
				)
			)
			onResponseReceived?(response.text)
		} catch {
			errorText = error.localizedDescription
		}

		isLoading = false
	}

	private var temperature: Double? {
		let normalizedTemperature = temperatureText
			.trimmingCharacters(in: .whitespacesAndNewlines)
			.replacingOccurrences(of: ",", with: ".")
		guard let value = Double(normalizedTemperature), (0...2).contains(value) else {
			return nil
		}
		return value
	}
}
