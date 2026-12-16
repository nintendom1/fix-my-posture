import SwiftUI

struct EmptyStateTile: View {
    let title: String
    let message: String
    let icon: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil
    /// Reskinned screens pass `.light`.
    var appearance: ColorAppearance = .dark

    private var palette: ColorPalette { ColorTokens.palette(for: appearance) }
    private var isLight: Bool { appearance == .light }

    var body: some View {
        let palette = ColorTokens.palette(for: appearance)
        return VStack(spacing: Metrics.Spacing.medium) {
            Image(systemName: icon)
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundStyle(palette.tabActive)
                .frame(width: 48, height: 48)
                .background(palette.brand.opacity(0.16), in: RoundedRectangle(cornerRadius: Metrics.Radius.thumbnail))

            VStack(spacing: Metrics.Spacing.xSmall) {
                Text(title)
                    .modifier(EmptyStateText(isLight: isLight, light: HomeStyle.sectionHeading, dark: .headline))
                    .foregroundStyle(palette.textPrimary)
                    .multilineTextAlignment(.center)
                Text(message)
                    .modifier(EmptyStateText(isLight: isLight, light: HomeStyle.body, dark: .caption1))
                    .foregroundStyle(palette.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let actionTitle, let action {
                CapsuleButton(title: actionTitle, appearance: appearance, action: action)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(Metrics.Spacing.large)
        .modifier(EmptyStateSurface(isLight: isLight))
    }
}

private struct EmptyStateText: ViewModifier {
    let isLight: Bool
    let light: Font
    let dark: Typography.Style

    func body(content: Content) -> some View {
        if isLight {
            content.font(light)
        } else {
            content.textStyle(dark)
        }
    }
}

private struct EmptyStateSurface: ViewModifier {
    let isLight: Bool

    func body(content: Content) -> some View {
        if isLight {
            content.homeGlass(opacity: 0.6)
        } else {
            content.background {
                RoundedRectangle(cornerRadius: Metrics.Radius.card)
                    .fill(ColorTokens.palette().backgroundCard)
                    .overlay {
                        RoundedRectangle(cornerRadius: Metrics.Radius.card)
                            .strokeBorder(ColorTokens.palette().borderCard, lineWidth: 1)
                    }
            }
        }
    }
}

#Preview("Empty State Tile") {
    ZStack {
        ColorTokens.palette().backgroundPrimary.ignoresSafeArea()
        EmptyStateTile(
            title: "No sets yet",
            message: "Save a routine to get started.",
            icon: "dumbbell.fill",
            actionTitle: "Create Routine",
            action: {}
        )
        .padding(.horizontal, Metrics.Spacing.screenMargin)
    }
}
