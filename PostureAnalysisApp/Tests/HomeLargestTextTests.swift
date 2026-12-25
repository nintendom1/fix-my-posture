import SwiftUI
import XCTest
@testable import PostureAnalysisApp

/// Home at the largest text size in a sideways foldable window. It once laid itself out for ever there: its column is
/// half the window, and the window was measured from Home's own size, which grew with the column.
final class HomeLargestTextTests: XCTestCase {
    @MainActor
    func testHomeSettlesAtTheLargestTextInASidewaysWindow() throws {
        let shapes = [("tall", DuoPostures.tall), ("flat", DuoPostures.flat), ("book", DuoPostures.book),
                      ("tent", DuoPostures.tentRight)]
        var state = TrainHomeFixtures.designWithToday
        state.story = StoryHomeState(cycle: 1, day: 3, filledDays: 2)
        for (name, posture) in shapes {
            let started = Date()
            _ = try SnapshotHost.render(
                ZStack {
                    HomeBackground()
                    TrainHomeScreen(state: state, send: { _ in })
                }
                .safeAreaPadding(posture.safeInsets)
                .windowChrome(posture.chrome),
                frameId: "home-largest-\(name)", testCase: self, size: posture.size,
                dynamicTypeSize: .accessibility5, motionPolicy: .reduced)
            XCTAssertLessThan(Date().timeIntervalSince(started), 20, name)
        }
    }
}
