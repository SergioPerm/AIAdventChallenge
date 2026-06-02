//
//  FileImporterModifier.swift
//  AIAdvent
//
//  Created by Сергей Лепинин on 25/05/2025.
//  Copyright © 2025 Sergio Lechini. All rights reserved.
//

import SwiftUI


struct FileImporterModifier: ViewModifier {
	@Binding var isPresented: Bool
	var onSuccess: (URL) -> Void
	var onFailure: (Error) -> Void

	func body(content: Content) -> some View {
		content.fileImporter(
			isPresented: $isPresented,
			allowedContentTypes: [.plainText],
			allowsMultipleSelection: false
		) { result in
			switch result {
			case let .success(urls):
				if let url = urls.first {
					onSuccess(url)
				}
			case let .failure(error):
				onFailure(error)
			}
		}
	}
}
