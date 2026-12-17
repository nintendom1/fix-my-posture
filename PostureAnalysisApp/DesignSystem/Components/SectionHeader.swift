import SwiftUI

struct SectionHeader: View {
    let title: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil
    var appearance: ColorAppearance = .dark

    private var palette: ColorPalette { ColorTokens.palette(for: appearance) }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            if appearance == .light {
                Text(title)
                    .font(HomeStyle.sectionHeading)
                    .foregroundStyle(palette.textPrimary)
            } else {
                Text(title)
                    .textStyle(.title2)
                    .foregroundStyle(palette.textPrimary)
            }

            Spacer(minLength: Metrics.Spacing.small)

            if let actionTitle, let action {
                TapButton(action: action) {
                    Text(actionTitle)
                        .font(appearance == .light ? HomeStyle.button : .system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(palette.tabActive)
                        .frame(minHeight: Metrics.Size.tapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.tap(.control))
                .designAnchor("component.sectionHeader.action")
            }
        }
        .frame(maxWidth: .infinity, minHeight: Metrics.Size.tapTarget, alignment: .leading)
    }
}

#Preview("Section Header") {
    ZStack {
        ColorTokens.palette().backgroundPrimary.ignoresSafeArea()
        SectionHeader(title: "Quick Start", actionTitle: "All Exercises", action: {})
            .padding(.horizontal, Metrics.Spacing.screenMargin)
    }
}
