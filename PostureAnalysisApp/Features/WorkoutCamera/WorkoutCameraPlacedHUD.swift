import SwiftUI

/// A split and a book give every element a place of its own.
extension WorkoutCameraScreen {
    /// Every element in a place of its own: the cue on the camera, the rest on the control half.
    func slottedControls(_ slots: WorkoutHUDLayout.Slots, in size: CGSize) -> some View {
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
            toolbarButton("menu_book", label: "Exercise guide", control: .exerciseGuide).fadedBySkipCard(isSkipCardOpen)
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
}
