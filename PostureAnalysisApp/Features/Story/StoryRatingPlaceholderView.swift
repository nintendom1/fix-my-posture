import StoryProgress
import SwiftUI

/// The plain stand-in for the weekly rating screen. Phase 2 swaps in package 14a's `StoryRatingView`.
struct StoryRatingPlaceholderView: View {
    let rating: StoryWeekRating
    let onContinue: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("\(rating.score) of \(rating.dayKeys.count) days")
                .font(HomeStyle.sectionHeading)
                .foregroundStyle(HomeStyle.ink)
            if let grade = rating.grade {
                Text(grade)
                    .font(HomeStyle.serif(.largeTitle))
                    .foregroundStyle(HomeStyle.ink)
                    .accessibilityLabel("Grade \(grade)")
            }
            ForEach(Array(rating.highlights.enumerated()), id: \.offset) { _, highlight in
                Text("\(highlight.exerciseName) \(highlight.setSummary), "
                     + (highlight.kind == .record ? "New record" : "Best set"))
                    .font(HomeStyle.body)
                    .foregroundStyle(HomeStyle.muted)
            }
            Button(action: onContinue) {
                Text("Continue")
                    .frame(maxWidth: .infinity, minHeight: HomeStyle.minimumTouchTarget)
            }
            .buttonStyle(.rePhasePrimary)
            .accessibilityIdentifier("story.rating.continue")
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .rePhasePanel()
        .designAnchor("story.rating")
        .accessibilityElement(children: .contain)
    }
}
