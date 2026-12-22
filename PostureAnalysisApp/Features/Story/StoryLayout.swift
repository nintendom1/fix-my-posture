import SwiftUI

/// How the workout chooser is drawn. `.tent` and `.wide` are large boxes that grow from the text box; `.tent` puts the
/// three main choices in one row when they fit, `.wide` always stacks them.
enum StoryChoicesStyle: Equatable {
    case standard, tent, wide

    /// The height of each choice button.
    var buttonHeight: CGFloat {
        switch self {
        case .standard: return HomeStyle.minimumTouchTarget
        case .tent: return 56
        case .wide: return 64
        }
    }

    /// True when the chooser is a box that resizes from the text box.
    var resizes: Bool { self != .standard }
}

/// Where the story's parts stand, from the container, the safe insets and the window's shape. Pure, so tests and the
/// story editor's preview can check the rectangles without drawing. All rectangles are in the container's own
/// coordinates (the full-bleed screen). `.phone` is the arrangement every ordinary iPhone has. `.short` is the same
/// arrangement with the text box held to about 30% of the height. `.wide` puts her on the left, large, with the five
/// controls in a row at the top of a column on the right and the text and chooser in the lower part of it. `.shortWide`
/// (tent mode) is the portrait arrangement in a landscape window: the text along the bottom, and the controls in a
/// column against the dock strip. `.laptop` puts the scene on the upright half and a tap pad, with the
/// controls, on the flat half.
struct StoryLayout: Equatable {
    /// Space either side of the text, and of the controls row.
    static let margin: CGFloat = HomeStyle.margin
    /// Height of the controls row, one touch target, and its gap above the ground.
    static let controlsHeight: CGFloat = HomeStyle.minimumTouchTarget
    static let controlsGap: CGFloat = 8
    /// On a short window the ground (text box and its padding) takes about this share of the height.
    static let shortGroundShare: CGFloat = 0.3
    /// The text box's height on a laptop's upright half, which leaves her the rest of it.
    static let laptopDialogueHeight: CGFloat = 110
    /// The smallest text box a short window gives: a label and three lines of the standard text.
    static let minimumShortDialogue: CGFloat = 118
    /// The share of the width her picture takes beside the column when flat sideways.
    static let widePictureShare: CGFloat = 0.5
    /// Space between the buttons of the controls column in the dock strip.
    static let controlsColumnGap: CGFloat = 12
    /// Where the floating text box begins, as a share of the window's width, when no fold is in the way.
    static let floatingTextShare: CGFloat = 0.44
    /// How long the box takes to grow between the text and the choices.
    static let boxSeconds = 0.35
    /// The tent's chooser box: about this share of the window's height, and never more than the cap below.
    static let tentChoicesShare: CGFloat = 0.43
    /// The most of the window's height the chooser box takes when sideways or in tent mode; its list scrolls past that.
    static let choicesCapShare: CGFloat = 0.45
    /// Where her eyes sit when she stands beside the column or in tent mode, as a share of the way down to the floor.
    static let wideEyeShare: CGFloat = 0.38
    /// The tallest she grows there, as a share of the stage's height; her head, not this, is what stops her.
    static let wideHeightShare: CGFloat = 1.1
    /// Nothing readable or tappable comes nearer the fold than this.
    static let foldMargin: CGFloat = 20
    /// The gap between the tap pad and the controls under it.
    static let padGap: CGFloat = 12

    /// Where the workout chooser sits relative to where the ground would put it. Only the laptop moves it, onto the pad.
    struct MenuSlot: Equatable {
        /// A fixed height for the chooser's panel; nil lets it take its own.
        var height: CGFloat?
        /// The height it counts for when the ground is laid out; nil is its own. Zero lets the last line stay put.
        var layoutHeight: CGFloat?
        var offset: CGSize

        static let natural = MenuSlot(height: nil, layoutHeight: nil, offset: .zero)
    }

