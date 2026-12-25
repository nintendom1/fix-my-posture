import CoreMotion
import UIKit

/// Points a motion manager's gravity at the window, so pitch and roll stay right on a foldable's inner screen, whose
/// axes are turned against the device's. Before iOS 27 it does nothing.
final class WindowMotionBinder: @unchecked Sendable {
    private let manager: CMMotionManager
    private var observer: NSObjectProtocol?

    init(manager: CMMotionManager) {
        self.manager = manager
    }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    /// Binds now if a window is known, and again whenever the window changes.
    func attach() {
        bind()
        guard observer == nil else { return }
        observer = NotificationCenter.default.addObserver(forName: CameraRotationState.windowDidChange, object: nil, queue: .main) {
            [weak self] _ in self?.bind()
        }
    }

    func detach() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
    }

    private func bind() {
        #if compiler(>=6.4)
        guard #available(iOS 27.0, *) else { return }
        let manager = manager
        let apply: @Sendable () -> Void = {
            MainActor.assumeIsolated {
                guard let window = CameraRotationState.shared.window else { return }
                manager.deviceMotionBody = window
            }
        }
        if Thread.isMainThread { apply() } else { DispatchQueue.main.async(execute: apply) }
        #endif
    }
}
