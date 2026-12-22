import SwiftUI

/// The one rule for how a menu screen's content stands clear of a foldable's hardware: sideways, a whole column steps
/// beside an upright fold or a side camera (`hardwareColumn`); downward, a block that would rest on an occlusion or a
/// flat fold moves below it (`restsClear`). Content may still scroll past either. Ordinary iPhones have neither, so
/// both add nothing.
extension WindowChrome {
    /// An upright fold must leave this much on its right for a column; otherwise the column stands on its left.
    static let narrowestColumn: CGFloat = 280
    /// A camera cutout this near a side edge stands against it.
    static let sideCutoutReach: CGFloat = 40
    /// The depth of a sheet's header row.
    static let sheetHeader: CGFloat = 60
    /// The narrowest margin a sheet's content keeps at its sides.
    static let sheetMargin: CGFloat = 16

    /// False on an ordinary iPhone, where nothing needs measuring.
    var hasHardware: Bool { !occlusions.isEmpty || !divisions.isEmpty }

    /// How far `rect`, in window points, must move down to meet no occlusion's keep-out and no flat active fold.
    func drop(toClear rect: CGRect) -> CGFloat {
        let flatFolds = divisions.filter { $0.isActive && $0.frame.width >= $0.frame.height }.map(\.frame)
        var moved = rect
        for block in (occlusions.map { keepOut($0) } + flatFolds).sorted(by: { $0.minY < $1.minY })
        where block.intersects(moved) {
            moved.origin.y = block.maxY
        }
        return moved.minY - rect.minY
    }

    /// The extra room a scrolling column keeps at its sides, beyond its own `margin`: right of an upright half-open
    /// fold, by the hand that holds the strip (rule R9), or left of one near the right edge; and on both sides past a
    /// camera cutout against a side edge, so the column stays centred.
    func columnPadding(margin: CGFloat) -> EdgeInsets {
        let content = content
        var leading: CGFloat = 0, trailing: CGFloat = 0
        if let fold = uprightFold {
            // The margin alone clears a fold at the very edge (a split's).
            if content.maxX - fold.maxX >= Self.narrowestColumn {
                if fold.maxX - content.minX > margin { leading = fold.maxX - content.minX }
            } else if content.maxX - fold.minX > margin {
                trailing = content.maxX - fold.minX
            }
        }
        // Only a cutout the content runs past: one in the top bar or the strip is out of its way.
        let side = sideCutoutPadding(margin: margin, in: content)
        leading = max(leading, side)
        trailing = max(trailing, side)
        return EdgeInsets(top: 0, leading: leading, bottom: 0, trailing: trailing)
    }

    /// How much of the bottom of a scroll view at `rect` must give way so that it ends above a flat half-open fold:
    /// words then scroll on the upright half, never resting across it.
    func roomUnderFold(of rect: CGRect) -> CGFloat {
        let fold = divisions.first { $0.isActive && $0.frame.width >= $0.frame.height }?.frame
        guard let fold, fold.minY > rect.minY, fold.minY < rect.maxY else { return 0 }
        return rect.maxY - fold.minY
    }

    /// The extra room beyond `margin` that content in `area` keeps at a side to pass a camera cutout against it.
    private func sideCutoutPadding(margin: CGFloat, in area: CGRect) -> CGFloat {
        var padding: CGFloat = 0
        for cutout in occlusions.filter({ $0.kind == .cutout }).map(\.frame)
        where cutout.minY >= area.minY && cutout.minY < area.maxY && cutout.maxX > area.minX
            && cutout.minX < area.maxX {
            if cutout.minX - area.minX <= Self.sideCutoutReach {
                padding = max(padding, cutout.maxX + Self.clearance - area.minX - margin)
            } else if area.maxX - cutout.maxX <= Self.sideCutoutReach {
                padding = max(padding, area.maxX - (cutout.minX - Self.clearance) - margin)
            }
        }
        return padding
    }

