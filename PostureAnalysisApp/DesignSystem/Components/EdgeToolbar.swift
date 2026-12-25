import SwiftUI

/// The two controls on the camera's right edge, plus a reveal target when collapsed.
struct EdgeToolbar: View {
    let isVisible: Bool
    let nextSet: NextSetButton
    /// The skip button's card is open, so the guide stands back.
    var isSkipCardOpen = false
    let onAction: (WorkoutCameraControl) -> Void
    let onReveal: () -> Void

    var body: some View {
        Group {
            if isVisible {
                VStack(spacing: WorkoutHUDLayout.dockButtonGap) {
                    item("menu_book", label: "Exercise guide", control: .exerciseGuide)
                        .fadedBySkipCard(isSkipCardOpen)
                    nextSet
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
