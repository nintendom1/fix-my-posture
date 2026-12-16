import SwiftUI

extension TrainHomeScreen {
    func lastWorkoutCard(_ workout: TrainLastWorkoutPresentation) -> some View {
        Button { send(.openHistory) } label: {
            HStack(spacing: 14) {
                Image(material: "check")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(hex: 0x06321F))
                    .frame(width: 44, height: 44)
                    .background(GradientTokens.success, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    Text(workout.dateLabel)
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(ColorTokens.palette().textMuted)
                    Text(workout.summary)
                        .font(.system(size: 16, weight: .heavy, design: .rounded))
                        .foregroundStyle(ColorTokens.palette().textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(material: "chevron_right")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(ColorTokens.palette().textSubtle)
            }
            .padding(16)
            .frame(maxWidth: .infinity)
            .frame(height: 86)
            .background {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Color.white.opacity(0.06))
                    .overlay {
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.07), lineWidth: 1)
                    }
            }
            .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(.plain)
        .designAnchor("train.lastWorkout")
    }
}
