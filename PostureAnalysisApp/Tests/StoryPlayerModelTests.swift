import Narrative
import StoryProgress
import SwiftUI
import XCTest
@testable import PostureAnalysisApp

@MainActor
final class StoryPlayerModelTests: XCTestCase {
    private struct Events {
        var moods: [String] = []
        var sounds: [String] = []
        var progress: [(node: String, picks: [String: Int])] = []
        var workoutReached = 0
        var finished: [Bool] = []
    }

    private var events = Events()

    private func make(seed: UInt64 = 1) throws -> StoryPlayerModel {
        events = Events()
        let model = try StoryTestFixtures.model(seed: seed)
        model.revealsInstantly = true
        model.onMoodChanged = { [unowned self] in events.moods.append($0) }
        model.onSound = { [unowned self] in events.sounds.append($0) }
        model.onProgress = { [unowned self] node, picks in events.progress.append((node, picks)) }
        model.onWorkoutReached = { [unowned self] in events.workoutReached += 1 }
        model.onFinished = { [unowned self] in events.finished.append($0) }
        return model
    }

    /// Advances until the model is at `phase`, with a bound so a bug cannot hang the test.
    private func advance(_ model: StoryPlayerModel, until stop: (StoryPlayerModel) -> Bool) {
        for _ in 0..<100 {
            if stop(model) { return }
            switch model.phase {
            case .line: model.advance()
            case .waiting: model.waitFinished()
            default: return
            }
        }
    }

    // MARK: Every node kind

    func testStartPlaysTheFirstNarrationLineAfterTheStagingAndMood() throws {
        let model = try make()
        model.start(scene: "fixture")

        XCTAssertEqual(model.phase, .line)
        XCTAssertEqual(model.line?.text, "I open the glass door.")
        XCTAssertTrue(try XCTUnwrap(model.line).isNarration)
        XCTAssertNil(model.line?.label)
        XCTAssertEqual(events.moods, ["arrival"])
        XCTAssertFalse(model.staging.backdrop.visible, "lines before the gym appears sit on the plain veil")
        XCTAssertFalse(model.staging.sprite.visible)
        XCTAssertEqual(events.progress.last?.node, "n03")
    }

    func testEveryNodeKindIsHandledOnTheWayToTheWorkout() throws {
        let model = try make()
        model.start(scene: "fixture")

        model.advance() // narration -> music -> stage -> companion line
        XCTAssertEqual(model.line?.text, "“Hi there.”")
        XCTAssertEqual(events.moods, ["arrival", "meeting"])
        XCTAssertTrue(model.staging.backdrop.visible)
        XCTAssertEqual(model.staging.effect, .dissolve)
        XCTAssertEqual(model.staging.duration, 1)
        XCTAssertEqual(model.faceExpression, "smile")

        model.advance() // random line
        XCTAssertEqual(model.line?.speaker, "me")

        model.advance() // sound -> wait
        XCTAssertEqual(events.sounds, ["chime"])
        XCTAssertEqual(model.phase, .waiting(seconds: 0.5))
        XCTAssertTrue(model.canSkip)

        model.waitFinished() // stage (jolt) -> fact-filled line
        XCTAssertEqual(model.line?.text, "I have been here 5 times.")
        XCTAssertEqual(model.staging.effect, .jolt)
        XCTAssertEqual(model.staging.sprite.y, 0.5)
        XCTAssertEqual(model.staging.sprite.expression, "shocked")
        XCTAssertEqual(model.faceExpression, "shocked", "a stage node sets her face")

        model.advance()
        XCTAssertEqual(model.line?.text, "“Go on.”")
        XCTAssertEqual(model.faceExpression, "shocked", "a line with no expression leaves her face as it was")

        model.advance() // workout
        XCTAssertEqual(model.phase, .awaitingWorkout)
        XCTAssertEqual(events.workoutReached, 1)
        XCTAssertNil(model.line)
    }

