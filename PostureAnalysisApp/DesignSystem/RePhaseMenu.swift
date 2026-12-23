import SwiftUI

/// Plays a menu's synthesized effect. The shell supplies the real one; previews and tests stay silent.
struct PlayCueAction {
    var play: (SynthCue) -> Void = { _ in }

    func callAsFunction(_ cue: SynthCue) { play(cue) }
}

private struct PlayCueEnvironmentKey: EnvironmentKey {
    static let defaultValue = PlayCueAction()
}

extension EnvironmentValues {
    var playCue: PlayCueAction {
        get { self[PlayCueEnvironmentKey.self] }
        set { self[PlayCueEnvironmentKey.self] = newValue }
    }
}

extension View {
    /// Home's light look for a menu screen or sheet: the ambient ground, light system controls and the navy tint.
    func rePhaseMenuScreen() -> some View {
        background { HomeBackground().reachesSheetEdges() }
            .environment(\.colorScheme, .light)
            .tint(RePhaseColors.navSelected)
    }
}
