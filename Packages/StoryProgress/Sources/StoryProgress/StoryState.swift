import Foundation

/// How a story workout went (spec 3.3): rough means at least half the planned sets were poor or incomplete.
/// The app computes it; this package only stores it, in the story file and nowhere else.
public enum StoryWorkoutResult: String, Codable, Equatable, Sendable {
    case complete
    case rough
}

/// A short, plain-value highlight stored with an archived week. The app computes these (spec 3.6), so this
/// package never reads workout history.
public struct StoryHighlight: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Equatable, Sendable {
        case record
        case bestSet
    }

    public var exerciseID: String
    public var exerciseName: String
    /// "20 lb × 10" or "45 s".
    public var setSummary: String
    public var kind: Kind

    public init(exerciseID: String, exerciseName: String, setSummary: String, kind: Kind) {
        self.exerciseID = exerciseID
        self.exerciseName = exerciseName
        self.setSummary = setSummary
        self.kind = kind
    }
}

/// The week in progress. Day keys are "yyyy-MM-dd" text in the calendar's time zone, computed once and stored.
public struct StoryCycle: Codable, Equatable, Sendable {
    public var number: Int
    public var startDayKey: String
    public var dayKeys: [String]
    /// Days with at least one finished set, in the order they were credited.
    public var creditedDayKeys: [String]
    public var score: Int
    /// Finished sets across every workout credited to this week, direct training included.
    public var finishedSets: Int
    /// How many of those finished sets were poor (form unknown never counts as poor).
    public var poorFinishedSets: Int

    public init(
        number: Int,
        startDayKey: String,
        dayKeys: [String],
        creditedDayKeys: [String] = [],
        score: Int = 0,
        finishedSets: Int = 0,
        poorFinishedSets: Int = 0
    ) {
        self.number = number
        self.startDayKey = startDayKey
        self.dayKeys = dayKeys
        self.creditedDayKeys = creditedDayKeys
        self.score = score
        self.finishedSets = finishedSets
        self.poorFinishedSets = poorFinishedSets
    }

    private enum CodingKeys: String, CodingKey {
        case number, startDayKey, dayKeys, creditedDayKeys, score, finishedSets, poorFinishedSets
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        number = try c.decodeIfPresent(Int.self, forKey: .number) ?? 1
        dayKeys = try c.decodeIfPresent([String].self, forKey: .dayKeys) ?? []
        startDayKey = try c.decodeIfPresent(String.self, forKey: .startDayKey) ?? dayKeys.first ?? ""
        creditedDayKeys = try c.decodeIfPresent([String].self, forKey: .creditedDayKeys) ?? []
        score = try c.decodeIfPresent(Int.self, forKey: .score) ?? creditedDayKeys.count
        finishedSets = try c.decodeIfPresent(Int.self, forKey: .finishedSets) ?? 0
        poorFinishedSets = try c.decodeIfPresent(Int.self, forKey: .poorFinishedSets) ?? 0
    }
}

public struct ArchivedCycle: Codable, Equatable, Sendable {
    public var number: Int
    public var dayKeys: [String]
    public var creditedDayKeys: [String]
    public var score: Int
    public var finishedSets: Int
    public var poorFinishedSets: Int
    /// Nil for a week with no finished set: it earns no rating.
    public var grade: String?
    /// Plain values the app stored after archiving, so a later edit to history never changes an old rating.
    public var highlights: [StoryHighlight]
    /// Set only for a week ended early by `.resetWeek`. `dayKeys` still spans all seven days, so later days belong
    /// to this week only for workouts that started before this moment.
    public var endedEarlyAt: Date?
    /// The local day of `endedEarlyAt`, stored once. The next week may start on this day.
    public var endedEarlyDayKey: String?

    public init(
        number: Int,
        dayKeys: [String],
        creditedDayKeys: [String],
        score: Int,
        finishedSets: Int = 0,
        poorFinishedSets: Int = 0,
        grade: String?,
        highlights: [StoryHighlight] = []
    ) {
        self.number = number
        self.dayKeys = dayKeys
        self.creditedDayKeys = creditedDayKeys
        self.score = score
        self.finishedSets = finishedSets
        self.poorFinishedSets = poorFinishedSets
        self.grade = grade
        self.highlights = highlights
    }

