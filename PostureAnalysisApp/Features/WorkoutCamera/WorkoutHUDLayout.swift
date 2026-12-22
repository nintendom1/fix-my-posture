import SwiftUI

/// Where the workout camera screen puts its parts, as a resolved value with no views in it. Every coordinate is in
/// the screen's own space: its origin is the safe area's top-left corner, and `size` is the safe area's size. A region
/// may reach past that space (a negative origin, or beyond `size`) to cover the safe area behind the clock.
///
/// - `classic`: every ordinary iPhone, and a foldable's inner screen held upright.
/// - `dock`: a strip (`WindowChrome.strip`, 84 pt measured) down one side, on the closed, flat, split or tent screen; the top-bar and toolbar controls sit in that strip.
/// - `split`: half open like a laptop. The stage is the whole upper half; the controls are the flat half below the fold.
/// - `book`: half open like a book. The stage is the half right of the fold; the controls are the left half, and Close,
///   sound and mic stand in the strip.
///
/// `slimBar` is the one-row bottom bar of the shapes that are not an ordinary phone: `short`, `tall`, flat `wide` and tent.
struct WorkoutHUDLayout: Equatable {
    enum Kind: Equatable {
        case classic
        case split
        case dock
        case book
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

    /// A place for each element of a split or a book, as rectangles in the screen's space.
    struct Slots: Equatable {
        /// The exercise name, which is a button when the camera view can be chosen.
        var title: CGRect
        /// The Listening, Heard and REC chips.
        var chips: CGRect
        /// The coaching cue pill, on the stage and clear of the clock block and the cutout.
        var cue: CGRect
        /// The large rep count.
        var count: CGRect
        /// Where "Too hard?" starts, beside the count.
        var tooHard: CGRect
        var pause: CGRect
        var progress: CGRect
        /// The set, weight and side counts.
        var setLine: CGRect
        /// The small measurements row.
        var measurements: CGRect
        /// The eight buttons: Close, sound, mic, guide, restart, skip, change exercise, measurements.
        var buttons: CGRect
        var buttonsAxis: Axis
        /// Where the effort, bonus and Too hard cards open.
        var cardRoom: CGRect
    }

    /// Room kept clear on each side of the fold.
    static let foldMargin: CGFloat = 20
    /// The upright inner screen's clock block, which every non-classic top bar but a tent's clears whatever the posture;
    /// change the `DuoPostures.laptop` row and this follows.
    static var topBarClockReference: CGRect { DuoPostures.laptopClock }
    /// Room the bottom controls (Start, Done, rest) need, which cards and the Too hard button keep clear of.
    static let bottomControlsClearance: CGFloat = 196
    /// Height of the slim bar, padding included, and of the bar while it also shows the set and next lines.
    static let slimBarHeight: CGFloat = 80
    static let slimBarRestingHeight: CGFloat = 104
    /// The slim bar's gap below it. Cards keep clear of the taller height plus this.
    static let slimBarBottomPadding: CGFloat = 6
    /// Pause on the slim bar.
    static let slimPrimarySize: CGFloat = 56
    /// How far down "Too hard?" floats on a slim shape, as a fraction of the height, measured to its centre.
    static let tooHardCenterFraction: CGFloat = 0.55
    /// The edge toolbar's width and its gap to the edge, which "Too hard?" clears when the toolbar auto-hides.
    static let edgeToolbarWidth: CGFloat = 44
    static let edgeToolbarGap: CGFloat = 14
    /// The width the toolbar column and its gap take from the rep card, so the two never overlap in a split.
    static let toolbarColumn: CGFloat = 64
    /// The gap between a dock's buttons, and the column's padding, where the strip has room.
    static let dockButtonGap: CGFloat = 10
    /// A dock's eight buttons with those gaps and the padding above the first.
    static let dockColumnHeight: CGFloat = 8 * controlButton + 8 * dockButtonGap
    /// Pause on a dock, a split or a book, larger than the classic `Metrics.Size.cameraPrimary`.
    static let largePrimarySize: CGFloat = 96
    /// Pause on a split or a book, where the control half has room for it.
    static let splitPrimarySize: CGFloat = 110
    /// Margins and sizes of a split's and a book's control half.
    /// The cue's slot is tall enough for the Ready pill's two lines, which a shorter frame would centre and push up.
    static let cueHeight: CGFloat = 130
    static let sideMargin: CGFloat = 20
    static let controlButton: CGFloat = 44
    static let progressHeight: CGFloat = 10
    static let setLineHeight: CGFloat = 18
    /// A book's set line is up to three short lines high, stacked.
    static let bookSetLineHeight: CGFloat = 56
    /// A split's rows from the bottom up: the button row, the set line, the progress bar and the count row.
    static let splitBottomPadding: CGFloat = 10

