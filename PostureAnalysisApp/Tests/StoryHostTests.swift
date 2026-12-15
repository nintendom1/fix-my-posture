import Narrative
import StoryProgress
import XCTest
@testable import PostureAnalysisApp

@MainActor
private final class RecordingAudio: AudioDirecting {
    var moods: [String?] = []
    func setArea(_ area: MusicArea) {}
    func setStoryMood(_ mood: String?) { moods.append(mood) }
    func play(_ cue: SynthCue) {}
    func playFanfare(_ fanfare: MusicFanfare) {}
    func preferencesChanged() {}
    var snapshot: AudioDirectorSnapshot {
        AudioDirectorSnapshot(currentTrack: nil, area: nil, level: 0, sessionCategory: "", silenceReasons: [],
                              isEngineRunning: false, isInWorkout: false, lastError: nil)
    }
}

/// The host picks the scene, saves its place, runs the stand-in workout and moves on, all against a fixed clock.
@MainActor
final class StoryHostTests: XCTestCase {
    private let clock = Date(timeIntervalSince1970: 1_800_000_000)
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    /// The fixture scene under the ids the selection rules use: `first-run` and `daily`.
    private func content() throws -> StoryContent {
        // Node ids are unique across a script, so the second copy of the scene gets its own (n01 becomes d01).
        func named(_ id: String, order: Int) -> Data {
            var json = StoryTestFixtures.sceneJSON
                .replacingOccurrences(of: "\"fixture\"", with: "\"\(id)\"")
                .replacingOccurrences(of: "\"order\": 0", with: "\"order\": \(order)")
            if order > 0 {
                json = json.replacingOccurrences(of: "\"n([0-9]{2}j?)\"", with: "\"d$1\"", options: .regularExpression)
            }
            return Data(json.utf8)
        }
        let story = #"{"order": ["first-run", "daily"], "grades": [{"letter": "S", "minimumScore": 7}], "placeholder": true}"#
        return try XCTUnwrap(StoryContent.make(
            sceneData: ["first-run.json": named("first-run", order: 0), "daily.json": named("daily", order: 1)],
            storyData: Data(story.utf8)
        ))
    }

    private func makeHost(state: StoryState = StoryState(), audio: (any AudioDirecting)? = nil) throws -> StoryHost {
        StoryHost(content: try content(), state: state, config: .placeholderDefault, audio: audio,
                  now: { [clock] in clock }, calendar: calendar)
    }

    private func playToTheWorkout(_ host: StoryHost) throws -> StoryPlayerModel {
        let model = try XCTUnwrap(host.model)
        model.revealsInstantly = true
        for _ in 0..<100 where model.phase != .awaitingWorkout {
            if case .waiting = model.phase { model.waitFinished() } else { model.advance() }
        }
        XCTAssertEqual(model.phase, .awaitingWorkout)
        return model
    }

    // MARK: Which scene plays

    func testAFreshStoryPlaysFirstRunAndSavesTheVisit() throws {
        let host = try makeHost()
        host.beginVisit()

        XCTAssertEqual(host.currentSceneID, "first-run")
        XCTAssertEqual(host.state.activeVisit?.sceneID, "first-run")
        XCTAssertEqual(host.state.activeVisit?.node, "n03")
        XCTAssertFalse(host.isVisitOver)
    }

    func testReachingTheWorkoutStartsWeekOneAndPausesTheScene() throws {
        let host = try makeHost()
        host.beginVisit()
        let model = try playToTheWorkout(host)

        XCTAssertTrue(host.state.introDone)
        XCTAssertNotNil(host.state.currentCycle)
        XCTAssertEqual(host.state.activeVisit?.node, "n13")
        XCTAssertEqual(model.phase, .awaitingWorkout)
    }

    func testACompleteWorkoutCreditsTheDayAndPlaysTheGoodReaction() throws {
        let host = try makeHost()
        host.beginVisit()
        let model = try playToTheWorkout(host)

        host.chooseWorkout(.complete)

        XCTAssertEqual(model.line?.text, "“Good one.”")
        XCTAssertEqual(host.state.activeVisit?.result, .complete)
        XCTAssertEqual(host.state.currentCycle?.score, 1)
        XCTAssertEqual(host.state.storyWorkoutCount, 1)
    }

