import CoreGraphics

/// Where the workout camera screen puts its parts, as a value with no views in it. `classic` is every phone today;
/// the dock and split cases arrive with the Duo layouts, and each region below already has a place to move to.
struct WorkoutHUDLayout: Equatable {
    enum Kind: Equatable {
        case classic
    }

    /// The rectangles content is placed in, in the screen's own coordinates.
    struct Regions: Equatable {
        /// The preview and everything drawn over it: ghost, thresholds, skeleton, hold ring and tips.
        var stage: CGRect
        /// The top bar, chips and the bottom controls.
        var controls: CGRect
        /// A side dock for the edge toolbar; nil when the toolbar floats over the stage.
        var dock: CGRect?
    }

    var kind: Kind = .classic

    static let classic = WorkoutHUDLayout(kind: .classic)

    /// Room the bottom controls (Start, Done, rest) need, which cards and the Too hard button keep clear of.
    static let bottomControlsClearance: CGFloat = 196

    /// Space above the top bar.
    let topInset: CGFloat = 4
    /// The Too hard button's distance from the leading edge.
    let tooHardLeading: CGFloat = 20
    /// The camera scrims' heights, capped to the screen.
    let topScrimHeight: CGFloat = 220
    let bottomScrimHeight: CGFloat = 330

    func regions(in size: CGSize) -> Regions {
        let whole = CGRect(origin: .zero, size: size)
        switch kind {
        case .classic:
            return Regions(stage: whole, controls: whole, dock: nil)
        }
    }

    /// Centre of the edge toolbar: tucked against the trailing edge, and a little further out when hidden.
    func toolbarCenter(in size: CGSize, isVisible: Bool) -> CGPoint {
        CGPoint(x: size.width - 14 - (isVisible ? 22 : 14), y: size.height / 2 - 2)
    }
}
