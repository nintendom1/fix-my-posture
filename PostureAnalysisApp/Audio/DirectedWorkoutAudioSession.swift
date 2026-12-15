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
@MainActor
final class DirectedWorkoutAudioSession: AudioSessionControlling {
    private let owner: any AudioSessionControlling
    private weak var handover: (any WorkoutAudioHandover)?
    private var isHandingOver = false
    private var hasHandedOver = false
    private var held: [@MainActor () -> Void] = []

    init(owner: any AudioSessionControlling, handover: any WorkoutAudioHandover) {
        self.owner = owner
        self.handover = handover
    }

    var onEvent: ((AudioSessionEvent) -> Void)? {
        get { owner.onEvent }
        set { owner.onEvent = newValue }
    }

    func configureBaseCategory() {
        run { $0.configureBaseCategory() }
    }

    func setRecordingEnabled(_ enabled: Bool) {
        run { $0.setRecordingEnabled(enabled) }
    }

    func activateForListening() -> Bool {
        if isHandingOver {
            held.append { [owner] in _ = owner.activateForListening() }
            return true
        }
        return owner.activateForListening()
    }

    func activateForListening(completion: @escaping @MainActor (Bool) -> Void) {
        run { $0.activateForListening(completion: completion) }
    }

    func stopListening() {
        run { $0.stopListening() }
    }

    func beginDucking() {
        run { $0.beginDucking() }
    }

    func beginDucking(completion: @escaping @MainActor () -> Void) {
        run { $0.beginDucking(completion: completion) }
    }

    func endDucking() {
        run { $0.endDucking() }
    }

    func endDucking(completion: @escaping @MainActor () -> Void) {
        run { $0.endDucking(completion: completion) }
    }

    func deactivate() {
        deactivate(completion: {})
    }

    func deactivate(completion: @escaping @MainActor () -> Void) {
        // Releasing a session that never started a workout needs no handover.
        if !isHandingOver && !hasHandedOver {
            owner.deactivate(completion: completion)
            return
        }
        // The return handover must not depend on this wrapper staying alive: the completion owns the director.
        let handover = self.handover
        let ends = HandoverEnd { handover?.workoutDidEnd() }
        run { [weak self] owner in
            owner.deactivate(completion: {
                if let self, self.hasHandedOver { self.hasHandedOver = false }
                ends.fireOnce()
                completion()
            })
        }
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
