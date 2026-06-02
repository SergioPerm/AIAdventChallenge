//
//  FileURLPrefixes.swift
//  AIAdvent
//
//  Created by Сергей Лепинин on 07/12/2024.
//  Copyright © 2024 Sergio Lechini. All rights reserved.
//

import Foundation

public enum FileURLPrefixes {
	case file
	case shared

	public var prefix: String {
		switch self {
			case .file: return "file"
			case .shared: return "shareddocuments"
		}
	}
}
