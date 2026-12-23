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
                    .onChange(of: choices, initial: true) { _, choices in tallestChoices.show(choices) }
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
                                chrome: windowChrome.fitted(size: size, safeInsets: safeInsets))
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
        settled = settled(by: now)
        shown = now
    }

    func remember(_ choices: ChoicesHeight) { settled = merged(choices) }

    /// Counts a page being left just now, so the drawing that leaves it is right before `show` is told.
    func height(atLeast now: ChoicesHeight) -> CGFloat {
        guard let settled = settled(by: now), settled.layout == now.layout else { return now.height }
        return max(settled.height, now.height)
    }

    private func settled(by now: ChoicesHeight) -> ChoicesHeight? {
        guard let shown, shown.height > 0, shown.page != now.page || now.height == 0 else { return settled }
        return merged(shown)
    }

    private func merged(_ choices: ChoicesHeight) -> ChoicesHeight {
        guard let settled, settled.layout == choices.layout, settled.height > choices.height else { return choices }
        return settled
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
