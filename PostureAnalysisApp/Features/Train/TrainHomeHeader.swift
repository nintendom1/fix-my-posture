import SwiftUI

extension TrainHomeScreen {
    @ViewBuilder
    func tabRootHeader(compact: Bool) -> some View {
        let header = TabRootHeader(
            title: "Train",
            height: 64,
            alignment: .top,
            compactBarAnchor: "train.compactBar",
            leading: {
                VStack(alignment: .leading, spacing: 0) {
                    Text(state.dateLabel)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(ColorTokens.palette().textSecondary)
                    Text("Train")
                        .textStyle(.largeTitle)
                        .foregroundStyle(ColorTokens.palette().textPrimary)
                        .scaleEffect(x: 1.16, y: 1, anchor: .leading)
                        .frame(width: 98.5, height: 40, alignment: .leading)
                        .designAnchor("train.title")
                        .tabRootTitleFrame(in: "train.content")
                }
            },
            largeTrailing: { settingsButton(anchor: "train.settings").padding(.top, 20) },
            compactTrailing: { settingsButton(anchor: "train.compactBar.settings") }
        )
        if compact { header.compactBar } else { header }
    }

    func settingsButton(anchor: String) -> some View {
        Button { send(.openSettings) } label: {
            Image(material: "settings")
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundStyle(ColorTokens.palette().textPrimary)
                .frame(width: 44, height: 44)
                .background(Color.white.opacity(0.08), in: Circle())
                .contentShape(Circle())
                .designAnchor(anchor)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Settings")
    }
}
