//
//  PopUpModalAnimationController.swift
//  AIAdvent
//
//  Created by Sergio Lechini on 01.07.2021.
//  Copyright © 2021 Sergio Lechini. All rights reserved.
//
import UIKit

final class PopUpModalAnimationController: NSObject, UIViewControllerAnimatedTransitioning {
    
    private let animationDuration: TimeInterval
    var isPresenting: Bool
    private let dimmView: UIView?

	init(animationDuration: TimeInterval, isPresenting: Bool = false, dimmer: Bool) {
        self.animationDuration = animationDuration
        self.isPresenting = isPresenting
		self.dimmView = dimmer ? UIView() : nil
    }
    
    func transitionDuration(using transitionContext: UIViewControllerContextTransitioning?) -> TimeInterval {
        return animationDuration
    }
        
    func animateTransition(using transitionContext: UIViewControllerContextTransitioning) {
        
        guard let fromVC = transitionContext.viewController(forKey: .from),
        let toVC = transitionContext.viewController(forKey: .to) else { return }
        
        let containerView = transitionContext.containerView
        
        if isPresenting {
            dimmView?.backgroundColor = .black.withAlphaComponent(0.0)
            dimmView?.frame = fromVC.view.bounds

			if let dimmView {
				fromVC.view.addSubview(dimmView)
				fromVC.view.bringSubviewToFront(dimmView)
			}

            toVC.view.frame.origin.y = toVC.view.frame.maxY
            containerView.addSubview(toVC.view)
            
            UIView.animate(withDuration: animationDuration) {
                self.dimmView?.backgroundColor = .black.withAlphaComponent(0.2)

                toVC.view.frame.origin.y = 0.0
            } completion: { (finished) in
                transitionContext.completeTransition(!transitionContext.transitionWasCancelled)
            }
        } else {
            containerView.addSubview(fromVC.view)
            
            dimmView?.backgroundColor = .black.withAlphaComponent(0.2)

			if let dimmView {
				toVC.view.addSubview(dimmView)
				toVC.view.bringSubviewToFront(dimmView)
			}

            UIView.animate(withDuration: animationDuration) {
                self.dimmView?.backgroundColor = .black.withAlphaComponent(0.0)
                fromVC.view.frame.origin.y = fromVC.view.frame.maxY
            } completion: { (finished) in
                if !transitionContext.transitionWasCancelled {
                    self.dimmView?.removeFromSuperview()
                }
                transitionContext.completeTransition(!transitionContext.transitionWasCancelled)
            }
        }
    }
}