    func testARoughWorkoutPlaysTheRoughReaction() throws {
        let host = try makeHost()
        host.beginVisit()
        let model = try playToTheWorkout(host)

        host.chooseWorkout(.rough)

        XCTAssertEqual(model.line?.text, "“Rough one.”")
        XCTAssertEqual(host.state.activeVisit?.result, .rough)
    }

    func testNotTodayPlaysTheRoughReactionAndGivesNoCredit() throws {
        let host = try makeHost()
        host.beginVisit()
        let model = try playToTheWorkout(host)

        host.chooseWorkout(.notToday)

        XCTAssertEqual(model.line?.text, "“Rough one.”")
        XCTAssertEqual(host.state.activeVisit?.result, .rough)
        XCTAssertEqual(host.state.currentCycle?.score, 0)
        XCTAssertTrue(host.state.creditedWorkoutIDs.isEmpty)
    }

    func testFinishingTheSceneMarksItSeenAndEndsTheVisit() throws {
        let host = try makeHost()
        host.beginVisit()
        let model = try playToTheWorkout(host)
        host.chooseWorkout(.complete)
        model.revealsInstantly = true
        for _ in 0..<10 where !model.isFinished { model.advance() }

        XCTAssertTrue(host.state.seenSceneIDs.contains("first-run"))
        XCTAssertNil(host.state.activeVisit)
        XCTAssertTrue(host.isVisitOver)
        XCTAssertEqual(host.state.storyDoneDayKeys.count, 1, "a finished story with a workout checks off the day")
    }

    func testSkippingAfterTheWorkoutEndsTheSceneAsSkipped() throws {
        let host = try makeHost()
        host.beginVisit()
        _ = try playToTheWorkout(host)
        host.chooseWorkout(.complete)
        host.model?.skip()

        XCTAssertTrue(host.state.seenSceneIDs.contains("first-run"))
        XCTAssertTrue(host.isVisitOver)
    }

    func testSkipBeforeTheWorkoutStopsAtItAndStartsTheWeek() throws {
        let host = try makeHost()
        host.beginVisit()
        host.model?.skip()

        XCTAssertEqual(host.model?.phase, .awaitingWorkout)
        XCTAssertTrue(host.state.introDone)
    }

    // MARK: Resume

    func testAClosedAppResumesAtTheSavedLineWithTheSameRandomPick() throws {
        let first = try makeHost()
        first.beginVisit()
        let model = try XCTUnwrap(first.model)
        model.revealsInstantly = true
        model.advance()
        model.advance()
        let pickedText = try XCTUnwrap(model.line?.text)
        XCTAssertEqual(first.state.activeVisit?.node, "n07")

        let second = try makeHost(state: first.state)
        second.beginVisit()

        XCTAssertEqual(second.currentSceneID, "first-run")
        XCTAssertEqual(second.model?.line?.text, pickedText)
        XCTAssertEqual(second.model?.history.count, 3)
    }

    func testAClosedAppResumesAtTheWorkoutStepAndAfterIt() throws {
        let first = try makeHost()
        first.beginVisit()
        _ = try playToTheWorkout(first)

        let atWorkout = try makeHost(state: first.state)
        atWorkout.beginVisit()
        XCTAssertEqual(atWorkout.model?.phase, .awaitingWorkout)

        first.chooseWorkout(.rough)
        let afterWorkout = try makeHost(state: first.state)
        afterWorkout.beginVisit()
        XCTAssertEqual(afterWorkout.model?.line?.text, "“Rough one.”")
        XCTAssertEqual(afterWorkout.model?.hasPassedWorkout, true)
    }

