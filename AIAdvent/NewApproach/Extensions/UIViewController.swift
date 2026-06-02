//
//  UIViewController.swift
//  AIAdvent
//
//  Created by Sergio Lechini on 31.05.2021.
//  Copyright © 2021 Sergio Lechini. All rights reserved.
//

import UIKit

extension UIViewController {
    func getFirstViewForType<T: UIView>(viewType: T.Type) -> T? {
        let result = view.subviews.compactMap {$0 as? T}
        
        if result.isEmpty {
            return nil
        }
        
        return result.first
    }
    
    func add(_ child: UIViewController) {
        addChild(child)
        view.addSubview(child.view)
        child.didMove(toParent: self)
    }
    
    func add(_ child: UIViewController, atIndex: Int) {
        addChild(child)
        view.insertSubview(child.view, at: atIndex)
        child.didMove(toParent: self)
    }
        
    func remove() {
        willMove(toParent: nil)
        view.removeFromSuperview()
        removeFromParent()
    }
    
	func getSaveAreaLayoutGuide() -> UILayoutGuide {
		UIApplication.shared.connectedScenes
			.compactMap { $0 as? UIWindowScene }
			.flatMap(\.windows)
			.first(where: \.isKeyWindow)?
			.safeAreaLayoutGuide ?? UILayoutGuide()
	}
}
