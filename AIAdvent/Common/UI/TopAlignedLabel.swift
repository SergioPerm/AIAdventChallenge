//
//  TopAlignedLabel.swift
//  AIAdvent
//
//  Created by Сергей Лепинин on 27/10/2025.
//  Copyright © 2025 Sergio Lechini. All rights reserved.
//

import UIKit


final class TopAlignedLabel: UILabel {
	override func drawText(in rect: CGRect) {
		guard text != nil else { return super.drawText(in: rect) }

		let textRect = super.textRect(forBounds: rect, limitedToNumberOfLines: numberOfLines)
		super.drawText(in: CGRect(
			x: rect.origin.x,
			y: rect.origin.y,
			width: textRect.width,
			height: textRect.height
		))
	}
}
