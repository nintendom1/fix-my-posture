import SwiftUI

/// The HUD kept in the flow: a top group, then the bottom panel or the slim bar.
extension WorkoutCameraScreen {
    func topGroup(in size: CGSize) -> some View {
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

    var bottomGroup: some View {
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
    }

    // MARK: Slim bar

    /// One row at the bottom: the count and its target, a thin progress bar and Pause. The set and next-exercise
    /// lines join it only while resting.
    var slimBottomGroup: some View {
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
}
