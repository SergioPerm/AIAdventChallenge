//
//  Router.swift
//  AIAdvent
//
//  Created by Sergio Lechini on 29.05.2021.
//  Copyright © 2021 Sergio Lechini. All rights reserved.
//

import UIKit

protocol Router: AnyObject {
	var presentableControllers: [any PresentableController] { get set }
    var rootViewController: UIViewController { get set }

	func setBackAction(
		for vc: UIViewController,
		action: (() -> Void)?
	)
	func push(
		vc: any PresentableController, 
		completion: (() -> Void)?,
		pushCompletion: (() -> Void)?,
		transition: UIViewControllerTransitioningDelegate?,
		animated: Bool?
	)
	func pop(
		vc: any PresentableController,
		animated: Bool?,
		completion: (() -> Void)?
	)
	
	@discardableResult
	func popLast(
		animated: Bool?,
		completion: (() -> Void)?
	) -> Bool
	func closeAll()
	func pop(
		to flow: CoordinatorFlow,
		completion: @escaping (_ success: Bool) -> Void
	)
	func popAll(
		with vc: any PresentableController,
		animated: Bool
	)
}

final class DefaultRouter: NSObject, Router {
	var presentableControllers: [any PresentableController] = []
    var rootViewController: UIViewController
    
    private var completions: [UIViewController: () -> Void] = [:]
	private var backActions: [UIViewController: () -> Void] = [:]
    private var transitions: [UIViewController: UIViewControllerTransitioningDelegate] = [:]
	private var popCandidates: [UINavigationController: UIViewController] = [:]
	private let navigationControllersWithInteractivePop = NSHashTable<UINavigationController>.weakObjects()
    
    private var rootNavigationController: UINavigationController?
    
    init(rootViewController: UIViewController) {
        self.rootViewController = rootViewController
        super.init()
    }

	func setBackAction(
		for vc: UIViewController,
		action: (() -> Void)?
	) {
		if let action {
			backActions[vc] = action
		} else {
			backActions.removeValue(forKey: vc)
		}
	}
    
	func pop(
		vc: any PresentableController,
		animated: Bool?,
		completion: (() -> Void)?
	) {
		runBackAction(for: vc)
        presentableControllers = presentableControllers.filter { $0 != vc as UIViewController }

		switch vc.presentableControllerViewType {
			case .containerChild:
				vc.remove()
				transitions.removeValue(forKey: vc)
				runCompletion(for: vc)
			case .mainNavigationStack:
				rootNavigationController?
					.popViewController(animated: animated ?? true, completion: {
						completion?()
					})

				transitions.removeValue(forKey: vc)
				runCompletion(for: vc)
			case .presentWithTransition:
				vc.dismiss(animated: true, completion: {
					self.transitions.removeValue(forKey: vc)
					self.runCompletion(for: vc)
					completion?()
				})
			case .present:
				vc.dismiss(animated: animated ?? true) {
					self.runCompletion(for: vc)
					completion?()
				}
		}
    }

	func popLast(
		animated: Bool?,
		completion: (() -> Void)?
	) -> Bool {
		guard let vc = presentableControllers.last else { return false }
		pop(vc: vc, animated: animated) {
			completion?()
		}
		return true
	}

	func pop(
		to flow: CoordinatorFlow,
		completion: @escaping (_ success: Bool) -> Void
	) {
		let reversedScreens = presentableControllers.reversed()

		let dispatchGroup = DispatchGroup()
		var flowRiched: Bool = false

		for screen in reversedScreens {
			dispatchGroup.enter()
			if screen.flow?.rawName == flow.rawName {
				flowRiched = true
				dispatchGroup.leave()
				break
			}

			pop(vc: screen, animated: false) {
				dispatchGroup.leave()
			}
		}

		dispatchGroup.notify(queue: .main) {
			completion(flowRiched)
		}
	}

	func popAll(
		with vc: any PresentableController,
		animated: Bool
	) {
		guard let viewControllers = vc.navigationController?.viewControllers else {
			return
		}

		guard let vcIdx = viewControllers.firstIndex(where: { $0 == vc }) else { return }

		viewControllers.enumerated().reversed().forEach {
			guard $0.offset >= vcIdx else { return }
			clear(for: $0.element)
		}

		let vcTo = viewControllers[vcIdx - 1]
		vc.navigationController?.popToViewController(vcTo, animated: animated)
	}

	func closeAll() {
		var stillOpen: Bool = true
		while stillOpen {
			stillOpen = popLast(animated: false, completion: nil)
		}
	}

