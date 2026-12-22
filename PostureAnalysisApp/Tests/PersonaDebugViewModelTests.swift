import XCTest
@testable import PostureAnalysisApp

/// The app's real debug provider over fakes, so previews are composed as they are on a device.
@MainActor
func makeDebugCoordinator(
    catalog: PersonaContentCatalog = PersonaFixtures.catalog(),
    preferences: any AppPreferencesStoring = InMemoryPreferences(),
    scheduler: MemoryWorkoutReminderScheduler? = nil,
    traces: MemoryPersonaTraceStore? = nil,
    storyVoice: FakeStoryVoice? = nil
) -> WorkoutReminderCoordinator {
    WorkoutReminderCoordinator(
        preferences: preferences,
        routines: nil,
        workoutHistory: nil,
        exerciseCatalog: LiveExerciseCatalog(),
        router: AppRouter(),
        scheduler: scheduler ?? MemoryWorkoutReminderScheduler(),
        now: { FixedClock.date },
        calendar: FixedClock.calendar,
        personaCatalog: catalog,
        personaTraces: traces ?? MemoryPersonaTraceStore(),
        storyVoice: storyVoice
    )
}

final class PersonaDebugViewModelTests: XCTestCase {
    func testAvailabilityNamesTheExactReason() {
        func label(
            extra: Bool = true, active: Bool = true, reminders: Bool = true, style: WorkoutReminderStyle = .character,
            authorization: WorkoutReminderAuthorizationStatus? = .authorized, loadFailed: Bool = false
        ) -> String {
            var status = PersonaStatus.inactive.with(extraPersonableEnabled: extra, isActive: active)
            status.remindersEnabled = reminders
            status.style = style
            status.authorization = authorization
            return status.availabilityLabel(contentLoadFailed: loadFailed)
        }
        XCTAssertEqual(label(), "Active")
        XCTAssertEqual(label(extra: false, active: false), "Inactive")
        XCTAssertEqual(label(active: false, reminders: false), "Reminders are off")
        XCTAssertEqual(label(active: false, style: .plain), "Style is Plain")
        XCTAssertEqual(label(reminders: false, style: .plain), "Reminders are off", "reminders come first")
        XCTAssertEqual(label(authorization: .denied), "Notifications not allowed in iOS Settings")
        XCTAssertEqual(label(authorization: .notDetermined), "Notification permission not requested yet")
        XCTAssertEqual(label(authorization: nil), "Active", "an unknown permission is not blamed")
        XCTAssertEqual(label(active: false), "Inactive")
        XCTAssertEqual(label(loadFailed: true), "Content unavailable")
    }

    @MainActor
    func testRefreshSortsAndLimitsSentAndSuppressedTraces() {
        let sent = (0..<12).map { offset in
            makeTrace(
                decisionID: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
                date: FixedClock.date.addingTimeInterval(TimeInterval(offset * 60)),
                outcome: .sent(
                    fireDate: FixedClock.date.addingTimeInterval(TimeInterval(offset * 60)),
                    identifier: "sent-\(offset)"
                )
            )
        }
        let suppressed = (0..<24).map { offset in
            makeTrace(
                date: FixedClock.date.addingTimeInterval(TimeInterval(offset * 60)),
                outcome: .suppressed(.lowSalience)
            )
        }
        let provider = FakePersonaDebugProvider(state: PersonaTraceState(sent: sent, suppressed: suppressed))
        let viewModel = makeViewModel(provider: provider)
        XCTAssertTrue(viewModel.sent.isEmpty, "nothing loads until the page appears")
        viewModel.refresh()

        XCTAssertEqual(viewModel.sent.count, 10)
        XCTAssertEqual(viewModel.sent.first?.identifier, "sent-11")
        XCTAssertEqual(viewModel.sent.last?.identifier, "sent-2")
        XCTAssertEqual(viewModel.suppressed.count, 20)
        XCTAssertEqual(viewModel.suppressed.first?.decidedAt, suppressed.last?.decidedAt)
        XCTAssertEqual(viewModel.status, provider.status)
    }

    @MainActor
    func testOtherCandidatesUseTheSharedDecisionIDAcrossBothLists() {
        let decisionID = UUID()
        let selected = makeTrace(decisionID: decisionID, outcome: .sent(fireDate: FixedClock.date, identifier: "sent"))
        let suppressed = makeTrace(decisionID: decisionID, outcome: .suppressed(.lowerPriorityThanSelected))
        let unrelated = makeTrace(outcome: .suppressed(.lowSalience))
        let provider = FakePersonaDebugProvider(state: PersonaTraceState(
            sent: [selected],
            suppressed: [unrelated, suppressed]
        ))
        let viewModel = makeViewModel(provider: provider)
        viewModel.refresh()

        XCTAssertEqual(viewModel.otherCandidates(for: selected).map(\.id), [suppressed.id])
    }

