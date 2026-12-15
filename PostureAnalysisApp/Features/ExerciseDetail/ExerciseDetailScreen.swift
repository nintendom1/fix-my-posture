import SwiftUI

struct ExerciseDetailScreen: View {
    let state: ExerciseDetailState
    let send: (ExerciseDetailIntent) -> Void

    @Environment(\.exerciseCatalog) private var exerciseCatalog
    @Environment(\.preferences) private var preferences
    @Environment(\.motionPolicy) private var motionPolicy
    @Environment(\.playCue) private var playCue
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var palette: ColorPalette { ColorTokens.palette(for: .light) }

    private var exercise: ExerciseDefinition? { exerciseCatalog.exercise(state.id) }

    var body: some View {
        ScrollView {
            if state.isAvailable, let exercise {
                content(exercise)
            } else {
                ContentUnavailableView("Exercise Unavailable", systemImage: "figure.strengthtraining.traditional")
                    .frame(maxWidth: .infinity, minHeight: 320)
            }
        }
        .scrollIndicators(.hidden)
        .toolbar(.hidden, for: .navigationBar)
        .stickyCTA(bottomSpacing: Metrics.Spacing.medium + 3) {
            PrimaryButton(
                title: "Start Exercise",
                icon: "play.fill",
                variant: .rePhase,
                size: .sticky
            ) {
                send(.startExercise)
            }
            .disabled(!state.isAvailable)
            .opacity(state.isAvailable ? 1 : 0.55)
            .designAnchor("cta.sticky")
        }
        .rePhaseMenuScreen()
        .sheet(isPresented: guideBinding) {
            if let exercise {
                ExerciseGuideView(
                    exercise: guideExercise(exercise),
                    hasStarted: false,
                    isSpeaking: false,
                    onReadAloud: nil,
                    onStopReading: nil,
                    onShowVoiceCommands: nil,
                    onDone: { send(.startFromGuide) }
                )
                .presentationDetents([.large])
            }
        }
        .sheet(isPresented: targetEditorBinding) {
            if let exercise {
                ExerciseTargetEditor(exercise: exercise, preferences: preferences) {
                    send(.targetEditorDismissed)
                }
                .presentationDetents([.medium])
            }
        }
        .onAppear { send(.appeared) }
    }

