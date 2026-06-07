import SwiftUI

struct ResponseView: View {
	let responseText: String

	var body: some View {
		VStack(alignment: .leading) {
			TextEditor(text: .constant(responseText))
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
}
