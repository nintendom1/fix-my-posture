import Foundation

/// Hands the workout's end to the director exactly once, however many times or from wherever it is fired.
@MainActor
private final class HandoverEnd {
    private var action: (() -> Void)?
    init(_ action: @escaping () -> Void) { self.action = action }
    func fireOnce() {
        let run = action
        action = nil
        run?()
    }
}

/// Wraps the workout audio session so the director gives up the audio session first and takes it back last.
///
/// The first call of a workout is `configureBaseCategory()`. It waits until music has faded out (0.4 s) and the
/// engine has stopped, then forwards to the real session. Calls made meanwhile are held and replayed in order, so the
/// real session sees exactly the sequence it always did, only a moment later. `deactivate` forwards, and once the
/// session has released, tells the director the workout is over.
///
/// From `deactivate` until the next call that starts audio, calls that only release it go nowhere: the workout screen
/// tears down more than once, and a late release would take the session away from the app's music again.
@MainActor
final class DirectedWorkoutAudioSession: AudioSessionControlling {
    private let owner: any AudioSessionControlling
    private weak var handover: (any WorkoutAudioHandover)?
    private var isHandingOver = false
    private var hasHandedOver = false
    private var held: [@MainActor () -> Void] = []
    /// `deactivate` was asked for and nothing has started audio since.
    private var isReleased = false
    private var isDeactivationPending = false
    private var afterDeactivation: [@MainActor () -> Void] = []

    init(owner: any AudioSessionControlling, handover: any WorkoutAudioHandover) {
        self.owner = owner
        self.handover = handover
    }

    var onEvent: ((AudioSessionEvent) -> Void)? {
        get { owner.onEvent }
        set { owner.onEvent = newValue }
    }

    func configureBaseCategory() {
        isReleased = false
        run { $0.configureBaseCategory() }
    }

    func setRecordingEnabled(_ enabled: Bool) {
        if enabled { isReleased = false }
        guard !isReleased else { return }
        run { $0.setRecordingEnabled(enabled) }
    }

    func activateForListening() -> Bool {
        isReleased = false
        if isHandingOver {
            held.append { [owner] in _ = owner.activateForListening() }
            return true
        }
        return owner.activateForListening()
    }

    func activateForListening(completion: @escaping @MainActor (Bool) -> Void) {
        isReleased = false
        run { $0.activateForListening(completion: completion) }
    }

    func stopListening() {
        guard !isReleased else { return }
        run { $0.stopListening() }
    }

    func beginDucking() {
        isReleased = false
        run { $0.beginDucking() }
    }

    func beginDucking(completion: @escaping @MainActor () -> Void) {
        isReleased = false
        run { $0.beginDucking(completion: completion) }
    }

    func endDucking() {
        guard !isReleased else { return }
        run { $0.endDucking() }
    }

    func endDucking(completion: @escaping @MainActor () -> Void) {
        guard !isReleased else { return completion() }
        run { $0.endDucking(completion: completion) }
    }

    func deactivate() {
        deactivate(completion: {})
    }

    func deactivate(completion: @escaping @MainActor () -> Void) {
        if isReleased {
            if isDeactivationPending { afterDeactivation.append(completion) } else { completion() }
            return
        }
        // Releasing a session that never started a workout needs no handover.
        if !isHandingOver && !hasHandedOver {
            owner.deactivate(completion: completion)
            return
        }
        // The return handover must not depend on this wrapper staying alive: the completion owns the director.
        let handover = self.handover
        let ends = HandoverEnd { handover?.workoutDidEnd() }
        isReleased = true
        isDeactivationPending = true
        run { [weak self] owner in
            owner.deactivate(completion: {
                if let self, self.hasHandedOver { self.hasHandedOver = false }
                ends.fireOnce()
                completion()
                self?.finishDeactivation()
            })
        }
    }

    private func finishDeactivation() {
        isDeactivationPending = false
        let waiting = afterDeactivation
        afterDeactivation = []
        waiting.forEach { $0() }
    }

    /// Forwards now, or holds the call while the handover is under way. The first call of a workout starts it.
    private func run(_ call: @escaping @MainActor (any AudioSessionControlling) -> Void) {
        if isHandingOver {
            held.append { [owner] in call(owner) }
            return
        }
        guard !hasHandedOver, let handover else {
            call(owner)
            return
        }
        isHandingOver = true
        held.append { [owner] in call(owner) }
        // Strong on purpose: the held calls, including a deactivate that owes the return handover, must still run
        // if the wrapper is released while the director is leaving. The director's completion is short-lived.
        handover.prepareForWorkout {
            self.hasHandedOver = true
            self.isHandingOver = false
            let queued = self.held
            self.held = []
            queued.forEach { $0() }
        }
    }
}