    func testAVisitLeftBeforeItsWorkoutUntilTheWeekEndsGoesToTheRoughClosing() throws {
        var today = clock
        let host = StoryHost(content: try content(), config: .placeholderDefault,
                             now: { today }, calendar: calendar)
        host.beginVisit() // first-run, which starts the week
        _ = try playToTheWorkout(host)
        host.chooseWorkout(.complete)
        for _ in 0..<10 where host.model?.isFinished == false { host.model?.advance() }
        host.endVisit()
        host.beginVisit() // a daily visit, closed on its first line
        XCTAssertEqual(host.currentSceneID, "daily")
        host.endVisit()

        today = clock.addingTimeInterval(8 * 24 * 60 * 60)
        host.beginVisit()
        XCTAssertEqual(host.state.activeVisit?.result, .rough)

        let model = try XCTUnwrap(host.model)
        model.revealsInstantly = true
        for _ in 0..<20 where model.line?.text != "“Rough one.”" {
            XCTAssertNotEqual(model.phase, .awaitingWorkout, "no chooser for an expired visit")
            if case .waiting = model.phase { model.waitFinished() } else { model.advance() }
        }
        XCTAssertEqual(model.line?.text, "“Rough one.”")
        XCTAssertEqual(host.state.activeVisit?.result, .rough)
    }

    func testMoodsReachTheAudioDirectorAndAResumeRestoresTheCurrentOne() throws {
        let audio = RecordingAudio()
        let first = try makeHost(audio: audio)
        first.beginVisit()
        XCTAssertEqual(audio.moods, ["arrival"])
        first.model?.revealsInstantly = true
        first.model?.advance()
        XCTAssertEqual(audio.moods, ["arrival", "meeting"])

        let again = RecordingAudio()
        let resumed = try makeHost(state: first.state, audio: again)
        resumed.beginVisit()
        XCTAssertEqual(again.moods, ["meeting"], "resuming plays the mood that should be playing at that line")
    }

    // MARK: Developer scenes and problems

    func testANamedSceneChangesNoStoryState() throws {
        let host = try makeHost()
        host.beginVisit(scene: "daily")

        XCTAssertEqual(host.currentSceneID, "daily")
        XCTAssertNil(host.state.activeVisit)
        let model = try playToTheWorkout(host)
        XCTAssertFalse(host.state.introDone)

        host.chooseWorkout(.complete)
        XCTAssertEqual(model.line?.text, "“Good one.”")
        XCTAssertTrue(host.state.creditedWorkoutIDs.isEmpty)
        XCTAssertNil(host.state.currentCycle)
        for _ in 0..<10 where !model.isFinished { model.advance() }
        XCTAssertTrue(host.isVisitOver)
        XCTAssertTrue(host.state.seenSceneIDs.isEmpty)
    }

    func testAnUnknownSceneAndMissingStoryFilesReportAProblem() throws {
        let host = try makeHost()
        host.beginVisit(scene: "nope")
        XCTAssertNil(host.model)
        XCTAssertEqual(host.problem, "There is no scene named \"nope\".")

        let empty = StoryHost(content: nil, now: { [clock] in clock }, calendar: calendar)
        empty.beginVisit()
        XCTAssertNil(empty.model)
        XCTAssertEqual(empty.problem, "The story files are not in this build.")
    }

    func testEndingTheVisitClearsTheHostAndKeepsTheSavedPlace() throws {
        let host = try makeHost()
        host.beginVisit()
        host.endVisit()

        XCTAssertNil(host.model)
        XCTAssertEqual(host.state.activeVisit?.sceneID, "first-run", "a closed scene keeps its place for next time")
    }

    func testOnlyNotTodayIsOfferedInRelease() {
        XCTAssertTrue(StoryWorkoutChoice.available.contains(.notToday))
        #if DEBUG
        XCTAssertEqual(StoryWorkoutChoice.available, [.complete, .rough, .notToday])
        #else
        XCTAssertEqual(StoryWorkoutChoice.available, [.notToday])
        #endif
    }

    // MARK: Router

    func testTheRouterCarriesANamedSceneUntilTheStoryCloses() {
        let router = AppRouter()
        router.openStory(scene: "first-run")
        XCTAssertEqual(router.storyScene, "first-run")
        router.closeStory()
        XCTAssertNil(router.storyScene)

        router.openStory()
        XCTAssertNil(router.storyScene)
    }
}
