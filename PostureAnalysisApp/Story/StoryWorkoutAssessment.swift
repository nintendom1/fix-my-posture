import Foundation
import StoryProgress

/// How a story workout went (spec 3.3): rough means at least half of the planned sets were poor or incomplete. A pure
/// function of the items the workout ran. It is stored only in the story file: never in workout history, adaptive
/// training or golden traces.
struct StoryWorkoutAssessment: Equatable {
    let result: StoryWorkoutResult
    /// Sets that reached their target after the player's own correction, bonus and easier sets included.
    let finishedSets: Int
    /// How many of the planned sets that finished were poor.
    let poorFinishedSets: Int
    /// The sets that could count against the player.
    let plannedSets: Int

    /// `items` holds every occurrence of the workout in plan order, including ones never reached (no sets). An easier
    /// version follows the item it replaced. A workout with nothing planned is rough.
    static func assess(items: [FinishedWorkoutItem]) -> StoryWorkoutAssessment {
        var finished = 0
        var poor = 0
        var planned = 0
        var incomplete = 0

        for (index, item) in items.enumerated() {
            let sets = Self.finishedSets(of: item)
            finished += sets.count
            // Bonus sets never count against the player.
            if item.isBonus { continue }
            // An easier version counts only for what it finished, so it can't make the workout rougher.
            if item.isEasierSwap {
                planned += sets.count
                continue
            }
            var required = max(item.plannedSets ?? item.setAmounts.count, sets.count)
            // A finished easier version stands in for whatever this item left undone.
            if index + 1 < items.count, items[index + 1].isEasierSwap, !Self.finishedSets(of: items[index + 1]).isEmpty {
                required = sets.count
            }
            planned += required
            incomplete += required - sets.count
            poor += sets.filter { Self.isPoor(set: $0, of: item) }.count
        }

        let rough = planned == 0 ? finished == 0 : (incomplete + poor) * 2 >= planned
        return StoryWorkoutAssessment(result: rough ? .rough : .complete, finishedSets: finished,
                                      poorFinishedSets: poor, plannedSets: planned)
    }

    /// The record the story credits for this workout.
    func record(id: String, startedAt: Date) -> StoryWorkoutRecord {
        StoryWorkoutRecord(id: id, startedAt: startedAt, finishedSets: finishedSets, poorFinishedSets: poorFinishedSets)
    }

    /// The indices of the item's sets that reached the target, after the player's correction.
    private static func finishedSets(of item: FinishedWorkoutItem) -> [Int] {
        item.setAmounts.indices.filter { index in
            let amount = item.adjustedAmount ?? item.setAmounts[index]
            guard amount > 0 else { return false }
            var single = FinishedWorkoutItem(
                planItemID: item.planItemID, exerciseID: item.exerciseID, reducedRange: item.reducedRange,
                unit: item.unit, tracking: item.tracking, setAmounts: [amount], target: item.target,
                result: .completed, trackingLost: item.trackingLost)
            single.round = item.round
            return WorkoutOutcomeAdapter.completion(of: single, adjusted: nil) == .completed
        }
    }

    /// Only camera-counted sets can be poor: holds, self-reported sets and lost tracking never are.
    private static func isPoor(set index: Int, of item: FinishedWorkoutItem) -> Bool {
        guard item.tracking == .camera, !item.trackingLost, item.poorSets.indices.contains(index) else { return false }
        return item.poorSets[index]
    }
}
