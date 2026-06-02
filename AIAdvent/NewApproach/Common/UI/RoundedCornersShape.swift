//
//  RoundedCornersShape.swift
//  AIAdvent
//
//  Created by Sergio Lechini on 17.08.2023.
//  Copyright © 2023 Sergio Lechini. All rights reserved.
//

import SwiftUI


public struct RoundedCornersShape: Shape {
	let corners: UIRectCorner
	let radius: CGFloat

	public init(corners: UIRectCorner, radius: CGFloat) {
		self.corners = corners
		self.radius = radius
	}

	public func path(in rect: CGRect) -> Path {
		let path = UIBezierPath(roundedRect: rect,
								byRoundingCorners: corners,
								cornerRadii: CGSize(width: radius, height: radius))
		return Path(path.cgPath)
	}
}
