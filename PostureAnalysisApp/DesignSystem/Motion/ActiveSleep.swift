import os
import SwiftUI
import UIKit

/// Whether the app is active, and how long it has not been. Story timing and idle animations count only active time,
/// so they freeze under Control Center, the app switcher, Siri or a permission prompt and then carry on.
///
/// Read `AppActivity.shared` where the time is needed: a running task keeps the `scenePhase` it captured, this does not.
@MainActor
@Observable
final class AppActivity {
    static let shared: AppActivity = {
        let activity = AppActivity(isActive: UIApplication.shared.applicationState == .active)
        activity.observe(.default)
        return activity
    }()

    private(set) var isActive = true
    /// The paused total, also readable off the main actor, where animations are evaluated.
    let pauseClock: PauseClock
    private var pauses: [(from: Date, to: Date?)] = []
    private let now: () -> Date

    init(isActive: Bool = true, now: @escaping @Sendable () -> Date = { Date() }) {
        self.now = now
        pauseClock = PauseClock(now: now)
        setActive(isActive)
    }

    func observe(_ center: NotificationCenter) {
        let changes = [(UIApplication.willResignActiveNotification, false),
                       (UIApplication.didBecomeActiveNotification, true)]
        for (name, active) in changes {
            _ = center.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in
                MainActor.assumeIsolated { self?.setActive(active) }
            }
        }
    }

    func setActive(_ active: Bool) {
        guard active != isActive else { return }
        isActive = active
        if active {
            pauses[pauses.count - 1].to = now()
        } else {
            pauses.append((now(), nil))
        }
        pauseClock.setActive(active)
    }

    var currentDate: Date { now() }

    /// The seconds from `start` to `date` (now when nil) during which the app was active.
    func activeElapsed(since start: Date, at date: Date? = nil) -> Double {
        let end = date ?? now()
        let paused = pauses.reduce(0.0) { total, pause in
            total + max(0, min(end, pause.to ?? end).timeIntervalSince(max(start, pause.from)))
        }
        return end.timeIntervalSince(start) - paused
    }

    /// `date` moved back by the pauses since `start`, for a timeline that began then and takes dates.
    func activeDate(_ date: Date, since start: Date) -> Date {
        start.addingTimeInterval(activeElapsed(since: start, at: date))
    }
}

/// Seconds the app has spent inactive, safe to read from any thread.
final class PauseClock: Sendable, Hashable {
    private struct State { var total = 0.0; var since: Date? }

    private let state = OSAllocatedUnfairLock(initialState: State())
    private let now: @Sendable () -> Date

    init(now: @escaping @Sendable () -> Date) { self.now = now }

    var pausedSeconds: Double {
        let date = now()
        return state.withLock { $0.total + ($0.since.map { date.timeIntervalSince($0) } ?? 0) }
    }

    fileprivate func setActive(_ active: Bool) {
        let date = now()
        state.withLock {
            if active, let since = $0.since {
                $0.total += date.timeIntervalSince(since)
                $0.since = nil
            } else if !active, $0.since == nil {
                $0.since = date
            }
        }
    }

    static func == (lhs: PauseClock, rhs: PauseClock) -> Bool { lhs === rhs }
    func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}

/// Waits for time that only passes while the app is active, so story timing freezes under Control Center.
enum ActiveSleep {
    /// How often a wait looks again while the app is inactive.
    static let inactivePollSeconds = 0.1

    /// Returns once `seconds` of active time have passed, never while inactive. Throws when the task is cancelled.
    @MainActor
    static func sleep(
        seconds: Double,
        activity: AppActivity? = nil,
        pause: (Double) async throws -> Void = { try await Task.sleep(nanoseconds: UInt64($0 * 1_000_000_000)) }
    ) async throws {
        let activity = activity ?? .shared
        let start = activity.currentDate
        var wait = max(0, seconds)
        while true {
            try await pause(wait)
            try Task.checkCancellation()
            let remaining = seconds - activity.activeElapsed(since: start)
            if activity.isActive, remaining <= 0 { return }
            wait = activity.isActive ? remaining : inactivePollSeconds
        }
    }
}

extension Animation {
    /// The same animation, held where it is while the app is inactive.
    @MainActor
    var freezingWhenInactive: Animation {
        Animation(InactiveFreezingAnimation(base: self, clock: AppActivity.shared.pauseClock))
    }
}

private struct InactiveFreezingAnimation: CustomAnimation {
    let base: Animation
    let clock: PauseClock

    private struct PausedAtStart: AnimationStateKey {
        static var defaultValue: Double? { nil }
    }

    func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
        let paused = clock.pausedSeconds
        let atStart = context.state[PausedAtStart.self] ?? paused
        context.state[PausedAtStart.self] = atStart
        return base.animate(value: value, time: max(0, time - (paused - atStart)), context: &context)
    }
}
