import Foundation
import XCTest
@testable import StoryCheck

final class StoryCheckerTests: XCTestCase {
    /// Every scene the story plays, as small as it can be.
    func story(_ changes: [String: String?] = [:]) -> StoryInput {
        var scenes: [String: String] = [
            "first-run.scene": scene("first-run", "intro", "Hi.  #fr-1\n[workout]  #fr-2\nBye.  #fr-3\n[end]  #fr-4"),
            "wipe-first.scene": scene("wipe-first", "amnesia", "[workout]  #wf-1\n[end]  #wf-2"),
            "wipe-again.scene": scene("wipe-again", "amnesia", "order 1\n[workout]  #wa-1\n[end]  #wa-2"),
            "daily.scene": scene("daily", "repeatable", "[workout]  #dy-1\n[end]  #dy-2"),
            "day-7.scene": scene("day-7", "progression", "Seven.  #d7-1\n[end]  #d7-2")
        ]
        for (name, text) in changes { scenes[name] = text }
        let order = scenes.keys.sorted().map { "\"\($0.dropLast(6))\"" }.joined(separator: ", ")
        let json = """
        {
          "order": [\(order)],
          "grades": [{"letter": "S", "minimumScore": 7}, {"letter": "A", "minimumScore": 4},
                     {"letter": "B", "minimumScore": 2}, {"letter": "C", "minimumScore": 1}],
          "singlePoorSetGrade": "D"
        }
        """
        var input = StoryInput(scenes: scenes, story: Data(json.utf8),
                          faces: ["full": ["normal", "smile"], "chibi": ["normal"]],
                          moods: ["calm": "calm.mp3", "silence": nil, "gone": "gone.mp3"], musicFiles: ["calm.mp3"])
        input.trackFiles = ["calm.mp3", "gone.mp3"]
        return input
    }

    func scene(_ id: String, _ kind: String, _ body: String) -> String {
        "scene \(id) (\(kind)) \"T\"\n\(body)\n"
    }

    /// `daily` with `body` after its header, so the first body line is line 2.
    private func daily(_ body: String) -> [String] {
        problems(["daily.scene": scene("daily", "repeatable", body)])
    }

    private func problems(_ changes: [String: String?] = [:]) -> [String] {
        StoryChecker.check(story(changes)).problems.map(\.description)
    }

    func testACleanStoryHasNoProblems() {
        XCTAssertEqual(problems(), [])
    }

    func testAParseErrorNamesItsFileAndLineAndStopsTheSimulation() {
        let result = StoryChecker.check(story(["daily.scene": scene("daily", "repeatable", "[workout]  #dy-1\n[nonsense]  #dy-2")]))
        XCTAssertTrue(result.hasErrors)
        XCTAssertTrue(result.problems.contains { $0.file == "daily.scene" && $0.line == 3 }, "\(result.problems)")
        XCTAssertFalse(result.problems.contains { $0.message.contains("no scene has that id") }, "\(result.problems)")
        XCTAssertNil(StorySimulator.table(result))
    }

    func testAProblemAcrossFilesIsPlacedOnItsLine() {
        // `daily` comes first in the story order, so the second use of the id is `first-run`'s.
        XCTAssertEqual(daily("[workout]  #fr-1\n[end]  #dy-2"), ["first-run.scene:2: error: Node id is duplicated in this script."])
    }

    func testAStoryFileProblemIsPlacedOnItsKey() {
        var input = story()
        input.story = Data(String(decoding: input.story, as: UTF8.self)
            .replacingOccurrences(of: "\"order\": [", with: "\"order\": [\"lost\", ").utf8)
        XCTAssertEqual(StoryChecker.check(input).problems.map(\.description),
                       ["story.json:2: error: Story order lists a scene that was not loaded."])
    }

    func testAnUnknownSpeakerFaceIsAnError() {
        XCTAssertEqual(daily("[workout]  #dy-1\nHer (grin): \"Hm.\"  #dy-2\n[end]  #dy-3"),
                       ["daily.scene:3: error: Expression is not allowed for this speaker."])
    }

