import UIKit

@MainActor
final class DesignWindow: UIWindow {
    static let fixedSize = CGSize(width: 393, height: 852)
    /// iPhone SE (3rd generation): 375 x 667 points, no notch and no home indicator.
    static let compactSize = CGSize(width: 375, height: 667)

    private let windowSize: CGSize

    init(size: CGSize = DesignWindow.fixedSize) {
        windowSize = size
        let foregroundScene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        if let foregroundScene {
            super.init(windowScene: foregroundScene)
        } else {
            super.init(frame: CGRect(origin: .zero, size: size))
        }
        frame = CGRect(origin: .zero, size: size)
        overrideUserInterfaceStyle = .dark
        traitOverrides.preferredContentSizeCategory = .large
        traitOverrides.displayScale = 3
        layer.contentsScale = 3
    }

    override var safeAreaInsets: UIEdgeInsets {
        windowSize == Self.compactSize
            ? UIEdgeInsets(top: 20, left: 0, bottom: 0, right: 0)
            : UIEdgeInsets(top: 59, left: 0, bottom: 34, right: 0)
    }

    required init?(coder: NSCoder) {
        fatalError("DesignWindow is created programmatically.")
    }
}
