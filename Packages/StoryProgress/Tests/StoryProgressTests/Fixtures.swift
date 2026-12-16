import Foundation
@testable import StoryProgress

enum Fx {
    static let config = StoryConfig.placeholderDefault

    static func calendar(_ zone: String = "America/Los_Angeles") -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: zone)!
        return c
    }

    static func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12, _ min: Int = 0, zone: String = "America/Los_Angeles") -> Date {
        calendar(zone).date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    static func apply(_ event: StoryEvent, _ state: StoryState, _ now: Date, zone: String = "America/Los_Angeles") -> StoryState {
        StoryProgress.apply(event, to: state, now: now, calendar: calendar(zone), config: config)
    }

    /// `first-run` reached its workout and finished on the given day at noon: week one starts that day.
    static func started(_ y: Int, _ m: Int, _ d: Int) -> StoryState {
        var s = apply(.visitStarted(sceneID: StorySceneID.firstRun), StoryState(), date(y, m, d))
        s = apply(.visitWorkoutReached, s, date(y, m, d))
        return apply(.sceneCompleted(id: StorySceneID.firstRun), s, date(y, m, d))
    }

    static func record(_ id: String, startedAt: Date, sets: Int = 1, poor: Int = 0) -> StoryWorkoutRecord {
        StoryWorkoutRecord(id: id, startedAt: startedAt, finishedSets: sets, poorFinishedSets: poor)
    }

    static func save(_ id: String, startedAt: Date, sets: Int = 1, poor: Int = 0, _ state: StoryState, now: Date? = nil) -> StoryState {
        apply(.workoutSaved(record(id, startedAt: startedAt, sets: sets, poor: poor)), state, now ?? startedAt)
    }

    /// A direct-training workout on each day in the range, at 18:00.
    static func train(days: ClosedRange<Int>, month: Int = 1, year: Int = 2027, prefix: String = "w", _ state: StoryState) -> StoryState {
        var s = state
        for day in days { s = save("\(prefix)\(month)-\(day)", startedAt: date(year, month, day, 18), s) }
        return s
    }

    static func plan(_ state: StoryState, _ now: Date, played: [String] = []) -> [StoryPlanItem] {
        StoryProgress.plan(state: state, now: now, calendar: calendar(), config: config, playedThisVisit: played)
    }

    /// One story visit: start the scene, run a workout at `startedAt`, reach the closing.
    static func visit(
        _ scene: String,
        workout id: String,
        startedAt: Date,
        result: StoryWorkoutResult = .complete,
        sets: Int = 1,
        poor: Int = 0,
        closedAt: Date? = nil,
        _ state: StoryState
    ) -> StoryState {
        var s = apply(.visitStarted(sceneID: scene), state, startedAt)
        s = apply(.visitWorkoutReached, s, startedAt)
        s = save(id, startedAt: startedAt, sets: sets, poor: poor, s)
        s = apply(.visitWorkoutFinished(workoutID: id, startedAt: startedAt, result: result), s, closedAt ?? startedAt)
        return apply(.sceneCompleted(id: scene), s, closedAt ?? startedAt)
    }

    static func tempURL(_ name: String = "story.json") -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("StoryProgressTests-\(UUID().uuidString)")
        return dir.appendingPathComponent(name)
    }
}