    var kind: Kind = .classic
    /// The safe area around the screen's space.
    var insets = EdgeInsets()
    /// The fold's band in the screen's space; split and book.
    var fold: CGRect?
    /// A vertical fold's band in the screen's space, for a book.
    var gutter: CGRect?
    /// True for the one-row bottom bar.
    var slimBar = false
    /// True when the picture runs behind the clock, up to the window's top edge (`tall`).
    var stageBehindClock = false
    /// True for a short, wide window (tent mode): the flat arrangement, with the picture down to the window's bottom
    /// edge and the question cards in their wide form.
    var isTent = false
    /// True when the dock strip is on the left, a tent turned the other way: Pause and "Too hard?" follow it.
    var isMirrored = false
    /// How far down the window the top bar keeps clear; nil is the upright screen's clock block.
    var topBarClearance: CGFloat?
    /// A dock's cards start below the clock and end short of an active split division, in the screen's space.
    var cardTopClearance: CGFloat = 0
    var cardLeadingClearance: CGFloat = 0
    /// The clock block and the camera cutout in window space, from the window's chrome; nil on a classic screen.
    var clock: CGRect?
    var cutout: CGRect?
    /// A dock's stretch of the window: the largest the occlusions leave of its strip, so the column starts below a
    /// clock at the top and ends above one at the bottom.
    var dockStretch: ClosedRange<CGFloat>?

    static let classic = WorkoutHUDLayout()

    /// The old signature, through `WindowChrome.legacy`.
    /// - Parameters:
    ///   - size: the whole window, safe areas included.
    ///   - safeInsets: the window's safe area.
    static func make(size: CGSize, safeInsets: EdgeInsets, shape: WindowShape) -> WorkoutHUDLayout {
        make(chrome: .legacy(size: size, safeInsets: safeInsets, shape: shape))
    }

