import SwiftUI

struct LibraryScreen: View {
    let state: LibraryState
    let send: (LibraryIntent) -> Void

    private let horizontalMargin: CGFloat = Metrics.Spacing.screenMargin

    @Environment(\.playCue) private var playCue

    private var palette: ColorPalette { ColorTokens.palette(for: .light) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                navigationHeader
                Text("Exercises")
                    .font(HomeStyle.homeTitle)
                    .foregroundStyle(palette.textPrimary)
                    .frame(maxWidth: .infinity, minHeight: 38, alignment: .leading)
                    .designAnchor("library.title")

                searchField
                filters

                if let emptyState = state.emptyState {
                    EmptyStateTile(
                        title: emptyState.title,
                        message: emptyState.message,
                        icon: "magnifyingglass",
                        actionTitle: emptyState.actionTitle,
                        action: { send(.clearFilters) },
                        appearance: .light
                    )
                } else {
                    VStack(alignment: .leading, spacing: 16) {
                        ForEach(state.groups) { group in
                            exerciseGroup(group)
                        }
                    }
                }

                Color.clear.frame(height: 20)
            }
            .padding(.horizontal, horizontalMargin)
            .padding(.top, 0)
            .padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
        .toolbar(.hidden, for: .navigationBar)
        .rePhaseMenuScreen()
        .onAppear { send(.appeared) }
    }

    private var navigationHeader: some View {
        HStack {
            Button {
                playCue(.menuBack)
                send(.back)
            } label: {
                HStack(spacing: 4) {
                    Image(material: "chevron_left")
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                    Text("Train")
                        .font(HomeStyle.button)
                }
                .foregroundStyle(palette.tabActive)
                .frame(minHeight: 36)
                .contentShape(Rectangle())
                .designAnchor("library.back")
            }
            .buttonStyle(.plain)
            .padding(.leading, -6)
            Spacer(minLength: 0)
        }
        .frame(minHeight: 44)
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(material: "search")
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(palette.textSubtle)
            TextField(state.searchPlaceholder, text: searchBinding)
                .font(HomeStyle.body)
                .foregroundStyle(palette.textPrimary)
                .textFieldStyle(.plain)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityLabel(state.searchPlaceholder)
                .accessibilityIdentifier("librarySearch")
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 44)
        .homeGlass(opacity: 0.7)
        .designAnchor("library.search")
    }

    private var filters: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(ExerciseFilterChip.allCases) { filter in
                    let isSelected = filter == state.selectedFilter
                    Button {
                        playCue(.menuSelect)
                        send(.filterSelected(filter))
                    } label: {
                        Text(filter.title)
                            .font(HomeStyle.metadata)
                            .foregroundStyle(isSelected ? Color.white : palette.filterUnselectedText)
                            .padding(.horizontal, 8)
                            .frame(minWidth: filterWidth(for: filter), minHeight: Metrics.Size.filterChipVisual)
                            .background(
                                isSelected ? palette.brand : palette.filterUnselectedBackground,
                                in: Capsule()
                            )
                            .contentShape(Rectangle().inset(by: -4))
                            .designAnchor(filterAnchor(for: filter))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    private func exerciseGroup(_ group: LibraryExerciseGroup) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(group.title)
                .font(HomeStyle.metadata)
                .tracking(1)
                .textCase(.uppercase)
                .foregroundStyle(palette.textMuted)
                .frame(minHeight: 16, alignment: .leading)
                .padding(.top, 4)

            ForEach(group.exercises) { exercise in
                Button {
                    playCue(.menuSelect)
                    send(.exerciseSelected(exercise.id))
                } label: {
                    exerciseRow(exercise)
                }
                .buttonStyle(.plain)
                .contentShape(RePhasePanelShape())
                .accessibilityLabel("\(exercise.name), \(exercise.target)")
                .designAnchor(rowAnchor(for: exercise.id))
            }
        }
    }

    private func exerciseRow(_ exercise: LibraryExerciseRow) -> some View {
        HStack(spacing: 12) {
            ExerciseThumbnailView(exerciseID: exercise.id)
                .frame(width: 56, height: 56)

            VStack(alignment: .leading, spacing: 2) {
                Text(exercise.name)
                    .font(HomeStyle.sans(.callout, weight: .medium))
                    .foregroundStyle(palette.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: 19, alignment: .leading)

                Text(exercise.muscles)
                    .font(HomeStyle.metadata)
                    .foregroundStyle(palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: 15, alignment: .leading)

                // Chips sit side by side, and stack when large text leaves no room.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) { metadataChips(exercise) }
                    VStack(alignment: .leading, spacing: 4) { metadataChips(exercise) }
                }
                .frame(minHeight: 16, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Image(material: "chevron_right")
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(palette.textSubtle)
        }
        .padding(10)
        .frame(maxWidth: .infinity, minHeight: 78)
        .homeGlass(opacity: 0.6)
    }

    @ViewBuilder
    private func metadataChips(_ exercise: LibraryExerciseRow) -> some View {
        metadataChip(exercise.equipment)
        metadataChip(Self.cameraLabel(for: exercise))
    }

    private func metadataChip(_ title: String) -> some View {
        Text(title)
            .font(HomeStyle.sans(.caption2, weight: .medium))
            .foregroundStyle(palette.textSecondary)
            .lineLimit(2)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(RePhaseColors.memoryGlass.opacity(0.7), in: Capsule())
    }

    static func cameraLabel(for exercise: LibraryExerciseRow) -> String {
        if ExerciseCatalog.definition(for: exercise.id)?.hasViewChoice == true {
            return "Front or side camera"
        }
        return cameraLabel(forSetup: exercise.cameraSetup)
    }

    private static func cameraLabel(forSetup value: String) -> String {
        if value.hasPrefix("Front") { return "Front camera" }
        if value.hasPrefix("Side-on") { return "Side-on" }
        return "Floor camera"
    }

    private var searchBinding: Binding<String> {
        Binding(get: { state.query }, set: { send(.queryChanged($0)) })
    }

    private func filterWidth(for filter: ExerciseFilterChip) -> CGFloat {
        switch filter {
        case .all: return 48
        case .upper: return 105.5
        case .lower: return 106
        case .bodyweight: return 108.5
        case .dumbbells: return 101
        }
    }

    private func filterAnchor(for filter: ExerciseFilterChip) -> String {
        switch filter {
        case .all: return "library.filter.all"
        case .upper: return "library.filter.upperBody"
        case .lower: return "library.filter.lowerBody"
        case .bodyweight: return "library.filter.bodyweight"
        case .dumbbells: return "library.filter.dumbbells"
        }
    }

    private func rowAnchor(for id: ExerciseID) -> String {
        switch id {
        case .shoulderPress: return "library.exercise.shoulderPress"
        case .hammerCurl: return "library.exercise.hammerCurl"
        case .tricepsExtension: return "library.exercise.tricepsExtension"
        case .dumbbellRow: return "library.exercise.dumbbellRow"
        default: return "library.exercise.\(id.rawValue)"
        }
    }
}
