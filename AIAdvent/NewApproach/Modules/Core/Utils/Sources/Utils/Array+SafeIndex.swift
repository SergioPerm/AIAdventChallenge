//
//  File.swift
//  Utils
//
//  Created by Сергей Лепинин on 30/05/2025.
//

import Foundation

public extension Collection {
	subscript (safe index: Int) -> Element? {
		return index < count ? self[self.index(startIndex, offsetBy: index)] : nil
	}
}

public extension MutableCollection {
	subscript(safe index: Index) -> Element? {
		get {
			return indices.contains(index) ? self[index] : nil
		}

		set(newValue) {
			if let newValue = newValue, indices.contains(index) {
				self[index] = newValue
			}
		}
	}
}
