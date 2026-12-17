import SwiftUI

/// The one place for transition and press timings. Views use these instead of literals.
enum Motion {
    /// Overlays (story, opening) appear and leave over this.
    static let overlayDuration = 0.25
    /// The shorter duration used with Reduce Motion.
    static let reducedDuration = TimelineMath.reducedFadeDuration
    static let tabChangeDuration = 0.1
    static let tabChangeOffset: Double = 12

    static let blurRadius: CGFloat = 12

    static let pressSpring = Animation.spring(response: 0.25, dampingFraction: 0.6)
    static let pressDim = 0.06
    static let reducedPressDim = 0.14
}

private struct BlurFadeModifier: ViewModifier {
    let radius: CGFloat
    let opacity: Double

    func body(content: Content) -> some View {
        content.blur(radius: radius).opacity(opacity)
    }
}

extension AnyTransition {
    /// Blurs in and out. The opacity goes with it, because a blur alone cannot hide a view.
    static var blurFade: AnyTransition {
        .modifier(active: BlurFadeModifier(radius: Motion.blurRadius, opacity: 0),
                  identity: BlurFadeModifier(radius: 0, opacity: 1))
    }
}
