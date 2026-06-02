//
//  File.swift
//  Utils
//
//  Created by Сергей Лепинин on 30/05/2025.
//

import Foundation

public extension String {
	static func encoding(from charsetName: String) -> String.Encoding? {
		let cfEncoding = CFStringConvertIANACharSetNameToEncoding(charsetName as CFString)
		if cfEncoding == kCFStringEncodingInvalidId {
			return nil
		}
		
		let nsEncoding = CFStringConvertEncodingToNSStringEncoding(cfEncoding)
		return String.Encoding(rawValue: nsEncoding)
	}
}
