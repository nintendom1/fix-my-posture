import SwiftUI

struct TrainHomeScreen: View {
    let state: TrainHomeState
    let send: (TrainHomeIntent) -> Void
    var initialScrollOffset: CGFloat? = nil

    @Environment(\.motionPolicy) private var motionPolicy
    @Environment(\.dynamicTypeSize) var dynamicTypeSize
    @State private var tabRootScrollOffset: CGFloat = 0
    @State private var tabRootTitleFrame: CGRect = .zero

    /// The seven opening layers, in order: heading, hero, training, cycle, Quick Start title, exercises, tab bar.
    /// The tab bar (layer 6) belongs to the shell; the other six are applied here.
    var body: some View {
        ZStack(alignment: .top) {
            ScrollView {
                VStack(alignment: .leading, spacing: HomeStyle.sectionSpacing) {
                    tabRootHeader(compact: false)
                        .openingLayer(0)
                    if state.showsPersonaIntro {
                        PersonaIntroCard(
                            onDismiss: { send(.dismissPersonaIntro) },
                            onOpenSettings: { send(.openPersonaSettings) },
                            appearance: .light
                        )
                    }
                    companionHero
                        .openingLayer(1)
                    adaptiveTraining
                        .openingLayer(2)
                    HomeCycleRecordView(story: state.story)
                        .designAnchor("train.cycleRecord")
                        .openingLayer(3)
                    quickStartHeader
                        .openingLayer(4)
                    VStack(alignment: .leading, spacing: HomeStyle.sectionSpacing) {
                        quickStartGrid
                        if let lastWorkout = state.lastWorkout {
                            lastWorkoutCard(lastWorkout)
                        }
                    }
                    .openingLayer(5)
                }
                .padding(.horizontal, HomeStyle.margin)
                .padding(.top, 4)
                .padding(.bottom, 20)
                .offset(y: -(initialScrollOffset ?? 0))
                .coordinateSpace(name: "train.content")
                .background {
                    GeometryReader { proxy in
                        Color.clear.preference(
                            key: TabRootScrollOffsetPreferenceKey.self,
                            value: -proxy.frame(in: .named("train.scroll")).minY
                        )
                    }
                }
            }
            .coordinateSpace(name: "train.scroll")
            .scrollIndicators(.hidden)

            if isTabRootHeaderCollapsed {
                tabRootHeader(compact: true)
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .storyDissolve()
        .onPreferenceChange(TabRootScrollOffsetPreferenceKey.self) { tabRootScrollOffset = $0 }
        .onPreferenceChange(TabRootTitleFramePreferenceKey.self) { tabRootTitleFrame = $0 }
        .animation(motionPolicy == .reduced ? nil : .easeInOut(duration: 0.18), value: isTabRootHeaderCollapsed)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: routinePickerBinding) {
            routinePickerSheet
        }
        .preferredColorScheme(.light)
        .onAppear { send(.appeared) }
    }

    private var isTabRootHeaderCollapsed: Bool {
        TabRootHeaderCollapse.shouldShowCompactBar(
            scrollOffset: tabRootScrollOffset,
            titleFrame: tabRootTitleFrame
        )
    }

    private var routinePickerSheet: some View {
        NavigationStack {
            List {
                ForEach(state.routineChoices, id: \.id) { routine in
                    Button { send(.selectRoutine(routine.id)) } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(routine.name)
                                .font(HomeStyle.serif(.headline))
                                .foregroundStyle(HomeStyle.ink)
                            Text(routine.summaryWithEstimate)
                                .font(HomeStyle.sans(.subheadline))
                                .foregroundStyle(HomeStyle.muted)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .listRowBackground(Color.white.opacity(0.7))
                }
            }
            .scrollContentBackground(.hidden)
            .background(RePhaseColors.porcelain)
            .navigationTitle("Pick another routine")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { send(.dismissRoutinePicker) }
                        .foregroundStyle(RePhaseColors.navSelected)
                }
            }
        }
        .preferredColorScheme(.light)
        .presentationDetents([.medium, .large])
        .presentationCornerRadius(28)
        .presentationBackground(RePhaseColors.porcelain)
    }

    private var routinePickerBinding: Binding<Bool> {
        Binding(
            get: { state.isRoutinePickerPresented },
            set: { if !$0 { send(.dismissRoutinePicker) } }
        )
    }
}
