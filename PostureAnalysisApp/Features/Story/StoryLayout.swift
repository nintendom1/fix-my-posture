import SwiftUI

/// The five reading controls, in their order along the row and down the column.
enum StoryControl: Int, CaseIterable {
    case close, auto, speed, history, skip
}

/// Where the story's parts stand, from the container, the safe insets and the window's hardware. Pure, so tests and the
/// story editor's preview can check the rectangles without drawing. All rectangles are in the container's own
/// coordinates (the full-bleed screen).
///
/// There is one arrangement: an opaque sheet docked to the bottom edge of its `region`, edge to edge in it, with the
/// text box inside. The workout chooser and the failed scene are the same sheet grown upward. The shape only picks the
/// rectangles: the whole window; the window less the dock strip; what is right of the fold when wide; or, on a laptop,
/// the upright half for the text and the flat half for the chooser and everything tapped, since a tap on the upright half
/// rocks the phone.
struct StoryLayout: Equatable {
    /// Space either side of the text, and of the controls row.
    static let margin: CGFloat = HomeStyle.margin
    /// Height of the controls row, one touch target, and its gap above the sheet.
    static let controlsHeight: CGFloat = HomeStyle.minimumTouchTarget
    static let controlsGap: CGFloat = 8
    /// Space between the buttons gathered at the row's end, and between those of the column in the dock strip.
    static let controlsRowGap: CGFloat = 10
    static let controlsColumnGap: CGFloat = 12
    /// On a short window the text's sheet takes about this share of the height.
    static let shortPanelShare: CGFloat = 0.3
    /// The smallest text box a short window gives: a label and three lines of the standard text.
    static let minimumShortDialogue: CGFloat = 118
    /// The text box's height on a laptop's upright half, which leaves her the rest of it.
    static let laptopDialogueHeight: CGFloat = 110
    /// The most of its region's height the chooser's sheet takes; its content scrolls past that. Not where the chooser
    /// covers nothing (`choicesFillRegion`).
    static let choicesShare: CGFloat = 0.55
    /// How long the sheet takes to grow between the text and the choices.
    static let growSeconds = 0.35
    /// The share of the width her picture takes when sideways with no fold to stop at.
    static let widePictureShare: CGFloat = 0.5
    /// Where her eyes sit in a window wider than tall, as a share of the way down to the floor.
    static let wideEyeShare: CGFloat = 0.38
    /// The tallest she grows there, as a share of the stage's height; her head, not this, is what stops her.
    static let wideHeightShare: CGFloat = 1.1
    /// How far down her art her chin and the top of her hair are, and how far clear of the grown sheet her chin is kept.
    static let chinShare: CGFloat = 0.604
    static let hairShare: CGFloat = 0.113
    static let chinGap: CGFloat = 8
    /// Nothing readable or tappable comes nearer the fold than this.
    static let foldMargin: CGFloat = 20

    let container: CGSize
    /// The part of the window the scene is drawn in, and clipped to. The rest is the flat half of a laptop.
    let backdrop: CGRect
    /// The area her frame and travel are sized in. `StoryStagingMath` runs inside it.
    let stage: CGRect
    /// The sheet while reading, down to its region's bottom edge. It hides where her art is cut.
    let panel: CGRect
    /// The text box, inside the sheet.
    let text: CGRect
    /// Where the chooser's sheet docks: the text's own region, except on a laptop, where it is the flat half.
    let choicesRegion: CGRect
    /// The tallest the chooser's sheet grows, and the space in it below the chooser.
    let choicesCap: CGFloat
    let choicesBottomPadding: CGFloat
    /// Close, Auto, Speed, History and Skip while reading: a column in the dock strip, a row above the sheet, or a row at
    /// the top of a laptop's flat half.
    let controls: CGRect
    let controlsAxis: Axis
    /// The large tap pad on a laptop's flat half, under the buttons, and the most the chooser fills there; empty elsewhere.
    let pad: CGRect
    /// True on a laptop: the chooser has the flat half, so the last line stays up.
    let keepsTextAtMenu: Bool
    /// True where the chooser covers nothing, so it may be as tall as its content and the room there: on a laptop's flat
    /// half, and beside her when wide.
    let choicesFillRegion: Bool
    /// Her eyes sit `spriteEyeShare` of the way from here to `spriteFloorTop`, where her art is cut: the sheet's top, or
    /// the window's bottom when she stands beside the sheet.
    let spriteSafeTop: CGFloat
    let spriteFloorTop: CGFloat
    /// How tall she may grow as a share of the stage, and how near its top her head may come; nil is the phone's.
    let spriteEyeShare: CGFloat
    let spriteHeightShare: CGFloat?
    let spriteHeadTop: CGFloat?
    /// The highest the top of her hair may be raised: below the clock, a lens or the safe area over her.
    let spriteHighest: CGFloat

