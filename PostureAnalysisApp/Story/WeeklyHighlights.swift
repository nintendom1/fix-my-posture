import Foundation
import StoryProgress

/// Up to three highlights of one week (spec 3.6), from workout history. Pure.
enum WeeklyHighlights {
    static let limit = 3

    /// The week is every workout that started in `weekStart ..< weekEnd`, both taken as the start of their day, so
    /// `weekEnd` is the day after the week's last. Records come first, ranked by percentage gained, then best sets
    /// ranked by how close they come to the all-time best. One highlight per exercise.
    static func compute(history: [WorkoutRecord], weekStart: Date, weekEnd: Date,
                        calendar: Calendar) -> [StoryHighlight] {
        let start = calendar.startOfDay(for: weekStart)
        let end = calendar.startOfDay(for: weekEnd)
        var earlier: [ExerciseID: [RecordedSet]] = [:]
        var week: [ExerciseID: [Candidate]] = [:]

        for record in history.sorted(by: { ($0.startedAt, $0.id.uuidString) < ($1.startedAt, $1.id.uuidString) })
        where record.startedAt < end {
            for entry in record.entries {
                let sets = entry.sets.filter { amount($0) > 0 }
                if record.startedAt < start {
                    earlier[entry.exerciseID, default: []] += sets
                } else {
                    week[entry.exerciseID, default: []] += sets.map { Candidate(set: $0, name: entry.name) }
                }
            }
        }

        var records: [(gain: Double, highlight: StoryHighlight)] = []
        var bests: [(closeness: Closeness, highlight: StoryHighlight)] = []

        for (exerciseID, candidates) in week where !candidates.isEmpty {
            let prior = earlier[exerciseID] ?? []
            let gains = candidates.compactMap { candidate in
                gain(of: candidate.set, over: prior).map { (gain: $0, candidate: candidate) }
            }
            if let top = gains.max(by: {
                $0.gain == $1.gain ? strength($0.candidate.set) < strength($1.candidate.set) : $0.gain < $1.gain
            }) {
                records.append((top.gain, highlight(exerciseID, top.candidate, kind: .record)))
                continue
            }
            guard let top = candidates.max(by: { strength($0.set) < strength($1.set) }) else { continue }
            let all = prior + candidates.map(\.set)
            bests.append((closeness(of: top.set, in: all), highlight(exerciseID, top, kind: .bestSet)))
        }

        records.sort { ($0.gain, $1.highlight.exerciseID) > ($1.gain, $0.highlight.exerciseID) }
        bests.sort {
            $0.closeness == $1.closeness
                ? $0.highlight.exerciseID < $1.highlight.exerciseID
                : $1.closeness < $0.closeness
        }
        return Array((records.map(\.highlight) + bests.map(\.highlight)).prefix(limit))
    }

    // MARK: - Comparing sets

    private struct Candidate {
        let set: RecordedSet
        let name: String
    }

    private struct Closeness: Comparable {
        let primary: Double
        let secondary: Double

        static func < (lhs: Closeness, rhs: Closeness) -> Bool {
            (lhs.primary, lhs.secondary) < (rhs.primary, rhs.secondary)
        }
    }

    /// Seconds for a hold, else reps.
    private static func amount(_ set: RecordedSet) -> Int { set.seconds ?? set.reps }

    /// Orders sets of one exercise: the heavier, then the more reps or seconds.
    private static func strength(_ set: RecordedSet) -> (Double, Int) {
        (PersonaDetectorSupport.kilograms(set.weight) ?? 0, amount(set))
    }

    /// The fraction by which `set` beats every earlier set, or nil when it isn't a record. A first-ever exercise has
    /// nothing to beat.
    private static func gain(of set: RecordedSet, over prior: [RecordedSet]) -> Double? {
        func fraction(_ value: Int, over best: Int?) -> Double? {
            guard let best, best > 0, value > best else { return nil }
            return Double(value - best) / Double(best)
        }
        if let seconds = set.seconds {
            return fraction(seconds, over: prior.compactMap(\.seconds).max())
        }
        let reps = prior.filter { $0.seconds == nil }
        guard let weight = set.weight else {
            return fraction(set.reps, over: PersonalRecordRules.bodyweightReps(in: reps).max())
        }
        guard let kilograms = PersonaDetectorSupport.kilograms(weight),
              let heaviest = reps.compactMap({ PersonaDetectorSupport.kilograms($0.weight) }).max() else { return nil }
        if PersonalRecordRules.isHeavier(kilograms, than: heaviest) {
            return heaviest > 0 ? (kilograms - heaviest) / heaviest : nil
        }
        // More reps at the same weight: the weight must have been used before.
        let usedBefore = reps.contains { earlier in
            guard let other = PersonaDetectorSupport.kilograms(earlier.weight) else { return false }
            return abs(other - kilograms) <= PersonalRecordRules.weightTolerance
        }
        guard usedBefore else { return nil }
        return fraction(set.reps, over: PersonalRecordRules.reps(atLeast: kilograms, in: reps).max())
    }

    /// 1 is the all-time best.
    private static func closeness(of set: RecordedSet, in all: [RecordedSet]) -> Closeness {
        func ratio(_ value: Double, _ best: Double?) -> Double {
            guard let best, best > 0 else { return 1 }
            return min(1, value / best)
        }
        if let seconds = set.seconds {
            return Closeness(primary: ratio(Double(seconds), all.compactMap(\.seconds).max().map(Double.init)),
                             secondary: 0)
        }
        let reps = all.filter { $0.seconds == nil }
        guard let kilograms = PersonaDetectorSupport.kilograms(set.weight) else {
            let comparable = reps.filter { $0.weight == set.weight }.map(\.reps)
            return Closeness(primary: ratio(Double(set.reps), comparable.max().map(Double.init)), secondary: 0)
        }
        let heaviest = reps.compactMap { PersonaDetectorSupport.kilograms($0.weight) }.max()
        let most = PersonalRecordRules.reps(atLeast: kilograms, in: reps).max()
        return Closeness(primary: ratio(kilograms, heaviest), secondary: ratio(Double(set.reps), most.map(Double.init)))
    }

    // MARK: - Words

    private static func highlight(_ id: ExerciseID, _ candidate: Candidate,
                                  kind: StoryHighlight.Kind) -> StoryHighlight {
        var name = candidate.name
        // History names a bonus, easier or optional occurrence; a highlight names the exercise.
        for prefix in [WorkoutPlanItem.bonusPrefix, WorkoutPlanItem.easierSwapPrefix, WorkoutPlanItem.optionalPrefix]
        where name.hasPrefix(prefix) {
            name.removeFirst(prefix.count)
        }
        return StoryHighlight(exerciseID: id.rawValue, exerciseName: name, setSummary: summary(candidate.set),
                              kind: kind)
    }

    /// "20 lb × 10", "45 s" or "10 reps".
    static func summary(_ set: RecordedSet) -> String {
        if let seconds = set.seconds {
            return set.weight.map { "\($0.label) × \(seconds) s" } ?? "\(seconds) s"
        }
        guard let weight = set.weight else { return set.amountLabel }
        return "\(weight.label) × \(set.reps)"
    }
}
