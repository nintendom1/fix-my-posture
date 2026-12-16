import SwiftUI

public enum MotionPolicy: Sendable {
    case full
    case reduced

    /// The policy that follows the system's Reduce Motion setting.
    public static func resolve(reduceMotion: Bool) -> MotionPolicy {
        reduceMotion ? .reduced : .full
    }
}

private struct MotionPolicyKey: EnvironmentKey {
    static let defaultValue: MotionPolicy = .full
}

public extension EnvironmentValues {
    var motionPolicy: MotionPolicy {
        get { self[MotionPolicyKey.self] }
        set { self[MotionPolicyKey.self] = newValue }
    }
}

private struct ReduceMotionRequestKey: EnvironmentKey {
    static let defaultValue = false
}

public extension EnvironmentValues {
    /// A request to reduce motion on top of the system setting. SwiftUI's own value is read-only, so the DEBUG test
    /// bridge sets this one; the app never sets it.
    var reduceMotionRequest: Bool {
        get { self[ReduceMotionRequestKey.self] }
        set { self[ReduceMotionRequestKey.self] = newValue }
    }

    /// Reduce Motion as the app should honor it: the system setting, or a request made through `reduceMotionRequest`.
    /// Views read this instead of `accessibilityReduceMotion`.
    var effectiveReduceMotion: Bool { accessibilityReduceMotion || reduceMotionRequest }
}

private struct FollowsSystemReduceMotion: ViewModifier {
    @Environment(\.effectiveReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.environment(\.motionPolicy, MotionPolicy.resolve(reduceMotion: reduceMotion))
    }
}

public extension View {
    /// Sets `\.motionPolicy` from the system Reduce Motion setting.
    func followsSystemReduceMotion() -> some View {
        modifier(FollowsSystemReduceMotion())
    }
}