    /// The old signature, through `WindowChrome.legacy`.
    /// - Parameters:
    ///   - shape: the window's shape; every ordinary iPhone is `.phone`.
    ///   - clock: where the system reports the clock and battery block; nil uses `DuoPostures`.
    static func make(container: CGSize, safeInsets: EdgeInsets, scaledDialogueHeight: CGFloat,
                     shape: WindowShape = .phone, clock: CGRect? = nil) -> StoryLayout {
        make(container: container, safeInsets: safeInsets, scaledDialogueHeight: scaledDialogueHeight,
             chrome: .legacy(size: container, safeInsets: safeInsets, shape: shape, clock: clock))
    }

    /// - Parameters:
    ///   - scaledDialogueHeight: the text box's height at the current text size.
    ///   - chrome: the window's hardware, fitted to `container`; its shape picks the rectangles.
    static func make(container: CGSize, safeInsets: EdgeInsets, scaledDialogueHeight: CGFloat,
                     chrome: WindowChrome) -> StoryLayout {
        let topPadding = StoryStagingMath.floorTopPadding
        let edgePadding = StoryStagingMath.floorBottomPadding(safeBottom: safeInsets.bottom)
        // The strip is picture from top to bottom and holds only the clock and the buttons, so no region enters it.
        var region = chrome.beside
        var stage = region
        var backdrop = CGRect(origin: .zero, size: container)
        var choicesRegion: CGRect?
        var flatRow: CGRect?
        var textHeight = scaledDialogueHeight
        var textBottomPadding = edgePadding
        var pad = CGRect.zero
        var isWide = false
        switch chrome.shape {
        case .phone, .tall:
            break
        case .short, .shortWide:
            let room = shortPanelShare * container.height - topPadding - edgePadding
            textHeight = min(textHeight, max(minimumShortDialogue, room))
        case .wide(let gutter):
            // Flat or half open, the sheet starts a margin right of the fold, so no line of text crosses the crease.
            let middle = CGRect(x: container.width * widePictureShare, y: 0, width: 0, height: container.height)
            let fold = gutter ?? chrome.divisions.first?.frame ?? middle
            let left = min(fold.maxX + margin, region.maxX)
            isWide = true
            stage = CGRect(x: 0, y: 0, width: fold.minX, height: container.height)
            region = CGRect(x: left, y: 0, width: region.maxX - left, height: container.height)
        case .laptop(let fold):
            region = CGRect(x: 0, y: 0, width: container.width, height: fold.minY)
            stage = region
            backdrop = region
            textHeight = min(textHeight, laptopDialogueHeight)
            textBottomPadding = foldMargin
            let flat = CGRect(x: 0, y: fold.maxY, width: container.width, height: max(0, container.height - fold.maxY))
            choicesRegion = flat
            let row = CGRect(x: margin, y: flat.minY + foldMargin, width: flat.width - 2 * margin, height: controlsHeight)
            flatRow = row
            pad = CGRect(x: margin, y: row.maxY + controlsGap, width: row.width,
                         height: max(0, flat.maxY - edgePadding - row.maxY - controlsGap))
        }
        let textBox = StoryStagingMath.dialogueHeight(scaled: textHeight, screenHeight: region.height)
        let panelHeight = topPadding + textBox + textBottomPadding
        let panel = CGRect(x: region.minX, y: region.maxY - panelHeight, width: region.width, height: panelHeight)
        let text = CGRect(x: panel.minX + margin, y: panel.minY + topPadding, width: max(0, panel.width - 2 * margin),
                          height: textBox)
        // The chooser's sheet stays below what the system puts at the top of the window.
        let choices = choicesRegion ?? region
        let highest = chrome.topClearance(over: region.minX...max(region.minX, region.maxX))
        let choicesCap: CGFloat
        if flatRow != nil {
            choicesCap = topPadding + pad.height + edgePadding
        } else if isWide {
            choicesCap = choices.maxY - max(highest, safeInsets.top, WindowChrome.clearance)
        } else {
            choicesCap = min(choicesShare * choices.height, choices.maxY - highest)
        }
        let isSideways = isWide || chrome.shape == .shortWide
        let row = CGRect(x: panel.minX + margin, y: panel.minY - controlsGap - controlsHeight,
                         width: max(0, panel.width - 2 * margin), height: controlsHeight)
        let safeTop = isWide ? 0 : max(safeInsets.top, 12)
        // Her head is in the middle half of the stage; a lens beside it does not hold her down.
        let head = (stage.midX - stage.width / 4)...(stage.midX + stage.width / 4)
        return StoryLayout(
            container: container, backdrop: backdrop, stage: stage, panel: panel, text: text,
            choicesRegion: choices,
            choicesCap: choicesCap,
            choicesBottomPadding: edgePadding,
            controls: chrome.strip.map { column(in: $0.rect, chrome: chrome) } ?? flatRow ?? row,
            controlsAxis: chrome.strip == nil ? .horizontal : .vertical, pad: pad,
            keepsTextAtMenu: choicesRegion != nil, choicesFillRegion: isWide || choicesRegion != nil,
            spriteSafeTop: safeTop,
            spriteFloorTop: isWide ? container.height : panel.minY,
            spriteEyeShare: isSideways ? wideEyeShare : 0.5,
            spriteHeightShare: isSideways ? wideHeightShare : nil,
            spriteHeadTop: isWide ? 0.05 * container.height : (isSideways ? 12 : nil),
            spriteHighest: max(safeTop, chrome.topClearance(over: head)))
    }

