import StoryProgress
import XCTest
@testable import PostureAnalysisApp

final class PersonaDebugScreenTests: XCTestCase {
    @MainActor
    func testEmptyPersonaDebugScreenRenders() throws {
        let viewModel = PersonaDebugViewModel(
            catalog: nil,
            loadError: "No persona content.",
            provider: nil,
            scheduler: FakePreviewScheduler(),
            preferences: InMemoryPreferences(),
            now: { FixedClock.date },
            calendar: FixedClock.calendar
        )

        _ = try SnapshotHost.render(
            PersonaDebugScreen(viewModel: viewModel),
            frameId: "persona-debug-empty",
            testCase: self
        )
    }

    @MainActor
    func testPopulatedPersonaDebugScreenRenders() throws {
        let decisionID = UUID()
        let sent = makeTrace(
            decisionID: decisionID,
            date: FixedClock.date,
            outcome: .sent(fireDate: FixedClock.date, identifier: "persona-sent")
        )
        let suppressed = makeTrace(
            decisionID: decisionID,
            date: FixedClock.date.addingTimeInterval(-60),
            outcome: .suppressed(.lowerPriorityThanSelected)
        )
        let viewModel = PersonaDebugViewModel(
            catalog: PersonaFixtures.catalog(),
            loadError: nil,
            provider: FakePersonaDebugProvider(
                status: PersonaStatus(
                    extraPersonableEnabled: true,
                    isActive: true,
                    familiarity: .established,
                    trajectory: .improving,
                    cooling: .mild,
                    standaloneCountToday: 1,
                    dailyCap: 2,
                    pendingCount: 1,
                    quietHoursSummary: "22:00–08:00",
                    isQuietNow: false,
                    personaResetDate: FixedClock.date.addingTimeInterval(-86_400)
                ),
                state: PersonaTraceState(sent: [sent], suppressed: [suppressed])
            ),
            scheduler: FakePreviewScheduler(),
            preferences: InMemoryPreferences(),
            now: { FixedClock.date },
            calendar: FixedClock.calendar
        )

        _ = try SnapshotHost.render(
            PersonaDebugScreen(viewModel: viewModel),
            frameId: "persona-debug-populated",
            testCase: self
        )
    }

    @MainActor
    func testAdaptivePreviewRenders() throws {
        let catalog = try PersonaContentCatalog.bundled(bundle: Bundle(for: AppEnvironment.self))
        let viewModel = PersonaDebugViewModel(
            catalog: catalog,
            loadError: nil,
            provider: makeDebugCoordinator(catalog: catalog),
            scheduler: FakePreviewScheduler(),
            preferences: InMemoryPreferences(),
            now: { FixedClock.date },
            calendar: FixedClock.calendar
        )
        viewModel.selectContentKey(try XCTUnwrap(viewModel.contentKeys.first { $0.hasPrefix("adaptive.") }))

        _ = try SnapshotHost.render(
            PersonaDebugScreen(viewModel: viewModel),
            frameId: "persona-debug-adaptive",
            testCase: self
        )
        XCTAssertEqual(viewModel.previewActionTitles, ["Open Today's Session"])
    }

    @MainActor
    func testNeutralStage() throws {
        let viewModel = try makeStageViewModel(.neutral)

        XCTAssertEqual(viewModel.previewStage, .neutral)
        XCTAssertEqual(viewModel.memoryLabel, "Nothing")
        XCTAssertNil(viewModel.nextStageChange)
        XCTAssertEqual(viewModel.nextStageChangeLabel, "After a story scene")
        let preview = try XCTUnwrap(viewModel.preview)
        XCTAssertEqual(preview.tag, NotificationMemoryTag.none)
        XCTAssertEqual(preview.content.body, "A streak is building.")
        XCTAssertFalse(preview.hasArt)
        _ = try SnapshotHost.render(
            PersonaDebugScreen(viewModel: viewModel), frameId: "persona-debug-neutral", testCase: self
        )
    }

