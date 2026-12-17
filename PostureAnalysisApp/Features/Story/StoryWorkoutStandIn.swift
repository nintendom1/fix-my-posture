import SwiftUI

/// The workout step's chooser, shown while the scene waits: Today's Session, a routine, Quick Start, today's unused
/// workout, or "Not today". Every list has Back at its top, and the first page has "Never mind", which leaves the
/// step without recording anything; both stay put while the choices scroll.
struct StoryWorkoutChooser: View {
    enum Page { case root, routines, quickStart }

    var today: StoryWorkoutEntry?
    var routines: [StoryWorkoutEntry] = []
    var exercises: [StoryWorkoutEntry] = []
    var unused: [WorkoutRecord] = []
    var problem: String?
    let onLaunch: (StoryWorkoutOption) -> Void
    var onUse: (WorkoutRecord) -> Void = { _ in }
    let onNotToday: () -> Void
    var onNeverMind: () -> Void = {}

    @State private var page = Page.root

    init(today: StoryWorkoutEntry? = nil, routines: [StoryWorkoutEntry] = [], exercises: [StoryWorkoutEntry] = [],
         unused: [WorkoutRecord] = [], problem: String? = nil, page: Page = .root,
         onLaunch: @escaping (StoryWorkoutOption) -> Void, onUse: @escaping (WorkoutRecord) -> Void = { _ in },
         onNotToday: @escaping () -> Void, onNeverMind: @escaping () -> Void = {}) {
        self.today = today
        self.routines = routines
        self.exercises = exercises
        self.unused = unused
        self.problem = problem
        _page = State(initialValue: page)
        self.onLaunch = onLaunch
        self.onUse = onUse
        self.onNotToday = onNotToday
        self.onNeverMind = onNeverMind
    }

    /// The choices scroll past these heights, so the panel leaves her face and the way out on screen. A list stops
    /// part way through a row, so it reads as scrolling.
    @ScaledMetric(relativeTo: .body) private var rootHeight: CGFloat = 270
    @ScaledMetric(relativeTo: .body) private var listHeight: CGFloat = 190
    private static let tallest: CGFloat = 320

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                if page != .root {
                    TapButton(cue: .menuBack, action: { page = .root }) {
                        Label("Back", systemImage: "chevron.left")
                            .font(HomeStyle.body.weight(.semibold))
                            .foregroundStyle(HomeStyle.ink)
                            .frame(minWidth: HomeStyle.minimumTouchTarget, minHeight: HomeStyle.minimumTouchTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.tap(.control))
                    .accessibilityIdentifier("story.workout.back")
                    .designAnchor("story.workout.back")
                }
                Text(title)
                    .font(HomeStyle.sectionHeading)
                    .foregroundStyle(HomeStyle.ink)
                    .accessibilityAddTraits(.isHeader)
            }
            CappedHeight(maximum: min(page == .root ? rootHeight : listHeight, Self.tallest)) {
                ScrollView { choices }
                    .scrollBounceBehavior(.basedOnSize)
            }
            // Each page starts from its top.
            .id(page)
            if page == .root {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) { ways }
                    VStack(spacing: 10) { ways }
                }
            }
            if let problem {
                Text(problem)
                    .font(HomeStyle.body)
                    .foregroundStyle(HomeStyle.muted)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .rePhasePanel()
        .designAnchor("story.workout")
        .accessibilityElement(children: .contain)
    }

    private var title: String {
        switch page {
        case .root: return "Workout"
        case .routines: return "Routines"
        case .quickStart: return "Quick Start"
        }
    }

    @ViewBuilder
    private var choices: some View {
        VStack(spacing: 10) {
            switch page {
            case .root:
                if !unused.isEmpty, let latest = unused.last {
                    button("Use today's workout", id: "useToday") { onUse(latest) }
                }
                if let today { button(today.title, id: "today") { onLaunch(today.option) } }
                if !routines.isEmpty { button("A routine", id: "routines") { page = .routines } }
                button("Quick Start", id: "quickStart") { page = .quickStart }
            case .routines:
                entries(routines)
            case .quickStart:
                entries(exercises)
            }
        }
    }

    @ViewBuilder
    private func entries(_ list: [StoryWorkoutEntry]) -> some View {
        ForEach(Array(list.enumerated()), id: \.offset) { index, entry in
            button(entry.title, id: "entry\(index)") { onLaunch(entry.option) }
        }
    }

    /// The two ways out without a workout: "Not today" plays the closing; "Never mind" just goes Home.
    @ViewBuilder
    private var ways: some View {
        button("Not today", id: "notToday", action: onNotToday)
        button("Never mind", id: "neverMind", action: onNeverMind)
    }

    private func button(_ label: String, id: String, action: @escaping () -> Void) -> some View {
        TapButton(cue: id == "neverMind" ? .menuBack : .menuSelect, action: action) {
            Text(label)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: HomeStyle.minimumTouchTarget)
        }
        .buttonStyle(.rePhasePrimary)
        .accessibilityIdentifier("story.workout.\(id)")
        .designAnchor("story.workout.\(id)")
    }
}

/// As tall as its content, up to `maximum`: a scroll view in it only scrolls when there is more than that.
private struct CappedHeight: Layout {
    let maximum: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let subview = subviews.first else { return .zero }
        let ideal = subview.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        return CGSize(width: proposal.width ?? ideal.width,
                      height: min(ideal.height, maximum, proposal.height ?? maximum))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin,
                              proposal: ProposedViewSize(width: bounds.width, height: bounds.height))
    }
}