    // MARK: Controls

    /// The five controls as a column in the strip (`WindowChrome.dockColumn`), clear of every occlusion at either end.
    /// Where 12 pt gaps do not fit, the gap shrinks, never below the 8 pt clearance, before any clearance is given up.
    private static func column(in strip: CGRect, chrome: WindowChrome) -> CGRect {
        let count = StoryControl.allCases.count
        let tightest = WindowChrome.clearance
        for gap in stride(from: controlsColumnGap, through: tightest, by: -1) {
            if let column = chrome.dockColumn(count: count, target: controlsHeight, gap: gap) { return column }
        }
        // Past the strip's usual edge margins: the free stretch nearest the clock that holds the column.
        let x = strip.midX - controlsHeight / 2
        let spans = chrome.freeSpans(over: x...x + controlsHeight)
        let buttons = CGFloat(count) * controlsHeight, gaps = CGFloat(count - 1)
        let clockY = chrome.clock?.midY ?? 0
        func length(_ span: ClosedRange<CGFloat>) -> CGFloat { span.upperBound - span.lowerBound }
        func distance(_ span: ClosedRange<CGFloat>) -> CGFloat {
            max(0, span.lowerBound - clockY, clockY - span.upperBound)
        }
        let y: CGFloat
        let height: CGFloat
        if let span = spans.filter({ length($0) >= buttons + gaps * tightest }).min(by: { distance($0) < distance($1) }) {
            height = min(length(span), buttons + gaps * controlsColumnGap)
            y = clockY <= span.lowerBound ? span.lowerBound : span.upperBound - height
        } else {
            // Nothing holds it clear (no measured posture): centred on the largest free stretch, inside the window.
            height = buttons + gaps * tightest
            let middle = spans.max { length($0) < length($1) }.map { ($0.lowerBound + $0.upperBound) / 2 } ?? 0
            y = max(0, min(middle - height / 2, chrome.size.height - height))
        }
        return CGRect(x: x, y: y, width: controlsHeight, height: height)
    }

    /// The space between the column's buttons: `controlsColumnGap`, or less where the strip is short.
    var columnGap: CGFloat {
        let count = CGFloat(StoryControl.allCases.count)
        return (controls.height - count * Self.controlsHeight) / (count - 1)
    }

