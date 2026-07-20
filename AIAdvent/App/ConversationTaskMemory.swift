import Foundation

struct ConversationTerm: Codable, Equatable, Identifiable, Sendable {
	let term: String
	let meaning: String

	var id: String { term.lowercased() }
}

struct ConversationTaskMemory: Codable, Equatable, Sendable {
	let branchID: String
	let goal: String
	let clarifications: [String]
	let constraints: [String]
	let terms: [ConversationTerm]
	let revision: Int
	let createdAt: Date
	let updatedAt: Date

	init(
		branchID: String,
		goal: String,
		clarifications: [String] = [],
		constraints: [String] = [],
		terms: [ConversationTerm] = [],
		revision: Int = 1,
		createdAt: Date = Date(),
		updatedAt: Date = Date()
	) {
		self.branchID = branchID
		self.goal = goal
		self.clarifications = clarifications
		self.constraints = constraints
		self.terms = terms
		self.revision = revision
		self.createdAt = createdAt
		self.updatedAt = updatedAt
	}

	var isEmpty: Bool {
		goal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
			&& clarifications.isEmpty
			&& constraints.isEmpty
			&& terms.isEmpty
	}

	var promptText: String {
		let clarificationText = Self.listText(clarifications)
		let constraintText = Self.listText(constraints)
		let termText = terms.isEmpty
			? "- none"
			: terms.map { "- \($0.term): \($0.meaning)" }.joined(separator: "\n")
		return """
		[Conversation task memory]
		Goal: \(goal.isEmpty ? "not fixed yet" : goal)
		Clarifications:
		\(clarificationText)
		Constraints:
		\(constraintText)
		Terms:
		\(termText)
		Revision: \(revision)
		"""
	}

	var searchContext: String {
		[
			goal,
			clarifications.joined(separator: "; "),
			constraints.joined(separator: "; "),
			terms.map { "\($0.term)=\($0.meaning)" }.joined(separator: "; "),
		]
		.filter { !$0.isEmpty }
		.joined(separator: "\n")
	}

	private static func listText(_ values: [String]) -> String {
		values.isEmpty ? "- none" : values.map { "- \($0)" }.joined(separator: "\n")
	}
}

struct ConversationTaskMemoryReduction: Equatable {
	let memory: ConversationTaskMemory
	let searchQuery: String
}

enum ConversationTaskMemoryReducer {
	static func reduce(
		responseText: String,
		previous: ConversationTaskMemory?,
		branchID: String,
		latestUserMessage: String,
		now: Date = Date()
	) throws -> ConversationTaskMemoryReduction {
		let payload = try decode(responseText)
		let searchQuery = limited(payload.searchQuery, limit: 1_000)
		guard !searchQuery.isEmpty else { throw ConversationTaskMemoryError.emptySearchQuery }

		let payloadGoal = limited(payload.goal, limit: 600)
		let goal = payloadGoal.isEmpty
			? previous?.goal ?? limited(latestUserMessage, limit: 600)
			: payloadGoal
		let clarifications = normalizedList(
			payload.clarifications.isEmpty ? previous?.clarifications ?? [] : payload.clarifications,
			limit: 16
		)
		let constraints = normalizedList(
			payload.constraints.isEmpty ? previous?.constraints ?? [] : payload.constraints,
			limit: 16
		)
		let terms = normalizedTerms(
			payload.terms.isEmpty ? previous?.terms ?? [] : payload.terms,
			limit: 16
		)
		return ConversationTaskMemoryReduction(
			memory: ConversationTaskMemory(
				branchID: branchID,
				goal: goal,
				clarifications: clarifications,
				constraints: constraints,
				terms: terms,
				revision: (previous?.revision ?? 0) + 1,
				createdAt: previous?.createdAt ?? now,
				updatedAt: now
			),
			searchQuery: searchQuery
		)
	}

	static func limited(_ value: String, limit: Int) -> String {
		let normalized = value
			.split(whereSeparator: \.isWhitespace)
			.joined(separator: " ")
			.trimmingCharacters(in: .whitespacesAndNewlines)
		return normalized.count <= limit ? normalized : String(normalized.prefix(limit))
	}
}

private extension ConversationTaskMemoryReducer {
	struct Payload: Decodable {
		let searchQuery: String
		let goal: String
		let clarifications: [String]
		let constraints: [String]
		let terms: [ConversationTerm]

		private enum CodingKeys: String, CodingKey {
			case searchQuery = "search_query"
			case goal, clarifications, constraints, terms
		}
	}

	static func decode(_ text: String) throws -> Payload {
		guard let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}") else {
			throw ConversationTaskMemoryError.invalidJSON
		}
		do {
			return try JSONDecoder().decode(Payload.self, from: Data(text[start...end].utf8))
		} catch {
			throw ConversationTaskMemoryError.invalidJSON
		}
	}

	static func normalizedList(_ values: [String], limit: Int) -> [String] {
		var seen = Set<String>()
		return values.compactMap { value in
			let normalized = limited(value, limit: 400)
			let key = normalized.lowercased()
			guard !normalized.isEmpty, seen.insert(key).inserted else { return nil }
			return normalized
		}.prefix(limit).map { $0 }
	}

	static func normalizedTerms(_ values: [ConversationTerm], limit: Int) -> [ConversationTerm] {
		var seen = Set<String>()
		return values.compactMap { value in
			let term = limited(value.term, limit: 120)
			let meaning = limited(value.meaning, limit: 400)
			let key = term.lowercased()
			guard !term.isEmpty, !meaning.isEmpty, seen.insert(key).inserted else { return nil }
			return ConversationTerm(term: term, meaning: meaning)
		}.prefix(limit).map { $0 }
	}
}

enum ConversationTaskMemoryError: LocalizedError {
	case emptyModelResponse
	case invalidJSON
	case emptySearchQuery

	var errorDescription: String? {
		switch self {
			case .emptyModelResponse:
				return "The task-memory updater returned an empty response."
			case .invalidJSON:
				return "The task-memory updater returned invalid JSON."
			case .emptySearchQuery:
				return "The task-memory updater returned an empty search query."
		}
	}
}
