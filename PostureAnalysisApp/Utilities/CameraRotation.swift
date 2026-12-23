import AVFoundation
import UIKit

/// A camera's fixed rotation angle for each way the phone can be held. Each is the angle that makes the picture upright.
struct CameraMountAngles: Equatable {
    var portrait: CGFloat
    var portraitUpsideDown: CGFloat
    var landscapeRight: CGFloat
    var landscapeLeft: CGFloat
}

/// Which way to turn the camera picture so it is upright, from the screen in use.
enum CameraRotation {
    /// What an ordinary iPhone always uses: its cameras are mounted sideways.
    static let ordinaryAngle: CGFloat = 90

    /// Pure, so every posture can be tested with literal numbers.
    /// - Parameters:
    ///   - interface: the window's interface orientation.
    ///   - isInnerScreen: the window reports a fold region, so it is on a foldable's inner screen, which is turned a
    ///     quarter against the device frame. The outer screen and ordinary iPhones share the device's frame.
    ///   - mount: the camera's fixed angles; nil before iOS 27 or when they can't be read.
    ///   - isFoldableDevice: the phone is known to be a foldable (its hinge), so even its back camera follows its mount
    ///     on the outer screen. Ordinary iPhones are never told so and keep the ordinary angle.
    static func angle(interface: UIInterfaceOrientation, isInnerScreen: Bool, mount: CameraMountAngles?,
                      isFoldableDevice: Bool = false) -> CGFloat {
        guard let mount, isFoldable(isInnerScreen: isInnerScreen, mount: mount, isFoldableDevice: isFoldableDevice)
        else { return ordinaryAngle }
        switch deviceOrientation(interface: interface, isInnerScreen: isInnerScreen) {
        case .portraitUpsideDown: return mount.portraitUpsideDown
        case .landscapeRight: return mount.landscapeRight
        case .landscapeLeft: return mount.landscapeLeft
        default: return mount.portrait
        }
    }

    /// Whether this camera belongs to a foldable. An ordinary iPhone's camera turns the picture 90 degrees in portrait and
    /// its window never reports a fold. A foldable's front camera does not turn by 90, and on the inner screen every camera
    /// needs the mapping. The camera and shape switch use this same test, so an ordinary iPhone never switches.
    static func isFoldable(isInnerScreen: Bool, mount: CameraMountAngles?, isFoldableDevice: Bool = false) -> Bool {
        guard let mount else { return false }
        return isInnerScreen || isFoldableDevice || mount.portrait != ordinaryAngle
    }

    /// The device frame's orientation behind an interface orientation. `AVCaptureVideoOrientation` shares the interface
    /// orientation's numbering.
    static func deviceOrientation(interface: UIInterfaceOrientation, isInnerScreen: Bool) -> AVCaptureVideoOrientation {
        switch (interface, isInnerScreen) {
        case (.portraitUpsideDown, false): return .portraitUpsideDown
        case (.landscapeRight, false): return .landscapeRight
        case (.landscapeLeft, false): return .landscapeLeft
        case (.landscapeLeft, true): return .portrait
        case (.landscapeRight, true): return .portraitUpsideDown
        case (.portraitUpsideDown, true): return .landscapeLeft
        case (_, true): return .landscapeRight
        default: return .portrait
        }
    }
}

/// How the window is held, shared by capture and preview so they can never disagree.
struct CameraRotationContext: Equatable {
    var interface: UIInterfaceOrientation = .portrait
    var isInnerScreen = false
    /// The phone is a foldable, by its hinge, whichever screen is in use.
    var isFoldableDevice = false
    /// The picture the window wants. Only the workout sets it; everything else stays standard.
    var picture: CameraPictureShape = .standard
}

/// The angle the capture queue has put on a session's connection. `revision` rises with every turn and every new
/// capture run and is never used twice, so a late callback can't be mistaken for a current one. The preview
/// follows this, not the wanted angle, so it never turns before the buffers do.
struct AppliedCameraRotation: Equatable {
    var angle: CGFloat
    var revision: Int
    /// The picture shape the camera is outputting, upright.
    var picture: CameraPictureShape = .standard
}

