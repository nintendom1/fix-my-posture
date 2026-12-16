import Foundation
import Narrative
import StoryProgress

/// What Progress shows about the story: the rated weeks and the scenes that can be replayed.
struct ProgressStoryState: Equatable {
    struct Week: Equatable, Identifiable {
        let id: Int
        /// "Week of Jan 4".
        let title: String
        /// "5 of 7 days · A".
        let detail: String
    }

    struct Scene: Equatable, Identifiable {
        let id: String
        let title: String
    }

    /// Under the Story heading.
    static let branchNote = "Branches in the story are pre-selected by your workouts. "
        + "Only the daily greeting and goodbye are random."

    var weeks: [Week] = []
    var scenes: [Scene] = []

    var isEmpty: Bool { weeks.isEmpty && scenes.isEmpty }
}

@MainActor
protocol StoryArchiveProviding: AnyObject {
    func storyArchive() -> ProgressStoryState
}

@MainActor
final class StoryProgressArchive: StoryArchiveProviding {
    private let keeper: StoryProgressKeeper
    private let content: StoryContent?

    init(keeper: StoryProgressKeeper, content: StoryContent?) {
        self.keeper = keeper
        self.content = content
    }

    func storyArchive() -> ProgressStoryState {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = keeper.calendar
        formatter.timeZone = keeper.calendar.timeZone
        formatter.dateFormat = "MMM d"
        let weeks = keeper.ratedWeeks.map { cycle in
            let start = cycle.dayKeys.first.flatMap(keeper.date(forDayKey:))
            return ProgressStoryState.Week(
                id: cycle.number,
                title: start.map { "Week of \(formatter.string(from: $0))" } ?? "Earlier week",
                detail: "\(cycle.score) of \(cycle.dayKeys.count) days"
                    + (cycle.grade.map { " · \($0)" } ?? "")
            )
        }
        let seen = keeper.state.seenSceneIDs
        let scenes = (content?.library.scenes ?? [])
            .filter { seen.contains($0.id.rawValue) }
            .map { ProgressStoryState.Scene(id: $0.id.rawValue, title: $0.title) }
        return ProgressStoryState(weeks: weeks, scenes: scenes)
    }
}
