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
    @ScaledMetric(relativeTo: .title3) private var scaledDialogueHeight = StoryStagingMath.dialogueBaseHeight

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .topLeading) {
                let layout = layout(in: proxy.size)
                flatHalf(layout)
                stage(layout)
                    .frame(width: layout.scene.width, height: layout.scene.height)
                    .clipped()
                    .contentShape(Rectangle())
                    .onTapGesture(perform: tapStory)
                    .accessibilityHidden(true)
                tapPad(layout)
                content(layout)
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

    private func stage(_ layout: StoryLayout) -> some View {
        let focus = StoryStagingMath.effectiveFocus(shown.backdrop)
        let zoom = StoryStagingMath.zoom(shown.sprite, effect: shown.effect, reduceMotion: reduceMotion)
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
            sprite(layout, zoom: zoom)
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

    private func sprite(_ layout: StoryLayout, zoom: CGFloat) -> some View {
        let art: RePhaseArt.SpriteArt = shown.sprite.art == .chibi ? .chibi : .full
        let base = RePhaseArt.image(at: RePhaseArt.spriteBaseURL(art))
        let frame = layout.spriteFrame(aspect: base.map { $0.size.width / $0.size.height } ?? 1)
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
            }
    }

    /// What a laptop's flat half is drawn on: plain porcelain. Empty when the scene fills the window.
    private func flatHalf(_ layout: StoryLayout) -> some View {
        RePhaseColors.porcelain
            .frame(width: layout.container.width, height: max(0, layout.container.height - layout.scene.height))
            .offset(y: layout.scene.height)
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

    /// The text, chooser and controls stand in the layout's column. A row of controls rides just above the ground; a
    /// column is drawn exactly at `layout.controls`, measured from the column's top, whatever the ground's height.
    private func content(_ layout: StoryLayout) -> some View {
        // A column's slot takes all the room above the ground, so it starts at the top and never pushes the ground.
        let isColumn = layout.controlsBox != nil
        return VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 0)
            controls(layout)
                .frame(width: layout.controlsBox?.width, height: layout.controlsBox?.height, alignment: .topLeading)
                .frame(minHeight: isColumn ? 0 : nil, maxHeight: isColumn ? .infinity : nil, alignment: .topLeading)
                // A column in the strip stands over the ground's edge, not under it.
                .zIndex(1)
                .padding(.leading, layout.controlsMargin)
                .padding(.trailing, layout.controlsMargin + layout.trailingInset)
                .padding(.bottom, isColumn ? 0 : layout.controlsBottomGap)
                .offset(x: layout.controlsOffset.width,
                        y: isColumn ? layout.controls.minY - layout.column.minY : layout.controlsOffset.height)
            ground(layout)
        }
        .frame(width: layout.column.width, height: layout.column.height)
        .offset(x: layout.column.minX, y: layout.column.minY)
    }

    /// The opaque ground under the text box. It runs to the bottom of the screen and hides where her art is cut.
    private func ground(_ layout: StoryLayout) -> some View {
        box(layout)
        .environment(\.storyChoicesStyle, layout.choicesStyle)
        .environment(\.storyChoicesSolid, layout.solidChoices)
        .frame(maxWidth: .infinity, minHeight: layout.textHeight, alignment: .bottom)
        .offset(y: entrance.dialogueYOffset)
        .opacity(entrance.dialogueOpacity)
        .padding(.leading, layout.horizontalMargin)
        .padding(.trailing, layout.horizontalMargin + layout.trailingInset)
        .padding(.top, layout.groundTopPadding)
        .padding(.bottom, layout.groundBottomPadding)
        .background(alignment: .bottomTrailing) {
            // The floor runs the window's width even when the column is only the right part of it. Where the text
            // floats over the picture there is no floor.
            // One value names the floor and hides it, so a test that finds the name finds the opacity too.
            let floorHidden = layout.solidChoices && isAtMenu
            UnevenRoundedRectangle(topLeadingRadius: 22, topTrailingRadius: 22, style: .continuous)
                .fill(RePhaseColors.porcelain)
                .frame(width: layout.ground.width)
                // Named apart while hidden, so a test can tell the one surface from two.
                .designAnchor(floorHidden ? "story.floor.hidden" : "story.floor", role: .panel)
                // In place as soon as she starts to fade in, ahead of the words.
                .opacity(max(entrance.dialogueOpacity, min(1, entrance.companionOpacity * 4)))
                .onTapGesture(perform: tapStory)
                .accessibilityHidden(true)
                .opacity(layout.floatsText ? 0 : 1)
                .allowsHitTesting(!layout.floatsText)
                // The tent's chooser is its own solid card, so the floor steps aside while it shows: one surface.
                .opacity(floorHidden ? 0 : 1)
                .animation(reduceMotion ? nil : .easeInOut(duration: StoryLayout.boxSeconds), value: isAtMenu)
        }
    }

    /// The text and, in its place, the chooser, in one structure for every shape: only values change when the window
    /// folds or turns, so the line's scroll position and the chooser's page stay. Where the chooser is large
    /// (`resizes`) the box's frame animates from the text's height to the choices' (it stands on the same bottom edge,
    /// so it grows upward over the picture while the ground keeps the text's height), the text fades out and the
    /// choices fade in. With Reduce Motion the frame changes at once and only the contents cross-fade.
    private func box(_ layout: StoryLayout) -> some View {
        let resizes = layout.choicesStyle.resizes
        let height = isAtMenu ? layout.choices.height : layout.textHeight
        let fade = Animation.easeInOut(duration: reduceMotion ? TimelineMath.reducedFadeDuration : StoryLayout.boxSeconds)
        return ZStack(alignment: .bottom) {
            if !isAtMenu || layout.keepsTextAtMenu || resizes {
                text(height: resizes ? height : layout.textHeight, keepsLastLine: layout.keepsTextAtMenu || resizes,
                     floats: layout.floatsText, fills: resizes)
                    .opacity(resizes && isAtMenu ? 0 : 1)
                    .allowsHitTesting(!(resizes && isAtMenu))
                    .accessibilityHidden(resizes && isAtMenu)
            }
            if isAtMenu {
                // Only a laptop moves the chooser, onto the pad; the same view either way, so its page stays.
                menu
                    .designAnchor("story.choices", role: .panel)
                    .frame(height: resizes ? nil : layout.menuSlot.height, alignment: .top)
                    // A chooser that stands over the text box's place without growing the ground takes its own height.
                    .fixedSize(horizontal: false,
                               vertical: !resizes && layout.menuSlot.height == nil && layout.menuSlot.layoutHeight != nil)
                    .frame(height: resizes ? nil : layout.menuSlot.layoutHeight, alignment: .bottom)
                    .offset(resizes ? .zero : layout.menuSlot.offset)
                    .transition(resizes ? .opacity : .identity)
            }
        }
        .animation(resizes ? fade.freezingWhenInactive : nil, value: isAtMenu)
        .frame(height: resizes ? height : nil, alignment: .bottom)
        .animation(resizes && !reduceMotion ? fade.freezingWhenInactive : nil, value: isAtMenu)
        .frame(height: resizes ? layout.menuSlot.layoutHeight : nil, alignment: .bottom)
    }

    /// The line being read, or an empty box of the same height between lines. With `fills` the box takes whatever
    /// height it is given, so a growing frame grows it.
    @ViewBuilder
    private func text(height: CGFloat, keepsLastLine: Bool, floats: Bool, fills: Bool = false) -> some View {
        if let line = model.line {
            dialogue(line, height: height, revealed: model.revealedCount, isCurrent: true, floats: floats,
                     fills: fills)
        } else if keepsLastLine, isAtMenu, let last = model.history.last {
            // The last line stays up behind the chooser: on a laptop it is read, sideways it fades out.
            dialogue(last, height: height, revealed: last.text.count, isCurrent: false, floats: floats, fills: fills)
        } else {
            Color.clear.frame(height: height)
        }
    }

    /// What takes the text box's place: the workout chooser, or why the scene can't play.
    @ViewBuilder
    private var menu: some View {
        if case .failed(let message) = model.phase { problemPanel(message) } else { workoutStep() }
    }

    /// Close, then the reading controls. At the workout step and on a broken scene only Close and History apply.
    private func controls(_ layout: StoryLayout) -> some View {
        let axis = layout.controlsAxis
        let reads = model.phase != .awaitingWorkout && !isFailed
        // The same buttons either way, so a turn mid-line keeps them.
        let arrangement = axis == .horizontal ? AnyLayout(HStackLayout(spacing: 10))
                                              : AnyLayout(VStackLayout(spacing: layout.columnGap))
        return arrangement {
            controlButton("xmark", label: StoryAccessibility.close, id: "story.close",
                          cue: .menuBack) { asksToClose = true }
            // A row keeps Close at its start; a column keeps every button at the same spacing from the top.
            if axis == .horizontal { Spacer(minLength: 0) }
            if reads {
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
            }
            controlButton("text.bubble", label: StoryAccessibility.history, id: "story.history") { showsHistory = true }
            if reads {
                controlButton("forward.end", label: StoryAccessibility.skip, id: "story.skip") { model.skip() }
                    .disabled(!model.canSkip)
            }
        }
        .opacity(entrance.dialogueOpacity)
    }

    private var isFailed: Bool { if case .failed = model.phase { return true }; return false }

    private func controlButton(_ symbol: String, label: String, id: String, cue: SynthCue = .menuSelect,
                               action: @escaping () -> Void) -> some View {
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
    }

    private func dialogue(_ line: StoryLine, height: CGFloat, revealed: Int, isCurrent: Bool,
                          floats: Bool, fills: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if let label = line.label {
                Text(label)
                    .font(HomeStyle.caption)
                    .tracking(1)
                    .foregroundStyle(HomeStyle.muted)
                    .accessibilityHidden(true)
            }
            // The panel keeps one height; a line too long for it scrolls.
            ScrollView {
                StoryTypedText(text: line.text, revealedCount: revealed)
                    .font(line.isNarration ? HomeStyle.serif(.body).italic() : HomeStyle.serif(.title3))
                    .foregroundStyle(line.isNarration ? HomeStyle.muted : HomeStyle.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .designAnchor("story.line", role: .text, reference: Text(line.text)
                        .font(line.isNarration ? HomeStyle.serif(.body).italic() : HomeStyle.serif(.title3)))
                    .designAuditScrollContent("story.line")
            }
            .scrollBounceBehavior(.basedOnSize)
            .designAuditScrollViewport("story.line")
            // Each line starts from its top.
            .id(line.id)
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: fills ? nil : height, maxHeight: fills ? .infinity : height,
               alignment: .topLeading)
        .modifier(DialoguePanelStyle(isNarration: line.isNarration, floats: floats))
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
        VStack(alignment: .leading, spacing: 10) {
            Text("This scene can't play")
                .font(HomeStyle.sectionHeading)
                .foregroundStyle(HomeStyle.ink)
            Text(message)
                .font(HomeStyle.body)
                .foregroundStyle(HomeStyle.muted)
            TapButton(cue: .menuBack, action: onClose) { Text(HomeAccessibility.closeStory) }
                .buttonStyle(.rePhasePrimary)
                .designAnchor("story.problem.close", role: .control)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .rePhasePanel()
        // The floor steps aside at a failed scene too, so where the chooser is solid this panel is as well.
        .modifier(StoryProblemBacking())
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

    private func playStages() async {
        guard entrance.isReady else { return }
        await StoryStagingMath.playStages(of: model, reduceMotion: reduceMotion, sleep: {
            try await ActiveSleep.sleep(seconds: $0)
        }, apply: applyStaging)
    }

    /// Moves the drawn staging to the stage node's, over its duration, and plays its effect.
    private func applyStaging(_ staging: StoryStaging) {
        let animation = StoryStagingMath.animation(for: staging, reduceMotion: reduceMotion, isReady: entrance.isReady)
        withAnimation(animation?.freezingWhenInactive) { shown = staging }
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

/// Speech sits in a firm glass panel; narration in a lighter one with a rule down its edge, so the two read apart.
/// The content always stands in the same place: folding or turning the phone only changes the values of the layers
/// behind and over it, so a long line keeps its scroll position.
struct DialoguePanelStyle: ViewModifier {
    let isNarration: Bool
    /// The panel floats over the picture, so it blurs what is behind it.
    var floats = false

    func body(content: Content) -> some View {
        let panel = RePhasePanelShape()
        content
            .background {
                ZStack {
                    // Narration is frosted either way; speech is frosted only over the picture.
                    panel.fill(.thinMaterial).opacity(isNarration ? 0.6 : (floats ? 1 : 0))
                    panel.fill(Color.white.opacity(isNarration ? (floats ? 0.5 : 0.38) : 0))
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

/// Solid porcelain under the failed-scene panel wherever the chooser is solid, since the floor is not under it.
private struct StoryProblemBacking: ViewModifier {
    @Environment(\.storyChoicesSolid) private var solid

    func body(content: Content) -> some View {
        content.background {
            if solid { RePhasePanelShape().fill(RePhaseColors.porcelain).designAnchor("story.problem.solid") }
        }
    }
}
