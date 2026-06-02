// swift-tools-version: 6.0

import PackageDescription

let package = Package(
	name: "Dependencies",
	platforms: [
		.iOS(.v16),
	],
	products: [
		.library(
			name: "Dependencies",
			targets: ["Dependencies"]
		),
	],
	dependencies: [
		.package(url: "https://github.com/ivlevAstef/DITranquillity.git", from: "5.0.0"),
		.package(url: "https://github.com/mac-cain13/R.swift", .upToNextMajor(from: "7.8.0")),
		.package(url: "https://github.com/SnapKit/SnapKit.git", .upToNextMajor(from: "5.7.1")),
		.package(url: "https://github.com/apple/swift-collections.git", .upToNextMajor(from: "1.1.0")),
		.package(url: "https://github.com/stephencelis/SQLite.swift.git", from: "0.15.3"),
		.package(url: "https://github.com/groue/GRDB.swift.git", .upToNextMinor(from: "7.4.1")),

		.package(path: "../PersistentStore"),
		.package(path: "../CoreModels"),
		.package(path: "../DI"),
		.package(path: "../Utils"),
		.package(path: "../../Shared/UDStorage"),
		.package(path: "../../Shared/NetworkClient"),
		.package(path: "../../Shared/CommonUIKit"),
	],
	targets: [
		.target(
			name: "Dependencies",
			dependencies: [
				.product(name: "DITranquillity", package: "DITranquillity"),
				.product(name: "RswiftLibrary", package: "R.swift"),
				.product(name: "SnapKit", package: "SnapKit"),
				.product(name: "SQLite", package: "SQLite.swift"),
				.product(name: "OrderedCollections", package: "swift-collections"),
				.product(name: "GRDB", package: "GRDB.swift"),
				"PersistentStore",
				"CoreModels",
				"DI",
				"Utils",
				"UDStorage",
				"NetworkClient",
				"CommonUIKit",
			]
		),
	]
)
