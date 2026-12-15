import Foundation

/// What Home shows about the story: the cycle, the day inside it, and the seven cycle dots.
struct StoryHomeState: Equatable {
    static let dayCount = 7
    static let betweenWeeksMessage = "A new week starts when you do."

    let cycle: Int
    let day: Int
    /// One flag per day of the week: whether it has a finished set.
    let completedDays: [Bool]
    /// Today's dot, 1...7; nil between weeks, when no dot is today.
    let today: Int?
    /// Whether the companion stands in the gym on Home. She is away on Day 1.
    let isCompanionPresent: Bool
    /// Today's story is done, so Continue Story wears a checkmark.
    let isTodayDone: Bool
    /// The week ended and the next has not started.
    let isBetweenWeeks: Bool

    var filledDays: Int { completedDays.filter { $0 }.count }

    /// `filledDays` fills the first dots and today is `day`; the story's own provider passes the real days.
    init(cycle: Int, day: Int, filledDays: Int, isCompanionPresent: Bool? = nil, isTodayDone: Bool = false) {
        let filled = min(max(0, filledDays), Self.dayCount)
        let clampedDay = min(max(1, day), Self.dayCount)
        self.init(cycle: cycle, day: clampedDay,
                  completedDays: (1...Self.dayCount).map { $0 <= filled }, today: clampedDay,
                  isCompanionPresent: isCompanionPresent ?? (clampedDay > 1),
                  isTodayDone: isTodayDone, isBetweenWeeks: false)
    }

    init(cycle: Int, day: Int, completedDays: [Bool], today: Int?, isCompanionPresent: Bool, isTodayDone: Bool,
         isBetweenWeeks: Bool) {
        self.cycle = max(1, cycle)
        self.day = min(max(1, day), Self.dayCount)
        self.completedDays = (0..<Self.dayCount).map { completedDays.indices.contains($0) && completedDays[$0] }
        self.today = today
        self.isCompanionPresent = isCompanionPresent
        self.isTodayDone = isTodayDone
        self.isBetweenWeeks = isBetweenWeeks
    }

    /// Cycle 1, day 1, nothing filled, companion away.
    static let placeholder = StoryHomeState(cycle: 1, day: 1, filledDays: 0)

    var summary: String { "Cycle \(cycle) · Day \(day)" }
}

/// Where Home reads the story's cycle and day.
@MainActor
protocol StoryHomeStateProviding: AnyObject {
    func homeState(asOf now: Date) -> StoryHomeState
    /// Whether the companion is on Home at `now`.
    func isCompanionPresent(asOf now: Date) -> Bool
}

extension StoryHomeStateProviding {
    func isCompanionPresent(asOf now: Date) -> Bool { homeState(asOf: now).isCompanionPresent }
}

/// Always cycle 1, day 1, no dots filled, and the companion away. For previews and tests.
@MainActor
final class StubStoryHomeStateProvider: StoryHomeStateProviding {
    func homeState(asOf now: Date) -> StoryHomeState { .placeholder }
    func isCompanionPresent(asOf now: Date) -> Bool { false }
}

/// Home read from the saved story.
@MainActor
final class StoryProgressHomeStateProvider: StoryHomeStateProviding {
    private let keeper: StoryProgressKeeper

    init(keeper: StoryProgressKeeper) {
        self.keeper = keeper
    }

    func homeState(asOf now: Date) -> StoryHomeState {
        let snapshot = keeper.homeSnapshot(asOf: now)
        let today: Int? = snapshot.isBetweenWeeks ? nil : (snapshot.todayIndex ?? 0) + 1
        return StoryHomeState(cycle: snapshot.cycleNumber, day: snapshot.dayNumber,
                              completedDays: snapshot.creditedDays, today: today,
                              isCompanionPresent: snapshot.isCompanionPresent,
                              isTodayDone: snapshot.isTodayDone, isBetweenWeeks: snapshot.isBetweenWeeks)
    }
}
