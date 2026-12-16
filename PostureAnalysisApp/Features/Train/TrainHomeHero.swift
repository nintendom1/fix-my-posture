import SwiftUI

extension TrainHomeScreen {
    var hero: some View {
        Group {
            if let todayHero = state.todayHero {
                todayHeroCard(todayHero, routine: state.heroRoutine)
            } else if let routine = state.heroRoutine {
                routineHero(routine)
            } else if state.showsCreateRoutineEmptyState {
                EmptyStateTile(
                    title: "Create a routine",
                    message: "Save a few exercises together and start them here.",
                    icon: "list.number",
                    actionTitle: "Create Routine",
                    action: { send(.createRoutine) }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Color.clear
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: heroHeight)
        .background {
            if state.heroRoutine != nil || state.todayHero != nil {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(GradientTokens.trainHero)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: Color(hex: 0x7C4DFF, alpha: 0.32), radius: 20, x: 0, y: 10)
        .designAnchor("train.hero")
    }

    func todayHeroCard(_ hero: TrainTodayHeroPresentation,
                       routine: TrainHomeRoutinePresentation?) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(hero.eyebrow)
                .font(.system(size: 13, weight: .black, design: .rounded))
                .tracking(1)
                .foregroundStyle(.white.opacity(0.9))
                .frame(height: 16, alignment: .leading)

            VStack(alignment: .leading, spacing: 6) {
                Text(hero.title)
                    .font(Typography.title)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Text(hero.subtitle)
                    .font(Typography.body)
                    .foregroundStyle(.white.opacity(0.92))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Spacer(minLength: 0)

            if let action = hero.action, let actionTitle = hero.actionTitle {
                PrimaryButton(
                    title: actionTitle,
                    icon: action == .startTodaySession ? "play.fill" : "arrow.right",
                    iconFontSize: 22,
                    contentSpacing: 6,
                    variant: .white
                ) {
                    switch action {
                    case .startTodaySession: send(.startTodaySession)
                    case .findStartingPoint: send(.findStartingPoint)
                    }
                }
                .frame(maxWidth: .infinity)

                if let startProblem = hero.startProblem {
                    Text(startProblem)
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("trainTodayStartProblem")
                }
            } else if hero.kind == .completed, let routine {
                PrimaryButton(
                    title: "Start \(routine.name)",
                    icon: "play.fill",
                    iconFontSize: 22,
                    contentSpacing: 6,
                    variant: .white
                ) {
                    send(.startRoutine)
                }
                .frame(maxWidth: .infinity)
                .disabled(!routine.canStart)
                .opacity(routine.canStart ? 1 : 0.55)
            }

            if hero.kind != .completed, let routine {
                Button("Or start \(routine.name)") { send(.startRoutine) }
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .buttonStyle(.plain)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(minHeight: 16, alignment: .leading)
                    .disabled(!routine.canStart)
                    .opacity(routine.canStart ? 1 : 0.55)
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(alignment: .topTrailing) {
            Circle()
                .fill(.white.opacity(0.12))
                .frame(width: 200, height: 200)
                .offset(x: 60, y: -70)
                .allowsHitTesting(false)
        }
    }

    func routineHero(_ routine: TrainHomeRoutinePresentation) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("READY TO TRAIN?")
                .font(.system(size: 13, weight: .black, design: .rounded))
                .tracking(1)
                .foregroundStyle(.white.opacity(0.9))
                .frame(height: 16, alignment: .leading)

            VStack(alignment: .leading, spacing: 6) {
                Text(routine.name)
                    .font(Typography.title)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: 31.5, alignment: .leading)
                    .designAnchor("train.hero.title")

                Text(routine.summaryWithEstimate)
                    .font(Typography.body)
                    .foregroundStyle(.white.opacity(0.92))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: 18, alignment: .leading)
                    .designAnchor("train.hero.subtitle")
            }

            ChipFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(Array(routine.chips.enumerated()), id: \.offset) { _, chip in
                    Text(chip)
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(.white.opacity(0.2), in: Capsule())
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 56, alignment: .topLeading)

            PrimaryButton(
                title: "Start Routine",
                icon: "play.fill",
                iconFontSize: 22,
                contentSpacing: 6,
                variant: .white
            ) {
                send(.startRoutine)
            }
            .frame(maxWidth: .infinity)
            .designAnchor("train.hero.cta")
            .padding(.top, 4)
            .disabled(!routine.canStart)
            .opacity(routine.canStart ? 1 : 0.55)

            HStack(spacing: 0) {
                if let lastDoneLabel = routine.lastDoneLabel {
                    Text("Last done \(lastDoneLabel) · ")
                        .foregroundStyle(.white.opacity(0.86))
                }
                Button("Pick another") { send(.pickAnother) }
                    .foregroundStyle(.white)
                    .buttonStyle(.plain)
            }
            .font(.system(size: 12, weight: .heavy, design: .rounded))
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 16)
            .designAnchor("train.hero.lastDone")
        }
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(alignment: .topTrailing) {
            Circle()
                .fill(.white.opacity(0.12))
                .frame(width: 200, height: 200)
                .offset(x: 60, y: -70)
                .allowsHitTesting(false)
        }
    }
}

private struct ChipFlowLayout: Layout {
    let horizontalSpacing: CGFloat
    let verticalSpacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + verticalSpacing
                rowHeight = 0
            }
            x += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: proposal.width ?? x, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + verticalSpacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
