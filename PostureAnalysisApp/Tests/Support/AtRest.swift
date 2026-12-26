import UIKit
import XCTest

/// Waits for something on a window instead of a time long enough for the slowest machine, and fails the test when it does
/// not come: whatever a test then reads was read too early.
@MainActor
enum AtRest {
    /// How long a screen gets to come to rest. All of them take well under a second.
    static let usualLimit: TimeInterval = 3
    /// Shorter only in the test that shows a screen which never does.
    static var limit = usualLimit

    /// Runs the window until every layer has stood still for a tenth of a second and for three frames that the system
    /// really delivered, so a busy machine waits longer by itself. An animation that starts later, by a timer of its own,
    /// is not waited for.
    /// - Parameter pass: what to do before each look, such as a layout.
    static func wait(for window: UIWindow, atMost limit: TimeInterval? = nil, file: StaticString = #filePath,
                     line: UInt = #line, pass: () -> Void = {}) {
        var last = places(in: window.layer), seen = 0, still = 0, moved = Date()
        until("the screen to come to rest: something on it still moves", atMost: limit, file: file, line: line) { clock in
            pass()
            _ = RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.02))
            guard clock.frames > seen else { return false }
            seen = clock.frames
            let now = places(in: window.layer)
            if now == last { still += 1 } else { (still, moved, last) = (0, Date(), now) }
            return still >= 3 && Date().timeIntervalSince(moved) >= 0.1
        }
    }

    /// Repeats `isDone` until it is, and fails the test when it is not within `limit`. A machine too busy to draw gets
    /// longer, up to ten times the usual limit: it has not had its time until it delivered twenty frames for each second.
    /// - Parameter isDone: does one step, which must run the run loop, and tells whether that was the last.
    static func until(_ what: @autoclosure () -> String, atMost limit: TimeInterval? = nil, file: StaticString = #filePath,
                      line: UInt = #line, _ isDone: (FrameClock) -> Bool) {
        let clock = FrameClock(), start = Date(), limit = limit ?? Self.limit
        defer { clock.stop() }
        while !isDone(clock) {
            let spent = Date().timeIntervalSince(start)
            guard spent < limit || (Double(clock.frames) < limit * 20 && spent < max(limit, usualLimit) * 10) else {
                XCTFail("Waited \(String(format: "%.1f", spent)) s for \(what())", file: file, line: line)
                return
            }
        }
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
