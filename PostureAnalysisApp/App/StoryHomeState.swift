import Foundation

/// What Home shows about the story: the cycle, the day inside it, and how many of the seven cycle dots are filled.
struct StoryHomeState: Equatable {
    static let dayCount = 7

    let cycle: Int
    let day: Int
    /// Filled cycle dots, 0...7.
    let filledDays: Int
    /// Whether the companion stands in the gym on Home. She is away on Day 1; until the story data is linked
    /// (packages 17 and 14) that is the only rule, so `nil` means "present from Day 2".
    let isCompanionPresent: Bool

    init(cycle: Int, day: Int, filledDays: Int, isCompanionPresent: Bool? = nil) {
        self.cycle = max(1, cycle)
        self.day = min(max(1, day), Self.dayCount)
        self.filledDays = min(max(0, filledDays), Self.dayCount)
        self.isCompanionPresent = isCompanionPresent ?? (self.day > 1)
    }

    /// Cycle 1, day 1, nothing filled, companion away. Stands in until the story data is linked (package 14).
    static let placeholder = StoryHomeState(cycle: 1, day: 1, filledDays: 0)

    var summary: String { "Cycle \(cycle) · Day \(day)" }
}

/// Where Home reads the story's cycle and day. Package 14 swaps in a provider backed by StoryProgress; Home and its
/// view model do not change.
@MainActor
protocol StoryHomeStateProviding: AnyObject {
    func homeState(asOf now: Date) -> StoryHomeState
    /// Whether the companion is on Home at `now`.
    func isCompanionPresent(asOf now: Date) -> Bool
}

extension StoryHomeStateProviding {
    func isCompanionPresent(asOf now: Date) -> Bool { homeState(asOf: now).isCompanionPresent }
}

/// Always cycle 1, day 1, no dots filled, and the companion away (Day 1).
@MainActor
final class StubStoryHomeStateProvider: StoryHomeStateProviding {
    func homeState(asOf now: Date) -> StoryHomeState { .placeholder }
    func isCompanionPresent(asOf now: Date) -> Bool { false }
}
