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
                        .font(HomeStyle.metadata)
                        .foregroundStyle(HomeStyle.ink.opacity(0.7))
                    titleRow
                }
                .restsClear(in: "train.content")
            },
            largeTrailing: { settingsButton(anchor: "train.settings").restsClear(in: "train.content") },
            compactTrailing: { settingsButton(anchor: "train.compactBar.settings") }
        )
        if compact { header.compactBar } else { header }
    }

    /// The title alone: the cycle and day moved into the hero's cycle record.
    private var titleRow: some View {
        Text("Home")
            .font(HomeStyle.homeTitle)
            .foregroundStyle(HomeStyle.ink)
            .accessibilityAddTraits(.isHeader)
            .designAnchor("train.title", role: .text, reference: Text("Home").font(HomeStyle.homeTitle))
            .tabRootTitleFrame(in: "train.content")
    }

    func settingsButton(anchor: String) -> some View {
        TapButton(action: { send(.openSettings) }) {
            Image(material: "settings")
                .font(.system(size: 22, weight: .medium, design: .rounded))
                .foregroundStyle(HomeStyle.ink)
                .frame(width: 44, height: 44)
                .background(Color.white.opacity(0.7), in: Circle())
                .overlay(Circle().strokeBorder(Color.white, lineWidth: 1))
                .contentShape(Circle())
                .designAnchor(anchor, role: .control)
        }
        .buttonStyle(.tap(.icon))
        .accessibilityLabel(HomeAccessibility.settings)
    }
}