	func push(
		vc: any PresentableController,
		completion: (() -> Void)? = nil,
		pushCompletion: (() -> Void)?,
		transition: UIViewControllerTransitioningDelegate? = nil,
		animated: Bool?
	) {

		presentableControllers.append(vc)

		if let completion = completion {
			completions[vc] = completion
		}

		if let transition = transition {
			transitions[vc] = transition
		}

		switch vc.presentableControllerViewType {
			case .containerChild:
				rootViewController.add(vc)
			case .mainNavigationStack:
				if let presentableControllerNavBar = vc.getNavigationController() {
					presentableControllerNavBar.pushViewController(vc, animated: false) {
						pushCompletion?()
					}
					presentableControllerNavBar.delegate = self
					configureInteractivePopGesture(for: presentableControllerNavBar)
					rootViewController.add(presentableControllerNavBar)
				} else {
					//Instantiate first navigation controller
					if rootNavigationController == nil {
						let navController = UINavigationController()
						rootNavigationController = navController
						rootNavigationController?.delegate = self
						configureInteractivePopGesture(for: navController)

						rootViewController.add(navController)

						navController.pushViewController(vc, animated: animated ?? false) {
							pushCompletion?()
						}
					} else if let rootNavigationController = rootNavigationController {
						configureInteractivePopGesture(for: rootNavigationController)
						rootNavigationController.pushViewController(
							vc,
							animated: animated ?? true) {
								pushCompletion?()
							}
					}
				}
			case .presentWithTransition:
				vc.modalPresentationStyle = .custom
				
				if let transitionDelegate = transitions[vc] {
					vc.transitioningDelegate = transitionDelegate
				}

				let rootVC = rootViewController.presentedViewController ?? rootViewController

				rootVC.present(vc, animated: true, completion: nil)
			case let .present(style):
				vc.modalPresentationStyle = style
				let rootVC = rootViewController.presentedViewController ?? rootViewController
				vc.presentationController?.delegate = self
				rootVC.present(vc, animated: animated ?? true, completion: pushCompletion)
		}
    }

	private func clear(for vc: UIViewController) {
		presentableControllers = presentableControllers.filter { $0 != vc }
		completions.removeValue(forKey: vc)
		backActions.removeValue(forKey: vc)
		transitions.removeValue(forKey: vc)
	}
}

extension DefaultRouter {
    private func runCompletion(for controller: UIViewController) {
        guard let completion = completions[controller] else { return }
        completion()
        completions.removeValue(forKey: controller)
    }

	private func runBackAction(for controller: UIViewController) {
		guard let action = backActions[controller] else { return }
		backActions.removeValue(forKey: controller)
		action()
	}

	private func configureInteractivePopGesture(for navigationController: UINavigationController) {
		guard let interactivePopGestureRecognizer = navigationController.interactivePopGestureRecognizer else {
			return
		}

		interactivePopGestureRecognizer.isEnabled = true
		interactivePopGestureRecognizer.delegate = self
		navigationControllersWithInteractivePop.add(navigationController)
	}

	private func handleNativePopIfNeeded(
		in navigationController: UINavigationController
	) {
		guard
			let fromVC = navigationController.transitionCoordinator?.viewController(forKey: .from) ?? popCandidates[navigationController],
			!navigationController.viewControllers.contains(fromVC)
		else {
			popCandidates.removeValue(forKey: navigationController)
			return
		}

		popCandidates.removeValue(forKey: navigationController)
		presentableControllers = presentableControllers.filter { $0 != fromVC }
		transitions.removeValue(forKey: fromVC)
		runBackAction(for: fromVC)
		runCompletion(for: fromVC)
	}
}

extension DefaultRouter: UINavigationControllerDelegate {
	func navigationController(
		_ navigationController: UINavigationController,
		willShow viewController: UIViewController,
		animated: Bool
	) {
		popCandidates[navigationController] = navigationController.transitionCoordinator?.viewController(forKey: .from)
	}

    func navigationController(_ navigationController: UINavigationController, animationControllerFor operation: UINavigationController.Operation, from fromVC: UIViewController, to toVC: UIViewController) -> UIViewControllerAnimatedTransitioning? {

        return transitions[toVC]?.animationController?(forPresented: toVC, presenting: toVC, source: fromVC)
    }

	func navigationController(
		_ navigationController: UINavigationController,
		didShow viewController: UIViewController,
		animated: Bool
	) {
		configureInteractivePopGesture(for: navigationController)
		handleNativePopIfNeeded(in: navigationController)
	}
}

extension DefaultRouter: UIGestureRecognizerDelegate {
	func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
		guard let navigationController = navigationControllersWithInteractivePop.allObjects.first(
			where: { $0.interactivePopGestureRecognizer === gestureRecognizer }
		) else {
			return false
		}

		return navigationController.viewControllers.count > 1 && navigationController.transitionCoordinator == nil
	}
}

extension DefaultRouter: UIAdaptivePresentationControllerDelegate {
	func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
		let vc = presentationController.presentedViewController
		presentableControllers = presentableControllers.filter { $0 != vc }
		runCompletion(for: vc)
	}
}
