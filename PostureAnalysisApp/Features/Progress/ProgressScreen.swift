import SwiftUI

struct ProgressScreen: View {
    let viewModel: ProgressViewModel

    @Environment(\.motionPolicy) private var motionPolicy
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var scrollOffset: CGFloat = 0
    @State private var titleFrame: CGRect = .zero

    private let palette = ColorTokens.palette(for: .light)
    /// Makes the 20 pt "See all" text a 44 pt target; more above, as the first row starts 8 pt below.
    private static let seeAllOutset = EdgeInsets(top: 18, leading: 0, bottom: 7, trailing: 0)

    var body: some View {
        ZStack(alignment: .top) {
            ScrollView {
                VStack(spacing: 0) {
                    tabRootHeader(compact: false)
                    VStack(spacing: 18) {
                        weekCard.restsClear(in: "progress.content")
                        if viewModel.state.showsChartPlaceholders {
                            workoutsChartCard.restsClear(in: "progress.content")
                            weightChartCard.restsClear(in: "progress.content")
                        }
                        recentSection
                        postureCard.restsClear(in: "progress.content")
                        if !viewModel.state.story.isEmpty {
                            storySection
                        }
                    }
                    .padding(.top, 14)
                }
                .padding(.horizontal, Metrics.Spacing.screenMargin)
                .hardwareColumn(margin: Metrics.Spacing.screenMargin)
                .padding(.top, 4)
                .padding(.bottom, 20)
                .coordinateSpace(name: "progress.content")
                .background {
                    GeometryReader { proxy in
                        Color.clear.preference(
                            key: TabRootScrollOffsetPreferenceKey.self,
                            value: -proxy.frame(in: .named("progress.scroll")).minY
                        )
                    }
                }
                .designAuditScrollContent("progress")
            }
            .coordinateSpace(name: "progress.scroll")
            .scrollIndicators(.hidden)
            .designAuditScrollViewport("progress")

            if isHeaderCollapsed {
                tabRootHeader(compact: true)
                    .hardwareColumn(margin: Metrics.Spacing.screenMargin)
                    .transition(.blurFade)
                    .zIndex(1)
            }
        }
        .onPreferenceChange(TabRootScrollOffsetPreferenceKey.self) { scrollOffset = $0 }
        .onPreferenceChange(TabRootTitleFramePreferenceKey.self) { titleFrame = $0 }
        .animation(motionPolicy == .reduced ? nil : .easeInOut(duration: 0.18), value: isHeaderCollapsed)
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { viewModel.send(.appeared) }
        .lightMenuScreen()
    }

    private var isHeaderCollapsed: Bool {
        TabRootHeaderCollapse.shouldShowCompactBar(scrollOffset: scrollOffset, titleFrame: titleFrame)
    }

