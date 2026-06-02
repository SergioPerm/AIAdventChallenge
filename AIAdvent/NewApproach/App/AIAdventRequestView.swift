import SwiftUI

struct AIAdventRequestView: View {
	@StateObject private var viewModel: AIAdventRequestViewModel

	init(viewModel: AIAdventRequestViewModel) {
		_viewModel = StateObject(wrappedValue: viewModel)
	}

	var body: some View {
		VStack {
			Spacer()

			VStack(spacing: 16) {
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

			Spacer()
		}
		.background(Color(.systemBackground))
	}
}
