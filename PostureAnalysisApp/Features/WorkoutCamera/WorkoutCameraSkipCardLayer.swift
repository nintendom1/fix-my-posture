import SwiftUI

/// The skip button and the card of choices it opens.
extension WorkoutCameraScreen {
    // MARK: The skip button's fan

    var fanChoices: [WorkoutCameraControl] {
        WorkoutCameraControl.fanChoices(canAdvanceSet: state.presentation.canAdvanceSet,
                                        isFollowingPlan: state.isFollowingPlan,
                                        exerciseCount: state.exerciseOptions.count,
                                        isSetInProgress: state.presentation.isSetInProgress)
    }

    var overlaysInFront: Set<String> {
        var open = openOverlays
        if questionCardIsOpen { open.insert("question") }
        if state.tooHardOfferIsOpen { open.insert("tooHard") }
        if state.visual.showsExerciseChooser { open.insert("chooser") }
        if confirmingEnd { open.insert("end") }
        if showingCameraViewPicker { open.insert("cameraView") }
        return open
    }

    /// What the timer of an open fan starts over for.
    struct FanWait: Equatable {
        let isOpen: Bool
        let assistiveChanges: Int
    }

    /// Moving through the rows with VoiceOver or Switch Control takes longer than the fan's timer allows.
    var fanWaitsForAChoice: Bool { isVoiceOverRunning() || isSwitchControlRunning() }

    var nextSetButton: NextSetButton {
        NextSetButton(isEnabled: !fanChoices.isEmpty, isExpanded: isFanOpen, focus: $fanFocus, onToggle: {
            if isFanOpen {
                closeFan(returningFocus: true)
            } else {
                toolbarVisibility.interact()
                isFanOpen = true
            }
        }, onEscape: { closeFan(returningFocus: true) })
    }

    func closeFan(returningFocus: Bool = false) {
        guard isFanOpen else { return }
        isFanOpen = false
        if returningFocus { fanFocus = .button }
    }

    @ViewBuilder func fanLayer(_ anchors: [WorkoutFanAnchors.Part: Anchor<CGRect>]) -> some View {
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
}