    @MainActor
    func testStrangerStage() throws {
        let viewModel = try makeStageViewModel(.stranger)

        XCTAssertEqual(viewModel.previewStage, .stranger)
        XCTAssertEqual(viewModel.memoryLabel, "\(dayKey(0)) to \(dayKey(2))")
        XCTAssertEqual(viewModel.nextStageChange, PersonaStageChange(date: day(3), stage: .forgotten))
        let seen = try XCTUnwrap(viewModel.preview)
        XCTAssertEqual(seen.tag, .week)
        XCTAssertEqual(seen.content.body, "We’re getting a streak going.")
        XCTAssertTrue(seen.hasArt)

        viewModel.stepDaysBack(by: 1)
        XCTAssertEqual(viewModel.preview?.tag, .reported)
        XCTAssertEqual(viewModel.preview?.content.body, "Your log says a streak is going. Nice!")
        _ = try SnapshotHost.render(
            PersonaDebugScreen(viewModel: viewModel), frameId: "persona-debug-stranger", testCase: self
        )
    }

    @MainActor
    func testForgottenStage() throws {
        let viewModel = try makeStageViewModel(.forgotten)

        XCTAssertEqual(viewModel.previewStage, .forgotten)
        XCTAssertEqual(viewModel.memoryLabel, "Nothing")
        XCTAssertNil(viewModel.nextStageChange)
        let preview = try XCTUnwrap(viewModel.preview)
        XCTAssertEqual(preview.tag, .reported)
        XCTAssertEqual(preview.content.body, "Our texts say a streak is going…? Want to add one?")
        XCTAssertTrue(preview.hasArt)
        _ = try SnapshotHost.render(
            PersonaDebugScreen(viewModel: viewModel), frameId: "persona-debug-forgotten", testCase: self
        )
    }

    @MainActor
    func testThisWeekStage() throws {
        let viewModel = try makeStageViewModel(.thisWeek)

        XCTAssertEqual(viewModel.previewStage, .thisWeek)
        XCTAssertEqual(viewModel.memoryLabel, "\(dayKey(0)) to \(dayKey(2))")
        XCTAssertEqual(viewModel.nextStageChange?.stage, .forgotten)
        XCTAssertEqual(viewModel.preview?.tag, .week)
        viewModel.stepDaysBack(by: 1)
        XCTAssertEqual(viewModel.preview?.tag, .reported)
        XCTAssertEqual(viewModel.preview?.content.body, "Our texts say a streak’s going. I like that.")
        _ = try SnapshotHost.render(
            PersonaDebugScreen(viewModel: viewModel), frameId: "persona-debug-this-week", testCase: self
        )
    }

    @MainActor
    func testTheStagePickerChangesNoRealState() throws {
        let preferences = InMemoryPreferences()
        let scheduler = MemoryWorkoutReminderScheduler()
        let traces = MemoryPersonaTraceStore()
        let voice = storyVoice(.thisWeek)
        let viewModel = try makeStageViewModel(
            .thisWeek, preferences: preferences, scheduler: scheduler, traces: traces, voice: voice
        )
        let real = viewModel.voice

        for stage in StoryVoiceStage.allCases {
            viewModel.previewStage = stage
            _ = viewModel.preview
        }
        viewModel.previewStage = .forgotten
        viewModel.stepDaysBack(by: 3)
        viewModel.refresh()

        XCTAssertEqual(viewModel.previewStage, .forgotten, "the pick outlives a refresh")
        XCTAssertEqual(viewModel.voice, real)
        XCTAssertEqual(voice.voiceSnapshot(on: FixedClock.date), real)
        XCTAssertEqual(traces.state, .empty)
        XCTAssertTrue(scheduler.requests.isEmpty)
        XCTAssertTrue(scheduler.replacementHistory.isEmpty)
        XCTAssertTrue(scheduler.personaReplacementHistory.isEmpty)
        XCTAssertTrue(scheduler.immediatePersonaRequests.isEmpty)
        XCTAssertNil(preferences.characterNotificationIntroDate)
        XCTAssertNil(preferences.personaResetDate)
    }

