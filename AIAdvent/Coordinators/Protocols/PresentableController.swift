//
//  PresentableController.swift
//  AIAdvent
//
//  Created by Sergio Lechini on 29.05.2021.
//  Copyright © 2021 Sergio Lechini. All rights reserved.
//

import UIKit

enum PresentableControllerViewType {
    case containerChild
    case mainNavigationStack
    //case mainNavigationStackWithTransition
    //case selfNavigationStack
    //case selfNavigationStackWithTransition
	case present(style: UIModalPresentationStyle)
    case presentWithTransition
}

protocol PresentableController: UIViewController, AnyObject {
	associatedtype Output

	var output: Output? { get set }
    var presentableControllerViewType: PresentableControllerViewType { get set }
    var router: Router? { get set }
	var flow: CoordinatorFlow? { get }

    func getNavigationController() -> UINavigationController?
}

extension PresentableController {
    func getNavigationController() -> UINavigationController? {
        return navigationController
    }
}
