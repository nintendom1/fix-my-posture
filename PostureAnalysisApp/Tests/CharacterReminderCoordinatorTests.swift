import AdaptiveTraining
import Foundation
import UserNotifications
import XCTest
@testable import PostureAnalysisApp

@MainActor
final class CharacterReminderCoordinatorTests: XCTestCase {
    private let exerciseCatalog = LiveExerciseCatalog()

    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        return value
    }

    func testCharacterPlansDatedRequestsWithSuggestionArtAndUniqueIdentifiers() async throws {
        let scenarioCatalog = try NotificationScenarioCatalog.bundled()
        let preferences = InMemoryPreferences()
        preferences.workoutReminderSettings = settings(style: .character)
        let scheduler = MemoryWorkoutReminderScheduler()
        let coordinator = makeCoordinator(
            preferences: preferences,
            scheduler: scheduler,
            scenarioCatalog: scenarioCatalog,
            now: { self.date(2026, 10, 17, hour: 10) }
        )

        await coordinator.reconcileNow()

        XCTAssertFalse(scheduler.requests.isEmpty)
        XCTAssertTrue(scheduler.requests.allSatisfy { !$0.repeats })
        XCTAssertTrue(scheduler.requests.allSatisfy { $0.target == .exercise(.shoulderPress) })
        XCTAssertTrue(scheduler.requests.allSatisfy { $0.imageAssetName != nil })
        XCTAssertTrue(scheduler.requests.allSatisfy {
            $0.categoryIdentifier == NotificationCategory.nudge
        })
        XCTAssertEqual(Set(scheduler.requests.map(\.identifier)).count, scheduler.requests.count)
        XCTAssertLessThanOrEqual(scheduler.requests.count, NotificationPolicy.standard.maximumRequests)
        let fireDates = scheduler.requests.compactMap { calendar.date(from: $0.dateComponents) }
        XCTAssertEqual(fireDates, fireDates.sorted())
        let firstRequest = try XCTUnwrap(scheduler.requests.first)
        XCTAssertTrue(firstRequest.title.contains(exerciseSuggestion()))
    }

    func testCharacterRoutineSuggestionUsesTheExistingDurationEstimate() async throws {
        let scenarioCatalog = try NotificationScenarioCatalog.bundled()
        let preferences = InMemoryPreferences()
        preferences.workoutReminderSettings = settings(style: .character)
        let savedRoutine = routine("Upper Body", exercises: [.shoulderPress])
        let scheduler = MemoryWorkoutReminderScheduler()
        let coordinator = makeCoordinator(
            preferences: preferences,
            routines: ReminderRoutineRepository([savedRoutine]),
            scheduler: scheduler,
            scenarioCatalog: scenarioCatalog,
            now: { self.date(2026, 10, 17, hour: 10) }
        )

        await coordinator.reconcileNow()

        let minutes = RoutineEstimator.minutes(
            for: savedRoutine.set,
            exercises: exerciseCatalog.all,
            restPolicy: preferences.restPolicy
        )
        let firstRequest = try XCTUnwrap(scheduler.requests.first)
        XCTAssertTrue(firstRequest.title.contains("Upper Body · about \(minutes) min"))
        XCTAssertTrue(scheduler.requests.allSatisfy { $0.target == .routine(savedRoutine.set.id) })
    }

    func testCharacterExerciseSuggestionUsesSavedPerSideTarget() async throws {
        let scenarioCatalog = try NotificationScenarioCatalog.bundled()
        // The one-arm dumbbell row keeps its established " / side" target.
        let exercise = try XCTUnwrap(exerciseCatalog.exercise(.dumbbellRow))
        let preferences = InMemoryPreferences()
        preferences.workoutReminderSettings = settings(style: .character)
        preferences.setExerciseTarget(
            ExerciseTarget(sets: 3, repMinimum: 10, repMaximum: 12),
            for: exercise.id.rawValue
        )
        let scheduler = MemoryWorkoutReminderScheduler()
        let coordinator = makeCoordinator(
            preferences: preferences,
            exerciseCatalog: ReminderExerciseCatalog(exercises: [exercise]),
            scheduler: scheduler,
            scenarioCatalog: scenarioCatalog,
            now: { self.date(2026, 10, 17, hour: 10) }
        )

        await coordinator.reconcileNow()

        let firstRequest = try XCTUnwrap(scheduler.requests.first)
        XCTAssertTrue(firstRequest.title.contains("\(exercise.presentation.shortName) · 3 × 10–12 / side"))
    }

    func testCharacterLungeSuggestionNamesEachLeg() async throws {
        let scenarioCatalog = try NotificationScenarioCatalog.bundled()
        let exercise = try XCTUnwrap(exerciseCatalog.exercise(.rearLunge))
        let preferences = InMemoryPreferences()
        preferences.workoutReminderSettings = settings(style: .character)
        preferences.setExerciseTarget(
            ExerciseTarget(sets: 3, repMinimum: 10, repMaximum: 12),
            for: exercise.id.rawValue
        )
        let scheduler = MemoryWorkoutReminderScheduler()
        let coordinator = makeCoordinator(
            preferences: preferences,
            exerciseCatalog: ReminderExerciseCatalog(exercises: [exercise]),
            scheduler: scheduler,
            scenarioCatalog: scenarioCatalog,
            now: { self.date(2026, 10, 17, hour: 10) }
        )

        await coordinator.reconcileNow()

        let firstRequest = try XCTUnwrap(scheduler.requests.first)
        XCTAssertTrue(firstRequest.title.contains("Rear Lunge · 3 × 10–12 each leg"))
    }

    func testPlainModeMatchesLegacyScheduleBuilderExactly() async throws {
        let preferences = InMemoryPreferences()
        let plainSettings = settings(style: .plain, recurrence: .weekly, weekdays: [2, 4, 6])
        preferences.workoutReminderSettings = plainSettings
        let scheduler = MemoryWorkoutReminderScheduler()
        let now = date(2026, 10, 17, hour: 10)
        let coordinator = makeCoordinator(
            preferences: preferences,
            scheduler: scheduler,
            scenarioCatalog: try NotificationScenarioCatalog.bundled(),
            now: { now }
        )

        await coordinator.reconcileNow()

        let expected = WorkoutReminderScheduleBuilder.requests(
            settings: plainSettings,
            title: "Time for exercise",
            body: legacyExerciseCopy(),
            target: .exercise(.shoulderPress),
            now: now,
            calendar: calendar
        )
        XCTAssertEqual(scheduler.requests, expected)
    }

    func testCharacterModeWithoutCatalogFallsBackToPlainRequests() async {
        let preferences = InMemoryPreferences()
        let characterSettings = settings(style: .character)
        preferences.workoutReminderSettings = characterSettings
        let scheduler = MemoryWorkoutReminderScheduler()
        let now = date(2026, 10, 17, hour: 10)
        let coordinator = makeCoordinator(
            preferences: preferences,
            scheduler: scheduler,
            scenarioCatalog: nil,
            now: { now }
        )

        await coordinator.reconcileNow()

        let expected = WorkoutReminderScheduleBuilder.requests(
            settings: characterSettings,
            title: "Time for exercise",
            body: legacyExerciseCopy(),
            target: .exercise(.shoulderPress),
            now: now,
            calendar: calendar
        )
        XCTAssertEqual(scheduler.requests, expected)
    }

    func testFirstEverReminderStaysOnEarliestFireUntilItPasses() async throws {
        let scenarioCatalog = try NotificationScenarioCatalog.bundled()
        let preferences = InMemoryPreferences()
        preferences.workoutReminderSettings = settings(style: .character)
        let scheduler = MemoryWorkoutReminderScheduler()
        var now = date(2026, 10, 17, hour: 10)
        let coordinator = makeCoordinator(
            preferences: preferences,
            scheduler: scheduler,
            scenarioCatalog: scenarioCatalog,
            now: { now }
        )

        await coordinator.reconcileNow()
        let firstPlan = scheduler.requests
        let firstFireDate = try XCTUnwrap(firstPlan.first.flatMap { calendar.date(from: $0.dateComponents) })
        let firstEverCopyBody = try firstEverBody(for: firstFireDate, catalog: scenarioCatalog)
        XCTAssertEqual(firstPlan.first?.body, firstEverCopyBody)
        XCTAssertEqual(preferences.characterNotificationIntroDate, firstFireDate)

        now = date(2026, 10, 17, hour: 11)
        await coordinator.reconcileNow()
        let beforeFire = try XCTUnwrap(scheduler.requests.first)
        XCTAssertEqual(calendar.date(from: beforeFire.dateComponents), firstFireDate)
        XCTAssertEqual(beforeFire.body, firstEverCopyBody)
        XCTAssertEqual(preferences.characterNotificationIntroDate, firstFireDate)

        // At the exact fire time the strict comparison must stop classifying later reminders as first-ever.
        now = firstFireDate
        await coordinator.reconcileNow()
        let nextDay = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: firstFireDate))
        let nextDayFirstEverBody = try firstEverBody(for: nextDay, catalog: scenarioCatalog)
        XCTAssertFalse(scheduler.requests.contains { $0.body == nextDayFirstEverBody })

        now = firstFireDate.addingTimeInterval(1)
        await coordinator.reconcileNow()
        XCTAssertFalse(scheduler.requests.contains { $0.body == nextDayFirstEverBody })
    }

    func testNeutralSaysTheFirstEverLineOnlyUntilItsDeliveryTimePasses() async throws {
        let scenarioCatalog = try NotificationScenarioCatalog.bundled()
        let preferences = InMemoryPreferences()
        preferences.workoutReminderSettings = settings(style: .character)
        let scheduler = MemoryWorkoutReminderScheduler()
        var now = date(2026, 10, 17, hour: 10)
        let coordinator = makeCoordinator(
            preferences: preferences, scheduler: scheduler, scenarioCatalog: scenarioCatalog,
            now: { now }, storyVoice: FakeStoryVoice(.neutral)
        )
        func neutralBodies(_ id: String) throws -> Set<String> {
            let scenario = try XCTUnwrap(scenarioCatalog.scenario(id: id))
            return Set(scenario.copy.compactMap { $0.text(in: .neutral, remembered: false)?.text })
        }
        let firstEver = try neutralBodies("first-ever-notification")
        let neverEstablished = try neutralBodies("never-established-history")
        let firstFire = date(2026, 10, 17, hour: 18)

        await coordinator.reconcileNow()
        await coordinator.reconcileNow()
        XCTAssertTrue(firstEver.contains(try XCTUnwrap(scheduler.requests.first).body))
        XCTAssertEqual(preferences.neutralNotificationIntroDate, firstFire)

        now = firstFire.addingTimeInterval(1)
        await coordinator.reconcileNow()

        XCTAssertFalse(scheduler.requests.contains { firstEver.contains($0.body) })
        XCTAssertTrue(neverEstablished.contains(try XCTUnwrap(scheduler.requests.first).body))
        XCTAssertEqual(preferences.neutralNotificationIntroDate, firstFire)
        XCTAssertNil(preferences.characterNotificationIntroDate, "Neutral never uses up her introduction")
    }

    func testIntroductionWaitsForAReminderWhenTheEarliestPlannedSlotIsAFollowUp() async throws {
        let scenarioCatalog = try NotificationScenarioCatalog.bundled()
        let preferences = InMemoryPreferences()
        preferences.workoutReminderSettings = settings(style: .character)
        let scheduler = MemoryWorkoutReminderScheduler()
        // A recent workout means follow-ups exist. At 19:00 the 18:00 reminder has passed,
        // so the earliest slot left today is the follow-up.
        let history = ReminderHistoryRepository(records: [workout(endedAt: date(2026, 10, 16, hour: 12))])
        var now = date(2026, 10, 17, hour: 19)
        let coordinator = makeCoordinator(
            preferences: preferences,
            workoutHistory: history,
            scheduler: scheduler,
            scenarioCatalog: scenarioCatalog,
            now: { now }
        )

        await coordinator.reconcileNow()

        XCTAssertTrue(try XCTUnwrap(scheduler.requests.first).identifier.hasSuffix("2026-10-17.1"))
        XCTAssertNil(preferences.characterNotificationIntroDate)

        // The next day's first slot is a reminder, so it carries the introduction and records its time.
        now = date(2026, 10, 18, hour: 8)
        await coordinator.reconcileNow()

        let reminderDate = date(2026, 10, 18, hour: 18)
        XCTAssertEqual(try XCTUnwrap(scheduler.requests.first).body,
                       try firstEverBody(for: reminderDate, catalog: scenarioCatalog))
        XCTAssertEqual(preferences.characterNotificationIntroDate, reminderDate)
    }

    func testReconcileLogsWhatItScheduled() async throws {
        let preferences = InMemoryPreferences()
        preferences.workoutReminderSettings = settings(style: .character)
        let log = MemoryNotificationEventLog()
        let coordinator = makeCoordinator(
            preferences: preferences, scenarioCatalog: try NotificationScenarioCatalog.bundled(),
            eventLog: log, now: { self.date(2026, 10, 17, hour: 10) }
        )

        await coordinator.reconcileNow()

        XCTAssertTrue(log.contains("reconcile: character style, scheduling 14 reminders, first at 2026-10-17 18:00:00"))
    }

    func testReconcileLogsWhyNothingWasScheduled() async throws {
        let off = InMemoryPreferences()
        off.workoutReminderSettings = settings(enabled: false, style: .character)
        let offLog = MemoryNotificationEventLog()
        await makeCoordinator(preferences: off, eventLog: offLog).reconcileNow()
        XCTAssertTrue(offLog.contains("reconcile: reminders are off"))

        let on = InMemoryPreferences()
        on.workoutReminderSettings = settings(style: .character)
        let deniedLog = MemoryNotificationEventLog()
        await makeCoordinator(
            preferences: on, scheduler: MemoryWorkoutReminderScheduler(status: .denied), eventLog: deniedLog
        ).reconcileNow()
        XCTAssertTrue(deniedLog.contains("reconcile: notifications are not authorized (denied)"))
    }

    func testAMissingAcknowledgmentIsExplainedInTheLog() async throws {
        let scenarioCatalog = try NotificationScenarioCatalog.bundled()
        let record = workout(endedAt: date(2026, 10, 17, hour: 17))
        let earlierToday = workout(endedAt: date(2026, 10, 17, hour: 8))
        let cases: [(reason: String, settings: WorkoutReminderSettings, status: WorkoutReminderAuthorizationStatus,
                     records: [WorkoutRecord])] = [
            ("reminders are off", settings(enabled: false, style: .character), .authorized, [record]),
            ("style is Plain", settings(style: .plain), .authorized, [record]),
            ("notifications are not authorized (denied)", settings(style: .character), .denied, [record]),
            ("not the first workout of the day", settings(style: .character), .authorized, [earlierToday, record])
        ]
        for testCase in cases {
            let preferences = InMemoryPreferences()
            preferences.workoutReminderSettings = testCase.settings
            let scheduler = MemoryWorkoutReminderScheduler(status: testCase.status)
            let log = MemoryNotificationEventLog()
            let coordinator = makeCoordinator(
                preferences: preferences, workoutHistory: ReminderHistoryRepository(records: testCase.records),
                scheduler: scheduler, scenarioCatalog: scenarioCatalog, eventLog: log,
                now: { self.date(2026, 10, 17, hour: 17) }
            )

            await assertNoAcknowledgmentAfterSave(coordinator, scheduler: scheduler, record: record)

            XCTAssertTrue(log.contains("ack: skipped, \(testCase.reason)"), testCase.reason)
        }
    }

    func testAScheduledAcknowledgmentIsLogged() async throws {
        let preferences = InMemoryPreferences()
        preferences.workoutReminderSettings = settings(style: .character)
        let record = workout(endedAt: date(2026, 10, 17, hour: 17))
        let scheduler = MemoryWorkoutReminderScheduler()
        let log = MemoryNotificationEventLog()
        let coordinator = makeCoordinator(
            preferences: preferences, workoutHistory: ReminderHistoryRepository(records: [record]),
            scheduler: scheduler, scenarioCatalog: try NotificationScenarioCatalog.bundled(), eventLog: log,
            now: { self.date(2026, 10, 17, hour: 17) }
        )
        let scheduled = expectation(description: "acknowledgment scheduled")
        scheduler.onScheduleAcknowledgment = { scheduled.fulfill() }

        coordinator.workoutSaved(record)
        await fulfillment(of: [scheduled], timeout: 2)

        XCTAssertTrue(log.contains("workoutSaved: workout ended 2026-10-17 17:00:00"))
        XCTAssertTrue(log.contains("ack: scheduling first-completed-session variant"))
        XCTAssertTrue(log.contains("in 1s"))
    }

    func testDisabledDeniedAndMissingRecommendationCharacterModesScheduleNothing() async throws {
        let scenarioCatalog = try NotificationScenarioCatalog.bundled()

        let disabledPreferences = InMemoryPreferences()
        disabledPreferences.workoutReminderSettings = settings(enabled: false, style: .character)
        let disabledScheduler = MemoryWorkoutReminderScheduler()
        let disabledCoordinator = makeCoordinator(
            preferences: disabledPreferences,
            scheduler: disabledScheduler,
            scenarioCatalog: scenarioCatalog
        )
        await disabledCoordinator.reconcileNow()
        XCTAssertTrue(disabledScheduler.requests.isEmpty)

        let deniedPreferences = InMemoryPreferences()
        deniedPreferences.workoutReminderSettings = settings(style: .character)
        let deniedScheduler = MemoryWorkoutReminderScheduler(status: .denied)
        let deniedCoordinator = makeCoordinator(
            preferences: deniedPreferences,
            scheduler: deniedScheduler,
            scenarioCatalog: scenarioCatalog
        )
        await deniedCoordinator.reconcileNow()
        XCTAssertTrue(deniedScheduler.requests.isEmpty)

        let noRecommendationPreferences = InMemoryPreferences()
        noRecommendationPreferences.workoutReminderSettings = settings(style: .character)
        let noRecommendationScheduler = MemoryWorkoutReminderScheduler()
        let noRecommendationCoordinator = makeCoordinator(
            preferences: noRecommendationPreferences,
            exerciseCatalog: ReminderExerciseCatalog(exercises: []),
            scheduler: noRecommendationScheduler,
            scenarioCatalog: scenarioCatalog
        )
        await noRecommendationCoordinator.reconcileNow()
        XCTAssertTrue(noRecommendationScheduler.requests.isEmpty)
    }

    func testAcknowledgmentUsesCharacterCategoryPrefixAndOneSecondDelay() async throws {
        let scenarioCatalog = try NotificationScenarioCatalog.bundled()
        let preferences = InMemoryPreferences()
        preferences.workoutReminderSettings = settings(style: .character)
        let record = workout(endedAt: date(2026, 10, 17, hour: 17))
        let history = ReminderHistoryRepository(records: [record])
        let scheduler = MemoryWorkoutReminderScheduler()
        let coordinator = makeCoordinator(
            preferences: preferences,
            workoutHistory: history,
            scheduler: scheduler,
            scenarioCatalog: scenarioCatalog,
            now: { self.date(2026, 10, 17, hour: 17) }
        )
        let acknowledgment = expectation(description: "acknowledgment scheduled")
        scheduler.onScheduleAcknowledgment = { acknowledgment.fulfill() }

        coordinator.workoutSaved(record)
        await fulfillment(of: [acknowledgment], timeout: 2)

        let request = try XCTUnwrap(scheduler.acknowledgments.first)
        XCTAssertEqual(request.identifier,
                       WorkoutAcknowledgmentRequest.identifierPrefix + record.id.uuidString)
        XCTAssertTrue(request.identifier.hasPrefix(WorkoutAcknowledgmentRequest.identifierPrefix))
        XCTAssertEqual(request.delaySeconds, 1)
        XCTAssertEqual(request.categoryIdentifier, NotificationCategory.acknowledgment)
        XCTAssertTrue(request.userInfo.isEmpty)
        XCTAssertNotNil(request.imageAssetName)
        XCTAssertNil(WorkoutReminderAppDelegate.workoutTarget(from: [:]))
        XCTAssertNotEqual(WorkoutAcknowledgmentRequest.identifierPrefix,
                          WorkoutReminderScheduleBuilder.identifierPrefix)
        XCTAssertEqual(scheduler.acknowledgmentHistory.count, 1)
    }

    func testAcknowledgmentsAreSkippedForPlainDisabledDeniedAndLaterSameDayWorkout() async throws {
        let scenarioCatalog = try NotificationScenarioCatalog.bundled()
        let first = workout(endedAt: date(2026, 10, 17, hour: 12))
        let second = workout(endedAt: date(2026, 10, 17, hour: 17))

        let plainPreferences = InMemoryPreferences()
        plainPreferences.workoutReminderSettings = settings(style: .plain)
        let plainScheduler = MemoryWorkoutReminderScheduler()
        let plainCoordinator = makeCoordinator(
            preferences: plainPreferences,
            workoutHistory: ReminderHistoryRepository(records: [first]),
            scheduler: plainScheduler,
            scenarioCatalog: scenarioCatalog
        )
        await assertNoAcknowledgmentAfterSave(plainCoordinator, scheduler: plainScheduler, record: first)

        let disabledPreferences = InMemoryPreferences()
        disabledPreferences.workoutReminderSettings = settings(enabled: false, style: .character)
        let disabledScheduler = MemoryWorkoutReminderScheduler()
        let disabledCoordinator = makeCoordinator(
            preferences: disabledPreferences,
            workoutHistory: ReminderHistoryRepository(records: [first]),
            scheduler: disabledScheduler,
            scenarioCatalog: scenarioCatalog
        )
        await assertNoAcknowledgmentAfterSave(disabledCoordinator, scheduler: disabledScheduler, record: first)

        let deniedPreferences = InMemoryPreferences()
        deniedPreferences.workoutReminderSettings = settings(style: .character)
        let deniedScheduler = MemoryWorkoutReminderScheduler(status: .denied)
        let deniedCoordinator = makeCoordinator(
            preferences: deniedPreferences,
            workoutHistory: ReminderHistoryRepository(records: [first]),
            scheduler: deniedScheduler,
            scenarioCatalog: scenarioCatalog
        )
        await assertNoAcknowledgmentAfterSave(deniedCoordinator, scheduler: deniedScheduler, record: first)

        let sameDayPreferences = InMemoryPreferences()
        sameDayPreferences.workoutReminderSettings = settings(style: .character)
        let sameDayScheduler = MemoryWorkoutReminderScheduler()
        let sameDayCoordinator = makeCoordinator(
            preferences: sameDayPreferences,
            workoutHistory: ReminderHistoryRepository(records: [first, second]),
            scheduler: sameDayScheduler,
            scenarioCatalog: scenarioCatalog
        )
        await assertNoAcknowledgmentAfterSave(sameDayCoordinator, scheduler: sameDayScheduler, record: second)
    }

    func testSecondSaveReplacesAcknowledgmentAndReconcileKeepsIt() async throws {
        let scenarioCatalog = try NotificationScenarioCatalog.bundled()
        let preferences = InMemoryPreferences()
        preferences.workoutReminderSettings = settings(style: .character)
        let first = workout(endedAt: date(2026, 10, 17, hour: 17))
        let second = workout(endedAt: date(2026, 10, 18, hour: 17))
        let history = ReminderHistoryRepository(records: [first])
        let scheduler = MemoryWorkoutReminderScheduler()
        var now = first.endedAt
        let coordinator = makeCoordinator(
            preferences: preferences,
            workoutHistory: history,
            scheduler: scheduler,
            scenarioCatalog: scenarioCatalog,
            now: { now }
        )

        let firstAcknowledgment = expectation(description: "first acknowledgment")
        scheduler.onScheduleAcknowledgment = { firstAcknowledgment.fulfill() }
        coordinator.workoutSaved(first)
        await fulfillment(of: [firstAcknowledgment], timeout: 2)

        history.records.append(second)
        now = second.endedAt
        let secondAcknowledgment = expectation(description: "replacement acknowledgment")
        scheduler.onScheduleAcknowledgment = { secondAcknowledgment.fulfill() }
        coordinator.workoutSaved(second)
        await fulfillment(of: [secondAcknowledgment], timeout: 2)
        await coordinator.reconcileNow()

        XCTAssertEqual(scheduler.acknowledgments.count, 1)
        XCTAssertEqual(scheduler.acknowledgments.first?.identifier,
                       WorkoutAcknowledgmentRequest.identifierPrefix + second.id.uuidString)
        XCTAssertEqual(scheduler.acknowledgmentHistory.count, 2)
    }

    func testSavingReplansToRemoveTheCompletedDaysRemainingSlots() async throws {
        let scenarioCatalog = try NotificationScenarioCatalog.bundled()
        let preferences = InMemoryPreferences()
        preferences.workoutReminderSettings = settings(style: .character)
        let history = ReminderHistoryRepository()
        let scheduler = MemoryWorkoutReminderScheduler()
        let now = date(2026, 10, 17, hour: 17)
        let coordinator = makeCoordinator(
            preferences: preferences,
            workoutHistory: history,
            scheduler: scheduler,
            scenarioCatalog: scenarioCatalog,
            now: { now }
        )
        await coordinator.reconcileNow()
        XCTAssertTrue(scheduler.requests.contains { request in
            guard let fireDate = calendar.date(from: request.dateComponents) else { return false }
            return calendar.isDate(fireDate, inSameDayAs: now)
        })

        let record = workout(endedAt: now)
        history.records.append(record)
        let acknowledgment = expectation(description: "save acknowledgment")
        scheduler.onScheduleAcknowledgment = { acknowledgment.fulfill() }
        coordinator.workoutSaved(record)
        await fulfillment(of: [acknowledgment], timeout: 2)

        XCTAssertFalse(scheduler.requests.contains {
            guard let fireDate = calendar.date(from: $0.dateComponents) else { return false }
            return calendar.isDate(fireDate, inSameDayAs: now)
        })
    }

    func testQuickConsecutiveWorkoutSavesStaySerialized() async throws {
        let scenarioCatalog = try NotificationScenarioCatalog.bundled()
        let preferences = InMemoryPreferences()
        preferences.workoutReminderSettings = settings(style: .character)
        let first = workout(endedAt: date(2026, 10, 17, hour: 17))
        let second = workout(endedAt: date(2026, 10, 18, hour: 17))
        let history = ReminderHistoryRepository(records: [first, second])
        let scheduler = MemoryWorkoutReminderScheduler()
        let coordinator = makeCoordinator(
            preferences: preferences,
            workoutHistory: history,
            scheduler: scheduler,
            scenarioCatalog: scenarioCatalog,
            now: { self.date(2026, 10, 18, hour: 17) }
        )
        let acknowledgments = expectation(description: "two saved-workout acknowledgments")
        acknowledgments.expectedFulfillmentCount = 2
        scheduler.onScheduleAcknowledgment = { acknowledgments.fulfill() }

        coordinator.workoutSaved(first)
        coordinator.workoutSaved(second)
        await fulfillment(of: [acknowledgments], timeout: 2)

        XCTAssertEqual(scheduler.replacementHistory.count, 2)
        XCTAssertEqual(scheduler.acknowledgmentHistory.count, 2)
        XCTAssertEqual(scheduler.acknowledgments.count, 1)
        XCTAssertEqual(scheduler.acknowledgments.first?.identifier,
                       WorkoutAcknowledgmentRequest.identifierPrefix + second.id.uuidString)
    }

    func testAdaptiveTapAndOpenActionShowTheTrainHeroWithoutStartingASession() {
        for action in [UNNotificationDefaultActionIdentifier, NotificationAction.openTodaySession] {
            let harness = NotificationResponseHarness()

            harness.deliver(category: NotificationCategory.adaptive, action: action)

            XCTAssertEqual(harness.router.selectedTab, .train, action)
            XCTAssertEqual(harness.router.path(for: .train), [], action)
            XCTAssertNil(harness.router.presentedFullScreenRoute, action)
            XCTAssertEqual(harness.todaySession.startCount, 0, action)
            XCTAssertGreaterThan(harness.todaySession.statusCount, harness.statusCountBeforeDelivery, action)
            XCTAssertEqual(harness.traces.state.engagement.map(\.kind), [.tapped], action)
        }
    }

    func testAdaptiveDismissalRecordsEngagementWithoutRoutingOrStarting() {
        let harness = NotificationResponseHarness()

        harness.deliver(category: NotificationCategory.adaptive, action: UNNotificationDismissActionIdentifier,
                        extra: WorkoutReminderTarget.exercise(.airSquat).payload)

        harness.assertDidNotRoute()
        XCTAssertEqual(harness.traces.state.engagement.map(\.kind), [.dismissed])
    }

    func testQueuedAdaptivePersonaTapOpensTheTrainHeroAndIgnoresItsStoredTarget() {
        let harness = NotificationResponseHarness()

        harness.deliver(category: NotificationCategory.persona, action: UNNotificationDefaultActionIdentifier,
                        extra: WorkoutReminderTarget.exercise(.airSquat).payload)

        XCTAssertEqual(harness.router.selectedTab, .train)
        XCTAssertEqual(harness.router.path(for: .train), [])
        XCTAssertNil(harness.router.presentedFullScreenRoute)
        XCTAssertEqual(harness.todaySession.startCount, 0)
        XCTAssertEqual(harness.traces.state.engagement.map(\.kind), [.tapped])
    }

    func testAdaptiveTapIgnoresAStoredWorkoutTarget() {
        let harness = NotificationResponseHarness()

        harness.deliver(category: NotificationCategory.adaptive, action: UNNotificationDefaultActionIdentifier,
                        extra: WorkoutReminderTarget.exercise(.airSquat).payload)

        XCTAssertNil(harness.router.presentedFullScreenRoute)
        XCTAssertEqual(harness.router.path(for: .train), [])
    }

    func testUnknownAdaptiveActionNeitherRoutesNorRecordsEngagement() {
        let harness = NotificationResponseHarness()

        harness.deliver(category: NotificationCategory.adaptive, action: "unknown",
                        extra: WorkoutReminderTarget.exercise(.airSquat).payload)

        harness.assertDidNotRoute()
        XCTAssertTrue(harness.traces.state.engagement.isEmpty)
    }

    func testAnIgnoredAdaptiveTapDoesNotReadTheTrainHero() {
        let harness = NotificationResponseHarness()
        let workout = AppRoute.workout(exerciseID: .airSquat, routineID: nil)
        harness.router.present(workout)

        harness.deliver(category: NotificationCategory.adaptive, action: UNNotificationDefaultActionIdentifier)

        XCTAssertEqual(harness.router.presentedFullScreenRoute, workout)
        XCTAssertEqual(harness.router.selectedTab, .progress)
        XCTAssertEqual(harness.todaySession.statusCount, harness.statusCountBeforeDelivery)
    }

    func testReminderTapStillRoutesToItsStoredWorkoutTarget() {
        let harness = NotificationResponseHarness()

        harness.deliver(category: NotificationCategory.nudge, action: UNNotificationDefaultActionIdentifier,
                        extra: WorkoutReminderTarget.exercise(.airSquat).payload)

        XCTAssertEqual(harness.router.presentedFullScreenRoute, .workout(exerciseID: .airSquat, routineID: nil))
        XCTAssertTrue(harness.traces.state.engagement.isEmpty)
    }

    private func assertNoAcknowledgmentAfterSave(
        _ coordinator: WorkoutReminderCoordinator,
        scheduler: MemoryWorkoutReminderScheduler,
        record: WorkoutRecord,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async {
        let completed = expectation(description: "save and following reconcile complete")
        completed.expectedFulfillmentCount = 2
        scheduler.onReplaceRequests = { completed.fulfill() }

        coordinator.workoutSaved(record)
        coordinator.reconcile()
        await fulfillment(of: [completed], timeout: 2)

        XCTAssertTrue(scheduler.acknowledgments.isEmpty, file: file, line: line)
    }

    private func makeCoordinator(
        preferences: InMemoryPreferences,
        routines: ReminderRoutineRepository? = nil,
        workoutHistory: ReminderHistoryRepository? = nil,
        exerciseCatalog: any ExerciseCatalogProviding = LiveExerciseCatalog(),
        scheduler: MemoryWorkoutReminderScheduler? = nil,
        scenarioCatalog: NotificationScenarioCatalog? = try? NotificationScenarioCatalog.bundled(),
        eventLog: (any NotificationEventRecording)? = nil,
        now: @escaping () -> Date = { Date(timeIntervalSince1970: 0) },
        storyVoice: FakeStoryVoice? = FakeStoryVoice.thisWeek()
    ) -> WorkoutReminderCoordinator {
        WorkoutReminderCoordinator(
            preferences: preferences,
            routines: routines ?? ReminderRoutineRepository([]),
            workoutHistory: workoutHistory ?? ReminderHistoryRepository(),
            exerciseCatalog: exerciseCatalog,
            router: AppRouter(),
            scheduler: scheduler ?? MemoryWorkoutReminderScheduler(),
            scenarioCatalog: scenarioCatalog,
            eventLog: eventLog ?? NoNotificationEventLog(),
            now: now,
            calendar: calendar,
            storyVoice: storyVoice
        )
    }

    private func settings(
        enabled: Bool = true,
        style: WorkoutReminderStyle,
        recurrence: WorkoutReminderRecurrence = .daily,
        hour: Int = 18,
        minute: Int = 0,
        weekdays: Set<Int> = [2, 4, 6]
    ) -> WorkoutReminderSettings {
        WorkoutReminderSettings(
            enabled: enabled,
            style: style,
            recurrence: recurrence,
            hour: hour,
            minute: minute,
            everyOtherDayStartDate: date(2026, 10, 17),
            weekdays: weekdays
        )
    }

    private func exerciseSuggestion() -> String {
        let exercise = exerciseCatalog.exercise(.shoulderPress)!
        return "\(exercise.presentation.shortName) · \(exercise.sets) × \(exercise.targetLabel)"
            + exercise.perSideTargetSuffix
    }

    private func legacyExerciseCopy() -> String {
        let exercise = exerciseCatalog.exercise(.shoulderPress)!
        let target = "\(exercise.sets) × \(exercise.targetLabel)\(exercise.perSideTargetSuffix)"
        return "How about \(exercise.presentation.shortName)? · \(target)"
    }

    private func firstEverBody(
        for date: Date,
        catalog: NotificationScenarioCatalog
    ) throws -> String {
        let scenario = try XCTUnwrap(catalog.scenario(id: "first-ever-notification"))
        let dayNumber = NotificationCopyPicker.dayNumber(for: date, calendar: calendar)
        let variant = NotificationCopyPicker.variant(
            scenarioID: scenario.id,
            dayNumber: dayNumber,
            slotIndex: 0
        )
        let content = try XCTUnwrap(NotificationContentBuilder.make(
            scenario: scenario,
            variant: variant,
            values: [.suggestion: exerciseSuggestion()]
        ))
        return content.body
    }

    private func workout(endedAt: Date) -> WorkoutRecord {
        WorkoutRecord(
            startedAt: endedAt.addingTimeInterval(-600),
            endedAt: endedAt,
            planName: nil,
            entries: [WorkoutRecordEntry(
                exerciseID: .shoulderPress,
                name: "Shoulder Press",
                outcome: .completed,
                sets: [RecordedSet(reps: 8)]
            )]
        )
    }

    private func routine(_ name: String, exercises ids: [ExerciseID]) -> SavedExerciseSetRecord {
        let set = SavedExerciseSet(name: name, items: ids.map { id in
            let exercise = exerciseCatalog.exercise(id)!
            return SavedExerciseSetItem(
                exerciseID: id,
                setCount: 2,
                targetRepMinimum: exercise.targetReps.lowerBound,
                targetRepMaximum: exercise.targetReps.upperBound
            )
        })
        let date = self.date(2026, 1, 1)
        return SavedExerciseSetRecord(set: set, createdAt: date, updatedAt: date)
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 0, minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }
}

