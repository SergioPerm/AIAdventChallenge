import Foundation

struct RerankingComparisonResult: Identifiable, Equatable {
	let question: RAGControlQuestion
	let rewrittenQuery: String
	let rewriteDuration: TimeInterval
	let rewriteTokens: Int?
	let basicRetrieval: RAGSearchResponse
	let enhancedRetrieval: RAGSearchResponse
	let basicAnswer: String
	let enhancedAnswer: String
	let basicScore: RAGJudgeScore
	let enhancedScore: RAGJudgeScore
	let basicDuration: TimeInterval
	let enhancedDuration: TimeInterval
	let basicTokens: Int?
	let enhancedTokens: Int?

	var id: String { question.id }

	var basicMatchedSources: [String] {
		matchedSources(in: basicRetrieval)
	}

	var enhancedMatchedSources: [String] {
		matchedSources(in: enhancedRetrieval)
	}

	var enhancedCandidateMatchedSources: [String] {
		let sources = Set(
			(enhancedRetrieval.hits + enhancedRetrieval.filteredOut).map(\.source)
		)
		return question.expectedSources.filter(sources.contains)
	}

	private func matchedSources(in retrieval: RAGSearchResponse) -> [String] {
		let sources = Set(retrieval.hits.map(\.source))
		return question.expectedSources.filter(sources.contains)
	}
}

struct RerankingEvaluationSummary: Equatable {
	let basicScore: Int
	let enhancedScore: Int
	let maximumScore: Int
	let basicSourceHits: Int
	let candidateSourceHits: Int
	let enhancedSourceHits: Int
	let expectedSourceCount: Int
	let candidatesBefore: Int
	let passedThreshold: Int
	let finalChunks: Int
	let filteredChunks: Int
	let emptyContextCount: Int
	let basicDuration: TimeInterval
	let enhancedDuration: TimeInterval
	let basicTokens: Int
	let enhancedTokens: Int
	let basicMRR: Double
	let enhancedMRR: Double

	init(results: [RerankingComparisonResult]) {
		basicScore = results.reduce(0) { $0 + $1.basicScore.score }
		enhancedScore = results.reduce(0) { $0 + $1.enhancedScore.score }
		maximumScore = results.count * 2
		basicSourceHits = results.reduce(0) { $0 + $1.basicMatchedSources.count }
		candidateSourceHits = results.reduce(0) { $0 + $1.enhancedCandidateMatchedSources.count }
		enhancedSourceHits = results.reduce(0) { $0 + $1.enhancedMatchedSources.count }
		expectedSourceCount = results.reduce(0) { $0 + $1.question.expectedSources.count }
		candidatesBefore = results.reduce(0) { $0 + $1.enhancedRetrieval.candidateCount }
		passedThreshold = results.reduce(0) { $0 + $1.enhancedRetrieval.postThresholdCount }
		finalChunks = results.reduce(0) { $0 + $1.enhancedRetrieval.hits.count }
		filteredChunks = results.reduce(0) { $0 + $1.enhancedRetrieval.filteredCount }
		emptyContextCount = results.filter { $0.enhancedRetrieval.hits.isEmpty }.count
		basicDuration = results.reduce(0) { $0 + $1.basicDuration }
		enhancedDuration = results.reduce(0) { $0 + $1.rewriteDuration + $1.enhancedDuration }
		basicTokens = results.reduce(0) { $0 + ($1.basicTokens ?? 0) }
		enhancedTokens = results.reduce(0) { $0 + ($1.enhancedTokens ?? 0) }
		basicMRR = Self.mrr(results: results, retrieval: \.basicRetrieval)
		enhancedMRR = Self.mrr(results: results, retrieval: \.enhancedRetrieval)
	}

	private static func mrr(
		results: [RerankingComparisonResult],
		retrieval: KeyPath<RerankingComparisonResult, RAGSearchResponse>
	) -> Double {
		guard !results.isEmpty else { return 0 }
		let total = results.reduce(0.0) { partial, result in
			let expected = Set(result.question.expectedSources)
			let rank = result[keyPath: retrieval].hits.first {
				expected.contains($0.source)
			}?.rank
			guard let rank, rank > 0 else { return partial }
			return partial + 1.0 / Double(rank)
		}
		return total / Double(results.count)
	}
}
