import SwiftUI

/// Copy for the launch invitation, kept together for the wording scan.
enum AdaptiveInvitationCopy {
    static let title = "Adaptive Training"
    static let body = "Find a comfortable starting point in a few minutes. A few tiny samples, then a short session each day."
    static let findStartingPoint = "Find your starting point"
    static let notNow = "Not now"

    static let all = [title, body, findStartingPoint, notNow]
}

/// Invites the user to find a starting point before the first session.
struct AdaptiveInvitationSheet: View {
    let onAccept: () -> Void
    let onNotNow: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private static let notNowOutset = EdgeInsets.vertical(2)

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            // At the largest text the words outgrow the sheet: they scroll, and the two buttons stay where they are.
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text(AdaptiveInvitationCopy.title)
                        .font(HomeStyle.storyHeading)
                        .foregroundStyle(ColorTokens.palette(for: .light).textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("adaptiveInvitationTitle")
                        .designAnchor("adaptive.title", role: .text,
                                      reference: Text(AdaptiveInvitationCopy.title).font(HomeStyle.storyHeading))

                    Text(AdaptiveInvitationCopy.body)
                        .font(HomeStyle.sans(.callout))
                        .foregroundStyle(ColorTokens.palette(for: .light).textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("adaptiveInvitationBody")
                        .designAnchor("adaptive.body", role: .text,
                                      reference: Text(AdaptiveInvitationCopy.body).font(HomeStyle.sans(.callout)))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .designAuditScrollContent("adaptive")
            }
            .scrollBounceBehavior(.basedOnSize)
            .designAuditScrollViewport("adaptive")
            .stopsAboveFold()

            PrimaryButton(
                title: AdaptiveInvitationCopy.findStartingPoint,
                icon: "arrow.right",
                iconFontSize: 22,
                contentSpacing: 6,
                variant: .rePhase,
                action: onAccept
            )
            // At the largest text on one side of a book fold the label would otherwise be cut short.
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity)
            .accessibilityIdentifier("adaptiveInvitationFindStartingPoint")
            .designAnchor("adaptive.accept", role: .control)

            // The whole row takes taps, and 2 pt more each way: iOS 27 draws the sheet at 0.96, which would leave 42 pt.
            TapButton(cue: .menuBack, action: onNotNow) {
                Text(AdaptiveInvitationCopy.notNow)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .tapArea(Self.notNowOutset)
            }
            .font(HomeStyle.button)
            .foregroundStyle(ColorTokens.palette(for: .light).textSecondary)
            .accessibilityIdentifier("adaptiveInvitationNotNow")
            .designAnchor("adaptive.notNow", role: .control)
            .padding(Self.notNowOutset.negated)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .rePhaseMenuScreen()
        .accessibilityIdentifier("adaptiveInvitationSheet")
        .designAnchor("adaptive.sheet", role: .panel)
        // The text scales, so larger sizes need the whole screen.
        .presentationDetents(dynamicTypeSize > .large ? [.large] : [.height(330)])
        .fullWidthSheet(background: RePhaseColors.ambientGradient, cornerRadius: 28, showsGrabber: true)
    }
}
