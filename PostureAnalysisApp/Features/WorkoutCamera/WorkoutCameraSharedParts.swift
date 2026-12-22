import SwiftUI

/// What both HUDs draw: the buttons, chips, title, cue, set line and measurements.
extension WorkoutCameraScreen {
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

    /// The REC and Listening chips.
    var chipsRow: some View {
        let chip = micChip
        return HStack(spacing: 6) {
            if let recording = state.recording {
                recordingChip(recording)
            }
            cameraMicChip(title: chip.title, icon: chip.icon, tint: chip.tint)
                .designAnchor("camera.micChip")
        }
    }

    func heardChip(_ phrase: String) -> some View {
        StatusChip(title: "Heard: “\(phrase)”", icon: "waveform", tint: CameraGlass.ink)
            // Opacity, not blur: this sits over the live preview.
            .transition(.opacity)
            .accessibilityLabel("Heard \(phrase)")
    }

    /// The coaching cue, on the camera.
    @ViewBuilder var cuePill: some View {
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

    var closeButton: some View {
        HUDIconButton(icon: "close",
                      label: "End workout",
                      iconSize: 24,
                      accessibilityIdentifier: "closeWorkoutButton",
                      cue: .menuBack) {
            toolbarVisibility.interact()
            confirmingEnd = true
        }
        .fadedBySkipCard(isSkipCardOpen)
        .designAnchor("camera.close", role: .control)
    }

    var speakerButton: some View {
        HUDIconButton(icon: state.isCoachMuted ? "volume_off" : "volume_up",
                      label: state.isCoachMuted ? "Coach voice muted" : "Coach voice on",
                      isOff: state.isCoachMuted,
                      accessibilityIdentifier: "workoutCoachVoiceButton") {
            sendControl(.coachMute)
        }
        .fadedBySkipCard(isSkipCardOpen)
        .designAnchor("camera.speaker", role: .control)
    }

    var micButton: some View {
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
        .fadedBySkipCard(isSkipCardOpen)
        .designAnchor("camera.mic", role: .control)
    }

    var titleArea: some View {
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
        .anchorPreference(key: WorkoutSkipCardAnchors.self, value: .bounds) { [.title: $0] }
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
    var tooHardButton: some View {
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

    var isResting: Bool { state.presentation.restCountdownText != nil }

    /// The set, the side counts and the weight, and the next exercise. `onBlack` swaps the glass panel's ink for
    /// near-white text. A row that doesn't fit stacks instead of truncating.
    @ViewBuilder func setLine(showsNext: Bool, onBlack: Bool = false) -> some View {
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

    var primaryButton: some View {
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
        .anchorPreference(key: WorkoutSkipCardAnchors.self, value: .bounds) { [.pause: $0] }
        .designAnchor("camera.primary", role: .control)
    }

    var primaryGradient: LinearGradient {
        switch state.visual.primary {
        case .ready, .active, .paused: return GradientTokens.workoutActive
        case .tip, .tilt: return GradientTokens.workoutAttention
        case .rest: return GradientTokens.rest
        case .lost: return GradientTokens.workoutLost
        case .complete: return GradientTokens.success
        }
    }

    var measurementsRow: some View {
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
}