/// What was noted for each live session. An entry answers only to the session it was noted for: a dead session's
/// address, and so its identifier, can be used again.
struct SessionMemo<Value> {
    private struct Entry {
        weak var owner: AnyObject?
        let value: Value
    }
    private var entries: [ObjectIdentifier: Entry] = [:]

    var count: Int { entries.count }

    mutating func note(_ value: Value, for session: AnyObject) {
        entries = entries.filter { $0.value.owner != nil }
        entries[ObjectIdentifier(session)] = Entry(owner: session, value: value)
    }

    func value(for session: AnyObject) -> Value? {
        guard let entry = entries[ObjectIdentifier(session)], entry.owner === session else { return nil }
        return entry.value
    }

    mutating func forget(_ session: AnyObject) {
        entries[ObjectIdentifier(session)] = nil
    }
}

/// Tells frames from before a turn of the picture from frames after it. A frame at the old angle would draw a
/// skeleton in the wrong place or count a rep from a half-turned picture, so those are dropped, not delivered.
final class RotationFrameGate: @unchecked Sendable {
    private let lock = NSLock()
    private var revision = 0
    private var notBefore = -Double.infinity

    /// Stamped on every queued event, so delivery can tell which side of a turn it was captured on.
    var currentRevision: Int {
        lock.lock()
        defer { lock.unlock() }
        return revision
    }

    /// The host clock the camera stamps its samples with.
    static var hostTime: Double { CMClockGetTime(CMClockGetHostTimeClock()).seconds }

    /// Call on the capture queue once the connection turns. Anything already queued becomes stale, and so does any
    /// sample the camera captured before `time` and has not handed over yet.
    func rotationApplied(at time: Double = RotationFrameGate.hostTime) {
        lock.lock()
        revision += 1
        notBefore = time
        lock.unlock()
    }

    /// Whether a sample captured at `time` was taken at the current angle.
    func acceptsCapture(at time: Double) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return time >= notBefore
    }

    /// Status events always go through, in order. A frame goes through only if no turn came after it was queued.
    func shouldDeliver(revision queued: Int, isFrame: Bool) -> Bool {
        guard isFrame else { return true }
        return queued == currentRevision
    }
}

/// The one place that knows the window's orientation and screen. UIKit reads happen on the main actor in `update`;
/// capture queues read the result under the lock.
final class CameraRotationState: @unchecked Sendable {
    static let shared = CameraRotationState()
    /// Posted when the context changes. Capture and preview both re-read their angle on it.
    static let didChange = Notification.Name("CameraRotationStateDidChange")
    /// Posted when the window that reports motion and rotation changes.
    static let windowDidChange = Notification.Name("CameraRotationStateWindowDidChange")
    /// Posted from the capture queue when a session's applied angle changes. The object is the session.
    static let appliedDidChange = Notification.Name("CameraRotationStateAppliedDidChange")
    /// The `AppliedCameraRotation` that `appliedDidChange` reports.
    static let appliedRotationKey = "appliedRotation"
    /// Posted from the main queue when the preview is allowed to follow a new applied rotation. The object is the session.
    static let acknowledgedDidChange = Notification.Name("CameraRotationStateAcknowledgedDidChange")

    private let lock = NSLock()
    private var current = CameraRotationContext()
    private weak var trackedWindow: UIWindow?
    private var mounts: [String: CameraMountAngles?] = [:]
    private var appliedBySession: [ObjectIdentifier: AppliedCameraRotation] = [:]
    private var lastRevision = 0
    /// What the preview may show: the applied angle, once the status events that clear old overlays have been handled.
    private var acknowledgedBySession: [ObjectIdentifier: AppliedCameraRotation] = [:]
    /// The camera each session was last given, so the preview never has to ask the session.
    private var deviceBySession = SessionMemo<AnyObject>()

