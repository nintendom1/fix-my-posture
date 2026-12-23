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
    /// The numbers, shared with the story editor's preview.
    private static var numbers: StoryPresentation { .shared }

    /// Where the face sits in the art, for zooming in on it (fractions of the sprite's frame).
    static var faceAnchor: UnitPoint { UnitPoint(x: numbers.sprite.faceAnchor.x, y: numbers.sprite.faceAnchor.y) }
    /// The zoom a `zoomToFace` stage reaches when its sprite scale is too small to read as a zoom.
    static var zoomToFaceMinimumScale: CGFloat { numbers.sprite.zoomToFaceMinimumScale }
    /// The sprite's tallest height as a share of the screen.
    static var spriteHeightShare: CGFloat { numbers.sprite.heightShare }
    /// How far across the stage `x = ±1` moves her, as a share of the screen width.
    static var horizontalTravelShare: CGFloat { numbers.sprite.horizontalTravelShare }
    /// How far below the top of the text area her cut bottom edge sits, so it never shows.
    static var cutOverlap: CGFloat { numbers.sprite.cutOverlap }
    /// The text box's height at the standard text size, and the most of the screen it ever takes.
    static var dialogueBaseHeight: CGFloat { numbers.dialogue.baseHeight }
    static var dialogueMaximumShare: CGFloat { numbers.dialogue.maximumShare }
    /// The fade with a small slide whenever she appears or disappears.
    static var presenceSeconds: Double { numbers.sprite.presenceSeconds }
    static var presenceSlide: CGFloat { numbers.sprite.presenceSlide }

    /// Space above and below the text box inside the floor it stands on.
    static var floorTopPadding: CGFloat { numbers.dialogue.floorTopPadding }
    static func floorBottomPadding(safeBottom: CGFloat) -> CGFloat {
        max(safeBottom, numbers.dialogue.floorBottomMinimum) + numbers.dialogue.floorBottomExtra
    }

    /// The text box's height: fixed for a screen and text size, so nothing moves while lines type or change.
    static func dialogueHeight(scaled: CGFloat, screenHeight: CGFloat) -> CGFloat {
        min(scaled, screenHeight * dialogueMaximumShare)
    }

    /// Where the floor under the text box begins.
    static func floorTop(screenHeight: CGFloat, safeBottom: CGFloat, dialogueHeight: CGFloat) -> CGFloat {
        screenHeight - floorBottomPadding(safeBottom: safeBottom) - dialogueHeight - floorTopPadding
    }

    /// Her frame: eyes `eyeShare` of the way from the safe top to the floor (halfway by default), bottom edge hidden
    /// below the floor's top.
    /// - Parameters:
    ///   - heightShare: the tallest she grows, as a share of the stage's height.
    ///   - headTop: when set, she grows no taller than leaves her head this far below the stage's top.
    static func spriteFrame(in size: CGSize, safeTop: CGFloat, floorTop: CGFloat, aspect: CGFloat,
                            eyeShare: CGFloat = 0.5, heightShare: CGFloat? = nil, headTop: CGFloat? = nil) -> CGRect {
        // The eyes are `faceAnchor.y` down the art, so this much of its height is between them and the bottom.
        let belowEyes = 1 - faceAnchor.y
        let centered = ((floorTop - safeTop) * (1 - eyeShare) + cutOverlap) / belowEyes
        var tallest = size.height * (heightShare ?? spriteHeightShare)
        if let headTop { tallest = min(tallest, floorTop + cutOverlap - headTop) }
        let height = max(0, min(tallest, centered))
        let width = height * aspect
        return CGRect(x: (size.width - width) / 2, y: floorTop + cutOverlap - height, width: width, height: height)
    }

    /// Whether she is on screen at all: a stage that hides her, or slides her fully out, fades her away.
    static func isPresent(_ sprite: NarrativeSprite) -> Bool { sprite.visible && sprite.y < 1 }

    /// Where the stage puts her. With Reduce Motion a slide fully out is a fade where she stands.
    static func placement(_ sprite: NarrativeSprite, reduceMotion: Bool, in size: CGSize) -> CGSize {
        var offset = offset(sprite, in: size)
        if reduceMotion, sprite.y >= 1 { offset.height = 0 }
        return offset
    }

    /// How far low a hidden sprite waits, so it slides as it fades; with Reduce Motion it only fades.
    static func presenceShift(isPresent: Bool, reduceMotion: Bool) -> CGFloat {
        isPresent || reduceMotion ? 0 : presenceSlide
    }

    /// How long the fade in or out takes: about 0.3 s, longer when the stage itself dissolves or slides longer.
    static func presenceDuration(for staging: StoryStaging, reduceMotion: Bool) -> Double {
        guard !reduceMotion else { return presenceSeconds }
        return max(presenceSeconds, staging.duration,
                   staging.effect == .dissolve ? numbers.stage.dissolveMinimumSeconds : 0)
    }

    /// How sharply the gym photo is drawn: the stage's focus, reduced by its blur (0...20; `fullyBlurredAt` or more
    /// is fully blurred). Crossfading two photos does this without blurring live.
    static func effectiveFocus(_ backdrop: NarrativeBackdrop) -> Double {
        min(max(backdrop.focus, 0), 1) * (1 - min(max(backdrop.blur / numbers.backdrop.fullyBlurredAt, 0), 1))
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
            height: CGFloat(min(max(sprite.y, 0), 1)) * (height + numbers.sprite.hiddenExtra)
        )
    }

    /// The shortest a queued stage stays: long enough to be drawn before the next one starts from it.
    static var minimumStageSeconds: Double { numbers.stage.minimumSeconds }

    /// How long a stage takes before the next queued one may start: as long as its animation.
    static func playSeconds(for staging: StoryStaging, reduceMotion: Bool) -> Double {
        let seconds: Double
        if reduceMotion {
            seconds = TimelineMath.reducedFadeDuration
        } else {
            switch staging.effect {
            case .dissolve: seconds = max(staging.duration, numbers.stage.dissolveMinimumSeconds)
            case .zoomToFace: seconds = max(staging.duration, numbers.stage.zoomToFaceMinimumSeconds)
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
        case .dissolve:
            return .easeInOut(duration: max(staging.duration, numbers.stage.dissolveMinimumSeconds))
        case .zoomToFace:
            return .easeInOut(duration: max(staging.duration, numbers.stage.zoomToFaceMinimumSeconds))
        case .none, .flare, .jolt:
            return staging.duration > 0 ? .easeOut(duration: staging.duration) : nil
        }
    }
}

