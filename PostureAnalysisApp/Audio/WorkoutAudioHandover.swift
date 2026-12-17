import Foundation

/// The bookkeeping behind `AudioDirector`'s workout handover: how many workouts are open, and the one fade, stop and
/// deactivation they all wait on. The director supplies what silencing and releasing the audio actually do.
@MainActor
final class WorkoutHandoverCoordinator {
    /// One workout handover: every `begin` caller waits on the same stop and deactivation.
    private final class Handover {
        var completions: [@MainActor () -> Void] = []
        var isFinished = false
    }

    /// Runs `work` after the delay.
    private let afterDelay: (Double, @escaping @MainActor () -> Void) -> Void
    private var workoutDepth = 0
    private var handoverToken = 0
    private var handover: Handover?

    init(afterDelay: @escaping (Double, @escaping @MainActor () -> Void) -> Void) {
        self.afterDelay = afterDelay
    }

    /// Opens a workout. The first one runs `fadeOut` (true when something is fading), then `release` once the fade
    /// is over, then every waiting `completion`.
    func begin(fadeOut: () -> Bool,
               release: @escaping @MainActor () -> Void,
               completion: @escaping @MainActor () -> Void) {
        workoutDepth += 1
        guard workoutDepth == 1 else {
            // A later workout waits for the same stop and deactivation as the first.
            if let handover, !handover.isFinished {
                handover.completions.append(completion)
            } else {
                completion()
            }
            return
        }
        let handover = Handover()
        handover.completions = [completion]
        self.handover = handover
        handoverToken += 1
        let token = handoverToken
        let fading = fadeOut()
        let finish: @MainActor () -> Void = { [weak self] in
            if let self, token == self.handoverToken, self.workoutDepth > 0 {
                release()
            }
            // Whether or not the workout is still open, everyone who asked for this handover is released together.
            handover.isFinished = true
            let waiting = handover.completions
            handover.completions = []
            waiting.forEach { $0() }
        }
        if fading {
            afterDelay(MusicTiming.workoutFade, finish)
        } else {
            finish()
        }
    }

    /// Closes a workout. True when none is left open.
    func end() -> Bool {
        workoutDepth = max(0, workoutDepth - 1)
        guard workoutDepth == 0 else { return false }
        handoverToken += 1
        return true
    }
}