    func testAStageOrNarrationFaceWithoutArtIsAnError() {
        XCTAssertEqual(daily("[workout]  #dy-1\n(grin) She looks.  #dy-2\n[end]  #dy-3"),
                       ["daily.scene:3: error: No full sprite face \"grin\"."])
        XCTAssertEqual(daily("[her smile chibi]  #dy-1\n[workout]  #dy-2\n[end]  #dy-3"),
                       ["daily.scene:2: error: No chibi sprite face \"smile\"."])
    }

    func testAMoodWithoutAnEntryOrAFileIsAnError() {
        XCTAssertEqual(daily("[music tense]  #dy-1\n[music gone]  #dy-2\n[music silence]  #dy-3\n[workout]  #dy-4\n[end]  #dy-5"), [
            "daily.scene:2: error: Mood \"tense\" is not in storyMoods (music-map.json).",
            "daily.scene:3: error: Mood \"gone\" names a missing music file: gone.mp3"
        ])
    }

    func testLinesNoFactCanReachAreWarnings() {
        let body = """
        [workout]  #dy-1
        if pr_weight and not pr_weight:  #dy-2
          Never.  #dy-3
        if workouts_this_week > 7:  #dy-4
          Never either.  #dy-5
        if not rough:  #dy-6
          Fine.  #dy-7
        else:
          if not rough:  #dy-8
            Nor this.  #dy-9
        [end]  #dy-10
        """
        XCTAssertEqual(daily(body), [4, 6, 11].map { "daily.scene:\($0): warning: This can never be reached." })
    }

    func testLinesThatNeedParticularFactsAreNotWarnings() {
        let body = """
        if story_workouts > 40:  #dy-1
          Long time.  #dy-2
        [workout]  #dy-3
        if workout_milestone >= 100 and milestone_is_story_count and not rough:  #dy-4
          A hundred.  #dy-5
        elif not first_workout_today and streak_milestone = 30:  #dy-6
          Thirty.  #dy-7
        [end]  #dy-8
        """
        XCTAssertEqual(daily(body), [])
    }

    func testALineAfterAnEndIsUnreachableOnce() {
        XCTAssertEqual(daily("[workout]  #dy-1\n[end]  #dy-2\nLost.  #dy-3\n[end]  #dy-4"), [
            "daily.scene:4: warning: This can never be reached.",
            "daily.scene:5: warning: This can never be reached."
        ])
    }

    func testAPathWithoutEndIsAWarning() {
        XCTAssertEqual(daily("[workout]  #dy-1\nBye.  #dy-2"), ["daily.scene:3: warning: The scene can end here without [end]."])
        XCTAssertEqual(daily("[workout]  #dy-1\nif rough:  #dy-2\n  [end]  #dy-3"),
                       ["daily.scene:3: warning: The scene can end here without [end]."])
    }

    func testADaysSceneWithoutAWorkoutIsAnError() {
        XCTAssertEqual(daily("Hi.  #dy-1\n[end]  #dy-2"),
                       ["daily.scene:1: error: The scene can end without a [workout]."])
    }

    func testASceneThatLoopsIsAnError() {
        XCTAssertEqual(daily("[workout]  #dy-1\n== again\nRound.  #dy-2\n-> again  #dy-3"),
                       ["daily.scene:4: error: The scene loops here and never ends."])
    }

    func testASceneNoDaySelectsIsAWarningUnlessItIsTheDeveloperDemo() {
        let extra = scene("extra", "ending", "Hm.  #ex-1\n[end]  #ex-2")
        let demo = scene("camera-demo", "postWorkout", "Demo.  #cd-1\n[end]  #cd-2")
        XCTAssertEqual(problems(["extra.scene": extra, "camera-demo.scene": demo]),
                       ["extra.scene:1: warning: No day ever selects this scene."])
    }

    func testASceneReachedByAJumpIsSelected() {
        let extra = scene("extra", "ending", "Hm.  #ex-1\n[end]  #ex-2")
        let daily = scene("daily", "repeatable", "[workout]  #dy-1\n-> extra ex-1  #dy-2")
        XCTAssertEqual(problems(["extra.scene": extra, "daily.scene": daily]), [])
    }

    func testAMissingDaySceneIsAnError() {
        XCTAssertEqual(problems(["day-7.scene": nil]),
                       ["day-7.scene: error: The story plays \"day-7\", and no scene has that id."])
    }

