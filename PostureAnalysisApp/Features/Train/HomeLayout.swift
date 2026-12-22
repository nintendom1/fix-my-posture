import SwiftUI

/// The window Home stands in: its size with the safe areas, and the safe area at the top, where the scroll content
/// starts. Measured by `TrainHomeScreen`; unknown (zero) until the first measurement.
struct HomeWindow: Equatable {
    var size: CGSize
    var safeTop: CGFloat
    /// The safe area on the left: a tent's strip when it is on that side, else 0. The window's own edge is this far
    /// left of where the scroll content starts.
    var safeLeading: CGFloat = 0

    static let unknown = HomeWindow(size: .zero, safeTop: 0)

    /// What Home reads of the window's chrome.
    init(chrome: WindowChrome) {
        self.init(size: chrome.size, safeTop: chrome.safeInsets.top, safeLeading: chrome.safeInsets.leading)
    }

    init(size: CGSize, safeTop: CGFloat, safeLeading: CGFloat = 0) {
        self.size = size
        self.safeTop = safeTop
        self.safeLeading = safeLeading
    }
}

/// The sizes and arrangement Home's story hero and Quick Start grid take, from the window's shape and the text size.
/// Pure, so tests can check the numbers.
///
/// - `.phone`: the picture is the hero's background and scrolls with it.
/// - `.short`: the same, with the hero scaled to the window's height.
/// - `.wide`: the gym and the girl, large, stand pinned on the left; every section scrolls in a column on the right,
///   clear of a gutter. The heading, Day strip and Continue Story form one compact group at its top.
/// - `.shortWide` (tent mode): the phone arrangement scaled to the window, the hero taking about 55% of its height.
/// - `.laptop`: the phone arrangement, with the hero cut to end above the fold and the sections below it starting
///   under the fold, so no button sits on it at the top scroll position.
struct HomeLayout: Equatable {
    /// The hero at its tallest, below the status bar, 270-300 pt.
    static let standardHeroHeight: CGFloat = 285
    /// How much of a short window's height the hero takes.
    static let shortHeroShare: CGFloat = 0.33
    /// How much of a tent window's height the hero takes.
    static let tentHeroShare: CGFloat = 0.55
    /// What the heading, Day strip and Continue Story take below the cutout's clearance, as a sideways column stacks
    /// them with no gap. An estimate for tests; the hero takes its own height.
    static let compactHeroBodyHeight: CGFloat = 200
    /// How much of the window's height her art reaches when she stands pinned: her head in the upper half.
    static let pinnedSpriteShare: CGFloat = 0.95

    /// Height of the hero below the status bar, 270-300 pt.
    let heroHeight: CGFloat
    /// How far the gym reaches above the hero, to run behind the status bar (the tallest is about 60 pt).
    let heroLift: CGFloat
    /// Height of the sprite inside the hero. The art ends at the waist, so its bottom edge sits on the hero's.
    let spriteHeight: CGFloat
    /// The sprite's width as a share of the hero's, so her face stays in the right half, clear of the heading.
    let spriteWidthShare: CGFloat
    /// Height of the picture when the hero stacks.
    let stackedPictureHeight: CGFloat
    /// True when the heading, picture, record and button run one under another instead of over the picture.
    let stacksHero: Bool
    /// Columns of Quick Start tiles.
    let tileColumns: Int
    /// Space to the left of every section, which the pinned picture takes. Zero except sideways.
    let columnLeading: CGFloat
    /// The picture's width when it stands beside the column; nil is the hero's width.
    let pictureWidth: CGFloat?
    /// The picture's whole height, bottom aligned with the hero's: the hero and its lift, or the window's height.
    let pictureHeight: CGFloat
    /// True when the picture stays where it is as the sections scroll.
    let pinsPicture: Bool
    /// Space added between the hero and the sections under it.
    let contentTopGap: CGFloat
    /// Space above the heading, to clear a camera cutout that sits in the content.
    let headerClearance: CGFloat
    /// How far the picture reaches left of the content's edge, to start at the window's edge under a left strip.
    var pictureBleed: CGFloat = 0
    /// True when the hero is only as tall as its heading, record and button, with no empty gap between them.
    var hugsHero = false
    /// Extra room at both sides, to clear a camera cutout against a side edge.
    var sideInset: CGFloat = 0
    /// How far her picture ends above the hero's bottom, so Continue Story covers where the art is cut.
    var spriteRaise: CGFloat = 0
    /// True when the Day strip keeps its dots beside the day, leaving her side of the hero clear.
    var compactsRecord = false

    /// The middle of Continue Story, up from the hero's bottom edge.
    static var behindContinue: CGFloat { HomeHeroActions.bottomPadding + HomeStyle.continueButtonHeight / 2 }

