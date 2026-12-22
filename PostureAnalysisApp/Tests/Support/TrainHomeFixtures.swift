import SwiftUI
@testable import PostureAnalysisApp

enum TrainHomeFixtures {
    static let design = TrainHomeState(
        dateLabel: TrainHomeDateFormatter.label(FixedClock.date, timeZone: FixedClock.timeZone),
        heroRoutine: TrainHomeRoutinePresentation(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000031")!,
            name: "Upper Body",
            exerciseCount: 4,
            setCount: 8,
            estimatedMinutes: 25,
            lastDoneLabel: "Wednesday",
            chips: ["Shoulder Press", "Row", "Hammer Curl", "+1"],
            canStart: true
        ),
        routineChoices: [],
        isRoutinePickerPresented: false,
        exercises: [
            tile(.shoulderPress, target: "2 × 8–10"),
            tile(.airSquat, target: "2 × 10–15"),
            tile(.dumbbellRow, target: "2 × 8–10 / side"),
            tile(.pushUp, target: "2 × 8–12")
        ],
        lastWorkout: TrainLastWorkoutPresentation(
            dateLabel: "Last workout · Wed",
            summary: "Upper Body · 26 min · 74 reps"
        )
    )

    /// The design state with Today's Session ready beside the routine, the usual Home for a calibrated user.
    static var designWithToday: TrainHomeState {
        var state = design
        state.todayHero = TrainTodayHeroPresentation(
            kind: .ready,
            eyebrow: "TODAY'S SESSION",
            title: "Push",
            subtitle: "Wall Push-Up × 4 · about 1 min",
            action: .startTodaySession,
            actionTitle: "Start"
        )
        return state
    }

    /// Home in the tab shell for any state, optionally with an opening (held at a time by the caller).
    @MainActor
    static func tabView(_ state: TrainHomeState, opening: OpeningModel? = nil) -> some View {
        TabView(selection: .constant(AppTab.train)) {
            NavigationStack {
                ZStack {
                    HomeBackground()
                    TrainHomeScreen(state: state, send: { _ in })
                }
                .toolbar(.hidden, for: .navigationBar)
            }
            .tabItem { Label(AppTab.train.title, systemImage: "dumbbell.fill") }
            .tag(AppTab.train)

            NavigationStack { Color.clear }
                .tabItem { Label(AppTab.routines.title, systemImage: "list.number") }
                .tag(AppTab.routines)
            NavigationStack { Color.clear }
                .tabItem { Label(AppTab.progress.title, systemImage: "chart.xyaxis.line") }
                .tag(AppTab.progress)
            NavigationStack { Color.clear }
                .tabItem { Label(AppTab.posture.title, systemImage: "figure.stand") }
                .tag(AppTab.posture)
            NavigationStack { Color.clear }
                .tabItem { Label(AppTab.settings.title, systemImage: "gearshape.fill") }
                .tag(AppTab.settings)
        }
        .tint(Color(hex: TabBarStyle.design.tintHex(for: .train)))
        .environment(\.openingModel, opening)
    }

    static var designTabView: some View {
        TabView(selection: .constant(AppTab.train)) {
            NavigationStack {
                ZStack {
                    HomeBackground()
                    TrainHomeScreen(state: design, send: { _ in })
                }
                .toolbar(.hidden, for: .navigationBar)
            }
            .tabItem { Label(AppTab.train.title, systemImage: "dumbbell.fill") }
            .tag(AppTab.train)

            NavigationStack { Color.clear }
                .tabItem { Label(AppTab.routines.title, systemImage: "list.number") }
                .tag(AppTab.routines)
            NavigationStack { Color.clear }
                .tabItem { Label(AppTab.progress.title, systemImage: "chart.xyaxis.line") }
                .tag(AppTab.progress)
            NavigationStack { Color.clear }
                .tabItem { Label(AppTab.posture.title, systemImage: "figure.stand") }
                .tag(AppTab.posture)
            NavigationStack { Color.clear }
                .tabItem { Label(AppTab.settings.title, systemImage: "gearshape.fill") }
                .tag(AppTab.settings)
        }
        .tint(Color(hex: TabBarStyle.design.tintHex(for: .train)))
    }

    static var scrolledTabView: some View {
        TabView(selection: .constant(AppTab.train)) {
            NavigationStack {
                ZStack {
                    HomeBackground()
                    TrainHomeScreen(state: design, send: { _ in }, initialScrollOffset: 200)
                }
                .toolbar(.hidden, for: .navigationBar)
            }
            .tabItem { Label(AppTab.train.title, systemImage: "dumbbell.fill") }
            .tag(AppTab.train)

            NavigationStack { Color.clear }
                .tabItem { Label(AppTab.routines.title, systemImage: "list.number") }
                .tag(AppTab.routines)
            NavigationStack { Color.clear }
                .tabItem { Label(AppTab.progress.title, systemImage: "chart.xyaxis.line") }
                .tag(AppTab.progress)
            NavigationStack { Color.clear }
                .tabItem { Label(AppTab.posture.title, systemImage: "figure.stand") }
                .tag(AppTab.posture)
            NavigationStack { Color.clear }
                .tabItem { Label(AppTab.settings.title, systemImage: "gearshape.fill") }
                .tag(AppTab.settings)
        }
        .tint(Color(hex: TabBarStyle.design.tintHex(for: .train)))
    }

    private static func tile(_ id: ExerciseID, target: String) -> TrainExerciseTile {
        let exercise = ExerciseCatalog.definition(for: id)!
        return TrainExerciseTile(
            id: id,
            name: exercise.presentation.shortName,
            target: target,
            gradient: exercise.presentation.gradient,
            symbolName: exercise.presentation.symbolName
        )
    }
}