    /// The shape picks the kind first; the strip is consulted only for the shapes that stay flat.
    static func make(chrome: WindowChrome) -> WorkoutHUDLayout {
        let size = chrome.size, safeInsets = chrome.safeInsets
        var layout: WorkoutHUDLayout
        switch chrome.shape {
        case .laptop(let fold):
            let band = fold.offsetBy(dx: -safeInsets.leading, dy: -safeInsets.top)
            layout = WorkoutHUDLayout(kind: .split, insets: safeInsets, fold: band)
        case .wide(gutter: let band?):
            // A book stays a book although its strip is on the trailing edge.
            let local = band.offsetBy(dx: -safeInsets.leading, dy: -safeInsets.top)
            layout = WorkoutHUDLayout(kind: .book, insets: safeInsets, fold: local, gutter: local)
            layout.takeStrip(of: chrome, buttons: TopBarControl.allCases.count)
        case .phone, .short, .tall, .wide(gutter: nil), .shortWide:
            // The closed screen, the flat screen, a split and a tent all keep a strip down one side.
            let kind: Kind = chrome.strip != nil ? .dock : .classic
            let slim: Bool
            switch chrome.shape {
            case .short, .tall, .wide, .shortWide: slim = true
            case .phone, .laptop: slim = false
            }
            layout = WorkoutHUDLayout(kind: kind, insets: safeInsets, slimBar: slim)
            if case .tall = chrome.shape { layout.stageBehindClock = true }
            let content = chrome.content
            if case .shortWide = chrome.shape {
                layout.isTent = true
                // A tent's clock is in its strip or at the bottom, so the title need not drop below an upright one.
                // The clearance keeps it off the screen's edge and the glow.
                layout.topBarClearance = max(WindowChrome.clearance,
                                             chrome.topClearance(over: content.minX...content.maxX))
            }
            if kind == .dock { layout.takeStrip(of: chrome, buttons: 8) }
            if layout.kind == .dock {
                // A clock beside the content still reaches into it by the clearance. One point more, so that rounding
                // cannot put a card back inside it.
                let reach = content.minX - WindowChrome.clearance...content.maxX + WindowChrome.clearance
                let below = chrome.topClearance(over: reach)
                layout.cardTopClearance = below > 0 ? max(0, below + 1 - safeInsets.top) : 0
                layout.cardLeadingClearance = chrome.divisions
                    .filter { $0.isActive && $0.frame.height > $0.frame.width && $0.frame.minX <= content.minX }
                    .map { max(0, $0.frame.maxX - content.minX) }
                    .max() ?? 0
            }
        }
        if layout.kind != .classic {
            layout.clock = chrome.clock
            layout.cutout = chrome.cutout
        }
        return layout
    }

    /// Gives `buttons` the largest stretch the occlusions leave of the strip. Where that cannot hold them at 44 pt they
    /// stay off it, floating as on a window without one: no phone measured so far has so little.
    private mutating func takeStrip(of chrome: WindowChrome, buttons: Int) {
        guard let strip = chrome.strip else { return }
        let x = strip.rect.midX - Self.controlButton / 2
        dockStretch = chrome.freeSpans(over: x...x + Self.controlButton, margin: 0)
            .max { $0.upperBound - $0.lowerBound < $1.upperBound - $1.lowerBound }
        isMirrored = chrome.isMirrored
        if (dockStrip(in: chrome.content.size)?.height ?? 0) < CGFloat(buttons) * Self.controlButton {
            dockStretch = nil
            isMirrored = false
            if kind == .dock { kind = .classic }
        }
    }

    /// True for the two layouts that put every element in a place of its own.
    var placesElements: Bool { kind == .split || kind == .book }

    // MARK: Placement

    /// Space above the top bar. A foldable also clears the clock block.
    var topInset: CGFloat {
        kind == .classic ? 4 : 4 + max(0, (topBarClearance ?? Self.topBarClockReference.maxY) - insets.top)
    }
    /// The camera scrims' heights, capped to the screen. A split and a book darken only the stage's top, where the
    /// clock sits; the slim bar needs only a short one behind it.
    var topScrimHeight: CGFloat {
        switch kind {
        case .split, .book: return clockBottom + 24
        case .classic, .dock: return 220
        }
    }
    var bottomScrimHeight: CGFloat {
        if placesElements { return 0 }
        return slimBar ? Self.slimBarRestingHeight + 40 : 330
    }

    /// How far down the window the clock block reaches; 0 without one.
    private var clockBottom: CGFloat { clock?.maxY ?? 0 }

    /// The low edge of the fold's clearance band, where the flat half begins.
    var flatTop: CGFloat { (fold?.maxY ?? 0) + (kind == .split ? Self.foldMargin : 0) }

    /// Cards and the Too hard button keep this much clear above the screen's bottom edge: the slim bar's tallest
    /// height with its padding, or the classic bottom controls.
    var cardClearance: CGFloat {
        slimBar ? Self.slimBarRestingHeight + Self.slimBarBottomPadding : Self.bottomControlsClearance
    }
    /// Where cards may start from the top. A split keeps them below the fold.
    var cardsTop: CGFloat { flatTop }

    /// Where a card opens in a split or a book; nil elsewhere.
    func cardRoom(in size: CGSize) -> CGRect? { slots(in: size)?.cardRoom }