    @MainActor
    func testSendFiresThePickedStagesVersion() async throws {
        let previews = FakePreviewScheduler()
        let viewModel = try makeStageViewModel(.thisWeek, previews: previews)

        viewModel.previewStage = .neutral
        await viewModel.send()
        viewModel.previewStage = .forgotten
        await viewModel.send()

        XCTAssertEqual(previews.scheduled.map(\.content.body), [
            "A streak is building.", "Our texts say a streak is going…? Want to add one?"
        ])
        XCTAssertNil(previews.scheduled.first?.content.artAssetName)
        XCTAssertNotNil(previews.scheduled.last?.content.artAssetName)
    }

    private func day(_ offset: Int) -> Date {
        FixedClock.calendar.date(byAdding: .day, value: offset, to: FixedClock.date)!
    }

    private func dayKey(_ offset: Int) -> String {
        StoryProgress.dayKey(for: day(offset), calendar: FixedClock.calendar)
    }

    /// A story in `stage` today whose week ends in two days; a remembering stage saw the player today.
    @MainActor
    private func storyVoice(_ stage: StoryVoiceStage) -> FakeStoryVoice {
        let remembers = stage == .stranger || stage == .thisWeek
        let current = FakeStoryVoice.snapshot(stage, from: remembers ? dayKey(0) : nil, to: dayKey(2))
        let expiry = dayKey(3)
        return FakeStoryVoice { date in
            guard remembers, StoryProgress.dayKey(for: date, calendar: FixedClock.calendar) >= expiry else {
                return current
            }
            return FakeStoryVoice.snapshot(.forgotten, from: nil, to: nil)
        }
    }

    /// The page as it loads in `stage`, showing the early-streak reminder.
    @MainActor
    private func makeStageViewModel(
        _ stage: StoryVoiceStage,
        preferences: InMemoryPreferences = InMemoryPreferences(),
        scheduler: MemoryWorkoutReminderScheduler? = nil,
        traces: MemoryPersonaTraceStore? = nil,
        voice: FakeStoryVoice? = nil,
        previews: FakePreviewScheduler? = nil
    ) throws -> PersonaDebugViewModel {
        let catalog = try PersonaContentCatalog.bundled(bundle: Bundle(for: AppEnvironment.self))
        let viewModel = PersonaDebugViewModel(
            catalog: catalog,
            loadError: nil,
            provider: makeDebugCoordinator(
                catalog: catalog, preferences: preferences, scheduler: scheduler, traces: traces,
                storyVoice: voice ?? storyVoice(stage)
            ),
            scheduler: previews ?? FakePreviewScheduler(),
            preferences: preferences,
            now: { FixedClock.date },
            calendar: FixedClock.calendar
        )
        viewModel.refresh()
        viewModel.source = .scenario
        viewModel.selectScenario("early-streak-forming")
        return viewModel
    }

    private func makeTrace(
        decisionID: UUID,
        date: Date,
        outcome: PersonaDecisionTrace.Outcome
    ) -> PersonaDecisionTrace {
        let observation = PersonaFixtures.observation(
            .achievement,
            "pr.weight",
            salience: .high,
            strength: 4,
            contentKey: "achievement.pr.weight"
        )
        return PersonaDecisionTrace(
            id: UUID(),
            decisionID: decisionID,
            decidedAt: date,
            observation: observation,
            salience: .high,
            delivery: .active,
            tone: .proud,
            familiarity: .established,
            trajectory: .improving,
            templateID: "achievement.pr.weight#t0b0",
            title: "New record",
            body: "20 lb. New high.",
            standaloneCountToday: 0,
            quietDeferred: false,
            cooling: .mild,
            recentSimilarCount: 1,
            whyThisWon: "High salience beat the other candidate.",
            outcome: outcome
        )
    }

    @MainActor
    private final class FakePersonaDebugProvider: PersonaDebugProviding {
        let status: PersonaStatus
        let state: PersonaTraceState

        init(status: PersonaStatus, state: PersonaTraceState) {
            self.status = status
            self.state = state
        }

        func personaStatus() -> PersonaStatus { status }
        func personaTraceState() -> PersonaTraceState { state }
        func runPersonaDetectorsNow() async {}
        func resetPersona() async {}
    }
}