    let container: CGSize
    /// The gym, behind everything.
    let backdrop: CGRect
    /// The area her frame and travel are sized in. `StoryStagingMath` runs inside it.
    let stage: CGRect
    /// The opaque porcelain floor, down to the bottom edge. It hides where her art is cut.
    let ground: CGRect
    /// The dialogue box, standing on the ground.
    let text: CGRect
    /// The workout chooser and the problem panel, which take the text box's place. Where `choicesStyle` is not
    /// `.standard` this is the larger box the text box grows into, standing on the same bottom edge.
    let menu: CGRect
    /// Close, History, Auto, Speed and Skip, in one row.
    let controls: CGRect
    /// Where a tap advances the story.
    let advancePad: CGRect
    /// Her eyes sit halfway between this and the floor's top.
    let spriteSafeTop: CGFloat
    /// Where her art is cut: the ground's top, or the window's bottom when she stands beside the column.
    let spriteFloorTop: CGFloat
    /// The column the text, chooser and controls stand in. The whole width, except beside her.
    let column: CGRect
    /// The part of the window the scene is drawn in, and clipped to. The rest is the flat half of a laptop.
    let scene: CGRect
    /// The large tap pad on a laptop's flat half; empty elsewhere.
    let pad: CGRect
    /// How far the controls move from where the column puts them.
    let controlsOffset: CGSize
    let menuSlot: MenuSlot
    /// The chooser's rectangle: the text box's place at the standard size, the larger box where it grows.
    var choices: CGRect { menu }
    /// True when the last line stays on screen while the chooser is up.
    let keepsTextAtMenu: Bool
    /// Which way the five controls run: along a row, or down a column against the dock strip in tent mode.
    var controlsAxis: Axis = .horizontal
    /// The size the controls take when it is not the column's width by one touch target (the tent's column).
    var controlsBox: CGSize?
    /// The space between the column's buttons: `controlsColumnGap`, or less where the strip is short.
    var columnGap: CGFloat { (controls.height - 5 * Self.controlsHeight) / 4 }
    /// True when the text floats over the picture on frosted glass, with no porcelain under it.
    var floatsText = false
    /// Where her eyes sit between `spriteSafeTop` and the floor, how tall she may grow as a share of the stage, and
    /// how near the stage's top her head may come. The defaults are the phone's.
    /// How the chooser is drawn: as on a phone, or large in a box that grows from the text box (`menu` is its rectangle).
    var choicesStyle: StoryChoicesStyle = .standard
    /// True when the chooser is its own solid porcelain card, and the ground steps aside while it shows: the tent's
    /// box, and the standard chooser when the controls stand in a strip (the ground cannot grow under it then).
    var solidChoices: Bool { choicesStyle == .tent || (choicesStyle == .standard && controlsAxis == .vertical) }
    var spriteEyeShare: CGFloat = 0.5
    var spriteHeightShare: CGFloat?
    var spriteHeadTop: CGFloat?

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
    ///   - chrome: the window's hardware, fitted to `container`; its shape picks the arrangement.
    static func make(container: CGSize, safeInsets: EdgeInsets, scaledDialogueHeight: CGFloat,
                     chrome: WindowChrome) -> StoryLayout {
        switch chrome.shape {
        case .phone, .tall:
            return phone(container: container, safeInsets: safeInsets, scaledDialogueHeight: scaledDialogueHeight,
                         chrome: chrome)
        case .short:
            let share = shortGroundShare * container.height
            let room = share - StoryStagingMath.floorTopPadding
                - StoryStagingMath.floorBottomPadding(safeBottom: safeInsets.bottom)
            return phone(container: container, safeInsets: safeInsets,
                         scaledDialogueHeight: min(scaledDialogueHeight, max(minimumShortDialogue, room)),
                         chrome: chrome)
        case .wide(let gutter):
            return wide(container: container, safeInsets: safeInsets, scaledDialogueHeight: scaledDialogueHeight,
                        gutter: gutter, chrome: chrome)
        case .shortWide:
            return tent(container: container, safeInsets: safeInsets, scaledDialogueHeight: scaledDialogueHeight,
                        chrome: chrome)
        case .laptop(let fold):
            return laptop(container: container, safeInsets: safeInsets, scaledDialogueHeight: scaledDialogueHeight,
                          fold: fold)
        }
    }