    /// Where an overlay that is not a small card (the exercise chooser, the complete card) must stay: the flat half
    /// of a split, or the left half of a book. Nil means the whole screen, as on every ordinary iPhone.
    func overlayRoom(in size: CGSize) -> CGRect? {
        guard placesElements else { return nil }
        // A book's room stops short of the buttons column, so the large overlays never cover it.
        if kind == .book, let column = slots(in: size)?.buttons {
            return CGRect(x: 0, y: 0, width: column.minX - 8, height: size.height)
        }
        return regions(in: size).controls
    }

    /// Text that sits on the bare camera half rather than on glass: near white, since the half is black. A split and a
    /// book use it; every other layout keeps `CameraGlass.ink` on its glass.
    var usesLightText: Bool { placesElements }
    static let lightText = Color.white
    /// Secondary text at about 75% white.
    static let lightSecondaryText = Color.white.opacity(0.75)
    /// The empty progress track on the black half.
    static let lightTrack = Color.white.opacity(0.28)

    /// The size of the rep count's digits: what fills the free space of a split or a book.
    var countFontSize: CGFloat { kind == .split ? 150 : 130 }

    /// A split's tooHard rect and toolbar etc. are slots; this is how "Too hard?" is placed on every shape.
    struct TooHardPlacement {
        var alignment: Alignment
        var padding: EdgeInsets
        var offset: CGSize
        /// A fixed frame for the button, in a split or book where it has a slot; nil lets it size itself.
        var frame: CGSize?
    }

    func tooHardPlacement(in size: CGSize) -> TooHardPlacement {
        if let slot = slots(in: size)?.tooHard {
            return TooHardPlacement(alignment: .topLeading, padding: EdgeInsets(),
                                    offset: CGSize(width: slot.minX, height: slot.minY), frame: slot.size)
        }
        if slimBar {
            return TooHardPlacement(alignment: isMirrored ? .leading : .trailing,
                                    padding: EdgeInsets(top: 0, leading: isMirrored ? tooHardTrailing : 0, bottom: 0,
                                                        trailing: isMirrored ? 0 : tooHardTrailing),
                                    offset: CGSize(width: 0, height: (Self.tooHardCenterFraction - 0.5) * size.height),
                                    frame: nil)
        }
        return TooHardPlacement(alignment: .bottomLeading,
                                padding: EdgeInsets(top: 0, leading: 20, bottom: cardClearance, trailing: 0),
                                offset: .zero, frame: nil)
    }

    /// Pause's diameter.
    var primarySize: CGFloat {
        if slimBar { return Self.slimPrimarySize }
        switch kind {
        case .classic: return Metrics.Size.cameraPrimary
        case .dock: return Self.largePrimarySize
        case .split, .book: return Self.splitPrimarySize
        }
    }

    /// The old split reserved a column at the rep card's side for the toolbar; its buttons now have a row of their own.
    var repCardTrailingReserve: CGFloat { 0 }

    /// A docked, split or book screen shows the toolbar all the time: its controls have no auto-hide.
    var pinsToolbar: Bool { kind != .classic }

    /// "Too hard?" floats at the trailing side on a slim shape. A dock leaves the strip clear and a classic screen the
    /// edge toolbar's width, so the toolbar can slide out over nothing.
    var tooHardTrailing: CGFloat {
        kind == .dock ? 16 : Self.edgeToolbarGap + Self.edgeToolbarWidth + 8
    }

    /// The window's size, from the safe area's size and the insets around it.
    func windowSize(for size: CGSize) -> CGSize {
        CGSize(width: size.width + insets.leading + insets.trailing,
               height: size.height + insets.top + insets.bottom)
    }

    /// Screen rectangles in the stage's own coordinates.
    static func onStage(_ rects: [CGRect], stage: CGRect) -> [CGRect] {
        rects.map { $0.offsetBy(dx: -stage.minX, dy: -stage.minY) }
    }

