//
//  PresentableHostingVC.swift
//  AIAdvent
//
//  Created by Sergio Lechini on 02.08.2023.
//  Copyright © 2023 Sergio Lechini. All rights reserved.
//

import SwiftUI

final class PresentableHostingVC<Content>:
	UIHostingController<Content>,
	PresentableController where Content: View
{
	private let withoutNavbar: Bool
	var flow: (any CoordinatorFlow)? { nil }

	var output: (any CoordinatorOutput)? = nil

	var presentableControllerViewType: PresentableControllerViewType = .presentWithTransition
	var router: Router?

	// MARK: Init
	init(
		rootView: Content,
		router: Router? = nil,
		presentableControllerViewType: PresentableControllerViewType,
		withoutNavbar: Bool = false
	) {
		self.router = router
		self.presentableControllerViewType = presentableControllerViewType
		self.withoutNavbar = withoutNavbar

		super.init(rootView: rootView)
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	override func viewWillDisappear(_ animated: Bool) {
		super.viewWillDisappear(animated)
		if withoutNavbar {
			navigationController?.setNavigationBarHidden(false, animated: animated)
		}
	}

	override func viewWillAppear(_ animated: Bool) {
		super.viewWillAppear(animated)
		if withoutNavbar {
			navigationController?.setNavigationBarHidden(true, animated: false)
		} else {
			navigationController?.setNavigationBarHidden(true, animated: false)
			navigationController?.setNavigationBarHidden(false, animated: animated)
		}
	}
}
