import SwiftUI

struct AIAdventRequestView: View {
	@StateObject private var viewModel: AIAdventRequestViewModel
	@State private var scrollTask: Task<Void, Never>?

	init(viewModel: AIAdventRequestViewModel) {
		_viewModel = StateObject(wrappedValue: viewModel)
	}

	var body: some View {
		VStack(spacing: 0) {
			header

			ScrollViewReader { proxy in
				ScrollView {
					LazyVStack(spacing: 12) {
						ForEach(viewModel.messages) { message in
							ChatMessageRow(message: message)
								.id(message.id)
						}

						if viewModel.isLoading {
							ChatLoadingRow()
						}

						Color.clear
							.frame(height: 1)
							.id(ChatScrollTarget.bottom)
					}
					.padding(.horizontal, 16)
					.padding(.vertical, 18)
				}
				.onAppear {
					scrollToBottom(proxy)
				}
				.onChange(of: viewModel.messages.count) { _ in
					scrollToBottom(proxy)
				}
			}

			if let errorText = viewModel.errorText {
				Text(errorText)
					.font(.footnote)
					.foregroundStyle(.red)
					.frame(maxWidth: .infinity, alignment: .leading)
					.padding(.horizontal, 16)
					.padding(.bottom, 8)
			}

			inputBar
		}
		.background(Color(.systemBackground))
	}
}

private extension AIAdventRequestView {
	var header: some View {
		VStack(spacing: 12) {
			HStack {
				Text("AI Agent")
					.font(.headline)

				Spacer()
			}

			SecureField("API key", text: $viewModel.apiKey)
				.textInputAutocapitalization(.never)
				.autocorrectionDisabled()
				.textContentType(.password)
				.padding(.horizontal, 12)
				.frame(height: 44)
				.background(Color(.secondarySystemBackground))
				.clipShape(RoundedRectangle(cornerRadius: 8))
		}
		.padding(16)
		.background(Color(.systemBackground))
		.overlay(alignment: .bottom) {
			Divider()
		}
	}

	var inputBar: some View {
		HStack(alignment: .bottom, spacing: 10) {
			TextField("Message", text: $viewModel.inputText)
				.textFieldStyle(.plain)
				.padding(.horizontal, 12)
				.frame(height: 40)
				.background(Color(.secondarySystemBackground))
				.clipShape(RoundedRectangle(cornerRadius: 8))
				.disabled(viewModel.isLoading)

			Button {
				Task {
					await viewModel.sendButtonTapped()
				}
			} label: {
				Image(systemName: "paperplane.fill")
					.imageScale(.medium)
					.frame(width: 40, height: 40)
			}
			.buttonStyle(.borderedProminent)
			.disabled(!viewModel.canSend)
		}
		.padding(16)
		.background(Color(.systemBackground))
		.overlay(alignment: .top) {
			Divider()
		}
	}

	func scrollToBottom(_ proxy: ScrollViewProxy) {
		scrollTask?.cancel()
		scrollTask = Task { @MainActor in
			try? await Task.sleep(nanoseconds: 80_000_000)

			guard !Task.isCancelled else {
				return
			}

			proxy.scrollTo(ChatScrollTarget.bottom, anchor: .bottom)
		}
	}
}

private enum ChatScrollTarget {
	static let bottom = "chat-bottom"
}

private struct ChatMessageRow: View {
	let message: ChatMessage

	private var isUserMessage: Bool {
		message.role == .user
	}

	var body: some View {
		HStack(alignment: .bottom) {
			if isUserMessage {
				Spacer(minLength: 44)
			}

			Text(message.text)
				.font(.body)
				.foregroundStyle(isUserMessage ? .white : .primary)
				.padding(.horizontal, 14)
				.padding(.vertical, 10)
				.background(isUserMessage ? Color.accentColor : Color(.secondarySystemBackground))
				.clipShape(RoundedRectangle(cornerRadius: 8))
				.frame(maxWidth: .infinity, alignment: isUserMessage ? .trailing : .leading)

			if !isUserMessage {
				Spacer(minLength: 44)
			}
		}
	}
}

private struct ChatLoadingRow: View {
	var body: some View {
		HStack {
			ProgressView()
				.padding(.horizontal, 14)
				.padding(.vertical, 10)
				.background(Color(.secondarySystemBackground))
				.clipShape(RoundedRectangle(cornerRadius: 8))

			Spacer(minLength: 44)
		}
	}
}
