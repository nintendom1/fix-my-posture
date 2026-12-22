import SwiftUI

/// The story hero: the gym fills the top of Home, edge to edge and up behind the status bar, with the heading and
/// Settings on a soft gradient, the cycle record, and a near-full-width Continue Story button. The full sprite stands on
/// the right when the companion is present; when she is away the gym is shown alone and the same text and button
/// stay balanced. Direct Training does not depend on any of it.
struct HomeCompanionHeroView<Header: View>: View {
    let story: StoryHomeState
    let header: Header
    let onContinue: () -> Void
    /// Where the hero's parts stand, made by the screen from the window's shape.
    let layout: HomeLayout

    var body: some View {
        Group {
            if layout.stacksHero {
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
                    .padding(.top, 4 + layout.headerClearance)
                Spacer(minLength: 0)
                HomeHeroActions(story: story, onContinue: onContinue, stacked: false,
                                compactsRecord: layout.compactsRecord)
            }
            .padding(.horizontal, layout.sideInset)
            // Sideways, the picture stands on the left and these take the column on the right.
            .padding(.leading, layout.columnLeading)
        }
        .frame(maxWidth: .infinity)
        // Sideways the hero is only as tall as its content, so nothing sits between the heading and the Day strip.
        .frame(height: layout.hugsHero ? nil : layout.heroHeight, alignment: .top)
        .background(alignment: .bottom) {
            // The gym runs up behind the status bar and the heading. The picture is taller than the hero by `lift`
            // and bottom aligned, so it overflows upward; the scroll view's own bounds (the screen top) trim it, and
            // nothing needs to know how tall the status bar is. It takes no touches.
            HomeHeroPicture(story: story, layout: layout)
                .frame(width: layout.pictureWidth, height: layout.pictureHeight)
                .frame(maxWidth: .infinity, alignment: .leading)
                .clipShape(Self.edge)
                .offset(x: -layout.pictureBleed)
                .pinned(layout.pinsPicture)
            .allowsHitTesting(false)
            .openingLayer(1)
        }
    }

    private var stacked: some View {
        VStack(alignment: .leading, spacing: HomeStyle.tightSpacing) {
            header
                .padding(.horizontal, HomeStyle.margin)
                .padding(.horizontal, layout.sideInset)
                .padding(.leading, layout.columnLeading)
            HomeHeroPicture(story: story, layout: layout)
                .frame(width: layout.pictureWidth, height: layout.stackedPictureHeight)
                .frame(maxWidth: .infinity, alignment: .leading)
                .clipShape(Self.edge)
            .allowsHitTesting(false)
            .openingLayer(1)
            HomeHeroActions(story: story, onContinue: onContinue, stacked: true)
                .padding(.horizontal, layout.sideInset)
                .padding(.leading, layout.columnLeading)
        }
    }

    // MARK: pieces

    private static var edge: UnevenRoundedRectangle {
        UnevenRoundedRectangle(bottomLeadingRadius: 24, bottomTrailingRadius: 24, style: .continuous)
    }
}

extension View {
    /// Keeps the view at the top of the window as the scroll view moves under it; with `false` it scrolls as usual.
    fileprivate func pinned(_ isPinned: Bool) -> some View {
        visualEffect { content, proxy in
            content.offset(y: isPinned ? -proxy.frame(in: .global).minY : 0)
        }
    }
}

/// The gym, and the sprite on the right when she is present, under the scrims that carry the text. Pure picture: it
/// takes no touches.
struct HomeHeroPicture: View {
    let story: StoryHomeState
    let layout: HomeLayout

    @Environment(\.effectiveReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .bottom) {
                picture(width: proxy.size.width)
                scrims
            }
        }
    }

    private func picture(width: CGFloat) -> some View {
        ZStack(alignment: .bottomTrailing) {
            GymBackdrop(focus: 1, overlayOpacity: 0.2)
            if story.isCompanionPresent {
                // Her face sits in the right half, clear of the heading on the left.
                CompanionSpriteView(art: .full, expression: "smile")
                    .frame(width: width * layout.spriteWidthShare, height: layout.spriteHeight)
                    .designAnchor("train.hero.sprite", role: .art)
                    // Stacked, the button is under the picture, not over it.
                    .padding(.bottom, layout.stacksHero ? 0 : layout.spriteRaise)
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
}

/// The cycle record and the Continue Story button.
struct HomeHeroActions: View {
    let story: StoryHomeState
    let onContinue: () -> Void
    /// Stacked, they sit in flow; over the picture the button has room above and below it.
    let stacked: Bool
    var compactsRecord = false

    /// The room under the button when it lies over the picture.
    static let bottomPadding: CGFloat = 14

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if stacked {
            VStack(alignment: .leading, spacing: HomeStyle.tightSpacing) {
                record
                continueButton.padding(.horizontal, HomeStyle.margin).openingLayer(1)
            }
        } else {
            VStack(alignment: .leading, spacing: 0) {
                record
                continueButton
                    .padding(.horizontal, HomeStyle.margin)
                    .padding(.top, 10)
                    .padding(.bottom, Self.bottomPadding)
                    .openingLayer(1)
            }
        }
    }

    private var record: some View {
        HomeCycleRecordView(story: story, isCompact: compactsRecord)
            .padding(.horizontal, HomeStyle.margin)
            .openingLayer(3)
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
        .designAnchor("train.hero.continue", role: .control)
    }
}