    private static func phone(container: CGSize, safeInsets: EdgeInsets, scaledDialogueHeight: CGFloat,
                              chrome: WindowChrome) -> StoryLayout {
        beside(container: container, safeInsets: safeInsets, scaledDialogueHeight: scaledDialogueHeight, splitAt: nil,
               chrome: chrome)
    }

    /// The five controls as a column in the strip (`WindowChrome.dockColumn`), clear of every occlusion at either end.
    /// Where 12 pt gaps do not fit, the gap shrinks, never below the 8 pt clearance, before any clearance is given up.
    private static func stripColumn(_ chrome: WindowChrome) -> CGRect {
        let tightest = WindowChrome.clearance
        for gap in stride(from: controlsColumnGap, through: tightest, by: -1) {
            if let column = chrome.dockColumn(count: 5, target: controlsHeight, gap: gap) { return column }
        }
        // Past the strip's usual edge margins, or with no strip (a tent window with too narrow an inset), the trailing
        // inset: the free stretch nearest the clock that holds the column.
        let trailing = max(0, chrome.safeInsets.trailing)
        let strip = chrome.strip?.rect ?? CGRect(x: chrome.size.width - trailing, y: 0, width: trailing,
                                                 height: chrome.size.height)
        let x = strip.midX - controlsHeight / 2
        let spans = chrome.freeSpans(over: x...x + controlsHeight)
        let buttons = 5 * controlsHeight
        let clockY = chrome.clock?.midY ?? 0
        func length(_ span: ClosedRange<CGFloat>) -> CGFloat { span.upperBound - span.lowerBound }
        func distance(_ span: ClosedRange<CGFloat>) -> CGFloat {
            max(0, span.lowerBound - clockY, clockY - span.upperBound)
        }
        let y: CGFloat
        let height: CGFloat
        if let span = spans.filter({ length($0) >= buttons + 4 * tightest }).min(by: { distance($0) < distance($1) }) {
            height = min(length(span), buttons + 4 * controlsColumnGap)
            y = clockY <= span.lowerBound ? span.lowerBound : span.upperBound - height
        } else {
            // Nothing holds it clear (no measured posture): centred on the largest free stretch, inside the window.
            height = buttons + 4 * tightest
            let middle = spans.max { length($0) < length($1) }.map { ($0.lowerBound + $0.upperBound) / 2 } ?? 0
            y = max(0, min(middle - height / 2, chrome.size.height - height))
        }
        return CGRect(x: x, y: y, width: controlsHeight, height: height)
    }

    /// The phone arrangement, or with `splitAt` her on the left of that x and the column on the right.
    private static func beside(container: CGSize, safeInsets: EdgeInsets, scaledDialogueHeight: CGFloat,
                               splitAt: (stageWidth: CGFloat, columnX: CGFloat)?, chrome: WindowChrome) -> StoryLayout {
        let whole = CGRect(origin: .zero, size: container)
        let dialogueHeight = StoryStagingMath.dialogueHeight(scaled: scaledDialogueHeight,
                                                             screenHeight: container.height)
        let groundTop = StoryStagingMath.floorTop(screenHeight: container.height, safeBottom: safeInsets.bottom,
                                                  dialogueHeight: dialogueHeight)
        let columnX = splitAt?.columnX ?? 0
        let column = CGRect(x: columnX, y: 0, width: container.width - columnX, height: container.height)
        let stage = CGRect(x: 0, y: 0, width: splitAt?.stageWidth ?? container.width, height: container.height)
        // Beside the column the porcelain covers only the column; she stands at full height on the left.
        let ground = CGRect(x: columnX, y: groundTop, width: container.width - columnX,
                            height: container.height - groundTop)
        // The dock strip on the right (84 pt, with the clock block at its top) holds nothing readable or tappable.
        let dock = max(0, safeInsets.trailing)
        let text = CGRect(x: columnX + margin, y: groundTop + StoryStagingMath.floorTopPadding,
                          width: column.width - 2 * margin - dock, height: dialogueHeight)
        let controls = CGRect(x: columnX + margin, y: groundTop - controlsGap - controlsHeight,
                              width: column.width - 2 * margin - dock, height: controlsHeight)
        var layout = StoryLayout(container: container, backdrop: whole, stage: stage, ground: ground, text: text,
                                 menu: text, controls: controls, advancePad: whole,
                                 spriteSafeTop: max(safeInsets.top, 12),
                                 spriteFloorTop: splitAt == nil ? groundTop : container.height,
                                 column: column, scene: whole, pad: .zero,
                                 controlsOffset: .zero, menuSlot: .natural, keepsTextAtMenu: false)
        // A real strip (the closed Duo's) holds the controls as a column below its clock block; the row above the text
        // box goes, and she keeps that space. Ordinary iPhones have no side inset and keep the row.
        if splitAt == nil, chrome.strip?.side == .trailing {
            let box = stripColumn(chrome)
            layout = layout.withControlsColumn(box, natural: controls.origin)
        }
        return layout
    }

