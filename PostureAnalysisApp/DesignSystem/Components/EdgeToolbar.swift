import SwiftUI

/// The two one-tap controls on the camera's right edge, plus a reveal target when collapsed.
struct EdgeToolbar: View {
    let isVisible: Bool
    let canAdvanceSet: Bool
    let nextSetChoices: [WorkoutCameraControl]
    let onAction: (WorkoutCameraControl) -> Void
    let onReveal: () -> Void

    var body: some View {
        Group {
            if isVisible {
                VStack(spacing: WorkoutHUDLayout.dockButtonGap) {
                    item("menu_book", label: "Exercise guide", control: .exerciseGuide)
                    NextSetButton(isEnabled: canAdvanceSet, choices: nextSetChoices, onAction: onAction)
                }
                // Opacity, not blur: this sits over the live camera preview.
                .transition(.opacity)
            } else {
                TapButton(action: onReveal) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(CameraGlass.ink)
                        .frame(width: 28, height: 56)
                        .background(CameraGlass.fill, in: UnevenRoundedRectangle(
                            topLeadingRadius: 14, bottomLeadingRadius: 14,
                            bottomTrailingRadius: 0, topTrailingRadius: 0
                        ))
                        .overlay(alignment: .leading) {
                            Rectangle().fill(CameraGlass.ink.opacity(0.12)).frame(width: 1)
                        }
                }
                .buttonStyle(.tap(.icon))
                .accessibilityLabel("Show workout controls")
                .designAnchor("camera.tool.reveal", role: .control)
                .transition(.opacity)
            }
        }
        .frame(width: isVisible ? Metrics.Size.hudIconButton : 28)
        .accessibilityIdentifier("workoutEdgeToolbar")
    }

    private func item(_ icon: String, label: String, control: WorkoutCameraControl) -> some View {
        HUDIconButton(icon: icon,
                      label: label,
                      accessibilityIdentifier: "workoutToolbar.\(label.lowercased().replacingOccurrences(of: " ", with: "_"))") {
            onAction(control)
        }
        .designAnchor("camera.tool.\(control)", role: .control)
    }
}

/// Next set: a tap finishes the set. Touch and hold opens the other ways on, even while the button itself is off, and
/// VoiceOver offers the same ones as actions.
struct NextSetButton: View {
    let isEnabled: Bool
    /// Empty where there is no other way on, and then there is no menu and no hint.
    let choices: [WorkoutCameraControl]
    let onAction: (WorkoutCameraControl) -> Void
    @Environment(\.playCue) private var playCue

    var body: some View {
        HUDIconButton(icon: "skip_next", label: "Next set", isEnabled: isEnabled) {
            onAction(.nextSet)
        }
        .contextMenu {
            ForEach(choices, id: \.self) { choice in
                Button { onAction(choice) } label: { Label(Self.title(choice), systemImage: Self.symbol(choice)) }
            }
        }
        // A disabled button runs none of its actions for VoiceOver, so Next set is one element of its own that stays
        // on, says when the tap is off, and keeps the other ways on.
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("Next set")
        .accessibilityValue(isEnabled ? "" : "Dimmed")
        .accessibilityHint(choices.isEmpty ? "" : "More choices are in the Actions rotor.")
        .accessibilityIdentifier("workoutToolbar.next_set")
        .accessibilityAction {
            guard isEnabled else { return }
            TapButton<EmptyView>.fire(cue: .menuSelect, play: { playCue($0) }, action: { onAction(.nextSet) })
        }
        // SwiftUI lists these last first, so they are given backwards to read in the menu's order.
        .accessibilityActions {
            ForEach(choices.reversed(), id: \.self) { choice in
                Button(Self.title(choice)) { onAction(choice) }
            }
        }
        .designAnchor("camera.tool.nextSet", role: .control)
    }

    private static func title(_ choice: WorkoutCameraControl) -> String {
        switch choice {
        case .skipExercise: return "Skip to Next Exercise"
        case .changeExercise: return "Switch exercise"
        default: return "Restart set"
        }
    }

    private static func symbol(_ choice: WorkoutCameraControl) -> String {
        switch choice {
        case .skipExercise: return "forward.fill"
        case .changeExercise: return "arrow.left.arrow.right"
        default: return "arrow.counterclockwise"
        }
    }
}
