import SwiftUI

/// The window's hardware: its size, safe area, fold (division) and the system's occlusions (clock and battery block,
/// camera cutout), in window coordinates. Pure, so layouts and tests read one description of the phone instead of each
/// keeping its own numbers. Built from what the system reports (iOS 27.1) and, field by field, from `DuoPostures` where
/// it reports nothing. Every ordinary iPhone has no strip and no entry, so nothing is added there.
struct WindowChrome: Equatable, Sendable {
    /// A reserved region. `frame` includes `margins`, as the system reports it.
    struct Region: Equatable, Sendable {
        var frame: CGRect
        var margins: EdgeInsets

        init(frame: CGRect, margins: EdgeInsets = EdgeInsets()) {
            self.frame = frame
            self.margins = margins
        }
    }

    struct Occlusion: Equatable, Sendable {
        enum Kind: Equatable, Sendable { case clock, cutout, other }
        var kind: Kind
        var region: Region
        /// True when copied from a `DuoPostures` entry rather than reported by the system.
        var isFallback: Bool

        var frame: CGRect { region.frame }
    }

    struct Division: Equatable, Sendable {
        var region: Region
        var isActive: Bool
        /// True when copied from a `DuoPostures` entry rather than reported by the system.
        var isFallback: Bool

        var frame: CGRect { region.frame }
    }

    /// A side safe inset wide enough to hold a column of controls: the dock strip.
    struct Strip: Equatable, Sendable {
        enum Side: Equatable, Sendable { case leading, trailing }
        var side: Side
        var rect: CGRect
    }

    enum Source: Equatable, Sendable {
        /// Everything came from the system.
        case system
        /// Some fields came from the named `DuoPostures` entry.
        case mixed(String)
        /// The system reported nothing; every field is the named entry's.
        case fallback(String)
        /// No report and no entry: an ordinary iPhone.
        case none
    }

    /// One side inset at least this wide is a dock strip. Every measured strip is 84 pt and every other side inset 0.
    static let stripMinimum: CGFloat = 52
    /// Nothing readable or tappable comes nearer an occlusion than this (rule R1).
    static let clearance: CGFloat = 8

    var size: CGSize
    var safeInsets: EdgeInsets
    /// `WindowShape.resolve(size:fold:)`, unless a caller overrides it (an injected `\.windowShape`).
    var shape: WindowShape
    var divisions: [Division]
    var occlusions: [Occlusion]
    var source: Source

    /// The environment's default: nothing measured yet.
    static let unknown = WindowChrome(size: .zero, safeInsets: EdgeInsets(), divisions: [], occlusions: [],
                                      source: .none)

    init(size: CGSize, safeInsets: EdgeInsets, divisions: [Division], occlusions: [Occlusion], source: Source) {
        self.size = size
        self.safeInsets = safeInsets
        self.divisions = divisions
        self.occlusions = occlusions
        self.source = source
        let fold = divisions.first { $0.isActive && !$0.isFallback }?.frame
        shape = WindowShape.resolve(size: size, fold: fold)
    }

    /// The active fold the system reports; it feeds `shape` exactly as before. A filled-in division never counts.
    var fold: CGRect? { divisions.first { $0.isActive && !$0.isFallback }?.frame }

    var strip: Strip? {
        let leading = safeInsets.leading, trailing = safeInsets.trailing, minimum = Self.stripMinimum
        if trailing >= minimum, leading < minimum {
            return Strip(side: .trailing, rect: CGRect(x: size.width - trailing, y: 0, width: trailing,
                                                       height: size.height))
        }
        if leading >= minimum, trailing < minimum {
            return Strip(side: .leading, rect: CGRect(x: 0, y: 0, width: leading, height: size.height))
        }
        return nil
    }

    /// True when the strip is on the left: a tent turned the other way.
    var isMirrored: Bool { strip?.side == .leading }

