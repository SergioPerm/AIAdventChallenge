import SwiftUI

struct AIAdventRequestView: View {
	@StateObject private var viewModel: AIAdventRequestViewModel

	init(viewModel: AIAdventRequestViewModel) {
		_viewModel = StateObject(wrappedValue: viewModel)
	}

	var body: some View {
		ScrollView {
			VStack {
				Spacer(minLength: 32)

				VStack(spacing: 16) {
					VStack(alignment: .leading, spacing: 10) {
						Text("Model")
							.font(.headline)
							.frame(maxWidth: .infinity, alignment: .leading)

						ForEach(AIAdventModel.allCases) { model in
							ModelSelectionRow(
								model: model,
								isSelected: viewModel.selectedModel == model
							) {
								viewModel.selectedModel = model
							}
						}
					}
					.disabled(viewModel.isLoading)

					VStack(alignment: .leading, spacing: 8) {
						Text("Prompt")
							.font(.headline)
							.frame(maxWidth: .infinity, alignment: .leading)

						TextEditor(text: $viewModel.prompt)
							.font(.body)
							.padding(10)
							.scrollContentBackground(.hidden)
							.background(Color(.secondarySystemBackground))
							.clipShape(RoundedRectangle(cornerRadius: 8))
							.frame(height: 220)
							.disabled(viewModel.isLoading)
					}

					SecureField("API key", text: $viewModel.apiKey)
						.textInputAutocapitalization(.never)
						.autocorrectionDisabled()
						.textContentType(.password)
						.padding(.horizontal, 14)
						.frame(height: 48)
						.background(Color(.secondarySystemBackground))
						.clipShape(RoundedRectangle(cornerRadius: 8))

					Button {
						Task {
							await viewModel.requestButtonTapped()
						}
					} label: {
						Group {
							if viewModel.isLoading {
								ProgressView()
									.tint(.white)
							} else {
								Text("Request")
									.fontWeight(.semibold)
							}
						}
						.frame(maxWidth: .infinity)
						.frame(height: 48)
					}
					.buttonStyle(.borderedProminent)
					.disabled(viewModel.isLoading || viewModel.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

					if let errorText = viewModel.errorText {
						Text(errorText)
							.font(.footnote)
							.foregroundStyle(.red)
							.frame(maxWidth: .infinity, alignment: .leading)
					}
				}
				.padding(.horizontal, 24)
				.frame(maxWidth: 420)

				Spacer(minLength: 32)
			}
		}
		.background(Color(.systemBackground))
	}
}

private struct ModelSelectionRow: View {
	let model: AIAdventModel
	let isSelected: Bool
	let action: () -> Void

	var body: some View {
		Button(action: action) {
			HStack(spacing: 10) {
				Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
					.imageScale(.large)
					.frame(width: 24, height: 24)

				VStack(alignment: .leading, spacing: 2) {
					Text(model.title)
						.font(.body)
						.foregroundStyle(.primary)

					Text(model.subtitle)
						.font(.footnote)
						.foregroundStyle(.secondary)
				}

				Spacer()
			}
			.padding(.horizontal, 12)
			.frame(height: 54)
			.frame(maxWidth: .infinity)
			.background(Color(.secondarySystemBackground))
			.clipShape(RoundedRectangle(cornerRadius: 8))
			.contentShape(Rectangle())
		}
		.buttonStyle(.plain)
		.tint(.accentColor)
	}
}
