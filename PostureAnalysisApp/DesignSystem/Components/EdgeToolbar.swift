import SwiftUI

/// The five one-tap controls on the camera's right edge, plus a reveal target when collapsed.
struct EdgeToolbar: View {
    let isVisible: Bool
    let canRestartSet: Bool
    let canAdvanceSet: Bool
    let canSkipExercise: Bool
    let canChangeExercise: Bool
    let showsMeasurements: Bool
    /// Closed up where a tent's short dock strip holds the column.
    var spacing: CGFloat = 10
    let onAction: (WorkoutCameraControl) -> Void
    let onReveal: () -> Void

    var body: some View {
        Group {
            if isVisible {
                VStack(spacing: spacing) {
                    item("menu_book", label: "Exercise guide", control: .exerciseGuide)
                    item("restart_alt", label: "Restart set", control: .restartSet, enabled: canRestartSet)
                    nextSetItem
                    item("swap_horiz", label: "Change exercise", control: .changeExercise, enabled: canChangeExercise)
                    item("straighten",
                         label: showsMeasurements ? "Hide measurements" : "Show measurements",
                         control: .showMeasurements,
                         selected: showsMeasurements)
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

    private func item(_ icon: String, label: String, control: WorkoutCameraControl,
                      enabled: Bool = true, selected: Bool = false) -> some View {
        HUDIconButton(icon: icon,
                      label: label,
                      isSelected: selected,
                      isEnabled: enabled,
                      accessibilityIdentifier: "workoutToolbar.\(label.lowercased().replacingOccurrences(of: " ", with: "_"))") {
            onAction(control)
        }
        .designAnchor("camera.tool.\(control)", role: .control)
    }

    private var nextSetItem: some View {
        HUDIconButton(icon: "skip_next",
                      label: "Next set",
                      isEnabled: canAdvanceSet,
                      accessibilityIdentifier: "workoutToolbar.next_set") {
            onAction(.nextSet)
        }
        .contextMenu {
            if canSkipExercise {
                Button { onAction(.skipExercise) } label: {
                    Label("Skip to Next Exercise", systemImage: "forward.fill")
                }
            }
        }
        .designAnchor("camera.tool.nextSet", role: .control)
    }
}