    var clock: CGRect? { occlusions.first { $0.kind == .clock }?.frame }
    var cutout: CGRect? { occlusions.first { $0.kind == .cutout }?.frame }

    /// The clock when it stands against a side edge, as a dock strip's does; nil for the upright screen's wide block.
    var dockClock: CGRect? {
        guard let clock, clock.width <= 120,
              clock.minX <= 0.5 || clock.maxX >= size.width - 0.5 else { return nil }
        return clock
    }

    /// The safe-area rectangle: the window less every inset.
    var content: CGRect {
        CGRect(x: safeInsets.leading, y: safeInsets.top,
               width: max(0, size.width - safeInsets.leading - safeInsets.trailing),
               height: max(0, size.height - safeInsets.top - safeInsets.bottom))
    }

    /// The window less the strip, at full height.
    var beside: CGRect {
        guard let strip else { return CGRect(origin: .zero, size: size) }
        let x = strip.side == .leading ? strip.rect.width : 0
        return CGRect(x: x, y: 0, width: max(0, size.width - strip.rect.width), height: size.height)
    }

    // MARK: Classification

    /// Sorts the system's occlusion regions: the largest one 40...150 pt wide in a corner of the window is the clock and
    /// battery block; small ones (70×70 at most) holding no other region are camera cutouts, even inside the clock; the
    /// rest are `.other`.
    static func classify(_ regions: [Region], size: CGSize) -> [Occlusion] {
        func inCorner(_ frame: CGRect) -> Bool {
            let side = frame.minX <= 0.5 || frame.maxX >= size.width - 0.5
            let end = frame.minY <= 0.5 || frame.maxY >= size.height - 0.5
            return side && end
        }
        let clockIndex = regions.indices
            .filter { (40...150).contains(regions[$0].frame.width) && inCorner(regions[$0].frame) }
            .max { regions[$0].frame.width * regions[$0].frame.height < regions[$1].frame.width * regions[$1].frame.height }
        return regions.indices.map { index in
            let frame = regions[index].frame
            let holdsAnother = regions.indices.contains { $0 != index && frame.contains(regions[$0].frame) }
            let kind: Occlusion.Kind
            if index == clockIndex {
                kind = .clock
            } else if frame.width <= 70, frame.height <= 70, !holdsAnother {
                kind = .cutout
            } else {
                kind = .other
            }
            return Occlusion(kind: kind, region: regions[index], isFallback: false)
        }
    }

    // MARK: Fallback

    /// The chrome from what the system reported, with every category it left out filled in from the matching
    /// `DuoPostures` entry. `shape` overrides the resolved shape (an injected `\.windowShape`).
    /// - Parameters:
    ///   - lenient: for `fitted` and `legacy`, which honour an injected shape: when no entry matches the strip, take
    ///     the shape's first entry. Either way an entry's clock is left out unless its strip is on this window's side.
    ///   - preferring: the entry a fitted chrome came from; kept while its shape still fits, so a split's fixture
    ///     stays a split rather than becoming the closed screen once its filled-in division is set aside.
    static func resolved(size: CGSize, safeInsets: EdgeInsets, divisions: [Division], occlusions: [Occlusion],
                         shape: WindowShape? = nil, lenient: Bool = false, preferring: String? = nil) -> WindowChrome {
        let reported = !divisions.isEmpty || !occlusions.isEmpty
        var chrome = WindowChrome(size: size, safeInsets: safeInsets, divisions: divisions, occlusions: occlusions,
                                  source: reported ? .system : .none)
        if let shape { chrome.shape = shape }
        let hasDivision = !divisions.isEmpty
        // A kept entry must still fit: a strip that moved to the other side (tent turned over) is another posture.
        let hasStrip = chrome.strip != nil
        var entry = preferring.flatMap { DuoPostures.entry(named: $0, shape: chrome.shape, hasStrip: hasStrip) }
            .flatMap { chrome.strip == nil || $0.stripSide == chrome.strip?.side ? $0 : nil }
            ?? DuoPostures.entry(shape: chrome.shape, stripSide: chrome.strip?.side, hasDivision: hasDivision)
        if entry == nil, lenient {
            entry = DuoPostures.entry(shape: chrome.shape, hasStrip: hasStrip, hasDivision: hasDivision)
        }
        guard let entry else { return chrome }
        let keepsClock = entry.stripSide == chrome.strip?.side
        var filled = false
        if divisions.isEmpty, var division = entry.division {
            division.region.frame = DuoPostures.reanchor(division.frame, from: entry.size, to: size)
            division.isFallback = true
            chrome.divisions = [division]
            filled = true
        }
        for occlusion in entry.occlusions(in: size)
        where !occlusions.contains(where: { $0.kind == occlusion.kind }) && (keepsClock || occlusion.kind != .clock) {
            chrome.occlusions.append(occlusion)
            filled = true
        }
        if filled { chrome.source = reported ? .mixed(entry.name) : .fallback(entry.name) }
        return chrome
    }

