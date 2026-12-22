import SwiftUI
import UIKit

/// Light glass camera chrome. The preview and its workout overlays remain owned by WorkoutCoachView.
struct WorkoutCameraScreen: View {
    let state: WorkoutHUDViewState
    /// What ending now keeps and loses (`WorkoutEndNotice`).
    let endNotice: String
    let onIntent: (WorkoutIntent) -> Void

    @Environment(\.effectiveReduceMotion) private var reduceMotion
    @Environment(\.designAuditEnabled) private var designAuditEnabled
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.playCue) private var playCue
    /// Where the parts go. A change of window shape moves them; it never rebuilds the screen.
    let layout: WorkoutHUDLayout
    /// An effort or bonus card is over the screen. The "Too hard?" offer is already in `state`.
    private let questionCardIsOpen: Bool
    /// Cards, sheets and screens that the owner draws over this one, by name: a new one closes the fan.
    private let openOverlays: Set<String>
    private let isVoiceOverRunning: () -> Bool
    private let isSwitchControlRunning: () -> Bool
    @State private var isFanOpen: Bool
    @State private var assistiveChanges = 0
    /// What the fan offers as of the latest update, which a choice made from an older one is held to.
    @State private var offeredNow: [WorkoutCameraControl] = []
    @AccessibilityFocusState private var fanFocus: WorkoutFanFocus?
    /// How long the fan stays open untouched, in active time.
    private static let fanSeconds: Double = 6
    @State private var toolbarVisibility: EdgeToolbarVisibilityController
    @State private var confirmingEnd = false
    @State private var showingCameraViewPicker = false

    init(state: WorkoutHUDViewState,
         scheduler: (any Scheduling)? = nil,
         isVoiceOverRunning: @escaping () -> Bool = { UIAccessibility.isVoiceOverRunning },
         isSwitchControlRunning: @escaping () -> Bool = { UIAccessibility.isSwitchControlRunning },
         endNotice: String = "Your finished sets are saved to workout history.",
         layout: WorkoutHUDLayout = .classic,
         questionCardIsOpen: Bool = false,
         openOverlays: Set<String> = [],
         fanStartsOpen: Bool = false,
         onIntent: @escaping (WorkoutIntent) -> Void) {
        self.state = state
        self.endNotice = endNotice
        self.layout = layout
        self.questionCardIsOpen = questionCardIsOpen
        self.openOverlays = openOverlays
        self.isVoiceOverRunning = isVoiceOverRunning
        self.isSwitchControlRunning = isSwitchControlRunning
        _isFanOpen = State(initialValue: fanStartsOpen)
        self.onIntent = onIntent
        _toolbarVisibility = State(initialValue: EdgeToolbarVisibilityController(
            scheduler: scheduler,
            isVoiceOverRunning: isVoiceOverRunning
        ))
    }

    private var colors: WorkoutStateColors {
        ColorTokens.workoutColors(for: state.visual)
    }

    private var microphoneIsOff: Bool {
        if state.isMicMuted { return true }
        switch state.micStatus {
        case .off, .muted, .paused, .needsPermission, .unavailable: return true
        case .requestingPermission, .listening, .coachSpeaking: return false
        }
    }

    private var micChip: (title: String, icon: String, tint: Color) {
        if state.isMicMuted {
            return ("Voice commands off", "mic.slash.fill", CameraGlass.danger)
        }
        switch state.micStatus {
        case .listening:
            return ("Listening · say “pause”", "circle.fill", CameraGlass.success)
        case .coachSpeaking:
            return ("Coach speaking", "circle.fill", CameraGlass.success)
        case .paused:
            return ("Voice commands paused", "circle.fill", CameraGlass.warning)
        case .requestingPermission:
            return ("Waiting for permission", "circle.fill", CameraGlass.warning)
        case .needsPermission:
            return ("Permission needed", "circle.fill", CameraGlass.danger)
        case .unavailable:
            return ("Voice commands unavailable", "circle.fill", CameraGlass.danger)
        case .off, .muted:
            return ("Voice commands off", "circle.fill", CameraGlass.danger)
        }
    }

    /// The cards are drawn over the side toolbar, so it goes while one is open. Voice commands keep working.
    private var hidesToolbar: Bool { questionCardIsOpen || state.tooHardOfferIsOpen }

    var body: some View {
        GeometryReader { geometry in
            let slots = layout.slots(in: geometry.size)
            let stage = layout.regions(in: geometry.size).stage
            ZStack {
                cameraScrims(stage: stage)

                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { toolbarVisibility.interact() }

                // A split and a book give every element a place of its own; the other shapes keep them in the flow.
                if let slots {
                    slottedControls(slots, in: geometry.size)
                } else {
                    VStack(spacing: 0) {
                        topGroup(in: geometry.size)
                        Spacer(minLength: 0)
                        if layout.slimBar {
                            slimBottomGroup
                        } else {
                            bottomGroup
                        }
                    }
                    .padding(.top, layout.topInset)
                    // The top row is wider than a closed screen or a split, and would widen the stack the dock's
                    // column is positioned in.
                    .frame(width: layout.kind == .dock ? geometry.size.width : nil)
                }

                // The side toolbar, and the strip's column where there is one. A split's row holds them all.
                if slots == nil || layout.column != nil {
                    dockColumn(in: geometry.size)
                }

                // Only while a set is under way; the offer's card takes its place once it is open.
                if state.showsTooHardButton {
                    let place = layout.tooHardPlacement(in: geometry.size)
                    tooHardButton
                        .frame(width: place.frame?.width, height: place.frame?.height, alignment: .leading)
                        .padding(place.padding)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: place.alignment)
                        .offset(place.offset)
                }

                if state.visual.isRepFlashing {
                    repFlashOverlay
                        .placed(in: stage)
                        // Opacity, not blur: the flash sits over the live preview for a fraction of a second.
                        .transition(.opacity)
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: state.visual.isRepFlashing)
                }

                edgeGlow(stage: stage)
                let _ = DesignAudit.publish("camera", layout, enabled: designAuditEnabled)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .overlayPreferenceValue(WorkoutFanAnchors.self) { anchors in
                fanLayer(anchors)
            }
            .preference(key: WorkoutFanIsOpen.self, value: isFanOpen)
            // A fold or a turn, a new card or screen, and nothing left to offer each close the fan. A fold can also replace
            // the title that the Camera view choices open from, so they close with it.
            .onChange(of: layout) { _, _ in
                closeFan()
                showingCameraViewPicker = false
            }
            .onChange(of: geometry.size) { _, _ in closeFan() }
            .onChange(of: overlaysInFront) { old, new in
                if !new.isSubset(of: old) { closeFan() }
            }
            .onChange(of: fanChoices, initial: true) { _, choices in
                offeredNow = choices
                if choices.isEmpty { closeFan() }
            }
            .task(id: FanWait(isOpen: isFanOpen, assistiveChanges: assistiveChanges)) {
                guard isFanOpen, !fanWaitsForAChoice else { return }
                do { try await ActiveSleep.sleep(seconds: Self.fanSeconds) } catch { return }
                if !fanWaitsForAChoice { closeFan() }
            }
            // The view the layout was made for: its regions and slots are relative to this.
            .designAnchor("camera.container", role: .container)
            .environment(\.colorScheme, .light)
            .sheet(isPresented: $confirmingEnd) {
                EndWorkoutConfirmationSheet(
                    message: endNotice,
                    onEndWorkout: {
                        confirmingEnd = false
                        sendControl(.endWorkout)
                    },
                    onKeepGoing: { confirmingEnd = false }
                )
                .presentationDetents([.height(380), .large])
                .fullWidthSheet(background: RePhaseColors.porcelain, cornerRadius: 32, showsGrabber: false)
            }
            .onAppear { toolbarVisibility.onAppear() }
            // An open fan holds the side toolbar, whose button it opens from.
            .onChange(of: hidesToolbar || isFanOpen, initial: true) { _, held in toolbarVisibility.setSuspended(held) }
            .onDisappear { toolbarVisibility.disappear() }
            .onReceive(NotificationCenter.default.publisher(for: UIAccessibility.voiceOverStatusDidChangeNotification)) { _ in
                toolbarVisibility.voiceOverStatusChanged()
                assistiveChanges += 1
            }
            .onReceive(NotificationCenter.default.publisher(for: UIAccessibility.switchControlStatusDidChangeNotification)) { _ in
                assistiveChanges += 1
            }
        }
    }

    /// A split and a book frame only the stage, so the control half stays a calm surface.
    @ViewBuilder private func edgeGlow(stage: CGRect) -> some View {
        let glow = EdgeGlow(tint: state.visual.isRepFlashing ? ColorTokens.palette(for: .dark).success : colors.tint,
                            glow: state.visual.isRepFlashing ? Color(hex: 0x3CDC96, alpha: 0.55) : colors.glow)
        if layout.placesElements {
            glow.placed(in: stage)
        } else if layout.stageBehindClock {
            // Behind the clock too, and down to the window's bottom edge as before.
            glow.placed(in: CGRect(x: stage.minX, y: stage.minY, width: stage.width,
                                   height: stage.height + layout.insets.bottom))
        } else {
            glow
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .ignoresSafeArea(edges: .all)
        }
    }

    /// Darkens the camera only where text needs it. A split and a book darken the top of the stage, behind the clock.
    @ViewBuilder private func cameraScrims(stage: CGRect) -> some View {
        if layout.placesElements {
            scrimStack
                .placed(in: stage)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        } else {
            scrimStack
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private var scrimStack: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                LinearGradient(colors: [Color(hex: 0x0A0810, alpha: 0.8), .clear],
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: min(layout.topScrimHeight, geometry.size.height))
                Spacer(minLength: 0)
                LinearGradient(colors: [.clear, Color(hex: 0x0A0810, alpha: 0.92)],
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: min(layout.bottomScrimHeight, geometry.size.height))
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
    }

    private func topGroup(in size: CGSize) -> some View {
        VStack(spacing: 0) {
            topBar

            chipsRow
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.horizontal, 16)
                .padding(.top, 10)

            if let heardPhrase = state.heardPhrase {
                heardChip(heardPhrase)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
            }

            if state.presentation.instructionText != nil {
                cuePill
                    .padding(.top, 13)
                    .frame(maxWidth: .infinity)
            }
        }
        .background(GeometryReader { proxy in
            Color.clear.preference(key: WorkoutHUDRects.self,
                                   value: [proxy.frame(in: .named(WorkoutCoachView.coordinateSpace))])
        })
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: state.heardPhrase)
    }

    /// The REC and Listening chips.
    private var chipsRow: some View {
        let chip = micChip
        return HStack(spacing: 6) {
            if let recording = state.recording {
                recordingChip(recording)
            }
            cameraMicChip(title: chip.title, icon: chip.icon, tint: chip.tint)
                .designAnchor("camera.micChip")
        }
    }

    private func heardChip(_ phrase: String) -> some View {
        StatusChip(title: "Heard: “\(phrase)”", icon: "waveform", tint: CameraGlass.ink)
            // Opacity, not blur: this sits over the live preview.
            .transition(.opacity)
            .accessibilityLabel("Heard \(phrase)")
    }

    /// The coaching cue, on the camera.
    @ViewBuilder private var cuePill: some View {
        if let instruction = state.presentation.instructionText {
            HUDPill(icon: state.presentation.pillIcon,
                    message: instruction,
                    tint: CameraGlass.tint(for: state.visual.primary),
                    isTall: state.visual.primary == .ready,
                    horizontalPadding: [.lost, .tilt].contains(state.visual.primary) ? 18.1 : 17.4)
                .designAnchor("camera.statePill", role: .text)
                .accessibilityLabel("\(state.presentation.pillLabel). \(instruction)")
                .fixedSize(horizontal: state.visual.primary != .ready, vertical: true)
        }
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            // A dock's strip takes these three; the bar keeps their room, so the title stays where it was.
            if layout.kind == .dock {
                Color.clear.frame(width: 44, height: 44).allowsHitTesting(false)
                titleArea
                Color.clear.frame(width: 96, height: 44).allowsHitTesting(false)
            } else {
                closeButton
                titleArea
                speakerButton
                micButton
            }
        }
        .frame(height: 44)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
    }

    /// The edge toolbar and, where a strip holds them, Close, sound and mic above it. A strip is a side of the
    /// hardware, and `position` mirrors in a right-to-left language, so its column is placed left-to-right.
    private func dockColumn(in size: CGSize) -> some View {
        ZStack {
            stripTopControls(in: size)

            // A book's cards open beside the strip, not over it, so its column stays.
            if !hidesToolbar || layout.placesElements {
                EdgeToolbar(isVisible: toolbarVisibility.isVisible || layout.pinsToolbar,
                            nextSet: nextSetButton,
                            isFanOpen: isFanOpen,
                            onAction: sendControl,
                            onReveal: { toolbarVisibility.interact() })
                    .environment(\.layoutDirection, layoutDirection)
                    .designAnchor("camera.toolbar", role: .other)
                    .position(layout.toolbarCenter(in: size,
                                                    isVisible: toolbarVisibility.isVisible || layout.pinsToolbar))
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: toolbarVisibility.isVisible)
            }
        }
        .environment(\.layoutDirection, layout.column != nil ? .leftToRight : layoutDirection)
    }

    // MARK: The skip button's fan

    private var fanChoices: [WorkoutCameraControl] {
        WorkoutCameraControl.fanChoices(canAdvanceSet: state.presentation.canAdvanceSet,
                                        isFollowingPlan: state.isFollowingPlan,
                                        exerciseCount: state.exerciseOptions.count,
                                        isSetInProgress: state.presentation.isSetInProgress)
    }

    private var overlaysInFront: Set<String> {
        var open = openOverlays
        if questionCardIsOpen { open.insert("question") }
        if state.tooHardOfferIsOpen { open.insert("tooHard") }
        if state.visual.showsExerciseChooser { open.insert("chooser") }
        if confirmingEnd { open.insert("end") }
        if showingCameraViewPicker { open.insert("cameraView") }
        return open
    }

    /// What the timer of an open fan starts over for.
    private struct FanWait: Equatable {
        let isOpen: Bool
        let assistiveChanges: Int
    }

    /// Moving through the rows with VoiceOver or Switch Control takes longer than the fan's timer allows.
    private var fanWaitsForAChoice: Bool { isVoiceOverRunning() || isSwitchControlRunning() }

    private var nextSetButton: NextSetButton {
        NextSetButton(isEnabled: !fanChoices.isEmpty, isExpanded: isFanOpen, focus: $fanFocus, onToggle: {
            if isFanOpen {
                closeFan(returningFocus: true)
            } else {
                toolbarVisibility.interact()
                isFanOpen = true
            }
        }, onEscape: { closeFan(returningFocus: true) })
    }

    private func closeFan(returningFocus: Bool = false) {
        guard isFanOpen else { return }
        isFanOpen = false
        if returningFocus { fanFocus = .button }
    }

    @ViewBuilder private func fanLayer(_ anchors: [WorkoutFanAnchors.Part: Anchor<CGRect>]) -> some View {
        GeometryReader { screen in
            if isFanOpen, !fanChoices.isEmpty, let anchor = anchors[.button] {
                let button = screen[anchor]
                let window = CGRect(origin: CGPoint(x: -layout.insets.leading, y: -layout.insets.top),
                                    size: layout.windowSize(for: screen.size))
                // Its own view, whole from the first frame: inside the growing card it would leave the buttons far from
                // the card open to a quick tap.
                WorkoutFanDismissLayer(button: button, window: window) { closeFan(returningFocus: true) }
                    .transition(.identity)
                WorkoutFan(choices: fanChoices,
                           button: button,
                           placement: layout.fanPlacement(button: button, pause: anchors[.pause].map { screen[$0] },
                                                          title: anchors[.title].map { screen[$0] },
                                                          in: screen.size),
                           contentDirection: layoutDirection,
                           focus: $fanFocus,
                           onChoose: { choice in
                               // Once, and only what still applies: the card can be tapped while it fades out, and
                               // the set may have moved on under the finger.
                               guard isFanOpen, offeredNow.contains(choice) else { return }
                               TapButton<EmptyView>.fire(cue: .menuSelect, play: { playCue($0) }) {
                                   closeFan(returningFocus: true)
                                   sendControl(choice)
                               }
                           },
                           onClose: { closeFan(returningFocus: true) })
                    // The card grows out of the button's side of itself, in one piece.
                    .transition(reduceMotion ? .opacity
                                : .scale(scale: 0.3, anchor: UnitPoint(x: button.midX / screen.size.width,
                                                                       y: button.midY / screen.size.height))
                                    .combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.18), value: isFanOpen)
        // The frames are the screen's own, which `position` and `offset` would mirror right to left.
        .environment(\.layoutDirection, .leftToRight)
    }

    /// Close, sound and mic at their places in the strip, on a layout that has one.
    @ViewBuilder private func stripTopControls(in size: CGSize) -> some View {
        if let close = layout.dockedControlCenter(.close, in: size),
           let speaker = layout.dockedControlCenter(.speaker, in: size),
           let mic = layout.dockedControlCenter(.microphone, in: size) {
            closeButton.environment(\.layoutDirection, layoutDirection).position(close)
            speakerButton.environment(\.layoutDirection, layoutDirection).position(speaker)
            micButton.environment(\.layoutDirection, layoutDirection).position(mic)
        }
    }

    private var closeButton: some View {
        HUDIconButton(icon: "close",
                      label: "End workout",
                      iconSize: 24,
                      accessibilityIdentifier: "closeWorkoutButton",
                      cue: .menuBack) {
            toolbarVisibility.interact()
            confirmingEnd = true
        }
        .fadedByFan(isFanOpen)
        .designAnchor("camera.close", role: .control)
    }

    private var speakerButton: some View {
        HUDIconButton(icon: state.isCoachMuted ? "volume_off" : "volume_up",
                      label: state.isCoachMuted ? "Coach voice muted" : "Coach voice on",
                      isOff: state.isCoachMuted,
                      accessibilityIdentifier: "workoutCoachVoiceButton") {
            sendControl(.coachMute)
        }
        .fadedByFan(isFanOpen)
        .designAnchor("camera.speaker", role: .control)
    }

    private var micButton: some View {
        HUDIconButton(icon: microphoneIsOff ? "mic_off" : "mic",
                      label: microphoneIsOff ? "Voice commands off" : "Listening for voice commands",
                      isOff: microphoneIsOff,
                      accessibilityHint: "Mutes voice commands. Touch and hold for Voice Commands.",
                      accessibilityIdentifier: "workoutMicrophoneButton") {
            sendControl(.microphone)
        }
        .contextMenu {
            Button { sendControl(.voiceCommands) } label: {
                Label("Voice Commands", systemImage: "text.bubble")
            }
            if state.isMicMuted {
                Button { onIntent(.setMicrophoneMuted(false)); toolbarVisibility.interact() } label: {
                    Label("Unmute Microphone", systemImage: "mic")
                }
            } else if !microphoneIsOff {
                Button { onIntent(.setMicrophoneMuted(true)); toolbarVisibility.interact() } label: {
                    Label("Mute Microphone", systemImage: "mic.slash")
                }
            }
        }
        .fadedByFan(isFanOpen)
        .designAnchor("camera.mic", role: .control)
    }

    private var titleArea: some View {
        Group {
            if state.exercise?.hasViewChoice == true {
                TapButton(action: {
                    toolbarVisibility.interact()
                    showingCameraViewPicker = true
                }) {
                    titleLabel
                }
                .buttonStyle(.tap(.control))
                .designAnchor("camera.viewPicker", role: .control)
                .accessibilityAction(named: Text("Change camera view")) {
                    showingCameraViewPicker = true
                }
            } else {
                titleLabel
            }
        }
        .anchorPreference(key: WorkoutFanAnchors.self, value: .bounds) { [.title: $0] }
        .confirmationDialog("Camera view", isPresented: $showingCameraViewPicker, titleVisibility: .visible) {
            cameraViewChoice("Auto", preference: .auto)
            cameraViewChoice("Front", preference: .locked(.facing))
            cameraViewChoice("Side-on", preference: .locked(.sideOn))
        } message: {
            Text("Choose how the camera should track this exercise.")
        }
    }

    private var titleLabel: some View {
        VStack(spacing: 1) {
            Text(state.exercise?.displayName ?? "Workout Coach")
                .font(.system(size: 16, weight: .heavy, design: .rounded))
                .foregroundStyle(CameraGlass.ink)
                .lineLimit(1)
                // A long name shrinks to the box rather than losing its end.
                .minimumScaleFactor(0.7)
                .frame(width: 202)
                .designAnchor("camera.title", role: .text,
                              reference: Text(state.exercise?.displayName ?? "Workout Coach")
                                  .font(.system(size: 16, weight: .heavy, design: .rounded)),
                              singleLine: true, minimumScale: 0.7)

            if let subtitle = state.presentation.subtitle {
                Text(subtitle)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(CameraGlass.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(width: 202)
            }
        }
        .frame(width: layout.titleBox.width, height: layout.titleBox.height)
        .cameraGlass(in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func cameraViewChoice(_ title: String, preference: ExerciseViewPreference) -> some View {
        Button {
            guard state.exercise?.hasViewChoice == true else { return }
            toolbarVisibility.interact()
            onIntent(.setCameraView(preference))
        } label: {
            if state.exercise?.viewPreference == preference {
                Label(title, systemImage: "checkmark")
            } else {
                Text(title)
            }
        }
    }

    /// Large and labelled, for a user mid-set. Tapping it flags the item and opens the offer; the set keeps going.
    private var tooHardButton: some View {
        TapButton(action: {
            toolbarVisibility.interact()
            onIntent(.tooHard)
        }) {
            Label("Too hard?", systemImage: "hand.raised.fill")
                .font(.system(size: 17, weight: .black, design: .rounded))
                .foregroundStyle(CameraGlass.ink)
                .lineLimit(1)
                .padding(.horizontal, 18)
                .frame(minHeight: 52)
                .background(CameraGlass.fill, in: Capsule())
                .overlay(Capsule().strokeBorder(CameraGlass.warning, lineWidth: 2))
                .contentShape(Capsule())
        }
        .buttonStyle(.tap(.control))
        .accessibilityLabel("Too hard?")
        .accessibilityHint("Tells the coach this is too hard. The set keeps going unless you choose an option.")
        .accessibilityIdentifier("tooHardButton")
        .designAnchor("camera.tooHard", role: .control)
        .background(GeometryReader { proxy in
            Color.clear.preference(key: WorkoutHUDRects.self,
                                   value: [proxy.frame(in: .named(WorkoutCoachView.coordinateSpace))])
        })
    }

    /// Developer builds only: shows that the session is being recorded; tapping it marks this moment.
    private func recordingChip(_ recording: WorkoutRecordingHUD) -> some View {
        TapButton(action: {
            toolbarVisibility.interact()
            onIntent(.dropMarker)
        }) {
            cameraMicChip(title: recording.confirmation ?? (recording.markerCount > 0 ? "REC · \(recording.markerCount)" : "REC"),
                          icon: recording.confirmation == nil ? "record.circle" : "checkmark.circle.fill",
                          tint: recording.confirmation == nil ? CameraGlass.danger : CameraGlass.success)
        }
        .buttonStyle(.tap(.icon))
        .accessibilityLabel(recording.confirmation ?? "Recording. Mark this moment")
        .accessibilityIdentifier("workoutRecordingChip")
        .designAnchor("camera.recording", role: .control)
    }

    private func cameraMicChip(title: String, icon: String, tint: Color) -> some View {
        HStack(spacing: Metrics.Spacing.xSmall) {
            Image(systemName: icon)
                .font(.system(size: 8, weight: .bold, design: .rounded))
            Text(title)
                .font(.system(size: 12, weight: .heavy, design: .rounded))
                .lineLimit(1)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 9.5)
        .padding(.vertical, 4)
        .frame(minHeight: Metrics.Size.statusChip)
        .cameraGlass(in: Capsule())
        .accessibilityElement(children: .combine)
    }

    private var bottomGroup: some View {
        VStack(spacing: 0) {
            if state.showsMeasurements {
                measurementsRow
                    .padding(.bottom, 4)
            }

            HStack(alignment: .top, spacing: 8) {
                RepCounter(stateLabel: state.presentation.pillLabel,
                           count: state.presentation.counterText,
                           target: state.presentation.counterTargetText,
                           tint: CameraGlass.tint(for: state.visual.primary),
                           repEventCount: state.presentation.repEventCount,
                           isResting: state.presentation.restCountdownText != nil)
                Spacer(minLength: 0)
                primaryButton
                    .padding(.top, state.presentation.restCountdownText == nil ? 24 : 16.5)
            }
            .frame(height: state.presentation.restCountdownText == nil ? 124 : 116.5, alignment: .top)

            ProgressBar(progress: state.presentation.progressValue,
                        gradient: primaryGradient)
                .frame(height: Metrics.Size.progressBar)
                .designAnchor("camera.progressBar")

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(state.presentation.setSummary ?? "")
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .foregroundStyle(CameraGlass.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                if let exercise = state.exercise, exercise.countsArmsIndependently {
                    Text("L \(state.sideReps[.left] ?? 0) · R \(state.sideReps[.right] ?? 0)")
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(CameraGlass.secondary)
                        .lineLimit(1)
                }
                if let exercise = state.exercise,
                   let weight = state.currentWeights[exercise.id] {
                    Label(weight.label, systemImage: exercise.equipment == .band ? "lasso" : "scalemass")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(CameraGlass.secondary)
                        .lineLimit(1)
                        .accessibilityLabel("Weight \(weight.spokenLabel)")
                }
                Spacer(minLength: 0)
                if let nextLine = state.presentation.nextLine {
                    Text(nextLine)
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(CameraGlass.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                        .multilineTextAlignment(.trailing)
                }
            }
            .padding(.top, 8)
            .frame(height: 18, alignment: .center)
        }
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity)
        .frame(height: state.presentation.restCountdownText == nil ? 166 : 158.5, alignment: .top)
        .designAnchor("camera.setSummary")
        .padding(.horizontal, 20)
        .padding(.bottom, 6)
        // One panel behind the counter, progress bar and set line. It reaches past them without moving them.
        .background {
            Color.clear
                .cameraGlass(in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .padding(.horizontal, 8)
                .padding(.top, -8)
        }
        .background(GeometryReader { proxy in
            Color.clear.preference(key: WorkoutHUDRects.self,
                                   value: [proxy.frame(in: .named(WorkoutCoachView.coordinateSpace))])
        })
        // After the panel and the rect, so both end before the toolbar column instead of stretching under it.
        .padding(.trailing, layout.repCardTrailingReserve)
    }

    // MARK: Split and book

    private var isResting: Bool { state.presentation.restCountdownText != nil }

    /// Every element in a place of its own: the cue on the camera, the rest on the control half.
    private func slottedControls(_ slots: WorkoutHUDLayout.Slots, in size: CGSize) -> some View {
        let isSplit = layout.kind == .split
        return ZStack(alignment: .topLeading) {
            cuePill
                // Measured before it is placed: `placed` fills the screen, and tips must avoid only the pill.
                .background(GeometryReader { proxy in
                    Color.clear.preference(key: WorkoutHUDRects.self,
                                           value: state.presentation.instructionText == nil
                                               ? [] : [proxy.frame(in: .named(WorkoutCoachView.coordinateSpace))])
                })
                .placed(in: slots.cue, alignment: .top)

            titleArea
                .placed(in: slots.title)

            VStack(alignment: isSplit ? .trailing : .leading, spacing: 6) {
                chipsRow
                if let heardPhrase = state.heardPhrase {
                    heardChip(heardPhrase)
                }
            }
            .placed(in: slots.chips, alignment: isSplit ? .topTrailing : .topLeading)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: state.heardPhrase)

            if state.showsMeasurements {
                measurementsRow
                    .placed(in: slots.measurements, alignment: .bottomLeading)
            }

            slottedCount
                .designAnchor("camera.setSummary")
                .placed(in: slots.count, alignment: .leading)

            primaryButton
                .placed(in: slots.pause)

            ProgressBar(progress: state.presentation.progressValue, gradient: primaryGradient,
                        track: WorkoutHUDLayout.lightTrack)
                .designAnchor("camera.progressBar")
                .placed(in: slots.progress)

            setLine(showsNext: true, onBlack: true)
                .designAnchor("camera.setLine", role: .text)
                .placed(in: slots.setLine, alignment: isSplit ? .center : .bottomLeading)

            // A book with a side strip keeps its buttons there, as the same screen does when flat.
            if layout.column == nil {
                controlButtons(slots)
                    .designAnchor("camera.controlStrip")
                    .placed(in: slots.buttons)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// The count the room can read from across it: huge digits that shrink to fit, never truncate. Near-white, since
    /// it sits on the bare black half.
    private var slottedCount: some View {
        let size = layout.countFontSize
        let label = WorkoutHUDLayout.lightSecondaryText
        let digits = Text(state.presentation.counterText)
            .font(.system(size: size, weight: .heavy, design: .rounded))
            .foregroundStyle(WorkoutHUDLayout.lightText)
        let target = Text(state.presentation.counterTargetText.map { " " + $0 } ?? "")
            .font(.system(size: size * 0.3, weight: .bold, design: .rounded))
            .foregroundStyle(label)
        return VStack(alignment: .leading, spacing: 0) {
            Text(state.presentation.pillLabel.uppercased())
                .font(.system(size: 14, weight: .heavy, design: .rounded))
                .tracking(1)
                .foregroundStyle(label)
                .lineLimit(1)
                .designAnchor("camera.stateLabel")
            (digits + target)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.2)
                .contentTransition(.numericText())
                .designAnchor("camera.repCount", role: .text,
                              reference: (digits + target).monospacedDigit(), singleLine: true, minimumScale: 0.2)
                .accessibilityLabel(isResting ? "Rest countdown \(state.presentation.counterText)"
                                              : "\(state.presentation.counterText) reps")
        }
        .accessibilityElement(children: .combine)
    }

    /// The set, the side counts and the weight, and the next exercise. `onBlack` swaps the glass panel's ink for
    /// near-white text. A row that doesn't fit stacks instead of truncating.
    @ViewBuilder private func setLine(showsNext: Bool, onBlack: Bool = false) -> some View {
        let primary = onBlack ? WorkoutHUDLayout.lightText : CameraGlass.ink
        let secondary = onBlack ? WorkoutHUDLayout.lightSecondaryText : CameraGlass.secondary
        if onBlack {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    setLineParts(primary: primary, secondary: secondary, showsNext: showsNext, fixed: true)
                }
                // The last choice always shows, so its lines shrink to the width instead of running past it.
                VStack(alignment: .leading, spacing: 2) {
                    setSummaryText(primary, fixed: false, scale: 0.55)
                    HStack(spacing: 8) { sideAndWeightParts(secondary) }
                    nextLineText(secondary, showsNext: showsNext, fixed: false, scale: 0.55)
                }
            }
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                setLineParts(primary: primary, secondary: secondary, showsNext: showsNext, fixed: false)
            }
        }
    }

    @ViewBuilder private func setLineParts(primary: Color, secondary: Color, showsNext: Bool, fixed: Bool) -> some View {
        setSummaryText(primary, fixed: fixed, scale: 0.72)
        sideAndWeightParts(secondary)
        if !fixed { Spacer(minLength: 0) }
        nextLineText(secondary, showsNext: showsNext, fixed: fixed, scale: 0.65)
    }

    private func setSummaryText(_ color: Color, fixed: Bool, scale: CGFloat) -> some View {
        Text(state.presentation.setSummary ?? "")
            .font(.system(size: 13, weight: .heavy, design: .rounded))
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(fixed ? 1 : scale)
            .fixedSize(horizontal: fixed, vertical: false)
            .designAnchor("camera.setLine.summary", role: .text,
                          reference: Text(state.presentation.setSummary ?? "")
                              .font(.system(size: 13, weight: .heavy, design: .rounded)),
                          singleLine: true, minimumScale: fixed ? 1 : scale)
    }

    @ViewBuilder private func sideAndWeightParts(_ secondary: Color) -> some View {
        if let exercise = state.exercise, exercise.countsArmsIndependently {
            Text("L \(state.sideReps[.left] ?? 0) · R \(state.sideReps[.right] ?? 0)")
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundStyle(secondary)
                .lineLimit(1)
        }
        if let exercise = state.exercise,
           let weight = state.currentWeights[exercise.id] {
            Label(weight.label, systemImage: exercise.equipment == .band ? "lasso" : "scalemass")
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(secondary)
                .lineLimit(1)
                .accessibilityLabel("Weight \(weight.spokenLabel)")
        }
    }

    @ViewBuilder private func nextLineText(_ secondary: Color, showsNext: Bool, fixed: Bool, scale: CGFloat) -> some View {
        if showsNext, let nextLine = state.presentation.nextLine {
            Text(nextLine)
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .foregroundStyle(secondary)
                .lineLimit(1)
                .minimumScaleFactor(fixed ? 1 : scale)
                .fixedSize(horizontal: fixed, vertical: false)
                .multilineTextAlignment(.trailing)
                .designAnchor("camera.setLine.next", role: .text,
                              reference: Text(nextLine).font(.system(size: 13, weight: .heavy, design: .rounded)),
                              singleLine: true, minimumScale: fixed ? 1 : scale)
        }
    }

    /// The buttons spread along their slot, for a split, or a book without a strip.
    private func controlButtons(_ slots: WorkoutHUDLayout.Slots) -> some View {
        let controls = WorkoutHUDLayout.Control.allCases
        let button = WorkoutHUDLayout.controlButton
        let horizontal = slots.buttonsAxis == .horizontal
        // Evenly spread along the slot, the first and last flush with its ends.
        return GeometryReader { box in
            let length = horizontal ? box.size.width : box.size.height
            let pitch = (length - button) / CGFloat(controls.count - 1)
            ForEach(controls, id: \.self) { control in
                let along = button / 2 + pitch * CGFloat(control.rawValue)
                rowButton(control)
                    .position(x: horizontal ? along : box.size.width / 2,
                              y: horizontal ? box.size.height / 2 : along)
            }
        }
    }

    @ViewBuilder private func rowButton(_ control: WorkoutHUDLayout.Control) -> some View {
        switch control {
        case .close: closeButton
        case .speaker: speakerButton
        case .microphone: micButton
        case .exerciseGuide:
            toolbarButton("menu_book", label: "Exercise guide", control: .exerciseGuide).fadedByFan(isFanOpen)
        case .nextSet: nextSetButton
        }
    }

    private func toolbarButton(_ icon: String, label: String, control: WorkoutCameraControl) -> some View {
        HUDIconButton(icon: icon,
                      label: label,
                      accessibilityIdentifier: "workoutToolbar.\(label.lowercased().replacingOccurrences(of: " ", with: "_"))") {
            sendControl(control)
        }
        .designAnchor("camera.tool.\(control)", role: .control)
    }

    // MARK: Slim bar

    /// One row at the bottom: the count and its target, a thin progress bar and Pause. The set and next-exercise
    /// lines join it only while resting.
    private var slimBottomGroup: some View {
        VStack(spacing: 0) {
            if state.showsMeasurements {
                measurementsRow
                    .padding(.bottom, 4)
            }

            VStack(spacing: 6) {
                HStack(spacing: 14) {
                    slimCount
                        .environment(\.layoutDirection, layoutDirection)
                    ProgressBar(progress: state.presentation.progressValue, gradient: primaryGradient)
                        .frame(height: Metrics.Size.progressBar)
                        .designAnchor("camera.progressBar")
                        .environment(\.layoutDirection, layoutDirection)
                    primaryButton
                        .environment(\.layoutDirection, layoutDirection)
                }
                // With the strip on the left, Pause stands on that side.
                .environment(\.layoutDirection, layout.isMirrored ? .rightToLeft : layoutDirection)
                if isResting {
                    setLine(showsNext: true)
                        .frame(height: WorkoutHUDLayout.setLineHeight)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .designAnchor("camera.setSummary")
            .cameraGlass(in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .background(GeometryReader { proxy in
                Color.clear.preference(key: WorkoutHUDRects.self,
                                       value: [proxy.frame(in: .named(WorkoutCoachView.coordinateSpace))])
            })
        }
        .padding(.horizontal, 20)
        .padding(.bottom, WorkoutHUDLayout.slimBarBottomPadding)
    }

    private var slimCount: some View {
        let size = layout.slimCountSize
        // A tent's digits leave no room for a second line, so the side counts stand beside them.
        let stack = layout.isTent ? AnyLayout(HStackLayout(alignment: .lastTextBaseline, spacing: 8))
                                  : AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
        return stack {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(state.presentation.counterText)
                    .font(.system(size: size, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(CameraGlass.ink)
                    .contentTransition(.numericText())
                    .designAnchor("camera.repCount", role: .text,
                                  reference: Text(state.presentation.counterText)
                                      .font(.system(size: size, weight: .heavy, design: .rounded))
                                      .monospacedDigit(),
                                  singleLine: true, minimumScale: 0.7)
                    .accessibilityLabel(isResting ? "Rest countdown \(state.presentation.counterText)"
                                                  : "\(state.presentation.counterText) reps")
                if let target = state.presentation.counterTargetText {
                    Text(target)
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundStyle(CameraGlass.secondary)
                        .accessibilityHidden(true)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            if !isResting, let exercise = state.exercise, exercise.countsArmsIndependently {
                Text("L \(state.sideReps[.left] ?? 0) · R \(state.sideReps[.right] ?? 0)")
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(CameraGlass.secondary)
                    .lineLimit(1)
            }
        }
        .fixedSize(horizontal: true, vertical: layout.isTent)
        // A tent's line box is taller than the row and reaches into the bar's padding, so the bar keeps its height.
        .frame(height: layout.isTent ? WorkoutHUDLayout.slimPrimarySize : nil)
        .accessibilityElement(children: .combine)
    }

    private var primaryButton: some View {
        TapButton(action: { sendControl(.primary) }) {
            Image(material: state.presentation.primaryActionIcon ?? "check_circle")
                .font(.system(size: 30, weight: .heavy, design: .rounded))
                .foregroundStyle(CameraGlass.ink)
                .frame(width: layout.primarySize, height: layout.primarySize)
                .background(CameraGlass.fill, in: Circle())
                .overlay(Circle().strokeBorder(primaryGradient, lineWidth: 4))
                .shadow(color: colors.glow, radius: 14)
                .contentShape(Circle())
        }
        .buttonStyle(.tap(.icon))
        .disabled(state.presentation.primaryAction == nil)
        .accessibilityLabel(state.presentation.primaryActionLabel ?? "Workout complete")
        .accessibilityIdentifier("workoutPrimaryButton")
        .anchorPreference(key: WorkoutFanAnchors.self, value: .bounds) { [.pause: $0] }
        .designAnchor("camera.primary", role: .control)
    }

    private var primaryGradient: LinearGradient {
        switch state.visual.primary {
        case .ready, .active, .paused: return GradientTokens.workoutActive
        case .tip, .tilt: return GradientTokens.workoutAttention
        case .rest: return GradientTokens.rest
        case .lost: return GradientTokens.workoutLost
        case .complete: return GradientTokens.success
        }
    }

    private var measurementsRow: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 12) {
                ForEach(BodySide.allCases, id: \.self) { side in
                    measurement(for: side)
                }
                Spacer(minLength: 0)
                if let exercise = state.exercise,
                   let weight = state.currentWeights[exercise.id] {
                    Label(weight.label, systemImage: exercise.equipment == .band ? "lasso" : "scalemass")
                        .accessibilityLabel("Weight \(weight.spokenLabel)")
                }
            }
            if !state.formReadings.isEmpty {
                Text("Last rep: " + state.formReadings.map { "\($0.label) \($0.value)" }.joined(separator: " · "))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .font(.system(size: 11, weight: .medium, design: .monospaced))
        .foregroundStyle(CameraGlass.secondary)
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .cameraGlass(in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .padding(.horizontal, -6)
        .padding(.vertical, -3)
        .accessibilityElement(children: .combine)
    }

    private func measurement(for side: BodySide) -> Text {
        guard let reading = state.readings[side] else { return Text("\(side.shortLabel) –") }
        let symbol: String
        switch reading.zone {
        case .top: symbol = "arrow.up.circle.fill"
        case .bottom: symbol = "arrow.down.circle.fill"
        case .middle: symbol = "circle.dotted"
        }
        return Text("\(side.shortLabel) \(String(format: "%.2f", reading.signal)) · \(Int(reading.elbowAngle.rounded()))° ")
            + Text(Image(systemName: symbol))
    }

    private var repFlashOverlay: some View {
        VStack(spacing: 5) {
            Image(material: "check_circle")
                .font(.system(size: 36, weight: .heavy, design: .rounded))
                .foregroundStyle(CameraGlass.success)
            Text("Rep counted")
                .font(.system(size: 18, weight: .heavy, design: .rounded))
                .foregroundStyle(CameraGlass.success)
            Text("Nice one!")
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(CameraGlass.ink)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 18)
        .background(CameraGlass.fill, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
            .strokeBorder(ColorTokens.palette(for: .dark).success.opacity(0.8), lineWidth: 2))
        .shadow(color: ColorTokens.palette(for: .dark).success.opacity(0.55), radius: 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Rep counted. Nice one!")
    }

    private func sendControl(_ control: WorkoutCameraControl) {
        toolbarVisibility.interact()
        guard let intent = WorkoutCameraControl.intent(for: control, presentation: state.presentation) else { return }
        onIntent(intent)
    }
}

/// Cancel ("Keep Going") comes first; ending is the second choice.
struct EndWorkoutConfirmationSheet: View {
    let message: String
    let onEndWorkout: () -> Void
    let onKeepGoing: () -> Void

    private var palette: ColorPalette { ColorTokens.palette(for: .light) }

    var body: some View {
        // Scrolls at the largest text sizes, so neither button is cut off.
        ScrollView {
            content
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(RePhaseColors.porcelain)
        .environment(\.colorScheme, .light)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 16) {
            Capsule()
                .fill(CameraGlass.ink.opacity(0.22))
                .frame(width: 40, height: 5)
                .frame(maxWidth: .infinity)
                .padding(.top, 10)

            VStack(alignment: .leading, spacing: 5) {
                Text("End this workout?")
                    .font(Typography.title2)
                    .foregroundStyle(palette.textPrimary)
                Text(message)
                    .font(Typography.body)
                    .foregroundStyle(palette.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("endWorkoutMessage")
            }

            VStack(spacing: 8) {
                TapButton(cue: .menuBack, action: onKeepGoing) {
                    Text("Keep Going")
                        .font(.system(size: 16, weight: .black, design: .rounded))
                        .foregroundStyle(palette.textPrimary)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(CameraGlass.rowFill, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .strokeBorder(palette.borderCard, lineWidth: 1))
                }
                .buttonStyle(.tap(.control))
                .accessibilityIdentifier("keepGoingButton")
                .designAnchor("camera.end.keepGoing")

                TapButton(action: onEndWorkout) {
                    Label("End Workout", systemImage: "flag.checkered")
                        .font(.system(size: 16, weight: .black, design: .rounded))
                        .foregroundStyle(palette.danger)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(palette.danger.opacity(0.12), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .strokeBorder(palette.danger.opacity(0.18), lineWidth: 1))
                }
                .buttonStyle(.tap(.control))
                .accessibilityIdentifier("confirmEndWorkoutButton")
                .designAnchor("camera.end.confirm")
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

/// Top and bottom camera HUD regions which the floating coaching tip avoids.
struct WorkoutHUDRects: SwiftUI.PreferenceKey {
    static var defaultValue: [CGRect] = []

    static func reduce(value: inout [CGRect], nextValue: () -> [CGRect]) {
        value.append(contentsOf: nextValue())
    }
}
