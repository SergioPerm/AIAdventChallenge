import Foundation
import NetworkClient

struct OpenAIResponseRequest: NetworkRequest {
	typealias ResultType = OpenAIResponse

	let apiKey: String
	let prompt: String

	var path: String { "/v1/responses" }
	var method: HTTPMethod { .post }
	var headers: [String: String]? {
		[
			"Authorization": "Bearer \(apiKey)",
			"Content-Type": "application/json"
		]
	}
	var body: Data? {
		try? JSONEncoder().encode(
			Body(
				model: "gpt-5.2",
				input: prompt
			)
		)
	}
}

private extension OpenAIResponseRequest {
	struct Body: Encodable {
		let model: String
		let input: String
	}
}

struct OpenAIResponse: Decodable {
	let output: [OutputItem]?
	let outputText: String?

	var text: String {
		if let outputText, !outputText.isEmpty {
			return outputText
		}

		let contentText = output?
			.flatMap { $0.content ?? [] }
			.compactMap(\.text)
			.joined(separator: "\n")

		return contentText?.isEmpty == false ? contentText ?? "" : "Empty response"
	}

	private enum CodingKeys: String, CodingKey {
		case output
		case outputText = "output_text"
	}
}

extension OpenAIResponse {
	struct OutputItem: Decodable {
		let content: [Content]?
	}

	struct Content: Decodable {
		let text: String?
	}
}
