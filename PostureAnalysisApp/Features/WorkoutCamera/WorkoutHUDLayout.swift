import SwiftUI

/// Where the workout camera screen puts its parts, as a resolved value with no views in it. Every coordinate is in
/// the screen's own space: its origin is the safe area's top-left corner, and `size` is the safe area's size.
///
/// - `classic`: every ordinary iPhone, and a foldable's outer screen or one half of its inner screen.
/// - `split`: half open like a laptop. The stage is the upright half above the fold; the controls are the flat half below.
/// - `dock`: a strip of at least 60 pt (84 pt measured) down the trailing edge, on the closed, flat or split screen; the top-bar and toolbar controls sit in that strip.
struct WorkoutHUDLayout: Equatable {
    enum Kind: Equatable {
        case classic
        case split
        case dock
    }

    /// The rectangles content is placed in.
    struct Regions: Equatable {
        /// The preview and everything drawn over it: ghost, thresholds, skeleton, hold ring, tips and counts.
        var stage: CGRect
        /// The rep card, Pause, Too hard, the offer and effort cards, and the toolbar.
        var controls: CGRect
        /// A side strip for the top-bar and toolbar controls; nil when they float over the stage.
        var dock: CGRect?
    }

    /// The trailing safe inset that makes a wide window a dock. The real inset is not measured yet.
    static let dockMinimumInset: CGFloat = 60
    /// Room kept clear on each side of the fold.
    static let foldMargin: CGFloat = 20
    /// The system clock and battery block of the upright inner screen, in window space.
    static let clockBlock = CGRect(x: 525, y: 0, width: 144, height: 82)
    /// How far down the trailing strip the clock block reaches: 196 pt on the closed screen, 124 pt flat or split. The
    /// larger one serves both, so a dock never reads the device.
    static let dockClockHeight: CGFloat = 196
    /// Room the bottom controls (Start, Done, rest) need, which cards and the Too hard button keep clear of.
    static let bottomControlsClearance: CGFloat = 196
    /// The width the toolbar column and its gap take from the rep card, so the two never overlap in a split.
    static let toolbarColumn: CGFloat = 64
    /// Height of the edge toolbar's five buttons and the gaps between them.
    static let toolbarHeight: CGFloat = 260
    /// Pause on a split or dock, larger than the classic `Metrics.Size.cameraPrimary`.
    static let largePrimarySize: CGFloat = 96

    var kind: Kind = .classic
    /// The safe area around the screen's space.
    var insets = EdgeInsets()
    /// The fold's band in the screen's space; split only.
    var fold: CGRect?

    static let classic = WorkoutHUDLayout()

    /// - Parameters:
    ///   - size: the whole window, safe areas included.
    ///   - safeInsets: the window's safe area.
    static func make(size: CGSize, safeInsets: EdgeInsets, shape: WindowShape) -> WorkoutHUDLayout {
        switch shape {
        case .laptop(let fold):
            let band = fold.offsetBy(dx: -safeInsets.leading, dy: -safeInsets.top)
            return WorkoutHUDLayout(kind: .split, insets: safeInsets, fold: band)
        case .phone, .short, .wide:
            // The closed screen, the flat screen and a split all keep a strip down the trailing edge.
            let kind: Kind = safeInsets.trailing >= dockMinimumInset ? .dock : .classic
            return WorkoutHUDLayout(kind: kind, insets: safeInsets)
        }
    }

    // MARK: Placement

    /// Space above the top bar. A foldable also clears the clock block.
    var topInset: CGFloat {
        kind == .classic ? 4 : 4 + max(0, Self.clockBlock.maxY - insets.top)
    }
    /// The Too hard button's distance from the leading edge.
    let tooHardLeading: CGFloat = 20
    /// The camera scrims' heights, capped to the screen.
    let topScrimHeight: CGFloat = 220
    let bottomScrimHeight: CGFloat = 330

    /// The low edge of the fold's clearance band, where the flat half begins.
    var flatTop: CGFloat { (fold?.maxY ?? 0) + (fold == nil ? 0 : Self.foldMargin) }

    /// Cards and the Too hard button keep this much clear above the screen's bottom edge.
    var cardClearance: CGFloat { Self.bottomControlsClearance }
    /// Where cards may start from the top. A split keeps them below the fold.
    var cardsTop: CGFloat { flatTop }

    /// Pause's diameter.
    var primarySize: CGFloat { kind == .classic ? Metrics.Size.cameraPrimary : Self.largePrimarySize }

    /// Taken from the rep card's trailing side so the toolbar column fits beside it.
    var repCardTrailingReserve: CGFloat { kind == .split ? Self.toolbarColumn : 0 }

    /// A docked or split screen shows the toolbar all the time: its controls have no auto-hide.
    var pinsToolbar: Bool { kind != .classic }