    /// Where one button stands over `sheet`. The column and a laptop's row never move, so Close and History keep their
    /// places at the chooser; elsewhere the row rides the sheet's top edge, with Close at its start and the rest
    /// gathered at its end.
    func place(_ control: StoryControl, over sheet: CGRect, atMenu: Bool) -> CGRect {
        let side = Self.controlsHeight
        let size = CGSize(width: side, height: side)
        if controlsAxis == .vertical {
            let y = controls.minY + CGFloat(control.rawValue) * (side + columnGap)
            return CGRect(origin: CGPoint(x: controls.minX, y: y), size: size)
        }
        let y = controls.minY + sheet.minY - panel.minY
        if control == .close { return CGRect(origin: CGPoint(x: controls.minX, y: y), size: size) }
        let after = atMenu && !keepsTextAtMenu ? 0 : CGFloat(StoryControl.skip.rawValue - control.rawValue)
        let x = controls.maxX - side - after * (side + Self.controlsRowGap)
        return CGRect(origin: CGPoint(x: x, y: y), size: size)
    }

    /// The chooser's second Back: a round button in the dock strip, right under Close, where Auto stands while reading.
    /// Nil where there is no strip.
    var stripBack: CGRect? {
        controlsAxis == .vertical ? place(.auto, over: panel, atMenu: true) : nil
    }

    // MARK: The sheet at the chooser

    /// The chooser's (or the failed scene's) box for content this tall: in the text box's place, never shorter than
    /// it, and as tall as the sheet's cap lets it grow. On a laptop it hangs from the buttons, so its title and choices
    /// keep their place from page to page and what is spare is below them.
    func choices(height: CGFloat) -> CGRect {
        let tallest = choicesCap - StoryStagingMath.floorTopPadding - choicesBottomPadding
        let height = max(text.height, min(height, tallest))
        let y = keepsTextAtMenu ? pad.minY : choicesRegion.maxY - choicesBottomPadding - height
        return CGRect(x: choicesRegion.minX + Self.margin, y: y,
                      width: max(0, choicesRegion.width - 2 * Self.margin), height: height)
    }

    /// The sheet with a chooser of this height in it: the reading sheet's x, width and bottom edge. A laptop's stays as
    /// it is, since the flat half is the chooser's surface.
    func panel(choicesHeight: CGFloat) -> CGRect {
        guard !keepsTextAtMenu else { return panel }
        let top = choices(height: choicesHeight).minY - StoryStagingMath.floorTopPadding
        return CGRect(x: panel.minX, y: top, width: panel.width, height: panel.maxY - top)
    }

    /// Her frame in container coordinates, for art of this width over height.
    func spriteFrame(aspect: CGFloat) -> CGRect {
        let local = StoryStagingMath.spriteFrame(in: stage.size, safeTop: spriteSafeTop - stage.minY,
                                                 floorTop: spriteFloorTop - stage.minY, aspect: aspect,
                                                 eyeShare: spriteEyeShare, heightShare: spriteHeightShare,
                                                 headTop: spriteHeadTop)
        return local.offsetBy(dx: stage.minX, dy: stage.minY)
    }

    /// The sheet's sides where it stands under her but not under the whole picture, beside a dock strip; nil elsewhere.
    var spriteSpanUnderSheet: ClosedRange<CGFloat>? {
        let isUnderHer = stage.midX > panel.minX && stage.midX < panel.maxX
        return isUnderHer && panel.width < backdrop.width - 0.5 ? panel.minX...panel.maxX : nil
    }

    /// How far she rises with the sheet when it grows over her chin: enough to clear it, as far as the top of her hair
    /// has room. Never more than the sheet itself rises, so her cut edge stays behind it.
    /// - Parameter zoom: how much larger than her frame the scene draws her, about her face.
    func spriteRise(aspect: CGFloat, zoom: CGFloat = 1, over sheet: CGRect) -> CGFloat {
        let frame = spriteFrame(aspect: aspect)
        let face = StoryStagingMath.faceAnchor.y
        func drawn(_ share: CGFloat) -> CGFloat { frame.minY + frame.height * (face + zoom * (share - face)) }
        let covered = drawn(Self.chinShare) - sheet.minY
        guard frame.midX > sheet.minX, frame.midX < sheet.maxX else { return 0 }
        // At her usual size a chin that is clear by less than the gap is left alone, as on ordinary iPhones, so the gap
        // builds up with what was covered and a page of another height never makes her jump. A close-up keeps all of it.
        let wanted = covered + (zoom > 1 ? Self.chinGap : min(Self.chinGap, covered))
        let room = drawn(Self.hairShare) - spriteHighest
        return max(0, min(wanted, room, panel.minY - sheet.minY))
    }

