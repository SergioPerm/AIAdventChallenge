//
//  UINavigationController.swift
//  AIAdvent
//
//  Created by Sergio Lechini on 03.08.2021.
//  Copyright © 2021 Sergio Lechini. All rights reserved.
//

import UIKit

extension UINavigationController {
	func setClearNavBar() {
		setNavigationBarHidden(true, animated: false)
		navigationBar.standardAppearance.backgroundColor = .clear
		navigationBar.standardAppearance.backgroundEffect = nil
		navigationBar.standardAppearance.shadowImage = UIImage()
		navigationBar.standardAppearance.shadowColor = .clear
		navigationBar.standardAppearance.backgroundImage = UIImage()
	}

	func setStandartNavBar() {
		setNavigationBarHidden(false, animated: false)
		let appearance = UINavigationBarAppearance()
		appearance.configureWithOpaqueBackground()
		navigationBar.standardAppearance = appearance
		navigationBar.scrollEdgeAppearance = appearance
	}
}
