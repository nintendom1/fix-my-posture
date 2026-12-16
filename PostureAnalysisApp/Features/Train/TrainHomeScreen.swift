import SwiftUI

struct TrainHomeScreen: View {
    let state: TrainHomeState
    let send: (TrainHomeIntent) -> Void
    var initialScrollOffset: CGFloat? = nil

    @Environment(\.motionPolicy) private var motionPolicy
    @State private var tabRootScrollOffset: CGFloat = 0
    @State private var tabRootTitleFrame: CGRect = .zero

    private let horizontalMargin: CGFloat = 20
    let heroHeight: CGFloat = 303.5
    let tileHeight: CGFloat = 158.5

    let tileColumns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        ZStack(alignment: .top) {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                        tabRootHeader(compact: false)
                        if state.showsPersonaIntro {
                            PersonaIntroCard(
                                onDismiss: { send(.dismissPersonaIntro) },
                                onOpenSettings: { send(.openPersonaSettings) }
                            )
                        }
                        hero
                        quickStart
                        if let lastWorkout = state.lastWorkout {
                            lastWorkoutCard(lastWorkout)
                        }
                }
                .padding(.horizontal, horizontalMargin)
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
        .onPreferenceChange(TabRootScrollOffsetPreferenceKey.self) { tabRootScrollOffset = $0 }
        .onPreferenceChange(TabRootTitleFramePreferenceKey.self) { tabRootTitleFrame = $0 }
        .animation(motionPolicy == .reduced ? nil : .easeInOut(duration: 0.18), value: isTabRootHeaderCollapsed)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: routinePickerBinding) {
            routinePickerSheet
        }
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
                                .font(.headline)
                                .foregroundStyle(ColorTokens.palette().textPrimary)
                            Text(routine.summaryWithEstimate)
                                .font(.subheadline)
                                .foregroundStyle(ColorTokens.palette().textSecondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .listRowBackground(Color.white.opacity(0.06))
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color(hex: 0x1A1526))
            .navigationTitle("Pick another routine")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { send(.dismissRoutinePicker) }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationCornerRadius(28)
        .presentationBackground(Color(hex: 0x1A1526))
    }

    private var routinePickerBinding: Binding<Bool> {
        Binding(
            get: { state.isRoutinePickerPresented },
            set: { if !$0 { send(.dismissRoutinePicker) } }
        )
    }
}
