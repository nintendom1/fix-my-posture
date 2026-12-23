import SwiftUI

struct SettingsRow: View {
    let icon: String
    let title: String
    let iconColor: Color
    var value: String? = nil
    var valueAnchor: String? = nil
    var toggle: Binding<Bool>? = nil
    var showsChevron = false
    var showsSeparator = false
    var isDisabled = false
    var action: (() -> Void)? = nil

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var palette: ColorPalette { ColorTokens.palette(for: .light) }

    var body: some View {
        Group {
            if let toggle {
                Toggle(isOn: toggle) {
                    // Touches pass through to the row's own target beneath.
                    leadingContent.allowsHitTesting(false)
                }
                .toggleStyle(.switch)
                .tint(palette.brand)
                .padding(.horizontal, Self.margin)
                .frame(minHeight: Self.height)
                // Everything but the switch, which takes its own touches: the label and the strips above and below the
                // switch. Silent, as the switch is.
                .background {
                    RowTapLayer { toggle.wrappedValue.toggle() }.designAuditTapTarget()
                }
                .designAnchor("settings.row.\(title)", role: .control)
            } else if let action, !isDisabled {
                TapButton(action: action) {
                    paddedContent.contentShape(Rectangle())
                }
                .buttonStyle(.tap(.card))
                .designAnchor("settings.row.\(title)", role: .control)
            } else {
                paddedContent
            }
        }
        .padding(.top, showsSeparator ? 1 : 0)
        .overlay(alignment: .top) {
            if showsSeparator {
                Rectangle()
                    .fill(RePhaseColors.separator)
                    .frame(height: 1)
            }
        }
        .opacity(isDisabled ? 0.55 : 1)
        .accessibilityElement(children: .contain)
    }

    private static let height: CGFloat = 52
    private static let margin: CGFloat = 14

    private var paddedContent: some View {
        rowContent
            .frame(minHeight: Self.height)
            .padding(.horizontal, Self.margin)
    }

    private var rowContent: some View {
        HStack(spacing: 12) {
            // At accessibility sizes the value goes under the title, so neither is squeezed.
            if let value, dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) {
                    leadingContent
                    valueLabel(value)
                }
            } else {
                leadingContent
                Spacer(minLength: 8)
                if let value {
                    valueLabel(value)
                }
            }
            if showsChevron {
                Image(material: "chevron_right")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(palette.textSubtle)
            }
        }
        .contentShape(Rectangle())
    }

    private var leadingContent: some View {
        HStack(spacing: 12) {
            Image(material: icon)
                .font(.system(size: 17, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(iconColor, in: RoundedRectangle(cornerRadius: 9, style: .continuous))

            Text(title)
                .font(HomeStyle.sans(.body, weight: .medium))
                .foregroundStyle(palette.textPrimary)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func valueLabel(_ value: String) -> some View {
        let label = Text(value)
            .font(HomeStyle.body)
            .foregroundStyle(palette.textMuted)
            .lineLimit(1)
        if let valueAnchor {
            label.designAnchor(valueAnchor)
        } else {
            label
        }
    }
}

/// A switch row's tap target, under the switch. A plain UIKit view, so a test can ask the window what a touch reaches.
/// VoiceOver passes it by: the native switch is what it finds and operates.
private struct RowTapLayer: UIViewRepresentable {
    let action: () -> Void

    func makeUIView(context: Context) -> RowTapView { RowTapView() }

    func updateUIView(_ view: RowTapView, context: Context) {
        view.action = action
        view.isUserInteractionEnabled = context.environment.isEnabled
    }
}

final class RowTapView: UIView {
    var action: () -> Void = {}

    override init(frame: CGRect) {
        super.init(frame: frame)
        isAccessibilityElement = false
        accessibilityElementsHidden = true
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tap)))
    }

    required init?(coder: NSCoder) { nil }

    @objc func tap() { action() }
}
