import Foundation

struct TabBarColor: Equatable {
    let red: Double
    let green: Double
    let blue: Double
    let alpha: Double

    init(hex: UInt32, alpha: Double = 1) {
        red = Double((hex >> 16) & 0xFF) / 255
        green = Double((hex >> 8) & 0xFF) / 255
        blue = Double(hex & 0xFF) / 255
        self.alpha = alpha
    }

    var hex: UInt32 {
        (UInt32((red * 255).rounded()) << 16)
            | (UInt32((green * 255).rounded()) << 8)
            | UInt32((blue * 255).rounded())
    }
}

struct TabBarTitleFont: Equatable {
    enum Weight: Equatable { case heavy }

    let pointSize: Double
    let weight: Weight
    let rounded: Bool
}

/// UIKit-independent tab bar values so the visual contract can be tested directly.
struct TabBarStyle: Equatable {
    enum Blur: Equatable {
        case darkMaterial
        case lightMaterial
    }

    let background: TabBarColor
    let backgroundBlur: Blur
    let hairlineColor: TabBarColor
    let inactiveColor: TabBarColor
    let titleFont: TabBarTitleFont

    /// The shell's light Re:Phase tab bar: porcelain glass, muted ink for the inactive items.
    static let design = TabBarStyle(
        background: TabBarColor(hex: RePhaseColors.Hex.porcelain, alpha: 0.88),
        backgroundBlur: .lightMaterial,
        hairlineColor: TabBarColor(hex: RePhaseColors.Hex.mutedInk, alpha: 0.18),
        inactiveColor: TabBarColor(hex: RePhaseColors.Hex.mutedInk),
        titleFont: TabBarTitleFont(pointSize: 11, weight: .heavy, rounded: true)
    )

    /// The selected item's tint. Posture keeps its own blue; every other tab uses the navigation teal.
    func tintHex(for tab: AppTab) -> UInt32 {
        tab == .posture ? RePhaseColors.Hex.buttonStart : RePhaseColors.Hex.navSelected
    }
}

/// Animation the shell uses when the selected tab changes. A tab change takes 0.2 s or less and is interruptible:
/// a new selection replaces the running animation instead of waiting behind it.
enum ShellMotion {
    static let tabChangeDuration = 0.2
}
