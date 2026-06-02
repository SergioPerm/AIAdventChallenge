//
//  FileStorageFolder.swift
//  AIAdvent
//
//  Created by Сергей Лепинин on 07/12/2024.
//  Copyright © 2024 Sergio Lechini. All rights reserved.
//

import Foundation

public enum FileStorageFolder {
	case export

	public var name: String {
		switch self {
			case .export:
				return "Export"
		}
	}
}
