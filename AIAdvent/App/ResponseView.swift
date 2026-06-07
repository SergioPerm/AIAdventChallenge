import Foundation
import SwiftUI

struct ResponseView: View {
	let result: AIAdventResponseResult

	var body: some View {
		VStack(alignment: .leading, spacing: 12) {
			VStack(alignment: .leading, spacing: 8) {
				Text("Model: \(result.model.subtitle)")
					.font(.subheadline)
					.foregroundStyle(.secondary)

				MetricRow(title: "Response time", value: responseTimeText)
				MetricRow(title: "Tokens", value: tokensText)
				MetricRow(title: "Cost", value: costText)
			}

			TextEditor(text: .constant(result.text))
				.font(.body.monospaced())
				.padding(12)
				.scrollContentBackground(.hidden)
				.background(Color(.secondarySystemBackground))
				.clipShape(RoundedRectangle(cornerRadius: 8))
				.frame(maxWidth: .infinity, maxHeight: .infinity)
		}
		.padding(16)
		.navigationTitle("Response")
		.navigationBarTitleDisplayMode(.inline)
	}

	private var responseTimeText: String {
		String(format: "%.2f s", result.metrics.responseTime)
	}

	private var tokensText: String {
		guard let totalTokens = result.metrics.totalTokens else {
			return "Unavailable"
		}

		let inputTokens = result.metrics.inputTokens.map(String.init) ?? "-"
		let outputTokens = result.metrics.outputTokens.map(String.init) ?? "-"

		if let cachedInputTokens = result.metrics.cachedInputTokens, cachedInputTokens > 0 {
			return "in \(inputTokens) (\(cachedInputTokens) cached) / out \(outputTokens) / total \(totalTokens)"
		}

		return "in \(inputTokens) / out \(outputTokens) / total \(totalTokens)"
	}

	private var costText: String {
		guard let estimatedCost = result.metrics.estimatedCost else {
			return "Unavailable"
		}

		if estimatedCost >= 0.01 {
			return String(format: "$%.4f", estimatedCost)
		}

		return String(format: "$%.6f", estimatedCost)
	}
}

private struct MetricRow: View {
	let title: String
	let value: String

	var body: some View {
		HStack(alignment: .firstTextBaseline, spacing: 12) {
			Text(title)
				.font(.footnote)
				.foregroundStyle(.secondary)
				.frame(width: 96, alignment: .leading)

			Text(value)
				.font(.footnote.monospacedDigit())
				.foregroundStyle(.primary)
				.frame(maxWidth: .infinity, alignment: .leading)
		}
	}
}
