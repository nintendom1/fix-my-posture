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
            VolumeSlider(value: $value, label: title, identifier: identifier,
                         tint: UIColor(ColorTokens.palette(for: .light).tabActive))
                .frame(height: VolumeSlider.touchHeight)
                .designAuditTapTarget()
                .designAnchor("settings.slider.\(identifier)", role: .control)
                // The row is laid out as for the slider's own height; only the touch area is taller.
                .padding(.vertical, -(VolumeSlider.touchHeight - VolumeSlider.drawnHeight) / 2)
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

/// The system slider in a 44 pt frame. SwiftUI's `Slider` keeps its own height whatever frame it is given, so touches
/// just above and below it were lost.
private struct VolumeSlider: UIViewRepresentable {
    static let touchHeight: CGFloat = 44
    @MainActor static let drawnHeight = UISlider().intrinsicContentSize.height

    @Binding var value: Double
    let label: String
    let identifier: String
    let tint: UIColor

    func makeCoordinator() -> Coordinator { Coordinator(value: $value) }

    func makeUIView(context: Context) -> UISlider {
        let slider = UISlider()
        slider.addTarget(context.coordinator, action: #selector(Coordinator.changed), for: .valueChanged)
        slider.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return slider
    }

    func updateUIView(_ slider: UISlider, context: Context) {
        context.coordinator.value = $value
        if abs(Double(slider.value) - value) > 0.0001 { slider.value = Float(value) }
        slider.isEnabled = context.environment.isEnabled
        slider.minimumTrackTintColor = tint
        slider.accessibilityLabel = label
        slider.accessibilityValue = "\(Int((value * 100).rounded())) percent"
        slider.accessibilityIdentifier = identifier
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UISlider, context: Context) -> CGSize? {
        CGSize(width: proposal.replacingUnspecifiedDimensions().width, height: Self.touchHeight)
    }

    @MainActor
    final class Coordinator: NSObject {
        var value: Binding<Double>

        init(value: Binding<Double>) { self.value = value }

        @objc func changed(_ slider: UISlider) { value.wrappedValue = Double(slider.value) }
    }
}
