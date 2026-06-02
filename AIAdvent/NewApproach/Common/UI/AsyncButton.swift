//
//  AsyncButton.swift
//  AIAdvent
//
//  Created by Сергей Лепинин on 23/03/2025.
//  Copyright © 2025 Sergio Lechini. All rights reserved.
//

import SwiftUI

// TECHDEBT: Перенести в модуль Core/CommonUI
struct AsyncButton<Label: View>: View {
	enum ActionOption: CaseIterable {
		case disableButton
		case showProgressView
	}

	var action: () async -> Void
	var actionOptions = Set(ActionOption.allCases)
	@ViewBuilder var label: () -> Label

	@State private var isDisabled = false
	@State private var showProgressView = false

	var body: some View {
		Button(
			action: {
				if actionOptions.contains(.disableButton) {
					isDisabled = true
				}
			
				Task {
					var progressViewTask: Task<Void, Error>?

					if actionOptions.contains(.showProgressView) {
						progressViewTask = Task {
							try await Task.sleep(nanoseconds: 150_000_000)
							showProgressView = true
						}
					}

					await action()
					progressViewTask?.cancel()

					isDisabled = false
					showProgressView = false
				}
			},
			label: {
				ZStack {
					label().opacity(showProgressView ? 0 : 1)

					if showProgressView {
						ProgressView()
					}
				}
			}
		)
		.disabled(isDisabled)
	}
}

extension AsyncButton where Label == Text {
	init(_ label: String,
		 actionOptions: Set<ActionOption> = Set(ActionOption.allCases),
		 action: @escaping () async -> Void) {
		self.init(action: action) {
			Text(label)
		}
	}
}

extension AsyncButton where Label == Image {
	init(systemImageName: String,
		 actionOptions: Set<ActionOption> = Set(ActionOption.allCases),
		 action: @escaping () async -> Void) {
		self.init(action: action) {
			Image(systemName: systemImageName)
		}
	}
}
