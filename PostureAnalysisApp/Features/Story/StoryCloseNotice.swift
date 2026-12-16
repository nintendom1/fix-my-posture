import Foundation

/// What the story's Close confirmation says: exactly what is kept and what is lost if the player leaves now.
enum StoryCloseNotice {
    static let title = "Leave the story?"
    static let stay = "Keep reading"
    static let leave = "Leave"

    /// Where the visit stands. A developer scene or a replay saves nothing; a visit saves its place at every line.
    enum State: Equatable {
        /// A replay, or a scene a developer opened.
        case replay
        case beforeWorkout
        case choosingWorkout
        /// The workout step is over: a workout is saved, or "Not today" was chosen.
        case afterWorkout(savedWorkout: Bool)
    }

    /// - Parameter weekRunning: the visit belongs to a week that can end before the player comes back.
    static func message(_ state: State, weekRunning: Bool = false) -> String {
        let deadline = weekRunning ? " If this week ends first, the scene closes without a workout." : ""
        switch state {
        case .replay:
            return "You lose your place in this replay. Your story progress stays as it is."
        case .beforeWorkout:
            return "Your place is saved and nothing is lost. Continue Story picks up where you left off." + deadline
        case .choosingWorkout:
            return "Your place is saved. No workout is recorded yet. Continue Story brings you back to this choice."
                + deadline
        case .afterWorkout(let savedWorkout):
            let kept = savedWorkout ? "Your workout and your place are saved." : "Your place and your choice are saved."
            return "\(kept) Nothing is lost. Continue Story picks up where you left off."
        }
    }
}