    func regions(in size: CGSize) -> Regions {
        let whole = CGRect(origin: .zero, size: size)
        let window = windowSize(for: size)
        switch kind {
        case .classic:
            return Regions(stage: classicStage(in: size), controls: whole, dock: nil)
        case .split:
            // The stage runs from the window's top edge, behind the clock, down to the fold's top edge.
            let foldTop = fold?.minY ?? size.height
            let stage = CGRect(x: -insets.leading, y: -insets.top, width: window.width, height: foldTop + insets.top)
            let top = min(size.height, flatTop)
            return Regions(stage: stage,
                           controls: CGRect(x: 0, y: top, width: size.width, height: size.height - top),
                           dock: nil)
        case .book:
            let band = gutter ?? .zero
            let stage = CGRect(x: band.maxX, y: -insets.top,
                               width: max(0, size.width + insets.trailing - band.maxX), height: window.height)
            let controls = CGRect(x: 0, y: 0, width: max(0, band.minX - Self.foldMargin), height: size.height)
            return Regions(stage: stage, controls: controls, dock: dockStrip(in: size))
        case .dock:
            return Regions(stage: classicStage(in: size), controls: whole, dock: dockStrip(in: size))
        }
    }

    /// The part of the strip the column may use, in the screen's space.
    private func dockStrip(in size: CGSize) -> CGRect? {
        guard let dockStretch else { return nil }
        let window = windowSize(for: size)
        var top = max(0, dockStretch.lowerBound - insets.top)
        // Its end is the window's bottom, or the clearance above whatever stands lower in the strip.
        var bottom = size.height + insets.bottom
        if dockStretch.upperBound < window.height {
            bottom = dockStretch.upperBound - insets.top - WindowChrome.clearance
        }
        // A short strip (a tent's) closes its gaps, so the clearance below a clock is kept here instead.
        if top > 0, bottom - top < Self.dockColumnHeight { top = (top + WindowChrome.clearance).rounded(.up) }
        return CGRect(x: isMirrored ? -insets.leading : size.width, y: top,
                      width: isMirrored ? insets.leading : insets.trailing, height: max(0, bottom - top))
    }

    /// The whole screen; `tall` also takes the safe area above it, so the picture runs behind the clock, and a tent the
    /// safe area below, so it fills everything beside the strip.
    private func classicStage(in size: CGSize) -> CGRect {
        if stageBehindClock {
            return CGRect(x: 0, y: -insets.top, width: size.width, height: size.height + insets.top)
        }
        return CGRect(x: 0, y: 0, width: size.width, height: size.height + (isTent ? insets.bottom : 0))
    }

    /// The gap between the dock's buttons: the usual one, or what a short strip leaves for eight of them.
    func dockGap(in size: CGSize) -> CGFloat {
        guard kind == .dock, let strip = regions(in: size).dock, strip.height < Self.dockColumnHeight else {
            return Self.dockButtonGap
        }
        // Seven gaps between the eight buttons, and one above and one below.
        return max(0, (strip.height - 8 * Self.controlButton) / 9)
    }

    /// Centre of the edge toolbar. Classic tucks it against the trailing edge, a little further out when hidden; a
    /// dock puts it in the strip below the top-bar controls. A split and a book put the buttons in `Slots`.
    func toolbarCenter(in size: CGSize, isVisible: Bool) -> CGPoint {
        switch kind {
        case .classic, .split, .book:
            return CGPoint(x: size.width - Self.edgeToolbarGap - (isVisible ? 22 : 14), y: size.height / 2 - 2)
        case .dock:
            let strip = regions(in: size).dock ?? .zero
            let gap = dockGap(in: size)
            // Below the padding and the three top-bar controls; five buttons and four gaps tall.
            let top = strip.minY + gap + 3 * (Self.controlButton + gap)
            return CGPoint(x: strip.midX, y: top + (5 * Self.controlButton + 4 * gap) / 2)
        }
    }

