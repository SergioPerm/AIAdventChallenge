//
//  UICollectionReusableView.swift
//  AIAdvent
//
//  Created by Sergio Lechini on 04.11.2023.
//  Copyright © 2023 Sergio Lechini. All rights reserved.
//

import UIKit

extension UICollectionReusableView {
	static var className: String {
		if let classString = NSStringFromClass(self).components(separatedBy: CharacterSet(charactersIn: ".")).last {
			return classString
		}
		
		return String(describing: self)
	}
}
