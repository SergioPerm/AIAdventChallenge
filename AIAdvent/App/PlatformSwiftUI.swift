import SwiftUI

#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

extension Color {
	static var appBackground: Color {
		#if os(iOS)
		Color(uiColor: .systemBackground)
		#elseif os(macOS)
		Color(nsColor: .windowBackgroundColor)
		#else
		Color.primary.opacity(0.04)
		#endif
	}

	static var appSecondaryBackground: Color {
		#if os(iOS)
		Color(uiColor: .secondarySystemBackground)
		#elseif os(macOS)
		Color(nsColor: .controlBackgroundColor)
		#else
		Color.primary.opacity(0.08)
		#endif
	}
}

extension View {
	@ViewBuilder
	func platformPasswordInput() -> some View {
		#if os(iOS)
		self
			.textInputAutocapitalization(.never)
			.autocorrectionDisabled()
			.textContentType(.password)
		#else
		self
			.autocorrectionDisabled()
		#endif
	}

	@ViewBuilder
	func platformInlineNavigationTitle() -> some View {
		#if os(iOS)
		self.navigationBarTitleDisplayMode(.inline)
		#else
		self
		#endif
	}
}
