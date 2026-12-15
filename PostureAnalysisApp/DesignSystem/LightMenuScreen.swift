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

    /// Rows grouped in one light glass panel.
    func menuCard(opacity: Double = 0.6) -> some View {
        clipShape(RePhasePanelShape()).homeGlass(opacity: opacity)
    }
}

extension RePhaseColors {
    /// The hairline between rows of a menu card.
    static let separator = ink.opacity(0.1)
    /// The quiet fill behind a small control (icon button, unselected chip) on light glass.
    static let controlFill = ink.opacity(0.07)
}