    /// How much larger than her frame she is drawn over a grown sheet: the scene's own `zoom`, unless not even
    /// `spriteRise` gets the chin of that close-up clear by `chinGap`. Then it is the largest that clears both her chin
    /// and the top of her hair, and never less than her usual size.
    func spriteZoom(_ zoom: CGFloat, aspect: CGFloat, over sheet: CGRect) -> CGFloat {
        let frame = spriteFrame(aspect: aspect)
        let face = StoryStagingMath.faceAnchor.y
        let eyes = frame.minY + face * frame.height
        let chin = (Self.chinShare - face) * frame.height, hair = (face - Self.hairShare) * frame.height
        let floor = sheet.minY - Self.chinGap
        guard zoom > 1, sheet.minY < panel.minY, frame.midX > sheet.minX, frame.midX < sheet.maxX,
              eyes + zoom * chin - spriteRise(aspect: aspect, zoom: zoom, over: sheet) > floor + 0.01
        else { return zoom }
        // Her head between the sheet and what is over it; her chin with all the rise the sheet allows; her hair with none.
        let fits = min((floor - spriteHighest) / (chin + hair), (floor + panel.minY - sheet.minY - eyes) / chin,
                       (eyes - spriteHighest) / hair)
        return min(zoom, max(1, fits))
    }
}

/// Where the weekly rating's parts stand: the card on the upright half of a laptop with its continue button on the
/// flat half, and a narrower card sideways. Pure, from the view's rectangle in the window.
struct StoryRatingLayout: Equatable {
    /// The widest the card grows.
    static let wideContentWidth: CGFloat = 560

    /// The widest the card grows; nil is the whole width, as on a phone.
    let maxContentWidth: CGFloat?
    /// Space kept clear on the left, beside a gutter.
    let leadingReserve: CGFloat
    /// Space kept clear under the card, so it stays on the upright half.
    let bottomReserve: CGFloat
    /// The continue button in the view's own coordinates; empty unless the phone is a laptop.
    let continueButton: CGRect

    /// The old signature: only the shape is read.
    static func make(frame: CGRect, shape: WindowShape) -> StoryRatingLayout {
        make(frame: frame, chrome: .legacy(size: CGSize(width: frame.maxX, height: frame.maxY),
                                           safeInsets: EdgeInsets(), shape: shape))
    }

    /// - Parameters:
    ///   - frame: the view's rectangle in the window.
    ///   - chrome: the window's hardware; only its shape is read.
    static func make(frame: CGRect, chrome: WindowChrome) -> StoryRatingLayout {
        switch chrome.shape {
        case .phone, .tall, .short, .shortWide:
            return StoryRatingLayout(maxContentWidth: nil, leadingReserve: 0, bottomReserve: 0, continueButton: .zero)
        case .wide(let gutter):
            // Centred in what is left of the gutter, if there is one.
            let reserve = gutter.map { max(0, $0.maxX - frame.minX) } ?? 0
            return StoryRatingLayout(maxContentWidth: wideContentWidth, leadingReserve: reserve, bottomReserve: 0,
                                     continueButton: .zero)
        case .laptop(let fold):
            let reserve = max(0, frame.maxY - (fold.minY - StoryLayout.foldMargin))
            let top = fold.maxY + StoryLayout.foldMargin - frame.minY
            let bottom = frame.height - max(0, StoryLayout.foldMargin)
            let height = HomeStyle.continueButtonHeight
            let y = min(max(top, 0), max(bottom - height, 0))
            return StoryRatingLayout(maxContentWidth: nil, leadingReserve: 0, bottomReserve: reserve,
                                     continueButton: CGRect(x: StoryLayout.margin, y: y,
                                                            width: frame.width - 2 * StoryLayout.margin, height: height))
        }
    }
}