    /// The old signature, through `WindowChrome.legacy`.
    static func make(shape: WindowShape = .phone, isAccessibilitySize: Bool, window: HomeWindow = .unknown) -> HomeLayout {
        make(chrome: .legacy(size: window.size,
                             safeInsets: EdgeInsets(top: window.safeTop, leading: window.safeLeading, bottom: 0,
                                                    trailing: 0),
                             shape: shape),
             isAccessibilitySize: isAccessibilitySize)
    }

    /// - Parameter chrome: the window's hardware, fitted to Home's window; unknown (zero size) is the phone.
    static func make(chrome: WindowChrome, isAccessibilitySize: Bool) -> HomeLayout {
        let shape = chrome.shape
        let window = HomeWindow(chrome: chrome)
        let standard = standardHeroHeight
        func phone(hero: CGFloat = standard) -> HomeLayout {
            let scale = hero / standard
            return HomeLayout(heroHeight: hero, heroLift: 100, spriteHeight: (255 * scale).rounded(),
                              spriteWidthShare: 0.6, stackedPictureHeight: (220 * scale).rounded(),
                              stacksHero: isAccessibilitySize, tileColumns: isAccessibilitySize ? 1 : 2,
                              columnLeading: 0, pictureWidth: nil, pictureHeight: hero + 100, pinsPicture: false,
                              contentTopGap: 0, headerClearance: 0)
        }
        /// The picture pinned on the left, `share` of the width unless a gutter says otherwise, and the sections
        /// scrolling in a column on the right.
        func sideways(gutter: CGRect?, share: CGFloat) -> HomeLayout {
            let leftWidth = gutter?.minX ?? window.size.width * share
            let columnX = gutter?.maxX ?? window.size.width * share
            // The Dynamic Island sits in the content here, as the top inset is 0: the heading starts below it.
            let content = chrome.content
            let clearance = max(0, chrome.topClearance(over: content.minX...max(content.minX, content.maxX))
                - window.safeTop)
            let base = phone(hero: standard + clearance)
            let compactHero = clearance + compactHeroBodyHeight
            // The picture is the window's full height and stays at the window's top as the sections scroll.
            return HomeLayout(heroHeight: compactHero, heroLift: base.heroLift,
                              spriteHeight: (pinnedSpriteShare * window.size.height).rounded(), spriteWidthShare: 0.9,
                              stackedPictureHeight: base.stackedPictureHeight, stacksHero: isAccessibilitySize,
                              tileColumns: isAccessibilitySize ? 1 : 2, columnLeading: columnX - window.safeLeading,
                              pictureWidth: leftWidth, pictureHeight: window.size.height,
                              pinsPicture: true, contentTopGap: 0, headerClearance: clearance,
                              pictureBleed: window.safeLeading, hugsHero: true)
        }

        /// The phone arrangement on a foldable: clear of a side camera, and, where her cut would show, behind the button.
        func folded(_ layout: HomeLayout, raisesSprite: Bool = false, compactsRecord: Bool = false) -> HomeLayout {
            var layout = layout
            layout.sideInset = chrome.columnPadding(margin: HomeStyle.margin).leading
            layout.spriteRaise = raisesSprite ? behindContinue : 0
            layout.compactsRecord = compactsRecord
            return layout
        }

        guard window.size.width > 0, window.size.height > 0 else { return phone() }
        switch shape {
        case .phone:
            return phone()
        case .tall:
            return folded(phone())
        case .short:
            return folded(phone(hero: min(standard, (shortHeroShare * window.size.height).rounded())), raisesSprite: true)
        case .wide(let gutter):
            return sideways(gutter: gutter, share: StoryLayout.widePictureShare)
        case .shortWide:
            return folded(phone(hero: (tentHeroShare * window.size.height).rounded()), compactsRecord: true)
        case .laptop(let fold):
            let keepOutTop = fold.minY - StoryLayout.foldMargin
            let keepOutBottom = fold.maxY + StoryLayout.foldMargin
            let hero = max(200, min(standard * 1.4, keepOutTop - window.safeTop))
            let base = phone(hero: hero)
            let gap = max(0, keepOutBottom - (window.safeTop + hero + HomeStyle.sectionSpacing))
            return folded(HomeLayout(heroHeight: base.heroHeight, heroLift: base.heroLift,
                                     spriteHeight: base.spriteHeight, spriteWidthShare: base.spriteWidthShare,
                                     stackedPictureHeight: base.stackedPictureHeight, stacksHero: base.stacksHero,
                                     tileColumns: base.tileColumns, columnLeading: 0, pictureWidth: nil,
                                     pictureHeight: base.pictureHeight, pinsPicture: false, contentTopGap: gap,
                                     headerClearance: 0), raisesSprite: true)
        }
    }
}
