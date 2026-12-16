import SwiftUI

/// Re:Phase building blocks on a porcelain ground, one block per component.
/// Used by `DesignSystemGallery` (debug) and by the snapshot tests.
struct RePhaseGallerySection: View {
    var openingTime: Double = 4.9
    var transitionTime: Double = 2.76

    @Environment(\.motionPolicy) private var motionPolicy

    var body: some View {
        let reduced = motionPolicy == .reduced
        let opening = OpeningTimeline.frame(at: openingTime, reduced: reduced)
        let story = StoryTransitionTimeline.frame(at: transitionTime, reduced: reduced)
        VStack(alignment: .leading, spacing: Metrics.Spacing.large) {
            title("Re:Phase colors")
            HStack(spacing: Metrics.Spacing.small) {
                ForEach(Array(swatches.enumerated()), id: \.offset) { _, color in
                    RoundedRectangle(cornerRadius: 6).fill(color).frame(height: 36)
                }
            }
            RoundedRectangle(cornerRadius: 6).fill(RePhaseColors.heroGradient).frame(height: 36)
            RoundedRectangle(cornerRadius: 6).fill(RePhaseColors.ambientGradient).frame(height: 36)

            title("Re:Phase typography")
            Text(Branding.appTitle).font(Typography.rePhaseDisplay)
            Text("A steady routine, one calm step at a time.").font(Typography.rePhaseBody)

            title("Re:Phase panel and buttons")
            VStack(alignment: .leading, spacing: Metrics.Spacing.small) {
                Text("Today").font(Typography.rePhaseBody.weight(.semibold))
                Text("Gentle shoulder mobility, ten minutes.").font(Typography.rePhaseBody)
            }
            .padding(Metrics.Spacing.large)
            .frame(maxWidth: .infinity, alignment: .leading)
            .rePhasePanel()
            TapButton("Continue Story") {}.buttonStyle(.rePhasePrimary)
            TapButton("Start") {}.buttonStyle(.rePhaseStart)

            title("Re:Phase companion")
            CompanionSpriteView(art: .full, expression: "smile", scale: 1)
                .frame(height: 220)
                .clipped()

            title("Re:Phase gym backdrop")
            GymBackdrop(focus: story.gymOpacity)
                .scaleEffect(story.gymScale)
                .frame(height: 160)

            title("Re:Phase timelines")
            Text("opening layers: \(opening.layers.count), veil \(opening.veilOpacity, specifier: "%.2f")")
            Text("story ready: \(story.isReady ? "yes" : "no"), dialogue \(story.dialogueOpacity, specifier: "%.2f")")
        }
        .foregroundStyle(RePhaseColors.ink)
        .padding(Metrics.Spacing.large)
        .background(RePhaseColors.porcelain)
    }

    private var swatches: [Color] {
        [RePhaseColors.porcelain, RePhaseColors.memoryGlass, RePhaseColors.sentimentalBlue,
         RePhaseColors.mint, RePhaseColors.warmDaylight, RePhaseColors.deepSlate,
         RePhaseColors.ink, RePhaseColors.mutedInk]
    }

    private func title(_ text: String) -> some View {
        Text(text.uppercased()).textStyle(.eyebrow).foregroundStyle(RePhaseColors.mutedInk)
    }
}
