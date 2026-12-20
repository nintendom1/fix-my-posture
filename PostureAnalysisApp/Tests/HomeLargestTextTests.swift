import SwiftUI
import XCTest
@testable import PostureAnalysisApp

/// Home at the largest text size in a sideways foldable window. It once laid itself out for ever there: its column is
/// half the window, and the window was measured from Home's own size, which grew with the column.
final class HomeLargestTextTests: XCTestCase {
    @MainActor
    func testHomeSettlesAtTheLargestTextInASidewaysWindow() throws {
        let shapes: [(String, WindowShape, CGSize)] = [
            ("tall", .tall, CGSize(width: 669, height: 951)),
            ("flat", .wide(gutter: nil), CGSize(width: 951, height: 669)),
            ("book", .wide(gutter: CGRect(x: 455.5, y: 0, width: 40, height: 669)), CGSize(width: 951, height: 669)),
            ("tent", .shortWide, CGSize(width: 678, height: 466))
        ]
        var state = TrainHomeFixtures.designWithToday
        state.story = StoryHomeState(cycle: 1, day: 3, filledDays: 2)
        for (name, shape, size) in shapes {
            let insets = shape == .tall ? EdgeInsets(top: 82, leading: 0, bottom: 34, trailing: 0)
                : EdgeInsets(top: 0, leading: 0, bottom: 34, trailing: 84)
            let started = Date()
            _ = try SnapshotHost.render(
                ZStack {
                    HomeBackground()
                    TrainHomeScreen(state: state, send: { _ in })
                }
                .safeAreaPadding(insets)
                .environment(\.windowShape, shape),
                frameId: "home-largest-\(name)", testCase: self, size: size,
                dynamicTypeSize: .accessibility5, motionPolicy: .reduced)
            XCTAssertLessThan(Date().timeIntervalSince(started), 20, name)
        }
    }
}
