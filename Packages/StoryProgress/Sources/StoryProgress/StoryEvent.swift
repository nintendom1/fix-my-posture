import Foundation

/// Everything that can change story progress. There is deliberately no event for deleting a workout record.
public enum StoryEvent: Codable, Equatable, Sendable {
    case introFinished
    case introSkipped
    case workoutSaved(id: String, endedAt: Date)
    /// App launch or foreground. Checks cycle expiry.
    case tick
    case sceneCompleted(id: String)
    case sceneSkipped(id: String)
    /// Resets story state only.
    case newPlaythrough
}
