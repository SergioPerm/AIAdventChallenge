import Foundation

struct ChatUsageMetrics: Codable, Equatable, Identifiable {
	let id: String
	let model: AIAdventModel
	let inputTokens: Int?
	let cachedInputTokens: Int?
	let outputTokens: Int?
	let totalTokens: Int?
	let estimatedCost: Double?
	let createdAt: Date

	init(
		id: String = UUID().uuidString,
		model: AIAdventModel,
		usage: OpenAIResponse.Usage?,
		createdAt: Date = Date()
	) {
		self.id = id
		self.model = model
		self.inputTokens = usage?.inputTokens
		self.cachedInputTokens = usage?.cachedInputTokens
		self.outputTokens = usage?.outputTokens
		self.totalTokens = usage?.totalTokens
		self.createdAt = createdAt

		if let inputTokens = usage?.inputTokens, let outputTokens = usage?.outputTokens {
			let cachedInputTokens = min(usage?.cachedInputTokens ?? 0, inputTokens)
			let uncachedInputTokens = max(inputTokens - cachedInputTokens, 0)
			let pricing = model.pricing
			self.estimatedCost = (
				Double(uncachedInputTokens) * pricing.input +
				Double(cachedInputTokens) * pricing.cachedInput +
				Double(outputTokens) * pricing.output
			) / 1_000_000
		} else {
			self.estimatedCost = nil
		}
	}

	init(
		id: String,
		model: AIAdventModel,
		inputTokens: Int?,
		cachedInputTokens: Int?,
		outputTokens: Int?,
		totalTokens: Int?,
		estimatedCost: Double?,
		createdAt: Date
	) {
		self.id = id
		self.model = model
		self.inputTokens = inputTokens
		self.cachedInputTokens = cachedInputTokens
		self.outputTokens = outputTokens
		self.totalTokens = totalTokens
		self.estimatedCost = estimatedCost
		self.createdAt = createdAt
	}
}

struct ChatUsageSummary: Equatable {
	let lastMetrics: ChatUsageMetrics?
	let accumulatedInputTokens: Int
	let accumulatedOutputTokens: Int
	let accumulatedTotalTokens: Int
	let accumulatedCost: Double

	static let empty = ChatUsageSummary(metrics: [])

	init(metrics: [ChatUsageMetrics]) {
		lastMetrics = metrics.last
		accumulatedInputTokens = metrics.reduce(0) { $0 + ($1.inputTokens ?? 0) }
		accumulatedOutputTokens = metrics.reduce(0) { $0 + ($1.outputTokens ?? 0) }
		accumulatedTotalTokens = metrics.reduce(0) { $0 + ($1.totalTokens ?? 0) }
		accumulatedCost = metrics.reduce(0) { $0 + ($1.estimatedCost ?? 0) }
	}

	var contextUsageRatio: Double? {
		guard let lastMetrics, let inputTokens = lastMetrics.inputTokens else {
			return nil
		}

		return Double(inputTokens) / Double(lastMetrics.model.contextLimit)
	}

	var contextWarningText: String? {
		guard let lastMetrics, let inputTokens = lastMetrics.inputTokens else {
			return nil
		}

		if inputTokens >= lastMetrics.model.contextLimit {
			return "Context limit exceeded"
		}

		if Double(inputTokens) >= Double(lastMetrics.model.contextLimit) * 0.8 {
			return "Context is close to the model limit"
		}

		return nil
	}
}
