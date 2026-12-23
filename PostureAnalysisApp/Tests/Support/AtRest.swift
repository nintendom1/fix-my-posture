import UIKit

/// Waits until nothing on a window moves, instead of a time long enough for the slowest machine.
@MainActor
enum AtRest {
    /// Runs the window until every layer has stood still for a tenth of a second and for three frames that the system
    /// really delivered, so a busy machine waits longer by itself. An animation that starts later, by a timer of its own,
    /// is not waited for.
    /// - Parameter pass: what to do before each look, such as a layout.
    /// - Returns: false when it still moved after `limit` seconds.
    @discardableResult
    static func wait(for window: UIWindow, atMost limit: TimeInterval = 3, pass: () -> Void = {}) -> Bool {
        let clock = FrameClock()
        defer { clock.stop() }
        let end = Date(timeIntervalSinceNow: limit)
        var last = places(in: window.layer), seen = 0, still = 0, moved = Date()
        while Date() < end {
            pass()
            _ = RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.02))
            guard clock.frames > seen else { continue }
            seen = clock.frames
            let now = places(in: window.layer)
            if now == last { still += 1 } else { (still, moved, last) = (0, Date(), now) }
            if still >= 3, Date().timeIntervalSince(moved) >= 0.1 { return true }
        }
        return false
    }

    /// Where every layer is drawn at this moment and how opaque, with a running animation applied.
    private static func places(in layer: CALayer) -> [CGFloat] {
        var places: [CGFloat] = []
        func add(_ layer: CALayer) {
            let shown = layer.presentation() ?? layer
            let (position, bounds, transform) = (shown.position, shown.bounds, shown.transform)
            places += [position.x, position.y, bounds.minX, bounds.minY, bounds.width, bounds.height,
                       transform.m11, transform.m22, transform.m41, transform.m42, CGFloat(shown.opacity)]
            layer.sublayers?.forEach(add)
        }
        add(layer)
        return places
    }

    /// Counts the frames the system delivers, until it is stopped.
    @MainActor
    final class FrameClock: NSObject {
        private(set) var frames = 0
        private var link: CADisplayLink?

        override init() {
            super.init()
            link = CADisplayLink(target: self, selector: #selector(tick))
            link?.add(to: .main, forMode: .common)
        }

        @objc private func tick() { frames += 1 }
        /// The link holds its target until then.
        func stop() { link?.invalidate() }
    }
}