    @MainActor
    func testVariantSteppingWrapsAtBothEnds() {
        let viewModel = makeViewModel()
        let count = viewModel.variantCount

        XCTAssertGreaterThanOrEqual(count, 1)
        for _ in 0..<count {
            viewModel.stepVariant(by: 1)
        }
        XCTAssertEqual(viewModel.variantIndex, 0)

        viewModel.stepVariant(by: -1)

        XCTAssertEqual(viewModel.variantIndex, count - 1)
        if let preview = viewModel.preview {
            XCTAssertEqual(preview.content.scenarioID, viewModel.selectedContentKey)
        }
    }

    @MainActor
    func testSendRequestsAuthorizationAndSchedulesThePreviewAtSavedDelay() async {
        let preferences = InMemoryPreferences()
        preferences.notificationPreviewDelaySeconds = 7
        let scheduler = FakePreviewScheduler(status: .notDetermined)
        let viewModel = makeViewModel(preferences: preferences, scheduler: scheduler)

        XCTAssertNotNil(viewModel.preview)
        await viewModel.send()

        XCTAssertEqual(scheduler.authorizationRequestCount, 1)
        XCTAssertEqual(scheduler.scheduled.count, 1)
        XCTAssertEqual(scheduler.scheduled.first?.delay, 7)
        if let preview = viewModel.preview {
            XCTAssertEqual(scheduler.scheduled.first?.content, preview.content)
        }
        XCTAssertEqual(viewModel.sendState, .sent)
    }

    @MainActor
    func testAnAdaptiveEntryIsPreviewedAndSentWithTheAdaptiveCategoryAndButton() async throws {
        let scheduler = FakePreviewScheduler()
        let catalog = try PersonaContentCatalog.bundled(bundle: Bundle(for: AppEnvironment.self))
        let viewModel = PersonaDebugViewModel(
            catalog: catalog,
            loadError: nil,
            provider: makeDebugCoordinator(catalog: catalog),
            scheduler: scheduler,
            preferences: InMemoryPreferences(),
            now: { FixedClock.date },
            calendar: FixedClock.calendar
        )
        let key = try XCTUnwrap(viewModel.contentKeys.first { $0.hasPrefix("adaptive.") })
        let other = try XCTUnwrap(viewModel.contentKeys.first { !$0.hasPrefix("adaptive.") })

        viewModel.selectContentKey(key)

        let preview = try XCTUnwrap(viewModel.preview)
        XCTAssertEqual(viewModel.previewCategoryIdentifier, NotificationCategory.adaptive)
        XCTAssertEqual(viewModel.previewActionTitles, ["Open Today's Session"])

        await viewModel.send()

        XCTAssertEqual(scheduler.scheduled.map(\.content), [preview.content])
        let sent = UserNotificationPreviewScheduler.notificationContent(for: preview.content, traceID: UUID())
        XCTAssertEqual(sent.categoryIdentifier, NotificationCategory.adaptive)

        viewModel.selectContentKey(other)
        XCTAssertEqual(viewModel.previewCategoryIdentifier, NotificationCategory.persona)
        XCTAssertEqual(viewModel.previewActionTitles, [])
    }

    @MainActor
    func testRunDetectorsAndResetCallProviderThenRefresh() async {
        let provider = FakePersonaDebugProvider()
        let viewModel = makeViewModel(provider: provider)

        provider.status = makeStatus(enabled: true)
        await viewModel.runDetectorsNow()
        XCTAssertEqual(provider.runCount, 1)
        XCTAssertEqual(viewModel.status, provider.status)

        provider.state = PersonaTraceState(sent: [makeTrace()])
        await viewModel.resetPersona()
        XCTAssertEqual(provider.resetCount, 1)
        XCTAssertTrue(viewModel.sent.isEmpty)
        XCTAssertTrue(viewModel.suppressed.isEmpty)
    }

    @MainActor
    func testAStorySkipShowsItsOwnReasonAndASentTraceShowsNone() {
        var skipped = makeTrace(outcome: .suppressed(.noContent))
        XCTAssertEqual(PersonaDebugViewModel.skipDescription(skipped), "No matching copy")

        skipped.storySkip = .silentBeforeMeeting
        XCTAssertEqual(PersonaDebugViewModel.skipDescription(skipped), "Silent before you meet her")
        skipped.storySkip = .storyWorkout
        XCTAssertEqual(PersonaDebugViewModel.skipDescription(skipped), "Story workout: said in the scene")
        XCTAssertNil(PersonaDebugViewModel.skipDescription(makeTrace()))
    }

    @MainActor
    func testDaysBackStaysInRange() {
        let viewModel = makeViewModel()

        viewModel.stepDaysBack(by: -1)
        XCTAssertEqual(viewModel.daysBack, 0)
        viewModel.stepDaysBack(by: 500)
        XCTAssertEqual(viewModel.daysBack, PersonaDebugViewModel.daysBackRange.upperBound)
    }

