//
//  File.swift
//  CommonUIKit
//
//  Created by Сергей Лепинин on 02/12/2025.
//

import UIKit

extension UIApplication {
	public var keyWindowSafeAreaInsets: UIEdgeInsets {
		guard let windowScene = connectedScenes
			.compactMap({ $0 as? UIWindowScene })
			.first,
			  let window = windowScene.windows.first else {
			return .zero
		}
		return window.safeAreaInsets
	}
}
