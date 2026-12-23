import StoryProgress
import SwiftUI
import XCTest
@testable import PostureAnalysisApp

@MainActor
private final class FanfareRecorder: AudioDirecting {
    var fanfares: [MusicFanfare] = []
    func setArea(_ area: MusicArea) {}
    func setStoryMood(_ mood: String?) {}
    func play(_ cue: SynthCue) {}
    func playFanfare(_ fanfare: MusicFanfare) { fanfares.append(fanfare) }
    func preferencesChanged() {}
    var snapshot: AudioDirectorSnapshot {
        AudioDirectorSnapshot(currentTrack: nil, area: nil, level: 0, sessionCategory: "", silenceReasons: [],
                              isEngineRunning: false, isInWorkout: false, lastError: nil)
    }
}

/// The rating screen's reveal, words and layout. PNGs go to `build/agents/p14a/snapshots`.
@MainActor
final class StoryRatingViewTests: XCTestCase {
    private let screen = DesignWindow.fixedSize
    private let small = CGSize(width: 375, height: 667)

    /// The rating the package reports for an archived week.
    private func rating(score: Int, grade: String?) throws -> StoryWeekRating {
        let keys = (1...7).map { "2026-11-0\($0)" }
        let week = ArchivedCycle(number: 1, dayKeys: keys, creditedDayKeys: Array(keys.prefix(score)), score: score,
                                 grade: grade)
        return try XCTUnwrap(StoryProgress.weekRating(
            cycleNumber: 1, state: StoryState(archivedCycles: [week]), now: Date(timeIntervalSince1970: 1_800_000_000),
            calendar: Calendar(identifier: .gregorian), config: .placeholderDefault))
    }

    private let three = [
        StoryHighlight(exerciseID: "a", exerciseName: "Dumbbell Shoulder Press", setSummary: "20 lb × 10",
                       kind: .record),
        StoryHighlight(exerciseID: "b", exerciseName: "Plank Hold", setSummary: "45 s", kind: .record),
        StoryHighlight(exerciseID: "c", exerciseName: "Air Squat", setSummary: "12 reps", kind: .bestSet)
    ]

    private func render(_ rating: StoryWeekRating, _ highlights: [StoryHighlight], id: String, size: CGSize? = nil,
                        type: DynamicTypeSize = .large) throws -> SnapshotResult {
        let result = try SnapshotHost.render(
            StoryRatingView(rating: rating, highlights: highlights) {}
                .environment(\.reduceMotionRequest, true),
            frameId: id,
            testCase: self,
            size: size ?? screen,
            dynamicTypeSize: type,
            settleSeconds: type.isAccessibilitySize ? 0.6 : 0
        )
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("build/agents/p14a/snapshots", isDirectory: true)
            .writeSnapshot(result.drawn, name: id)
        return result
    }

    private func assertFits(_ result: SnapshotResult, width: CGFloat, ids: [String],
                            file: StaticString = #filePath, line: UInt = #line) throws {
        for id in ids {
            let frame = try XCTUnwrap(result.snapshotMeasuredAnchors[id], "no \(id)", file: file, line: line)
            XCTAssertGreaterThanOrEqual(frame.minX, 0, id, file: file, line: line)
            XCTAssertLessThanOrEqual(frame.maxX, width, id, file: file, line: line)
        }
    }

    private let allIDs = ["rating.dots", "rating.days", "rating.letter", "rating.row.0", "rating.row.1", "rating.row.2"]

    func testAFullWeekWithThreeHighlightsFitsTheStandardScreen() throws {
        let result = try render(rating(score: 7, grade: "S"), three, id: "rating-s-three")
        try assertFits(result, width: screen.width, ids: allIDs)
        let last = try XCTUnwrap(result.snapshotMeasuredAnchors["rating.row.2"])
        XCTAssertLessThanOrEqual(last.maxY, screen.height)
    }

    func testOneDayAndAPoorWeekShowTheirLetters() throws {
        let one = try render(rating(score: 1, grade: "C"), Array(three.prefix(1)), id: "rating-c-one")
        try assertFits(one, width: screen.width, ids: ["rating.dots", "rating.letter", "rating.row.0"])
        let poor = try render(rating(score: 1, grade: "D"), [], id: "rating-d-none")
        try assertFits(poor, width: screen.width, ids: ["rating.dots", "rating.letter"])
        XCTAssertNil(poor.snapshotMeasuredAnchors["rating.row.0"], "no highlights, no section")
    }