    func testMeterHelpersMapCategoriesAndClampInputs() {
        XCTAssertEqual(PersonaDebugMeters.familiarityDots(.new), 1)
        XCTAssertEqual(PersonaDebugMeters.familiarityDots(.familiar), 2)
        XCTAssertEqual(PersonaDebugMeters.familiarityDots(.established), 3)
        XCTAssertEqual(PersonaDebugMeters.familiarityDots(.longTerm), 4)

        XCTAssertEqual(PersonaDebugMeters.trajectoryDots(.unknown), 0)
        XCTAssertEqual(PersonaDebugMeters.trajectoryDots(.declining), 1)
        XCTAssertEqual(PersonaDebugMeters.trajectoryDots(.stable), 2)
        XCTAssertEqual(PersonaDebugMeters.trajectoryDots(.improving), 3)

        XCTAssertEqual(PersonaDebugMeters.evidenceDots(strength: 0), 0)
        XCTAssertEqual(PersonaDebugMeters.evidenceDots(strength: 1), 0)
        XCTAssertEqual(PersonaDebugMeters.evidenceDots(strength: 2), 1)
        XCTAssertEqual(PersonaDebugMeters.evidenceDots(strength: 5), 4)
        XCTAssertEqual(PersonaDebugMeters.evidenceDots(strength: 6), 4)

        XCTAssertEqual(PersonaDebugMeters.repetitionRiskDots(recentSimilarCount: -1), 0)
        XCTAssertEqual(PersonaDebugMeters.repetitionRiskDots(recentSimilarCount: 0), 0)
        XCTAssertEqual(PersonaDebugMeters.repetitionRiskDots(recentSimilarCount: 4), 4)
        XCTAssertEqual(PersonaDebugMeters.repetitionRiskDots(recentSimilarCount: 5), 4)

        XCTAssertEqual(PersonaDebugMeters.coolingDots(.none), 0)
        XCTAssertEqual(PersonaDebugMeters.coolingDots(.mild), 2)
        XCTAssertEqual(PersonaDebugMeters.coolingDots(.strong), 4)
    }

    @MainActor
    private func makeViewModel(
        provider: (any PersonaDebugProviding)? = nil,
        preferences: any AppPreferencesStoring = InMemoryPreferences(),
        scheduler: FakePreviewScheduler? = nil
    ) -> PersonaDebugViewModel {
        PersonaDebugViewModel(
            catalog: PersonaFixtures.catalog(),
            loadError: nil,
            provider: provider ?? makeDebugCoordinator(),
            scheduler: scheduler ?? FakePreviewScheduler(),
            preferences: preferences,
            now: { FixedClock.date },
            calendar: FixedClock.calendar
        )
    }

    private func makeStatus(enabled: Bool) -> PersonaStatus {
        PersonaStatus(
            extraPersonableEnabled: enabled,
            isActive: enabled,
            familiarity: .established,
            trajectory: .improving,
            cooling: .mild,
            standaloneCountToday: 1,
            dailyCap: 2,
            pendingCount: 3,
            quietHoursSummary: "22:00–08:00",
            isQuietNow: false,
            personaResetDate: FixedClock.date
        )
    }

    private func makeTrace(
        decisionID: UUID = UUID(),
        date: Date = FixedClock.date,
        outcome: PersonaDecisionTrace.Outcome = .sent(fireDate: FixedClock.date, identifier: "trace")
    ) -> PersonaDecisionTrace {
        let observation = PersonaFixtures.observation(
            .achievement,
            "pr.weight",
            salience: .high,
            contentKey: "achievement.pr.weight"
        )
        return PersonaDecisionTrace(
            id: UUID(),
            decisionID: decisionID,
            decidedAt: date,
            observation: observation,
            salience: observation.salience,
            delivery: .active,
            tone: .proud,
            familiarity: .familiar,
            trajectory: .improving,
            templateID: "achievement.pr.weight#t0b0",
            title: "New record",
            body: "20 lb. New high.",
            standaloneCountToday: 0,
            quietDeferred: false,
            cooling: .none,
            recentSimilarCount: 0,
            whyThisWon: "High salience.",
            outcome: outcome
        )
    }

    @MainActor
    private final class FakePersonaDebugProvider: PersonaDebugProviding {
        var status: PersonaStatus = .inactive
        var state = PersonaTraceState.empty
        private(set) var runCount = 0
        private(set) var resetCount = 0

        init(state: PersonaTraceState = .empty) {
            self.state = state
        }

        func personaStatus() -> PersonaStatus { status }
        func personaTraceState() -> PersonaTraceState { state }

        func runPersonaDetectorsNow() async {
            runCount += 1
        }

        func resetPersona() async {
            resetCount += 1
            state = .empty
        }
    }
}
