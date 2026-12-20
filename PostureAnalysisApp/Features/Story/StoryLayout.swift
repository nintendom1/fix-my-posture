import SwiftUI

/// Where the story's parts stand, from the container, the safe insets and the window's shape. Pure, so tests and the
/// story editor's preview can check the rectangles without drawing. All rectangles are in the container's own
/// coordinates (the full-bleed screen). Only `.phone` has its own arrangement for now; every shape resolves to it.
struct StoryLayout: Equatable {
    /// Space either side of the text, and of the controls row.
    static let margin: CGFloat = HomeStyle.margin
    /// Height of the controls row, one touch target, and its gap above the ground.
    static let controlsHeight: CGFloat = HomeStyle.minimumTouchTarget
    static let controlsGap: CGFloat = 8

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
    /// Her eyes sit halfway between this and the ground's top.
    let spriteSafeTop: CGFloat

    /// - Parameters:
    ///   - scaledDialogueHeight: the text box's height at the current text size.
    ///   - shape: every shape resolves to the phone arrangement until the layouts that follow are added.
    static func make(container: CGSize, safeInsets: EdgeInsets, scaledDialogueHeight: CGFloat,
                     shape: WindowShape = .phone) -> StoryLayout {
        phone(container: container, safeInsets: safeInsets, scaledDialogueHeight: scaledDialogueHeight)
    }

    private static func phone(container: CGSize, safeInsets: EdgeInsets, scaledDialogueHeight: CGFloat) -> StoryLayout {
        let whole = CGRect(origin: .zero, size: container)
        let dialogueHeight = StoryStagingMath.dialogueHeight(scaled: scaledDialogueHeight,
                                                             screenHeight: container.height)
        let groundTop = StoryStagingMath.floorTop(screenHeight: container.height, safeBottom: safeInsets.bottom,
                                                  dialogueHeight: dialogueHeight)
        let ground = CGRect(x: 0, y: groundTop, width: container.width, height: container.height - groundTop)
        let text = CGRect(x: margin, y: groundTop + StoryStagingMath.floorTopPadding,
                          width: container.width - 2 * margin, height: dialogueHeight)
        let controls = CGRect(x: margin, y: groundTop - controlsGap - controlsHeight,
                              width: container.width - 2 * margin, height: controlsHeight)
        return StoryLayout(container: container, backdrop: whole, stage: whole, ground: ground, text: text,
                           menu: text, controls: controls, advancePad: whole,
                           spriteSafeTop: max(safeInsets.top, 12))
    }

    /// Her frame in container coordinates, for art of this width over height.
    func spriteFrame(aspect: CGFloat) -> CGRect {
        let local = StoryStagingMath.spriteFrame(in: stage.size, safeTop: spriteSafeTop - stage.minY,
                                                 floorTop: ground.minY - stage.minY, aspect: aspect)
        return local.offsetBy(dx: stage.minX, dy: stage.minY)
    }

    // What the player's views pad by, read off the rectangles so the view holds no numbers of its own.
    var horizontalMargin: CGFloat { text.minX - ground.minX }
    var groundTopPadding: CGFloat { text.minY - ground.minY }
    var groundBottomPadding: CGFloat { ground.maxY - text.maxY }
    var controlsBottomGap: CGFloat { ground.minY - controls.maxY }
    var controlsMargin: CGFloat { controls.minX }
    var textHeight: CGFloat { text.height }
}
