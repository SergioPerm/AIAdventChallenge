//
//  SUIBottomSheet.swift
//  AIAdvent
//
//  Created by Sergio Lechini on 15.08.2023.
//  Copyright © 2023 Sergio Lechini. All rights reserved.
//

import SwiftUI

struct SUIBottomSheet<Content: View>: View {
	private let content: Content
	private let onDismiss: (() -> Void)?

	@Binding var actDismiss: Bool

	@State private var contentHalfHeight: CGFloat = .zero
	@State private var offset: CGFloat = UIScreen.main.bounds.height
	@State private var bottomSafeArea: CGFloat = .zero
	@State private var backOpacity: CGFloat = .zero

	public init(actDismiss: Binding<Bool>, @ViewBuilder content: () -> Content,
				onDismiss: (() -> Void)?) {
		self.content = content()
		self.onDismiss = onDismiss
		self._actDismiss = actDismiss
	}

	var body: some View {
		ZStack {
			Color.black.opacity(backOpacity)
				.edgesIgnoringSafeArea(.all)
				.onTapGesture {
					dismissAnimatable()
				}

			VStack(alignment: .leading, spacing: 0) {
				Spacer()

				content
					.background(BackgroundFrameView(onChange: { rect in
						contentHalfHeight = rect.frame.size.height / 2
						if bottomSafeArea == .zero {
							bottomSafeArea = rect.safeArea.bottom
						}
					}))
					.offset(y: offset)
					.animation(.interactiveSpring(), value: offset)
					.gesture(
						DragGesture()
							.onChanged { gesture in
								if gesture.translation.height > 0 {
									offset = gesture.translation.height
								}
							}
							.onEnded { _ in
								if abs(offset) > contentHalfHeight {
									withAnimation {
										offset = (contentHalfHeight * 2) + bottomSafeArea
									}
								} else {
									offset = .zero
								}
							}
					)
					.onChange(of: offset) { newValue in
						let maxOffset = (contentHalfHeight * 2) + bottomSafeArea
						withAnimation {
							backOpacity = 0.7 * (1 - (offset / maxOffset))
						}
					}
					.onChange(of: actDismiss, perform: { newValue in
						guard newValue else { return }
						dismissAnimatable()
					})
					.onAnimationCompleted(for: offset) {
						let maxOffset = (contentHalfHeight * 2) + bottomSafeArea
						
						guard offset == maxOffset else { return }
						backOpacity = 0.0
						onDismiss?()
					}
			}.edgesIgnoringSafeArea(.bottom)
		}
		.onAppear {
			withAnimation(.linear(duration: 0.3)) {
				backOpacity = 0.7
				offset = .zero
			}
		}
	}
}

private extension SUIBottomSheet {
	func dismissAnimatable() {
		withAnimation(.linear(duration: 0.3)) {
			offset = (contentHalfHeight * 2) + bottomSafeArea
		}
	}
}
