import UIKit
import XCTest
@testable import PostureAnalysisApp

@MainActor
final class ActiveSleepTests: XCTestCase {
    private final class Clock: @unchecked Sendable {
        var seconds = 1_000.0
        var date: Date { Date(timeIntervalSinceReferenceDate: seconds) }
    }

    private let clock = Clock()

    private func makeActivity(isActive: Bool = true) -> AppActivity {
        let clock = clock
        return AppActivity(isActive: isActive, now: { clock.date })
    }

    /// Runs a sleep on the fake clock. `onPause` sees each wait (by number) before the time passes.
    private func sleep(_ seconds: Double, _ activity: AppActivity,
                       onPause: (Int) -> Void = { _ in }) async throws -> [Double] {
        var waits: [Double] = []
        try await ActiveSleep.sleep(seconds: seconds, activity: activity) { wait in
            onPause(waits.count)
            waits.append(wait)
            self.clock.seconds += wait
            XCTAssertLessThan(waits.count, 100)
        }
        return waits
    }

    func testAnUninterruptedSleepWaitsOnce() async throws {
        let waits = try await sleep(2, makeActivity())
        XCTAssertEqual(waits, [2])
    }

    func testInactiveTimeDoesNotCount() async throws {
        let activity = makeActivity()
        let start = clock.seconds
        // Inactive half a second in, and back five seconds later.
        let waits = try await sleep(2, activity) { index in
            if index == 0 {
                self.clock.seconds += 0.5
                activity.setActive(false)
                self.clock.seconds -= 0.5
            }
            if index == 1 {
                self.clock.seconds += 5
                activity.setActive(true)
            }
        }
        XCTAssertEqual(activity.activeElapsed(since: Date(timeIntervalSinceReferenceDate: start)), 2, accuracy: 1e-6)
        XCTAssertGreaterThan(waits.count, 1)
    }

    func testDoesNotReturnWhileInactiveEvenWithNothingLeftToWait() async throws {
        let activity = makeActivity(isActive: false)
        let waits = try await sleep(0, activity) { index in
            if index == 3 { activity.setActive(true) }
        }
        XCTAssertEqual(waits.count, 4)
        XCTAssertTrue(activity.isActive)
    }

    func testTimeExactlyAtTheBoundaryIsEnoughAndJustShortIsNot() async throws {
        let exact = try await sleep(1, makeActivity())
        XCTAssertEqual(exact.count, 1)

        var waits: [Double] = []
        try await ActiveSleep.sleep(seconds: 1, activity: makeActivity()) { wait in
            waits.append(wait)
            self.clock.seconds += waits.count == 1 ? wait - 0.25 : wait
        }
        XCTAssertEqual(waits, [1, 0.25])
    }

    func testCancellationThrowsWhileInactive() async {
        let activity = makeActivity(isActive: false)
        let task = Task { @MainActor in
            try await ActiveSleep.sleep(seconds: 1, activity: activity)
        }
        await Task.yield()
        task.cancel()
        do {
            try await task.value
            XCTFail("Expected cancellation")
        } catch {
            XCTAssertTrue(error is CancellationError)
        }
    }

    func testElapsedAndDatesLeaveOutOnlyThePausesAfterTheStart() {
        let activity = makeActivity()
        activity.setActive(false)
        clock.seconds += 10
        activity.setActive(true)
        let start = clock.date
        clock.seconds += 2
        activity.setActive(false)
        clock.seconds += 7

        XCTAssertEqual(activity.activeElapsed(since: start), 2, accuracy: 1e-6)
        XCTAssertEqual(activity.activeDate(clock.date, since: start).timeIntervalSince(start), 2, accuracy: 1e-6)
        XCTAssertEqual(activity.pauseClock.pausedSeconds, 17, accuracy: 1e-6)
        // A date before the pause is untouched by it.
        XCTAssertEqual(activity.activeElapsed(since: start, at: start.addingTimeInterval(1)), 1, accuracy: 1e-6)
    }

    func testFollowsTheApplicationNotifications() {
        let activity = makeActivity()
        let center = NotificationCenter()
        activity.observe(center)

        center.post(name: UIApplication.willResignActiveNotification, object: nil)
        XCTAssertFalse(activity.isActive)
        center.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        XCTAssertTrue(activity.isActive)
    }
}