    func testSpeakerLabelsComeFromSpeakerNamesAndNarrationAndHerHaveNone() throws {
        let model = try make()
        model.start(scene: "fixture")
        XCTAssertNil(model.line?.label)

        model.advance()
        XCTAssertNil(model.line?.label, "she has no label")
        XCTAssertEqual(model.line?.spokenText, "“Hi there.”")

        model.advance()
        XCTAssertEqual(model.line?.label, "Me")
        XCTAssertEqual(try XCTUnwrap(model.line).spokenText, "Me. \(try XCTUnwrap(model.line).text)")
    }

    func testStoryContentDefaultsToMeAsTheOnlyLabelAndReadsNull() throws {
        XCTAssertEqual(StoryContent.speakerNames(in: Data(#"{"order":[]}"#.utf8)), ["me": "Me"])
        XCTAssertEqual(
            StoryContent.speakerNames(in: Data(#"{"speakerNames":{"me":"Me","companion":null}}"#.utf8)),
            ["me": "Me"]
        )
        XCTAssertEqual(
            StoryContent.speakerNames(in: Data(#"{"speakerNames":{"me":"Me","companion":"Rin"}}"#.utf8)),
            ["me": "Me", "companion": "Rin"]
        )
    }

    // MARK: Workout

    func testTheWorkoutPausesTheSceneAndAResultPicksTheReaction() throws {
        let rough = try make()
        rough.start(scene: "fixture")
        advance(rough) { $0.phase == .awaitingWorkout }
        XCTAssertEqual(rough.phase, .awaitingWorkout)
        rough.tap()
        XCTAssertEqual(rough.phase, .awaitingWorkout, "a tap does not move past the workout")

        rough.completeWorkout(.rough)
        XCTAssertEqual(rough.line?.text, "“Rough one.”")
        XCTAssertEqual(events.moods.last, "hush")
        XCTAssertTrue(rough.hasPassedWorkout)
        rough.advance()
        XCTAssertEqual(rough.line?.text, "She is gone.", "both reactions meet at the closing lines")

        let complete = try make()
        complete.start(scene: "fixture")
        advance(complete) { $0.phase == .awaitingWorkout }
        complete.completeWorkout(.complete)
        XCTAssertEqual(complete.line?.text, "“Good one.”")
        XCTAssertEqual(events.moods.last, "warmth")
        complete.advance()
        XCTAssertEqual(complete.line?.text, "She is gone.")
        complete.advance()
        XCTAssertEqual(complete.phase, .finished(skipped: false))
        XCTAssertEqual(events.finished, [false])
    }

    // MARK: Random picks

    func testARandomPickIsSavedAndAResumedVisitShowsTheSameLine() throws {
        let first = try make(seed: 7)
        first.start(scene: "fixture")
        first.advance()
        first.advance()
        let pickedText = try XCTUnwrap(first.line?.text)
        let saved = try XCTUnwrap(events.progress.last)
        XCTAssertEqual(saved.node, "n07")
        XCTAssertEqual(saved.picks.count, 1)

        // Another seed would pick differently for at least one of these; the saved pick wins.
        for seed in [UInt64(1), 2, 3, 4, 99] {
            let resumed = try make(seed: seed)
            resumed.resume(scene: "fixture", node: saved.node, picks: saved.picks, result: nil)
            XCTAssertEqual(resumed.line?.text, pickedText, "seed \(seed)")
            XCTAssertEqual(resumed.phase, .line)
        }
    }

    // MARK: Resume

    func testResumeRebuildsHistoryStagingAndTheMoodThatShouldBePlaying() throws {
        let model = try make()
        model.resume(scene: "fixture", node: "n11", picks: ["n07": 2], result: nil)

        XCTAssertEqual(model.line?.text, "I have been here 5 times.")
        XCTAssertEqual(model.phase, .line)
        XCTAssertEqual(model.history.map(\.text), ["I open the glass door.", "“Hi there.”", "Three.", "I have been here 5 times."])
        XCTAssertEqual(model.mood, "meeting")
        XCTAssertEqual(events.moods, ["meeting"], "the mood plays once, not once per rebuilt node")
        XCTAssertTrue(model.isFullyRevealed, "a resumed line is not typed out again")
        XCTAssertEqual(model.staging.effect, .none, "a resume shows the staging, it does not replay it")
        XCTAssertEqual(model.staging.duration, 0)
        XCTAssertEqual(model.staging.sprite.expression, "shocked")
        XCTAssertEqual(events.workoutReached, 0)
    }

    func testResumeAtTheWorkoutWaitsForItOrCarriesOnWithTheSavedResult() throws {
        let waiting = try make()
        waiting.resume(scene: "fixture", node: "n13", picks: ["n07": 0], result: nil)
        XCTAssertEqual(waiting.phase, .awaitingWorkout)
        XCTAssertEqual(events.workoutReached, 1)
        waiting.completeWorkout(.complete)
        XCTAssertEqual(waiting.line?.text, "“Good one.”")

        let carried = try make()
        carried.resume(scene: "fixture", node: "n13", picks: ["n07": 0], result: .rough)
        XCTAssertEqual(carried.line?.text, "“Rough one.”")
        XCTAssertTrue(carried.hasPassedWorkout)
        XCTAssertEqual(events.workoutReached, 0)
    }

    func testResumePastTheWorkoutWithNoResultCountsAsRough() throws {
        let model = try make()
        model.resume(scene: "fixture", node: "n19", picks: ["n07": 1], result: nil)
        XCTAssertEqual(model.line?.text, "She is gone.")
        XCTAssertTrue(model.history.contains { $0.text == "“Rough one.”" })
        XCTAssertFalse(model.history.contains { $0.text == "“Good one.”" })

        let complete = try make()
        complete.resume(scene: "fixture", node: "n19", picks: ["n07": 1], result: .complete)
        XCTAssertTrue(complete.history.contains { $0.text == "“Good one.”" })
    }

    func testResumeWithNoSavedNodeBeginsAgainKeepingThePicks() throws {
        let model = try make()
        model.resume(scene: "fixture", node: nil, picks: ["n07": 3], result: nil)
        XCTAssertEqual(model.line?.text, "I open the glass door.")
        model.advance()
        model.advance()
        XCTAssertEqual(model.line?.text, "Four.")
    }

    func testAMissingSceneFailsPlainly() throws {
        let model = try make()
        model.start(scene: "nope")
        XCTAssertEqual(model.phase, .failed("Scene \"nope\" is missing."))
        XCTAssertEqual(model.phaseName, "failed")
    }

    // MARK: Skip

    func testSkipBeforeTheWorkoutJumpsToItWithTheFinalStagingAndMood() throws {
        let model = try make()
        model.start(scene: "fixture")
        model.skip()

        XCTAssertEqual(model.phase, .awaitingWorkout)
        XCTAssertEqual(events.workoutReached, 1)
        XCTAssertEqual(model.history.map(\.text), ["I open the glass door."], "skipped lines are not history")
        XCTAssertEqual(model.staging.sprite.expression, "shocked")
        XCTAssertEqual(model.staging.duration, 0, "skipped staging lands at once")
        XCTAssertEqual(events.moods.last, "meeting")
    }

    func testSkipAfterTheWorkoutEndsTheScene() throws {
        let model = try make()
        model.start(scene: "fixture")
        advance(model) { $0.phase == .awaitingWorkout }
        model.completeWorkout(.complete)
        XCTAssertEqual(model.phase, .line)

        model.skip()

        XCTAssertEqual(model.phase, .finished(skipped: true))
        XCTAssertEqual(events.finished, [true])
    }

    func testSkipInASceneWithNoWorkoutEndsIt() throws {
        let model = try make()
        model.start(scene: "short")
        XCTAssertFalse(model.sceneHasWorkout)
        model.skip()
        XCTAssertEqual(model.phase, .finished(skipped: true))
    }

    func testSkipDoesNothingWhileTheWorkoutIsWaitingOrAfterTheEnd() throws {
        let model = try make()
        model.start(scene: "fixture")
        model.skip()
        XCTAssertFalse(model.canSkip)
        model.skip()
        XCTAssertEqual(model.phase, .awaitingWorkout)
    }

    // MARK: Consecutive stages (the shipped first-run scene)

    private func firstRun(resumedAt node: String) throws -> StoryPlayerModel {
        let content = try XCTUnwrap(StoryContent.bundled())
        let model = StoryPlayerModel(script: content.script, seed: 1)
        model.revealsInstantly = true
        model.resume(scene: "first-run", node: node, picks: [:], result: nil)
        XCTAssertEqual(model.line?.node, node)
        XCTAssertTrue(model.queuedStages.isEmpty, "a resume lands on the final staging")
        return model
    }

    /// Plays the queue as the view does, returning each stage with how long it was held.
    private func played(_ model: StoryPlayerModel, reduceMotion: Bool = false) async -> [(StoryStaging, Double)] {
        var stages: [StoryStaging] = []
        var holds: [Double] = []
        await StoryStagingMath.playStages(of: model, reduceMotion: reduceMotion,
                                          sleep: { holds.append($0) }, apply: { stages.append($0) })
        return Array(zip(stages, holds))
    }

    func testConsecutiveStagesPlayInOrderWithTheirAuthoredTiming() async throws {
        let sideToSide = try firstRun(resumedAt: "fr-032")
        sideToSide.advance()
        XCTAssertEqual(sideToSide.line?.node, "fr-036")
        let moves = await played(sideToSide)
        XCTAssertEqual(moves.map(\.0.sprite.x), [0.08, -0.08, 0])
        XCTAssertEqual(moves.map(\.1), [0.25, 0.35, 0.25])

        let pushUp = try firstRun(resumedAt: "fr-043")
        pushUp.advance()
        let dips = await played(pushUp)
        XCTAssertEqual(dips.map(\.0.sprite.y), [1, 0])
        XCTAssertEqual(dips.map(\.1), [0.5, 0.5])

        let gym = try firstRun(resumedAt: "fr-010")
        gym.advance()
        let reveal = await played(gym)
        XCTAssertEqual(reveal.map(\.0.backdrop.blur), [14, 0, 0])
        XCTAssertEqual(reveal.map(\.0.backdrop.scale), [1, 1, 1.12])
        XCTAssertEqual(reveal.map(\.1), [StoryStagingMath.minimumStageSeconds, 2, 5])
        XCTAssertTrue(gym.queuedStages.isEmpty)
    }

    func testSkipDropsQueuedStagesAndShowsTheFinalStaging() throws {
        let model = try firstRun(resumedAt: "fr-032")
        model.advance()
        XCTAssertEqual(model.queuedStages.count, 3)
        let jumps = model.stageJumps

        model.skip()

        XCTAssertEqual(model.phase, .awaitingWorkout)
        XCTAssertTrue(model.queuedStages.isEmpty)
        XCTAssertEqual(model.stageJumps, jumps + 1)
        XCTAssertEqual(model.staging.duration, 0)
    }

    // MARK: A result saved before the workout

    func testAResultSavedBeforeTheWorkoutPassesItIntoTheClosing() throws {
        let advanced = try make()
        advanced.resume(scene: "fixture", node: "n06", picks: ["n07": 0], result: .rough)
        XCTAssertFalse(advanced.hasPassedWorkout)
        advance(advanced) { $0.line?.text == "“Rough one.”" }
        XCTAssertEqual(advanced.line?.text, "“Rough one.”")
        XCTAssertTrue(advanced.hasPassedWorkout)
        XCTAssertEqual(events.workoutReached, 0)

        let skipped = try make()
        skipped.resume(scene: "fixture", node: "n06", picks: ["n07": 0], result: .rough)
        skipped.skip()
        XCTAssertEqual(skipped.line?.text, "“Rough one.”")
        XCTAssertEqual(events.workoutReached, 0)

        let unsaved = try make()
        unsaved.resume(scene: "fixture", node: nil, picks: ["n07": 0], result: .rough)
        advance(unsaved) { $0.line?.text == "“Rough one.”" }
        XCTAssertEqual(unsaved.line?.text, "“Rough one.”")
        XCTAssertEqual(events.workoutReached, 0)
    }

    // MARK: History

    func testHistoryListsEveryLineShownInOrderWithItsStyle() throws {
        let model = try make()
        model.start(scene: "fixture")
        model.advance()
        model.advance()

        XCTAssertEqual(model.history.map(\.text).count, 3)
        XCTAssertEqual(model.history.map(\.isNarration), [true, false, false])
        XCTAssertEqual(Set(model.history.map(\.id)).count, 3, "each line has its own id")
    }

    // MARK: Typing and auto-advance

    func testALineTypesOutAndATapFinishesItBeforeAdvancing() throws {
        let model = try make()
        model.revealsInstantly = false
        model.textSpeed = .normal
        model.start(scene: "fixture")

        XCTAssertEqual(model.revealedCount, 0)
        XCTAssertEqual(model.visibleText, "")
        model.reveal(upTo: 6)
        XCTAssertEqual(model.visibleText, "I open")
        XCTAssertFalse(model.isFullyRevealed)

        model.tap()
        XCTAssertTrue(model.isFullyRevealed)
        XCTAssertEqual(model.line?.text, "I open the glass door.", "the first tap only finishes the line")

        model.tap()
        XCTAssertEqual(model.line?.text, "“Hi there.”")
    }

    func testInstantSpeedAndReducedMotionShowTheWholeLine() throws {
        let instant = try make()
        instant.revealsInstantly = false
        instant.textSpeed = .instant
        instant.start(scene: "fixture")
        XCTAssertTrue(instant.isFullyRevealed)

        let reduced = try make()
        reduced.textSpeed = .slow
        reduced.revealsInstantly = true
        reduced.start(scene: "fixture")
        XCTAssertTrue(reduced.isFullyRevealed)
        XCTAssertEqual(StoryTextSpeed.instant.charactersPerSecond, nil)
        XCTAssertLessThan(try XCTUnwrap(StoryTextSpeed.slow.charactersPerSecond), try XCTUnwrap(StoryTextSpeed.fast.charactersPerSecond))
        XCTAssertEqual(StoryTextSpeed.instant.next, .slow)
    }

    func testAutoAdvanceWaitsForAFullLineAndIgnoresAStaleTimer() throws {
        let model = try make()
        model.revealsInstantly = false
        model.textSpeed = .normal
        model.start(scene: "fixture")
        XCTAssertNil(model.autoAdvanceDelay, "auto is off")

        model.isAutoOn = true
        XCTAssertNil(model.autoAdvanceDelay, "the line has not finished typing")
        model.revealAll()
        let delay = try XCTUnwrap(model.autoAdvanceDelay)
        XCTAssertGreaterThanOrEqual(delay, 2)

        let id = try XCTUnwrap(model.line?.id)
        model.autoAdvance(lineID: id + 1)
        XCTAssertEqual(model.line?.id, id, "a timer armed for another line does nothing")
        model.autoAdvance(lineID: id)
        XCTAssertEqual(model.line?.text, "“Hi there.”")
    }

    func testAutoAdvanceNeverRunsPastTheWorkout() throws {
        let model = try make()
        model.isAutoOn = true
        model.start(scene: "fixture")
        advance(model) { $0.phase == .awaitingWorkout }
        XCTAssertNil(model.autoAdvanceDelay)
        XCTAssertEqual(model.phase, .awaitingWorkout)
    }

    // MARK: Staging math

    func testStagingMathLowersButNeverRaisesAndBlursTheGym() {
        let size = CGSize(width: 393, height: 852)
        let inPlace = StoryStagingMath.offset(NarrativeSprite(expression: "normal"), in: size)
        XCTAssertEqual(inPlace.height, 0)
        XCTAssertEqual(inPlace.width, 0)

        let gone = StoryStagingMath.offset(NarrativeSprite(expression: "normal", y: 1), in: size)
        XCTAssertGreaterThan(gone.height, size.height * StoryStagingMath.spriteHeightShare, "y 1 puts her fully out of view")
        let raised = StoryStagingMath.offset(NarrativeSprite(expression: "normal", y: -3), in: size)
        XCTAssertEqual(raised.height, 0, "she is never raised")

        let left = StoryStagingMath.offset(NarrativeSprite(expression: "normal", x: -1), in: size)
        XCTAssertLessThan(left.width, 0)

        XCTAssertEqual(StoryStagingMath.effectiveFocus(NarrativeBackdrop(focus: 1, blur: 0)), 1)
        XCTAssertEqual(StoryStagingMath.effectiveFocus(NarrativeBackdrop(focus: 1, blur: 12)), 0)
        XCTAssertEqual(StoryStagingMath.effectiveFocus(NarrativeBackdrop(focus: 1, blur: 6)), 0.5, accuracy: 1e-9)
    }

    func testZoomToFaceZoomsInExceptUnderReduceMotion() {
        let plain = NarrativeSprite(expression: "normal")
        XCTAssertEqual(StoryStagingMath.zoom(plain, effect: .zoomToFace, reduceMotion: false), StoryStagingMath.zoomToFaceMinimumScale)
        XCTAssertEqual(StoryStagingMath.zoom(plain, effect: .zoomToFace, reduceMotion: true), 1)
        XCTAssertEqual(StoryStagingMath.zoom(plain, effect: .none, reduceMotion: false), 1)
        XCTAssertEqual(StoryStagingMath.zoom(NarrativeSprite(expression: "normal", scale: 0.8), effect: .none, reduceMotion: false), 1,
                       "below 1 the sprite view shrinks it toward the bottom edge instead")
    }

    func testJoltAndFlareDoNothingUnderReduceMotionAndStagesFadeQuickly() {
        var staging = StoryStaging.initial
        staging.effect = .jolt
        staging.duration = 0.3
        XCTAssertEqual(
            StoryStagingMath.animation(for: staging, reduceMotion: true, isReady: true) != nil, true,
            "a quick fade"
        )
        XCTAssertNil(StoryStagingMath.animation(for: staging, reduceMotion: false, isReady: false), "no animation while the transition runs")
        staging.duration = 0
        XCTAssertNil(StoryStagingMath.animation(for: staging, reduceMotion: false, isReady: true))
    }

    // MARK: Opening without the gym

    func testTheFirstRunOpensWithoutTheGymAndTheDailySceneDoesNot() throws {
        let content = try XCTUnwrap(StoryContent.bundled())
        for (scene, expected) in [("first-run", true), ("daily", false)] {
            let model = StoryPlayerModel(script: content.script, seed: 1)
            model.start(scene: scene)
            XCTAssertEqual(model.opensWithoutGym, expected, scene)
        }
    }

    func testAResumedSceneFollowsItsOwnStageAndKeepsItsOpening() throws {
        let hidden = try StoryTestFixtures.model(seed: 3)
        hidden.resume(scene: "fixture", node: "n03", picks: [:], result: nil)
        XCTAssertTrue(hidden.opensWithoutGym)

        let shown = try StoryTestFixtures.model(seed: 3)
        shown.resume(scene: "fixture", node: "n06", picks: [:], result: nil)
        XCTAssertFalse(shown.opensWithoutGym)

        // Once the view has taken the opening stage, later stages don't change the answer.
        let playing = try StoryTestFixtures.model(seed: 3)
        playing.revealsInstantly = true
        playing.start(scene: "fixture")
        XCTAssertFalse(playing.takeOpeningStage().backdrop.visible)
        playing.advance()
        XCTAssertTrue(playing.staging.backdrop.visible)
        XCTAssertTrue(playing.opensWithoutGym)
    }

    // MARK: Tap sound

    func testATapSoundsOnlyWhenItDoesSomething() throws {
        let model = try StoryTestFixtures.model(seed: 3)
        model.textSpeed = .normal
        model.start(scene: "fixture")
        var cues: [SynthCue] = []
        let tap = { StoryPlayerView<EmptyView>.tap(model) { cues.append($0) } }

        tap() // finishes the typing
        XCTAssertTrue(model.isFullyRevealed)
        tap() // next line
        XCTAssertEqual(cues, [.dialogueAdvance, .dialogueAdvance])

        model.skip()
        XCTAssertEqual(model.phase, .awaitingWorkout)
        tap()
        XCTAssertEqual(cues.count, 2, "a dead tap is silent")
    }
}
