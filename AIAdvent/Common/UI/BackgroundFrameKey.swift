//
//  BackgroundFrameKey.swift
//  AIAdvent
//
//  Created by Sergio Lechini on 15.08.2023.
//  Copyright © 2023 Sergio Lechini. All rights reserved.
//

import SwiftUI


public struct BackgroundFrameView: View {
	private let customCoordSpace: String?
	private let onChange: ((BackgroundFramePreference) -> Void)

	public init(customNamedSpace: String? = nil,
				onChange: ((BackgroundFramePreference) -> Void)? = nil) {

		self.customCoordSpace = customNamedSpace
		self.onChange = onChange ?? { _ in }
	}

	@ViewBuilder
	public var body: some View {
		let space = customCoordSpace.map(CoordinateSpace.named) ?? .local

		GeometryReader {
			Color.clear.preference(
				key: BackgroundFrameKey.self,
				value: .init(frame: $0.frame(in: space), safeArea: $0.safeAreaInsets))
			.onPreferenceChange(BackgroundFrameKey.self, perform: onChange)
		}
	}
}

public struct BackgroundFramePreference: Equatable {
	public var frame: CGRect
	public var safeArea: EdgeInsets
}

public struct BackgroundFrameKey: PreferenceKey {
	public typealias Value = BackgroundFramePreference

	public static let defaultValue: BackgroundFramePreference = .init(frame: .zero,
																	  safeArea: .init())

	public static func reduce(value: inout BackgroundFramePreference,
					   nextValue: () -> BackgroundFramePreference) {
		let next = nextValue()
		value.frame = next.frame
		value.safeArea = next.safeArea
	}
}
