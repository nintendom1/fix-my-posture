import StoryProgress
import XCTest
@testable import PostureAnalysisApp

final class WeeklyHighlightsTests: XCTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    /// Noon, `day` days after the week's first day (negative is earlier).
    private func date(_ day: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: 9 + day, hour: hour))!
    }

    private func record(_ day: Int, _ exercise: String, _ sets: [RecordedSet], name: String? = nil) -> WorkoutRecord {
        WorkoutRecord(startedAt: date(day), endedAt: date(day, hour: 13), planName: nil, entries: [
            WorkoutRecordEntry(exerciseID: ExerciseID(rawValue: exercise), name: name ?? exercise,
                               outcome: nil, sets: sets)
        ])
    }

    private func lb(_ pounds: Double, _ reps: Int) -> RecordedSet {
        RecordedSet(reps: reps, weight: .mass(pounds, .pounds))
    }

    private func compute(_ history: [WorkoutRecord]) -> [StoryHighlight] {
        WeeklyHighlights.compute(history: history, weekStart: date(0, hour: 0), weekEnd: date(7, hour: 0),
                                 calendar: calendar)
    }

    func testRecordsComeFirstRankedByPercentageGained() {
        let highlights = compute([
            record(-3, "press", [lb(20, 8)]),
            record(-3, "curl", [lb(10, 8)]),
            record(-3, "row", [lb(30, 8)]),
            record(1, "press", [lb(22, 8)]),
            record(2, "curl", [lb(15, 6)]),
            record(3, "row", [lb(30, 8)])
        ])
        XCTAssertEqual(highlights.map(\.exerciseID), ["curl", "press", "row"])
        XCTAssertEqual(highlights.map(\.kind), [.record, .record, .bestSet])
        XCTAssertEqual(highlights.map(\.setSummary), ["15 lb × 6", "22 lb × 8", "30 lb × 8"])
    }

    func testMoreRepsAtTheSameWeightAndALongerHoldAreRecords() {
        let highlights = compute([
            record(-2, "press", [lb(20, 8)]),
            record(-2, "plank", [RecordedSet(reps: 0, seconds: 30)]),
            record(-2, "squat", [RecordedSet(reps: 10)]),
            record(0, "press", [lb(20, 10)]),
            record(0, "plank", [RecordedSet(reps: 0, seconds: 45)]),
            record(0, "squat", [RecordedSet(reps: 11)])
        ])
        XCTAssertEqual(highlights.map(\.setSummary), ["45 s", "20 lb × 10", "11 reps"])
        XCTAssertEqual(highlights.map(\.kind), [.record, .record, .record])
    }

    func testMoreRepsAtALighterNewWeightAndATieAreNotRecords() {
        let highlights = compute([
            record(-2, "press", [lb(20, 8)]),
            record(-2, "squat", [RecordedSet(reps: 10)]),
            record(0, "press", [lb(15, 12)]),
            record(0, "squat", [RecordedSet(reps: 10)])
        ])
        XCTAssertEqual(highlights.map(\.kind), [.bestSet, .bestSet])
    }

    func testARecordBeatsEveryEarlierSetNotOnlyTheLast() {
        let highlights = compute([
            record(-9, "press", [lb(30, 5)]),
            record(-2, "press", [lb(20, 5)]),
            record(0, "press", [lb(25, 5)])
        ])
        XCTAssertEqual(highlights.map(\.kind), [.bestSet])
    }

    func testBestSetsRankByClosenessToTheAllTimeBest() {
        let highlights = compute([
            record(-5, "a", [lb(40, 8)]),
            record(-5, "b", [lb(40, 8)]),
            record(0, "a", [lb(20, 8)]),
            record(0, "b", [lb(38, 8)])
        ])
        XCTAssertEqual(highlights.map(\.exerciseID), ["b", "a"])
    }

    func testAFirstEverExerciseIsABestSetWithItsStrongestSetAndOnePerExercise() {
        let highlights = compute([
            record(0, "press", [lb(20, 8), lb(25, 6)]),
            record(2, "press", [lb(25, 7)])
        ])
        XCTAssertEqual(highlights, [StoryHighlight(exerciseID: "press", exerciseName: "press",
                                                   setSummary: "25 lb × 7", kind: .bestSet)])
    }

    func testAtMostThreeAndNoneForAnEmptyWeek() {
        let four = ["a", "b", "c", "d"].map { record(0, $0, [lb(10, 8)]) }
        XCTAssertEqual(compute(four).count, 3)
        XCTAssertEqual(compute([]), [])
        XCTAssertEqual(compute([record(0, "a", [])]), [])
    }

    func testOnlyThatWeeksSetsCountByTheirStartDay() {
        let lateStart = WorkoutRecord(startedAt: date(6, hour: 23), endedAt: date(7, hour: 1), planName: nil, entries: [
            WorkoutRecordEntry(exerciseID: ExerciseID(rawValue: "late"), name: "late", outcome: nil, sets: [lb(5, 5)])
        ])
        let highlights = compute([
            record(-1, "before", [lb(50, 8)]),
            record(7, "after", [lb(50, 8)]),
            lateStart
        ])
        XCTAssertEqual(highlights.map(\.exerciseID), ["late"])
    }

    func testALaterWorkoutDoesNotChangeAWeeksHighlights() {
        let week = [record(-5, "press", [lb(20, 8)]), record(0, "press", [lb(22, 8)])]
        XCTAssertEqual(compute(week + [record(9, "press", [lb(60, 8)])]), compute(week))
    }

    func testTheNameDropsThePlanPrefix() {
        let highlights = compute([record(0, "press", [lb(20, 8)], name: "Bonus: Shoulder Press")])
        XCTAssertEqual(highlights.first?.exerciseName, "Shoulder Press")
    }
}
