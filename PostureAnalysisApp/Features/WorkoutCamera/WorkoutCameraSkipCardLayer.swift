import SwiftUI

/// The skip button and the card of choices it opens.
extension WorkoutCameraScreen {
    // MARK: The skip button's card

    var skipCardChoices: [WorkoutCameraControl] {
        WorkoutCameraControl.skipCardChoices(canAdvanceSet: state.presentation.canAdvanceSet,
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

    /// What the timer of an open skip card starts over for.
    struct SkipCardWait: Equatable {
        let isOpen: Bool
        let assistiveChanges: Int
    }

    /// Moving through the rows with VoiceOver or Switch Control takes longer than the card's timer allows.
    var skipCardWaitsForAChoice: Bool { isVoiceOverRunning() || isSwitchControlRunning() }

    var nextSetButton: NextSetButton {
        NextSetButton(isEnabled: !skipCardChoices.isEmpty, isExpanded: isSkipCardOpen, focus: $skipCardFocus,
                      onToggle: {
            if isSkipCardOpen {
                closeSkipCard(returningFocus: true)
            } else {
                toolbarVisibility.interact()
                isSkipCardOpen = true
            }
        }, onEscape: { closeSkipCard(returningFocus: true) })
    }

    func closeSkipCard(returningFocus: Bool = false) {
        guard isSkipCardOpen else { return }
        isSkipCardOpen = false
        if returningFocus { skipCardFocus = .button }
    }

    @ViewBuilder func skipCardLayer(_ anchors: [WorkoutSkipCardAnchors.Part: Anchor<CGRect>]) -> some View {
        GeometryReader { screen in
            if isSkipCardOpen, !skipCardChoices.isEmpty, let anchor = anchors[.button] {
                let button = screen[anchor]
                let window = CGRect(origin: CGPoint(x: -layout.insets.leading, y: -layout.insets.top),
                                    size: layout.windowSize(for: screen.size))
                // Its own view, whole from the first frame: inside the growing card it would leave the buttons far from
                // the card open to a quick tap.
                WorkoutSkipCardDismissLayer(button: button, window: window) { closeSkipCard(returningFocus: true) }
                    .transition(.identity)
                WorkoutSkipCard(choices: skipCardChoices,
                                button: button,
                                placement: layout.skipCardPlacement(button: button,
                                                                    pause: anchors[.pause].map { screen[$0] },
                                                                    title: anchors[.title].map { screen[$0] },
                                                                    in: screen.size),
                                contentDirection: layoutDirection,
                                focus: $skipCardFocus,
                                onChoose: { choice in
                                    // Once, and only what still applies: the card can be tapped while it fades out, and
                                    // the set may have moved on under the finger.
                                    guard isSkipCardOpen, offeredNow.contains(choice) else { return }
                                    TapButton<EmptyView>.fire(cue: .menuSelect, play: { playCue($0) }) {
                                        closeSkipCard(returningFocus: true)
                                        sendControl(choice)
                                    }
                                },
                                onClose: { closeSkipCard(returningFocus: true) })
                    // The card grows out of the button's side of itself, in one piece.
                    .transition(reduceMotion ? .opacity
                                : .scale(scale: 0.3, anchor: UnitPoint(x: button.midX / screen.size.width,
                                                                       y: button.midY / screen.size.height))
                                    .combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.18), value: isSkipCardOpen)
        // The frames are the screen's own, which `position` and `offset` would mirror right to left.
        .environment(\.layoutDirection, .leftToRight)
    }
}
