import SwiftUI

extension View {
    /// Home's light look for a menu screen, sheet or pushed page: the ambient ground, the light color scheme (system
    /// bars included) and the Re:Phase control tint.
    func lightMenuScreen() -> some View {
        background { HomeBackground() }
            .tint(RePhaseColors.buttonStart)
            .toolbarColorScheme(.light, for: .navigationBar)
            .environment(\.colorScheme, .light)
            .preferredColorScheme(.light)
    }
}
