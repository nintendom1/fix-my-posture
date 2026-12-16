import SwiftUI

struct RoutineDetailScreen: View {
    let state: RoutineDetailState
    let send: (RoutineDetailIntent) -> Void

    @Environment(\.playCue) private var playCue

    private var palette: ColorPalette { ColorTokens.palette(for: .light) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                navigationHeader
                Color.clear.frame(height: 22)

                if let routine = state.routine {
                    titleBlock(routine)
                    Color.clear.frame(height: routine.lastDoneLabel == nil ? 18 : 2)
                    sequence(routine.steps)
                    Color.clear.frame(height: 30)
                    actions
                    Text("The coach runs them in this order, with rest between sets.")
                        .font(HomeStyle.caption)
                        .foregroundStyle(palette.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 12)
                } else {
                    ContentUnavailableView("Routine Unavailable", systemImage: "list.number")
                }
            }
            .padding(.horizontal, Metrics.Spacing.screenMargin)
            .padding(.top, 4)
            .padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
        .toolbar(.hidden, for: .navigationBar)
        .stickyCTA(bottomSpacing: Metrics.Spacing.medium + 3) {
            PrimaryButton(
                title: "Start Routine",
                icon: "play.fill",
                variant: .rePhase,
                size: .sticky
            ) {
                send(.start)
            }
            .disabled(state.routine?.canStart != true)
            .opacity(state.routine?.canStart == true ? 1 : 0.55)
            .designAnchor("cta.sticky")
        }
        .rePhaseMenuScreen()
        .onAppear { send(.appeared) }
        .alert(deleteTitle, isPresented: deleteConfirmationBinding) {
            Button("Delete", role: .destructive) { send(.confirmDelete) }
            Button("Cancel", role: .cancel) { send(.cancelDelete) }
        } message: {
            Text("This routine and its saved exercise order will be removed.")
        }
    }

    private var navigationHeader: some View {
        HStack {
            Button {
                playCue(.menuBack)
                send(.back)
            } label: {
                HStack(spacing: 4) {
                    Image(material: "chevron_left")
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                    Text("Routines")
                        .font(HomeStyle.button)
                }
                .foregroundStyle(palette.tabActive)
                .frame(minHeight: 36)
                .contentShape(Rectangle())
                .designAnchor("routine.back")
            }
            .buttonStyle(.plain)
            .padding(.leading, -6)

            Spacer()

            if state.routine?.showsEditButton == true {
                Button { send(.edit) } label: {
                    Text("Edit")
                        .font(HomeStyle.button)
                        .foregroundStyle(palette.tabActive)
                        .fixedSize()
                        .designAnchor("routine.edit")
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Edit routine")
            }
        }
        .frame(minHeight: 36)
    }

    private func titleBlock(_ routine: RoutineDetailPresentation) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(routine.name)
                .font(HomeStyle.homeTitle)
                .foregroundStyle(palette.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 38, alignment: .leading)
                .designAnchor("routine.title")

            Text(routine.summary)
                .font(HomeStyle.body)
                .foregroundStyle(palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 18, alignment: .leading)
                .designAnchor("routine.summary")

            if let lastDoneLabel = routine.lastDoneLabel {
                Text(lastDoneLabel)
                    .font(HomeStyle.caption)
                    .foregroundStyle(palette.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 16, alignment: .leading)
            }
        }
    }

    private func sequence(_ steps: [RoutineStepPresentation]) -> some View {
        VStack(spacing: 12) {
            ForEach(steps) { step in
                SequenceStepView(step: step, isLast: step.id == steps.last?.id)
            }
        }
    }

    private var actions: some View {
        HStack(spacing: 10) {
            ForEach(state.routine?.actionButtons ?? [], id: \.self) { action in
                switch action {
                case .duplicate, .duplicateToEdit, .edit:
                    RoutineActionButton(
                        title: action.title,
                        icon: "content_copy",
                        tint: palette.tabActive,
                        action: { send(action == .duplicate ? .duplicate : .edit) }
                    )
                    .designAnchor("routine.actions.duplicate")
                case .delete:
                    RoutineActionButton(
                        title: action.title,
                        icon: "delete",
                        tint: palette.danger,
                        action: { send(.requestDelete) }
                    )
                    .designAnchor("routine.actions.delete")
                }
            }
        }
        .frame(minHeight: 68)
    }

    private var deleteTitle: String {
        guard let name = state.routine?.name else { return "Delete routine?" }
        return "Delete \u{201c}\(name)\u{201d}?"
    }

    private var deleteConfirmationBinding: Binding<Bool> {
        Binding(
            get: { state.showsDeleteConfirmation },
            set: { isPresented in
                if !isPresented { send(.cancelDelete) }
            }
        )
    }
}

private struct SequenceStepView: View {
    let step: RoutineStepPresentation
    let isLast: Bool

    private var palette: ColorPalette { ColorTokens.palette(for: .light) }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 4) {
                Text("\(step.number)")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 28, height: 28)
                    .background(RePhaseColors.buttonGradient, in: Circle())

                if !isLast {
                    Capsule()
                        .fill(RePhaseColors.sentimentalBlue.opacity(0.6))
                        .frame(width: 3)
                        .padding(.vertical, 4)
                } else {
                    Color.clear.frame(width: 3)
                }
            }
            .frame(width: 28)

            HStack(spacing: 12) {
                ExerciseThumbnailView(exerciseID: step.exerciseID)
                    .frame(width: 56, height: 56)

                VStack(alignment: .leading, spacing: 2) {
                    Text(step.name)
                        .font(HomeStyle.sans(.callout, weight: .medium))
                        .foregroundStyle(palette.textPrimary)
                    Text(step.targetLine)
                        .font(HomeStyle.metadata)
                        .foregroundStyle(palette.textSecondary)
                    Text(step.camera)
                        .font(HomeStyle.caption)
                        .foregroundStyle(palette.textMuted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                RoutineReorderGrip()
            }
            .padding(10)
            .frame(maxWidth: .infinity, minHeight: 78)
            .homeGlass(opacity: 0.6)
            .designAnchor(stepAnchor(for: step.exerciseID))
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func stepAnchor(for id: ExerciseID) -> String {
        switch id.rawValue {
        case "shoulder_press": return "routine.step.shoulderPress"
        case "dumbbell_row": return "routine.step.dumbbellRow"
        case "hammer_curl": return "routine.step.hammerCurl"
        case "triceps_extension": return "routine.step.triceps"
        default: return "routine.step.\(step.number)"
        }
    }
}

private struct RoutineReorderGrip: View {
    var body: some View {
        VStack(spacing: 2) {
            ForEach(0..<3, id: \.self) { _ in
                HStack(spacing: 2) {
                    Circle().frame(width: 3, height: 3)
                    Circle().frame(width: 3, height: 3)
                }
            }
        }
        .foregroundStyle(ColorTokens.palette(for: .light).textSubtle)
        .frame(width: 12, height: 14)
        .accessibilityHidden(true)
    }
}

private struct RoutineActionButton: View {
    let title: String
    let icon: String
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(material: icon)
                    .font(.system(size: 22, weight: .bold))
                Text(title)
                    .font(HomeStyle.button)
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity, minHeight: 68)
            .homeGlass(opacity: 0.6)
            .contentShape(RePhasePanelShape())
        }
        .buttonStyle(.plain)
    }
}

struct RoutineDetailRouteView: View {
    @State private var viewModel: RoutineDetailViewModel

    init(viewModel: RoutineDetailViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        RoutineDetailScreen(state: viewModel.state, send: viewModel.send)
    }
}
