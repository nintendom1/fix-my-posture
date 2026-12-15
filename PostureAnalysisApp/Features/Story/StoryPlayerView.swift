import Narrative
import SwiftUI
import UIKit

/// How the story player enters while the Continue Story transition is still running: the sprite and the dialogue
/// ride the transition's values, and the scene's own backdrop appears once the transition is ready.
struct StoryEntrance: Equatable {
    var isReady = true
    var backdropOpacity = 1.0
    var companionOpacity = 1.0
    var companionXOffset = 0.0
    var dialogueOpacity = 1.0
    var dialogueYOffset = 0.0

    static let settled = StoryEntrance()

    init() {}

    init(frame: StoryTransitionTimeline.Frame) {
        isReady = frame.isReady
        backdropOpacity = frame.isReady ? 1 : 0
        companionOpacity = frame.companionOpacity
        companionXOffset = frame.companionXOffset
        dialogueOpacity = frame.dialogueOpacity
        dialogueYOffset = frame.dialogueYOffset
    }
}

/// The pure staging rules the player view draws from, so tests can check them without rendering.
enum StoryStagingMath {
    /// Where the face sits in the sprite, for zooming in on it (fractions of the sprite's frame).
    static let faceAnchor = UnitPoint(x: 0.5, y: 0.3)
    /// The zoom a `zoomToFace` stage reaches when its sprite scale is too small to read as a zoom.
    static let zoomToFaceMinimumScale: CGFloat = 1.6
    /// The sprite's height as a share of the screen.
    static let spriteHeightShare: CGFloat = 0.66
    /// How far across the stage `x = ±1` moves her, as a share of the screen width.
    static let horizontalTravelShare: CGFloat = 0.35

    /// How sharply the gym photo is drawn: the stage's focus, reduced by its blur (0...20, so 12 or more is fully
    /// blurred). Crossfading two photos does this without blurring live.
    static func effectiveFocus(_ backdrop: NarrativeBackdrop) -> Double {
        min(max(backdrop.focus, 0), 1) * (1 - min(max(backdrop.blur / 12, 0), 1))
    }

    /// The sprite's zoom about her face. Under Reduce Motion the scale is as authored, with no forced zoom.
    static func zoom(_ sprite: NarrativeSprite, effect: NarrativeStageEffect, reduceMotion: Bool) -> CGFloat {
        let scale = CGFloat(sprite.scale)
        if effect == .zoomToFace, !reduceMotion { return max(scale, zoomToFaceMinimumScale) }
        return max(scale, 1)
    }

    /// The offset that places her: `x` across the stage, `y` lowering her toward out of view (the art ends at
    /// the waist, so she is never raised).
    static func offset(_ sprite: NarrativeSprite, in size: CGSize) -> CGSize {
        let height = size.height * spriteHeightShare
        return CGSize(
            width: CGFloat(min(max(sprite.x, -1), 1)) * size.width * horizontalTravelShare,
            height: CGFloat(min(max(sprite.y, 0), 1)) * (height + 24)
        )
    }

    /// The shortest a queued stage stays: long enough to be drawn before the next one starts from it.
    static let minimumStageSeconds = 0.05

    /// How long a stage takes before the next queued one may start: as long as its animation.
    static func playSeconds(for staging: StoryStaging, reduceMotion: Bool) -> Double {
        let seconds: Double
        if reduceMotion {
            seconds = TimelineMath.reducedFadeDuration
        } else {
            switch staging.effect {
            case .dissolve: seconds = max(staging.duration, 0.6)
            case .zoomToFace: seconds = max(staging.duration, 0.8)
            case .none, .flare, .jolt: seconds = staging.duration
            }
        }
        return max(seconds, minimumStageSeconds)
    }

    /// Takes the model's queued stages in order, applying each and waiting it out.
    @MainActor
    static func playStages(of model: StoryPlayerModel, reduceMotion: Bool,
                           sleep: (Double) async throws -> Void, apply: (StoryStaging) -> Void) async {
        while !Task.isCancelled, let step = model.takeNextStage() {
            apply(step)
            do { try await sleep(playSeconds(for: step, reduceMotion: reduceMotion)) } catch { return }
        }
    }

