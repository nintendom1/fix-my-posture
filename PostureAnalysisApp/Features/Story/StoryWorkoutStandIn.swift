import SwiftUI

/// The workout step's chooser, shown while the scene waits: Today's Session, a routine, Quick Start, today's unused
/// workout, or "Not today". Every list has Back at its top, and the first page has "Never mind", which leaves the
/// step without recording anything; both stay put while the choices scroll. The same on every iPhone: only the width it
/// is given decides how many choices stand side by side.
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
    @Environment(\.effectiveReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Three choices stand side by side only where each gets this much, more at larger text.
    @ScaledMetric(relativeTo: .body) private var minimumColumn: CGFloat = 160

    static let choiceHeight: CGFloat = 56
    static let gap: CGFloat = 10
    /// A list shows three and a half rows, about as tall as the first page, and stops part way through one, so it reads
    /// as scrolling.
    private static let listHeight = 3.5 * choiceHeight + 3 * gap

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

    var body: some View {
        // At the accessibility sizes the title and the ways out would leave the choices no room, so all of it scrolls.
        let scrollsAll = typeSize.isAccessibilitySize
        VStack(alignment: .leading, spacing: Self.gap) {
            if !scrollsAll { header }
            CappedHeight(maximum: page == .root || scrollsAll ? .infinity : Self.listHeight) {
                ScrollView {
                    VStack(alignment: .leading, spacing: Self.gap) {
                        if scrollsAll { header }
                        ChoiceRows(minimumColumn: minimumColumn) { choices }
                        if scrollsAll { footer }
                    }
                    .designAuditScrollContent("story.choices")
                }
                .scrollBounceBehavior(.basedOnSize)
                .designAuditScrollViewport("story.choices")
            }
            // Each page starts from its top.
            .id(page)
            if !scrollsAll { footer }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .rePhasePanel()
        .designAnchor("story.workout")
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Self.gap) { headerParts }
            VStack(alignment: .leading, spacing: 0) { headerParts }
        }
    }

    @ViewBuilder
    private var headerParts: some View {
        if page != .root {
            TapButton(cue: .menuBack, action: { open(.root) }) {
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
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
            .designAnchor("story.workout.title", role: .text, reference: Text(title).font(HomeStyle.sectionHeading))
    }

    /// The two ways out sit under the choices, side by side when they fit, with any launch problem below.
    @ViewBuilder
    private var footer: some View {
        if page == .root {
            ViewThatFits(in: .horizontal) {
                // At its own height, so the pair is as tall as the taller of the two and no more.
                HStack(spacing: Self.gap) { ways }.fixedSize(horizontal: false, vertical: true)
                VStack(spacing: Self.gap) { ways }.fixedSize(horizontal: false, vertical: true)
            }
        }
        if let problem {
            Text(problem)
                .font(HomeStyle.body)
                .foregroundStyle(HomeStyle.muted)
        }
    }

    /// The sheet grows or shrinks to the page.
    private func open(_ next: Page) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: StoryLayout.growSeconds).freezingWhenInactive) {
            page = next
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
        switch page {
        case .root:
            if let latest = unused.last {
                button("Use today's workout", id: "useToday") { onUse(latest) }
            }
            if let today { button(today.title, id: "today") { onLaunch(today.option) } }
            if !routines.isEmpty { button("A routine", id: "routines") { open(.routines) } }
            button("Quick Start", id: "quickStart") { open(.quickStart) }
        case .routines:
            entries(routines)
        case .quickStart:
            entries(exercises)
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
        button("Not today", id: "notToday", isWayOut: true, action: onNotToday)
        button("Never mind", id: "neverMind", isWayOut: true, cue: .menuBack, action: onNeverMind)
    }

    private func button(_ label: String, id: String, isWayOut: Bool = false, cue: SynthCue = .menuSelect,
                        action: @escaping () -> Void) -> some View {
        TapButton(cue: cue, action: action) {
            Text(label)
                .multilineTextAlignment(.center)
                .designAnchor("story.workout.\(id).label", role: .text, reference: Text(label))
                .padding(.vertical, 6)
                // Fills its row, so a longer name beside it leaves no short button.
                .frame(maxWidth: .infinity, minHeight: isWayOut ? HomeStyle.minimumTouchTarget : Self.choiceHeight,
                       maxHeight: .infinity)
        }
        .buttonStyle(.rePhasePrimary)
        .accessibilityIdentifier("story.workout.\(id)")
        .designAnchor("story.workout.\(id)", role: .control)
    }
}

/// The choices in rows of equal cells: three across where the width holds three of `minimumColumn` and their gaps, else
/// one above the other.
private struct ChoiceRows: Layout {
    let minimumColumn: CGFloat

    private func cells(_ subviews: Subviews, width: CGFloat) -> (frames: [CGRect], height: CGFloat) {
        let gap = StoryWorkoutChooser.gap
        let columns = width >= 3 * minimumColumn + 2 * gap ? min(3, max(1, subviews.count)) : 1
        let cell = (width - CGFloat(columns - 1) * gap) / CGFloat(columns)
        var frames: [CGRect] = []
        var y: CGFloat = 0
        for start in stride(from: 0, to: subviews.count, by: columns) {
            let row = subviews[start..<min(start + columns, subviews.count)]
            let height = row.map { $0.sizeThatFits(.init(width: cell, height: nil)).height }.max() ?? 0
            for column in 0..<row.count {
                frames.append(CGRect(x: CGFloat(column) * (cell + gap), y: y, width: cell, height: height))
            }
            y += height + gap
        }
        return (frames, max(0, y - gap))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions().width
        return CGSize(width: width, height: cells(subviews, width: width).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, cells(subviews, width: bounds.width).frames) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                          proposal: ProposedViewSize(frame.size))
        }
    }
}

/// As tall as its content, up to `maximum`: a scroll view in it only scrolls when there is more than that.
struct CappedHeight: Layout {
    var maximum: CGFloat = .infinity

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