    var context: CameraRotationContext {
        lock.lock()
        defer { lock.unlock() }
        return current
    }

    /// The window last seen by a camera preview. Main actor only: UIKit objects are not thread safe.
    @MainActor var window: UIWindow? {
        lock.lock()
        defer { lock.unlock() }
        return trackedWindow
    }

    /// The angle to turn this camera's picture by. Safe on any queue.
    func angle(for device: AVCaptureDevice?) -> CGFloat {
        let context = context
        let mount = device.flatMap { mountAngles(of: $0) }
        return CameraRotation.angle(interface: context.interface, isInnerScreen: context.isInnerScreen, mount: mount,
                                    isFoldableDevice: context.isFoldableDevice)
    }

    /// What capture has applied for this session, or nil while none runs. Safe on any queue.
    func applied(for session: AnyObject?) -> AppliedCameraRotation? {
        guard let session else { return nil }
        lock.lock()
        defer { lock.unlock() }
        return appliedBySession[ObjectIdentifier(session)]
    }

    /// Call on the capture queue after the connection turns, and after any status that clears overlays, so the
    /// preview turns last. A first report at the ordinary angle posts nothing: the preview already shows that.
    @discardableResult
    func publishApplied(angle: CGFloat, picture: CameraPictureShape = .standard,
                        for session: AnyObject) -> AppliedCameraRotation {
        let key = ObjectIdentifier(session)
        lock.lock()
        let previous = appliedBySession[key]
        let changed = previous.map { $0.angle != angle || $0.picture != picture }
            ?? (angle != CameraRotation.ordinaryAngle || picture != .standard)
        if previous == nil || changed { lastRevision += 1 }
        let result = AppliedCameraRotation(angle: angle, revision: changed ? lastRevision : previous?.revision ?? lastRevision,
                                           picture: picture)
        appliedBySession[key] = result
        // A first report comes before any overlay exists. Later ones wait for `acknowledge`, and until then the
        // preview keeps the last angle it was allowed to show.
        if previous == nil {
            acknowledgedBySession[key] = result
        } else if acknowledgedBySession[key] == nil, let previous {
            acknowledgedBySession[key] = previous
        }
        lock.unlock()
        if changed {
            NotificationCenter.default.post(name: Self.appliedDidChange, object: session,
                                            userInfo: [Self.appliedRotationKey: result])
        }
        return result
    }

    /// The angle the preview may show for this session, or nil while none runs. Safe on any queue.
    func acknowledged(for session: AnyObject?) -> AppliedCameraRotation? {
        guard let session else { return nil }
        lock.lock()
        defer { lock.unlock() }
        return acknowledgedBySession[ObjectIdentifier(session)]
    }

    /// Lets the preview follow `rotation`, and no later turn: a second fold has its own status events to wait for.
    /// Does nothing once capture has stopped or restarted. Call from the main queue, in a block queued after the capture
    /// queue's status events, so every old overlay is gone before the picture turns.
    @MainActor func acknowledge(_ rotation: AppliedCameraRotation, for session: AnyObject) {
        let key = ObjectIdentifier(session)
        lock.lock()
        // A run's first report is acknowledged at once, so anything older comes from before a stop.
        if appliedBySession[key] != nil, let shown = acknowledgedBySession[key], rotation.revision > shown.revision {
            acknowledgedBySession[key] = rotation
            lock.unlock()
            NotificationCenter.default.post(name: Self.acknowledgedDidChange, object: session)
            return
        }
        lock.unlock()
    }

    /// Whether this camera's phone is a foldable, by the same test the angle uses. Safe on any queue.
    func isFoldable(device: AVCaptureDevice?) -> Bool {
        let context = context
        return CameraRotation.isFoldable(isInnerScreen: context.isInnerScreen, mount: device.flatMap { mountAngles(of: $0) },
                                         isFoldableDevice: context.isFoldableDevice)
    }

