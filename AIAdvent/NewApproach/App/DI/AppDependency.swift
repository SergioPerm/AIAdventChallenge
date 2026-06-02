import DITranquillity
import NetworkClient
import UIKit

@MainActor
final class AppDependency: @preconcurrency DIPart {
	static func load(container: DIContainer) {
		container.register {
			DefaultRouter(rootViewController: UIViewController())
		}
		.as(Router.self)
		.lifetime(.perContainer(.weak))

		container.register {
			NetworkClient(
				downloader: URLSession.shared,
				requestMaker: RequestMaker(host: "api.openai.com")
			)
		}
		.lifetime(.perRun(.strong))

		container.register(MainCoordinator.init(router:))
			.lifetime(.perRun(.strong))
	}
}
