import SwiftUI

struct CapsuleButton: View {
    let title: String
    var icon: String? = nil
    /// nil uses the appearance's primary text color.
    var tint: Color? = nil
    var appearance: ColorAppearance = .dark
    var cue: SynthCue? = .menuSelect
    let action: () -> Void

    private var palette: ColorPalette { ColorTokens.palette(for: appearance) }

    private var shape: AnyShape {
        appearance == .light ? AnyShape(RePhaseButtonShape()) : AnyShape(Capsule())
    }

    var body: some View {
        TapButton(cue: cue, action: action) {
            HStack(spacing: Metrics.Spacing.xSmall) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                }
                Text(title)
                    .font(appearance == .light ? HomeStyle.button : .system(size: 14, weight: .black, design: .rounded))
            }
            .padding(.horizontal, Metrics.Spacing.medium)
            .frame(minHeight: Metrics.Size.capsuleButtonVisual)
            .background(
                appearance == .light ? RePhaseColors.memoryGlass : palette.backgroundPrimary.opacity(0.55),
                in: shape
            )
            .foregroundStyle(tint ?? palette.textPrimary)
            .frame(minHeight: Metrics.Size.tapTarget)
            .contentShape(shape)
        }
        .buttonStyle(.tap(.control))
    }
}

#Preview("Capsule Button") {
    ZStack {
        ColorTokens.palette().backgroundPrimary.ignoresSafeArea()
        CapsuleButton(title: "How to Do It", icon: "info.circle", action: {})
    }
}
