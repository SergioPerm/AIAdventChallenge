import Foundation

@main
struct DocumentIndexDecodeSmoke {
	static func main() throws {
		guard CommandLine.arguments.count == 2 else {
			throw SmokeError.missingManifestPath
		}
		let data = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
		let result = try JSONDecoder.documentIndexDecoder.decode(
			DocumentIndexBuildResult.self,
			from: data
		)
		guard result.status == "completed",
			result.embeddingModel == "embeddinggemma",
			result.embeddingDimension > 0,
			result.fixed.chunkCount > 0,
			result.structural.chunkCount > 0
		else {
			throw SmokeError.invalidCompletedIndex
		}
		print("Document index Swift decode smoke test passed")
	}
}

private enum SmokeError: Error {
	case missingManifestPath
	case invalidCompletedIndex
}
