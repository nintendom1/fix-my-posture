import SwiftUI

/// The workout step's chooser, shown while the scene waits: Today's Session, a routine, Quick Start, today's unused
/// workout, or "Not today".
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

    @State private var page = Page.root

    /// The list scrolls past this height, so the panel stays on screen.
    private static let listHeight: CGFloat = 320

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(HomeStyle.sectionHeading)
                .foregroundStyle(HomeStyle.ink)
                .accessibilityAddTraits(.isHeader)
            ViewThatFits(in: .vertical) {
                choices
                ScrollView { choices }
            }
            .frame(maxHeight: Self.listHeight)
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
                button("Not today", id: "notToday", action: onNotToday)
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
        button("Back", id: "back") { page = .root }
    }

    private func button(_ label: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: HomeStyle.minimumTouchTarget)
        }
        .buttonStyle(.rePhasePrimary)
        .accessibilityIdentifier("story.workout.\(id)")
        .designAnchor("story.workout.\(id)")
    }
}
