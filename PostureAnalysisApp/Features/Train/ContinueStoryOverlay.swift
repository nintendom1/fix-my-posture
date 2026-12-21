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
                TimelineView(.animation(minimumInterval: nil, paused: !AppActivity.shared.isActive)) { context in
                    let frame = StoryTransitionTimeline.frame(
                        at: max(0, AppActivity.shared.activeElapsed(since: openedAt, at: context.date)),
                        reduced: reduced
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
/// passes, the gym comes into focus, and the story player's companion and dialogue slide in. The host picks the
/// scene (or the router names one, for developers) and the player plays it.
struct ContinueStoryOverlay: View {
    let openedAt: Date
    var host: StoryHost?
    /// A scene, replay or rating asked for by name; nil plays whatever the story plan says.
    var request: StoryRequest?
    let onClose: () -> Void

    @Environment(\.motionPolicy) private var motionPolicy
    @Environment(\.windowShape) private var windowShape
    @Environment(\.windowChrome) private var windowChrome
    @ScaledMetric(relativeTo: .title3) private var scaledDialogueHeight = StoryStagingMath.dialogueBaseHeight
    @State private var isReady = false
    @State private var isLeaving = false

    var body: some View {
        let reduced = motionPolicy == .reduced
        // The outer reader keeps the real safe area, which the full-bleed art below ignores.
        GeometryReader { outer in
            // One layout for the gym here and the player in it, so they never disagree about where things stand.
            let container = CGSize(width: outer.size.width + outer.safeAreaInsets.leading + outer.safeAreaInsets.trailing,
                                   height: outer.size.height + outer.safeAreaInsets.top + outer.safeAreaInsets.bottom)
            let layout = StoryLayout.make(
                container: container, safeInsets: outer.safeAreaInsets, scaledDialogueHeight: scaledDialogueHeight,
                chrome: windowChrome.fitted(size: container, safeInsets: outer.safeAreaInsets, shape: windowShape))
            let paused = isReady || !AppActivity.shared.isActive
            TimelineView(.animation(minimumInterval: nil, paused: paused)) { context in
                let elapsed = max(0, AppActivity.shared.activeElapsed(since: openedAt, at: context.date))
                let t = isReady ? StoryTransitionTimeline.readyAt : elapsed
                let frame = StoryTransitionTimeline.frame(at: t, reduced: reduced)
                ContinueStoryFrameView(frame: frame, opensWithoutGym: opensWithoutGym, layout: layout) { entrance in
                    StoryOverlayScene(host: host, entrance: entrance, safeInsets: outer.safeAreaInsets,
                                      layout: layout, isLeaving: isLeaving, onClose: close, onNeverMind: close)
                }
                .onChange(of: frame.isReady) { _, ready in
                    if ready { isReady = true }
                }
            }
            .ignoresSafeArea()
        }
        .task {
            switch request {
            case .developer(let scene): host?.beginVisit(scene: scene)
            case .replay(let scene): host?.beginReplay(scene: scene)
            case .rating(let week): host?.beginRatingReplay(cycleNumber: week)
            case nil: host?.beginVisit()
            }
        }
        .onChange(of: host?.isVisitOver) { _, isOver in
            // Her last stage (a slide out) plays first, then she fades, then the overlay goes.
            if isOver == true { leave(after: exitSeconds(reduced: reduced), then: onClose) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }

    /// True when the scene about to show opens with the gym hidden. The rating screen draws its own.
    private var opensWithoutGym: Bool {
        host?.rating == nil && host?.model?.opensWithoutGym == true
    }

    private func close() {
        leave(after: 0) {
            host?.endVisit()
            onClose()
        }
    }

    /// How long the stages the scene queued on its way out take.
    private func exitSeconds(reduced: Bool) -> Double {
        (host?.model?.queuedStages ?? []).reduce(0) {
            $0 + StoryStagingMath.playSeconds(for: $1, reduceMotion: reduced)
        }
    }

    private func leave(after delay: Double, then finish: @escaping () -> Void) {
        guard !isLeaving else { return }
        Task { @MainActor in
            try? await ActiveSleep.sleep(seconds: delay)
            isLeaving = true
            try? await ActiveSleep.sleep(seconds: StoryStagingMath.presenceSeconds)
            finish()
        }
    }
}

/// The player (or why there is none) inside the transition. It reads the host itself, so a new scene replaces the
/// old one without the transition's frames having to redraw it.
private struct StoryOverlayScene: View {
    let host: StoryHost?
    let entrance: StoryEntrance
    let safeInsets: EdgeInsets
    let layout: StoryLayout
    let isLeaving: Bool
    let onClose: () -> Void
    /// Leaves the workout step: nothing is recorded and the visit stays open.
    let onNeverMind: () -> Void

    var body: some View {
        // A new scene or the rating screen fades over the last one, so she never cuts in or out.
        ZStack { scene }
            .animation(.easeInOut(duration: StoryStagingMath.presenceSeconds).freezingWhenInactive, value: sceneIdentity)
    }

    private var sceneIdentity: String {
        if let request = host?.rating { return "rating \(request.rating.cycleNumber)" }
        return host?.model.map { "\(ObjectIdentifier($0))" } ?? "none"
    }

    @ViewBuilder
    private var scene: some View {
        if let host, let request = host.rating {
            // Not built until the story is coming into view, so its reveal and sounds don't play unseen.
            if entrance.dialogueOpacity > 0 {
                StoryRatingView(rating: request.rating, highlights: request.rating.highlights, audio: host.audio,
                                onContinue: host.continueAfterRating)
                    .safeAreaPadding(.top, safeInsets.top)
                    .safeAreaPadding(.bottom, safeInsets.bottom)
                    // Centred left of the dock strip, clear of the camera cutout in it.
                    .safeAreaPadding(.trailing, safeInsets.trailing)
                    .opacity(isLeaving ? 0 : entrance.dialogueOpacity)
                    .animation(.easeOut(duration: StoryStagingMath.presenceSeconds).freezingWhenInactive,
                               value: isLeaving)
                    .onAppear { host.ratingAppeared() }
                    .id(request.rating.cycleNumber)
                    .transition(.blurFade)
            }
        } else if let host, let model = host.model {
            StoryPlayerView(model: model, entrance: entrance, safeInsets: safeInsets, isLeaving: isLeaving,
                            layout: layout, onClose: onClose) {
                StoryWorkoutChooser(
                    today: host.launcher?.todaySessionEntry,
                    routines: host.launcher?.routineEntries ?? [],
                    exercises: host.launcher?.exerciseEntries ?? [],
                    unused: host.unusedWorkouts,
                    problem: host.launchProblem,
                    onLaunch: host.launch,
                    onUse: host.useTodaysWorkout,
                    onNotToday: { host.chooseWorkout(.notToday) },
                    onNeverMind: onNeverMind
                )
            }
            .id(ObjectIdentifier(model))
            .transition(.blurFade)
        } else {
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: 10) {
                    Text(host?.problem ?? "Nothing to play.")
                        .font(HomeStyle.body)
                        .foregroundStyle(HomeStyle.muted)
                    TapButton(cue: .menuBack, action: onClose) { Text(HomeAccessibility.closeStory) }
                        .buttonStyle(.rePhasePrimary)
                        .accessibilityIdentifier("home.closeStory")
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .rePhasePanel()
                .padding(.horizontal, HomeStyle.margin)
                .padding(.bottom, max(safeInsets.bottom, 12) + 16)
                .opacity(entrance.dialogueOpacity)
            }
        }
    }
}

/// One frame of the transition, pure in `frame`, so tests and snapshots can draw any time. `scene` draws above the
/// gym and under the veil and sheen, and gets the entrance values it rides in on.
struct ContinueStoryFrameView<Scene: View>: View {
    let frame: StoryTransitionTimeline.Frame
    /// Fades in the player's plain ground in place of the gym.
    let opensWithoutGym: Bool
    /// Where the gym stands; nil fills the view, which is where every layout puts it today.
    let layout: StoryLayout?
    let scene: (StoryEntrance) -> Scene

    init(frame: StoryTransitionTimeline.Frame, opensWithoutGym: Bool = false, layout: StoryLayout? = nil,
         @ViewBuilder scene: @escaping (StoryEntrance) -> Scene) {
        self.frame = frame
        self.opensWithoutGym = opensWithoutGym
        self.layout = layout
        self.scene = scene
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Group {
                    if opensWithoutGym {
                        RePhaseColors.ambientGradient
                    } else {
                        // Sharp and pre-blurred photos crossfade; the blur is never animated live.
                        GymBackdrop(
                            focus: 1 - min(1, max(0, frame.gymBlur / 7)),
                            scale: frame.gymScale
                        )
                    }
                }
                .frame(width: layout?.backdrop.width, height: layout?.backdrop.height)
                // Top left, so a laptop's upright half stays above the fold; the same as centred when it fills the view.
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .opacity(frame.gymOpacity)

                scene(StoryEntrance(frame: frame))

                RePhaseColors.ambientGradient
                    .opacity(frame.veilOpacity)
                    .allowsHitTesting(false)
                RePhaseSheenView(
                    reflectionOpacity: frame.reflectionOpacity,
                    reflectionOffsetPercent: frame.reflectionTravel,
                    glassOpacity: frame.glassOpacity,
                    glassOffsetPercent: frame.glassTravel,
                    flareOpacity: frame.flareOpacity
                )
                .allowsHitTesting(false)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }
}
