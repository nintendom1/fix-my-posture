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
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                    .foregroundStyle(ColorTokens.palette().textPrimary)
                Spacer(minLength: 8)
                Text("\(Int((value * 100).rounded()))%")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(ColorTokens.palette().textMuted)
            }
            Slider(value: $value, in: 0...1)
                .tint(ColorTokens.palette().tabActive)
                .accessibilityLabel(title)
                .accessibilityValue("\(Int((value * 100).rounded())) percent")
                .accessibilityIdentifier(identifier)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(minHeight: 52)
        .opacity(isDisabled ? 0.45 : 1)
        .disabled(isDisabled)
        .overlay(alignment: .top) {
            if showsSeparator {
                Rectangle().fill(Color.white.opacity(0.07)).frame(height: 1)
            }
        }
    }
}