/// Wires a private notification bridge the way `AppEnvironment` wires the shared one, with a Train stack that a
/// route to Today's Session must clear.
@MainActor
private final class NotificationResponseHarness {
    let router = AppRouter(selectedTab: .progress)
    let traces = MemoryPersonaTraceStore()
    let todaySession = CountingTodaySession()
    let statusCountBeforeDelivery: Int
    private let bridge = WorkoutReminderNotificationBridge()
    private let coordinator: WorkoutReminderCoordinator
    private let trainHome: TrainHomeViewModel

    init() {
        let coordinator = WorkoutReminderCoordinator(
            preferences: InMemoryPreferences(), routines: nil, workoutHistory: nil,
            exerciseCatalog: LiveExerciseCatalog(), router: router, scheduler: MemoryWorkoutReminderScheduler(),
            scenarioCatalog: nil, personaTraces: traces
        )
        let trainHome = TrainHomeViewModel(
            routines: nil, workoutHistory: nil, exerciseCatalog: LiveExerciseCatalog(),
            preferences: InMemoryPreferences(), router: router, todaySession: todaySession
        )
        self.coordinator = coordinator
        self.trainHome = trainHome
        statusCountBeforeDelivery = todaySession.statusCount
        router.setPath([.library], for: .train)
        bridge.install { coordinator.handleTap($0) }
        bridge.installEngagement { coordinator.recordPersonaEngagement($0) }
        bridge.installTodaySession {
            AppEnvironment.openTodaySessionHero(coordinator: coordinator, trainHome: trainHome)
        }
    }

