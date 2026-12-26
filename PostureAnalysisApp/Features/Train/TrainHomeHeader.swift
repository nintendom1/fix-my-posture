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
            largeTrailing: { EmptyView() },
            compactTrailing: { EmptyView() }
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
}
