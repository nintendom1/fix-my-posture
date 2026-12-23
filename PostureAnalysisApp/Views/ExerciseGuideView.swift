import SwiftUI

/// "How to" sheet: an animated demonstration, steps highlighted in sync, and an optional read-aloud.
struct ExerciseGuideView: View {
    let exercise: ExerciseDefinition
    /// Shows "Start Workout" before the coach has started, "Back to Workout" afterwards.
    let hasStarted: Bool
    let isSpeaking: Bool
    let onReadAloud: (() -> Void)?
    let onStopReading: (() -> Void)?
    let onShowVoiceCommands: (() -> Void)?
    let onDone: () -> Void
    /// The sheet's corner radius and grabber; nil keeps the system's.
    var sheetCornerRadius: CGFloat?
    var sheetShowsGrabber: Bool?

    @Environment(\.effectiveReduceMotion) private var reduceMotion
    @Environment(\.windowShape) private var windowShape
    @ScaledMetric(relativeTo: .headline) private var badgeSize: CGFloat = 28

    private var guide: ExerciseGuide { exercise.guide }
    private var palette: ColorPalette { ColorTokens.palette(for: .light) }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(exercise.displayName)
                            .font(HomeStyle.storyHeading)
                            .foregroundStyle(palette.textPrimary)
                        Text(guide.summary)
                            .font(HomeStyle.body)
                            .foregroundStyle(palette.textSecondary)
                    }

                    if reduceMotion {
                        staticDemonstration
                        steps(activeIndex: nil)
                    } else {
                        TimelineView(.animation(paused: !AppActivity.shared.isActive)) { timeline in
                            let seconds = AppActivity.shared.activeElapsed(
                                since: Date(timeIntervalSinceReferenceDate: 0), at: timeline.date)
                            let sample = guide.motion.sample(at: seconds)
                            VStack(alignment: .leading, spacing: 16) {
                                animatedDemonstration(sample)
                                steps(activeIndex: sample.stepIndex)
                            }
                        }
                    }

                    if let tip = guide.tip {
                        Label(tip, systemImage: "lightbulb")
                            .font(HomeStyle.metadata)
                            .foregroundStyle(palette.warning)
                    }
                    voiceCommandsRow
                    Text("The coach counts reps from the camera's view of your arms. It doesn't judge form or safety.")
                        .font(HomeStyle.metadata)
                        .foregroundStyle(palette.textMuted)
                }
                .padding(20)
            }
            .scrollIndicators(.hidden)

            actionButtons {
                PrimaryButton(title: hasStarted ? "Back to Workout" : "Start Workout",
                              icon: hasStarted ? "arrow.uturn.backward" : "play.fill",
                              variant: .rePhase,
                              action: onDone)
                .accessibilityIdentifier("exerciseGuideDoneButton")

                if let readingAction = isSpeaking ? onStopReading : onReadAloud {
                    CapsuleButton(title: isSpeaking ? "Stop Reading" : "Read Aloud",
                                  icon: isSpeaking ? "stop.fill" : "speaker.wave.2.fill",
                                  tint: palette.tabActive,
                                  appearance: .light,
                                  action: readingAction)
                    .accessibilityIdentifier("exerciseGuideReadAloudButton")
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background {
                palette.backgroundPrimary
                    .ignoresSafeArea()
                    .reachesSheetEdges([.horizontal, .bottom])
            }
        }
        .rePhaseMenuScreen()
        .fullWidthSheet(background: palette.backgroundPrimary, cornerRadius: sheetCornerRadius, showsGrabber: sheetShowsGrabber)
    }

    /// Side by side in a tent (so the figure keeps its room), one above the other everywhere else.
    @ViewBuilder
    private func actionButtons<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        if windowShape == .shortWide {
            HStack(spacing: 10) { content() }
        } else {
            VStack(spacing: 10) { content() }
        }
    }

    private func animatedDemonstration(_ sample: ArmMotionSample) -> some View {
        VStack(spacing: 6) {
            ExerciseDemoFigureView(angles: sample.angles, forearmPlane: guide.motion.forearmPlane, cameraView: exercise.cameraView,
                                   holdsDumbbells: guide.motion.holdsDumbbells, legs: sample.legs,
                                   torsoPitch: guide.motion.torsoPitch, shape: sample.shape,
                                   wallPushUp: guide.motion.wallPushUp, inclinePushUp: guide.motion.inclinePushUp,
                                   floorPushUp: guide.motion.floorPushUp,
                                   seat: guide.motion.chairSeat,
                                   figureBounds: ExerciseDemoFigureView.bounds(for: guide.motion,
                                                                               cameraView: exercise.cameraView))
                .frame(maxWidth: .infinity)
                .frame(height: 240)
            Text(guide.steps.indices.contains(sample.stepIndex) ? guide.steps[sample.stepIndex].title : "")
                .font(HomeStyle.sans(.callout, weight: .medium))
                .foregroundStyle(palette.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(demonstrationLabel)
    }

    /// Reduce Motion: the start and top positions side by side.
    private var staticDemonstration: some View {
        HStack(alignment: .center, spacing: 8) {
            labeledFigure(guide.motion.startSample, title: guide.steps.first?.title ?? "Start")
            Image(systemName: "arrow.right")
                .font(.title2)
                .foregroundStyle(.secondary)
            labeledFigure(guide.motion.topSample, title: "Top")
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(demonstrationLabel)
    }

    private func labeledFigure(_ sample: ArmMotionSample, title: String) -> some View {
        VStack(spacing: 4) {
            ExerciseDemoFigureView(angles: sample.angles, forearmPlane: guide.motion.forearmPlane, cameraView: exercise.cameraView,
                                   holdsDumbbells: guide.motion.holdsDumbbells, legs: sample.legs,
                                   torsoPitch: guide.motion.torsoPitch, shape: sample.shape,
                                   wallPushUp: guide.motion.wallPushUp, inclinePushUp: guide.motion.inclinePushUp,
                                   floorPushUp: guide.motion.floorPushUp,
                                   seat: guide.motion.chairSeat,
                                   figureBounds: ExerciseDemoFigureView.bounds(for: guide.motion, cameraView: exercise.cameraView))
                .frame(height: 200)
            Text(title)
                .font(HomeStyle.sans(.callout, weight: .medium))
                .foregroundStyle(palette.textSecondary)
        }
    }

    private func steps(activeIndex: Int?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(guide.steps.enumerated()), id: \.offset) { index, step in
                let isActive = index == activeIndex
                HStack(alignment: .top, spacing: 12) {
                    Text("\(index + 1)")
                        .font(HomeStyle.sans(.subheadline, weight: .medium))
                        .monospacedDigit()
                        .frame(width: badgeSize, height: badgeSize)
                        .background(Circle().fill(isActive ? palette.brand : RePhaseColors.memoryGlass))
                        .foregroundStyle(isActive ? .white : palette.textPrimary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(step.title)
                            .font(HomeStyle.sans(.callout, weight: .medium))
                            .foregroundStyle(palette.textPrimary)
                        Text(step.detail)
                            .font(HomeStyle.body)
                            .foregroundStyle(palette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RePhasePanelShape().fill(RePhaseColors.mint.opacity(isActive ? 0.3 : 0)))
                .homeGlass(opacity: 0.6)
                .overlay(RePhasePanelShape().stroke(palette.tabActive.opacity(isActive ? 0.35 : 0), lineWidth: 1))
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var voiceCommandsRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Voice commands: say \u{201C}what can I say\u{201D} anytime.", systemImage: "mic")
                .font(HomeStyle.body)
                .foregroundStyle(palette.textPrimary)
            if let onShowVoiceCommands {
                TapButton("Show Voice Commands", action: onShowVoiceCommands)
                    .font(HomeStyle.button)
                    .foregroundStyle(palette.tabActive)
                    .accessibilityIdentifier("exerciseGuideVoiceCommandsButton")
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .homeGlass(opacity: 0.6)
    }

    private var demonstrationLabel: String {
        "Animated figure demonstrating the \(exercise.spokenName): " + guide.steps.map(\.detail).joined(separator: " ")
    }
}
