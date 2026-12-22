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
    enum Weight: Equatable { case medium, semibold, heavy }

    let pointSize: Double
    let weight: Weight
    let rounded: Bool
}

/// The rounded pill behind the selected item's icon and label.
struct TabBarSelectionPlate: Equatable {
    let color: TabBarColor
    let width: Double
    let height: Double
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
    let selectedColor: TabBarColor
    let inactiveColor: TabBarColor
    let selectionPlate: TabBarSelectionPlate
    let titleFont: TabBarTitleFont
    let selectedTitleFont: TabBarTitleFont

    /// The shell's light Re:Phase tab bar: porcelain glass, the selected item in ink on a mint plate, and the others
    /// in faded muted ink.
    static let design = TabBarStyle(
        background: TabBarColor(hex: RePhaseColors.Hex.porcelain, alpha: 0.88),
        backgroundBlur: .lightMaterial,
        hairlineColor: TabBarColor(hex: RePhaseColors.Hex.mutedInk, alpha: 0.18),
        selectedColor: TabBarColor(hex: RePhaseColors.Hex.ink),
        inactiveColor: TabBarColor(hex: RePhaseColors.Hex.mutedInk, alpha: 0.45),
        // Fits inside one of five items on the narrowest phone (375 pt) and inside the 49 pt bar.
        selectionPlate: TabBarSelectionPlate(color: TabBarColor(hex: RePhaseColors.Hex.mint), width: 72, height: 46),
        titleFont: TabBarTitleFont(pointSize: 11, weight: .medium, rounded: true),
        selectedTitleFont: TabBarTitleFont(pointSize: 11, weight: .semibold, rounded: true)
    )

    /// The tab screens' accent. Posture keeps its own blue; every other tab uses the navigation teal. The bar's items
    /// take their colors from `selectedColor` and `inactiveColor`, not from this.
    func tintHex(for tab: AppTab) -> UInt32 {
        tab == .posture ? RePhaseColors.Hex.buttonStart : RePhaseColors.Hex.navSelected
    }
}

/// Animation the shell uses when the selected tab changes. A tab change takes 0.1 s: the incoming tab blurs in and
/// slides `tabChangeOffset` points from the side of the chosen tab. It is interruptible: a new selection replaces the
/// running change instead of waiting behind it. Reduce Motion fades only.
enum ShellMotion {
    static let tabChangeDuration = Motion.tabChangeDuration
    static let tabChangeOffset = Motion.tabChangeOffset

    /// The horizontal start offset of the incoming tab: it slides in from the side the chosen tab sits on, so
    /// choosing a tab to the right brings the screen in from the right. Zero with Reduce Motion, or when nothing changes.
    static func incomingOffset(from previous: Int, to next: Int, reduced: Bool) -> Double {
        guard !reduced, previous != next else { return 0 }
        return next > previous ? tabChangeOffset : -tabChangeOffset
    }

    /// The blur the incoming tab starts with. Zero with Reduce Motion.
    static func incomingBlur(reduced: Bool) -> Double {
        reduced ? 0 : Double(Motion.blurRadius)
    }
}
