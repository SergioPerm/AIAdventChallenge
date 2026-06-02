//
//  VCPreview.swift
//  AIAdvent
//
//  Created by Сергей Лепинин on 18/05/2025.
//  Copyright © 2025 Sergio Lechini. All rights reserved.
//

import Foundation
import SwiftUI

struct ViewControllerPreview: UIViewControllerRepresentable {
	var viewControllerBuilder: () -> UIViewController
	
	init(_ viewControllerBuilder: @escaping () -> UIViewController) {
		self.viewControllerBuilder = viewControllerBuilder
	}
	
	func makeUIViewController(context: Context) -> some UIViewController {
		viewControllerBuilder()
	}
	
	func updateUIViewController(_ uiViewController: UIViewControllerType, context: Context) {
		// Nothing to do here
	}
}
