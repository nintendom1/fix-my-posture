import SwiftUI
@testable import PostureAnalysisApp

enum SettingsFixtures {
    static let ids: Set<String> = ["settings"]

    @MainActor
    static func screen(router: AppRouter? = nil) -> some View {
        SettingsScreen(viewModel: SettingsViewModel(
            preferences: InMemoryPreferences(),
            router: router ?? AppRouter()
        ))
    }

    /// Settings as the shell shows it: the last tab, with its own navigation stack.
    @MainActor
    static func tabView(router: AppRouter? = nil) -> some View {
        TabView(selection: .constant(AppTab.settings)) {
            ForEach(AppTab.allCases) { tab in
                Group {
                    if tab == .settings { screen(router: router) } else { Color.clear }
                }
                .tabItem {
                    Label { Text(tab.title) } icon: { Image(material: tab.materialIcon) }
                }
                .tag(tab)
            }
        }
    }
}