    private enum CodingKeys: String, CodingKey {
        case number, dayKeys, creditedDayKeys, score, finishedSets, poorFinishedSets, grade, highlights
        case endedEarlyAt, endedEarlyDayKey
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        number = try c.decodeIfPresent(Int.self, forKey: .number) ?? 1
        dayKeys = try c.decodeIfPresent([String].self, forKey: .dayKeys) ?? []
        creditedDayKeys = try c.decodeIfPresent([String].self, forKey: .creditedDayKeys) ?? []
        score = try c.decodeIfPresent(Int.self, forKey: .score) ?? creditedDayKeys.count
        finishedSets = try c.decodeIfPresent(Int.self, forKey: .finishedSets) ?? 0
        poorFinishedSets = try c.decodeIfPresent(Int.self, forKey: .poorFinishedSets) ?? 0
        grade = try c.decodeIfPresent(String.self, forKey: .grade)
        highlights = try c.decodeIfPresent([StoryHighlight].self, forKey: .highlights) ?? []
        endedEarlyAt = try c.decodeIfPresent(Date.self, forKey: .endedEarlyAt)
        endedEarlyDayKey = try c.decodeIfPresent(String.self, forKey: .endedEarlyDayKey)
    }
}

/// The scene being played, saved so a closed app resumes it (spec 3.2).
public struct StoryVisit: Codable, Equatable, Sendable {
    public var sceneID: String
    /// The node the scene was last at; nil before the first checkpoint.
    public var node: String?
    /// The text index each `random` node picked, by node id, so resume shows the same line.
    public var randomPicks: [String: Int]
    /// The workout this visit ran or used. Nil before the workout and after "Not today".
    public var workoutID: String?
    /// Nil until the workout step is over. Set (rough) by "Not today" and by a week ending mid-visit.
    public var result: StoryWorkoutResult?
    /// The local day the visit's workout started, when it had one. "Done today" is credited to this day.
    public var workoutDayKey: String?
    /// The week the visit began in; nil for a `first-run` visit that has not reached its workout.
    public var cycleNumber: Int?
    /// Facts the app computed for the scene's extra lines, kept so a resumed scene says the same things.
    public var extraFacts: [String: Int]

    public init(
        sceneID: String,
        node: String? = nil,
        randomPicks: [String: Int] = [:],
        workoutID: String? = nil,
        result: StoryWorkoutResult? = nil,
        workoutDayKey: String? = nil,
        cycleNumber: Int? = nil,
        extraFacts: [String: Int] = [:]
    ) {
        self.sceneID = sceneID
        self.node = node
        self.randomPicks = randomPicks
        self.workoutID = workoutID
        self.result = result
        self.workoutDayKey = workoutDayKey
        self.cycleNumber = cycleNumber
        self.extraFacts = extraFacts
    }

    private enum CodingKeys: String, CodingKey {
        case sceneID, node, randomPicks, workoutID, result, workoutDayKey, cycleNumber, extraFacts
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sceneID = try c.decode(String.self, forKey: .sceneID)
        node = try c.decodeIfPresent(String.self, forKey: .node)
        randomPicks = try c.decodeIfPresent([String: Int].self, forKey: .randomPicks) ?? [:]
        workoutID = try c.decodeIfPresent(String.self, forKey: .workoutID)
        result = try c.decodeIfPresent(StoryWorkoutResult.self, forKey: .result)
        workoutDayKey = try c.decodeIfPresent(String.self, forKey: .workoutDayKey)
        cycleNumber = try c.decodeIfPresent(Int.self, forKey: .cycleNumber)
        extraFacts = try c.decodeIfPresent([String: Int].self, forKey: .extraFacts) ?? [:]
    }
}

/// A workout saved before the first story visit reached its workout. Only one saved on that day can count.
public struct PreIntroWorkout: Codable, Equatable, Sendable {
    public var id: String
    public var dayKey: String
    public var finishedSets: Int
    public var poorFinishedSets: Int

    public init(id: String, dayKey: String, finishedSets: Int = 1, poorFinishedSets: Int = 0) {
        self.id = id
        self.dayKey = dayKey
        self.finishedSets = finishedSets
        self.poorFinishedSets = poorFinishedSets
    }

    private enum CodingKeys: String, CodingKey { case id, dayKey, finishedSets, poorFinishedSets }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        dayKey = try c.decode(String.self, forKey: .dayKey)
        finishedSets = try c.decodeIfPresent(Int.self, forKey: .finishedSets) ?? 1
        poorFinishedSets = try c.decodeIfPresent(Int.self, forKey: .poorFinishedSets) ?? 0
    }
}