    func testAWhenTheAppIgnoresIsAWarning() {
        XCTAssertEqual(daily("when workouts_this_week >= 3\n[workout]  #dy-1\n[end]  #dy-2"),
                       ["daily.scene:1: warning: The app ignores `when`: it picks scenes by id."])
    }

    func testALineWithoutAnIDIsAWarning() {
        XCTAssertEqual(daily("[workout]  #dy-1\nNo id.\n[end]  #dy-2"),
                       ["daily.scene:3: warning: This line has no id. Saving in the story editor adds one."])
    }

    func testGradesTheAppDoesNotUseAreAWarning() {
        var input = story()
        input.story = Data(String(decoding: input.story, as: UTF8.self)
            .replacingOccurrences(of: "\"minimumScore\": 4", with: "\"minimumScore\": 5").utf8)
        XCTAssertEqual(StoryChecker.check(input).problems.map(\.description),
                       ["story.json: warning: The app does not read these grades; it uses S 7, A 4, B 2, C 1."])
    }

    // MARK: Review findings

    func testF2AFaceIsCheckedAgainstTheArtShownWithIt() {
        // chibi has no smile, and is never asked for one.
        XCTAssertEqual(daily("[her smile full]  #dy-1\n[her normal chibi]  #dy-2\n[workout]  #dy-3\n[end]  #dy-4"), [])
    }

    func testF2InheritedAndBranchStagingKeepsItsArt() {
        XCTAssertEqual(daily("[workout]  #dy-1\nif rough:  #dy-2\n  [her chibi]  #dy-3\n  (smile) Hm.  #dy-4\n(smile) Bye.  #dy-5\n[end]  #dy-6"),
                       ["daily.scene:5: error: No chibi sprite face \"smile\"."])
    }

    func testF3AHelperSceneIsOnlyEnteredWhereAJumpLands() {
        let extra = scene("extra", "ending", "Skipped.  #ex-1\nHere.  #ex-2\n[end]  #ex-3")
        let daily = scene("daily", "repeatable", "[workout]  #dy-1\n-> extra ex-2  #dy-2")
        XCTAssertEqual(problems(["extra.scene": extra, "daily.scene": daily]),
                       ["extra.scene:2: warning: This can never be reached."])
    }

    func testF3AJumpNoFactCanTakeSelectsNothing() {
        let extra = scene("extra", "ending", "Hm.  #ex-1\n[end]  #ex-2")
        let daily = scene("daily", "repeatable",
                          "[workout]  #dy-1\nif pr_weight and not pr_weight:  #dy-2\n  -> extra ex-1  #dy-3\n[end]  #dy-4")
        XCTAssertEqual(problems(["extra.scene": extra, "daily.scene": daily]),
                       ["extra.scene:1: warning: No day ever selects this scene."])
    }

    func testF5TheFaceSheStartsOnNeedsArt() {
        var input = story()
        input.faces["full"] = ["smile"]
        XCTAssertEqual(StoryChecker.check(input).problems.map(\.description),
                       ["Art/Sprites/full: error: No full sprite face \"normal\", the one she starts on."])
    }

    func testF6AnOverBudgetSceneLeavesTheOthersChecked() {
        let demo = scene("camera-demo", "postWorkout", Self.overBudget(prefix: "cd") + "[end]  #cd-end")
        let daily = scene("daily", "repeatable",
                          "[workout]  #dy-1\nif pr_weight and not pr_weight:  #dy-2\n  Never.  #dy-3\n[end]  #dy-4")
        XCTAssertEqual(problems(["camera-demo.scene": demo, "daily.scene": daily]), [
            "camera-demo.scene:1: warning: Too many combinations of facts (limit 20000). Unreachable lines, endings, "
                + "the workout, loops and faces shown are not checked here.",
            "daily.scene:4: warning: This can never be reached."
        ])
    }

    /// Conditions whose values multiply past the checker's limit.
    static func overBudget(prefix: String) -> String {
        var body = ""
        for (number, fact) in ["workout_milestone", "streak_milestone", "story_workouts"].enumerated() {
            for step in 1...12 {
                body += "if \(fact) = \(step * 10):  #\(prefix)-\(number)x\(step)\n  Hm.  #\(prefix)-\(number)y\(step)\n"
            }
        }
        return body
    }
}