    /// Where the Close, sound and mic buttons sit when the strip takes them, as a centre in the screen's space.
    /// Without a strip they stay in the bar, or in a split's or a book's row of buttons, and this returns nil.
    func dockedControlCenter(_ control: TopBarControl, in size: CGSize) -> CGPoint? {
        guard let strip = regions(in: size).dock else { return nil }
        let gap = dockGap(in: size)
        return CGPoint(x: strip.midX,
                       y: strip.minY + gap + Self.controlButton / 2 + CGFloat(control.dockSlot) * (Self.controlButton + gap))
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

    // MARK: Split and book slots

    /// A place for every element, or nil on a layout that keeps its elements in the flow.
    func slots(in size: CGSize) -> Slots? {
        switch kind {
        case .split: return splitSlots(in: size)
        case .book: return bookSlots(in: size)
        case .classic, .dock: return nil
        }
    }

    private func splitSlots(in size: CGSize) -> Slots {
        let margin = Self.sideMargin
        let width = size.width - 2 * margin
        let top = flatTop
        // Bottom up: the button row, the set line, the progress bar, then Pause.
        let buttons = CGRect(x: margin, y: size.height - Self.splitBottomPadding - 48, width: width, height: 48)
        let setLine = CGRect(x: margin, y: buttons.minY - 6 - Self.setLineHeight, width: width, height: Self.setLineHeight)
        let progress = CGRect(x: margin, y: setLine.minY - 6 - Self.progressHeight, width: width, height: Self.progressHeight)
        let pause = CGRect(x: size.width - margin - Self.splitPrimarySize,
                           y: progress.minY - 6 - Self.splitPrimarySize,
                           width: Self.splitPrimarySize, height: Self.splitPrimarySize)
        let title = CGRect(x: margin, y: top + 12, width: 202, height: 44)
        let chips = CGRect(x: title.maxX + 12, y: title.minY, width: size.width - margin - title.maxX - 12, height: 64)
        // The count takes everything between the title row and the progress bar, so no gap is left under the title.
        let countTop = title.maxY + 4
        let count = CGRect(x: margin, y: countTop, width: 270, height: progress.minY - 6 - countTop)
        let tooHard = CGRect(x: count.maxX + 8, y: pause.midY - 26, width: 200, height: 52)
        // Above Too hard, in the width left of Pause.
        let measurements = CGRect(x: count.maxX + 8, y: tooHard.minY - 8 - 40, width: pause.minX - 8 - count.maxX - 8,
                                  height: 40)
        let room = CGRect(x: 0, y: top, width: size.width, height: max(0, pause.minY - 8 - top))
        // On the stage, below the clock block, and across the whole width.
        let cueTop = max(clockBottom + 8 - insets.top, 4)
        let cue = CGRect(x: 12 - insets.leading, y: cueTop, width: windowSize(for: size).width - 24, height: Self.cueHeight)
        return Slots(title: title, chips: chips, cue: cue, count: count, tooHard: tooHard, pause: pause,
                     progress: progress, setLine: setLine, measurements: measurements, buttons: buttons,
                     buttonsAxis: .horizontal, cardRoom: room)
    }

    private func bookSlots(in size: CGSize) -> Slots {
        let margin = Self.sideMargin
        let controls = regions(in: size).controls
        let columnWidth = Self.controlButton
        let columnX = controls.maxX - columnWidth
        // Left of the buttons column, with a gap.
        let textWidth = columnX - 8 - margin
        let buttons = CGRect(x: columnX, y: 12, width: columnWidth, height: size.height - 24)
        let pause = CGRect(x: margin, y: size.height - 16 - Self.splitPrimarySize,
                           width: Self.splitPrimarySize, height: Self.splitPrimarySize)
        let barX = pause.maxX + 16
        let progress = CGRect(x: barX, y: pause.midY - Self.progressHeight / 2,
                              width: max(0, columnX - 12 - barX), height: Self.progressHeight)
        // Room for the set line and the next line to stack when they don't fit on one row.
        let setLine = CGRect(x: barX, y: progress.minY - 6 - Self.bookSetLineHeight, width: progress.width,
                             height: Self.bookSetLineHeight)
        let title = CGRect(x: margin, y: 12, width: 202, height: 44)
        let chips = CGRect(x: margin, y: title.maxY + 8, width: textWidth, height: 64)
        let measurements = CGRect(x: margin, y: pause.minY - 8 - 40, width: textWidth, height: 40)
        let countTop = chips.maxY + 4
        let count = CGRect(x: margin, y: countTop, width: 190, height: measurements.minY - 4 - countTop)
        let tooHard = CGRect(x: count.maxX + 8, y: count.midY - 26, width: max(0, columnX - 8 - count.maxX - 8),
                             height: 52)
        let room = CGRect(x: 0, y: 12, width: columnX - 8, height: max(0, pause.minY - 8 - 12))
        // On the stage, below the clock block and the cutout.
        let stage = regions(in: size).stage
        let belowClock = max(clockBottom, cutout?.maxY ?? 0) + 8 - insets.top
        // It ends where the strip begins, which the stage runs under.
        let cue = CGRect(x: stage.minX + 12, y: belowClock, width: max(0, size.width - 24 - stage.minX),
                         height: Self.cueHeight)
        return Slots(title: title, chips: chips, cue: cue, count: count, tooHard: tooHard, pause: pause,
                     progress: progress, setLine: setLine, measurements: measurements, buttons: buttons,
                     buttonsAxis: .vertical, cardRoom: room)
    }
}

extension View {
    /// Puts a view in `rect`, in the screen's space, without changing the size its parent measures: a region that
    /// reaches past the screen (the stage behind the clock) must not stretch the screen itself.
    func placed(in rect: CGRect) -> some View {
        placed(in: rect, alignment: .center)
    }

