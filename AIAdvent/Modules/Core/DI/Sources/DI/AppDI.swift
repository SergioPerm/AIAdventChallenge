// The Swift Programming Language
// https://docs.swift.org/swift-book

import Foundation
import DITranquillity

public enum AppDI {
	public static let container: DIContainer = DIContainer()

	public static func resolve<T>() -> T {
		return container.resolve()
	}
	
	public static func resolve<T, Tag>(withTag: Tag.Type) -> T {
		return container.resolve(tag: withTag)
	}

	public static func resolve<T>(args: AnyArguments) -> T {
		return container.resolve(args: args)
	}
}
