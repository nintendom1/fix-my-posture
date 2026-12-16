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

    /// Intro finished on the given day at noon.
    static func started(_ y: Int, _ m: Int, _ d: Int) -> StoryState {
        apply(.introFinished, StoryState(), date(y, m, d))
    }

    static func save(_ id: String, endedAt: Date, _ state: StoryState, now: Date? = nil) -> StoryState {
        apply(.workoutSaved(id: id, endedAt: endedAt), state, now ?? endedAt)
    }

    static func tempURL(_ name: String = "story.json") -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("StoryProgressTests-\(UUID().uuidString)")
        return dir.appendingPathComponent(name)
    }
}
