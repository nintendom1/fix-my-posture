import SwiftUI

/// The gym photo behind the story scene. `focus` 0 shows the pre-blurred JPEG and 1 the sharp one;
/// the two crossfade, so no live blur ever runs. A porcelain wash sits on top for legibility.
/// When the art is missing it falls back to the ambient gradient.
struct GymBackdrop: View {
    var focus: Double = 1
    var scale: CGFloat = 1
    var framing: CGSize = .zero
    var overlayOpacity: Double = 0.22
    var bundle: Bundle?

    var body: some View {
        let sharp = RePhaseArt.image(at: RePhaseArt.backdropURL(.gym, bundle: bundle))
        let blurred = RePhaseArt.image(at: RePhaseArt.backdropURL(.gymBlur, bundle: bundle))
        let clamped = min(1, max(0, focus))
        ZStack {
            if sharp == nil && blurred == nil {
                RePhaseColors.ambientGradient
            } else {
                if let blurred {
                    photo(blurred).opacity(sharp == nil ? 1 : 1 - clamped)
                }
                if let sharp {
                    photo(sharp).opacity(blurred == nil ? 1 : clamped)
                }
                RePhaseColors.porcelain.opacity(overlayOpacity)
            }
        }
        .clipped()
        .accessibilityHidden(true)
    }

    private func photo(_ image: UIImage) -> some View {
        Color.clear
            .overlay {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .scaleEffect(scale)
                    .offset(framing)
            }
            .clipped()
    }
}
