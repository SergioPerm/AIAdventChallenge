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
				VStack(spacing: 10) {
					ModeCheckboxRow(
						title: "Base",
						isSelected: viewModel.selectedOptions.isEmpty
					) {
						viewModel.selectBaseMode()
					}

					ForEach(AIAdventRequestOption.allCases) { option in
						if option == .stop {
							HStack(spacing: 10) {
								ModeCheckboxRow(
									title: option.title,
									isSelected: viewModel.selectedOptions.contains(option)
								) {
									viewModel.toggleOption(option)
								}

								TextField("Stop word", text: $viewModel.stopSequence)
									.textInputAutocapitalization(.never)
									.autocorrectionDisabled()
									.padding(.horizontal, 10)
									.frame(width: 110, height: 32)
									.background(Color(.secondarySystemBackground))
									.clipShape(RoundedRectangle(cornerRadius: 8))
									.disabled(viewModel.isLoading)
							}
						} else {
							ModeCheckboxRow(
								title: option.title,
								isSelected: viewModel.selectedOptions.contains(option)
							) {
								viewModel.toggleOption(option)
							}
						}
					}
				}
				.disabled(viewModel.isLoading)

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

private struct ModeCheckboxRow: View {
	let title: String
	let isSelected: Bool
	let action: () -> Void

	var body: some View {
		Button(action: action) {
			HStack(spacing: 10) {
				Image(systemName: isSelected ? "checkmark.square.fill" : "square")
					.imageScale(.large)
					.frame(width: 24, height: 24)

				Text(title)
					.foregroundStyle(.primary)

				Spacer()
			}
			.frame(height: 32)
			.frame(maxWidth: .infinity)
			.contentShape(Rectangle())
		}
		.buttonStyle(.plain)
		.tint(.accentColor)
	}
}