/// What VoiceOver says for the player's controls. A line is read as its `StoryLine.spokenText`.
enum StoryAccessibility {
    static let close = HomeAccessibility.closeStory
    static let history = "History"
    static let back = "Back"
    static let skip = "Skip"
    static let continueHint = "Double tap to continue"
    /// On a laptop's flat half. VoiceOver skips it: the dialogue panel is the one way to advance.
    static let tapToContinue = "Tap to continue"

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
    /// The overlay is closing: she fades out with her slide before it goes.
    var isLeaving = false
    /// The layout the overlay already drew the gym with, so both agree. Used only when it fits this window.
    var sharedLayout: StoryLayout?

    init(model: StoryPlayerModel, entrance: StoryEntrance = .settled, safeInsets: EdgeInsets = EdgeInsets(),
         isLeaving: Bool = false, layout: StoryLayout? = nil, onClose: @escaping () -> Void,
         @ViewBuilder workoutStep: @escaping () -> WorkoutStep) {
        self.model = model
        self.entrance = entrance
        self.safeInsets = safeInsets
        self.isLeaving = isLeaving
        self.sharedLayout = layout
        self.onClose = onClose
        self.workoutStep = workoutStep
    }

    @Environment(\.effectiveReduceMotion) private var reduceMotion
    @Environment(\.playCue) private var playCue
    @Environment(\.windowShape) private var windowShape
    @Environment(\.windowChrome) private var windowChrome
    @Environment(\.designAuditEnabled) private var designAuditEnabled
    @AppStorage("story.textSpeed") private var storedSpeed = StoryTextSpeed.normal.rawValue
    @AppStorage("story.autoAdvance") private var storedAuto = false
    @State private var shown = StoryStaging.initial
    @State private var flare = 0.0
    @State private var joltTrigger = 0
    @State private var showsHistory = false
    @State private var announced: LineKey?
    @State private var asksToClose = false
    @State private var tallestChoices = TallestChoices()
    /// True from the chooser's opening until the scene's next stage after it, so she goes straight from the size she has
    /// there to the scene's next, and not by way of the close-up.
    @State private var holdsZoom = false
    /// The chooser's page while there is one, for the Back in the dock strip.
    @State private var chooserPages: StoryChooserPages?
    @ScaledMetric(relativeTo: .title3) private var scaledDialogueHeight = StoryStagingMath.dialogueBaseHeight

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .topLeading) {
                let layout = layout(in: proxy.size)
                // Behind the pane, and laid out after it: she rises with the height the chooser turns out to have.
                pane(layout).backgroundPreferenceValue(ChooserKey.self, alignment: .topLeading) { chooser in
                    let height = chooser.height
                    let choices = ChoicesHeight(layout: layout, page: chooser.page, height: height)
                    // Her size is chosen for the tallest page so far, so going between pages never makes her pump.
                    let _ = tallestChoices.show(choices)
                    let tallest = tallestChoices.height(atLeast: choices)
                    ZStack(alignment: .topLeading) {
                        flatHalf(layout)
                        stage(layout, sheet: isAtMenu ? layout.panel(choicesHeight: height) : layout.panel,
                              tallest: isAtMenu || holdsZoom ? layout.panel(choicesHeight: tallest) : layout.panel)
                            .frame(width: layout.backdrop.width, height: layout.backdrop.height)
                            .clipped()
                            .contentShape(Rectangle())
                            .onTapGesture(perform: tapStory)
                            .accessibilityHidden(true)
                        tapPad(layout)
                    }
                    .task(id: choices) { await remember(choices) }
                }
                let _ = DesignAudit.publish("story", layout, enabled: designAuditEnabled)
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            // The view the layout was made for: its rectangles are relative to this.
            .designAnchor("story.container", role: .container)
        }
        // Fading the player fades it as one picture, so her hidden bottom edge never shows through the floor.
        .compositingGroup()
        .alert(StoryCloseNotice.title, isPresented: $asksToClose) {
            Button(StoryCloseNotice.stay, role: .cancel) {}
            Button(StoryCloseNotice.leave, action: onClose)
        } message: {
            Text(model.closeNotice)
        }
        .onAppear {
            // The opening stage shows at once; any queued after it play once the entrance is ready.
            shown = model.takeOpeningStage()
            holdsZoom = isAtMenu
            model.textSpeed = StoryTextSpeed(rawValue: storedSpeed) ?? .normal
            model.isAutoOn = storedAuto
            model.revealsInstantly = revealsInstantly
        }
        // A Skip, or a new scene resumed in place: nothing is queued, so go straight to where the model is.
        .onChange(of: JumpKey(model: ObjectIdentifier(model), jumps: model.stageJumps)) { _, _ in
            if model.queuedStages.isEmpty { shown = model.staging }
            holdsZoom = isAtMenu
            tallestChoices.settled = nil
        }
        .onChange(of: isAtMenu) { _, isAtMenu in
            if isAtMenu {
                holdsZoom = true
                tallestChoices.settled = nil
            } else if model.queuedStages.isEmpty {
                withAnimation(reduceMotion ? nil : fade) { holdsZoom = false }
            }
        }
        .task(id: StageKey(model: ObjectIdentifier(model), hasQueued: !model.queuedStages.isEmpty,
                           isReady: entrance.isReady)) { await playStages() }
        .task(id: AnnounceKey(line: lineKey, isReady: entrance.isReady)) { announceLine() }
        .onChange(of: model.textSpeed) { _, speed in storedSpeed = speed.rawValue }
        .onChange(of: model.isAutoOn) { _, isOn in storedAuto = isOn }
        .onChange(of: reduceMotion) { _, _ in model.revealsInstantly = revealsInstantly }
        .task(id: RevealKey(line: model.line?.id, isReady: entrance.isReady)) { await typeOut() }
        .task(id: AutoKey(line: model.line?.id, isFullyRevealed: model.isFullyRevealed, isAuto: model.isAutoOn,
                          isReady: entrance.isReady, isPaused: showsHistory || asksToClose)) { await autoAdvance() }
        .task(id: model.phase) { await waitIfNeeded() }
        .sheet(isPresented: $showsHistory) {
            StoryHistoryView(lines: model.history) { showsHistory = false }
                .fullWidthSheet()
        }
        .preferredColorScheme(.light)
    }

    /// A tap on the story sounds only when it did something; auto-advance never comes this way.
    static func tap(_ model: StoryPlayerModel, play: (SynthCue) -> Void) {
        if model.tap() { play(.dialogueAdvance) }
    }

    private func tapStory() {
        Self.tap(model, play: { playCue($0) })
    }

    private var revealsInstantly: Bool { reduceMotion || UIAccessibility.isVoiceOverRunning }

    // MARK: Layers

    /// The overlay's layout when it was made for this window, else one made here from the same inputs.
    private func layout(in size: CGSize) -> StoryLayout {
        if let sharedLayout, abs(sharedLayout.container.width - size.width) < 0.5,
           abs(sharedLayout.container.height - size.height) < 0.5 {
            return sharedLayout
        }
        return StoryLayout.make(container: size, safeInsets: safeInsets, scaledDialogueHeight: scaledDialogueHeight,
                                chrome: windowChrome.fitted(size: size, safeInsets: safeInsets, shape: windowShape))
    }

    /// - Parameters:
    ///   - sheet: the sheet as it is now.
    ///   - tallest: the tallest it has been since the chooser opened, which her size is chosen for.
    private func stage(_ layout: StoryLayout, sheet: CGRect, tallest: CGRect) -> some View {
        let focus = StoryStagingMath.effectiveFocus(shown.backdrop)
        return ZStack {
            // The veil is the stage before the gym appears.
            Group {
                RePhaseColors.ambientGradient
                GymBackdrop(focus: focus, scale: CGFloat(shown.backdrop.scale))
                    .opacity(shown.backdrop.visible ? 1 : 0)
            }
            .frame(width: layout.backdrop.width, height: layout.backdrop.height)
            .opacity(entrance.backdropOpacity)
            // She rides the transition's own values, so she fades in with it rather than appearing at its end.
            sprite(layout, sheet: sheet, tallest: tallest)
            RePhaseSheenView(flareOpacity: flare)
                .allowsHitTesting(false)
                .opacity(entrance.backdropOpacity)
        }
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

    private func sprite(_ layout: StoryLayout, sheet: CGRect, tallest: CGRect) -> some View {
        let art: RePhaseArt.SpriteArt = shown.sprite.art == .chibi ? .chibi : .full
        let base = RePhaseArt.image(at: RePhaseArt.spriteBaseURL(art))
        let aspect = base.map { $0.size.width / $0.size.height } ?? 1
        let frame = layout.spriteFrame(aspect: aspect)
        let sceneZoom = StoryStagingMath.zoom(shown.sprite, effect: shown.effect, reduceMotion: reduceMotion)
        let zoom = layout.spriteZoom(sceneZoom, aspect: aspect, over: tallest)
        let present = StoryStagingMath.isPresent(shown.sprite) && !isLeaving
        let place = StoryStagingMath.placement(shown.sprite, reduceMotion: reduceMotion, in: layout.stage.size)
        let shift = StoryStagingMath.presenceShift(isPresent: present, reduceMotion: reduceMotion)
        let presence = Animation.easeOut(
            duration: StoryStagingMath.presenceDuration(for: shown, reduceMotion: reduceMotion))
        // An overlay, so a sprite wider than the screen never widens the stage.
        return Color.clear
            .overlay(alignment: .topLeading) {
                CompanionSpriteView(
                    art: art,
                    expression: model.faceExpression,
                    scale: CGFloat(min(shown.sprite.scale, 1)),
                    offset: CGSize(width: place.width + entrance.companionXOffset, height: place.height),
                    blur: CGFloat(shown.sprite.blur)
                )
                .frame(width: frame.width, height: frame.height)
                .scaleEffect(zoom, anchor: StoryStagingMath.faceAnchor)
                .designAnchor("story.sprite", role: .art)
                .animation(presence.freezingWhenInactive) { $0.opacity(present ? 1 : 0).offset(y: shift) }
                .opacity(entrance.companionOpacity)
                .padding(.leading, frame.minX)
                .padding(.top, frame.minY)
                .offset(y: -layout.spriteRise(aspect: aspect, zoom: zoom, over: sheet))
                .frame(width: layout.backdrop.width, height: layout.backdrop.height, alignment: .topLeading)
                // A layer of her own for the clip to stand on. Without it the system draws the clip in her frame's place and
                // leaves it there when a turn moves her, so she came back from a tent cut down the middle.
                .compositingGroup()
                .clipShape(BesideSheetClip(top: sheet.minY, span: layout.spriteSpanUnderSheet))
                // With the sheet, which hides her cut edge all the way. With Reduce Motion both are there at once.
                .animation(reduceMotion ? nil : fade, value: isAtMenu)
            }
    }

    /// A laptop's flat half: the same porcelain, which the pad and the chooser stand on. Empty elsewhere.
    private func flatHalf(_ layout: StoryLayout) -> some View {
        RePhaseColors.porcelain
            .frame(width: layout.container.width, height: max(0, layout.container.height - layout.backdrop.height))
            .designAnchor("story.flatHalf", role: .panel)
            .offset(y: layout.backdrop.height)
            .opacity(entrance.backdropOpacity)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// The large tap pad on a laptop's flat half, empty everywhere else. Hidden from VoiceOver, which has the dialogue.
    private func tapPad(_ layout: StoryLayout) -> some View {
        let hidden = layout.pad.isEmpty || isAtMenu
        return RoundedRectangle(cornerRadius: 24, style: .continuous)
            .fill(Color.white.opacity(0.55))
            .overlay {
                Text(StoryAccessibility.tapToContinue)
                    .font(HomeStyle.sans(.headline))
                    .foregroundStyle(HomeStyle.muted)
            }
            .frame(width: layout.pad.width, height: layout.pad.height)
            .contentShape(Rectangle())
            .onTapGesture(perform: tapStory)
            .offset(x: layout.pad.minX, y: layout.pad.minY)
            .opacity(hidden ? 0 : entrance.dialogueOpacity)
            .allowsHitTesting(!hidden)
            .accessibilityHidden(true)
    }

    private var isAtMenu: Bool {
        switch model.phase {
        case .awaitingWorkout, .failed: return true
        default: return false
        }
    }

    /// The sheet, the text box, what takes its place, and the buttons, each at the rectangle the layout plans for it.
    /// One structure for every posture: folding or turning only changes rectangles, so the line's scroll position and
    /// the chooser's page stay.
    private func pane(_ layout: StoryLayout) -> some View {
        StoryPane(layout: layout, isAtMenu: isAtMenu) {
            controls(layout)
            sheet(layout).layoutValue(key: StoryPane.PartKey.self, value: .sheet)
            text(layout).layoutValue(key: StoryPane.PartKey.self, value: .text)
            if isAtMenu {
                menu
                    .environment(\.storyChoicesFillTheirRegion, layout.choicesFillRegion)
                    .designAnchor("story.choices", role: .panel)
                    .background(GeometryReader { proxy in
                        Color.clear.preference(key: ChooserKey.self, value: ChooserKey.Value(height: proxy.size.height))
                    })
                    .offset(y: entrance.dialogueYOffset)
                    .opacity(entrance.dialogueOpacity)
                    .layoutValue(key: StoryPane.PartKey.self, value: .choices)
                    .transition(reduceMotion ? .opacity.animation(fade)
                        : .growing(from: layout.text.height, down: layout.keepsTextAtMenu))
            }
        }
        // With Reduce Motion nothing slides: the sheet is at its new height at once and its contents cross-fade.
        .animation(reduceMotion ? nil : fade, value: isAtMenu)
        .onPreferenceChange(ChooserPagesKey.self) { chooserPages = $0 }
    }

    /// The change between the text and what takes its place.
    private var fade: Animation {
        .easeInOut(duration: reduceMotion ? TimelineMath.reducedFadeDuration : StoryLayout.growSeconds)
            .freezingWhenInactive
    }

    /// The opaque porcelain everything is read on. It hides where her art is cut.
    private func sheet(_ layout: StoryLayout) -> some View {
        UnevenRoundedRectangle(topLeadingRadius: 22, topTrailingRadius: 22, style: .continuous)
            .fill(RePhaseColors.porcelain)
            // The goldens know it by its first name.
            .designAnchor("story.floor")
            .designAnchor("story.panel", role: .panel)
            // In place as soon as she starts to fade in, ahead of the words. A laptop's scene that failed before its first
            // line has nothing to put on it and nobody to hide.
            .opacity(isSheetEmpty(layout) ? 0 : max(entrance.dialogueOpacity, min(1, entrance.companionOpacity * 4)))
            .onTapGesture(perform: tapStory)
            .accessibilityHidden(true)
    }

    /// True where the chooser stands elsewhere, no line was ever shown and she is not on stage.
    private func isSheetEmpty(_ layout: StoryLayout) -> Bool {
        isAtMenu && layout.keepsTextAtMenu && model.line == nil && model.history.isEmpty
            && !StoryStagingMath.isPresent(shown.sprite)
    }

    /// The line being read, or nothing between lines. The last line stays behind the chooser: a laptop still shows it,
    /// elsewhere it is faded out in its place.
    private func text(_ layout: StoryLayout) -> some View {
        let isHidden = isAtMenu && !layout.keepsTextAtMenu
        return ZStack {
            if let line = model.line ?? (isAtMenu ? model.history.last : nil) {
                dialogue(line, revealed: model.line == nil ? line.text.count : model.revealedCount,
                         isCurrent: model.line != nil)
            }
        }
        .offset(y: entrance.dialogueYOffset)
        .opacity(entrance.dialogueOpacity)
        .animation(fade) { $0.opacity(isHidden ? 0 : 1) }
        .allowsHitTesting(!isHidden)
        .accessibilityHidden(isHidden)
    }

    /// What takes the text box's place: the workout chooser, or why the scene can't play.
    @ViewBuilder
    private var menu: some View {
        if case .failed(let message) = model.phase { problemPanel(message) } else { workoutStep() }
    }

    /// Close, then the reading controls. At the workout step and on a broken scene only Close and History apply, and in a
    /// dock strip a Back on the chooser's list pages.
    @ViewBuilder
    private func controls(_ layout: StoryLayout) -> some View {
        controlButton(.close, "xmark", label: StoryAccessibility.close, id: "story.close",
                      cue: .menuBack) { asksToClose = true }
        if !isAtMenu {
            controlButton(.auto, model.isAutoOn ? "forward.circle.fill" : "forward.circle",
                          label: StoryAccessibility.auto(isOn: model.isAutoOn), id: "story.auto") {
                model.isAutoOn.toggle()
            }
            controlButton(.speed, "gauge.with.dots.needle.50percent", label: StoryAccessibility.speed(model.textSpeed),
                          id: "story.speed") { model.textSpeed = model.textSpeed.next }
        } else if layout.stripBack != nil, let pages = chooserPages, pages.page != .root {
            // Auto's place. VoiceOver has the Back beside the title, which every posture has, right before the page's name.
            controlButton(.auto, "chevron.left", label: StoryAccessibility.back, id: "story.back", cue: nil) {
                pages.back(animation: reduceMotion ? nil : fade, play: playCue)
            }
            .accessibilityHidden(true)
        }
        controlButton(.history, "text.bubble", label: StoryAccessibility.history, id: "story.history") {
            showsHistory = true
        }
        if !isAtMenu {
            controlButton(.skip, "forward.end", label: StoryAccessibility.skip, id: "story.skip") { model.skip() }
                .disabled(!model.canSkip)
        }
    }

    private func controlButton(_ control: StoryControl, _ symbol: String, label: String, id: String,
                               cue: SynthCue? = .menuSelect, action: @escaping () -> Void) -> some View {
        TapButton(cue: cue, action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(HomeStyle.ink)
                .frame(width: HomeStyle.minimumTouchTarget, height: HomeStyle.minimumTouchTarget)
                .background(Circle().fill(Color.white.opacity(0.62)))
                .overlay(Circle().stroke(Color.white.opacity(0.9), lineWidth: 1))
        }
        .buttonStyle(.tap(.icon))
        .accessibilityIdentifier(id)
        .accessibilityLabel(label)
        .designAnchor(id, role: .control)
        .opacity(entrance.dialogueOpacity)
        .layoutValue(key: StoryPane.PartKey.self, value: .control(control))
        // Read first by VoiceOver, drawn over the sheet.
        .zIndex(1)
    }

    private func dialogue(_ line: StoryLine, revealed: Int, isCurrent: Bool) -> some View {
        let font = line.isNarration ? HomeStyle.serif(.body).italic() : HomeStyle.serif(.title3)
        return VStack(alignment: .leading, spacing: 6) {
            if let label = line.label {
                Text(label)
                    .font(HomeStyle.caption)
                    .tracking(1)
                    .foregroundStyle(HomeStyle.muted)
                    .accessibilityHidden(true)
            }
            // The panel keeps one height; a line too long for it scrolls.
            PeekingText(id: "story.line", paragraphs: [.init(text: line.text, font: font)], spill: 12, fills: true) {
                StoryTypedText(text: line.text, revealedCount: revealed)
                    .font(font)
                    .foregroundStyle(line.isNarration ? HomeStyle.muted : HomeStyle.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .designAnchor("story.line", role: .text, reference: Text(line.text).font(font))
            }
            // Each line starts from its top.
            .id(line.id)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .modifier(DialoguePanelStyle(isNarration: line.isNarration))
        .contentShape(Rectangle())
        .onTapGesture(perform: tapStory)
        .designAnchor("story.dialogue", role: .panel)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(line.spokenText)
        // The line kept above the chooser is only read; the chooser is what the person acts on.
        .accessibilityHint(isCurrent ? StoryAccessibility.continueHint : "")
        .accessibilityAddTraits(isCurrent ? .isButton : [])
        .accessibilityIdentifier("story.dialogue")
    }

    private func problemPanel(_ message: String) -> some View {
        let title = "This scene can't play"
        return VStack(alignment: .leading, spacing: 10) {
            // At large text the reason scrolls, so Close stays in reach.
            PeekingText(id: "story.problem", paragraphs: [.init(text: title, font: HomeStyle.sectionHeading),
                                                          .init(text: message, font: HomeStyle.body)],
                        spacing: 10, spill: 6) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(title)
                        .font(HomeStyle.sectionHeading)
                        .foregroundStyle(HomeStyle.ink)
                    Text(message)
                        .font(HomeStyle.body)
                        .foregroundStyle(HomeStyle.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            TapButton(cue: .menuBack, action: onClose) { Text(HomeAccessibility.closeStory) }
                .buttonStyle(.rePhasePrimary)
                .designAnchor("story.problem.close", role: .control)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .rePhasePanel()
        .designAnchor("story.problem", role: .card)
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
            try? await ActiveSleep.sleep(seconds: 1 / speed)
            if Task.isCancelled { return }
            model.reveal(upTo: model.revealedCount + 1)
        }
    }

    private func autoAdvance() async {
        guard entrance.isReady, !showsHistory, let delay = model.autoAdvanceDelay, let id = model.line?.id else { return }
        try? await ActiveSleep.sleep(seconds: delay)
        if Task.isCancelled { return }
        model.autoAdvance(lineID: id)
    }

    private func waitIfNeeded() async {
        guard case .waiting(let seconds) = model.phase else { return }
        try? await ActiveSleep.sleep(seconds: seconds)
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

    /// Only a height the chooser rests at counts, not one it passes through while its rows are measured: that one is
    /// replaced, and this task cancelled, before it gets to run.
    private func remember(_ choices: ChoicesHeight) async {
        guard isAtMenu, choices.height > 0 else { return }
        if !reduceMotion { try? await ActiveSleep.sleep(seconds: StoryLayout.growSeconds) }
        guard !Task.isCancelled, isAtMenu else { return }
        tallestChoices.remember(choices)
    }

    private func playStages() async {
        guard entrance.isReady else { return }
        await StoryStagingMath.playStages(of: model, reduceMotion: reduceMotion, sleep: {
            try await ActiveSleep.sleep(seconds: $0)
        }, apply: applyStaging)
    }

    /// Moves the drawn staging to the stage node's, over its duration, and plays its effect.
    private func applyStaging(_ staging: StoryStaging) {
        let animation = StoryStagingMath.animation(for: staging, reduceMotion: reduceMotion, isReady: entrance.isReady)
        // A stage without a duration still lets go of the size she was held at gently.
        let release = holdsZoom && !isAtMenu && !reduceMotion && entrance.isReady ? fade : nil
        withAnimation(animation?.freezingWhenInactive ?? release) {
            shown = staging
            holdsZoom = isAtMenu
        }
        guard entrance.isReady, !reduceMotion else { return }
        switch staging.effect {
        case .flare:
            let length = max(staging.duration, 0.8)
            withAnimation(.easeOut(duration: length * 0.4).freezingWhenInactive) { flare = 0.9 }
            withAnimation(.easeIn(duration: length * 0.6).delay(length * 0.4).freezingWhenInactive) {
                flare = 0
            }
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

/// A line that types out without moving: the whole line is laid out at once and the part not yet typed is drawn
/// clear, so no word ever jumps to the next row.
struct StoryTypedText: View {
    let text: String
    let revealedCount: Int

    var body: some View { Text(Self.attributed(text, revealedCount: revealedCount)) }

    static func attributed(_ text: String, revealedCount: Int) -> AttributedString {
        var typed = AttributedString(String(text.prefix(revealedCount)))
        var rest = AttributedString(String(text.dropFirst(revealedCount)))
        rest.foregroundColor = .clear
        typed.append(rest)
        return typed
    }
}

/// Text that scrolls when it is longer than its place, and then never stops cleanly between two lines: the place ends
/// part way through a line, or, where that would leave no whole line, under a short fade while there is more below.
struct PeekingText<Content: View>: View {
    struct Paragraph { let text: String; let font: Font }

    /// The scroll view's name in the audit.
    let id: String
    /// What `content` draws, one under the other, so its lines can be measured.
    let paragraphs: [Paragraph]
    var spacing: CGFloat = 0
    /// How far below its place a cut may reach, into empty padding.
    var spill: CGFloat = 0
    /// True to fill the height it is offered; else it is as tall as its text, up to that.
    var fills = false
    @ViewBuilder let content: Content

    /// The paragraphs, one part for each hard line break. A `.scene` statement is one line of its file, but the parser lets
    /// Unicode's own line separators through, and two of them make an empty row, which is no place to cut.
    private var parts: [(part: LineCut.Part, paragraph: Paragraph)] {
        paragraphs.flatMap { paragraph in
            let rows = paragraph.text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
            return rows.enumerated().map { index, row in
                let isBlank = row.allSatisfy(\.isWhitespace)
                return (LineCut.Part(isBlank: isBlank, spacing: index == rows.count - 1 ? spacing : nil),
                        Paragraph(text: isBlank ? " " : String(row), font: paragraph.font))
            }
        }
    }

    var body: some View {
        let parts = parts
        LineCut(parts: parts.map(\.part), spill: spill, fills: fills) {
            ScrollView {
                content
                    .designAuditScrollContent(id)
                    .anchorPreference(key: PeekKey.self, value: .bounds) { Peek(content: $0) }
            }
            .scrollBounceBehavior(.basedOnSize)
            .designAuditScrollViewport(id)
            Color.clear.anchorPreference(key: PeekKey.self, value: .bounds) { Peek(fade: $0) }
            // The same text again, only to measure: a whole part, then one line and two of its font.
            ForEach(Array(parts.enumerated()), id: \.offset) { _, item in
                Text(item.paragraph.text).font(item.paragraph.font).hidden()
                Text("A").font(item.paragraph.font).hidden()
                Text("A\nA").font(item.paragraph.font).hidden()
            }
        }
        .overlayPreferenceValue(PeekKey.self) { peek in
            GeometryReader { proxy in
                if let content = peek.content.map({ proxy[$0] }), let fade = peek.fade.map({ proxy[$0] }),
                   fade.height > 0, content.maxY > fade.maxY + 1 {
                    LinearGradient(colors: [RePhaseColors.porcelain.opacity(0), RePhaseColors.porcelain],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(width: fade.width, height: fade.height)
                        .designAnchor("\(id).fade", role: .other)
                        .offset(x: fade.minX, y: fade.minY)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// Where the scrolling text and the fade over its end stand.
private struct Peek {
    var content: Anchor<CGRect>?
    var fade: Anchor<CGRect>?
}

private struct PeekKey: SwiftUI.PreferenceKey {
    static let defaultValue = Peek()
    static func reduce(value: inout Peek, nextValue: () -> Peek) {
        let next = nextValue()
        value = Peek(content: value.content ?? next.content, fade: value.fade ?? next.fade)
    }
}

/// Places a scroll view of text so that its end shows part of a line. Its subviews are the scroll view, the fade, and
/// three measures for each part (`PeekingText`).
struct LineCut: Layout {
    /// Text up to a hard line break or a paragraph's end. After a break the next part follows as the next line does.
    struct Part {
        var isBlank = false
        /// The space after a paragraph; nil at a break inside one.
        var spacing: CGFloat?
    }

    var parts: [Part]
    var spill: CGFloat = 0
    var fills = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let scroll = subviews.first else { return .zero }
        let ideal = scroll.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        let room = proposal.height ?? ideal.height
        return CGSize(width: proposal.width ?? ideal.width, height: fills ? room : min(ideal.height, room))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count >= 2 else { return }
        let end = Self.end(of: lines(subviews, width: bounds.width), room: bounds.height, spill: spill)
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: end.height))
        subviews[1].place(at: CGPoint(x: bounds.minX, y: bounds.minY + end.height - end.fade),
                          proposal: ProposedViewSize(width: bounds.width, height: end.fade))
        for measure in subviews.dropFirst(2) { measure.place(at: bounds.origin, proposal: .zero) }
    }

    /// The place in the scrolling text of each line with something to read on it.
    private func lines(_ subviews: Subviews, width: CGFloat) -> [ClosedRange<CGFloat>] {
        var lines: [ClosedRange<CGFloat>] = []
        var top: CGFloat = 0
        for (index, part) in zip(stride(from: 2, to: subviews.count - 2, by: 3), parts) {
            let height = subviews[index].sizeThatFits(ProposedViewSize(width: width, height: nil)).height
            let one = subviews[index + 1].sizeThatFits(.unspecified).height
            let pitch = subviews[index + 2].sizeThatFits(.unspecified).height - one
            guard pitch > 0 else { continue }
            let count = max(1, Int(((height - one) / pitch).rounded()) + 1)
            if !part.isBlank {
                for row in 0..<count {
                    let start: CGFloat = top + CGFloat(row) * pitch
                    lines.append(start...(start + one))
                }
            }
            top += height + (part.spacing ?? pitch - one)
        }
        return lines
    }

    /// Where the visible part ends, and how much of its end fades.
    ///
    /// Text that fits has all its room. Longer text ends between half and two thirds of the way down a line, where the
    /// letters show but are plainly cut, using `spill` if that shows more. Where only the first line would be left to
    /// cut, it stays whole and the end fades instead: the end of that line, if only empty rows show under it.
    static func end(of lines: [ClosedRange<CGFloat>], room: CGFloat, spill: CGFloat) -> (height: CGFloat, fade: CGFloat) {
        guard let first = lines.first, let last = lines.last, last.upperBound > room + 0.5 else { return (room, 0) }
        func depth(_ line: ClosedRange<CGFloat>, _ share: CGFloat) -> CGFloat {
            line.lowerBound + share * (line.upperBound - line.lowerBound)
        }
        let most = room + spill
        if let line = lines.dropFirst().last(where: { depth($0, 0.5) <= most }) {
            return (min(most, depth(line, 0.65)), 0)
        }
        let fade = 0.35 * (first.upperBound - first.lowerBound)
        let isEmptyBelow = lines.count > 1 && lines[1].lowerBound - first.upperBound > fade
        let height = isEmptyBelow ? min(most, first.upperBound) : most
        return (height, min(height, fade))
    }
}

/// Keeps her out of the picture beside the sheet: a close-up is wider than the sheet under her, and the edge where her
/// art is cut would show in the dock strip. Nothing is cut above the sheet's top, or where she stands beside it.
private struct BesideSheetClip: Shape {
    var top: CGFloat
    let span: ClosedRange<CGFloat>?

    var animatableData: CGFloat {
        get { top }
        set { top = newValue }
    }

    func path(in rect: CGRect) -> Path {
        // Past the picture's own edges, so only the strip is ever cut.
        let all = rect.insetBy(dx: -rect.width, dy: -rect.height)
        guard let span else { return Path(all) }
        var path = Path(CGRect(x: all.minX, y: all.minY, width: all.width, height: max(0, top - all.minY)))
        path.addRect(CGRect(x: span.lowerBound, y: top, width: span.upperBound - span.lowerBound,
                            height: max(0, all.maxY - top)))
        return path
    }
}

/// The height of one of the chooser's pages in one window: a height measured before a fold says nothing after it.
private struct ChoicesHeight: Equatable { var layout: StoryLayout; var page: StoryWorkoutChooser.Page?; var height: CGFloat }

/// The tallest the chooser has settled at since it opened. Not observed: it only ever repeats a height already drawn, so
/// remembering one needs no new drawing.
@MainActor
private final class TallestChoices {
    var settled: ChoicesHeight?
    private var shown: ChoicesHeight?

    /// The last height a page had is its final one, so leaving it, for another page or for good, remembers that however
    /// short the visit was.
    func show(_ now: ChoicesHeight) {
        if let shown, shown.height > 0, shown.page != now.page || now.height == 0 { remember(shown) }
        shown = now
    }

    func remember(_ choices: ChoicesHeight) {
        settled = ChoicesHeight(layout: choices.layout, page: choices.page, height: height(atLeast: choices))
    }

    func height(atLeast now: ChoicesHeight) -> CGFloat {
        guard let settled, settled.layout == now.layout else { return now.height }
        return max(settled.height, now.height)
    }
}

/// Places the player's parts at the rectangles `StoryLayout` plans, in the container's own coordinates. Only the
/// chooser's height comes from its content; the layout caps it and grows the sheet to hold it.
private struct StoryPane: Layout {
    enum Part { case sheet, text, choices, control(StoryControl) }
    struct PartKey: LayoutValueKey { static let defaultValue = Part.sheet }

    let layout: StoryLayout
    let isAtMenu: Bool

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { layout.container }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var choices = layout.choices(height: 0)
        for subview in subviews {
            guard case .choices = subview[PartKey.self] else { continue }
            let whole = layout.choices(height: subview.sizeThatFits(.init(width: choices.width, height: nil)).height)
            // At the cap the content may settle for less, so that its list is cut part way through a row.
            choices = layout.choices(height: subview.sizeThatFits(.init(whole.size)).height)
        }
        let sheet = isAtMenu ? layout.panel(choicesHeight: choices.height) : layout.panel
        for subview in subviews {
            let rect: CGRect
            switch subview[PartKey.self] {
            case .sheet: rect = sheet
            case .text: rect = layout.text
            case .choices: rect = choices
            case .control(let control): rect = layout.place(control, over: sheet, atMenu: isAtMenu)
            }
            subview.place(at: CGPoint(x: bounds.minX + rect.minX, y: bounds.minY + rect.minY),
                          proposal: ProposedViewSize(rect.size))
        }
    }
}

/// The part of the chooser the growing sheet has reached: its top is cut by what the sheet has yet to grow, so it never
/// shows over the picture. On a laptop it grows down from the buttons and its bottom is cut.
private struct SheetReveal: Shape {
    var progress: CGFloat
    /// The height the sheet's box grows from.
    let start: CGFloat
    let down: Bool

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let hidden = (1 - progress) * max(0, rect.height - start)
        // Out to the sheet's edges, so the box keeps its shadow.
        return Path(CGRect(x: rect.minX - StoryLayout.margin, y: rect.minY - StoryStagingMath.floorTopPadding + (down ? 0 : hidden),
                           width: rect.width + 2 * StoryLayout.margin,
                           height: rect.height - hidden + StoryStagingMath.floorTopPadding + StoryLayout.margin))
    }
}

private struct SheetRevealModifier: ViewModifier {
    let progress: CGFloat
    let start: CGFloat
    let down: Bool

    func body(content: Content) -> some View {
        content.clipShape(SheetReveal(progress: progress, start: start, down: down))
    }
}

private extension AnyTransition {
    /// Fades in at the pace the sheet grows from a box of this height.
    static func growing(from start: CGFloat, down: Bool) -> AnyTransition {
        .modifier(active: SheetRevealModifier(progress: 0, start: start, down: down),
                  identity: SheetRevealModifier(progress: 1, start: start, down: down)).combined(with: .opacity)
    }
}

/// Speech sits in a firm glass panel; narration in a lighter one with a rule down its edge, so the two read apart.
struct DialoguePanelStyle: ViewModifier {
    let isNarration: Bool

    func body(content: Content) -> some View {
        let panel = RePhasePanelShape()
        content
            .background {
                ZStack {
                    panel.fill(.thinMaterial).opacity(isNarration ? 0.6 : 0)
                    panel.fill(Color.white.opacity(isNarration ? 0.38 : 0))
                    panel.fill(LinearGradient(colors: [Color(hex: 0xFFFFFF, alpha: 0.875),
                                                       Color(hex: 0xF4FAF9, alpha: 0.745)],
                                              startPoint: .topLeading, endPoint: .bottomTrailing))
                        .shadow(color: Color(hex: 0x38596B, alpha: 0.05), radius: 7, x: 0, y: 3)
                        .opacity(isNarration ? 0 : 1)
                }
            }
            .overlay(panel.stroke(Color.white.opacity(isNarration ? 0.85 : 1), lineWidth: 1))
            .overlay(alignment: .topLeading) {
                Rectangle()
                    .fill(RePhaseColors.panelAccent)
                    .frame(width: 43, height: 2)
                    .opacity(isNarration ? 0 : 1)
                    .accessibilityHidden(true)
            }
            .overlay(alignment: .leading) {
                Capsule().fill(HomeStyle.muted.opacity(0.5)).frame(width: 3).padding(.vertical, 12).padding(.leading, 6)
                    .opacity(isNarration ? 1 : 0)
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
                    TapButton("Done", cue: .menuBack, action: onDone).accessibilityIdentifier("story.history.done")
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
