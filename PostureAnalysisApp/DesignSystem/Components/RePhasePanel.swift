import SwiftUI

/// Re:Phase glass panel: translucent white fill, 1 pt white border, the prototype's
/// `border-radius: 5px 17px 5px 5px`, and a 43 x 2 mint accent bar on the top leading edge.
struct RePhasePanelShape: Shape {
    static let topLeadingRadius: CGFloat = 5
    static let topTrailingRadius: CGFloat = 17
    static let bottomTrailingRadius: CGFloat = 5
    static let bottomLeadingRadius: CGFloat = 5

    func path(in rect: CGRect) -> Path {
        UnevenRoundedRectangle(
            topLeadingRadius: Self.topLeadingRadius,
            bottomLeadingRadius: Self.bottomLeadingRadius,
            bottomTrailingRadius: Self.bottomTrailingRadius,
            topTrailingRadius: Self.topTrailingRadius,
            style: .continuous
        ).path(in: rect)
    }
}

private struct RePhasePanelModifier: ViewModifier {
    static let accentSize = CGSize(width: 43, height: 2)

    func body(content: Content) -> some View {
        content
            .background(
                RePhasePanelShape().fill(
                    LinearGradient(
                        colors: [Color(hex: 0xFFFFFF, alpha: 0.875), Color(hex: 0xF4FAF9, alpha: 0.745)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                // On the background shape only. A shadow on the whole card redraws every label and image in it off
                // screen on each frame of a transition, which stalled the Routines tab.
                .shadow(color: Color(hex: 0x38596B, alpha: 0.05), radius: 7, x: 0, y: 3)
            )
            .overlay(RePhasePanelShape().stroke(Color.white, lineWidth: 1))
            .overlay(alignment: .topLeading) {
                Rectangle()
                    .fill(RePhaseColors.panelAccent)
                    .frame(width: Self.accentSize.width, height: Self.accentSize.height)
                    .accessibilityHidden(true)
            }
    }
}

extension View {
    /// Wraps the view in a Re:Phase glass panel.
    func rePhasePanel() -> some View {
        modifier(RePhasePanelModifier())
    }
}