    /// The extra room a sheet's content keeps, for the content's frame in window points: a side strip whose hardware
    /// it runs into, a camera over its header, and one side of an upright half-open fold that crosses it.
    func sheetPadding(for frame: CGRect) -> EdgeInsets {
        var padding = EdgeInsets()
        guard !frame.isEmpty else { return padding }
        let near = occlusions.map { (hardware: $0.frame, keepOut: keepOut($0)) }
            .filter { $0.keepOut.maxY > frame.minY && $0.keepOut.minY < frame.maxY }
        for block in near.map(\.keepOut) {
            if safeInsets.leading > 0, block.minX < safeInsets.leading {
                padding.leading = max(padding.leading, safeInsets.leading - frame.minX)
            }
            if safeInsets.trailing > 0, block.maxX > size.width - safeInsets.trailing {
                padding.trailing = max(padding.trailing, frame.maxX - (size.width - safeInsets.trailing))
            }
        }
        // Only hardware still over the content once it has stepped in from the sides.
        for block in near where block.keepOut.minY < frame.minY + Self.sheetHeader
            && block.hardware.maxX > frame.minX + padding.leading && block.hardware.minX < frame.maxX - padding.trailing {
            padding.top = max(padding.top, block.keepOut.maxY - frame.minY)
        }
        // A camera against a side edge, further down: both sides step in, as a column does.
        let side = sideCutoutPadding(margin: Self.sheetMargin, in: frame.divided(atDistance: Self.sheetHeader,
                                                                                from: .minYEdge).remainder)
        padding.leading = max(padding.leading, side)
        padding.trailing = max(padding.trailing, side)
        if let fold = uprightFold, fold.minX > frame.minX, fold.maxX < frame.maxX {
            if frame.maxX - padding.trailing - fold.maxX >= Self.narrowestColumn {
                padding.leading = max(padding.leading, fold.maxX - frame.minX)
            } else if fold.minX - frame.minX - padding.leading >= Self.narrowestColumn {
                padding.trailing = max(padding.trailing, frame.maxX - fold.minX)
            }
        }
        return padding
    }

    /// How wide a centred card must be to hold a column beside an upright half-open fold; nil without one.
    var cardWidthBesideFold: CGFloat? {
        uprightFold.map { $0.width + 2 * (Self.narrowestColumn + Self.sideCutoutReach) }
    }

    private var uprightFold: CGRect? {
        divisions.first { $0.isActive && $0.frame.height > $0.frame.width }?.frame
    }
}

/// Moves a block of scroll content down when, at rest, it would sit on the hardware.
private struct RestsClear: ViewModifier {
    let space: String
    /// Where the content's origin rests in the window; nil is the safe area's corner, a tab root's.
    let origin: CGPoint?

    @Environment(\.windowChrome) private var chrome
    /// Where the block starts in the content, above its own added space, so measuring never feeds back.
    @State private var position = CGPoint.zero
    @State private var size = CGSize.zero

    private var drop: CGFloat {
        guard size != .zero else { return 0 }
        let start = origin ?? CGPoint(x: chrome.safeInsets.leading, y: chrome.safeInsets.top)
        return chrome.drop(toClear: CGRect(origin: CGPoint(x: start.x + position.x, y: start.y + position.y),
                                           size: size))
    }

    func body(content: Content) -> some View {
        // Constant on an ordinary iPhone, so measuring there changes no state. The state is set after the layout pass:
        // blocks above move this one more than once in a frame, and iOS 27 drops the last of such updates.
        content
            .onGeometryChange(for: CGSize.self) { [active = chrome.hasHardware] in active ? $0.size : .zero }
                action: { new in Task { @MainActor in size = new } }
            .padding(.top, drop)
            .onGeometryChange(for: CGPoint.self) { [space, active = chrome.hasHardware] in
                active ? $0.frame(in: .named(space)).origin : .zero
            } action: { new in Task { @MainActor in position = new } }
    }
}

private struct StopsAboveFold: ViewModifier {
    @Environment(\.windowChrome) private var chrome
    /// The room offered, the part given up included, so measuring never feeds back.
    @State private var frame = CGRect.zero

    func body(content: Content) -> some View {
        content
            .padding(.bottom, chrome.roomUnderFold(of: frame))
            .onGeometryChange(for: CGRect.self) { [active = chrome.hasHardware] in
                active ? $0.frame(in: .global) : .zero
            } action: { new in Task { @MainActor in frame = new } }
    }
}

private struct HardwareColumn: ViewModifier {
    let margin: CGFloat
    @Environment(\.windowChrome) private var chrome

    func body(content: Content) -> some View {
        content.padding(chrome.columnPadding(margin: margin))
    }
}

extension View {
    /// On a block of scroll content, inside the coordinate space named `space` (the content's own).
    func restsClear(in space: String, origin: CGPoint? = nil) -> some View {
        modifier(RestsClear(space: space, origin: origin))
    }

    /// On a scroll view that takes the rest of a page or sheet.
    func stopsAboveFold() -> some View { modifier(StopsAboveFold()) }

    /// On a scrolling column that keeps `margin` at its sides.
    func hardwareColumn(margin: CGFloat) -> some View { modifier(HardwareColumn(margin: margin)) }

    /// On a button's label: `outset` more on each side takes taps. Follow the button with `.padding` of the negated
    /// outset, so nothing moves.
    func tapArea(_ outset: EdgeInsets) -> some View { padding(outset).contentShape(Rectangle()) }
}

extension EdgeInsets {
    static func vertical(_ length: CGFloat) -> EdgeInsets {
        EdgeInsets(top: length, leading: 0, bottom: length, trailing: 0)
    }

    var negated: EdgeInsets { EdgeInsets(top: -top, leading: -leading, bottom: -bottom, trailing: -trailing) }
}
