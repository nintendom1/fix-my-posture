import UIKit

/// Which ways the app may turn. An ordinary iPhone is portrait-only; a foldable also turns sideways, so its outer
/// screen can stand in tent mode. Pure, so it is tested with literals.
enum OrientationPolicy {
    static func supported(isFoldable: Bool) -> UIInterfaceOrientationMask {
        isFoldable ? [.portrait, .landscapeLeft, .landscapeRight] : .portrait
    }
}

#if compiler(>=6.4)
/// Answers which ways a window may turn. Info.plist says portrait, and iOS 27 asks here instead.
@available(iOS 27.1, *)
final class TurningSceneDelegate: NSObject, UIWindowSceneDelegate {
    func supportedInterfaceOrientations(for windowScene: UIWindowScene) -> UIInterfaceOrientationMask {
        OrientationPolicy.supported(isFoldable: FoldableProbe.shared.cachedAnswer ?? false)
    }
}
#endif

/// Learns whether this phone is a foldable from its hinge: `UIHingeInteraction` reports a hinge on a foldable (even
/// closed) and nothing on an ordinary iPhone. It needs no camera and no permission, and its callback is on the main
/// queue. The hinge answers only "is this a foldable", never which layout; the first report comes shortly after launch.
@MainActor
final class FoldableProbe {
    static let shared = FoldableProbe()

    /// The answer once known; nil until the first hinge report. Ordinary iPhones are never told otherwise.
    private(set) var cachedAnswer: Bool?
    private var observed: Set<ObjectIdentifier> = []
    /// Called when a foldable is first recognised, to ask UIKit to re-read the supported orientations.
    var onFoldable: (() -> Void)?

    /// Starts watching the hinge in `view`'s window, once per window. iOS 27.1 or later; before that no phone is a
    /// foldable to this app.
    func observe(_ view: UIView) {
        #if compiler(>=6.4)
        if #available(iOS 27.1, *) {
            guard let window = view.window, observed.insert(ObjectIdentifier(window)).inserted else { return }
            window.addInteraction(UIHingeInteraction { [weak self] _, update in
                guard let self else { return }
                let foldable = update.hinge != nil
                if foldable, cachedAnswer != true {
                    cachedAnswer = true
                    onFoldable?()
                } else if cachedAnswer == nil {
                    cachedAnswer = foldable
                }
            })
        }
        #endif
    }

    /// Asks every window's root controller to re-read which orientations are allowed.
    static func refreshSupportedOrientations() {
        for scene in UIApplication.shared.connectedScenes {
            for window in (scene as? UIWindowScene)?.windows ?? [] {
                window.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
            }
        }
    }
}
