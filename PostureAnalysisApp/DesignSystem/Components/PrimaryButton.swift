import SwiftUI

struct PrimaryButton: View {
    enum Variant {
        case gradient
        case white
        /// Home's dark-slate button, for reskinned menus.
        case rePhase
    }

    enum Size {
        case standard
        case sticky

        var height: CGFloat {
            switch self {
            case .standard: return Metrics.Size.primaryCTA
            case .sticky: return Metrics.Size.stickyCTA
            }
        }
    }

    let title: String
    var icon: String? = nil
    var iconFontSize: CGFloat = 22
    var contentSpacing: CGFloat = 6
    var variant: Variant = .gradient
    var size: Size = .standard
    var cue: SynthCue? = .menuSelect
    let action: () -> Void

    var body: some View {
        TapButton(cue: cue, action: action) {
            HStack(spacing: contentSpacing) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: iconFontSize, weight: .bold, design: .rounded))
                }
                Text(title)
                    .font(variant == .rePhase ? HomeStyle.button : .system(size: 18, weight: .black, design: .rounded))
            }
            .frame(maxWidth: .infinity)
            .frame(height: size.height)
            .foregroundStyle(foregroundColor)
            .background(background)
            .clipShape(shape)
            .shadow(color: shadowColor, radius: 14, x: 0, y: 7)
        }
        .buttonStyle(.tap(.card))
        // The button's height is fixed, so the scaling Re:Phase label stops at the first accessibility size.
        .dynamicTypeSize(...(variant == .rePhase ? DynamicTypeSize.accessibility1 : .accessibility5))
        .contentShape(shape)
        .accessibilityLabel(title)
    }

    private var shape: AnyShape {
        variant == .rePhase ? AnyShape(RePhaseButtonShape()) : AnyShape(Capsule())
    }

    @ViewBuilder
    private var background: some View {
        switch variant {
        case .gradient:
            GradientTokens.trainHero
        case .white:
            Color.white
        case .rePhase:
            RePhaseColors.buttonGradient
        }
    }

    private var foregroundColor: Color {
        switch variant {
        case .gradient, .rePhase: return .white
        case .white: return Color(hex: 0x4A23C9)
        }
    }

    private var shadowColor: Color {
        switch variant {
        case .gradient: return Color(hex: 0x7C4DFF, alpha: 0.3)
        case .white, .rePhase: return .clear
        }
    }
}

#Preview("Primary Button · Gradient") {
    ZStack {
        ColorTokens.palette().backgroundPrimary.ignoresSafeArea()
        PrimaryButton(title: "Start Exercise", icon: "play.fill", action: {})
            .padding(.horizontal, Metrics.Spacing.screenMargin)
    }
}

#Preview("Primary Button · White") {
    ZStack {
        ColorTokens.palette().backgroundPrimary.ignoresSafeArea()
        PrimaryButton(title: "Start Routine", icon: "play.fill", variant: .white, action: {})
            .padding(.horizontal, Metrics.Spacing.screenMargin)
    }
}