    /// The animation a stage plays: its own duration, longer for a dissolve or a zoom, a quick fade with Reduce Motion.
    static func animation(for staging: StoryStaging, reduceMotion: Bool, isReady: Bool) -> Animation? {
        guard isReady else { return nil }
        if reduceMotion { return .easeOut(duration: TimelineMath.reducedFadeDuration) }
        switch staging.effect {
        case .dissolve: return .easeInOut(duration: max(staging.duration, 0.6))
        case .zoomToFace: return .easeInOut(duration: max(staging.duration, 0.8))
        case .none, .flare, .jolt:
            return staging.duration > 0 ? .easeOut(duration: staging.duration) : nil
        }
    }
}

private struct TextHeightKey: SwiftUI.PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// What VoiceOver says for the player's controls. A line is read as its `StoryLine.spokenText`.
enum StoryAccessibility {
    static let close = HomeAccessibility.closeStory
    static let history = "History"
    static let skip = "Skip"
    static let continueHint = "Double tap to continue"

    static func auto(isOn: Bool) -> String { isOn ? "Auto-advance on" : "Auto-advance off" }
    static func speed(_ speed: StoryTextSpeed) -> String { "Text speed: \(speed.title)" }
}

/// How lines reach VoiceOver. Tests replace it to record what is said.
struct StoryVoiceOver {
    var isRunning: () -> Bool = { UIAccessibility.isVoiceOverRunning }
    var announce: (String) -> Void = { AccessibilityNotification.Announcement($0).post() }
}

/// Plays a scene: the gym and the companion staged from the scene's stage nodes, a dialogue panel, and the controls.
/// All the story logic lives in `StoryPlayerModel`; this view draws it and feeds it time.
struct StoryPlayerView<WorkoutStep: View>: View {
    let model: StoryPlayerModel
    let entrance: StoryEntrance
    let safeInsets: EdgeInsets
    let onClose: () -> Void
    let workoutStep: () -> WorkoutStep
    var voiceOver = StoryVoiceOver()

    init(model: StoryPlayerModel, entrance: StoryEntrance = .settled, safeInsets: EdgeInsets = EdgeInsets(),
         onClose: @escaping () -> Void, @ViewBuilder workoutStep: @escaping () -> WorkoutStep) {
        self.model = model
        self.entrance = entrance
        self.safeInsets = safeInsets
        self.onClose = onClose
        self.workoutStep = workoutStep
    }