    /// The same chrome for a view's measured container, keeping what the system reported and filling the rest in
    /// again for this shape. `shape` honours an injected `\.windowShape`; like the old signatures, a shape whose
    /// strip is missing still gets its entry's cutout (see `resolved`'s `lenient`).
    /// The entry it came from is kept while it fits the shape, so fitting unchanged geometry changes nothing.
    func fitted(size: CGSize, safeInsets: EdgeInsets, shape: WindowShape) -> WindowChrome {
        Self.resolved(size: size, safeInsets: safeInsets, divisions: divisions.filter { !$0.isFallback },
                      occlusions: occlusions.filter { !$0.isFallback }, shape: shape, lenient: true,
                      preferring: entryName)
    }

    /// The `DuoPostures` entry some of these fields came from; nil when none did.
    var entryName: String? {
        switch source {
        case .mixed(let name), .fallback(let name): return name
        case .system, .none: return nil
        }
    }

    /// The old signatures' bridge: chrome from a size, insets and shape, the shape's fold as the reported division, a
    /// reported clock if any, and everything else from `DuoPostures`.
    static func legacy(size: CGSize, safeInsets: EdgeInsets, shape: WindowShape, clock: CGRect? = nil) -> WindowChrome {
        var divisions: [Division] = []
        switch shape {
        case .laptop(let fold), .wide(gutter: .some(let fold)):
            divisions = [Division(region: Region(frame: fold), isActive: true, isFallback: false)]
        case .phone, .short, .tall, .wide(gutter: nil), .shortWide:
            break
        }
        let occlusions = clock.map { [Occlusion(kind: .clock, region: Region(frame: $0), isFallback: false)] } ?? []
        return resolved(size: size, safeInsets: safeInsets, divisions: divisions, occlusions: occlusions,
                        shape: shape, lenient: true)
    }
}

// MARK: Helpers

extension WindowChrome {
    /// An occlusion's keep-out: its frame grown so the gap to what it reserves is at least `margin`; the region's own
    /// margins count toward it.
    func keepOut(_ occlusion: Occlusion, margin: CGFloat = clearance) -> CGRect {
        let m = occlusion.region.margins
        let frame = occlusion.frame
        let top = max(0, margin - m.top), bottom = max(0, margin - m.bottom)
        let leading = max(0, margin - m.leading), trailing = max(0, margin - m.trailing)
        return CGRect(x: frame.minX - leading, y: frame.minY - top, width: frame.width + leading + trailing,
                      height: frame.height + top + bottom)
    }

    /// Rule R1: `rect` meets no occlusion's keep-out and no active division.
    func clear(_ rect: CGRect, margin: CGFloat = clearance) -> Bool {
        !occlusions.contains { keepOut($0, margin: margin).intersects(rect) }
            && !divisions.contains { $0.isActive && $0.frame.intersects(rect) }
    }

