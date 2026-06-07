import SwiftUI

struct AIAdventRequestView: View {
	@StateObject private var viewModel: AIAdventRequestViewModel

	init(viewModel: AIAdventRequestViewModel) {
		_viewModel = StateObject(wrappedValue: viewModel)
	}

	var body: some View {
		ScrollView {
			VStack(spacing: 16) {
				SecureField("API key", text: $viewModel.apiKey)
					.textInputAutocapitalization(.never)
					.autocorrectionDisabled()
					.textContentType(.password)
					.padding(.horizontal, 14)
					.frame(height: 48)
					.frame(maxWidth: .infinity)
					.background(Color(.secondarySystemBackground))
					.clipShape(RoundedRectangle(cornerRadius: 8))
					.disabled(viewModel.isLoading)

				VStack(alignment: .leading, spacing: 8) {
					Text("Temperature")
						.font(.subheadline)
						.foregroundStyle(.secondary)

					TextField("0...2", text: $viewModel.temperatureText)
						.keyboardType(.decimalPad)
						.textInputAutocapitalization(.never)
						.autocorrectionDisabled()
						.padding(.horizontal, 14)
						.frame(height: 48)
						.frame(maxWidth: .infinity)
						.background(Color(.secondarySystemBackground))
						.clipShape(RoundedRectangle(cornerRadius: 8))
						.disabled(viewModel.isLoading)
				}

				VStack(alignment: .leading, spacing: 8) {
					Text("Prompt")
						.font(.subheadline)
						.foregroundStyle(.secondary)

					TextEditor(text: $viewModel.promptText)
						.font(.body)
						.padding(10)
						.scrollContentBackground(.hidden)
						.background(Color(.secondarySystemBackground))
						.clipShape(RoundedRectangle(cornerRadius: 8))
						.frame(minHeight: 180)
						.frame(maxWidth: .infinity)
						.disabled(viewModel.isLoading)
				}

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
			.padding(.vertical, 32)
			.frame(maxWidth: 420)
			.frame(maxWidth: .infinity)
		}
		.background(Color(.systemBackground))
	}
}