    @Environment(\.effectiveReduceMotion) private var reduceMotion
    @AppStorage("story.textSpeed") private var storedSpeed = StoryTextSpeed.normal.rawValue
    @AppStorage("story.autoAdvance") private var storedAuto = false
    @State private var shown = StoryStaging.initial
    @State private var flare = 0.0
    @State private var joltTrigger = 0
    @State private var showsHistory = false
    @State private var textHeight: CGFloat = 0
    @State private var announced: LineKey?

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                stage(in: proxy.size)
                    .contentShape(Rectangle())
                    .onTapGesture { model.tap() }
                    .accessibilityHidden(true)
                content(in: proxy.size)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .onAppear {
            // The opening stage shows at once; any queued after it play once the entrance is ready.
            shown = model.takeNextStage() ?? model.staging
            model.textSpeed = StoryTextSpeed(rawValue: storedSpeed) ?? .normal
            model.isAutoOn = storedAuto
            model.revealsInstantly = revealsInstantly
        }
        // A Skip, or a new scene resumed in place: nothing is queued, so go straight to where the model is.
        .onChange(of: JumpKey(model: ObjectIdentifier(model), jumps: model.stageJumps)) { _, _ in
            if model.queuedStages.isEmpty { shown = model.staging }
        }
        .task(id: StageKey(model: ObjectIdentifier(model), hasQueued: !model.queuedStages.isEmpty,
                           isReady: entrance.isReady)) { await playStages() }
        .task(id: AnnounceKey(line: lineKey, isReady: entrance.isReady)) { announceLine() }
        .onChange(of: model.textSpeed) { _, speed in storedSpeed = speed.rawValue }
        .onChange(of: model.isAutoOn) { _, isOn in storedAuto = isOn }
        .onChange(of: reduceMotion) { _, _ in model.revealsInstantly = revealsInstantly }
        .task(id: RevealKey(line: model.line?.id, isReady: entrance.isReady)) { await typeOut() }
        .task(id: AutoKey(line: model.line?.id, isFullyRevealed: model.isFullyRevealed, isAuto: model.isAutoOn,
                          isReady: entrance.isReady, isPaused: showsHistory)) { await autoAdvance() }
        .task(id: model.phase) { await waitIfNeeded() }
        .sheet(isPresented: $showsHistory) {
            StoryHistoryView(lines: model.history) { showsHistory = false }
        }
        .preferredColorScheme(.light)
    }

    private var revealsInstantly: Bool { reduceMotion || UIAccessibility.isVoiceOverRunning }

    // MARK: Layers

    private func stage(in size: CGSize) -> some View {
        let focus = StoryStagingMath.effectiveFocus(shown.backdrop)
        let zoom = StoryStagingMath.zoom(shown.sprite, effect: shown.effect, reduceMotion: reduceMotion)
        return ZStack {
            // The veil is the stage before the gym appears.
            RePhaseColors.ambientGradient
            GymBackdrop(focus: focus, scale: CGFloat(shown.backdrop.scale))
                .opacity(shown.backdrop.visible ? 1 : 0)
            sprite(in: size, zoom: zoom)
            RePhaseSheenView(flareOpacity: flare)
                .allowsHitTesting(false)
        }
        .opacity(entrance.backdropOpacity)
        .keyframeAnimator(initialValue: 0.0, trigger: joltTrigger) { content, value in
            content.offset(x: value)
        } keyframes: { _ in
            KeyframeTrack {
                LinearKeyframe(9, duration: 0.04)
                LinearKeyframe(-9, duration: 0.07)
                LinearKeyframe(7, duration: 0.07)
                LinearKeyframe(-5, duration: 0.06)
                LinearKeyframe(0, duration: 0.05)
            }
        }
    }

    private func sprite(in size: CGSize, zoom: CGFloat) -> some View {
        let height = size.height * StoryStagingMath.spriteHeightShare
        let place = StoryStagingMath.offset(shown.sprite, in: size)
        return VStack(spacing: 0) {
            Spacer(minLength: 0)
            // Bottom edge on the screen bottom: the art stops at the waist. Below 1 the sprite shrinks toward it.
            CompanionSpriteView(
                art: shown.sprite.art == .chibi ? .chibi : .full,
                expression: model.faceExpression,
                scale: CGFloat(min(shown.sprite.scale, 1)),
                offset: CGSize(width: place.width + entrance.companionXOffset, height: place.height),
                blur: CGFloat(shown.sprite.blur)
            )
            .frame(height: height)
            .scaleEffect(zoom, anchor: StoryStagingMath.faceAnchor)
            .designAnchor("story.sprite")
            .opacity(shown.sprite.visible ? entrance.companionOpacity : 0)
        }
    }

    @ViewBuilder
    private func content(in size: CGSize) -> some View {
        VStack(spacing: 0) {
            controls
                .padding(.top, max(safeInsets.top, 12) + 4)
                .padding(.horizontal, HomeStyle.margin)
            Spacer(minLength: 0)
            Group {
                switch model.phase {
                case .awaitingWorkout:
                    workoutStep()
                case .failed(let message):
                    problemPanel(message)
                default:
                    if let line = model.line { dialogue(line, maxHeight: size.height * 0.46) }
                }
            }
            .padding(.horizontal, HomeStyle.margin)
            .padding(.bottom, max(safeInsets.bottom, 12) + 16)
            .opacity(entrance.dialogueOpacity)
            .offset(y: entrance.dialogueYOffset)
        }
    }

    private var controls: some View {
        HStack(spacing: 10) {
            controlButton("xmark", label: StoryAccessibility.close, id: "story.close", action: onClose)
            Spacer(minLength: 0)
            controlButton(
                model.isAutoOn ? "forward.circle.fill" : "forward.circle",
                label: StoryAccessibility.auto(isOn: model.isAutoOn),
                id: "story.auto"
            ) { model.isAutoOn.toggle() }
            controlButton(
                "gauge.with.dots.needle.50percent",
                label: StoryAccessibility.speed(model.textSpeed),
                id: "story.speed"
            ) { model.textSpeed = model.textSpeed.next }
            controlButton("text.bubble", label: StoryAccessibility.history, id: "story.history") { showsHistory = true }
            controlButton("forward.end", label: StoryAccessibility.skip, id: "story.skip") { model.skip() }
                .disabled(!model.canSkip)
        }
        .opacity(entrance.dialogueOpacity)
    }

    private func controlButton(_ symbol: String, label: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(HomeStyle.ink)
                .frame(width: HomeStyle.minimumTouchTarget, height: HomeStyle.minimumTouchTarget)
                .background(Circle().fill(Color.white.opacity(0.62)))
                .overlay(Circle().stroke(Color.white.opacity(0.9), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
        .accessibilityLabel(label)
        .designAnchor(id)
    }

    private func dialogue(_ line: StoryLine, maxHeight: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if let label = line.label {
                Text(label)
                    .font(HomeStyle.caption)
                    .tracking(1)
                    .foregroundStyle(HomeStyle.muted)
                    .accessibilityHidden(true)
            }
            // The panel is as tall as its text, up to `maxHeight`, and scrolls only past that.
            ScrollView {
                lineText(line)
                    .background(GeometryReader { proxy in
                        Color.clear.preference(key: TextHeightKey.self, value: proxy.size.height)
                    })
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: min(textHeight, maxHeight))
            .onPreferenceChange(TextHeightKey.self) { textHeight = $0 }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(DialoguePanelStyle(isNarration: line.isNarration))
        .contentShape(Rectangle())
        .onTapGesture { model.tap() }
        .designAnchor("story.dialogue")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(line.spokenText)
        .accessibilityHint(StoryAccessibility.continueHint)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("story.dialogue")
    }

    /// The whole line is laid out invisibly first, so the panel keeps its size while the text types out.
    private func lineText(_ line: StoryLine) -> some View {
        ZStack(alignment: .topLeading) {
            Text(line.text).hidden()
            Text(model.visibleText)
        }
        .font(line.isNarration ? HomeStyle.serif(.body).italic() : HomeStyle.serif(.title3))
        .foregroundStyle(line.isNarration ? HomeStyle.muted : HomeStyle.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func problemPanel(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("This scene can't play")
                .font(HomeStyle.sectionHeading)
                .foregroundStyle(HomeStyle.ink)
            Text(message)
                .font(HomeStyle.body)
                .foregroundStyle(HomeStyle.muted)
            Button(action: onClose) { Text(HomeAccessibility.closeStory) }
                .buttonStyle(.rePhasePrimary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .rePhasePanel()
    }

    // MARK: Time

    private struct RevealKey: Hashable { var line: Int?; var isReady: Bool }
    private struct JumpKey: Hashable { var model: ObjectIdentifier; var jumps: Int }
    private struct StageKey: Hashable { var model: ObjectIdentifier; var hasQueued: Bool; var isReady: Bool }
    /// Line ids restart with each scene's model, so a line is only itself together with its model.
    private struct LineKey: Hashable { var model: ObjectIdentifier; var line: Int }
    private struct AnnounceKey: Hashable { var line: LineKey?; var isReady: Bool }
    private struct AutoKey: Hashable {
        var line: Int?; var isFullyRevealed: Bool; var isAuto: Bool; var isReady: Bool; var isPaused: Bool
    }

    private func typeOut() async {
        guard entrance.isReady, model.line != nil, !model.isFullyRevealed else { return }
        guard !revealsInstantly, let speed = model.textSpeed.charactersPerSecond else {
            model.revealAll()
            return
        }
        while !model.isFullyRevealed {
            try? await Task.sleep(nanoseconds: UInt64(1_000_000_000 / speed))
            if Task.isCancelled { return }
            model.reveal(upTo: model.revealedCount + 1)
        }
    }

    private func autoAdvance() async {
        guard entrance.isReady, !showsHistory, let delay = model.autoAdvanceDelay, let id = model.line?.id else { return }
        try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
        if Task.isCancelled { return }
        model.autoAdvance(lineID: id)
    }

    private func waitIfNeeded() async {
        guard case .waiting(let seconds) = model.phase else { return }
        try? await Task.sleep(nanoseconds: UInt64(max(0, seconds) * 1_000_000_000))
        if Task.isCancelled { return }
        model.waitFinished()
    }

    private var lineKey: LineKey? {
        model.line.map { LineKey(model: ObjectIdentifier(model), line: $0.id) }
    }

    /// Says each line once, as soon as the entrance is ready, including the one already there when the view appears.
    private func announceLine() {
        guard entrance.isReady, voiceOver.isRunning(), let line = model.line, let key = lineKey, key != announced
        else { return }
        announced = key
        voiceOver.announce(line.spokenText)
    }

    private func playStages() async {
        guard entrance.isReady else { return }
        await StoryStagingMath.playStages(of: model, reduceMotion: reduceMotion, sleep: {
            try await Task.sleep(nanoseconds: UInt64($0 * 1_000_000_000))
        }, apply: applyStaging)
    }

    /// Moves the drawn staging to the stage node's, over its duration, and plays its effect.
    private func applyStaging(_ staging: StoryStaging) {
        let animation = StoryStagingMath.animation(for: staging, reduceMotion: reduceMotion, isReady: entrance.isReady)
        withAnimation(animation) { shown = staging }
        guard entrance.isReady, !reduceMotion else { return }
        switch staging.effect {
        case .flare:
            let length = max(staging.duration, 0.8)
            withAnimation(.easeOut(duration: length * 0.4)) { flare = 0.9 }
            withAnimation(.easeIn(duration: length * 0.6).delay(length * 0.4)) { flare = 0 }
        case .jolt:
            joltTrigger += 1
        case .none, .dissolve, .zoomToFace:
            break
        }
    }
}

extension StoryPlayerView where WorkoutStep == EmptyView {
    init(model: StoryPlayerModel, entrance: StoryEntrance = .settled, safeInsets: EdgeInsets = EdgeInsets(),
         onClose: @escaping () -> Void) {
        self.init(model: model, entrance: entrance, safeInsets: safeInsets, onClose: onClose) { EmptyView() }
    }
}

/// Speech sits in a firm glass panel; narration in a lighter one with a rule down its edge, so the two read apart.
private struct DialoguePanelStyle: ViewModifier {
    let isNarration: Bool

    func body(content: Content) -> some View {
        if isNarration {
            content
                .homeGlass(blurred: true, opacity: 0.38)
                .overlay(alignment: .leading) {
                    Capsule().fill(HomeStyle.muted.opacity(0.5)).frame(width: 3).padding(.vertical, 12).padding(.leading, 6)
                }
        } else {
            content.rePhasePanel()
        }
    }
}

/// Every line shown so far, in the same two styles.
struct StoryHistoryView: View {
    let lines: [StoryLine]
    let onDone: () -> Void

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        ForEach(lines) { line in
                            VStack(alignment: .leading, spacing: 4) {
                                if let label = line.label {
                                    Text(label)
                                        .font(HomeStyle.caption)
                                        .tracking(1)
                                        .foregroundStyle(HomeStyle.muted)
                                        .accessibilityHidden(true)
                                }
                                Text(line.text)
                                    .font(line.isNarration ? HomeStyle.serif(.body).italic() : HomeStyle.serif(.body))
                                    .foregroundStyle(line.isNarration ? HomeStyle.muted : HomeStyle.ink)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(line.spokenText)
                            .id(line.id)
                        }
                    }
                    .padding(HomeStyle.margin)
                }
                .onAppear { if let last = lines.last { proxy.scrollTo(last.id, anchor: .bottom) } }
            }
            .background(HomeBackground())
            .navigationTitle("History")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: onDone).accessibilityIdentifier("story.history.done")
                }
            }
            .overlay {
                if lines.isEmpty {
                    Text("Nothing has been said yet.")
                        .font(HomeStyle.body)
                        .foregroundStyle(HomeStyle.muted)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
