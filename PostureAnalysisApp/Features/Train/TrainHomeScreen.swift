import SwiftUI

struct TrainHomeScreen: View {
    let state: TrainHomeState
    let send: (TrainHomeIntent) -> Void
    var initialScrollOffset: CGFloat? = nil

    @Environment(\.motionPolicy) private var motionPolicy
    @Environment(\.dynamicTypeSize) var dynamicTypeSize
    @Environment(\.windowShape) var windowShape
    @Environment(\.windowChrome) private var windowChrome
    @State private var tabRootScrollOffset: CGFloat = 0
    @State private var tabRootTitleFrame: CGRect = .zero
    /// Home's window and its safe area, measured below; zero until the first measurement.
    @State private var window = MeasuredWindow()

    /// Where Home's parts stand for this window's shape and text size.
    var homeLayout: HomeLayout {
        HomeLayout.make(chrome: windowChrome.fitted(size: window.size, safeInsets: window.insets, shape: windowShape),
                        isAccessibilitySize: dynamicTypeSize.isAccessibilitySize)
    }

    /// The seven opening layers, in order: heading, hero, training, cycle, Quick Start title, exercises, tab bar.
    /// The heading (0), hero picture and button (1) and cycle record (3) now live in the hero; the tab bar (layer 6)
    /// belongs to the shell. Once the opening has settled no layer carries a transform, blur or opacity modifier.
    var body: some View {
        screen
        .designAnchor("train.container", role: .container)
        .onPreferenceChange(TabRootScrollOffsetPreferenceKey.self) { tabRootScrollOffset = $0 }
        .onPreferenceChange(TabRootTitleFramePreferenceKey.self) { tabRootTitleFrame = $0 }
        .animation(motionPolicy == .reduced ? nil : .easeInOut(duration: 0.18), value: isTabRootHeaderCollapsed)
        .toolbar(.hidden, for: .navigationBar)
        // Exactly the space offered, however wide the content insists on being. Sideways the column's place comes from
        // this width, so measuring the content's own width made the two grow each other for ever at the largest text.
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)
        // Measured in a background, so Home keeps its identity and its layout; only a foldable reads it.
        .background {
            // Inside the safe area, so its insets are real; the window is its size plus them.
            GeometryReader { proxy in
                let insets = proxy.safeAreaInsets
                let size = CGSize(width: proxy.size.width + insets.leading + insets.trailing,
                                  height: proxy.size.height + insets.top + insets.bottom)
                Color.clear
                    .onChange(of: MeasuredWindow(size: size, insets: insets), initial: true) { _, new in
                        window = new
                    }
            }
            .allowsHitTesting(false)
        }
        .sheet(isPresented: routinePickerBinding) {
            routinePickerSheet
        }
        .preferredColorScheme(.light)
        .onAppear { send(.appeared) }
    }

    private var screen: some View {
        ZStack(alignment: .top) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    companionHero
                    VStack(alignment: .leading, spacing: HomeStyle.sectionSpacing) {
                        if state.showsPersonaIntro {
                            PersonaIntroCard(
                                onDismiss: { send(.dismissPersonaIntro) },
                                onOpenSettings: { send(.openPersonaSettings) },
                                appearance: .light
                            )
                        }
                        adaptiveTraining
                            .openingLayer(2)
                        quickStartHeader
                            .openingLayer(4)
                        VStack(alignment: .leading, spacing: HomeStyle.tightSpacing) {
                            quickStartGrid
                            if let lastWorkout = state.lastWorkout {
                                lastWorkoutCard(lastWorkout)
                            }
                        }
                        .openingLayer(5)
                    }
                    .padding(.horizontal, HomeStyle.margin)
                    .padding(.horizontal, homeLayout.sideInset)
                    .padding(.leading, homeLayout.columnLeading)
                    .padding(.top, HomeStyle.sectionSpacing + homeLayout.contentTopGap)
                    .padding(.bottom, 20)
                }
                .storyDissolve()
                .offsetIfNeeded(y: initialScrollOffset.map { -$0 })
                .coordinateSpace(name: "train.content")
                .background {
                    GeometryReader { proxy in
                        Color.clear.preference(
                            key: TabRootScrollOffsetPreferenceKey.self,
                            value: -proxy.frame(in: .named("train.scroll")).minY
                        )
                    }
                }
                .designAuditScrollContent("train")
            }
            .coordinateSpace(name: "train.scroll")
            .scrollIndicators(.hidden)
            .designAuditScrollViewport("train")

            if isTabRootHeaderCollapsed {
                tabRootHeader(compact: true)
                    .padding(.horizontal, homeLayout.sideInset)
                    .padding(.leading, homeLayout.columnLeading)
                    .transition(.blurFade)
                    .zIndex(1)
            }
        }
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
                    TapButton(action: { send(.selectRoutine(routine.id)) }) {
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
                    TapButton("Done", cue: .menuBack) { send(.dismissRoutinePicker) }
                        .foregroundStyle(RePhaseColors.navSelected)
                }
            }
        }
        .preferredColorScheme(.light)
        .presentationDetents([.medium, .large])
        .fullWidthSheet(background: RePhaseColors.porcelain, cornerRadius: 28)
    }

    private var routinePickerBinding: Binding<Bool> {
        Binding(
            get: { state.isRoutinePickerPresented },
            set: { if !$0 { send(.dismissRoutinePicker) } }
        )
    }
}

/// A window's size with its safe areas, and those safe areas.
private struct MeasuredWindow: Equatable {
    var size: CGSize = .zero
    var insets = EdgeInsets()
}
