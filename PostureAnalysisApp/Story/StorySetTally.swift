import Foundation

/// Watches a workout for what the story's assessment needs and the session doesn't keep: which sets were poor, and
/// the amounts the player corrected. It only observes; it changes nothing about coaching or counting.
struct StorySetTally {
    /// The player's correction of one item's amount, and how many sets the card said it had.
    struct Correction: Equatable {
        let amount: Int
        let setCount: Int
    }

    private var judged = 0
    private var flagged = 0
    /// One flag per finished set of each occurrence, in order.
    private(set) var poorSets: [FinishedWorkoutItem.Key: [Bool]] = [:]
    private(set) var corrections: [FinishedWorkoutItem.Key: Correction] = [:]

    /// Counts the judged reps of one frame. Call before the frame's events are handled, so the rep that completes a
    /// set still belongs to it.
    mutating func observe(_ events: [WorkoutEvent], in session: WorkoutSession) {
        guard session.phase == .exercising else { return }
        for case .formObserved(let observation) in events where observation.epoch == session.analyzerEpoch {
            judged += observation.repForms.count
            flagged += observation.repForms.filter { !$0.flags.isEmpty }.count
        }
    }

    /// Looks at what one reducer input changed: a set that finished keeps its verdict, a new or restarted set starts
    /// counting afresh.
    mutating func sessionDidHandle(_ event: WorkoutEvent, before: WorkoutSession, after: WorkoutSession) {
        if let id = before.exerciseID, let key = FinishedItemDetector.currentKey(in: before),
           (after.progress[id]?.setReps.count ?? 0) > (before.progress[id]?.setReps.count ?? 0) {
            // A set whose tracking was lost is never poor.
            let poor = judged > 0 && flagged * 2 >= judged && before.framing.isReliable
            poorSets[key, default: []].append(poor)
            reset()
        }
        if case .command(.restartSet) = event { reset() }
        if after.phase == .exercising, !Self.continuesSet(before.phase) { reset() }
    }

    mutating func correct(_ key: FinishedWorkoutItem.Key, to amount: Int, setCount: Int) {
        corrections[key] = Correction(amount: amount, setCount: setCount)
    }

    private mutating func reset() {
        judged = 0
        flagged = 0
    }

    private static func continuesSet(_ phase: WorkoutPhase) -> Bool {
        switch phase {
        case .exercising, .paused, .changingExercise: return true
        default: return false
        }
    }
}

/// Every occurrence of a finished (or ended) workout, including the ones never reached, for
/// `StoryWorkoutAssessment.assess`. It reads the same session data workout history saves.
enum StoryWorkoutItems {
    static func items(in session: WorkoutSession, tally: StorySetTally) -> [FinishedWorkoutItem] {
        session.plan == nil ? standaloneItems(in: session, tally: tally) : planItems(in: session, tally: tally)
    }

    private static func planItems(in session: WorkoutSession, tally: StorySetTally) -> [FinishedWorkoutItem] {
        (session.plan?.items ?? []).compactMap { planItem in
            guard let base = session.exercises.first(where: { $0.id == planItem.exerciseID }) else { return nil }
            let definition = planItem.resolved(from: base).withTarget(sets: planItem.sets, reps: planItem.targetReps)
            let record = session.planRecords[planItem.id]
            let amounts = record?.setReps ?? []
            // An optional offer the player passed over was never asked of them.
            if planItem.isOptional, amounts.isEmpty { return nil }
            let key = FinishedWorkoutItem.Key.plan(planItem.id)
            let result: FinishedWorkoutItem.Result
            switch record?.outcome {
            case .completed?: result = .completed
            case .skipped?: result = .skipped
            case nil: result = .endedWorkout
            }
            var item = item(planItemID: planItem.id, definition: definition, reducedRange: planItem.reducedRange,
                            amounts: amounts, result: result)
            item.plannedSets = definition.setEntries
            item.isBonus = planItem.isBonus || planItem.isOptional
            item.isEasierSwap = planItem.isEasierSwap
            // The latest verdicts, so a second round of the plan doesn't read the first one's.
            item.poorSets = Array((tally.poorSets[key] ?? []).suffix(amounts.count))
            apply(tally.corrections[key], to: &item)
            return item
        }
    }

    /// Outside a plan, each exercise done (or chosen) asks for one round; anything past it is extra.
    private static func standaloneItems(in session: WorkoutSession, tally: StorySetTally) -> [FinishedWorkoutItem] {
        session.exercises.flatMap { exercise -> [FinishedWorkoutItem] in
            let progress = session.progress[exercise.id]
            let amounts = progress?.setReps ?? []
            guard !amounts.isEmpty || session.exerciseID == exercise.id else { return [] }
            let rounds = 1...max(1, progress?.round ?? 1)
            let poor = rounds.flatMap { tally.poorSets[.exercise(exercise.id, round: $0)] ?? [] }
            let planned = exercise.setEntries

            var first = item(planItemID: nil, definition: exercise, reducedRange: false,
                             amounts: Array(amounts.prefix(planned)), result: .completed)
            first.plannedSets = planned
            first.poorSets = Array(poor.prefix(planned))
            apply(tally.corrections[.exercise(exercise.id, round: 1)], to: &first)
            guard amounts.count > planned else { return [first] }

            var extra = item(planItemID: nil, definition: exercise, reducedRange: false,
                             amounts: Array(amounts.dropFirst(planned)), result: .completed)
            extra.isBonus = true
            return [first, extra]
        }
    }

    private static func item(planItemID: UUID?, definition: ExerciseDefinition, reducedRange: Bool, amounts: [Int],
                             result: FinishedWorkoutItem.Result) -> FinishedWorkoutItem {
        let isTimed = definition.doseUnit == .seconds
        return FinishedWorkoutItem(
            planItemID: planItemID, exerciseID: definition.id, reducedRange: reducedRange,
            unit: isTimed ? .seconds : .reps,
            tracking: isTimed ? .timedHold : (definition.isSelfReported ? .selfReported : .camera),
            setAmounts: amounts, target: definition.targetReps.lowerBound, result: result, trackingLost: false)
    }

    /// A correction counts for every set the card covered, including one only partly done when it was skipped.
    private static func apply(_ correction: StorySetTally.Correction?, to item: inout FinishedWorkoutItem) {
        guard let correction else { return }
        let count = min(correction.setCount, item.plannedSets ?? correction.setCount)
        var amounts = item.setAmounts
        if amounts.count < count { amounts += Array(repeating: 0, count: count - amounts.count) }
        item = FinishedWorkoutItem(
            planItemID: item.planItemID, exerciseID: item.exerciseID, reducedRange: item.reducedRange,
            unit: item.unit, tracking: item.tracking, setAmounts: amounts, target: item.target, result: item.result,
            trackingLost: item.trackingLost, round: item.round, isBonus: item.isBonus,
            isEasierSwap: item.isEasierSwap, plannedSets: item.plannedSets, poorSets: item.poorSets,
            adjustedAmount: correction.amount)
    }
}
