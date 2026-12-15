import SwiftUI

extension TrainHomeScreen {
    /// "Home" with the cycle and day. The internal tab stays `.train`; only the visible title changed.
    @ViewBuilder
    func tabRootHeader(compact: Bool) -> some View {
        let header = TabRootHeader(
            title: "Home",
            height: dynamicTypeSize.isAccessibilitySize ? nil : 56,
            alignment: .top,
            compactBarAnchor: "train.compactBar",
            appearance: .light,
            leading: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(state.dateLabel)
                        .font(HomeStyle.sans(.footnote, weight: .semibold))
                        .foregroundStyle(HomeStyle.muted)
                    titleRow
                }
            },
            largeTrailing: { settingsButton(anchor: "train.settings") },
            compactTrailing: { settingsButton(anchor: "train.compactBar.settings") }
        )
        if compact { header.compactBar } else { header }
    }

    private var titleRow: some View {
        let title = Text("Home")
            .font(HomeStyle.serif(.largeTitle))
            .foregroundStyle(HomeStyle.ink)
            .accessibilityAddTraits(.isHeader)
            .designAnchor("train.title")
            .tabRootTitleFrame(in: "train.content")
        let chip = Text(state.story.summary)
            .font(HomeStyle.sans(.footnote, weight: .semibold))
            .foregroundStyle(HomeStyle.ink)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(RePhaseColors.memoryGlass.opacity(0.75), in: Capsule())
            .designAnchor("train.cycleDay")
        return Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) { title; chip }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 10) { title; chip }
            }
        }
    }

    func settingsButton(anchor: String) -> some View {
        Button { send(.openSettings) } label: {
            Image(material: "settings")
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundStyle(HomeStyle.ink)
                .frame(width: 44, height: 44)
                .background(Color.white.opacity(0.7), in: Circle())
                .overlay(Circle().strokeBorder(Color.white, lineWidth: 1))
                .contentShape(Circle())
                .designAnchor(anchor)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(HomeAccessibility.settings)
    }
}
