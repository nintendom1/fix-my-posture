import SwiftUI

/// The story hero: the gym fills the top of Home, edge to edge and up behind the status bar, with the heading and
/// Settings on a soft gradient, the cycle record, and a near-full-width Continue Story button. The full sprite stands on
/// the right when the companion is present; when she is away the gym is shown alone and the same text and button
/// stay balanced. Direct Training does not depend on any of it.
struct HomeCompanionHeroView<Header: View>: View {
    /// Height of the hero below the status bar, 270-300 pt.
    static var height: CGFloat { 285 }
    /// How far the gym reaches above the hero, to run behind the status bar (the tallest is about 60 pt).
    static var lift: CGFloat { 100 }
    /// Height of the sprite inside it. The art ends at the waist, so its bottom edge sits on the hero's bottom edge.
    static var spriteHeight: CGFloat { 255 }
    /// Height of the picture when the hero stacks at accessibility text sizes.
    static var stackedPictureHeight: CGFloat { 220 }

    let story: StoryHomeState
    let header: Header
    let onContinue: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.effectiveReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                stacked
            } else {
                overlaid
            }
        }
    }

    // MARK: layouts

    private var overlaid: some View {
        ZStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 0) {
                header
                    .padding(.horizontal, HomeStyle.margin)
                    .padding(.top, 4)
                Spacer(minLength: 0)
                HomeCycleRecordView(story: story)
                    .padding(.horizontal, HomeStyle.margin)
                    .openingLayer(3)
                continueButton
                    .padding(.horizontal, HomeStyle.margin)
                    .padding(.top, 10)
                    .padding(.bottom, 14)
                    .openingLayer(1)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: Self.height, alignment: .top)
        .background(alignment: .bottom) {
            // The gym runs up behind the status bar and the heading. The picture is taller than the hero by `lift`
            // and bottom aligned, so it overflows upward; the scroll view's own bounds (the screen top) trim it, and
            // nothing needs to know how tall the status bar is. It takes no touches.
            GeometryReader { proxy in
                ZStack(alignment: .bottom) {
                    picture(width: proxy.size.width)
                    scrims
                }
            }
            .frame(height: Self.height + Self.lift)
            .clipShape(Self.edge)
            .allowsHitTesting(false)
            .openingLayer(1)
        }
    }

    private var stacked: some View {
        VStack(alignment: .leading, spacing: HomeStyle.tightSpacing) {
            header
                .padding(.horizontal, HomeStyle.margin)
            GeometryReader { proxy in
                picture(width: proxy.size.width)
                    .overlay { scrims }
            }
            .frame(height: Self.stackedPictureHeight)
            .clipShape(Self.edge)
            .allowsHitTesting(false)
            .openingLayer(1)
            HomeCycleRecordView(story: story)
                .padding(.horizontal, HomeStyle.margin)
                .openingLayer(3)
            continueButton
                .padding(.horizontal, HomeStyle.margin)
                .openingLayer(1)
        }
    }

    // MARK: pieces

    private static var edge: UnevenRoundedRectangle {
        UnevenRoundedRectangle(bottomLeadingRadius: 24, bottomTrailingRadius: 24, style: .continuous)
    }

    /// The gym, and the sprite on the right when she is present. Pure picture: it takes no touches.
    private func picture(width: CGFloat) -> some View {
        ZStack(alignment: .bottomTrailing) {
            GymBackdrop(focus: 1, overlayOpacity: 0.2)
            if story.isCompanionPresent {
                // Her face sits in the right half, clear of the heading on the left.
                CompanionSpriteView(art: .full, expression: "smile")
                    .frame(width: width * 0.6, height: Self.spriteHeight)
                    .designAnchor("train.hero.sprite")
                    // She never pops: a fade with a small slide, or only the fade with Reduce Motion.
                    .transition(reduceMotion
                        ? .blurFade
                        : .blurFade.combined(with: .offset(y: StoryStagingMath.presenceSlide)))
            }
        }
        .animation(.easeOut(duration: StoryStagingMath.presenceSeconds).freezingWhenInactive,
                   value: story.isCompanionPresent)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Soft gradients that carry the text. Present: a diagonal wash from the heading's corner, away from her face.
    /// Away: an even wash top and bottom, so nothing leans toward an empty side.
    @ViewBuilder
    private var scrims: some View {
        let porcelain = RePhaseColors.porcelain
        if story.isCompanionPresent {
            LinearGradient(
                stops: [
                    .init(color: porcelain.opacity(0.96), location: 0),
                    .init(color: porcelain.opacity(0.8), location: 0.3),
                    .init(color: porcelain.opacity(0.35), location: 0.5),
                    .init(color: .clear, location: 0.7)
                ],
                startPoint: .topLeading,
                endPoint: UnitPoint(x: 0.9, y: 0.75)
            )
        } else {
            LinearGradient(
                stops: [
                    .init(color: porcelain.opacity(0.95), location: 0),
                    .init(color: porcelain.opacity(0.75), location: 0.3),
                    .init(color: porcelain.opacity(0.25), location: 0.5),
                    .init(color: .clear, location: 0.65)
                ],
                startPoint: .top,
                endPoint: UnitPoint(x: 0.5, y: 0.7)
            )
        }
        LinearGradient(
            colors: [.clear, porcelain.opacity(0.6), porcelain.opacity(0.88)],
            startPoint: UnitPoint(x: 0.5, y: 0.45),
            endPoint: .bottom
        )
    }

    private var continueButton: some View {
        // No cue of its own: the shell plays .storyContinue when the story opens.
        TapButton(cue: nil, action: onContinue) {
            HStack(spacing: 8) {
                Text(HomeAccessibility.continueStory)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                    .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 1 : 0.8)
                    .multilineTextAlignment(.center)
                if story.isTodayDone {
                    Image(systemName: "checkmark")
                        .designAnchor("train.hero.continue.done")
                }
            }
            .frame(minHeight: HomeStyle.continueButtonHeight)
        }
        .buttonStyle(.rePhasePrimary)
        .accessibilityIdentifier("home.continueStory")
        .accessibilityLabel(HomeAccessibility.continueStory(isTodayDone: story.isTodayDone))
        .designAnchor("train.hero.continue")
    }
}
