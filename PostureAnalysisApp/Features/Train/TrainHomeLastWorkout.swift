import SwiftUI

extension TrainHomeScreen {
    func lastWorkoutCard(_ workout: TrainLastWorkoutPresentation) -> some View {
        Button { send(.openHistory) } label: {
            HStack(spacing: 12) {
                Image(material: "check")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(HomeStyle.ink)
                    .frame(width: 40, height: 40)
                    .background(RePhaseColors.mint, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(workout.dateLabel)
                        .font(HomeStyle.sans(.caption, weight: .semibold))
                        .foregroundStyle(HomeStyle.muted)
                    Text(workout.summary)
                        .font(HomeStyle.sans(.subheadline, weight: .bold))
                        .foregroundStyle(HomeStyle.ink)
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(material: "chevron_right")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(HomeStyle.muted)
                    .accessibilityHidden(true)
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 64)
            .rePhasePanel()
            .contentShape(RePhasePanelShape())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(workout.dateLabel), \(workout.summary)")
        .accessibilityAddTraits(.isButton)
        .designAnchor("train.lastWorkout")
    }
}