    /// How far down content over `span` must start to clear the occlusions at the window's top: the lowest bottom
    /// among them plus `margin`, or 0 when none reaches over the span.
    func topClearance(over span: ClosedRange<CGFloat>, margin: CGFloat = clearance) -> CGFloat {
        let bottoms = occlusions
            .filter { $0.frame.midY < size.height / 2 && $0.frame.maxX > span.lowerBound && $0.frame.minX < span.upperBound }
            .map(\.frame.maxY)
        guard let lowest = bottoms.max() else { return 0 }
        return lowest + margin
    }

    /// The stretches of the window's height that no occlusion's keep-out meets anywhere over `span`, top to bottom.
    func freeSpans(over span: ClosedRange<CGFloat>, margin: CGFloat = clearance) -> [ClosedRange<CGFloat>] {
        let blocks = occlusions.map { keepOut($0, margin: margin) }
            .filter { $0.maxX > span.lowerBound && $0.minX < span.upperBound }
            .sorted { $0.minY < $1.minY }
        var result: [ClosedRange<CGFloat>] = []
        var top: CGFloat = 0
        for block in blocks {
            let end = min(block.minY, size.height)
            if end > top { result.append(top...end) }
            top = max(top, block.maxY)
        }
        if size.height > top { result.append(top...size.height) }
        return result
    }

    /// Rule R4: a column of `count` targets in the strip, centred in its width, `gap` apart and `gap` clear of every
    /// occlusion in it, against the clock's side (below a clock at the top, above one at the bottom), and above
    /// `max(safe bottom, 20)`. Nil without a strip, or when the column does not fit.
    func dockColumn(count: Int, target: CGFloat = 44, gap: CGFloat = 12) -> CGRect? {
        guard let strip, count > 0 else { return nil }
        let height = CGFloat(count) * target + CGFloat(count - 1) * gap
        let inStrip = occlusions.filter { $0.frame.intersects(strip.rect) }
        let atTop = inStrip.filter { $0.frame.midY < size.height / 2 }
        let atBottom = inStrip.filter { $0.frame.midY >= size.height / 2 }
        let edge = max(safeInsets.bottom, 20)
        let top = atTop.map { $0.frame.maxY + gap }.max() ?? max(safeInsets.top, 20)
        let bottom = min(size.height - edge, atBottom.map { $0.frame.minY - gap }.min() ?? .infinity)
        // The column stands against the clock: the largest occlusion in the strip.
        let anchor = inStrip.max { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }
        let hugsBottom = anchor.map { $0.frame.midY >= size.height / 2 } ?? false
        let y = hugsBottom ? bottom - height : top
        guard y >= top - 0.001, y + height <= bottom + 0.001 else { return nil }
        return CGRect(x: strip.rect.midX - target / 2, y: y, width: target, height: height)
    }
}

// MARK: Measured postures

/// The iPhone Duo's postures as measured, in window coordinates. These rows are the only hardware numbers in the app:
/// layouts read them through `WindowChrome` when the system reports nothing.
enum DuoPostures {
    enum MeasuredOn: Equatable, Sendable { case phone, simulator }

    struct Entry: Equatable, Sendable {
        var name: String
        var size: CGSize
        var safeInsets: EdgeInsets
        var division: WindowChrome.Division?
        /// Nil where the window holds no clock block or cutout (the inner screen's left split).
        var clock: CGRect?
        var cutout: CGRect?
        var measuredOn: MeasuredOn

        /// The shape this window has, its division counting when active.
        var shape: WindowShape {
            WindowShape.resolve(size: size, fold: division?.isActive == true ? division?.frame : nil)
        }

        var stripSide: WindowChrome.Strip.Side? {
            WindowChrome(size: size, safeInsets: safeInsets, divisions: [], occlusions: [], source: .none).strip?.side
        }

        /// The chrome this entry describes, with every field marked as filled in.
        var chrome: WindowChrome {
            var chrome = WindowChrome(size: size, safeInsets: safeInsets, divisions: division.map { [$0] } ?? [],
                                      occlusions: occlusions(in: size), source: .fallback(name))
            chrome.shape = shape
            return chrome
        }

