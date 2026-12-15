import Foundation

/// What Home shows about the story: the cycle, the day inside it, and how many of the seven cycle dots are filled.
struct StoryHomeState: Equatable {
    static let dayCount = 7

    let cycle: Int
    let day: Int
    /// Filled cycle dots, 0...7.
    let filledDays: Int

    init(cycle: Int, day: Int, filledDays: Int) {
        self.cycle = max(1, cycle)
        self.day = min(max(1, day), Self.dayCount)
        self.filledDays = min(max(0, filledDays), Self.dayCount)
    }

    /// Cycle 1, day 1, nothing filled. Stands in until the story data is linked (package 14).
    static let placeholder = StoryHomeState(cycle: 1, day: 1, filledDays: 0)

    var summary: String { "Cycle \(cycle) · Day \(day)" }
}

/// Where Home reads the story's cycle and day. Package 14 swaps in a provider backed by StoryProgress; Home and its
/// view model do not change.
@MainActor
protocol StoryHomeStateProviding: AnyObject {
    func homeState(asOf now: Date) -> StoryHomeState
}

/// Always cycle 1, day 1, no dots filled.
@MainActor
final class StubStoryHomeStateProvider: StoryHomeStateProviding {
    func homeState(asOf now: Date) -> StoryHomeState { .placeholder }
}
