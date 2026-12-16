import SwiftUI

/// Stands in for the workout chooser (package 14) while the scene waits at its workout step. In Release builds only
/// "Not today" shows; Debug builds add Complete and Rough so every reaction can be reached.
struct StoryWorkoutStandIn: View {
    var choices = StoryWorkoutChoice.available
    let onChoose: (StoryWorkoutChoice) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Workout")
                .font(HomeStyle.sectionHeading)
                .foregroundStyle(HomeStyle.ink)
                .accessibilityAddTraits(.isHeader)
            ForEach(choices, id: \.self) { choice in
                Button { onChoose(choice) } label: {
                    Text(choice.title)
                        .frame(maxWidth: .infinity, minHeight: HomeStyle.minimumTouchTarget)
                }
                .buttonStyle(.rePhasePrimary)
                .accessibilityIdentifier("story.workout.\(choice.rawValue)")
                .designAnchor("story.workout.\(choice.rawValue)")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .rePhasePanel()
        .designAnchor("story.workout")
        .accessibilityElement(children: .contain)
    }
}
