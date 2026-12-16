import Foundation
import Observation

/// Decides whether the Home opening plays and tracks it until it settles.
///
/// The opening plays on a cold launch only. A tap skips it, a launch from a notification skips it, and the
/// bridge's `skipOpening` launch option starts it already settled. The adaptive invitation sheet waits for `onSettled`.
///
/// No code may read the music position to drive an animation, or the reverse (owner decision 2026-12-14, see
/// THIRD_PARTY_NOTICES.md). The opening is a pure function of the time since it began, drawn from
/// `OpeningTimeline.frame(at:)`; the music is never consulted.
@MainActor
@Observable
final class OpeningModel {
    enum Phase: Equatable {
        /// Waiting for the overlay to appear. Home's layers are held at their start.
        case pending
        case playing(start: Date)
        case settled
    }

    enum SettleReason: Equatable {
        case notPlayed
        case finished
        case tap
        case notification
    }

    private(set) var phase: Phase
    private(set) var settleReason: SettleReason?
    private var heldElapsed: Double?
    /// Runs once, when the opening settles for any reason (not when it never played).
    var onSettled: (() -> Void)?

    init(playsOnLaunch: Bool = true) {
        phase = playsOnLaunch ? .pending : .settled
        settleReason = playsOnLaunch ? nil : .notPlayed
    }

    var isActive: Bool { phase != .settled }

    /// Length of the opening, in seconds.
    static func duration(reduced: Bool) -> Double {
        reduced ? TimelineMath.reducedFadeDuration : OpeningTimeline.settledAt
    }

    /// The overlay is on screen: start the clock.
    func begin(now: Date) {
        guard phase == .pending else { return }
        phase = .playing(start: now)
    }

    /// Freezes the opening at `seconds`, so a snapshot or the bridge's `animation` command can draw any time exactly.
    func hold(at seconds: Double) {
        guard isActive else { return }
        heldElapsed = max(0, seconds)
        if phase == .pending { phase = .playing(start: Date()) }
    }

    func elapsed(at date: Date) -> Double {
        if let heldElapsed, isActive { return heldElapsed }
        switch phase {
        case .pending: return 0
        case .playing(let start): return max(0, date.timeIntervalSince(start))
        case .settled: return .infinity
        }
    }

    func frame(at date: Date, reduced: Bool) -> OpeningTimeline.Frame {
        OpeningTimeline.frame(at: min(elapsed(at: date), 1_000), reduced: reduced)
    }

    /// The state of one Home layer (0...6). Settled is the identity.
    func layer(_ index: Int, at date: Date, reduced: Bool) -> OpeningTimeline.Layer {
        guard isActive else { return OpeningTimeline.Layer(opacity: 1, xOffset: 0, blur: 0) }
        let layers = frame(at: date, reduced: reduced).layers
        return layers.indices.contains(index) ? layers[index] : OpeningTimeline.Layer(opacity: 1, xOffset: 0, blur: 0)
    }

    func finish() { settle(.finished) }

    /// A tap on the opening.
    func skip() { settle(.tap) }

    /// A notification launched or opened the app, so the user is here for a reason.
    func skipForNotification() { settle(.notification) }

    private func settle(_ reason: SettleReason) {
        guard isActive else { return }
        phase = .settled
        settleReason = reason
        let callback = onSettled
        callback?()
    }
}