    /// Puts a view in `rect`, aligned inside it.
    func placed(in rect: CGRect, alignment: Alignment) -> some View {
        Color.clear.overlay(alignment: .topLeading) {
            self.frame(width: rect.width, height: rect.height, alignment: alignment)
                .offset(x: rect.minX, y: rect.minY)
        }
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
        if layout.placesElements {
            GeometryReader { screen in
                let room = layout.cardRoom(in: screen.size) ?? CGRect(origin: .zero, size: screen.size)
                // The room is proposed exactly, so a card too tall for it takes the scrolling choice.
                ViewThatFits(in: .vertical) {
                    content
                    ScrollView { content.designAuditScrollContent("camera.card") }.scrollBounceBehavior(.basedOnSize)
                        .designAuditScrollViewport("camera.card")
                }
                .frame(width: room.width, height: room.height, alignment: hugsBottom ? .bottom : .center)
                .designAnchor("camera.cardRoom")
                .offset(x: room.minX, y: room.minY)
            }
        } else {
            VStack(spacing: 0) {
                Spacer(minLength: max(classicTop, layout.cardTopClearance))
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
            .padding(.leading, layout.cardLeadingClearance)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// Keeps a large overlay (the exercise chooser, the complete card) in the control half: the flat half of a split, or
/// the left half of a book. It scrolls if it does not fit, as it does in a tent, whose window is shorter than the
/// complete card. Elsewhere the overlay is left exactly as it was.
struct WorkoutOverlayRoom: ViewModifier {
    let layout: WorkoutHUDLayout

    @ViewBuilder func body(content: Content) -> some View {
        if layout.placesElements || layout.isTent {
            GeometryReader { screen in
                let room = layout.overlayRoom(in: screen.size) ?? CGRect(origin: .zero, size: screen.size)
                ViewThatFits(in: .vertical) {
                    content
                    ScrollView { content.designAuditScrollContent("camera.card") }.scrollBounceBehavior(.basedOnSize)
                        .designAuditScrollViewport("camera.card")
                }
                .frame(width: room.width, height: room.height)
                .offset(x: room.minX, y: room.minY)
            }
        } else {
            content
        }
    }
}
