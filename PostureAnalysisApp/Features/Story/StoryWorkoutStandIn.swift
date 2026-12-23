import SwiftUI

/// The workout step's chooser, shown while the scene waits: Today's Session, a routine, Quick Start, today's unused
/// workout, or "Not today". Every list has Back at its top, and the first page has "Never mind", which leaves the
/// step without recording anything; both stay put while the choices scroll.
private struct StoryChoicesStyleKey: EnvironmentKey {
    static let defaultValue = StoryChoicesStyle.standard
}

private struct StoryChoicesSolidKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// True when the chooser carries its own solid porcelain, because the ground is not under it.
    var storyChoicesSolid: Bool {
        get { self[StoryChoicesSolidKey.self] }
        set { self[StoryChoicesSolidKey.self] = newValue }
    }

    /// How large the chooser is drawn: as on a phone, or in the big box of tent mode and the sideways windows.
    var storyChoicesStyle: StoryChoicesStyle {
        get { self[StoryChoicesStyleKey.self] }
        set { self[StoryChoicesStyleKey.self] = newValue }
    }
}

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
    @Environment(\.storyChoicesStyle) private var style
    @Environment(\.storyChoicesSolid) private var solid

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

    private var big: Bool { style.resizes }

    private var choicesMaximum: CGFloat {
        if big { return page == .root ? .infinity : 10_000 }
        return min(page == .root ? rootHeight : listHeight, Self.tallest)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: big ? 10 : 12) {
            // The big root page needs no title; its box is labelled for VoiceOver below.
            if !(big && page == .root) {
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
                        .designAnchor("story.workout.back", role: .control)
                    }
                    Text(title)
                        .font(HomeStyle.sectionHeading)
                        .foregroundStyle(HomeStyle.ink)
                        .accessibilityAddTraits(.isHeader)
                }
            }
            // One scroll view in every style, so changing shape keeps its scroll position; only values differ.
            // Big: the box has a height of its own, the root page is centred in it and a list takes all the room.
            CappedHeight(maximum: choicesMaximum) {
                ScrollView { choices.designAuditScrollContent("story.choices") }
                    .scrollBounceBehavior(.basedOnSize)
                    .designAuditScrollViewport("story.choices")
            }
            // Each page starts from its top.
            .id(page)
            .frame(maxHeight: big && page != .root ? .infinity : nil, alignment: .top)
            if page == .root { waysOut }
            if let problem {
                Text(problem)
                    .font(HomeStyle.body)
                    .foregroundStyle(HomeStyle.muted)
            }
        }
        .padding(big ? 12 : 16)
        .frame(maxWidth: .infinity, maxHeight: big && page != .root ? .infinity : nil, alignment: .topLeading)
        // Where the ground is not under it (tent mode, the dock strip), it is solid porcelain under the glass.
        .background {
            if solid { RePhasePanelShape().fill(RePhaseColors.porcelain).designAnchor("story.workout.solid") }
        }
        .rePhasePanel()
        .designAnchor("story.workout")
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    /// The two ways out sit under the choices: side by side when they fit.
    @ViewBuilder
    private var waysOut: some View {
        if big {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { ways.lineLimit(1) }
                VStack(spacing: 8) { ways }
            }
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { ways }
                VStack(spacing: 10) { ways }
            }
        }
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
        VStack(spacing: big ? 8 : 10) {
            switch page {
            case .root:
                rootLayout
            case .routines:
                entries(routines)
            case .quickStart:
                entries(exercises)
            }
        }
    }

    /// The three main choices: one row when they fit (tent mode), else stacked.
    @ViewBuilder
    private var rootLayout: some View {
        if style == .tent {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { rootChoices.lineLimit(1) }
                VStack(spacing: 8) { rootChoices }
            }
        } else {
            rootChoices
        }
    }

    @ViewBuilder
    private var rootChoices: some View {
        if !unused.isEmpty, let latest = unused.last {
            button("Use today's workout", id: "useToday") { onUse(latest) }
        }
        if let today { button(today.title, id: "today") { onLaunch(today.option) } }
        if !routines.isEmpty { button("A routine", id: "routines") { page = .routines } }
        button("Quick Start", id: "quickStart") { page = .quickStart }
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
        let isWayOut = id == "notToday" || id == "neverMind"
        // The big box's choices are tall; its ways out are one step smaller.
        let height = big && isWayOut ? HomeStyle.primaryButtonHeight - 2 : style.buttonHeight
        return TapButton(cue: id == "neverMind" ? .menuBack : .menuSelect, action: action) {
            Text(label)
                .multilineTextAlignment(.center)
                .designAnchor("story.workout.\(id).label", role: .text, reference: Text(label))
                .frame(maxWidth: .infinity, minHeight: height)
        }
        .buttonStyle(.rePhasePrimary)
        .accessibilityIdentifier("story.workout.\(id)")
        .designAnchor("story.workout.\(id)", role: .control)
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
