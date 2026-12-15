import SwiftUI

/// Re:Phase values Home and its overlays share. Colors come from `RePhaseColors`; type scales with Dynamic Type.
enum HomeStyle {
    static let margin: CGFloat = 20
    static let sectionSpacing: CGFloat = 12
    static let ink = RePhaseColors.ink
    static let muted = RePhaseColors.mutedInk

    /// System serif for display text.
    static func serif(_ style: Font.TextStyle, weight: Font.Weight = .semibold) -> Font {
        .system(style, design: .serif).weight(weight)
    }

    /// System sans for function text.
    static func sans(_ style: Font.TextStyle, weight: Font.Weight = .regular) -> Font {
        .system(style, design: .default).weight(weight)
    }
}

/// The light ambient ground behind Home, drawn with the Re:Phase ambient gradient.
struct HomeBackground: View {
    var body: some View {
        RePhaseColors.ambientGradient
            .ignoresSafeArea()
            .accessibilityHidden(true)
    }
}

/// The prototype's reflection sweep, glass sheen and flare, drawn from `Frame` values. Each is a plain gradient that
/// moves with the timeline; nothing here blurs live.
struct RePhaseSheenView: View {
    var reflectionOpacity: Double = 0
    /// Horizontal travel of the reflection in percent of the width, -95...95.
    var reflectionOffsetPercent: Double = 0
    var glassOpacity: Double = 0
    /// Horizontal travel of the glass sheen in percent of the width, 100...-100.
    var glassOffsetPercent: Double = 0
    var flareOpacity: Double = 0
    var flareCenter = UnitPoint(x: 0.72, y: 0.36)

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let height = proxy.size.height
            ZStack {
                if flareOpacity > 0.001 {
                    RadialGradient(
                        colors: [Color.white.opacity(0.95), Color.white.opacity(0.35), Color.white.opacity(0)],
                        center: flareCenter,
                        startRadius: 0,
                        endRadius: max(width, height) * 0.6
                    )
                    .opacity(flareOpacity)
                }
                if glassOpacity > 0.001 {
                    LinearGradient(
                        colors: [Color.white.opacity(0), Color.white.opacity(0.7), Color.white.opacity(0)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(width: width * 0.6, height: height * 1.5)
                    .rotationEffect(.degrees(12))
                    .offset(x: width * glassOffsetPercent / 100 * 0.8)
                    .opacity(glassOpacity)
                }
                if reflectionOpacity > 0.001 {
                    LinearGradient(
                        colors: [Color.white.opacity(0), RePhaseColors.mint.opacity(0.55), Color.white.opacity(0)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(width: width * 0.22, height: height * 1.5)
                    .rotationEffect(.degrees(-14))
                    .offset(x: width * reflectionOffsetPercent / 100 * 0.6)
                    .opacity(reflectionOpacity)
                }
            }
            .frame(width: width, height: height)
            .clipped()
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
