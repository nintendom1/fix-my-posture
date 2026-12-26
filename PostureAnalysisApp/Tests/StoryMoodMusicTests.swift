import XCTest
@testable import PostureAnalysisApp

/// Story moods through the music map, the scheduler and the director, all on a made-up map.
@MainActor
final class StoryMoodMusicTests: XCTestCase {
    private var map: MusicMap!

    override func setUpWithError() throws {
        map = try StoryTestFixtures.musicMap()
    }

    // MARK: Map

    func testTheMapDecodesStoryMoodsAndOlderMapsWithoutThemStillDecode() throws {
        XCTAssertEqual(map.storyMoods.count, 5)
        XCTAssertEqual(map.storyMoods["arrival"]?.file, "arrive.mp3")
        XCTAssertNil(map.storyMoods["hush"]?.file)
        XCTAssertTrue(map.storyMoods.keys.contains("hush"), "null is an entry, not a missing one")

        let older = #"{"schemaVersion":1,"provisional":true,"menuTargetLufs":-23,"areas":{},"fanfares":{},"unusedSources":[],"tracks":{}}"#
        XCTAssertEqual(try MusicMap.decode(from: Data(older.utf8)).storyMoods, [:])
    }

    func testMoodMapping() {
        XCTAssertEqual(map.target(forMood: "arrival"), .track("t-arrive"))
        XCTAssertEqual(map.target(forMood: "silence"), .silence, "silence is always silence, even with no table entry")
        XCTAssertEqual(map.target(forMood: "hush"), .silence, "a null entry is silence")
        XCTAssertEqual(map.target(forMood: "broken"), .unknown, "a mood naming a missing track changes nothing")
        XCTAssertEqual(map.target(forMood: "nope"), .unknown)
    }

