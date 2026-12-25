import SwiftUI

/// The week record inside the hero: "Day 1" and seven dots, one per day. The count and the current day come
/// from `StoryHomeStateProviding`.
///
/// A completed day is a filled mint dot with a check. Today is a ringed dot with its number, and is never filled unless
/// it is also complete (then it keeps the ring). The two never look alike.
struct HomeCycleRecordView: View {
    static let dotSize: CGFloat = 24
    static let dotSpacing: CGFloat = 9

    let story: StoryHomeState
    /// The dots beside the day instead of at the far end.
    var isCompact = false

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    summary
                    dots
                }
            } else {
                HStack(spacing: 8) {
                    summary
                    if !isCompact { Spacer(minLength: 4) }
                    dots
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .designAnchor("train.cycleRecord")
        // The dots are a picture of the cycle; this label reads it out in full.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(HomeAccessibility.cycleRecord(story))
        if story.isBetweenWeeks {
            Text(StoryHomeState.betweenWeeksMessage)
                .font(HomeStyle.metadata)
                .foregroundStyle(HomeStyle.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .designAnchor("train.betweenWeeks")
        }
    }

    private var summary: some View {
        Text(story.summary)
            .font(HomeStyle.metadata)
            .foregroundStyle(HomeStyle.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .designAnchor("train.cycleDay", role: .text, reference: Text(story.summary).font(HomeStyle.metadata),
                          singleLine: true, minimumScale: 0.8)
    }

    private var dots: some View {
        HStack(spacing: Self.dotSpacing) {
            ForEach(1...StoryHomeState.dayCount, id: \.self) { day in
                dayDot(day)
            }
        }
        // Fixed-size dots: the label above scales, the picture does not.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .designAnchor("train.cycleDots", role: .other)
    }

    private func dayDot(_ day: Int) -> some View {
        let isFilled = story.completedDays[day - 1]
        let isToday = day == story.today
        return ZStack {
            Circle()
                .fill(isFilled ? RePhaseColors.mint : Color.white.opacity(isToday ? 0.9 : 0.4))
            Circle()
                .strokeBorder(Color.white.opacity(0.9), lineWidth: 1)
            if isToday {
                // A dark ring set just outside the dot, so today reads as "here" and not as "done".
                Circle()
                    .strokeBorder(RePhaseColors.buttonStart, lineWidth: 2)
                    .padding(-3.5)
            }
            Text(isFilled ? "✓" : "\(day)")
                .font(HomeStyle.caption)
                .foregroundStyle(isFilled || isToday ? RePhaseColors.ink : HomeStyle.muted)
        }
        .frame(width: Self.dotSize, height: Self.dotSize)
    }
}
