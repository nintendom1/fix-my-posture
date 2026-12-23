import CoreMotion
import Foundation

/// How far the phone leans forward or back from upright, in degrees. Positive leans back
/// (front camera pointing upward). A leaning phone squashes or stretches heights unevenly,
/// more so up close, which skews the rep thresholds.
struct PhoneTilt: Equatable {
    var pitchDegrees: Double
}

extension PhoneTilt {
    /// From Core Motion's gravity. Upright portrait has gravity (0, -1, 0); leaning back moves it toward -z.
    init(gravityY: Double, gravityZ: Double) {
        self.init(pitchDegrees: atan2(-gravityZ, -gravityY) * 180 / .pi)
    }
}

@MainActor
protocol PhoneTiltMonitoring: AnyObject {
    /// Nil when motion data is unavailable.
    var latestTilt: PhoneTilt? { get }
    func start()
    func stop()
}

/// How the phone stands, as far as the workout cares: a tent leans on purpose.
enum PhoneStand: String, Equatable {
    case handheld, tent
}

/// When to warn about tilt. The warning is advisory and never blocks a set.
enum PhoneTiltPolicy {
    static let tiltedPitch: Double = 15
    /// Lower than `tiltedPitch` so the warning doesn't flicker near the boundary.
    static let uprightPitch: Double = 10
    /// Tent mode stands the phone in a V, so it leans on purpose: it warns only past this lean, and clears below
    /// `tentUprightPitch`.
    static let tentTiltedPitch: Double = 30
    static let tentUprightPitch: Double = 25
    static let message = "The phone is tilted. Stand it upright."
    static let tentMessage = "Fold the phone a little more"

    static func limits(for stand: PhoneStand) -> (tilted: Double, upright: Double) {
        stand == .tent ? (tentTiltedPitch, tentUprightPitch) : (tiltedPitch, uprightPitch)
    }

    static func message(for stand: PhoneStand) -> String { stand == .tent ? tentMessage : message }
    /// The phone must stay tilted this long before the warning appears.
    static let settleTime: TimeInterval = 1.0
}

/// Debounced, with hysteresis, so the warning neither flickers nor fires on a brief bump.
/// Pure, so it can be tested without motion hardware.
struct PhoneTiltDetector {
    private(set) var isTilted = false
    private var tiltedSince: TimeInterval?

    /// Nil pitch (no motion data) never reports a tilt.
    mutating func update(pitchDegrees: Double?, at now: TimeInterval, stand: PhoneStand = .handheld) -> Bool {
        let limits = PhoneTiltPolicy.limits(for: stand)
        let limit = isTilted ? limits.upright : limits.tilted
        guard let pitch = pitchDegrees.map({ abs($0) }), pitch > limit else {
            reset()
            return isTilted
        }
        let since = tiltedSince ?? now
        tiltedSince = since
        if now - since >= PhoneTiltPolicy.settleTime { isTilted = true }
        return isTilted
    }

    mutating func reset() {
        isTilted = false
        tiltedSince = nil
    }
}

/// Gravity-based pitch at 10 Hz, independent of the posture horizon monitor, which tracks roll.
final class CoreMotionTiltMonitor: PhoneTiltMonitoring {
    private let manager = CMMotionManager()
    private let queue = OperationQueue()
    private let lock = NSLock()
    private var tilt: PhoneTilt?
    /// Measures gravity in the window's own axes (iOS 27), which the formula above needs on a foldable's inner screen.
    private lazy var windowMotion = WindowMotionBinder(manager: manager)

    init() {
        queue.name = "com.postureanalysis.phoneTilt"
        queue.maxConcurrentOperationCount = 1
    }

    deinit {
        manager.stopDeviceMotionUpdates()
    }

    @MainActor var latestTilt: PhoneTilt? {
        lock.lock()
        defer { lock.unlock() }
        return tilt
    }

    @MainActor func start() {
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = 0.1
        windowMotion.attach()
        manager.startDeviceMotionUpdates(to: queue) { [weak self] motion, _ in
            guard let self, let gravity = motion?.gravity else { return }
            let tilt = PhoneTilt(gravityY: gravity.y, gravityZ: gravity.z)
            self.lock.lock()
            self.tilt = tilt
            self.lock.unlock()
        }
    }

    @MainActor func stop() {
        windowMotion.detach()
        manager.stopDeviceMotionUpdates()
        lock.lock()
        tilt = nil
        lock.unlock()
    }
}
