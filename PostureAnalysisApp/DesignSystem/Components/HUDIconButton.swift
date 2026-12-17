import SwiftUI

/// A 44-point camera HUD control with the design's muted and disabled states.
struct HUDIconButton: View {
    let icon: String
    let label: String
    var isOff = false
    var isSelected = false
    var isEnabled = true
    var iconSize: CGFloat = 22
    var accessibilityHint = ""
    var accessibilityIdentifier: String?
    var cue: SynthCue? = .menuSelect
    let action: () -> Void

    var body: some View {
        TapButton(cue: cue, action: action) {
            Image(material: icon)
                .font(.system(size: iconSize, weight: .bold, design: .rounded))
                .foregroundStyle(isOff ? CameraGlass.danger : CameraGlass.ink)
                .frame(width: Metrics.Size.hudIconButton, height: Metrics.Size.hudIconButton)
                .background(CameraGlass.fill, in: Circle())
                .overlay(Circle().strokeBorder(isOff ? CameraGlass.danger
                                                     : CameraGlass.ink.opacity(isSelected ? 0.7 : 0),
                                               lineWidth: 2))
                .contentShape(Circle())
        }
        .buttonStyle(.tap(.icon))
        .disabled(!isEnabled)
        .accessibilityLabel(label)
        .accessibilityHint(accessibilityHint)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(accessibilityIdentifier ?? label)
    }
}