    private func content(_ exercise: ExerciseDefinition) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            navigationHeader
            Color.clear.frame(height: 18)
            hero(exercise)
            Color.clear.frame(height: 16)
            titleBlock
            Color.clear.frame(height: 18)
            informationTiles
            Color.clear.frame(height: 18)
            targetCard
            Color.clear.frame(height: 18)
            watchesSection
            Color.clear.frame(height: 18)
            stepsSection
            Color.clear.frame(height: 20)
        }
        .padding(.horizontal, Metrics.Spacing.screenMargin)
        .padding(.top, 0)
        .padding(.bottom, 20)
    }

    private var navigationHeader: some View {
        HStack {
            Button {
                playCue(.menuBack)
                send(.back)
            } label: {
                HStack(spacing: 0) {
                    Image(material: "chevron_left")
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                    Text("Exercises")
                        .font(HomeStyle.button)
                }
                .foregroundStyle(palette.tabActive)
                .frame(minHeight: 36)
                .contentShape(Rectangle())
                .designAnchor("exercise.back")
            }
            .buttonStyle(.plain)
            .padding(.leading, -6)
            Spacer(minLength: 0)
        }
        .frame(minHeight: 44)
    }

    private func hero(_ exercise: ExerciseDefinition) -> some View {
        ZStack(alignment: .bottomLeading) {
            GradientTokens.linearGradient(from: state.gradient)
            ExerciseDemoStripes()
                .fill(.white.opacity(0.08))

            demonstration(guideExercise(exercise))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 42)
                .padding(.top, 4)

            Text("guide animation / demo figure")
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.85))
                .padding(.leading, 14)
                .padding(.vertical, 16)
                // Larger text widens "Watch guide", so the caption moves to the top out of its way.
                .frame(maxHeight: .infinity, alignment: dynamicTypeSize > .large ? .top : .bottom)

            Button {
                playCue(.menuSelect)
                send(.watchGuide)
            } label: {
                HStack(spacing: 6) {
                    Image(material: "play_circle")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                    Text("Watch guide")
                        .font(HomeStyle.sans(.subheadline, weight: .semibold))
                }
                .foregroundStyle(palette.textPrimary)
                .padding(.horizontal, 10)
                .frame(minWidth: 143, minHeight: 40)
                .background(Color.white.opacity(0.88), in: RePhaseButtonShape())
                .contentShape(RePhaseButtonShape())
                .designAnchor("exercise.watchGuide")
            }
            .buttonStyle(.plain)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .padding(.trailing, 14)
            .padding(.bottom, 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        }
        .frame(height: 228)
        .clipShape(RePhasePanelShape())
        .designAnchor("exercise.guide")
    }

    @ViewBuilder
    private func demonstration(_ exercise: ExerciseDefinition) -> some View {
        if motionPolicy == .reduced {
            demoFigure(exercise, sample: exercise.guide.motion.sample(at: 0))
        } else {
            TimelineView(.animation(minimumInterval: 1 / 30, paused: false)) { timeline in
                demoFigure(exercise, sample: exercise.guide.motion.sample(at: timeline.date.timeIntervalSinceReferenceDate))
            }
        }
    }

    private func demoFigure(_ exercise: ExerciseDefinition, sample: ArmMotionSample) -> some View {
        ExerciseDemoFigureView(
            angles: sample.angles,
            forearmPlane: exercise.guide.motion.forearmPlane,
            cameraView: exercise.cameraView,
            holdsDumbbells: exercise.guide.motion.holdsDumbbells,
            legs: sample.legs,
            torsoPitch: exercise.guide.motion.torsoPitch,
            shape: sample.shape,
            wallPushUp: exercise.guide.motion.wallPushUp,
            inclinePushUp: exercise.guide.motion.inclinePushUp,
            floorPushUp: exercise.guide.motion.floorPushUp,
            seat: exercise.guide.motion.chairSeat,
            figureBounds: ExerciseDemoFigureView.bounds(for: exercise.guide.motion,
                                                        cameraView: exercise.cameraView),
            tint: .white
        )
        .opacity(0.88)
        .accessibilityHidden(true)
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(detailTitle)
                .font(HomeStyle.storyHeading)
                .foregroundStyle(palette.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 67, alignment: .topLeading)
                .designAnchor("exercise.title")

            Text(state.muscles)
                .font(HomeStyle.body)
                .foregroundStyle(palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 18, alignment: .leading)
                .designAnchor("exercise.subtitle")
        }
    }

    private var detailTitle: String {
        state.name == "Dumbbell Shoulder Press" ? "Dumbbell Shoulder\nPress" : state.name
    }

    private var informationTiles: some View {
        // Side by side, and stacked at accessibility sizes so the words don't break.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 10))
            : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            informationTile(
                title: "Equipment",
                value: state.equipmentText,
                icon: "fitness_center",
                anchor: "exercise.equipment"
            )
            cameraSetupTile
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var cameraSetupTile: some View {
        if state.hasViewChoice {
            Menu {
                cameraViewChoice("Auto", preference: .auto)
                cameraViewChoice("Front", preference: .locked(.facing))
                cameraViewChoice("Side-on", preference: .locked(.sideOn))
            } label: {
                informationTile(
                    title: "Camera setup",
                    value: state.cameraSetupText,
                    icon: "photo_camera_front",
                    anchor: "exercise.cameraSetup"
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Camera setup, \(state.cameraSetupText)")
            .accessibilityHint("Choose Auto, Front, or Side-on camera view.")
        } else {
            informationTile(
                title: "Camera setup",
                value: state.cameraSetupText,
                icon: "photo_camera_front",
                anchor: "exercise.cameraSetup"
            )
        }
    }

    private func cameraViewChoice(_ title: String, preference: ExerciseViewPreference) -> some View {
        Button {
            send(.cameraViewSelected(preference))
        } label: {
            if state.viewPreference == preference {
                Label(title, systemImage: "checkmark")
            } else {
                Text(title)
            }
        }
    }

    private func guideExercise(_ exercise: ExerciseDefinition) -> ExerciseDefinition {
        exerciseDetailDefinition(for: exercise, preference: state.viewPreference)
    }

    private func informationTile(title: String, value: String, icon: String, anchor: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Image(material: icon)
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundStyle(palette.tabActive)
                .frame(height: 26, alignment: .topLeading)
            Text(title)
                .font(HomeStyle.caption)
                .foregroundStyle(palette.textMuted)
                .frame(minHeight: 15, alignment: .leading)
            Text(value)
                .font(HomeStyle.sans(.subheadline, weight: .medium))
                .foregroundStyle(palette.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 105, maxHeight: .infinity, alignment: .topLeading)
        .homeGlass(opacity: 0.6)
        .designAnchor(anchor)
    }

    private var targetCard: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Text("Sets")
                    .font(HomeStyle.sans(.callout, weight: .medium))
                    .foregroundStyle(palette.textPrimary)
                Spacer(minLength: 0)
                targetStepperButton(title: "Decrease sets", icon: "remove", intent: .decrementSets)
                Text("\(state.sets)")
                    .font(HomeStyle.sans(.body, weight: .medium).monospacedDigit())
                    .foregroundStyle(palette.textPrimary)
                    .frame(minWidth: 16)
                    .contentTransition(.numericText())
                targetStepperButton(title: "Increase sets", icon: "add", intent: .incrementSets)
            }
            .frame(minHeight: 53)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(palette.textMuted.opacity(0.18))
                    .frame(height: 1)
            }
            .designAnchor("exercise.sets")

            Button {
                playCue(.menuSelect)
                send(.editReps)
            } label: {
                HStack {
                    Text("Reps per set")
                        .font(HomeStyle.sans(.callout, weight: .medium))
                        .foregroundStyle(palette.textPrimary)
                    Spacer()
                    Text(state.repsLabel)
                        .font(HomeStyle.button)
                        .foregroundStyle(palette.tabActive)
                }
                .frame(minHeight: 52)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Reps per set, \(state.repsLabel). Tap to adjust target.")
            .designAnchor("exercise.reps")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .homeGlass(opacity: 0.6)
    }

    private func targetStepperButton(title: String, icon: String, intent: ExerciseDetailIntent) -> some View {
        Button { send(intent) } label: {
            Image(material: icon)
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(palette.textPrimary)
                .frame(width: 34, height: 34)
                .background(RePhaseColors.memoryGlass, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }

    private var watchesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("The coach watches for")
                .font(HomeStyle.sectionHeading)
                .foregroundStyle(palette.textPrimary)
                .frame(minHeight: 22, alignment: .leading)

            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(state.watchesFor.enumerated()), id: \.offset) { _, item in
                    HStack(spacing: 10) {
                        Image(material: "visibility")
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundStyle(palette.success)
                            .frame(width: 26, height: 26)
                            .background(palette.success.opacity(0.14), in: Circle())
                        Text(item)
                            .font(HomeStyle.body)
                            .foregroundStyle(palette.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(minHeight: 26, alignment: .leading)
                }
            }
        }
    }

    private var stepsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("How to do it")
                .font(HomeStyle.sectionHeading)
                .foregroundStyle(palette.textPrimary)
                .frame(maxWidth: .infinity, minHeight: 22, alignment: .leading)
                .designAnchor("exercise.coaching")

            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(state.steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .top, spacing: 12) {
                        Text("\(index + 1)")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 28, height: 28)
                            .background(RePhaseColors.buttonGradient, in: Circle())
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
                }
            }
        }
    }

    private var guideBinding: Binding<Bool> {
        Binding(
            get: { state.isGuidePresented },
            set: { if !$0 { send(.dismissGuide) } }
        )
    }

    private var targetEditorBinding: Binding<Bool> {
        Binding(
            get: { state.isTargetEditorPresented },
            set: { if !$0 { send(.targetEditorDismissed) } }
        )
    }
}

private struct ExerciseDemoStripes: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let span = rect.width + rect.height
        for offset in stride(from: -rect.height, through: rect.width, by: 16) {
            path.move(to: CGPoint(x: offset, y: 0))
            path.addLine(to: CGPoint(x: offset + rect.height, y: rect.height))
        }
        // Keep the path deterministic for the fixed design window.
        if span == 0 { path.addRect(.zero) }
        return path.strokedPath(StrokeStyle(lineWidth: 8))
    }
}
