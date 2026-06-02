import UIKit

final class NavigationBackButton: UIButton {
	init() {
		super.init(frame: .zero)
		setup()
	}

	@available(*, unavailable)
	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}
}

private extension NavigationBackButton {
	func setup() {
		let image = UIImage(systemName: "chevron.left")
		setImage(image, for: .normal)
		tintColor = .label
		contentMode = .scaleAspectFit
		accessibilityLabel = "Back"
	}
}
