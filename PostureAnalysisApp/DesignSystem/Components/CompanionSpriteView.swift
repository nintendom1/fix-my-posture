import SwiftUI

/// The companion drawn from a bundled base sprite plus one face overlay. The sprite is cropped at
/// the waist, so the view pins its bottom edge: place it at the bottom of the screen and the crop
/// never shows, whatever `scale` is (scaling anchors at the bottom edge).
struct CompanionSpriteView: View {
    let art: RePhaseArt.SpriteArt
    let expression: String
    var scale: CGFloat = 1
    var offset: CGSize = .zero
    var blur: CGFloat = 0
    var bundle: Bundle?

    var body: some View {
        let base = RePhaseArt.image(at: RePhaseArt.spriteBaseURL(art, bundle: bundle))
        let face = RePhaseArt.image(at: RePhaseArt.spriteFaceURL(art, expression: expression, bundle: bundle))
        ZStack(alignment: .bottom) {
            if let base {
                Image(uiImage: base)
                    .resizable()
                    .scaledToFit()
                    .overlay {
                        if let face {
                            Image(uiImage: face)
                                .resizable()
                                .scaledToFit()
                        }
                    }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .scaleEffect(scale, anchor: .bottom)
        .offset(Self.clampedOffset(offset))
        .blur(radius: blur)
        .accessibilityHidden(true)
    }

    /// The sprite is cropped at the waist, so its bottom edge must never rise above the container
    /// bottom. Scaling anchors at the bottom edge; the vertical offset may only move it down.
    static func clampedOffset(_ offset: CGSize) -> CGSize {
        CGSize(width: offset.width, height: max(0, offset.height))
    }

    /// Where the bottom edge lands relative to the container bottom (never negative).
    static func bottomEdgeShift(scale: CGFloat, offsetY: CGFloat) -> CGFloat {
        // Scale anchors at the bottom edge, so it leaves that edge in place.
        clampedOffset(CGSize(width: 0, height: offsetY)).height
    }
}