    func deliver(category: String, action: String, extra: [String: String] = [:]) {
        var userInfo: [AnyHashable: Any] = [
            PersonaNotificationRequest.UserInfoKey.traceID: UUID().uuidString,
            PersonaNotificationRequest.UserInfoKey.observationKey: "adaptive.graduation",
        ]
        for (name, value) in extra { userInfo[name] = value }
        WorkoutReminderAppDelegate.deliver(
            categoryIdentifier: category, actionIdentifier: action, userInfo: userInfo,
            date: Date(timeIntervalSince1970: 0), to: bridge
        )
    }

    func assertDidNotRoute(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(router.selectedTab, .progress, file: file, line: line)
        XCTAssertEqual(router.path(for: .train), [.library], file: file, line: line)
        XCTAssertNil(router.presentedFullScreenRoute, file: file, line: line)
        XCTAssertEqual(todaySession.startCount, 0, file: file, line: line)
        XCTAssertEqual(todaySession.statusCount, statusCountBeforeDelivery, file: file, line: line)
    }
}

@MainActor
private final class CountingTodaySession: TodaySessionHeroProviding {
    private(set) var statusCount = 0
    private(set) var startCount = 0
    var lastStartProblem: String? { nil }

    func status(asOf now: Date) -> TodaySessionStatus {
        statusCount += 1
        return .nothingOffered
    }

