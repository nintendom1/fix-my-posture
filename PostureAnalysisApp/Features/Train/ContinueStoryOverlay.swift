import SwiftUI

// See the note in OpeningOverlay.swift: no code may read the music position to drive an animation, or the reverse
// (owner decision 2026-12-14, THIRD_PARTY_NOTICES.md). This transition runs from the tap time alone.

extension View {
    /// Dissolves, blurs and nudges Home while the Continue Story overlay opens. Home is untouched otherwise.
    func storyDissolve() -> some View {
        modifier(StoryDissolveModifier())
    }
}

private struct StoryDissolveModifier: ViewModifier {
    @Environment(\.appRouter) private var router
    @Environment(\.motionPolicy) private var motionPolicy
    @State private var hasDissolved = false

    @ViewBuilder
    func body(content: Content) -> some View {
        let openedAt = router?.storyOpenedAt
        let reduced = motionPolicy == .reduced
        // Wrapped only while the story is opening. Idle, and once Home has fully dissolved, the content is returned
        // bare, so Home carries no transform, blur or opacity modifier that could disturb hit testing.
        Group {
            if let openedAt, !hasDissolved {
                TimelineView(.animation) { context in
                    let frame = StoryTransitionTimeline.frame(
                        at: max(0, context.date.timeIntervalSince(openedAt)), reduced: reduced
                    )
                    content
                        .opacity(frame.homeOpacity)
                        .blur(radius: frame.homeOpacity > 0.001 ? frame.homeBlur : 0)
                        .offset(x: frame.homeXOffset)
                        .onChange(of: frame.homeOpacity) { _, value in
                            if value <= 0 { hasDissolved = true }
                        }
                }
            } else if openedAt != nil {
                // Dissolved: Home is hidden under the story.
                content.opacity(0)
            } else {
                content
            }
        }
        .onChange(of: openedAt) { _, value in
            if value == nil { hasDissolved = false }
        }
    }
}

/// The Continue Story overlay: a router-driven layer above the tab view. Home dissolves and blurs underneath, a veil
/// passes, the gym comes into focus, and the companion and dialogue slide in. The scene is a placeholder stand-in for
/// the real player (package 13): the sprite over the gym with one bracketed line and a Close button.
struct ContinueStoryOverlay: View {
    let openedAt: Date
    let onClose: () -> Void

    @Environment(\.motionPolicy) private var motionPolicy
    @State private var isReady = false

    var body: some View {
        let reduced = motionPolicy == .reduced
        TimelineView(.animation(minimumInterval: nil, paused: isReady)) { context in
            let t = isReady ? StoryTransitionTimeline.readyAt : max(0, context.date.timeIntervalSince(openedAt))
            let frame = StoryTransitionTimeline.frame(at: t, reduced: reduced)
            ContinueStoryFrameView(frame: frame, onClose: onClose)
                .onChange(of: frame.isReady) { _, ready in
                    if ready { isReady = true }
                }
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }
}

/// One frame of the transition, pure in `frame`, so tests and snapshots can draw any time.
struct ContinueStoryFrameView: View {
    static let placeholderLine = "[A moment of recognition.]"

    let frame: StoryTransitionTimeline.Frame
    var onClose: () -> Void = {}

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                // Sharp and pre-blurred photos crossfade; the blur is never animated live.
                GymBackdrop(
                    focus: 1 - min(1, max(0, frame.gymBlur / 7)),
                    scale: frame.gymScale
                )
                .opacity(frame.gymOpacity)

                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    // Bottom edge on the screen bottom: the art stops at the waist.
                    CompanionSpriteView(
                        art: .full,
                        expression: "smile",
                        offset: CGSize(width: frame.companionXOffset, height: 0)
                    )
                    .frame(height: proxy.size.height * 0.66)
                    .designAnchor("story.sprite")
                    .opacity(frame.companionOpacity)
                }

                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    dialogue
                        .padding(.horizontal, HomeStyle.margin)
                        .padding(.bottom, 28)
                        .opacity(frame.dialogueOpacity)
                        .offset(y: frame.dialogueYOffset)
                }

                RePhaseColors.ambientGradient
                    .opacity(frame.veilOpacity)
                RePhaseSheenView(
                    reflectionOpacity: frame.reflectionOpacity,
                    reflectionOffsetPercent: frame.reflectionTravel,
                    glassOpacity: frame.glassOpacity,
                    glassOffsetPercent: frame.glassTravel,
                    flareOpacity: frame.flareOpacity
                )
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }

    private var dialogue: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Companion")
                .font(HomeStyle.sans(.caption, weight: .bold))
                .tracking(1)
                .foregroundStyle(HomeStyle.muted)
            Text(Self.placeholderLine)
                .font(HomeStyle.serif(.title3))
                .foregroundStyle(HomeStyle.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text("Temporary dialogue · author to replace")
                .font(HomeStyle.sans(.caption))
                .foregroundStyle(HomeStyle.muted)
            Button(action: onClose) {
                Text(HomeAccessibility.closeStory)
            }
            .buttonStyle(.rePhasePrimary)
            .accessibilityIdentifier("home.closeStory")
            .accessibilityLabel(HomeAccessibility.closeStory)
            .allowsHitTesting(frame.dialogueOpacity > 0.6)
            .designAnchor("story.close")
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .rePhasePanel()
        .designAnchor("story.dialogue")
    }
}
