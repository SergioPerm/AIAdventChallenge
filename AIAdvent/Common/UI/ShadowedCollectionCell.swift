//
//  ShadowedCollectionCell.swift
//  AIAdvent
//
//  Created by Sergio Lechini on 19.12.2021.
//  Copyright © 2021 Sergio Lechini. All rights reserved.
//

import UIKit

class ShadowedCollectionCell: UICollectionViewCell {
	var cornerRadius: CGFloat = 5.0
	
	override func layoutSubviews() {
		super.layoutSubviews()
		setup()
		
		layer.shadowPath = UIBezierPath(
			roundedRect: bounds,
			cornerRadius: cornerRadius
		).cgPath
	}
}

private extension ShadowedCollectionCell {
	func setup() {
		contentView.layer.cornerRadius = cornerRadius
		contentView.layer.masksToBounds = true
		
		layer.cornerRadius = cornerRadius
		layer.masksToBounds = false
		
		layer.shadowRadius = 4.0
		layer.shadowOpacity = 0.2
		layer.shadowColor = UIColor.black.cgColor
		layer.shadowOffset = CGSize(width: 0, height: 2)
	}
}
