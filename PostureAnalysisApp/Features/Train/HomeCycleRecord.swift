import SwiftUI

/// The cycle record: seven dots, one per day of the cycle. The count and the current day come from
/// `StoryHomeStateProviding`; until package 14 links the story data they read cycle 1, day 1, none filled.
struct HomeCycleRecordView: View {
    let story: StoryHomeState

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Cycle record")
                .font(HomeStyle.serif(.subheadline))
                .foregroundStyle(HomeStyle.ink)
            HStack(spacing: 4) {
                ForEach(1...StoryHomeState.dayCount, id: \.self) { day in
                    dayDot(day)
                }
            }
            // The dots are a picture of the cycle; the panel's label reads it out in full.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .rePhasePanel()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(HomeAccessibility.cycleRecord(story))
    }

    private func dayDot(_ day: Int) -> some View {
        let isFilled = day <= story.filledDays
        let isToday = day == story.day
        return ZStack {
            Circle()
                .fill(isFilled ? RePhaseColors.mint : RePhaseColors.memoryGlass.opacity(0.7))
            Circle()
                .strokeBorder(isToday ? RePhaseColors.buttonStart : Color.white, lineWidth: isToday ? 1.5 : 1)
            Text(isFilled ? "✓" : "\(day)")
                .font(HomeStyle.sans(.caption, weight: .bold))
                .foregroundStyle(isFilled ? RePhaseColors.ink : HomeStyle.muted)
        }
        .frame(width: 28, height: 28)
        .frame(maxWidth: .infinity)
    }
}