public struct StoryState: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 2

    public var schemaVersion: Int
    /// True once `first-run` has reached its workout (or been skipped to it).
    public var introDone: Bool
    /// The week in progress. Nil before the first week, and between weeks: after a week expires the next one
    /// starts at the first workout or story visit, not on app open.
    public var currentCycle: StoryCycle?
    public var archivedCycles: [ArchivedCycle]
    public var creditedWorkoutIDs: Set<String>
    /// One wipe scene is owed after an expiry, however many expiries happened. Cleared by completing a wipe
    /// scene, or silently by the next visit once Day 7 is unlocked.
    public var pendingWipe: Bool
    /// Scenes whose closing was reached or skipped, ever. `wipe-first` is picked only if it is not in here.
    public var seenSceneIDs: Set<String>
    /// True once a week's score has reached 7. It is never taken back, and a wipe never removes it.
    public var daySevenUnlocked: Bool
    /// Workouts credited since the story began; shown in text as "once" or "5 times".
    public var storyWorkoutCount: Int
    /// Weeks whose rating screen has appeared. Each week is rated at most once.
    public var ratedCycleNumbers: Set<Int>
    /// The scene in progress, if the app was closed mid-scene.
    public var activeVisit: StoryVisit?
    /// Days whose story is done: a scene's closing was reached or skipped after a workout that started that day.
    public var storyDoneDayKeys: [String]
    /// Workouts a visit already ran or used, so "Use today's workout" is only offered for an unused one.
    public var usedWorkoutIDs: Set<String>
    /// The result each scene last played with, for replay.
    public var savedResults: [String: StoryWorkoutResult]
    public var totalCreditedDays: Int
    /// Score of the most recently archived cycle.
    public var lastScore: Int
    public var storyFamiliarity: Int
    /// Latest time seen, for backward-clock detection.
    public var lastSeenDate: Date?
    public var preIntroWorkouts: [PreIntroWorkout]
    /// Immutable day key of every workout id ever observed, credited or ignored. Never recomputed.
    public var workoutDayKeys: [String: String]
    /// The random picks each scene last played with, kept with `savedResults` so replay shows the same lines.
    public var savedPicks: [String: [String: Int]]
    /// How each saved workout went, by id.
    public var workoutResults: [String: StoryWorkoutResult]
    /// When she met the player: the first closing of an ordinary scene that used a real workout. Nil means neutral.
    public var metAt: Date?
    /// The week that meeting's visit belonged to. A day key could not tell two weeks sharing a reset day apart.
    public var metCycleNumber: Int?
    /// The last week in which a scene's closing showed her the player.
    public var seenCycleNumber: Int?
    /// The first day she saw the player in `seenCycleNumber`: where her memory of that week starts.
    public var seenDayKey: String?
    /// The last day the player chose "Not today".
    public var notTodayDayKey: String?
    /// When each observed workout started, so trimming knows which real times to leave behind.
    public var workoutStartDates: [String: Date] = [:]
    /// Workouts started at or before this moment belong to weeks that were trimmed. Nil until the first trim.
    public var ignoredThrough: Date?
    /// When "Reset story" started this playthrough. Workouts that started before it never count. Nil for a story
    /// that was never reset.
    public var playthroughStartedAt: Date?

    public init(
        schemaVersion: Int = StoryState.currentSchemaVersion,
        introDone: Bool = false,
        currentCycle: StoryCycle? = nil,
        archivedCycles: [ArchivedCycle] = [],
        creditedWorkoutIDs: Set<String> = [],
        pendingWipe: Bool = false,
        seenSceneIDs: Set<String> = [],
        daySevenUnlocked: Bool = false,
        storyWorkoutCount: Int = 0,
        ratedCycleNumbers: Set<Int> = [],
        activeVisit: StoryVisit? = nil,
        storyDoneDayKeys: [String] = [],
        usedWorkoutIDs: Set<String> = [],
        savedResults: [String: StoryWorkoutResult] = [:],
        totalCreditedDays: Int = 0,
        lastScore: Int = 0,
        storyFamiliarity: Int = 0,
        lastSeenDate: Date? = nil,
        preIntroWorkouts: [PreIntroWorkout] = [],
        workoutDayKeys: [String: String] = [:],
        savedPicks: [String: [String: Int]] = [:],
        workoutResults: [String: StoryWorkoutResult] = [:],
        metAt: Date? = nil,
        metCycleNumber: Int? = nil,
        seenCycleNumber: Int? = nil,
        seenDayKey: String? = nil,
        notTodayDayKey: String? = nil
    ) {
        self.metAt = metAt
        self.metCycleNumber = metCycleNumber
        self.seenCycleNumber = seenCycleNumber
        self.seenDayKey = seenDayKey
        self.notTodayDayKey = notTodayDayKey
        self.workoutResults = workoutResults
        self.schemaVersion = schemaVersion
        self.introDone = introDone
        self.currentCycle = currentCycle
        self.archivedCycles = archivedCycles
        self.creditedWorkoutIDs = creditedWorkoutIDs
        self.pendingWipe = pendingWipe
        self.seenSceneIDs = seenSceneIDs
        self.daySevenUnlocked = daySevenUnlocked
        self.storyWorkoutCount = storyWorkoutCount
        self.ratedCycleNumbers = ratedCycleNumbers
        self.activeVisit = activeVisit
        self.storyDoneDayKeys = storyDoneDayKeys
        self.usedWorkoutIDs = usedWorkoutIDs
        self.savedResults = savedResults
        self.totalCreditedDays = totalCreditedDays
        self.lastScore = lastScore
        self.storyFamiliarity = storyFamiliarity
        self.lastSeenDate = lastSeenDate
        self.preIntroWorkouts = preIntroWorkouts
        self.workoutDayKeys = workoutDayKeys
        self.savedPicks = savedPicks
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, introDone, currentCycle, archivedCycles, creditedWorkoutIDs, pendingWipe, seenSceneIDs
        case daySevenUnlocked, storyWorkoutCount, ratedCycleNumbers, activeVisit, storyDoneDayKeys, usedWorkoutIDs
        case savedResults, totalCreditedDays, lastScore, storyFamiliarity, lastSeenDate, preIntroWorkouts, workoutDayKeys
        case savedPicks, workoutResults, metAt, metCycleNumber, seenCycleNumber, seenDayKey, notTodayDayKey
        case workoutStartDates, ignoredThrough, playthroughStartedAt
    }

    /// Every key is optional so a file missing any of them still loads.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? Self.currentSchemaVersion
        introDone = try c.decodeIfPresent(Bool.self, forKey: .introDone) ?? false
        currentCycle = try c.decodeIfPresent(StoryCycle.self, forKey: .currentCycle)
        archivedCycles = try c.decodeIfPresent([ArchivedCycle].self, forKey: .archivedCycles) ?? []
        creditedWorkoutIDs = try c.decodeIfPresent(Set<String>.self, forKey: .creditedWorkoutIDs) ?? []
        pendingWipe = try c.decodeIfPresent(Bool.self, forKey: .pendingWipe) ?? false
        seenSceneIDs = try c.decodeIfPresent(Set<String>.self, forKey: .seenSceneIDs) ?? []
        daySevenUnlocked = try c.decodeIfPresent(Bool.self, forKey: .daySevenUnlocked) ?? false
        storyWorkoutCount = try c.decodeIfPresent(Int.self, forKey: .storyWorkoutCount) ?? 0
        ratedCycleNumbers = try c.decodeIfPresent(Set<Int>.self, forKey: .ratedCycleNumbers) ?? []
        activeVisit = try c.decodeIfPresent(StoryVisit.self, forKey: .activeVisit)
        storyDoneDayKeys = try c.decodeIfPresent([String].self, forKey: .storyDoneDayKeys) ?? []
        usedWorkoutIDs = try c.decodeIfPresent(Set<String>.self, forKey: .usedWorkoutIDs) ?? []
        savedResults = try c.decodeIfPresent([String: StoryWorkoutResult].self, forKey: .savedResults) ?? [:]
        totalCreditedDays = try c.decodeIfPresent(Int.self, forKey: .totalCreditedDays) ?? 0
        lastScore = try c.decodeIfPresent(Int.self, forKey: .lastScore) ?? 0
        storyFamiliarity = try c.decodeIfPresent(Int.self, forKey: .storyFamiliarity) ?? 0
        lastSeenDate = try c.decodeIfPresent(Date.self, forKey: .lastSeenDate)
        preIntroWorkouts = try c.decodeIfPresent([PreIntroWorkout].self, forKey: .preIntroWorkouts) ?? []
        workoutDayKeys = try c.decodeIfPresent([String: String].self, forKey: .workoutDayKeys) ?? [:]
        savedPicks = try c.decodeIfPresent([String: [String: Int]].self, forKey: .savedPicks) ?? [:]
        workoutResults = try c.decodeIfPresent([String: StoryWorkoutResult].self, forKey: .workoutResults) ?? [:]
        metAt = try c.decodeIfPresent(Date.self, forKey: .metAt)
        metCycleNumber = try c.decodeIfPresent(Int.self, forKey: .metCycleNumber)
        seenCycleNumber = try c.decodeIfPresent(Int.self, forKey: .seenCycleNumber)
        seenDayKey = try c.decodeIfPresent(String.self, forKey: .seenDayKey)
        notTodayDayKey = try c.decodeIfPresent(String.self, forKey: .notTodayDayKey)
        workoutStartDates = try c.decodeIfPresent([String: Date].self, forKey: .workoutStartDates) ?? [:]
        ignoredThrough = try c.decodeIfPresent(Date.self, forKey: .ignoredThrough)
        playthroughStartedAt = try c.decodeIfPresent(Date.self, forKey: .playthroughStartedAt)
    }
}
