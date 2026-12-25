import SwiftUI

/// How large a pressed control is: the larger it is, the less it shrinks.
enum TapSize {
    case card, control, icon

    var pressedScale: CGFloat {
        switch self {
        case .card: return 0.985
        case .control: return 0.97
        case .icon: return 0.94
        }
    }
}

/// How a button looks while held. Pure, so the rules can be tested without a view.
struct PressAppearance: Equatable {
    let scale: CGFloat
    let dim: Double

    static let rest = PressAppearance(scale: 1, dim: 0)

    static func resolve(size: TapSize, isPressed: Bool, isEnabled: Bool, reduceMotion: Bool) -> PressAppearance {
        guard isPressed, isEnabled else { return .rest }
        if reduceMotion { return PressAppearance(scale: 1, dim: Motion.reducedPressDim) }
        return PressAppearance(scale: size.pressedScale, dim: Motion.pressDim)
    }
}

/// Shrinks and dims a pressed button's label, and springs back on release.
struct PressFeedback: ViewModifier {
    let size: TapSize
    let isPressed: Bool
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.effectiveReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let look = PressAppearance.resolve(size: size, isPressed: isPressed, isEnabled: isEnabled,
                                           reduceMotion: reduceMotion)
        content
            .brightness(-look.dim)
            .scaleEffect(look.scale)
            .animation(Motion.pressSpring, value: isPressed)
    }
}

/// The plain button with press feedback. The sound comes from `TapButton`, because a style cannot tell a completed
/// tap from a cancelled one.
struct RePhaseTapStyle: ButtonStyle {
    var size: TapSize = .control

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(PressFeedback(size: size, isPressed: configuration.isPressed))
    }
}

extension ButtonStyle where Self == RePhaseTapStyle {
    static func tap(_ size: TapSize = .control) -> RePhaseTapStyle { RePhaseTapStyle(size: size) }
}

/// A `Button` that plays its cue when the action fires: on release, never for a cancelled press or a disabled button.
/// The cue plays before the action, so an action that leaves the screen neither cuts it off nor waits for it.
struct TapButton<Label: View>: View {
    var cue: SynthCue? = .menuSelect
    var role: ButtonRole?
    let action: () -> Void
    @ViewBuilder let label: () -> Label
    @Environment(\.playCue) private var playCue

    init(cue: SynthCue? = .menuSelect, role: ButtonRole? = nil, action: @escaping () -> Void,
         @ViewBuilder label: @escaping () -> Label) {
        self.cue = cue
        self.role = role
        self.action = action
        self.label = label
    }

    var body: some View {
        Button(role: role) {
            Self.fire(cue: cue, play: { playCue($0) }, action: action)
        } label: {
            label()
        }
        .designAuditTapTarget()
    }

    static func fire(cue: SynthCue?, play: (SynthCue) -> Void, action: () -> Void) {
        if let cue { play(cue) }
        action()
    }
}

extension TapButton where Label == Text {
    init(_ title: String, cue: SynthCue? = .menuSelect, role: ButtonRole? = nil, action: @escaping () -> Void) {
        self.init(cue: cue, role: role, action: action) { Text(title) }
    }
}
