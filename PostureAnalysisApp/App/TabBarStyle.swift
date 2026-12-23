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

/// Animation the shell uses when the selected tab changes. The incoming tab fades in, sharpens and slides
/// `tabChangeOffset` points from the side of the chosen tab, easing out over `tabChangeDuration`. Reduce Motion fades
/// only.
enum ShellMotion {
    static let tabChangeDuration = Motion.tabChangeDuration
    static let tabChangeOffset = Motion.tabChangeOffset
    /// Not zero, so the screen and its blur are really drawn once before the motion starts, and above the 0.01 under
    /// which UIKit ignores touches.
    static let waitingOpacity = 0.02

    /// The horizontal start offset of the incoming tab: it slides in from the side the chosen tab sits on, so
    /// choosing a tab to the right brings the screen in from the right. Zero with Reduce Motion, or when nothing changes.
    /// Beside the Duo's strip `TabArrival.following` turns it towards the strip.
    static func incomingOffset(from previous: Int, to next: Int, reduced: Bool) -> Double {
        guard !reduced, previous != next else { return 0 }
        return next > previous ? tabChangeOffset : -tabChangeOffset
    }

    /// The blur the incoming tab starts with. Zero with Reduce Motion.
    static func incomingBlur(reduced: Bool) -> Double {
        reduced ? 0 : Double(Motion.blurRadius)
    }

    /// The incoming tab's look when `progress` of `tabChangeDuration` has passed. At 1 it is exactly at rest.
    static func values(at progress: Double, offset: Double, blur: Double) -> TabMotionValues {
        guard progress < 1 else { return .rest }
        let time = max(0, progress)
        let move = Motion.tabChangeCurve.value(at: time)
        let fade = Motion.tabChangeCurve.value(at: min(1, time * tabChangeDuration / Motion.tabChangeFadeDuration))
        return TabMotionValues(
            opacity: waitingOpacity + (1 - waitingOpacity) * fade,
            blur: blur * (1 - move),
            xOffset: offset * (1 - move)
        )
    }
}

struct TabMotionValues: Equatable {
    var opacity: Double
    var blur: Double
    var xOffset: Double

    static let rest = TabMotionValues(opacity: 1, blur: 0, xOffset: 0)
}

/// Where one tab's change stands: waiting at its start until the screen has been drawn, then shown.
struct TabArrival: Equatable {
    private(set) var isShown = true
    private(set) var offset = 0.0
    private(set) var blur = 0.0
    /// Counts the changes, so a wait that belongs to an earlier selection starts nothing.
    private(set) var generation = 0

    mutating func arrive(offset: Double, blur: Double) {
        self.offset = offset
        self.blur = blur
        isShown = false
        generation += 1
    }

    /// An unselected tab waits hidden, so it is never seen at rest before its next change.
    mutating func leave() {
        isShown = false
        generation += 1
    }

    /// The same change under the settings and the window as they are now, which may differ from those at the selection:
    /// without its slide and blur when Reduce Motion is on, and sliding from the strip's side beside the Duo's strip.
    /// A screen that starts away from the strip no longer reaches under it, which shows a gap beside the bar and lays the
    /// screen out twice.
    func following(_ policy: MotionPolicy, strip: WindowChrome.Strip.Side?) -> TabArrival {
        var now = self
        if policy == .reduced {
            now.offset = 0
            now.blur = 0
        } else if let strip {
            now.offset = strip == .trailing ? abs(offset) : -abs(offset)
        }
        return now
    }

    mutating func screenWasDrawn(_ drawn: Int) {
        if drawn == generation { isShown = true }
    }
}
