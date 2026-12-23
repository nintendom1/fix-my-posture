import Foundation
import Narrative
import StoryProgress

/// Three weeks of visits for a few typical people, through the real selection, scoring and runtime.
/// The dates, the calendar and the random seed are fixed, so the same story prints the same table.
public enum StorySimulator {
    struct Persona {
        let name: String
        var opens: (Int) -> Bool = { _ in true }
        var trains = true
        var resetDay: Int?
    }

    static let days = 21
    static let personas = [
        Persona(name: "trains daily"),
        Persona(name: "misses days", opens: { [1, 3, 6, 9, 10, 16].contains($0) }),
        Persona(name: "says no", trains: false),
        Persona(name: "resets on day 4", resetDay: 4)
    ]

    public struct Table {
        public let text: String
        /// Scenes that never ended while being simulated, past what the checker walked.
        public let endless: [String]
    }

    /// Nil for a story with errors, which is never played.
    public static func table(_ result: StoryCheckResult) -> Table? {
        guard !result.hasErrors, let script = result.script else { return nil }
        var endless = Set<String>()
        let columns = personas.map { run($0, script: script, endless: &endless) }
        let widths = zip(personas, columns).map { persona, cells in
            (cells + [persona.name]).map(\.count).max() ?? 0
        }
        func row(_ first: String, _ cells: [String]) -> String {
            var line = first.padding(toLength: 5, withPad: " ", startingAt: 0)
            for (cell, width) in zip(cells, widths) { line += cell.padding(toLength: width + 2, withPad: " ", startingAt: 0) }
            return String(line.reversed().drop { $0 == " " }.reversed())
        }
        var lines = [row("Day", personas.map(\.name))]
        for day in 0..<days { lines.append(row(String(day + 1), columns.map { $0[day] })) }
        lines.append("Each cell: the scenes played, the answer at the workout (train or no), then → the grade and days of a week that ends.")
        return Table(text: lines.joined(separator: "\n"), endless: endless.sorted())
    }

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.locale = Locale(identifier: "en_US_POSIX")
        return calendar
    }

    private static let config = StoryConfig.placeholderDefault

    /// One cell per day.
    static func run(_ persona: Persona, script: NarrativeValidatedScript, endless: inout Set<String>) -> [String] {
        // Monday 2027-01-04, UTC.
        let start = Date(timeIntervalSince1970: 1_799_020_800)
        var state = StoryState()
        var graded = Set<Int>()
        return (1...days).map { day in
            let midnight = start.addingTimeInterval(Double(day - 1) * 86_400)
            let now = midnight.addingTimeInterval(9 * 3600)
            func apply(_ event: StoryEvent) {
                state = StoryProgress.apply(event, to: state, now: now, calendar: calendar, config: config)
            }
            var words: [String] = []
            if persona.resetDay == day {
                apply(.newPlaythrough)
                words.append("reset,")
            }
            if persona.opens(day) {
                words += visit(persona, day: day, now: now, script: script, state: &state, endless: &endless)
            } else {
                words.append("-")
            }
            // What the next morning archives. A week nobody opens the app after stays unarchived in `state`.
            let next = StoryProgress.apply(.tick, to: state, now: midnight.addingTimeInterval(86_400),
                                           calendar: calendar, config: config)
            if let week = next.archivedCycles.last, graded.insert(week.number).inserted {
                words.append("→ \(week.grade ?? "no grade") \(week.score)/\(config.cycleLength)")
            }
            return words.joined(separator: " ")
        }
    }

    /// One Continue Story, in the order `StoryHost` takes the plan.
    private static func visit(_ persona: Persona, day: Int, now: Date, script: NarrativeValidatedScript,
                              state: inout StoryState, endless: inout Set<String>) -> [String] {
        func apply(_ event: StoryEvent) {
            state = StoryProgress.apply(event, to: state, now: now, calendar: calendar, config: config)
        }
        apply(.tick)
        var played: [String] = []
        var words: [String] = []
        var answer: String?
        visit: for _ in 0..<8 {
            let plan = StoryProgress.plan(state: state, now: now, calendar: calendar, config: config,
                                          playedThisVisit: played)
            for item in plan {
                switch item {
                case let .rating(number):
                    guard StoryProgress.weekRating(cycleNumber: number, state: state, now: now,
                                                   calendar: calendar, config: config) != nil else { continue }
                    apply(.ratingShown(cycleNumber: number))
                    continue visit
                case let .scene(id):
                    apply(.visitStarted(sceneID: id))
                    let scene = play(id, persona: persona, day: day, now: now, script: script, state: &state)
                    if let chose = scene.answer { answer = chose }
                    if !scene.ended {
                        endless.insert(id)
                        words.append("\(id) never ends")
                        break visit
                    }
                    apply(.sceneCompleted(id: id))
                    played.append(id)
                    words.append(id)
                    continue visit
                case let .resume(visit):
                    // Every simulated visit finishes its scenes, so there is never one to resume.
                    words.append("stuck in \(visit.sceneID)")
                    break visit
                }
            }
            break
        }
        if let answer { words.append(answer) }
        return words
    }

    private struct Visited: Hashable {
        let scene: SceneID
        let node: NodeID
        let flags: [FlagID: Bool]
    }

    /// Plays one scene to its end: the answer at its workout step when it has one, and whether it ended.
    private static func play(_ id: String, persona: Persona, day: Int, now: Date, script: NarrativeValidatedScript,
                             state: inout StoryState) -> (answer: String?, ended: Bool) {
        func apply(_ event: StoryEvent) {
            state = StoryProgress.apply(event, to: state, now: now, calendar: calendar, config: config)
        }
        var values: [FactID: Int] = [
            NarrativeFacts.storyWorkoutsID: max(1, state.storyWorkoutCount),
            NarrativeFacts.workoutsThisWeekID: state.currentCycle?.score ?? 0
        ]
        var runtime = NarrativeRuntime(script: script,
                                       facts: NarrativeFacts(values: values, knownFactIDs: NarrativeFacts.standardFactIDs),
                                       randomSeed: UInt64(day))
        var result = runtime.start(scene: SceneID(rawValue: id))
        var answer: String?
        // The checker skips scenes past its fact budget, so a loop can still get here.
        var seen = Set<Visited>()
        while let current = result.state, result.step != .end {
            if case .failed = result.step { return (answer, false) }
            guard seen.insert(Visited(scene: current.scene, node: current.node, flags: current.flags)).inserted else {
                return (answer, false)
            }
            if result.step == .workout {
                apply(.visitWorkoutReached)
                if persona.trains {
                    let workout = "day-\(day)"
                    apply(.workoutSaved(StoryWorkoutRecord(id: workout, startedAt: now, finishedSets: 3)))
                    apply(.workoutAssessed(id: workout, result: .complete))
                    apply(.visitWorkoutFinished(workoutID: workout, startedAt: now, result: .complete))
                    answer = "train"
                } else {
                    apply(.notToday)
                    answer = "no"
                }
                values[NarrativeFacts.workoutRoughID] = persona.trains ? 0 : 1
                runtime = runtime.with(facts: NarrativeFacts(values: values, knownFactIDs: NarrativeFacts.standardFactIDs))
            }
            result = runtime.advance(from: current)
        }
        return (answer, true)
    }
}
