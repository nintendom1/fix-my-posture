import SwiftUI

/// Where the story's parts stand, from the container, the safe insets and the window's shape. Pure, so tests and the
/// story editor's preview can check the rectangles without drawing. All rectangles are in the container's own
/// coordinates (the full-bleed screen). `.phone` is the arrangement every ordinary iPhone has. `.short` is the same
/// arrangement with the text box held to about 30% of the height. `.wide` puts her on the left and the text, chooser
/// and controls in a column on the right. `.laptop` puts the scene on the upright half and a tap pad, with the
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
    /// The share of the width her picture takes beside the column: half when flat sideways, a third and a bit in tent
    /// mode, where the column needs the room.
    static let widePictureShare: CGFloat = 0.5
    static let tentPictureShare: CGFloat = 0.35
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
    /// The workout chooser and the problem panel, which take the text box's place.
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
    /// True when the last line stays on screen while the chooser is up.
    let keepsTextAtMenu: Bool

    /// - Parameters:
    ///   - scaledDialogueHeight: the text box's height at the current text size.
    ///   - shape: the window's shape; every ordinary iPhone is `.phone`.
    static func make(container: CGSize, safeInsets: EdgeInsets, scaledDialogueHeight: CGFloat,
                     shape: WindowShape = .phone) -> StoryLayout {
        switch shape {
        case .phone, .tall:
            return phone(container: container, safeInsets: safeInsets, scaledDialogueHeight: scaledDialogueHeight)
        case .short:
            let share = shortGroundShare * container.height
            let room = share - StoryStagingMath.floorTopPadding
                - StoryStagingMath.floorBottomPadding(safeBottom: safeInsets.bottom)
            return phone(container: container, safeInsets: safeInsets,
                         scaledDialogueHeight: min(scaledDialogueHeight, max(minimumShortDialogue, room)))
        case .wide(let gutter):
            return wide(container: container, safeInsets: safeInsets, scaledDialogueHeight: scaledDialogueHeight,
                        gutter: gutter, pictureShare: widePictureShare)
        case .shortWide:
            return wide(container: container, safeInsets: safeInsets, scaledDialogueHeight: scaledDialogueHeight,
                        gutter: nil, pictureShare: tentPictureShare)
        case .laptop(let fold):
            return laptop(container: container, safeInsets: safeInsets, scaledDialogueHeight: scaledDialogueHeight,
                          fold: fold)
        }
    }

    private static func phone(container: CGSize, safeInsets: EdgeInsets, scaledDialogueHeight: CGFloat) -> StoryLayout {
        beside(container: container, safeInsets: safeInsets, scaledDialogueHeight: scaledDialogueHeight, splitAt: nil)
    }

    /// The phone arrangement, or with `splitAt` her on the left of that x and the column on the right.
    private static func beside(container: CGSize, safeInsets: EdgeInsets, scaledDialogueHeight: CGFloat,
                               splitAt: (stageWidth: CGFloat, columnX: CGFloat)?) -> StoryLayout {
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
        return StoryLayout(container: container, backdrop: whole, stage: stage, ground: ground, text: text,
                           menu: text, controls: controls, advancePad: whole,
                           spriteSafeTop: max(safeInsets.top, 12),
                           spriteFloorTop: splitAt == nil ? groundTop : container.height,
                           column: column, scene: whole, pad: .zero,
                           controlsOffset: .zero, menuSlot: .natural, keepsTextAtMenu: false)
    }

    /// Sideways: her on the left, the text and controls in a column on the right. With a gutter, the left edge of the
    /// column is the gutter's far side, so nothing readable crosses it.
    private static func wide(container: CGSize, safeInsets: EdgeInsets, scaledDialogueHeight: CGFloat,
                             gutter: CGRect?, pictureShare: CGFloat) -> StoryLayout {
        let stageWidth = gutter?.minX ?? container.width * pictureShare
        let columnX = gutter?.maxX ?? container.width * pictureShare
        return beside(container: container, safeInsets: safeInsets, scaledDialogueHeight: scaledDialogueHeight,
                      splitAt: (stageWidth, columnX))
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

    /// Her frame in container coordinates, for art of this width over height.
    func spriteFrame(aspect: CGFloat) -> CGRect {
        let local = StoryStagingMath.spriteFrame(in: stage.size, safeTop: spriteSafeTop - stage.minY,
                                                 floorTop: spriteFloorTop - stage.minY, aspect: aspect)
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

    /// - Parameter frame: the view's rectangle in the window.
    static func make(frame: CGRect, shape: WindowShape) -> StoryRatingLayout {
        switch shape {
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
