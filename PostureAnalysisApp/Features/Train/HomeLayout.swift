import SwiftUI

/// The sizes and arrangement Home's story hero and Quick Start grid take, from the window's shape and the text size.
/// Pure, so tests can check the numbers. Only `.phone` has its own arrangement for now; every shape resolves to it.
struct HomeLayout: Equatable {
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

    static func make(shape: WindowShape = .phone, isAccessibilitySize: Bool) -> HomeLayout {
        HomeLayout(heroHeight: 285, heroLift: 100, spriteHeight: 255, spriteWidthShare: 0.6,
                   stackedPictureHeight: 220, stacksHero: isAccessibilitySize,
                   tileColumns: isAccessibilitySize ? 1 : 2)
    }
}
