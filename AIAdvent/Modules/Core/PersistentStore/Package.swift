// swift-tools-version: 6.0

import PackageDescription

let package = Package(
	name: "PersistentStore",
	platforms: [
		.iOS(.v16),
		.macOS(.v13),
	],
	products: [
		.library(
			name: "PersistentStore",
			targets: ["PersistentStore"]
		),
	],
	dependencies: [
		.package(url: "https://github.com/groue/GRDB.swift.git", .upToNextMajor(from: "7.4.1")),
	],
	targets: [
		.target(
			name: "PersistentStore",
			dependencies: [
				.product(name: "GRDB", package: "GRDB.swift"),
			]
		),
	]
)
