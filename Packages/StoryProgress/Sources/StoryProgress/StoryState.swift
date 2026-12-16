import Foundation

/// The cycle in progress. Day keys are "yyyy-MM-dd" text in the calendar's time zone, computed once and stored.
public struct StoryCycle: Codable, Equatable, Sendable {
    public var number: Int
    public var startDayKey: String
    public var dayKeys: [String]
    public var creditedDayKeys: [String]
    public var score: Int

    public init(number: Int, startDayKey: String, dayKeys: [String], creditedDayKeys: [String] = [], score: Int = 0) {
        self.number = number
        self.startDayKey = startDayKey
        self.dayKeys = dayKeys
        self.creditedDayKeys = creditedDayKeys
        self.score = score
    }
}

public struct ArchivedCycle: Codable, Equatable, Sendable {
    public var number: Int
    public var dayKeys: [String]
    public var creditedDayKeys: [String]
    public var score: Int
    public var grade: String

    public init(number: Int, dayKeys: [String], creditedDayKeys: [String], score: Int, grade: String) {
        self.number = number
        self.dayKeys = dayKeys
        self.creditedDayKeys = creditedDayKeys
        self.score = score
        self.grade = grade
    }
}

public enum QueuedSceneKind: String, Codable, Equatable, Sendable {
    case progression
}

/// A scene unlocked by a credited day. It keeps the facts from the moment it unlocked.
public struct QueuedScene: Codable, Equatable, Sendable {
    public var id: String
    public var kind: QueuedSceneKind
    public var cycleNumber: Int
    public var dayCount: Int
    public var score: Int

    public init(id: String, kind: QueuedSceneKind, cycleNumber: Int, dayCount: Int, score: Int) {
        self.id = id
        self.kind = kind
        self.cycleNumber = cycleNumber
        self.dayCount = dayCount
        self.score = score
    }
}

/// A workout saved before the intro finished. Only one saved on the day the intro finishes can count.
public struct PreIntroWorkout: Codable, Equatable, Sendable {
    public var id: String
    public var dayKey: String

    public init(id: String, dayKey: String) {
        self.id = id
        self.dayKey = dayKey
    }
}

public struct StoryState: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public var introDone: Bool
    public var currentCycle: StoryCycle?
    public var archivedCycles: [ArchivedCycle]
    public var creditedWorkoutIDs: Set<String>
    /// Oldest first.
    public var queuedScenes: [QueuedScene]
    /// One amnesia scene is owed after an expiry, however many expiries happened. Cleared by completing
    /// or skipping `StoryProgress.amnesiaSceneID`.
    public var pendingAmnesia: Bool
    public var completedSceneIDs: Set<String>
    public var totalCreditedDays: Int
    /// Score of the most recently archived cycle.
    public var lastScore: Int
    public var storyFamiliarity: Int
    /// Latest time seen, for backward-clock detection.
    public var lastSeenDate: Date?
    public var preIntroWorkouts: [PreIntroWorkout]
    /// Immutable day key of every workout id ever observed, credited or ignored. Never recomputed.
    public var workoutDayKeys: [String: String]

    public init(
        schemaVersion: Int = StoryState.currentSchemaVersion,
        introDone: Bool = false,
        currentCycle: StoryCycle? = nil,
        archivedCycles: [ArchivedCycle] = [],
        creditedWorkoutIDs: Set<String> = [],
        queuedScenes: [QueuedScene] = [],
        pendingAmnesia: Bool = false,
        completedSceneIDs: Set<String> = [],
        totalCreditedDays: Int = 0,
        lastScore: Int = 0,
        storyFamiliarity: Int = 0,
        lastSeenDate: Date? = nil,
        preIntroWorkouts: [PreIntroWorkout] = [],
        workoutDayKeys: [String: String] = [:]
    ) {
        self.workoutDayKeys = workoutDayKeys
        self.schemaVersion = schemaVersion
        self.introDone = introDone
        self.currentCycle = currentCycle
        self.archivedCycles = archivedCycles
        self.creditedWorkoutIDs = creditedWorkoutIDs
        self.queuedScenes = queuedScenes
        self.pendingAmnesia = pendingAmnesia
        self.completedSceneIDs = completedSceneIDs
        self.totalCreditedDays = totalCreditedDays
        self.lastScore = lastScore
        self.storyFamiliarity = storyFamiliarity
        self.lastSeenDate = lastSeenDate
        self.preIntroWorkouts = preIntroWorkouts
    }
}
