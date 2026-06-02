//
//  Array.swift
//  AIAdvent
//
//  Created by Sergio Lechini on 22.06.2021.
//  Copyright © 2021 Sergio Lechini. All rights reserved.
//

import Foundation

extension Array where Element: Hashable {
    func difference(from other: [Element]) -> [Element] {
        let thisSet = Set(self)
        let otherSet = Set(other)
        return Array(thisSet.symmetricDifference(otherSet))
    }
}