    @ViewBuilder
    private func tabRootHeader(compact: Bool) -> some View {
        let header = TabRootHeader(
            title: "Progress",
            height: nil,
            alignment: .top,
            compactBarAnchor: "progress.compactBar",
            appearance: .light,
            leading: {
                Text("Progress")
                    .font(HomeStyle.homeTitle)
                    .foregroundStyle(palette.textPrimary)
                    .designAnchor("progress.title", role: .text, reference: Text("Progress").font(HomeStyle.homeTitle))
                    .frame(minHeight: 40, alignment: .center)
                    .restsClear(in: "progress.content")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 20)
                    .padding(.bottom, 4)
                    .tabRootTitleFrame(in: "progress.content")
            },
            largeTrailing: { EmptyView() },
            compactTrailing: { EmptyView() }
        )
        if compact { header.compactBar } else { header }
    }

    private var weekCard: some View {
        VStack(spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("This week")
                    .font(HomeStyle.metadata)
                    .tracking(1)
                    .textCase(.uppercase)
                    .foregroundStyle(palette.textPrimary)
                Spacer()
                Text(viewModel.state.weeklyStats.weekRangeLabel)
                    .font(HomeStyle.metadata)
                    .foregroundStyle(palette.textSecondary)
            }

            // Four abreast cut "Workouts" short at the accessibility text sizes, so there they stand two by two.
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: 6) {
                    HStack(spacing: 6) { workoutsMetric; setsMetric }
                    HStack(spacing: 6) { repsMetric; timeMetric }
                }
            } else {
                HStack(spacing: 6) { workoutsMetric; setsMetric; repsMetric; timeMetric }
            }

            HStack(spacing: 6) {
                let labels = ["M", "T", "W", "T", "F", "S", "S"]
                ForEach(labels.indices, id: \.self) { index in
                    VStack(spacing: 4) {
                        ZStack {
                            let isActive = viewModel.state.weeklyStats.activeDays[index]
                            let isToday = index == viewModel.state.weeklyStats.todayIndex
                            Circle()
                                .fill(isActive ? RePhaseColors.buttonStart : Color.white.opacity(isToday ? 0.9 : 0.55))
                            if isToday && !isActive {
                                Circle().strokeBorder(RePhaseColors.buttonStart, lineWidth: 2)
                            }
                            if isActive {
                                Image(material: "check")
                                    .font(.system(size: 17, weight: .bold))
                                    .foregroundStyle(.white)
                            }
                        }
                        .frame(width: 32, height: 32)
                        Text(labels[index])
                            .font(HomeStyle.caption)
                            .foregroundStyle(palette.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity)
        .frame(minHeight: 174)
        .background {
            RePhasePanelShape()
                .fill(RePhaseColors.heroGradient)
                .overlay(RePhasePanelShape().stroke(Color.white, lineWidth: 1))
        }
        .designAnchor("progress.week")
    }

    private var workoutsMetric: some View {
        metric(value: String(viewModel.state.weeklyStats.workoutCount), title: "Workouts",
               anchor: "progress.stats.workouts")
    }

    private var setsMetric: some View {
        metric(value: String(viewModel.state.weeklyStats.setCount), title: "Sets", anchor: "progress.stats.sets")
    }

    private var repsMetric: some View {
        metric(value: String(viewModel.state.weeklyStats.repCount), title: "Reps", anchor: "progress.stats.reps")
    }

    private var timeMetric: some View {
        metric(value: viewModel.state.weeklyStats.durationLabel, title: "Time", anchor: nil)
    }

    private func metric(value: String, title: String, anchor: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(HomeStyle.serif(.title))
                .monospacedDigit()
                .foregroundStyle(palette.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .modifier(OptionalDesignAnchor(name: anchor))
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(title)
                .font(HomeStyle.caption)
                .foregroundStyle(palette.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .designAnchor("progress.stats.title.\(title)", role: .text,
                              reference: Text(title).font(HomeStyle.caption), singleLine: true, minimumScale: 0.5)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var workoutsChartCard: some View {
        VStack(spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Workouts per week")
                    .font(HomeStyle.serif(.headline, weight: .medium))
                    .foregroundStyle(palette.textPrimary)
                Spacer()
                Text("last 6 weeks")
                    .font(HomeStyle.metadata)
                    .foregroundStyle(palette.textMuted)
            }
            Color.clear
                .frame(height: 110)
                .accessibilityHidden(true)
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .frame(minHeight: 176)
        .homeGlass(opacity: 0.6)
        .designAnchor("progress.activity")
    }

    private var weightChartCard: some View {
        VStack(spacing: 12) {
            // Stacked when the two don't fit side by side (large text sizes).
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    weightTitle.lineLimit(1)
                    Spacer(minLength: 8)
                    weightChange
                }
                VStack(alignment: .leading, spacing: 4) {
                    weightTitle
                    weightChange
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Color.clear
                .frame(height: 70)
                .accessibilityHidden(true)
            Text("Heaviest weight per session · last 6 sessions")
                .font(HomeStyle.metadata)
                .foregroundStyle(palette.textMuted)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .frame(minHeight: 164)
        .homeGlass(opacity: 0.6)
        .designAnchor("progress.weight")
    }

    private var weightTitle: some View {
        Text("Shoulder Press weight")
            .font(HomeStyle.serif(.headline, weight: .medium))
            .foregroundStyle(palette.textPrimary)
    }

    private var weightChange: some View {
        Text("15 → 20 lb")
            .font(HomeStyle.metadata)
            .foregroundStyle(palette.success)
            .lineLimit(1)
    }

    private var recentSection: some View {
        VStack(spacing: 8) {
            HStack(alignment: .center) {
                Text("Recent workouts")
                    .font(HomeStyle.sectionHeading)
                    .foregroundStyle(palette.textPrimary)
                    .designAnchor("progress.recent")
                Spacer()
                TapButton(action: { viewModel.send(.openHistory) }) {
                    Text("See all").tapArea(Self.seeAllOutset)
                }
                .font(HomeStyle.button)
                .foregroundStyle(palette.tabActive)
                .buttonStyle(.tap(.control))
                .designAnchor("progress.seeAll", role: .control)
                .padding(Self.seeAllOutset.negated)
            }
            .restsClear(in: "progress.content")
            ForEach(Array(viewModel.state.recentWorkouts.enumerated()), id: \.element.id) { index, workout in
                TapButton(action: { viewModel.send(.openHistory) }) {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(workout.name)
                                .font(HomeStyle.sans(.body, weight: .medium))
                                .foregroundStyle(palette.textPrimary)
                            Text(workout.meta)
                                .font(HomeStyle.metadata)
                                .foregroundStyle(palette.textSecondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Text(workout.day)
                            .font(HomeStyle.metadata)
                            .foregroundStyle(palette.textMuted)
                    }
                    .padding(.leading, 18)
                    .overlay(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(recentColor(for: workout, index: index))
                            .frame(width: 6)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, minHeight: 62)
                    .homeGlass(opacity: 0.6)
                    .contentShape(RePhasePanelShape())
                }
                .buttonStyle(.tap(.card))
                .designAnchor(index == 0 ? "progress.workout.upperBody" : index == 1 ? "progress.workout.quickStrength" : "progress.workout.recent\(index)",
                              role: .control)
                .restsClear(in: "progress.content")
            }
        }
    }

    private func recentColor(for workout: WeeklyStats.RecentWorkout, index: Int) -> Color {
        switch workout.name {
        case "Upper Body":
            return RePhaseColors.buttonStart
        case "Quick Strength":
            return RePhaseColors.panelAccent
        default:
            return index.isMultiple(of: 2) ? RePhaseColors.sentimentalBlue : RePhaseColors.navSelected
        }
    }

    private var postureCard: some View {
        TapButton(action: { viewModel.send(.openPosture) }) {
            HStack(spacing: 12) {
                Image(material: "accessibility_new")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(RePhaseColors.buttonGradient, in: RePhaseButtonShape())
                VStack(alignment: .leading, spacing: 2) {
                    Text("Posture")
                        .font(HomeStyle.sans(.body, weight: .medium))
                        .foregroundStyle(palette.textPrimary)
                    Text(viewModel.state.postureSummary)
                        .font(HomeStyle.metadata)
                        .foregroundStyle(palette.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(material: "chevron_right")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(palette.textSubtle)
            }
            .padding(14)
            .frame(maxWidth: .infinity)
            .homeGlass(opacity: 0.6)
            .contentShape(RePhasePanelShape())
        }
        .buttonStyle(.tap(.card))
        .designAnchor("progress.posture", role: .control)
    }

    /// Past weeks' grades and the scenes already seen. Each row opens a replay, which changes nothing.
    private var storySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Story")
                .font(HomeStyle.sectionHeading)
                .foregroundStyle(palette.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text(ProgressStoryState.branchNote)
                .font(HomeStyle.metadata)
                .foregroundStyle(palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(viewModel.state.story.weeks) { week in
                storyRow(title: week.title, detail: week.detail, id: "progress.story.week\(week.id)") {
                    viewModel.send(.replayRating(week.id))
                }
            }
            ForEach(viewModel.state.story.scenes) { scene in
                storyRow(title: scene.title, detail: "Replay", id: "progress.story.scene.\(scene.id)") {
                    viewModel.send(.replayScene(scene.id))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .designAnchor("progress.story")
    }

    private func storyRow(title: String, detail: String, id: String, action: @escaping () -> Void) -> some View {
        // No cue of its own: a row opens the story, and the shell plays .storyContinue.
        TapButton(cue: nil, action: action) {
            HStack(spacing: 12) {
                Text(title)
                    .font(HomeStyle.sans(.body, weight: .medium))
                    .foregroundStyle(palette.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(detail)
                    .font(HomeStyle.metadata)
                    .foregroundStyle(palette.textSecondary)
            }
            .padding(14)
            .frame(minHeight: 44)
            .homeGlass(opacity: 0.6)
            .contentShape(RePhasePanelShape())
        }
        .buttonStyle(.tap(.card))
        .accessibilityIdentifier(id)
        .designAnchor(id, role: .control)
        .restsClear(in: "progress.content")
    }
}

private struct OptionalDesignAnchor: ViewModifier {
    let name: String?

    @ViewBuilder
    func body(content: Content) -> some View {
        if let name { content.designAnchor(name) }
        else { content }
    }
}
