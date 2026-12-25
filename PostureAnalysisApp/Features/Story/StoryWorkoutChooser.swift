import SwiftUI

/// Which page of the chooser is open. The chooser owns it and hands it to the player, whose Back in the dock strip and
/// the chooser's own beside the title then do one and the same thing.
@MainActor @Observable
final class StoryChooserPages {
    private(set) var page: StoryWorkoutChooser.Page

    init(_ page: StoryWorkoutChooser.Page) { self.page = page }

    func open(_ next: StoryWorkoutChooser.Page) { page = next }

    /// Back to the first page, with the sound of it. On it already nothing happens: a Back that is fading out still takes a
    /// second quick tap.
    func back(animation: Animation?, play: PlayCueAction) {
        guard page != .root else { return }
        play(.menuBack)
        withAnimation(animation) { page = .root }
    }
}

extension StoryChooserPages: Equatable {
    nonisolated static func == (first: StoryChooserPages, second: StoryChooserPages) -> Bool { first === second }
}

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

    @State private var pages: StoryChooserPages
    @Environment(\.effectiveReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.storyChoicesFillTheirRegion) private var fillsRegion
    @Environment(\.playCue) private var playCue
    /// Where the choices and ways out stand in the scrolling content, for cutting it part way through one.
    @State private var rows: [ClosedRange<CGFloat>] = []
    /// Three choices stand side by side only where each gets this much, more at larger text.
    @ScaledMetric(relativeTo: .body) private var minimumColumn: CGFloat = 160

    static let choiceHeight: CGFloat = 56
    static let gap: CGFloat = 10
    /// A list shows at most three and a half rows, about as tall as the first page, unless the chooser has a region of its
    /// own to fill.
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
        _pages = State(initialValue: StoryChooserPages(page))
        self.onLaunch = onLaunch
        self.onUse = onUse
        self.onNotToday = onNotToday
        self.onNeverMind = onNeverMind
    }

    private var page: Page { pages.page }

    var body: some View {
        // At the accessibility sizes the title and the ways out would leave the choices no room, so all of it scrolls.
        let scrollsAll = typeSize.isAccessibilitySize
        VStack(alignment: .leading, spacing: Self.gap) {
            if !scrollsAll { header }
            CappedHeight(maximum: page == .root || scrollsAll || fillsRegion ? .infinity : Self.listHeight, rows: rows) {
                ScrollView {
                    VStack(alignment: .leading, spacing: Self.gap) {
                        if scrollsAll { header }
                        ChoiceRows(minimumColumn: minimumColumn) { choices }
                        if scrollsAll { footer }
                    }
                    .coordinateSpace(.named(RowsKey.space))
                    .designAuditScrollContent("story.choices")
                }
                .scrollBounceBehavior(.basedOnSize)
                .designAuditScrollViewport("story.choices")
            }
            // Each page starts from its top.
            .id(page)
            // Measured in the same frame the page appears in, so the sheet still grows in one movement.
            .onPreferenceChange(RowsKey.self) { found in
                withAnimation(growth) { rows = found.sorted { $0.lowerBound < $1.lowerBound } }
            }
            if !scrollsAll { footer }
        }
        .padding(16)
        .modifier(ChooserBox())
        .rePhasePanel()
        .preference(key: ChooserKey.self, value: ChooserKey.Value(page: page))
        .preference(key: ChooserPagesKey.self, value: pages)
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
            TapButton(cue: nil, action: { pages.back(animation: growth, play: playCue) }) {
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
    private func open(_ next: Page) { withAnimation(growth) { pages.open(next) } }

    private var growth: Animation? {
        reduceMotion ? nil : .easeInOut(duration: StoryLayout.growSeconds).freezingWhenInactive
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
        .background(GeometryReader { proxy in
            let frame = proxy.frame(in: .named(RowsKey.space))
            Color.clear.preference(key: RowsKey.self, value: [frame.minY...max(frame.minY, frame.maxY)])
        })
        .accessibilityIdentifier("story.workout.\(id)")
        .designAnchor("story.workout.\(id)", role: .control)
    }
}

private struct StoryChoicesFillTheirRegionKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// True where the chooser covers nothing (`StoryLayout.choicesFillRegion`): a list may be as long as the room there.
    var storyChoicesFillTheirRegion: Bool {
        get { self[StoryChoicesFillTheirRegionKey.self] }
        set { self[StoryChoicesFillTheirRegionKey.self] = newValue }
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

/// The chooser's page, which it says itself, and its box's height as drawn, which the player measures; 0 while reading.
struct ChooserKey: SwiftUI.PreferenceKey {
    struct Value: Equatable {
        var page: StoryWorkoutChooser.Page?
        var height: CGFloat = 0
    }

    static let defaultValue = Value()
    static func reduce(value: inout Value, nextValue: () -> Value) {
        let next = nextValue()
        value = Value(page: value.page ?? next.page, height: max(value.height, next.height))
    }
}

/// The chooser's open page, for the player's Back in the dock strip; nil without a chooser.
struct ChooserPagesKey: SwiftUI.PreferenceKey {
    static let defaultValue: StoryChooserPages? = nil
    static func reduce(value: inout StoryChooserPages?, nextValue: () -> StoryChooserPages?) {
        value = value ?? nextValue()
    }
}

/// The rows of a page, in its content's own coordinates.
private struct RowsKey: SwiftUI.PreferenceKey {
    static let space = "story.choices.rows"
    static let defaultValue: [ClosedRange<CGFloat>] = []
    static func reduce(value: inout [ClosedRange<CGFloat>], nextValue: () -> [ClosedRange<CGFloat>]) {
        value += nextValue()
    }
}

/// Fills the height it is offered, unless its content is cut: then only as tall as that content settles for.
private struct ChooserBox: ViewModifier {
    func body(content: Content) -> some View { Box { content } }

    private struct Box: Layout {
        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            guard let subview = subviews.first else { return .zero }
            let whole = subview.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
            let width = proposal.width ?? whole.width
            guard let height = proposal.height else { return CGSize(width: width, height: whole.height) }
            guard whole.height > height + 0.01 else { return CGSize(width: width, height: height) }
            return CGSize(width: width, height: min(height, subview.sizeThatFits(proposal).height))
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
        }
    }
}

/// As tall as its content, up to `maximum`: a scroll view in it only scrolls when there is more than that. Content that
/// is cut is cut part way through one of its `rows`, so it reads as scrolling.
struct CappedHeight: Layout {
    var maximum: CGFloat = .infinity
    var rows: [ClosedRange<CGFloat>] = []

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let subview = subviews.first else { return .zero }
        let ideal = subview.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        let room = min(maximum, proposal.height ?? maximum)
        return CGSize(width: proposal.width ?? ideal.width,
                      height: ideal.height <= room + 0.01 ? ideal.height : Self.cut(rows, room: room))
    }

    /// The most of `room` whose end shows between a quarter and three quarters of a row.
    static func cut(_ rows: [ClosedRange<CGFloat>], room: CGFloat) -> CGFloat {
        func depth(_ row: ClosedRange<CGFloat>, _ share: CGFloat) -> CGFloat {
            row.lowerBound + share * (row.upperBound - row.lowerBound)
        }
        guard let row = rows.last(where: { depth($0, 0.25) <= room }) else { return max(0, room) }
        return min(room, depth(row, 0.75))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin,
                              proposal: ProposedViewSize(width: bounds.width, height: bounds.height))
    }
}
