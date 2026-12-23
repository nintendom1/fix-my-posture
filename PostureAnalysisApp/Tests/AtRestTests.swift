import SwiftUI
import UIKit
import XCTest
@testable import PostureAnalysisApp

/// A screen that never stops must fail the test that waits for it. Were the wait only to end, a test could measure a
/// layout on its way and pass.
@MainActor
final class AtRestTests: XCTestCase {
    /// Its width follows the clock, so its anchor's frame is another one on every frame.
    private struct Restless: View {
        var body: some View {
            TimelineView(.animation) { timeline in
                Color.red
                    .frame(width: 100 + 50 * sin(timeline.date.timeIntervalSinceReferenceDate * 9), height: 40)
                    .designAnchor("fixture.restless")
            }
        }
    }

    /// Still until it is loaded. Then its width follows the clock, for a while or for ever.
    @Observable @MainActor
    final class Loading {
        var loadedAt: Date?
        let stops: Bool
        init(stops: Bool) { self.stops = stops }
    }

    private struct LoadsLater: View {
        let loading: Loading

        var body: some View {
            TimelineView(.animation) { timeline in
                Color.red.frame(width: width(at: timeline.date), height: 40).designAnchor("fixture.loaded")
            }
        }

        private func width(at date: Date) -> CGFloat {
            guard let loadedAt = loading.loadedAt else { return 50 }
            let time = date.timeIntervalSince(loadedAt)
            return loading.stops && time > 0.3 ? 200 : 100 + 40 * sin(time * 9)
        }
    }

    override func setUp() async throws { AtRest.limit = 0.5 }
    override func tearDown() async throws { AtRest.limit = AtRest.usualLimit }

    /// Fails when `body` does not fail, or fails with something else.
    private func expectFailure(_ message: String, _ body: () throws -> Void) {
        let options = XCTExpectedFailure.Options()
        options.issueMatcher = { $0.compactDescription.contains(message) }
        XCTExpectFailure("it never stops", options: options) { try? body() }
    }

    func testALayoutThatNeverSettlesFailsItsTest() {
        expectFailure("the layout to settle: fixture.restless still changes") {
            _ = try SnapshotHost.render(Restless(), frameId: "restless", testCase: self)
        }
        // As the audit's matrix opens it, short and deep.
        expectFailure("the layout to settle: fixture.restless still changes") {
            SnapshotHost.open(Restless(), chrome: DuoPostureFixtures.duo.first?.chrome).close()
        }
    }

    func testSomethingThatNeverHappensFailsItsTest() {
        expectFailure("for what the screen starts by itself") {
            _ = try SnapshotHost.render(Color.red, frameId: "waiting", testCase: self, until: { false })
        }
    }

    /// The condition is met by the load itself, so everything the load changes comes after it.
    func testWhatAMetConditionBringsIsLaidOutBeforeItIsMeasured() throws {
        let endless = Loading(stops: false)
        expectFailure("the layout to settle: fixture.loaded still changes") {
            _ = try SnapshotHost.render(LoadsLater(loading: endless), frameId: "endless", testCase: self, until: {
                endless.loadedAt = Date()
                return true
            })
        }
        AtRest.limit = AtRest.usualLimit
        let loading = Loading(stops: true)
        let result = try SnapshotHost.render(LoadsLater(loading: loading), frameId: "loaded", testCase: self, until: {
            loading.loadedAt = Date()
            return true
        })
        XCTAssertEqual(try XCTUnwrap(result.anchors["fixture.loaded"]).width, 200, accuracy: 0.5)
    }

    func testAWindowThatNeverStopsMovingFailsItsTest() throws {
        let window = DesignWindow(size: DesignWindow.fixedSize, safeArea: nil)
        window.rootViewController = UIViewController()
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        let dot = CALayer()
        dot.frame = CGRect(x: 0, y: 100, width: 60, height: 60)
        window.layer.addSublayer(dot)
        let slide = CABasicAnimation(keyPath: "position.x")
        slide.toValue = 400
        slide.duration = 7
        slide.repeatCount = .infinity
        dot.add(slide, forKey: "slide")
        expectFailure("something on it still moves") { AtRest.wait(for: window) }
        dot.removeAllAnimations()
        AtRest.wait(for: window)
    }
}
