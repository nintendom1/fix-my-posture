import SwiftUI
import UIKit
import XCTest
@testable import PostureAnalysisApp

/// "Workout complete" on a half-open Duo. Numbers are from the posture table: laptop 669x951 with the fold at
/// (0, 455.5, 669, 40), safe top 82 and bottom 34; book 951x669 with the fold at (455.5, 0, 40, 669) and a dock strip
/// of 84 on the right. PNGs go to `build/design/duo`.
@MainActor
final class WorkoutCompleteLayoutTests: XCTestCase {
    private let upright = CGSize(width: 669, height: 951)
    private let sideways = CGSize(width: 951, height: 669)
    private let fold = CGRect(x: 0, y: 455.5, width: 669, height: 40)
    private let gutter = CGRect(x: 455.5, y: 0, width: 40, height: 669)
    /// The laptop window inside its safe area, and the book's.
    private let laptopFrame = CGRect(x: 0, y: 82, width: 669, height: 835)
    private let bookFrame = CGRect(x: 0, y: 0, width: 867, height: 635)

    /// The split pages' Close stands alone, so it is a full 44 pt target.
    func testSplitCloseIsAFullTarget() {
        let cases: [(CGSize, WindowShape)] = [
            (CGSize(width: 594, height: 432), .shortWide),
            (CGSize(width: 867, height: 635), .wide(gutter: CGRect(x: 455.5, y: 0, width: 40, height: 669))),
            (CGSize(width: 669, height: 835), .laptop(fold: CGRect(x: 0, y: 455.5, width: 669, height: 40)))
        ]
        for (size, shape) in cases {
            let layout = WorkoutCompleteLayout.make(frame: CGRect(origin: .zero, size: size), shape: shape,
                                                    rowCount: 3, offersHistory: true)
            XCTAssertEqual(layout.close.size, CGSize(width: 44, height: 44))
            XCTAssertFalse(layout.close.intersects(layout.done))
            XCTAssertFalse(layout.close.intersects(layout.results))
        }
    }

    func testOrdinaryShapesKeepTodaysPage() {
        let frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        for shape in [WindowShape.phone, .short, .tall, .wide(gutter: nil)] {
            let layout = WorkoutCompleteLayout.make(frame: frame, shape: shape, rowCount: 4, offersHistory: true)
            XCTAssertFalse(layout.isSplit)
            XCTAssertEqual(layout.results, CGRect(x: 0, y: 0, width: 393, height: 852))
            XCTAssertEqual(layout.checkSize, 120)
        }
    }

    func testLaptopPutsResultsAboveTheFoldAndTheButtonsBelow() {
        let layout = WorkoutCompleteLayout.make(frame: laptopFrame, shape: .laptop(fold: fold), rowCount: 2,
                                                offersHistory: true)
        XCTAssertTrue(layout.isSplit)
        // Window y: results end 20 above the fold (455.5 - 20 = 435.5); buttons start 20 below it (495.5 + 20).
        XCTAssertEqual(laptopFrame.minY + layout.results.maxY, 435.5, accuracy: 0.01)
        XCTAssertEqual(layout.results.minY, 0)
        XCTAssertEqual(laptopFrame.minY + layout.close.minY, 515.5, accuracy: 0.01)
        XCTAssertGreaterThanOrEqual(laptopFrame.minY + layout.done.minY, 515.5 + 48)
        XCTAssertGreaterThan(layout.done.height, layout.history.height, "Done is the bigger button")
        XCTAssertEqual(layout.history.minY - layout.done.maxY, 14, accuracy: 0.01)
        XCTAssertLessThanOrEqual(layout.history.maxY, laptopFrame.height)
        XCTAssertGreaterThan(layout.done.width, 600, "wide, not a phone-sized button")
        XCTAssertGreaterThan(layout.results.minX, 62, "right of the camera cutout")
        XCTAssertLessThanOrEqual(layout.results.width, 520)
    }

    func testTheCheckMarkShrinksBeforeAnythingScrolls() {
        XCTAssertEqual(WorkoutCompleteLayout.checkSize(forHeight: 353.5, rowCount: 2), 59.5)
        XCTAssertEqual(WorkoutCompleteLayout.checkSize(forHeight: 353.5, rowCount: 8), 48, "smallest, then scroll")
        XCTAssertEqual(WorkoutCompleteLayout.checkSize(forHeight: 400, rowCount: 1), 120)
        XCTAssertEqual(WorkoutCompleteLayout.checkSize(forHeight: 900, rowCount: 1), 120)
    }

    func testBookPutsResultsRightOfTheFoldAndTheButtonsLeft() {
        let layout = WorkoutCompleteLayout.make(frame: bookFrame, shape: .wide(gutter: gutter), rowCount: 2,
                                                offersHistory: true)
        XCTAssertTrue(layout.isSplit)
        XCTAssertGreaterThanOrEqual(layout.results.minX, 475.5, "20 right of the fold")
        XCTAssertLessThanOrEqual(layout.results.maxX, 867, "left of the dock strip")
        XCTAssertLessThanOrEqual(layout.done.maxX, 435.5, "20 left of the fold")
        XCTAssertGreaterThanOrEqual(layout.done.minY, 62, "below the camera cutout")
        XCTAssertGreaterThan(layout.done.height, layout.history.height)
    }

