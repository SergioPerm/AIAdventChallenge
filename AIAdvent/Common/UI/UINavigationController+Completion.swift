//
//  UINavigationController+Completion.swift
//  AIAdvent
//
//  Created by Сергей Лепинин on 22/12/2024.
//  Copyright © 2024 Sergio Lechini. All rights reserved.
//

import UIKit

extension UINavigationController {
	public func pushViewController(
		_ viewController: UIViewController,
		animated: Bool,
		completion: @escaping () -> Void
	) {
		CATransaction.begin()
		CATransaction.setCompletionBlock {
			DispatchQueue.main.async {
				completion()
			}
		}
		pushViewController(viewController, animated: animated)
		CATransaction.commit()
	}

	public func popViewController(
		animated: Bool,
		completion: @escaping () -> Void
	) {
		CATransaction.begin()
		CATransaction.setCompletionBlock {
			DispatchQueue.main.async {
				completion()
			}
		}
		popViewController(animated: animated)
		CATransaction.commit()
	}

	public func popToViewController(
		_ viewController: UIViewController,
		animated: Bool,
		completion: @escaping () -> Void
	) {
		popToViewController(
			viewController,
			animated: animated
		)
		guard animated, let coordinator = transitionCoordinator else {
			completion()
			return
		}

		coordinator.animate(alongsideTransition: nil) { _ in completion() }
	}
}
