import Foundation

struct GroundedRAGCitation: Codable, Identifiable, Equatable, Sendable {
	let label: String
	let source: String
	let section: String
	let chunkID: String
	let quote: String

	var id: String { label }
}

struct GroundedRAGAnswer: Equatable, Sendable {
	static let insufficientContextMessage =
		"Не знаю: в найденных фрагментах недостаточно релевантной информации. "
		+ "Уточните вопрос или укажите нужный файл или раздел."

	let answer: String
	let citations: [GroundedRAGCitation]
	let refusalReason: String?

	var isRefusal: Bool { refusalReason != nil }

	var renderedText: String {
		guard !isRefusal else { return answer }
		guard !citations.isEmpty else { return answer }
		let sources = citations.map {
			"- [\($0.label)] `\($0.source)` — раздел `\($0.section)`, chunk_id `\($0.chunkID)`"
		}.joined(separator: "\n")
		let quotes = citations.map {
			"> [\($0.label)] \($0.quote.replacingOccurrences(of: "\n", with: "\n> "))"
		}.joined(separator: "\n\n")
		return """
		Ответ

		\(answer)

		Источники

		\(sources)

		Цитаты

		\(quotes)
		"""
	}

	static func refusal(_ reason: String) -> GroundedRAGAnswer {
		GroundedRAGAnswer(
			answer: insufficientContextMessage,
			citations: [],
			refusalReason: reason
		)
	}
}

enum GroundedRAGValidator {
	static func hasSufficientContext(
		_ retrieval: RAGSearchResponse,
		similarityThreshold: Double
	) -> Bool {
		guard !retrieval.hits.isEmpty else { return false }
		return retrieval.hits.contains { $0.similarityScore >= similarityThreshold }
	}

	static func validate(
		_ responseText: String,
		against retrieval: RAGSearchResponse
	) throws -> GroundedRAGAnswer {
		let payload = try decodePayload(responseText)
		let answer = payload.answer.trimmingCharacters(in: .whitespacesAndNewlines)
		guard !answer.isEmpty else { throw GroundedRAGError.emptyAnswer }
		guard !payload.evidence.isEmpty else { throw GroundedRAGError.missingEvidence }

		let hitsByLabel = Dictionary(uniqueKeysWithValues: retrieval.hits.map {
			("S\($0.rank ?? $0.candidateRank)", $0)
		})
		var seen = Set<String>()
		var citations: [GroundedRAGCitation] = []
		for item in payload.evidence {
			let label = normalizeLabel(item.citation)
			guard seen.insert(label).inserted else { continue }
			guard let hit = hitsByLabel[label] else {
				throw GroundedRAGError.unknownCitation(label)
			}
			let quote = item.quote.trimmingCharacters(in: .whitespacesAndNewlines)
			guard !quote.isEmpty, hit.text.contains(quote) else {
				throw GroundedRAGError.quoteNotFound(label)
			}
			citations.append(
				GroundedRAGCitation(
					label: label,
					source: hit.source,
					section: hit.section,
					chunkID: hit.chunkID,
					quote: quote
				)
			)
		}

		let inlineLabels = Set(inlineCitationLabels(in: answer))
		let evidenceLabels = Set(citations.map(\.label))
		guard !inlineLabels.isEmpty else { throw GroundedRAGError.missingInlineCitation }
		guard inlineLabels == evidenceLabels else {
			throw GroundedRAGError.citationMismatch
		}

		return GroundedRAGAnswer(answer: answer, citations: citations, refusalReason: nil)
	}
}

private extension GroundedRAGValidator {
	struct Payload: Decodable {
		let answer: String
		let evidence: [Evidence]
	}

	struct Evidence: Decodable {
		let citation: String
		let quote: String
	}

	static func decodePayload(_ text: String) throws -> Payload {
		guard let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}") else {
			throw GroundedRAGError.invalidJSON
		}
		let payloadText = String(text[start...end])
		do {
			return try JSONDecoder().decode(Payload.self, from: Data(payloadText.utf8))
		} catch {
			let repaired = escapeControlCharactersInsideStrings(in: payloadText)
			guard repaired != payloadText,
				let payload = try? JSONDecoder().decode(Payload.self, from: Data(repaired.utf8))
			else {
				throw GroundedRAGError.invalidJSON
			}
			return payload
		}
	}

	static func escapeControlCharactersInsideStrings(in text: String) -> String {
		var result = ""
		var isInsideString = false
		var isEscaped = false

		for scalar in text.unicodeScalars {
			switch scalar.value {
				case 0x5C: // \\
					result.append(contentsOf: String(scalar))
					if isInsideString { isEscaped.toggle() }
				case 0x22: // "
					result.append(contentsOf: String(scalar))
					if !isEscaped { isInsideString.toggle() }
					isEscaped = false
				case 0x0A where isInsideString:
					result.append(contentsOf: "\\n")
					isEscaped = false
				case 0x0D where isInsideString:
					result.append(contentsOf: "\\r")
					isEscaped = false
				case 0x09 where isInsideString:
					result.append(contentsOf: "\\t")
					isEscaped = false
				default:
					result.append(contentsOf: String(scalar))
					isEscaped = false
			}
		}
		return result
	}

	static func normalizeLabel(_ value: String) -> String {
		value
			.trimmingCharacters(in: CharacterSet(charactersIn: "[] "))
			.uppercased()
	}

	static func inlineCitationLabels(in text: String) -> [String] {
		let pattern = #"\[S\d+\]"#
		guard let expression = try? NSRegularExpression(pattern: pattern) else { return [] }
		let range = NSRange(text.startIndex..., in: text)
		return expression.matches(in: text, range: range).compactMap { match in
			guard let matchRange = Range(match.range, in: text) else { return nil }
			return normalizeLabel(String(text[matchRange]))
		}
	}
}

enum GroundedRAGError: LocalizedError {
	case emptyModelResponse
	case invalidJSON
	case emptyAnswer
	case missingEvidence
	case missingInlineCitation
	case unknownCitation(String)
	case quoteNotFound(String)
	case citationMismatch

	var errorDescription: String? {
		switch self {
			case .emptyModelResponse:
				return "The model returned an empty grounded response."
			case .invalidJSON:
				return "The grounded response is not valid JSON."
			case .emptyAnswer:
				return "The grounded answer is empty."
			case .missingEvidence:
				return "The grounded answer has no evidence."
			case .missingInlineCitation:
				return "The answer has no inline citation."
			case let .unknownCitation(label):
				return "The answer cites unknown chunk \(label)."
			case let .quoteNotFound(label):
				return "The quote for \(label) is not an exact chunk substring."
			case .citationMismatch:
				return "Inline citations and evidence entries do not match."
		}
	}
}
