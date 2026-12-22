import SwiftUI
import UIKit

/// Light glass camera chrome. The preview and its workout overlays remain owned by WorkoutCoachView.
struct WorkoutCameraScreen: View {
    let state: WorkoutHUDViewState
    /// What ending now keeps and loses (`WorkoutEndNotice`).
    let endNotice: String
    let onIntent: (WorkoutIntent) -> Void

    @Environment(\.effectiveReduceMotion) var reduceMotion
    @Environment(\.designAuditEnabled) private var designAuditEnabled
    @Environment(\.layoutDirection) var layoutDirection
    @Environment(\.playCue) var playCue
    /// Where the parts go. A change of window shape moves them; it never rebuilds the screen.
    let layout: WorkoutHUDLayout
    /// An effort or bonus card is over the screen. The "Too hard?" offer is already in `state`.
    private let questionCardIsOpen: Bool
    /// Cards, sheets and screens that the owner draws over this one, by name: a new one closes the skip card.
    private let openOverlays: Set<String>
    private let isVoiceOverRunning: () -> Bool
    private let isSwitchControlRunning: () -> Bool
    @State var isSkipCardOpen: Bool
    @State private var assistiveChanges = 0
    /// What the skip card offers as of the latest update, which a choice made from an older one is held to.
    @State var offeredNow: [WorkoutCameraControl] = []
    @AccessibilityFocusState var skipCardFocus: WorkoutSkipCardFocus?
    /// How long the skip card stays open untouched, in active time.
    static let skipCardSeconds: Double = 6
    private let skipCardWaitSeconds: Double
    @State var toolbarVisibility: EdgeToolbarVisibilityController
    @State var confirmingEnd = false
    @State var showingCameraViewPicker = false

    init(state: WorkoutHUDViewState,
         scheduler: (any Scheduling)? = nil,
         isVoiceOverRunning: @escaping () -> Bool = { UIAccessibility.isVoiceOverRunning },
         isSwitchControlRunning: @escaping () -> Bool = { UIAccessibility.isSwitchControlRunning },
         endNotice: String = "Your finished sets are saved to workout history.",
         layout: WorkoutHUDLayout = .classic,
         questionCardIsOpen: Bool = false,
         openOverlays: Set<String> = [],
         skipCardStartsOpen: Bool = false,
         skipCardWaitSeconds: Double = WorkoutCameraScreen.skipCardSeconds,
         onIntent: @escaping (WorkoutIntent) -> Void) {
        self.skipCardWaitSeconds = skipCardWaitSeconds
        self.state = state
        self.endNotice = endNotice
        self.layout = layout
        self.questionCardIsOpen = questionCardIsOpen
        self.openOverlays = openOverlays
        self.isVoiceOverRunning = isVoiceOverRunning
        self.isSwitchControlRunning = isSwitchControlRunning
        _isSkipCardOpen = State(initialValue: skipCardStartsOpen)
        self.onIntent = onIntent
        _toolbarVisibility = State(initialValue: EdgeToolbarVisibilityController(
            scheduler: scheduler,
            isVoiceOverRunning: isVoiceOverRunning
        ))
    }

    var colors: WorkoutStateColors {
        ColorTokens.workoutColors(for: state.visual)
    }

    /// The cards are drawn over the side toolbar, so it goes while one is open. Voice commands keep working.
    private var hidesToolbar: Bool { questionCardIsOpen || state.tooHardOfferIsOpen }

    private var overlaysInFront: Set<String> {
        var open = openOverlays
        if questionCardIsOpen { open.insert("question") }
        if state.tooHardOfferIsOpen { open.insert("tooHard") }
        if state.visual.showsExerciseChooser { open.insert("chooser") }
        if confirmingEnd { open.insert("end") }
        if showingCameraViewPicker { open.insert("cameraView") }
        return open
    }

    /// What the timer of an open skip card starts over for.
    private struct SkipCardWait: Equatable {
        let isOpen: Bool
        let assistiveChanges: Int
    }

    /// Moving through the rows with VoiceOver or Switch Control takes longer than the card's timer allows.
    private var skipCardWaitsForAChoice: Bool { isVoiceOverRunning() || isSwitchControlRunning() }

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
            .overlayPreferenceValue(WorkoutSkipCardAnchors.self) { anchors in
                skipCardLayer(anchors)
            }
            .preference(key: WorkoutSkipCardIsOpen.self, value: isSkipCardOpen)
            // A fold or a turn, a new card or screen, and nothing left to offer each close the skip card. A fold can also replace
            // the title that the Camera view choices open from, so they close with it.
            .onChange(of: layout) { _, _ in
                closeSkipCard()
                showingCameraViewPicker = false
            }
            .onChange(of: geometry.size) { _, _ in closeSkipCard() }
            .onChange(of: overlaysInFront) { old, new in
                if !new.isSubset(of: old) { closeSkipCard() }
            }
            .onChange(of: skipCardChoices, initial: true) { _, choices in
                offeredNow = choices
                if choices.isEmpty { closeSkipCard() }
            }
            .task(id: SkipCardWait(isOpen: isSkipCardOpen, assistiveChanges: assistiveChanges)) {
                guard isSkipCardOpen, !skipCardWaitsForAChoice else { return }
                do { try await ActiveSleep.sleep(seconds: skipCardWaitSeconds) } catch { return }
                if !skipCardWaitsForAChoice { closeSkipCard() }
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
            // An open skip card holds the side toolbar, whose button it opens from.
            .onChange(of: hidesToolbar || isSkipCardOpen, initial: true) { _, held in
                toolbarVisibility.setSuspended(held)
            }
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

    /// The edge toolbar and, where a strip holds them, Close, sound and mic above it. A strip is a side of the
    /// hardware, and `position` mirrors in a right-to-left language, so its column is placed left-to-right.
    private func dockColumn(in size: CGSize) -> some View {
        ZStack {
            stripTopControls(in: size)

            // A book's cards open beside the strip, not over it, so its column stays.
            if !hidesToolbar || layout.placesElements {
                EdgeToolbar(isVisible: toolbarVisibility.isVisible || layout.pinsToolbar,
                            nextSet: nextSetButton,
                            isSkipCardOpen: isSkipCardOpen,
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

    func sendControl(_ control: WorkoutCameraControl) {
        toolbarVisibility.interact()
        guard let intent = WorkoutCameraControl.intent(for: control, presentation: state.presentation) else { return }
        onIntent(intent)
    }
}