    /// Sideways: her on the left, large, and the scene across the whole window. The text floats in a frosted box over
    /// the lower part of the picture to the right of her (right of the gutter, when there is one), and the five controls
    /// stand in a column inside the dock strip, below the clock block.
    private static func wide(container: CGSize, safeInsets: EdgeInsets, scaledDialogueHeight: CGFloat,
                             gutter: CGRect?, chrome: WindowChrome) -> StoryLayout {
        let whole = CGRect(origin: .zero, size: container)
        let stageWidth = gutter?.minX ?? container.width * widePictureShare
        let dialogueHeight = StoryStagingMath.dialogueHeight(scaled: scaledDialogueHeight,
                                                             screenHeight: container.height)
        // The strip on the right holds the controls. Without one they stand in the window's right margin.
        let dock = max(0, safeInsets.trailing)
        let hasStrip = chrome.strip?.side == .trailing
        let reserve = hasStrip ? dock : controlsHeight + 2 * margin
        let stripX = container.width - reserve
        let columnHeight = 5 * controlsHeight + 4 * controlsColumnGap
        let bottomMargin = max(safeInsets.bottom, margin)
        let controls: CGRect
        if hasStrip {
            controls = stripColumn(chrome)
        } else {
            let controlsY = max(0, min(max(safeInsets.top, margin), container.height - bottomMargin - columnHeight))
            controls = CGRect(x: stripX + (reserve - controlsHeight) / 2, y: controlsY, width: controlsHeight,
                              height: columnHeight)
        }
        // The text box: right of her, and of the gutter, and short of the strip.
        let left = max(container.width * floatingTextShare, (gutter?.maxX ?? 0) + margin)
        let right = (hasStrip ? stripX : controls.minX) - margin
        let width = max(0, right - left)
        let textBottom = container.height - StoryStagingMath.floorBottomPadding(safeBottom: safeInsets.bottom)
        let text = CGRect(x: left, y: textBottom - dialogueHeight, width: width, height: dialogueHeight)
        // The column the views pad inside: the text box and its margin, nothing wider.
        let column = CGRect(x: left - margin, y: 0, width: width + 2 * margin, height: container.height)
        let groundTop = text.minY - StoryStagingMath.floorTopPadding
        let ground = CGRect(x: column.minX, y: groundTop, width: column.width, height: container.height - groundTop)
        // The chooser box stands on the text box's bottom edge and grows up from it: 45% of the height, below the cutout.
        let belowCutout = chrome.topClearance(over: text.minX...max(text.minX, text.maxX))
        let choicesHeight = max(dialogueHeight, min((choicesCapShare * container.height).rounded(.down),
                                                    text.maxY - belowCutout))
        let menu = CGRect(x: text.minX, y: text.maxY - choicesHeight, width: width, height: choicesHeight)
        // The ground holds only the text box's height; the chooser grows over it.
        let slot = MenuSlot(height: nil, layoutHeight: dialogueHeight, offset: .zero)
        let natural = CGPoint(x: column.minX + margin, y: groundTop - controlsGap - controlsHeight)
        return StoryLayout(container: container, backdrop: whole, stage: CGRect(x: 0, y: 0, width: stageWidth,
                                                                              height: container.height),
                           ground: ground, text: text, menu: menu, controls: controls, advancePad: whole,
                           spriteSafeTop: 0, spriteFloorTop: container.height, column: column, scene: whole,
                           pad: .zero,
                           controlsOffset: CGSize(width: controls.minX - natural.x, height: controls.minY - natural.y),
                           menuSlot: slot, keepsTextAtMenu: false, controlsAxis: .vertical,
                           controlsBox: controls.size, floatsText: true, choicesStyle: .wide,
                           spriteEyeShare: wideEyeShare,
                           spriteHeightShare: wideHeightShare, spriteHeadTop: 0.05 * container.height)
    }

