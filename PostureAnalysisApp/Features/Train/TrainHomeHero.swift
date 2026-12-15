import SwiftUI

extension TrainHomeScreen {
    /// The companion hero with Continue Story. It is story only: nothing below it needs a scene.
    var companionHero: some View {
        HomeCompanionHeroView(onContinue: { send(.continueStory) })
            .designAnchor("train.hero")
    }

    /// Adaptive training (Today's Session or the starting-point invitation) with the alternative workout, or the
    /// routine card when no adaptive session is offered.
    @ViewBuilder
    var adaptiveTraining: some View {
        if let todayHero = state.todayHero {
            todayHeroCard(todayHero, routine: state.heroRoutine)
        } else if let routine = state.heroRoutine {
            routineHero(routine)
        } else if state.showsCreateRoutineEmptyState {
            createRoutineTile
        }
    }

    func todayHeroCard(_ hero: TrainTodayHeroPresentation,
                       routine: TrainHomeRoutinePresentation?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            eyebrow(hero.eyebrow)
            Text(hero.title)
                .font(HomeStyle.serif(.title3))
                .foregroundStyle(HomeStyle.ink)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(hero.subtitle)
                .font(HomeStyle.sans(.subheadline))
                .foregroundStyle(HomeStyle.muted)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

            actionRow(hero: hero, routine: routine)
                .padding(.top, 6)

            if let startProblem = hero.startProblem {
                Text(startProblem)
                    .font(HomeStyle.sans(.footnote, weight: .semibold))
                    .foregroundStyle(ColorTokens.palette(for: .light).danger)
                    .lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("trainTodayStartProblem")
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .rePhasePanel()
        .designAnchor("train.adaptive")
    }

    /// The main action beside the alternative workout: Start, then "Or start <routine>". They share a row when they fit.
    @ViewBuilder
    private func actionRow(hero: TrainTodayHeroPresentation, routine: TrainHomeRoutinePresentation?) -> some View {
        let main: AnyView? = mainAction(hero: hero, routine: routine)
        let alternative: AnyView? = hero.kind != .completed ? routine.map { alternativeLink($0) } : nil
        if let main, let alternative {
            // Side by side at ordinary sizes (the link wraps if its name is long); stacked at accessibility sizes.
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    main
                    alternative
                }
            } else {
                HStack(spacing: 12) {
                    main.frame(width: 132)
                    alternative
                }
            }
        } else if let main {
            main
        } else if let alternative {
            alternative
        }
    }

    private func mainAction(hero: TrainTodayHeroPresentation, routine: TrainHomeRoutinePresentation?) -> AnyView? {
        if let action = hero.action, let actionTitle = hero.actionTitle {
            return AnyView(
                Button {
                    switch action {
                    case .startTodaySession: send(.startTodaySession)
                    case .findStartingPoint: send(.findStartingPoint)
                    }
                } label: {
                    Text(actionTitle).multilineTextAlignment(.center)
                }
                .buttonStyle(.rePhaseStart)
                .accessibilityIdentifier("train.hero.primary")
            )
        }
        if hero.kind == .completed, let routine {
            return AnyView(
                Button { send(.startRoutine) } label: {
                    Text(HomeAccessibility.startNamedRoutine(routine.name)).multilineTextAlignment(.center)
                }
                .buttonStyle(.rePhaseStart)
                .disabled(!routine.canStart)
                .opacity(routine.canStart ? 1 : 0.55)
            )
        }
        return nil
    }

    private func alternativeLink(_ routine: TrainHomeRoutinePresentation) -> AnyView {
        AnyView(
            Button { send(.startRoutine) } label: {
                Text(HomeAccessibility.orStartNamedRoutine(routine.name))
                    .font(HomeStyle.sans(.footnote, weight: .semibold))
                    .foregroundStyle(RePhaseColors.buttonStart)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!routine.canStart)
            .opacity(routine.canStart ? 1 : 0.55)
        )
    }

    func routineHero(_ routine: TrainHomeRoutinePresentation) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            routineEyebrow(routine)
            Text(routine.name)
                .font(HomeStyle.serif(.title3))
                .foregroundStyle(HomeStyle.ink)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .designAnchor("train.hero.title")

            Text(routine.summaryWithEstimate)
                .font(HomeStyle.sans(.subheadline))
                .foregroundStyle(HomeStyle.muted)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .designAnchor("train.hero.subtitle")

            if !routine.chips.isEmpty {
                Text(routine.chips.joined(separator: " · "))
                    .font(HomeStyle.sans(.footnote, weight: .semibold))
                    .foregroundStyle(HomeStyle.ink)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 4) {
                        startRoutineButton(routine)
                        pickAnotherButton
                    }
                } else {
                    HStack(spacing: 12) {
                        startRoutineButton(routine)
                        pickAnotherButton
                    }
                }
            }
            .padding(.top, 6)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .rePhasePanel()
        .designAnchor("train.adaptive")
    }

    private func startRoutineButton(_ routine: TrainHomeRoutinePresentation) -> some View {
        Button { send(.startRoutine) } label: {
            Text(HomeAccessibility.startRoutine)
        }
        .buttonStyle(.rePhaseStart)
        .designAnchor("train.hero.cta")
        .disabled(!routine.canStart)
        .opacity(routine.canStart ? 1 : 0.55)
    }

    private var pickAnotherButton: some View {
        Button { send(.pickAnother) } label: {
            Text(HomeAccessibility.pickAnother)
                .font(HomeStyle.sans(.footnote, weight: .semibold))
                .foregroundStyle(RePhaseColors.buttonStart)
                .frame(minWidth: 88, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var createRoutineTile: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Create a routine")
                .font(HomeStyle.serif(.title3))
                .foregroundStyle(HomeStyle.ink)
            Text("Save a few exercises together and start them here.")
                .font(HomeStyle.sans(.subheadline))
                .foregroundStyle(HomeStyle.muted)
                .fixedSize(horizontal: false, vertical: true)
            Button { send(.createRoutine) } label: {
                Text(HomeAccessibility.createRoutine)
            }
            .buttonStyle(.rePhaseStart)
            .padding(.top, 6)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .rePhasePanel()
        .designAnchor("train.adaptive")
    }

    /// "READY TO TRAIN?" with the last-done day beside it, so the card stays a few lines shorter.
    @ViewBuilder
    private func routineEyebrow(_ routine: TrainHomeRoutinePresentation) -> some View {
        let lastDone = Text(routine.lastDoneLabel.map { "Last done \($0)" } ?? "")
            .font(HomeStyle.sans(.caption))
            .foregroundStyle(HomeStyle.muted)
            .designAnchor("train.hero.lastDone")
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 2) {
                eyebrow("READY TO TRAIN?")
                lastDone
            }
        } else {
            HStack(alignment: .firstTextBaseline) {
                eyebrow("READY TO TRAIN?")
                lastDone
            }
        }
    }

    private func eyebrow(_ text: String) -> some View {
        Text(text)
            .font(HomeStyle.sans(.caption, weight: .bold))
            .tracking(1)
            .foregroundStyle(HomeStyle.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