        /// The clock and the cutout moved into a window of `size`, each keeping its distance to its nearer edges, so a
        /// slightly different window (Display Zoom, an unmeasured model) gets sensible places.
        func occlusions(in size: CGSize) -> [WindowChrome.Occlusion] {
            [(WindowChrome.Occlusion.Kind.clock, clock), (.cutout, cutout)].compactMap { kind, frame in
                frame.map {
                    WindowChrome.Occlusion(kind: kind, region: .init(frame: reanchor($0, from: self.size, to: size)),
                                           isFallback: true)
                }
            }
        }
    }

    private static func division(_ frame: CGRect, active: Bool, margins: EdgeInsets = EdgeInsets())
        -> WindowChrome.Division {
        WindowChrome.Division(region: .init(frame: frame, margins: margins), isActive: active, isFallback: true)
    }

    private static let sideStrip = EdgeInsets(top: 0, leading: 0, bottom: 34, trailing: 84)
    private static let upright = EdgeInsets(top: 82, leading: 0, bottom: 34, trailing: 0)
    private static let bottomOnly = EdgeInsets(top: 0, leading: 0, bottom: 34, trailing: 0)
    private static let leftSplitDivision = CGRect(x: 455.5, y: 0, width: 13.5, height: 669)
    private static let leftSplitMargins = EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20)

    /// The flat screen's cutout and the upright screen's clock block, which two layouts read for any posture.
    static let flatCutout = CGRect(x: 659, y: 22, width: 62, height: 40)
    static let laptopClock = CGRect(x: 525, y: 0, width: 144, height: 82)

    static let closed = Entry(name: "closed", size: CGSize(width: 466, height: 678), safeInsets: sideStrip,
                              division: nil, clock: CGRect(x: 382, y: 0, width: 84, height: 174),
                              cutout: CGRect(x: 400, y: 29, width: 37, height: 37), measuredOn: .phone)
    static let tentRight = Entry(name: "tentRight", size: CGSize(width: 678, height: 466), safeInsets: sideStrip,
                                 division: nil, clock: CGRect(x: 594, y: 384, width: 84, height: 82),
                                 cutout: CGRect(x: 612, y: 400, width: 37, height: 37), measuredOn: .simulator)
    static let tentLeft = Entry(name: "tentLeft", size: CGSize(width: 678, height: 466),
                                safeInsets: EdgeInsets(top: 0, leading: 84, bottom: 34, trailing: 0),
                                division: nil, clock: CGRect(x: 0, y: 0, width: 84, height: 82),
                                cutout: CGRect(x: 29, y: 29, width: 37, height: 37), measuredOn: .simulator)
    static let flat = Entry(name: "flat", size: CGSize(width: 951, height: 669), safeInsets: sideStrip,
                            division: division(CGRect(x: 455.5, y: 0, width: 40, height: 669), active: false),
                            clock: CGRect(x: 867, y: 0, width: 84, height: 124),
                            cutout: flatCutout, measuredOn: .phone)
    /// Derived from `flat`: the same window with its division active.
    static let book = Entry(name: "book", size: flat.size, safeInsets: sideStrip,
                            division: division(CGRect(x: 455.5, y: 0, width: 40, height: 669), active: true),
                            clock: flat.clock, cutout: flat.cutout, measuredOn: .phone)
    static let splitFlat = Entry(name: "splitFlat", size: CGSize(width: 469, height: 669), safeInsets: sideStrip,
                                 division: division(CGRect(x: 0, y: 0, width: 13.5, height: 669), active: false),
                                 clock: CGRect(x: 385, y: 0, width: 84, height: 124),
                                 cutout: CGRect(x: 177, y: 22, width: 62, height: 40), measuredOn: .phone)
    static let splitBook = Entry(name: "splitBook", size: splitFlat.size, safeInsets: sideStrip,
                                 division: division(CGRect(x: 0, y: 0, width: 13.5, height: 669), active: true),
                                 clock: splitFlat.clock, cutout: splitFlat.cutout, measuredOn: .phone)
    static let laptop = Entry(name: "laptop", size: CGSize(width: 669, height: 951), safeInsets: upright,
                              division: division(CGRect(x: 0, y: 455.5, width: 669, height: 40), active: true,
                                                 margins: EdgeInsets(top: 20, leading: 0, bottom: 20, trailing: 0)),
                              clock: laptopClock,
                              cutout: CGRect(x: 22, y: 230, width: 40, height: 62), measuredOn: .phone)
    /// Derived from `laptop`: the same window lying flat, its division inactive.
    static let tall = Entry(name: "tall", size: laptop.size, safeInsets: upright,
                            division: division(CGRect(x: 0, y: 455.5, width: 669, height: 40), active: false),
                            clock: laptop.clock, cutout: laptop.cutout, measuredOn: .phone)

    /// The inner screen's left split: no strip, clock or cutout, and the division down its right edge.
    static let splitLeft = Entry(name: "splitLeft", size: splitFlat.size, safeInsets: bottomOnly,
                                 division: division(leftSplitDivision, active: false, margins: leftSplitMargins),
                                 clock: nil, cutout: nil, measuredOn: .phone)
    /// Derived from `splitLeft`: the same window with its division active.
    static let splitLeftBook = Entry(name: "splitLeftBook", size: splitFlat.size, safeInsets: bottomOnly,
                                     division: division(leftSplitDivision, active: true, margins: leftSplitMargins),
                                     clock: nil, cutout: nil, measuredOn: .phone)

    static let all = [closed, tentRight, tentLeft, flat, book, splitFlat, splitBook, laptop, tall, splitLeft,
                      splitLeftBook]

    /// The entry for a window of this shape with its strip on this side; among several, the one whose division
    /// matches `hasDivision`. Nil for every ordinary iPhone (`.phone` has no entry).
    /// A `.phone` window with a strip is the closed screen under another name (a test's injected shape); without one
    /// it is an ordinary iPhone and has no entry.
    static func entry(shape: WindowShape, stripSide: WindowChrome.Strip.Side?, hasDivision: Bool) -> Entry? {
        let wanted = family(shape) == .phone && stripSide != nil ? .short : family(shape)
        return pick(all.filter { family($0.shape) == wanted && $0.stripSide == stripSide }, hasDivision: hasDivision)
    }

    /// The named entry while it is of this shape's kind; for `fitted`, which keeps the entry a chrome came from.
    static func entry(named name: String, shape: WindowShape, hasStrip: Bool) -> Entry? {
        rows(shape: shape, hasStrip: hasStrip).first { $0.name == name }
    }

    /// The shape's entry whatever side its strip is on; for `fitted` and `legacy` only.
    static func entry(shape: WindowShape, hasStrip: Bool, hasDivision: Bool) -> Entry? {
        pick(rows(shape: shape, hasStrip: hasStrip), hasDivision: hasDivision)
    }

    /// The shape's rows. Where they come both with and without a strip (the short windows), a window never gets the
    /// other sort; where every row has a strip, an injected shape without one still finds its hardware.
    private static func rows(shape: WindowShape, hasStrip: Bool) -> [Entry] {
        let rows = all.filter { family($0.shape) == family(shape) }
        let matching = rows.filter { ($0.stripSide != nil) == hasStrip }
        let mixed = rows.contains { $0.stripSide == nil } && rows.contains { $0.stripSide != nil }
        return mixed ? matching : rows
    }

    private static func pick(_ candidates: [Entry], hasDivision: Bool) -> Entry? {
        candidates.first { ($0.division != nil) == hasDivision } ?? candidates.first
    }

    private enum Family: Equatable { case phone, short, tall, flat, book, tent, laptop }

    private static func family(_ shape: WindowShape) -> Family {
        switch shape {
        case .phone: return .phone
        case .short: return .short
        case .tall: return .tall
        case .wide(gutter: nil): return .flat
        case .wide(gutter: .some): return .book
        case .shortWide: return .tent
        case .laptop: return .laptop
        }
    }

    /// How a live chrome differs from its entry, comparing only what the system reported.
    struct Drift: Equatable {
        /// One line per reported field more than 1 pt from the entry.
        var drift: [String] = []
        /// Fields the system did not report, so the entry's numbers are unverified.
        var unreported: [String] = []
    }

    /// Compares the reported clock, cutout, division and insets with the entry for this window. Filled-in fields are
    /// never evidence: they are listed as unreported.
    static func drift(_ live: WindowChrome) -> Drift {
        let reportedDivisions = live.divisions.filter { !$0.isFallback }
        guard let entry = entry(shape: live.shape, stripSide: live.strip?.side,
                                hasDivision: !reportedDivisions.isEmpty) else { return Drift() }
        var result = Drift()
        func far(_ a: CGRect, _ b: CGRect) -> Bool {
            abs(a.minX - b.minX) > 1 || abs(a.minY - b.minY) > 1 || abs(a.width - b.width) > 1
                || abs(a.height - b.height) > 1
        }
        func compare(_ name: String, live rect: CGRect?, entry expected: CGRect?) {
            guard let expected else {
                if let rect { result.drift.append("\(entry.name) \(name): reported \(rect), table none") }
                return
            }
            guard let rect else { result.unreported.append(name); return }
            let wanted = reanchor(expected, from: entry.size, to: live.size)
            if far(rect, wanted) { result.drift.append("\(entry.name) \(name): reported \(rect), table \(wanted)") }
        }
        let reported = live.occlusions.filter { !$0.isFallback }
        compare("clock", live: reported.first { $0.kind == .clock }?.frame, entry: entry.clock)
        compare("cutout", live: reported.first { $0.kind == .cutout }?.frame, entry: entry.cutout)
        if let division = entry.division {
            compare("division", live: reportedDivisions.first?.frame, entry: division.frame)
        }
        let a = live.safeInsets, b = entry.safeInsets
        if abs(a.top - b.top) > 1 || abs(a.leading - b.leading) > 1 || abs(a.bottom - b.bottom) > 1
            || abs(a.trailing - b.trailing) > 1 {
            result.drift.append("\(entry.name) insets: reported \(a), table \(b)")
        }
        return result
    }

    /// `rect` from a window of `from` moved into one of `to`, keeping its distance to its nearer horizontal and
    /// vertical edges.
    static func reanchor(_ rect: CGRect, from: CGSize, to: CGSize) -> CGRect {
        guard from != to else { return rect }
        let x = rect.minX <= from.width - rect.maxX ? rect.minX : to.width - (from.width - rect.maxX) - rect.width
        let y = rect.minY <= from.height - rect.maxY ? rect.minY : to.height - (from.height - rect.maxY) - rect.height
        return CGRect(x: x, y: y, width: rect.width, height: rect.height)
    }
}

// MARK: Environment

private struct WindowChromeKey: EnvironmentKey {
    static let defaultValue = WindowChrome.unknown
}

extension EnvironmentValues {
    /// The window's hardware, set by `readsWindowShape()` or `windowChrome(_:)`.
    var windowChrome: WindowChrome {
        get { self[WindowChromeKey.self] }
        set { self[WindowChromeKey.self] = newValue }
    }
}

extension View {
    /// Sets `\.windowChrome` and the three values derived from it, `\.windowShape`, `\.isHalfFolded` and
    /// `\.dockClock`, so they never disagree.
    func windowChrome(_ chrome: WindowChrome) -> some View {
        environment(\.windowChrome, chrome)
            .environment(\.windowShape, chrome.shape)
            .environment(\.isHalfFolded, chrome.fold != nil)
            .environment(\.dockClock, chrome.dockClock)
    }
}