    func testWithoutHistoryDoneFillsTheSpace() {
        let layout = WorkoutCompleteLayout.make(frame: laptopFrame, shape: .laptop(fold: fold), rowCount: 2,
                                                offersHistory: false)
        XCTAssertEqual(layout.history, .zero)
        XCTAssertEqual(layout.done.maxY, laptopFrame.height - 12, accuracy: 0.01)
        XCTAssertEqual(layout.done.height, laptopFrame.height - 12 - (fold.maxY + 20 - 82) - 48, accuracy: 0.01)
    }

    // MARK: Pictures

    private func record(exercises count: Int) -> WorkoutRecord {
        let base = WorkoutCompleteFixtures.record
        let names = ["Shoulder Press", "Hammer Curl", "Dumbbell Row", "Air Squat"]
        let ids: [ExerciseID] = [.shoulderPress, .hammerCurl, .dumbbellRow, .airSquat]
        let entries = (0..<count).map { index in
            WorkoutRecordEntry(exerciseID: ids[index % 4], name: names[index % 4] + (index >= 4 ? " \(index)" : ""),
                               outcome: nil, sets: [RecordedSet(reps: 10, side: nil, weight: nil)])
        }
        return WorkoutRecord(startedAt: base.startedAt, endedAt: base.endedAt, planName: "Upper Body", entries: entries)
    }

    private func render(_ name: String, shape: WindowShape, size: CGSize, insets: EdgeInsets, exercises: Int,
                        router: AppRouter? = nil) throws -> SnapshotResult {
        let model = WorkoutCompleteViewModel(record: record(exercises: exercises), router: router ?? AppRouter())
        let result = try SnapshotHost.render(
            WorkoutCompleteScreen(viewModel: model, onDone: {})
                .safeAreaPadding(.top, insets.top)
                .safeAreaPadding(.bottom, insets.bottom)
                .safeAreaPadding(.trailing, insets.trailing)
                .ignoresSafeArea()
                .environment(\.windowShape, shape),
            frameId: "duo-complete-\(name)", testCase: self, size: size, colorScheme: .light)
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("build/design/duo", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try? result.image.pngData()?.write(to: url.appendingPathComponent("complete-\(name).png"), options: .atomic)
        return result
    }

    func testEachShapeDrawsAndKeepsClearOfTheFold() throws {
        let side = EdgeInsets(top: 0, leading: 0, bottom: 34, trailing: 84)
        let laptopInsets = EdgeInsets(top: 82, leading: 0, bottom: 34, trailing: 0)
        let laptop = try render("laptop", shape: .laptop(fold: fold), size: upright, insets: laptopInsets, exercises: 2)
        for id in ["complete.check", "complete.title", "complete.stats", "complete.exercises"] {
            let frame = try XCTUnwrap(laptop.snapshotMeasuredAnchors[id], id)
            XCTAssertLessThanOrEqual(frame.maxY, 435.5 + 0.5, "\(id) ends above the fold")
            XCTAssertGreaterThanOrEqual(frame.minY, 82, "\(id) is below the top inset")
        }
        for id in ["complete.done", "complete.history", "complete.close"] {
            let frame = try XCTUnwrap(laptop.snapshotMeasuredAnchors[id], id)
            XCTAssertGreaterThanOrEqual(frame.minY, 515.5 - 0.5, "\(id) starts below the fold")
        }

        let book = try render("book", shape: .wide(gutter: gutter), size: sideways, insets: side, exercises: 2)
        for id in ["complete.title", "complete.stats", "complete.exercises"] {
            let frame = try XCTUnwrap(book.snapshotMeasuredAnchors[id], id)
            XCTAssertGreaterThanOrEqual(frame.minX, 475.5 - 0.5, id)
            XCTAssertLessThanOrEqual(frame.maxX, 867, id)
        }
        let done = try XCTUnwrap(book.snapshotMeasuredAnchors["complete.done"])
        XCTAssertLessThanOrEqual(done.maxX, 435.5 + 0.5)

        _ = try render("short", shape: .short, size: CGSize(width: 466, height: 678), insets: side, exercises: 2)
        _ = try render("tall", shape: .tall, size: upright, insets: EdgeInsets(top: 82, leading: 0, bottom: 34, trailing: 0),
                       exercises: 2)
        _ = try render("wide", shape: .wide(gutter: nil), size: sideways, insets: side, exercises: 2)
        let long = try render("laptop-long", shape: .laptop(fold: fold), size: upright, insets: laptopInsets,
                              exercises: 8)
        let done8 = try XCTUnwrap(long.snapshotMeasuredAnchors["complete.done"])
        XCTAssertGreaterThanOrEqual(done8.minY, 515.5 - 0.5, "Done stays reachable under a long list")
    }

    func testStoryWorkoutHasNoHistoryButtonAndDoneFills() throws {
        let router = AppRouter()
        router.openStory()
        let result = try render("laptop-nohistory", shape: .laptop(fold: fold), size: upright,
                                insets: EdgeInsets(top: 82, leading: 0, bottom: 34, trailing: 0), exercises: 2,
                                router: router)
        XCTAssertNil(result.snapshotMeasuredAnchors["complete.history"])
        XCTAssertNotNil(result.snapshotMeasuredAnchors["complete.done"])
    }
}
