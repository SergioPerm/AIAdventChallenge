//
//  View+If.swift
//  AIAdvent
//
//  Created by Сергей Лепинин on 17/05/2025.
//  Copyright © 2025 Sergio Lechini. All rights reserved.
//

import SwiftUI

extension View {
	@ViewBuilder
	func `if`<Content: View>(_ condition: Bool, @ViewBuilder transform: (Self) -> Content) -> some View {
		if condition {
			transform(self)
		} else {
			self
		}
	}
}