    /// Sets the picture the window wants. Main actor, called by the workout's stage when its window shape changes.
    @MainActor func setPicture(_ picture: CameraPictureShape) {
        lock.lock()
        let changed = current.picture != picture
        current.picture = picture
        lock.unlock()
        if changed { NotificationCenter.default.post(name: Self.didChange, object: nil) }
    }

    /// Call on the capture queue when a session gets its camera.
    func noteDevice(_ device: AnyObject, for session: AnyObject) {
        lock.lock()
        deviceBySession.note(device, for: session)
        lock.unlock()
    }

    /// Call when a session loses its camera: its inputs are removed, or its setup fails.
    func forgetDevice(for session: AnyObject) {
        lock.lock()
        deviceBySession.forget(session)
        lock.unlock()
    }

    /// The camera last noted for this session. Takes no camera lock.
    func notedDevice(for session: AnyObject?) -> AnyObject? {
        guard let session else { return nil }
        lock.lock()
        defer { lock.unlock() }
        return deviceBySession.value(for: session)
    }

    /// The angle a preview shows: the acknowledged one while capture runs, else the wanted one for the session's camera.
    /// Takes no camera lock, so the main thread may call it while the session starts.
    func previewAngle(for session: AnyObject?) -> CGFloat {
        if let shown = acknowledged(for: session) { return shown.angle }
        return angle(for: notedDevice(for: session) as? AVCaptureDevice)
    }

    /// Call when capture stops, so a later preview falls back to the wanted angle.
    func clearApplied(for session: AnyObject) {
        let key = ObjectIdentifier(session)
        lock.lock()
        appliedBySession[key] = nil
        acknowledgedBySession[key] = nil
        lock.unlock()
    }

    @MainActor func update(from window: UIWindow) {
        lock.lock()
        let picture = current.picture
        lock.unlock()
        let new = CameraRotationContext(
            interface: window.windowScene?.interfaceOrientation ?? .portrait,
            isInnerScreen: Self.isOnInnerScreen(window),
            isFoldableDevice: FoldableProbe.shared.cachedAnswer ?? false, picture: picture)
        lock.lock()
        let changed = new != current
        let windowChanged = trackedWindow !== window
        current = new
        trackedWindow = window
        lock.unlock()
        if windowChanged { NotificationCenter.default.post(name: Self.windowDidChange, object: nil) }
        if changed { NotificationCenter.default.post(name: Self.didChange, object: nil) }
    }

    /// Any fold region, active or not, means the inner screen. The closed screen and ordinary iPhones report none.
    @MainActor private static func isOnInnerScreen(_ window: UIWindow) -> Bool {
        #if compiler(>=6.4)
        if #available(iOS 27.1, *) {
            return !window.reservedRegions(kind: .division, options: .includeInactive).isEmpty
        }
        #endif
        return false
    }

    private func mountAngles(of device: AVCaptureDevice) -> CameraMountAngles? {
        lock.lock()
        if let known = mounts[device.uniqueID] {
            lock.unlock()
            return known
        }
        lock.unlock()
        let read = Self.readMount(of: device)
        lock.lock()
        mounts[device.uniqueID] = .some(read)
        lock.unlock()
        return read
    }

    private static func readMount(of device: AVCaptureDevice) -> CameraMountAngles? {
        #if compiler(>=6.4)
        if #available(iOS 27.0, *) {
            let coordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: nil)
            return CameraMountAngles(
                portrait: coordinator.videoRotationAngleRelative(toDeviceOrientation: .portrait),
                portraitUpsideDown: coordinator.videoRotationAngleRelative(toDeviceOrientation: .portraitUpsideDown),
                landscapeRight: coordinator.videoRotationAngleRelative(toDeviceOrientation: .landscapeRight),
                landscapeLeft: coordinator.videoRotationAngleRelative(toDeviceOrientation: .landscapeLeft))
        }
        #endif
        return nil
    }
}
