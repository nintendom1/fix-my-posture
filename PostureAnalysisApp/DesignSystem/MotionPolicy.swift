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

private struct FollowsSystemReduceMotion: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