    func displayName(of variant: VariantID) -> String { variant.rawValue }

    func start(asOf now: Date) -> TodaySessionLaunch? {
        startCount += 1
        return nil
    }
}

@MainActor
private final class ReminderRoutineRepository: RoutineRepository {
    private let savedRoutines: [SavedExerciseSetRecord]

    init(_ savedRoutines: [SavedExerciseSetRecord]) {
        self.savedRoutines = savedRoutines
    }

    func list() throws -> [SavedExerciseSet] { savedRoutines.map(\.set) }
    func listWithUpdateDates() throws -> [SavedExerciseSetRecord] { savedRoutines }
    func save(_ set: SavedExerciseSet) throws {}
    func duplicate(_ set: SavedExerciseSet) throws -> SavedExerciseSet { set.duplicated() }
    func delete(id: UUID) throws {}
}

@MainActor
private final class ReminderHistoryRepository: WorkoutHistoryRepository {
    var records: [WorkoutRecord]

    init(records: [WorkoutRecord] = []) {
        self.records = records
    }

    func list() throws -> [WorkoutRecord] { records }

    func save(_ record: WorkoutRecord) throws {
        if !records.contains(where: { $0.id == record.id }) {
            records.append(record)
        }
    }

    func updateWeights(for record: WorkoutRecord) throws {}
    func delete(id: UUID) throws {}
}

private struct ReminderExerciseCatalog: ExerciseCatalogProviding {
    let exercises: [ExerciseDefinition]
    var all: [ExerciseDefinition] { exercises }
    func exercise(_ id: ExerciseID) -> ExerciseDefinition? { exercises.first { $0.id == id } }
}