    /// `make story-check` mirrors `target(forMood:)`; its package tests read the same cases.
    func testMoodMappingAgreesWithTheStoryCheckersCases() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Packages/StoryCheck/Tests/StoryCheckTests/Fixtures/music-moods.json")
        let fixture = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let shared = try MusicMap.decode(from: JSONSerialization.data(withJSONObject: XCTUnwrap(fixture["map"])))
        for (mood, outcome) in try XCTUnwrap(fixture["outcomes"] as? [String: String]) {
            let target: String
            switch shared.target(forMood: mood) {
            case .track: target = "track"
            case .silence: target = "silence"
            case .unknown: target = "unknown"
            }
            XCTAssertEqual(target, outcome, mood)
        }
    }

    func testEveryMoodAFixtureSceneUsesIsInTheTable() throws {
        let content = try StoryTestFixtures.content()
        let used = content.moodsUsed
        XCTAssertEqual(used, ["arrival", "meeting", "hush", "warmth"])
        XCTAssertEqual(content.unmappedMoods(in: map), [])

        let sparse = try MusicMap.decode(from: Data(#"{"schemaVersion":1,"provisional":true,"menuTargetLufs":-23,"areas":{},"fanfares":{},"unusedSources":[],"tracks":{}}"#.utf8))
        XCTAssertEqual(content.unmappedMoods(in: sparse), ["arrival", "hush", "meeting", "warmth"],
                       "only `silence` needs no table entry")
    }

    func testEveryTableEntryNamesAKnownTrackFileOrNull() {
        for (mood, entry) in map.storyMoods where mood != "broken" {
            if let file = entry.file {
                XCTAssertTrue(map.tracks.values.contains { $0.file == file }, "\(mood) names a missing track")
            }
        }
    }

    /// The shipped table and the shipped scenes, not the fixtures.
    func testEveryMoodABundledSceneUsesPlaysATrackOrIsDeliberatelySilent() throws {
        let shipped = try MusicMap.load()
        let moods = try XCTUnwrap(StoryContent.bundled()).moodsUsed
        XCTAssertFalse(moods.isEmpty)

        for mood in moods {
            var scheduler = MusicScheduler(map: shipped)
            _ = scheduler.setArea(.story, now: 0)
            _ = scheduler.tick(now: 10)
            _ = scheduler.setStoryMood(shipped.target(forMood: mood), now: 20)

            if mood == StoryMoodName.silence {
                XCTAssertEqual(shipped.target(forMood: mood), .silence)
                XCTAssertNil(scheduler.currentTrackKey)
            } else {
                guard case .track(let key) = shipped.target(forMood: mood) else {
                    XCTFail("\(mood) resolves to \(shipped.target(forMood: mood))")
                    continue
                }
                XCTAssertEqual(scheduler.currentTrackKey, key, mood)
                XCTAssertNotNil(shipped.tracks[key].flatMap { MusicLibrary.url(for: $0) }, "\(mood): file not in the bundle")
            }
        }
    }

    // MARK: Scheduler

    private func playingStory() -> MusicScheduler {
        var scheduler = MusicScheduler(map: map)
        _ = scheduler.setArea(.home, now: 0)
        _ = scheduler.setArea(.story, now: 10) // the screen wait is pending
        return scheduler
    }

    func testAMoodCrossfadesAtOnceWithoutTheScreenWait() {
        var scheduler = playingStory()
        XCTAssertEqual(scheduler.currentTrackKey, "t-home")
        XCTAssertNotNil(scheduler.pending)

        let actions = scheduler.setStoryMood(.track("t-arrive"), now: 10.1)

        XCTAssertEqual(scheduler.currentTrackKey, "t-arrive", "no dwell")
        XCTAssertNil(scheduler.pending)
        XCTAssertEqual(scheduler.committedArea, .story)
        XCTAssertEqual(actions.count, 2)
        guard case .fadeOut(_, let out) = actions[0], case .start(let key, _, _, _, let fadeIn, _) = actions[1] else {
            return XCTFail("expected a fade-out then a start: \(actions)")
        }
        XCTAssertEqual(out, 0.5)
        XCTAssertEqual(fadeIn, 0.5)
        XCTAssertEqual(key, "t-arrive")
    }

    func testAMoodChangeCrossfades() {
        var scheduler = playingStory()
        _ = scheduler.setStoryMood(.track("t-arrive"), now: 10.1)
        let actions = scheduler.setStoryMood(.track("t-meet"), now: 20)
        XCTAssertEqual(scheduler.currentTrackKey, "t-meet")
        XCTAssertEqual(actions.count, 2)
        XCTAssertTrue(scheduler.setStoryMood(.track("t-meet"), now: 21).isEmpty, "the same mood again changes nothing")
    }

    func testSilenceFadesOutOverHalfASecondAndStaysQuiet() {
        var scheduler = playingStory()
        _ = scheduler.setStoryMood(.track("t-arrive"), now: 10.1)

        let actions = scheduler.setStoryMood(.silence, now: 20)

        XCTAssertEqual(actions.count, 1)
        guard case .fadeOut(_, let duration) = actions[0] else { return XCTFail("expected a fade-out") }
        XCTAssertEqual(duration, 0.5)
        XCTAssertNil(scheduler.currentTrackKey)
        XCTAssertTrue(scheduler.tick(now: 60).isEmpty, "silence does not restart on its own")
        XCTAssertNil(scheduler.currentTrackKey)

        let back = scheduler.setStoryMood(.track("t-warm"), now: 70)
        XCTAssertEqual(back.count, 1, "nothing to fade out, just a start")
        XCTAssertEqual(scheduler.currentTrackKey, "t-warm")
    }

    func testNoMoodAndUnknownMoodsKeepTheTrack() {
        var scheduler = playingStory()
        _ = scheduler.setStoryMood(.track("t-arrive"), now: 10.1)
        XCTAssertTrue(scheduler.setStoryMood(.unknown, now: 20).isEmpty)
        XCTAssertEqual(scheduler.currentTrackKey, "t-arrive")
    }

    func testLeavingTheStoryClearsTheMoodSoTheNextVisitStartsFresh() {
        var scheduler = playingStory()
        _ = scheduler.setStoryMood(.silence, now: 11)
        XCTAssertNil(scheduler.currentTrackKey)

        _ = scheduler.setArea(.home, now: 30)
        XCTAssertNil(scheduler.storyMood)
        XCTAssertEqual(scheduler.currentTrackKey, "t-home", "home music comes back")

        _ = scheduler.setArea(.story, now: 40)
        _ = scheduler.tick(now: 42)
        XCTAssertEqual(scheduler.currentTrackKey, "t-area", "the story area's own track plays until a scene names a mood")
    }

    func testAMoodOutsideTheStoryWaitsForIt() {
        var scheduler = MusicScheduler(map: map)
        _ = scheduler.setArea(.home, now: 0)
        XCTAssertTrue(scheduler.setStoryMood(.track("t-warm"), now: 5).isEmpty)
        XCTAssertEqual(scheduler.currentTrackKey, "t-home")
    }

    func testResumingRestoresTheMoodThatShouldBePlaying() {
        var scheduler = playingStory()
        _ = scheduler.setStoryMood(.track("t-meet"), now: 11)
        _ = scheduler.suspend(now: 12, fade: 0.4)
        XCTAssertNil(scheduler.currentTrackKey)
        // A mood set while suspended is remembered too.
        _ = scheduler.setStoryMood(.track("t-warm"), now: 13)

        let actions = scheduler.resume(now: 20)

        XCTAssertEqual(scheduler.currentTrackKey, "t-warm")
        XCTAssertEqual(actions.count, 1)
    }

    // MARK: Director

    private func makeDirector(backend: FakeAudioBackend, now: @escaping () -> Double) -> AudioDirector {
        AudioDirector(
            preferences: InMemoryPreferences(), session: FakeAmbientSession(), backend: backend, map: map,
            clock: now, notificationCenter: NotificationCenter(), usesTimer: false, afterDelay: { _, _ in }
        )
    }

    func testTheDirectorPlaysAMoodAtOnceAndFadesToSilence() {
        let backend = FakeAudioBackend()
        var now = 0.0
        let director = makeDirector(backend: backend) { now }
        director.setArea(.home)
        director.refreshExternalAudio()
        now = 10
        director.setArea(.story)

        director.setStoryMood("arrival")
        XCTAssertEqual(director.snapshot.currentTrack, "t-arrive")
        XCTAssertEqual(backend.startedKeys, ["t-home", "t-arrive"])

        director.setStoryMood(nil)
        XCTAssertEqual(director.snapshot.currentTrack, "t-arrive", "no mood keeps the track")

        director.setStoryMood("silence")
        XCTAssertNil(director.snapshot.currentTrack)
        XCTAssertEqual(backend.log.last, "fadeOut \(MusicNode.b) 0.5")

        director.setStoryMood("broken")
        XCTAssertNil(director.snapshot.currentTrack, "an unknown mood changes nothing")
    }
}