    func testTheSmallestPhoneFits() throws {
        let result = try render(rating(score: 5, grade: "A"), three, id: "rating-se", size: small)
        try assertFits(result, width: small.width, ids: allIDs)
    }

    func testTheLargestTextStaysWithinTheWidth() throws {
        let result = try render(rating(score: 5, grade: "A"), three, id: "rating-ax5", type: .accessibility5)
        try assertFits(result, width: screen.width, ids: ["rating.dots", "rating.days", "rating.letter"])
        let se = try render(rating(score: 5, grade: "A"), three, id: "rating-se-ax5", size: small,
                            type: .accessibility5)
        try assertFits(se, width: small.width, ids: ["rating.dots", "rating.days", "rating.letter"])
    }

    func testTheDotsAndTheLetterAndTheRowsRevealInTurnAndATapFinishes() {
        var reveal = StoryRatingReveal()
        for expected in 1...7 {
            reveal.step()
            XCTAssertEqual(reveal.dots, expected)
            XCTAssertFalse(reveal.showsLetter)
        }
        reveal.step()
        XCTAssertTrue(reveal.showsLetter)
        XCTAssertFalse(reveal.showsHighlights)
        reveal.step()
        XCTAssertTrue(reveal.isFinished)

        var tapped = StoryRatingReveal()
        XCTAssertFalse(tapped.tap(), "the first tap only finishes")
        XCTAssertTrue(tapped.isFinished)
        XCTAssertTrue(tapped.tap(), "the second continues")
    }

    func testTheGradeRevealStartsTheFanfareOnceInTurnAndAtOnce() throws {
        for instant in [true, false] {
            let audio = FanfareRecorder()
            _ = try SnapshotHost.render(
                StoryRatingView(rating: rating(score: 5, grade: "A"), highlights: three, audio: audio) {}
                    .environment(\.reduceMotionRequest, instant),
                frameId: "rating-fanfare-\(instant)", testCase: self,
                motionPolicy: instant ? .reduced : .full, settleSeconds: 6,
                until: { !audio.fanfares.isEmpty })
            XCTAssertEqual(audio.fanfares, [.gradeReveal], "instant: \(instant)")
        }
    }

    func testAWeekWithNoGradeStartsNoFanfare() throws {
        let audio = FanfareRecorder()
        _ = try SnapshotHost.render(
            StoryRatingView(rating: rating(score: 0, grade: nil), highlights: [], audio: audio) {}
                .environment(\.reduceMotionRequest, true),
            frameId: "rating-no-fanfare", testCase: self, motionPolicy: .reduced, settleSeconds: 1)
        XCTAssertEqual(audio.fanfares, [])
    }

    func testVoiceOverReadsOneSummaryWithNoPraise() throws {
        XCTAssertEqual(
            StoryRatingText.summary(try rating(score: 5, grade: "A"), highlights: Array(three.prefix(2))),
            "5 of 7 days. Grade A. Dumbbell Shoulder Press, 20 lb × 10, New record. Plank Hold, 45 s, New record")
        XCTAssertEqual(StoryRatingText.summary(try rating(score: 1, grade: "D"), highlights: []),
                       "1 of 7 days. Grade D")
    }

    func testDotsFollowTheDaysTrained() throws {
        var week = try rating(score: 2, grade: "B")
        week.creditedDayKeys = [week.dayKeys[1], week.dayKeys[6]]
        XCTAssertEqual(StoryRatingText.filledDots(week), [false, true, false, false, false, false, true])
        week.dayKeys = []
        XCTAssertEqual(StoryRatingText.filledDots(week), [true, true, false, false, false, false, false])
    }
}

private extension URL {
    @MainActor
    func writeSnapshot(_ image: UIImage?, name: String) {
        guard SnapshotHost.wantsPictures, let image else { return }
        try? FileManager.default.createDirectory(at: self, withIntermediateDirectories: true)
        try? image.pngData()?.write(to: appendingPathComponent("\(name).png"), options: .atomic)
    }
}
