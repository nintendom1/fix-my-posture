import SwiftUI

/// Dark-slate primary button: buttonStart to buttonEnd gradient, white text.
struct RePhasePrimaryButtonStyle: ButtonStyle {
    static let minimumHeight: CGFloat = 44

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Typography.rePhaseBody.weight(.semibold))
            .foregroundStyle(Color.white)
            .padding(.horizontal, Metrics.Spacing.large)
            .frame(maxWidth: .infinity, minHeight: Self.minimumHeight)
            .background(RePhaseButtonShape().fill(RePhaseColors.buttonGradient))
            .overlay(RePhaseButtonShape().fill(Color.black.opacity(configuration.isPressed ? 0.14 : 0)))
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .contentShape(RePhaseButtonShape())
    }
}

/// Soft mint start button: mint gradient, ink text.
struct RePhaseStartButtonStyle: ButtonStyle {
    static let minimumHeight: CGFloat = 44

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Typography.rePhaseBody.weight(.semibold))
            .foregroundStyle(RePhaseColors.ink)
            .padding(.horizontal, Metrics.Spacing.large)
            .frame(maxWidth: .infinity, minHeight: Self.minimumHeight)
            .background(RePhaseButtonShape().fill(RePhaseColors.startButtonGradient))
            .overlay(RePhaseButtonShape().fill(Color.black.opacity(configuration.isPressed ? 0.08 : 0)))
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .contentShape(RePhaseButtonShape())
    }
}

/// The prototype's button corner shape, `border-radius: 3px 13px 3px 3px`.
struct RePhaseButtonShape: Shape {
    func path(in rect: CGRect) -> Path {
        UnevenRoundedRectangle(
            topLeadingRadius: 3,
            bottomLeadingRadius: 3,
            bottomTrailingRadius: 3,
            topTrailingRadius: 13,
            style: .continuous
        ).path(in: rect)
    }
}

extension ButtonStyle where Self == RePhasePrimaryButtonStyle {
    static var rePhasePrimary: RePhasePrimaryButtonStyle { RePhasePrimaryButtonStyle() }
}

extension ButtonStyle where Self == RePhaseStartButtonStyle {
    static var rePhaseStart: RePhaseStartButtonStyle { RePhaseStartButtonStyle() }
}
