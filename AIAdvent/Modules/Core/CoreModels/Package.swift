// swift-tools-version: 6.0

import PackageDescription

let package = Package(
	name: "CoreModels",
	platforms: [
		.iOS(.v16),
		.macOS(.v13),
	],
	products: [
		.library(
			name: "CoreModels",
			targets: ["CoreModels"]
		),
	],
	targets: [
		.target(name: "CoreModels"),
	]
)