    func regions(in size: CGSize) -> Regions {
        let whole = CGRect(origin: .zero, size: size)
        switch kind {
        case .classic:
            return Regions(stage: whole, controls: whole, dock: nil)
        case .split:
            let stageBottom = max(0, (fold?.minY ?? size.height) - Self.foldMargin)
            let top = min(size.height, flatTop)
            return Regions(stage: CGRect(x: 0, y: 0, width: size.width, height: stageBottom),
                           controls: CGRect(x: 0, y: top, width: size.width, height: size.height - top),
                           dock: nil)
        case .dock:
            let top = dockTop
            let strip = CGRect(x: size.width, y: top, width: insets.trailing,
                               height: max(0, size.height + insets.bottom - top))
            return Regions(stage: whole, controls: whole, dock: strip)
        }
    }

    /// The dock strip starts below the clock block.
    var dockTop: CGFloat { max(0, Self.dockClockHeight - insets.top) }

    /// Centre of the edge toolbar. Classic tucks it against the trailing edge, a little further out when hidden; a
    /// dock puts it in the strip below the top-bar controls; a split puts it in the flat half beside the rep card.
    func toolbarCenter(in size: CGSize, isVisible: Bool) -> CGPoint {
        switch kind {
        case .classic:
            return CGPoint(x: size.width - 14 - (isVisible ? 22 : 14), y: size.height / 2 - 2)
        case .split:
            let controls = regions(in: size).controls
            return CGPoint(x: size.width - 14 - 22, y: controls.midY)
        case .dock:
            let strip = regions(in: size).dock ?? .zero
            return CGPoint(x: strip.midX, y: strip.minY + dockTopControlsHeight + Self.toolbarHeight / 2)
        }
    }

    /// Height the dock's three top-bar controls and their gaps take from the strip's top.
    var dockTopControlsHeight: CGFloat { 10 + 3 * 54 }

    /// Where the top bar's Close, sound and mic buttons sit when a dock takes them, as a centre in the screen's space.
    /// Classic and split leave them in the bar, so they return nil.
    func dockedControlCenter(_ control: TopBarControl, in size: CGSize) -> CGPoint? {
        guard kind == .dock, let strip = regions(in: size).dock else { return nil }
        return CGPoint(x: strip.midX, y: strip.minY + 10 + 22 + CGFloat(control.dockSlot) * 54)
    }

    enum TopBarControl: CaseIterable {
        case close, speaker, microphone

        /// Position in the bar's centred row of Close, a 202 pt title, sound and mic, 8 pt apart.
        var barOffset: CGFloat {
            switch self {
            case .close: return 22
            case .speaker: return 44 + 8 + 202 + 8 + 22
            case .microphone: return 44 + 8 + 202 + 8 + 44 + 8 + 22
            }
        }

        var dockSlot: Int {
            switch self {
            case .close: return 0
            case .speaker: return 1
            case .microphone: return 2
            }
        }
    }

    /// How far a top-bar control moves from where the bar puts it.
    func topBarOffset(_ control: TopBarControl, in size: CGSize) -> CGSize {
        guard let target = dockedControlCenter(control, in: size) else { return .zero }
        let rowWidth: CGFloat = 358
        let naturalX = (size.width - rowWidth) / 2 + control.barOffset
        return CGSize(width: target.x - naturalX, height: target.y - (topInset + 22))
    }
}

extension View {
    /// Puts a view in `rect`, in the screen's space. A full-screen `rect` leaves the view where it was.
    func placed(in rect: CGRect) -> some View {
        frame(width: rect.width, height: rect.height)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .offset(x: rect.minX, y: rect.minY)
    }
}

/// Keeps a card clear of the fold and the bottom controls. A card that does not fit scrolls, so no button is lost.
struct WorkoutCardPlacement: ViewModifier {
    let layout: WorkoutHUDLayout
    /// The least room above a card on a classic screen.
    let classicTop: CGFloat
    /// True where the card sits at the bottom of its room, as the Too hard offer does.
    let hugsBottom: Bool

    func body(content: Content) -> some View {
        if layout.kind == .split {
            VStack(spacing: 0) {
                Color.clear.frame(height: layout.cardsTop).allowsHitTesting(false)
                // The room is proposed exactly, so a card too tall for it takes the scrolling choice.
                GeometryReader { room in
                    ViewThatFits(in: .vertical) {
                        content
                        ScrollView { content }.scrollBounceBehavior(.basedOnSize)
                    }
                    .frame(width: room.size.width, height: room.size.height, alignment: hugsBottom ? .bottom : .center)
                }
                .designAnchor("camera.cardRoom")
                .padding(.trailing, layout.repCardTrailingReserve)
                Color.clear.frame(height: layout.cardClearance).allowsHitTesting(false)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(spacing: 0) {
                Spacer(minLength: classicTop)
                    .allowsHitTesting(false)
                content
                if !hugsBottom {
                    Spacer(minLength: 0)
                        .allowsHitTesting(false)
                }
                // The bottom controls (Start, Done, rest) stay reachable.
                Spacer()
                    .frame(height: layout.cardClearance)
                    .allowsHitTesting(false)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
