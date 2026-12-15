import Foundation

/// What "heavier" and "more reps at the same weight" mean, shared by the achievement notifications and the story's
/// weekly highlights.
enum PersonalRecordRules {
    /// Slack for weights converted between pounds and kilograms.
    static let weightTolerance = 0.01

    static func isHeavier(_ kilograms: Double, than other: Double) -> Bool {
        kilograms > other + weightTolerance
    }

    static func isAtLeastAsHeavy(_ kilograms: Double, as other: Double) -> Bool {
        kilograms + weightTolerance >= other
    }

    /// The reps of the sets done with no weight.
    static func bodyweightReps(in sets: [RecordedSet]) -> [Int] {
        sets.filter { $0.weight == nil }.map(\.reps)
    }

    /// The reps of the sets done with at least this much weight. Band sets never compare.
    static func reps(atLeast kilograms: Double, in sets: [RecordedSet]) -> [Int] {
        sets.compactMap { set in
            guard let weight = PersonaDetectorSupport.kilograms(set.weight),
                  isAtLeastAsHeavy(weight, as: kilograms) else { return nil }
            return set.reps
        }
    }
}