    /// Tent mode: the phone's arrangement in a landscape window. She stands large and centred in what the dock strip
    /// leaves, the text runs along the bottom across the window less the strip, and the five controls form a column
    /// inside the strip, clear of the clock block (below it at the top, above it at the bottom).
    private static func tent(container: CGSize, safeInsets: EdgeInsets, scaledDialogueHeight: CGFloat,
                             chrome: WindowChrome) -> StoryLayout {
        let whole = CGRect(origin: .zero, size: container)
        // The strip is on the left when the phone is turned the other way, as the tent workout finds it.
        let mirrored = chrome.isMirrored
        let stripLeading = mirrored ? safeInsets.leading : 0
        let stripTrailing = mirrored ? 0 : max(0, safeInsets.trailing)
        let free = CGRect(x: stripLeading, y: 0, width: container.width - stripLeading - stripTrailing,
                          height: container.height)
        // The clock block is at the top of a left strip and the bottom of a right one; the column stands against it.
        let controls = stripColumn(chrome)
        // The porcelain and the text fill the window less the strip.
        let column = free
        // A short window's rule: the ground takes about 30% of the height, and a long line scrolls.
        let room = shortGroundShare * container.height - StoryStagingMath.floorTopPadding
            - StoryStagingMath.floorBottomPadding(safeBottom: safeInsets.bottom)
        let dialogueHeight = StoryStagingMath.dialogueHeight(
            scaled: min(scaledDialogueHeight, max(minimumShortDialogue, room)), screenHeight: container.height)
        let groundTop = StoryStagingMath.floorTop(screenHeight: container.height, safeBottom: safeInsets.bottom,
                                                  dialogueHeight: dialogueHeight)
        let ground = CGRect(x: column.minX, y: groundTop, width: column.width, height: container.height - groundTop)
        let text = CGRect(x: column.minX + margin, y: groundTop + StoryStagingMath.floorTopPadding,
                          width: column.width - 2 * margin, height: dialogueHeight)
        let natural = CGPoint(x: column.minX + margin, y: groundTop - controlsGap - controlsHeight)
        // The chooser box stands on the text box's bottom edge and grows up from it, about 43% of the height.
        let menuHeight = min((tentChoicesShare * container.height).rounded(),
                             (choicesCapShare * container.height).rounded(.down))
        let menu = CGRect(x: text.minX, y: text.maxY - menuHeight, width: text.width, height: menuHeight)
        return StoryLayout(container: container, backdrop: whole, stage: free, ground: ground, text: text,
                           menu: menu, controls: controls, advancePad: whole, spriteSafeTop: max(safeInsets.top, 12),
                           spriteFloorTop: groundTop, column: column, scene: whole, pad: .zero,
                           controlsOffset: CGSize(width: controls.minX - natural.x, height: controls.minY - natural.y),
                           menuSlot: MenuSlot(height: nil, layoutHeight: dialogueHeight, offset: .zero),
                           keepsTextAtMenu: false, controlsAxis: .vertical,
                           controlsBox: controls.size, choicesStyle: .tent,
                           spriteEyeShare: wideEyeShare, spriteHeightShare: wideHeightShare,
                           spriteHeadTop: 12)
    }

