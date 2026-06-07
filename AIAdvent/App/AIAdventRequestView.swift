import SwiftUI

struct AIAdventRequestView: View {
	@StateObject private var viewModel: AIAdventRequestViewModel

	init(viewModel: AIAdventRequestViewModel) {
		_viewModel = StateObject(wrappedValue: viewModel)
	}

	var body: some View {
		ScrollView {
			VStack(spacing: 16) {
				VStack(alignment: .leading, spacing: 8) {
					Text("Промпт")
						.font(.subheadline)
						.foregroundStyle(.secondary)

					ZStack(alignment: .topLeading) {
						TextEditor(text: $viewModel.promptText)
							.font(.body)
							.frame(minHeight: 180)
							.padding(10)
							.scrollContentBackground(.hidden)
							.background(Color(.secondarySystemBackground))
							.clipShape(RoundedRectangle(cornerRadius: 8))
							.disabled(viewModel.isLoading)

						if viewModel.promptText.isEmpty {
							Text("Введите промпт")
								.foregroundStyle(.secondary)
								.padding(.horizontal, 16)
								.padding(.vertical, 18)
								.allowsHitTesting(false)
						}
					}
				}

				SecureField("API key", text: $viewModel.apiKey)
					.textInputAutocapitalization(.never)
					.autocorrectionDisabled()
					.textContentType(.password)
					.padding(.horizontal, 14)
					.frame(height: 48)
					.background(Color(.secondarySystemBackground))
					.clipShape(RoundedRectangle(cornerRadius: 8))
					.disabled(viewModel.isLoading)

				VStack(spacing: 10) {
					SettingsCheckboxRow(
						title: "Базовый запрос",
						isSelected: viewModel.isBaseRequestSelected
					) {
						viewModel.selectBaseRequest()
					}

					SettingsCheckboxRow(
						title: "Пошаговое решение",
						isSelected: viewModel.isStepByStepEnabled
					) {
						viewModel.toggleStepByStep()
					}

					VStack(alignment: .leading, spacing: 8) {
						Text("Группа экспертов")
							.font(.subheadline)
							.foregroundStyle(.secondary)
							.frame(maxWidth: .infinity, alignment: .leading)

						ForEach(AIAdventExpert.allCases) { expert in
							SettingsCheckboxRow(
								title: expert.title,
								isSelected: viewModel.selectedExperts.contains(expert)
							) {
								viewModel.toggleExpert(expert)
							}
						}
					}
				}
				.disabled(viewModel.isLoading)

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
							Text("Отправить")
								.fontWeight(.semibold)
						}
					}
					.frame(maxWidth: .infinity)
					.frame(height: 48)
				}
				.buttonStyle(.borderedProminent)
				.disabled(
					viewModel.isLoading ||
					viewModel.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
					viewModel.promptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
				)

				if let errorText = viewModel.errorText {
					Text(errorText)
						.font(.footnote)
						.foregroundStyle(.red)
						.frame(maxWidth: .infinity, alignment: .leading)
				}
			}
			.padding(.horizontal, 24)
			.padding(.vertical, 24)
			.frame(maxWidth: 420)
			.frame(maxWidth: .infinity)
		}
		.background(Color(.systemBackground))
	}
}

private struct SettingsCheckboxRow: View {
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
