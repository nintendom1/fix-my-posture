import ObjectiveC
import UIKit
import XCTest

/// A finger on the screen, for what only a real touch shows: which view gets it, and what a second quick tap does.
/// UIKit has no public way to make one. Skips the test, saying so, where the private calls are gone.
@MainActor
struct FingerTap {
    private typealias HandEvent = @convention(c) (CFAllocator?, UInt64, UInt32, UInt32, UInt32, UInt32, UInt32, Double, Double,
                                                  Double, Double, Double, Bool, Bool, UInt32) -> Unmanaged<AnyObject>?
    private typealias FingerEvent = @convention(c) (CFAllocator?, UInt64, UInt32, UInt32, UInt32, Double, Double, Double,
                                                    Double, Double, Bool, Bool, UInt32) -> Unmanaged<AnyObject>?
    private typealias Append = @convention(c) (AnyObject, AnyObject, UInt32) -> Void
    private typealias SetInteger = @convention(c) (AnyObject, UInt32, Int) -> Void

    private let hand: HandEvent
    private let finger: FingerEvent
    private let append: Append
    private let setInteger: SetInteger

    init() throws {
        let library = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY)
        guard let library, let hand = dlsym(library, "IOHIDEventCreateDigitizerEvent"),
              let finger = dlsym(library, "IOHIDEventCreateDigitizerFingerEvent"),
              let append = dlsym(library, "IOHIDEventAppendEvent"), let set = dlsym(library, "IOHIDEventSetIntegerValue"),
              UIApplication.shared.responds(to: Selector(("_touchesEvent"))),
              UITouch.instancesRespond(to: Selector(("_setLocationInWindow:resetPrevious:"))),
              UITouch.instancesRespond(to: Selector(("_setHidEvent:"))),
              UITouch.instancesRespond(to: Selector(("_setIsFirstTouchForView:")))
        else { throw XCTSkip("UIKit's private touch calls are not here, so no finger can be put on the screen") }
        self.hand = unsafeBitCast(hand, to: HandEvent.self)
        self.finger = unsafeBitCast(finger, to: FingerEvent.self)
        self.append = unsafeBitCast(append, to: Append.self)
        self.setInteger = unsafeBitCast(set, to: SetInteger.self)
    }

    func tap(_ point: CGPoint, in window: UIWindow) throws {
        let view = try XCTUnwrap(window.hitTest(point, with: nil), "nothing is at \(point)")
        let touch = UITouch()
        touch.setValue(window, forKey: "window")
        touch.setValue(1, forKey: "tapCount")
        call(touch, "_setLocationInWindow:resetPrevious:", point, true)
        touch.setValue(view, forKey: "view")
        if let responder = responder(at: point, in: window) { touch.perform(Selector(("_setResponder:")), with: responder) }
        call(touch, "_setIsFirstTouchForView:", true)
        for phase in [UITouch.Phase.began, .ended] {
            touch.setValue(phase.rawValue, forKey: "phase")
            touch.setValue(ProcessInfo.processInfo.systemUptime, forKey: "timestamp")
            try send(touch, at: point, isDown: phase == .began)
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02))
        }
    }

    /// Puts the finger down at `start`, moves it in steps to `end` and lifts it.
    func drag(from start: CGPoint, to end: CGPoint, in window: UIWindow) throws {
        let view = try XCTUnwrap(window.hitTest(start, with: nil), "nothing is at \(start)")
        let touch = UITouch()
        touch.setValue(window, forKey: "window")
        touch.setValue(1, forKey: "tapCount")
        call(touch, "_setLocationInWindow:resetPrevious:", start, true)
        touch.setValue(view, forKey: "view")
        if let responder = responder(at: start, in: window) { touch.perform(Selector(("_setResponder:")), with: responder) }
        call(touch, "_setIsFirstTouchForView:", true)
        let steps = 10
        for step in 0...(steps + 1) {
            let part = CGFloat(min(step, steps)) / CGFloat(steps)
            let point = CGPoint(x: start.x + (end.x - start.x) * part, y: start.y + (end.y - start.y) * part)
            let phase: UITouch.Phase = step == 0 ? .began : step > steps ? .ended : .moved
            call(touch, "_setLocationInWindow:resetPrevious:", point, step == 0)
            touch.setValue(phase.rawValue, forKey: "phase")
            touch.setValue(ProcessInfo.processInfo.systemUptime, forKey: "timestamp")
            try send(touch, at: point, isDown: phase != .ended)
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02))
        }
    }

    /// From iOS 18 SwiftUI's gestures belong to a responder that is not a view, which its hosting view finds by a hit test
    /// of its own.
    private func responder(at point: CGPoint, in window: UIWindow) -> AnyObject? {
        let make = Selector(("contextWithPoint:radius:")), hitTest = Selector(("_hitTestWithContext:"))
        guard let type = NSClassFromString("_UIHitTestContext"), let method = class_getClassMethod(type, make),
              UITouch.instancesRespond(to: Selector(("_setResponder:"))) else { return nil }
        typealias Make = @convention(c) (AnyClass, Selector, CGPoint, CGFloat) -> AnyObject?
        let context = unsafeBitCast(method_getImplementation(method), to: Make.self)
        var view = window.hitTest(point, with: nil)
        while let current = view {
            if current.responds(to: hitTest), let local = context(type, make, window.convert(point, to: current), 0),
               let found = current.perform(hitTest, with: local)?.takeUnretainedValue(), !(found is UIView) { return found }
            view = current.superview
        }
        return nil
    }

    private func send(_ touch: UITouch, at point: CGPoint, isDown: Bool) throws {
        let app = UIApplication.shared
        let event = try XCTUnwrap(app.perform(Selector(("_touchesEvent")))?.takeUnretainedValue() as? UIEvent)
        _ = event.perform(Selector(("_clearTouches")))
        let time = mach_absolute_time(), range: UInt32 = 1, contact: UInt32 = 2, handType: UInt32 = 3
        let parent = try XCTUnwrap(hand(nil, time, handType, 0, 0, contact, 0, 0, 0, 0, 0, 0, false, isDown, 0)).takeRetainedValue()
        let integrated: UInt32 = 0xB0019
        setInteger(parent, integrated, 1)
        let child = try XCTUnwrap(finger(nil, time, 1, 2, range | contact, point.x, point.y, 0, 0, 0, isDown, isDown, 0))
            .takeRetainedValue()
        setInteger(child, integrated, 1)
        append(parent, child, 0)
        _ = touch.perform(Selector(("_setHidEvent:")), with: parent)
        _ = event.perform(Selector(("_setHIDEvent:")), with: parent)
        let selector = Selector(("_addTouch:forDelayedDelivery:"))
        typealias Add = @convention(c) (AnyObject, Selector, AnyObject, Bool) -> Void
        unsafeBitCast(event.method(for: selector), to: Add.self)(event, selector, touch, false)
        app.sendEvent(event)
    }

    private func call(_ touch: UITouch, _ name: String, _ point: CGPoint, _ flag: Bool) {
        typealias Call = @convention(c) (AnyObject, Selector, CGPoint, Bool) -> Void
        unsafeBitCast(touch.method(for: Selector((name))), to: Call.self)(touch, Selector((name)), point, flag)
    }

    private func call(_ touch: UITouch, _ name: String, _ flag: Bool) {
        typealias Call = @convention(c) (AnyObject, Selector, Bool) -> Void
        unsafeBitCast(touch.method(for: Selector((name))), to: Call.self)(touch, Selector((name)), flag)
    }
}
