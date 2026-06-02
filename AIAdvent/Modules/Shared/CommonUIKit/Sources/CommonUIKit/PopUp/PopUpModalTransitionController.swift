//
//  PopUpModalTransitionController.swift
//  AIAdvent
//
//  Created by Sergio Lechini on 01.07.2021.
//  Copyright © 2021 Sergio Lechini. All rights reserved.
//

import UIKit

public final class PopUpModalTransitionController: NSObject, UIViewControllerTransitioningDelegate {
    
    private let animationDuration: TimeInterval = 0.3
    
	private let animatorController: PopUpModalAnimationController

    private var interactionController: UIPercentDrivenInteractiveTransition?
    private weak var viewController: UIViewController?
    private weak var interactionView: UIView?

	private let onPopHandler: (() -> Void)?

	public init(
		vc: UIViewController? = nil,
		interactionView: UIView? = nil,
		onPop: (() -> Void)?,
		dimmed: Bool = true
	) {
        self.viewController = vc
        self.interactionView = interactionView
		self.onPopHandler = onPop
		self.animatorController = PopUpModalAnimationController(
			animationDuration: animationDuration,
			dimmer: dimmed
		)

        super.init()
        
        setupInteraction()
    }
    
	public func animationController(forPresented presented: UIViewController, presenting: UIViewController, source: UIViewController) -> UIViewControllerAnimatedTransitioning? {
        animatorController.isPresenting = true
        return animatorController
    }
    
	public func animationController(forDismissed dismissed: UIViewController) -> UIViewControllerAnimatedTransitioning? {
        animatorController.isPresenting = false
        return animatorController
    }
    
	public func interactionControllerForPresentation(using animator: UIViewControllerAnimatedTransitioning) -> UIViewControllerInteractiveTransitioning? {
        return interactionController
    }
    
	public func interactionControllerForDismissal(using animator: UIViewControllerAnimatedTransitioning) -> UIViewControllerInteractiveTransitioning? {
        return interactionController
    }
    
}

private extension PopUpModalTransitionController {
    func setupInteraction() {
        if let viewController = viewController {
            let swipeGesture = UIPanGestureRecognizer(target: self, action: #selector(swipeCloseAction(sender:)))
            viewController.view.addGestureRecognizer(swipeGesture)
        }
    }
    
    @objc private func swipeCloseAction(sender: UIPanGestureRecognizer) {
        guard let viewController = viewController, let globalView = UIView.globalView else { return }
                
        let translate = sender.translation(in: sender.view)
        let percent   = translate.y / globalView.frame.height

        if sender.state == .began {
            interactionController = UIPercentDrivenInteractiveTransition()

            viewController.dismiss(animated: true, completion: nil)
        } else if sender.state == .changed {
            interactionController?.update(percent)
        } else if sender.state == .ended {
            interactionController?.completionSpeed = percent
            let velocity = sender.velocity(in: sender.view)
            if percent > 0.2 || velocity.y >= 2000 {
				onPopHandler?()
                interactionController?.finish()
            } else {
                interactionController?.cancel()
            }
            interactionController = nil
        }
    }
}

extension UIView {
	static var globalView: UIView? {
		return UIApplication.shared.windows.first { $0.isKeyWindow }
	}
}
