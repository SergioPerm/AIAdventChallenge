//
//  UtilityDependency.swift
//  AIAdvent
//
//  Created by Сергей Лепинин on 25/12/2024.
//  Copyright © 2024 Sergio Lechini. All rights reserved.
//

import UIKit
import DITranquillity

final class UtilityDI: DIPart {
	static func load(container: DIContainer) {
		container.register(AlertsDemonstrator.init).lifetime(.perRun(.strong))
	}
}
