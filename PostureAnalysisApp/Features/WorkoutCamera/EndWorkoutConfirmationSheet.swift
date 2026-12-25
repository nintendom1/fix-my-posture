import SwiftUI

/// Cancel ("Keep Going") comes first; ending is the second choice.
struct EndWorkoutConfirmationSheet: View {
    let message: String
    let onEndWorkout: () -> Void
    let onKeepGoing: () -> Void

    private var palette: ColorPalette { ColorTokens.palette(for: .light) }

    var body: some View {
        // Scrolls at the largest text sizes, so neither button is cut off.
        ScrollView {
            content
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(RePhaseColors.porcelain)
        .environment(\.colorScheme, .light)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 16) {
            Capsule()
                .fill(CameraGlass.ink.opacity(0.22))
                .frame(width: 40, height: 5)
                .frame(maxWidth: .infinity)
                .padding(.top, 10)

            VStack(alignment: .leading, spacing: 5) {
                Text("End this workout?")
                    .font(Typography.title2)
                    .foregroundStyle(palette.textPrimary)
                Text(message)
                    .font(Typography.body)
                    .foregroundStyle(palette.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("endWorkoutMessage")
            }

            VStack(spacing: 8) {
                TapButton(cue: .menuBack, action: onKeepGoing) {
                    Text("Keep Going")
                        .font(.system(size: 16, weight: .black, design: .rounded))
                        .foregroundStyle(palette.textPrimary)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(CameraGlass.rowFill, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .strokeBorder(palette.borderCard, lineWidth: 1))
                }
                .buttonStyle(.tap(.control))
                .accessibilityIdentifier("keepGoingButton")
                .designAnchor("camera.end.keepGoing")

                TapButton(action: onEndWorkout) {
                    Label("End Workout", systemImage: "flag.checkered")
                        .font(.system(size: 16, weight: .black, design: .rounded))
                        .foregroundStyle(palette.danger)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(palette.danger.opacity(0.12), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .strokeBorder(palette.danger.opacity(0.18), lineWidth: 1))
                }
                .buttonStyle(.tap(.control))
                .accessibilityIdentifier("confirmEndWorkoutButton")
                .designAnchor("camera.end.confirm")
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}