    /// Half open: the scene on the upright half, clipped at the fold; a large pad, with the controls under it, below.
    private static func laptop(container: CGSize, safeInsets: EdgeInsets, scaledDialogueHeight: CGFloat,
                               fold: CGRect) -> StoryLayout {
        let upright = CGRect(x: 0, y: 0, width: container.width, height: fold.minY)
        let keepOutTop = fold.minY - foldMargin
        let keepOutBottom = fold.maxY + foldMargin
        let dialogueHeight = min(StoryStagingMath.dialogueHeight(scaled: scaledDialogueHeight,
                                                                 screenHeight: upright.height),
                                 laptopDialogueHeight)
        let groundTop = keepOutTop - dialogueHeight - StoryStagingMath.floorTopPadding
        let ground = CGRect(x: 0, y: groundTop, width: container.width, height: upright.maxY - groundTop)
        let text = CGRect(x: margin, y: groundTop + StoryStagingMath.floorTopPadding,
                          width: container.width - 2 * margin, height: dialogueHeight)
        let controlsY = max(keepOutBottom, container.height - max(safeInsets.bottom, 12) - controlsGap - controlsHeight)
        let controls = CGRect(x: margin, y: controlsY, width: text.width, height: controlsHeight)
        let padHeight = max(0, controlsY - padGap - keepOutBottom)
        let pad = CGRect(x: margin, y: keepOutBottom, width: text.width, height: padHeight)
        // Where the column's own flow puts the row: just above the ground.
        let natural = CGPoint(x: margin, y: groundTop - controlsGap - controlsHeight)
        // The chooser stands where the text box's bottom is, so a pad-high panel there reaches up to `text.maxY - height`.
        let slot = MenuSlot(height: padHeight, layoutHeight: 0,
                            offset: CGSize(width: 0, height: pad.minY - (text.maxY - padHeight)))
        return StoryLayout(container: container, backdrop: upright, stage: upright, ground: ground, text: text,
                           menu: pad, controls: controls, advancePad: upright,
                           spriteSafeTop: max(safeInsets.top, 12), spriteFloorTop: groundTop,
                           column: upright, scene: upright, pad: pad,
                           controlsOffset: CGSize(width: controls.minX - natural.x, height: controls.minY - natural.y),
                           menuSlot: slot, keepsTextAtMenu: true)
    }

    /// The same layout with the controls moved into a column at `box`, from where the column's flow puts the row.
    private func withControlsColumn(_ box: CGRect, natural: CGPoint) -> StoryLayout {
        var copy = self
        copy = StoryLayout(container: container, backdrop: backdrop, stage: stage, ground: ground, text: text,
                           menu: menu, controls: box, advancePad: advancePad, spriteSafeTop: spriteSafeTop,
                           spriteFloorTop: spriteFloorTop, column: column, scene: scene, pad: pad,
                           controlsOffset: CGSize(width: box.minX - natural.x, height: box.minY - natural.y),
                           // The chooser stands over the text box's place without growing the ground, so the column
                           // in the strip keeps its place when the chooser opens.
                           menuSlot: MenuSlot(height: nil, layoutHeight: text.height, offset: .zero),
                           keepsTextAtMenu: keepsTextAtMenu, controlsAxis: .vertical,
                           controlsBox: box.size, floatsText: floatsText, choicesStyle: choicesStyle,
                           spriteEyeShare: spriteEyeShare, spriteHeightShare: spriteHeightShare,
                           spriteHeadTop: spriteHeadTop)
        return copy
    }

    /// Her frame in container coordinates, for art of this width over height.
    func spriteFrame(aspect: CGFloat) -> CGRect {
        let local = StoryStagingMath.spriteFrame(in: stage.size, safeTop: spriteSafeTop - stage.minY,
                                                 floorTop: spriteFloorTop - stage.minY, aspect: aspect,
                                                 eyeShare: spriteEyeShare, heightShare: spriteHeightShare,
                                                 headTop: spriteHeadTop)
        return local.offsetBy(dx: stage.minX, dy: stage.minY)
    }

    // What the player's views pad by, read off the rectangles so the view holds no numbers of its own.
    var horizontalMargin: CGFloat { text.minX - column.minX }
    var groundTopPadding: CGFloat { text.minY - ground.minY }
    var groundBottomPadding: CGFloat { ground.maxY - text.maxY }
    var controlsBottomGap: CGFloat { ground.minY - (controls.maxY - controlsOffset.height) }
    var controlsMargin: CGFloat { controls.minX - controlsOffset.width - column.minX }
    /// Space the dock strip takes from the right of the text and controls.
    var trailingInset: CGFloat { column.maxX - text.maxX - horizontalMargin }
    var textHeight: CGFloat { text.height }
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
