import SwiftUI

/// The companion hero: the full sprite over the gym backdrop, bottom anchored so the waist crop never shows, with the
/// Continue Story button. Direct Training does not depend on it.
struct HomeCompanionHeroView: View {
    static let height: CGFloat = 170
    /// Height of the picture (backdrop and sprite) when the hero stacks at accessibility text sizes.
    static let stackedPictureHeight: CGFloat = 150

    let onContinue: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: 0) {
                    picture.frame(height: Self.stackedPictureHeight)
                    copy
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RePhaseColors.porcelain.opacity(0.9))
                }
            } else {
                ZStack(alignment: .bottomLeading) {
                    picture
                    LinearGradient(
                        colors: [RePhaseColors.porcelain.opacity(0.94), RePhaseColors.porcelain.opacity(0.6), .clear],
                        startPoint: .leading,
                        endPoint: UnitPoint(x: 0.72, y: 0.5)
                    )
                    .allowsHitTesting(false)
                    copy
                        .padding(14)
                        .frame(maxWidth: 196, alignment: .leading)
                }
                .frame(height: Self.height)
            }
        }
        .clipShape(RePhasePanelShape())
        .overlay(RePhasePanelShape().stroke(Color.white, lineWidth: 1))
        .shadow(color: Color(hex: 0x38596B, alpha: 0.08), radius: 8, x: 0, y: 3)
    }

    private var picture: some View {
        ZStack(alignment: .bottom) {
            GymBackdrop(focus: 1, overlayOpacity: 0.28)
            // The sprite is cropped at the waist. Its bottom edge sits on the picture's bottom edge.
            CompanionSpriteView(art: .full, expression: "smile")
                .padding(.leading, dynamicTypeSize.isAccessibilitySize ? 0 : 190)
        }
    }

    private var copy: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("A new scene awaits in the shared gym.")
                .font(HomeStyle.serif(.subheadline))
                .foregroundStyle(HomeStyle.ink)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: onContinue) {
                Text(HomeAccessibility.continueStory)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                    .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 1 : 0.8)
                    .multilineTextAlignment(.center)
            }
            .buttonStyle(.rePhasePrimary)
            .accessibilityIdentifier("home.continueStory")
            .accessibilityLabel(HomeAccessibility.continueStory)
        }
    }
}
