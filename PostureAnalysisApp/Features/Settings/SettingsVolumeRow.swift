import SwiftUI

/// A titled 0...1 slider row for the Sound settings group.
struct SettingsVolumeRow: View {
    let title: String
    @Binding var value: Double
    var isDisabled = false
    var showsSeparator = true
    let identifier: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .font(HomeStyle.sans(.body, weight: .medium))
                    .foregroundStyle(ColorTokens.palette(for: .light).textPrimary)
                Spacer(minLength: 8)
                Text("\(Int((value * 100).rounded()))%")
                    .font(HomeStyle.metadata)
                    .monospacedDigit()
                    .foregroundStyle(ColorTokens.palette(for: .light).textMuted)
            }
            Slider(value: $value, in: 0...1)
                .tint(ColorTokens.palette(for: .light).tabActive)
                .accessibilityLabel(title)
                .accessibilityValue("\(Int((value * 100).rounded())) percent")
                .accessibilityIdentifier(identifier)
                .designAuditTapTarget()
                .designAnchor("settings.slider.\(identifier)", role: .control)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(minHeight: 52)
        .opacity(isDisabled ? 0.45 : 1)
        .disabled(isDisabled)
        .overlay(alignment: .top) {
            if showsSeparator {
                Rectangle().fill(RePhaseColors.separator).frame(height: 1)
            }
        }
    }
}
