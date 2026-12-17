import Foundation

/// A saved workout as the story sees it. `startedAt` decides the day and the week; the end time never does.
public struct StoryWorkoutRecord: Codable, Equatable, Sendable {
    public var id: String
    public var startedAt: Date
    /// Sets that reached their target after the player's own correction. A stray rep is not one.
    public var finishedSets: Int
    /// How many of the finished sets were poor. Unknown form is never poor.
    public var poorFinishedSets: Int

    public init(id: String, startedAt: Date, finishedSets: Int, poorFinishedSets: Int = 0) {
        self.id = id
        self.startedAt = startedAt
        self.finishedSets = max(0, finishedSets)
        self.poorFinishedSets = min(max(0, poorFinishedSets), max(0, finishedSets))
    }
}

/// Everything that can change story progress. There is deliberately no event for deleting a workout record.
public enum StoryEvent: Codable, Equatable, Sendable {
    /// Continue Story picked a scene. Starts the week if none is running (not for `first-run`, which starts
    /// it at its workout), clears a wipe silently once Day 7 is unlocked, and begins the active visit.
    case visitStarted(sceneID: String)
    /// The app saves its place so a closed app resumes here with the same random picks.
    case visitProgressed(node: String, randomPicks: [String: Int])
    /// The scene reached its workout node, or was skipped to it. The first `first-run` does this to start week one.
    case visitWorkoutReached
    /// The visit's workout is over (run or used). `workoutID` and `startedAt` must match the `workoutSaved` event.
    case visitWorkoutFinished(workoutID: String, startedAt: Date, result: StoryWorkoutResult)
    /// The facts for the scene's extra lines, saved with the active visit so a resume shows them again.
    case visitExtraFacts([String: Int])
    /// "Not today": plays the closing with the rough reaction and gives no credit.
    case notToday
    /// Any saved workout, story or direct training. Credited once per id.
    case workoutSaved(StoryWorkoutRecord)
    /// How a saved workout went, kept so "Use today's workout" plays the matching reaction.
    case workoutAssessed(id: String, result: StoryWorkoutResult)
    /// A scene's closing was reached.
    case sceneCompleted(id: String)
    /// A scene's closing was skipped (only possible after the workout step).
    case sceneSkipped(id: String)
    /// The rating screen for this week appeared. Each week is rated once.
    case ratingShown(cycleNumber: Int)
    /// The app computed an archived week's highlights; they are stored with that week as plain values.
    case highlightsComputed(cycleNumber: Int, highlights: [StoryHighlight])
    /// App launch or foreground. Archives an expired week; never starts one.
    case tick
    /// Developer: end the current week now, as a normal week end. Does nothing without a running week.
    case resetWeek
    /// Developer: every stored day moves one day back, so today counts as the next day. Moments keep their times.
    case advanceDay
    /// Resets story state only.
    case newPlaythrough
}
