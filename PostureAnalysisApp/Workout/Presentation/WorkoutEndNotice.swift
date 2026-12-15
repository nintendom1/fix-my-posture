/// What the End Workout confirmation says: exactly what is kept and what is lost if the workout ends now. It follows
/// `WorkoutSession`'s end rules: finished sets are kept, a camera count or a hold under way is kept, and a
/// self-reported set nobody marked done is not.
enum WorkoutEndNotice {
    /// - Parameters:
    ///   - savesHistory: false for a calibration sample, which never reaches history.
    ///   - hasOpenQuestion: the "How was that?" card is up.
    static func message(for session: WorkoutSession, savesHistory: Bool = true, hasOpenQuestion: Bool = false) -> String {
        var sentences = savesHistory
            ? kept(session)
            : ["This is a calibration sample, so nothing is added to workout history."]
        if hasOpenQuestion { sentences.append("The open “How was that?” question closes as it is.") }
        if session.isFollowingPlan, let plan = session.plan {
            let unfinished = plan.items.filter { session.planRecords[$0.id]?.outcome == nil }.count
            if unfinished == 1 { sentences.append("1 exercise in your plan stays unfinished.") }
            if unfinished > 1 { sentences.append("\(unfinished) exercises in your plan stay unfinished.") }
        }
        return sentences.joined(separator: " ")
    }

    private static func kept(_ session: WorkoutSession) -> [String] {
        let hasFinished = session.progress.values.contains { !$0.setReps.isEmpty }
        let underWay: Bool
        switch session.phase {
        case .exercising, .paused: underWay = true
        default: underWay = false
        }
        var partial: String?
        var unmarked = false
        if let exercise = session.exercise {
            if exercise.doseUnit == .seconds {
                if underWay { partial = "the seconds you have held so far" }
            } else if exercise.isSelfReported {
                unmarked = underWay || session.phase == .ready
            } else if underWay, session.repCount > 0 {
                partial = session.repCount == 1 ? "the 1 rep counted in this set"
                    : "the \(session.repCount) reps counted in this set"
            }
        }
        var sentences: [String]
        switch (hasFinished, partial) {
        case (true, let partial?): sentences = ["Your finished sets and \(partial) are saved to workout history."]
        case (true, nil): sentences = ["Your finished sets are saved to workout history."]
        case (false, let partial?):
            sentences = ["\(partial.prefix(1).uppercased())\(partial.dropFirst()) will be saved to workout history."]
        case (false, nil): sentences = ["No set is finished yet, so nothing is saved to workout history."]
        }
        if unmarked { sentences.append("A set you haven’t marked done isn’t saved.") }
        return sentences
    }
}
