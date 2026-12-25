import SwiftUI

extension TrainHomeScreen {
    /// The story hero with the heading, the cycle record and Continue Story. It is story only: nothing below it
    /// needs a scene.
    var companionHero: some View {
        HomeCompanionHeroView(
            story: state.story,
            header: tabRootHeader(compact: false).openingLayer(0),
            onContinue: { send(.continueStory) },
            layout: homeLayout
        )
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
        VStack(alignment: .leading, spacing: 6) {
            eyebrow(hero.eyebrow)
            Text(hero.title)
                .font(HomeStyle.sectionHeading)
                .foregroundStyle(HomeStyle.ink)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            Text(hero.subtitle)
                .font(HomeStyle.body)
                .foregroundStyle(HomeStyle.muted)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

            VStack(spacing: 2) {
                mainAction(hero: hero, routine: routine)
                if hero.kind != .completed, let routine {
                    alternativeLink(routine)
                }
            }
            .padding(.top, 8)

            if let startProblem = hero.startProblem {
                Text(startProblem)
                    .font(HomeStyle.metadata)
                    .foregroundStyle(ColorTokens.palette(for: .light).danger)
                    .lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("trainTodayStartProblem")
            }
        }
        .padding(HomeStyle.tightSpacing + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .homeGlass(opacity: 0.6)
        .designAnchor("train.adaptive")
    }

    /// The short label the main button shows. The control's accessibility label stays the presentation's full title.
    static func shortActionTitle(for action: TrainTodayHeroAction) -> String {
        switch action {
        case .startTodaySession: return "Start"
        case .findStartingPoint: return "Start Calibration"
        }
    }

    /// The main action: one full-width button, 50 pt, on its own row.
    @ViewBuilder
    private func mainAction(hero: TrainTodayHeroPresentation, routine: TrainHomeRoutinePresentation?) -> some View {
        if let action = hero.action, let actionTitle = hero.actionTitle {
            TapButton(action: {
                switch action {
                case .startTodaySession: send(.startTodaySession)
                case .findStartingPoint: send(.findStartingPoint)
                }
            }) {
                primaryLabel(Self.shortActionTitle(for: action))
            }
            .buttonStyle(.rePhaseStart)
            .accessibilityLabel(actionTitle)
            .accessibilityIdentifier("train.hero.primary")
            .designAnchor("train.hero.primary", role: .control)
        } else if hero.kind == .completed, let routine {
            TapButton(action: { send(.startRoutine) }) {
                primaryLabel(HomeAccessibility.startNamedRoutine(routine.name))
            }
            .buttonStyle(.rePhaseStart)
            .disabled(!routine.canStart)
            .opacity(routine.canStart ? 1 : 0.55)
            .designAnchor("train.hero.primary", role: .control)
        }
    }

    /// One line at standard sizes; it wraps only at accessibility sizes, where the button grows.
    private func primaryLabel(_ title: String) -> some View {
        Text(title)
            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
            .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 1 : 0.8)
            .multilineTextAlignment(.center)
            .frame(minHeight: HomeStyle.primaryButtonHeight)
    }

    /// "Or start <routine>" on its own row, at least 44 pt.
    private func alternativeLink(_ routine: TrainHomeRoutinePresentation) -> some View {
        TapButton(action: { send(.startRoutine) }) {
            Text(HomeAccessibility.orStartNamedRoutine(routine.name))
                .font(HomeStyle.sans(.subheadline, weight: .medium))
                .foregroundStyle(RePhaseColors.navSelected)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: HomeStyle.minimumTouchTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.tap(.control))
        .disabled(!routine.canStart)
        .opacity(routine.canStart ? 1 : 0.55)
        .designAnchor("train.hero.alternative", role: .control)
    }

    func routineHero(_ routine: TrainHomeRoutinePresentation) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            routineEyebrow(routine)
            Text(routine.name)
                .font(HomeStyle.sectionHeading)
                .foregroundStyle(HomeStyle.ink)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
                .designAnchor("train.hero.title")

            Text(routine.summaryWithEstimate)
                .font(HomeStyle.body)
                .foregroundStyle(HomeStyle.muted)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .designAnchor("train.hero.subtitle")

            if !routine.chips.isEmpty {
                Text(routine.chips.joined(separator: " · "))
                    .font(HomeStyle.metadata)
                    .foregroundStyle(HomeStyle.ink)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            VStack(spacing: 2) {
                startRoutineButton(routine)
                pickAnotherButton
            }
            .padding(.top, 8)
        }
        .padding(HomeStyle.tightSpacing + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .homeGlass(opacity: 0.6)
        .designAnchor("train.adaptive")
    }

    private func startRoutineButton(_ routine: TrainHomeRoutinePresentation) -> some View {
        TapButton(action: { send(.startRoutine) }) {
            primaryLabel(HomeAccessibility.startRoutine)
        }
        .buttonStyle(.rePhaseStart)
        .designAnchor("train.hero.cta", role: .control)
        .disabled(!routine.canStart)
        .opacity(routine.canStart ? 1 : 0.55)
    }

    private var pickAnotherButton: some View {
        TapButton(action: { send(.pickAnother) }) {
            Text(HomeAccessibility.pickAnother)
                .font(HomeStyle.sans(.subheadline, weight: .medium))
                .foregroundStyle(RePhaseColors.navSelected)
                .frame(maxWidth: .infinity, minHeight: HomeStyle.minimumTouchTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.tap(.control))
        .designAnchor("train.hero.pickAnother", role: .control)
    }

    private var createRoutineTile: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Create a routine")
                .font(HomeStyle.sectionHeading)
                .foregroundStyle(HomeStyle.ink)
            Text("Save a few exercises together and start them here.")
                .font(HomeStyle.body)
                .foregroundStyle(HomeStyle.muted)
                .fixedSize(horizontal: false, vertical: true)
            TapButton(action: { send(.createRoutine) }) {
                primaryLabel(HomeAccessibility.createRoutine)
            }
            .buttonStyle(.rePhaseStart)
            .designAnchor("train.hero.create", role: .control)
            .padding(.top, 8)
        }
        .padding(HomeStyle.tightSpacing + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .homeGlass(opacity: 0.6)
        .designAnchor("train.adaptive")
    }

    /// "READY TO TRAIN?" with the last-done day beside it, so the card stays a few lines shorter.
    @ViewBuilder
    private func routineEyebrow(_ routine: TrainHomeRoutinePresentation) -> some View {
        let lastDone = Text(routine.lastDoneLabel.map { "Last done \($0)" } ?? "")
            .font(HomeStyle.caption)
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
            .font(HomeStyle.caption)
            .tracking(1)
            .foregroundStyle(HomeStyle.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
