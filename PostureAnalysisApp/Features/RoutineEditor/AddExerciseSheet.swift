import SwiftUI

struct AddExerciseSheet: View {
    let state: RoutineEditorState
    let send: (RoutineEditorIntent) -> Void

    @Environment(\.playCue) private var playCue
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var palette: ColorPalette { ColorTokens.palette(for: .light) }

    var body: some View {
        VStack(spacing: 0) {
            Capsule()
                .fill(palette.textMuted.opacity(0.3))
                .frame(width: 40, height: 5)
                .padding(.top, 9)

            titleBar
            searchField

            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(state.pickerExercises) { exercise in
                        exerciseRow(exercise)
                    }
                }
                .padding(.horizontal, Metrics.Spacing.screenMargin)
                .padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .rePhaseMenuScreen()
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: 32, topTrailingRadius: 32, style: .continuous))
        .designAnchor("picker.sheet")
    }

    private var titleBar: some View {
        ZStack {
            Text("Add Exercise")
                .font(HomeStyle.serif(.headline, weight: .medium))
                .foregroundStyle(palette.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .designAnchor("picker.title")
                .padding(.horizontal, 90)
                .frame(maxWidth: .infinity, minHeight: 52)

            HStack {
                Spacer(minLength: 0)
                Button {
                    playCue(.menuBack)
                    send(.dismissPicker)
                } label: {
                    Text("Done")
                        .font(HomeStyle.button)
                        .foregroundStyle(palette.tabActive)
                        .frame(minWidth: 60, minHeight: 20, alignment: .trailing)
                        .contentShape(Rectangle())
                        .designAnchor("picker.done")
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, Metrics.Spacing.screenMargin)
        }
        .frame(minHeight: 52)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(material: "search")
                .font(.system(size: 18))
                .foregroundStyle(palette.textSubtle)

            TextField("Search exercises", text: searchBinding)
                .font(HomeStyle.body)
                .foregroundStyle(palette.textPrimary)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

            Menu {
                ForEach(AddExerciseSortOption.allCases) { option in
                    Button {
                        playCue(.menuSelect)
                        send(.sortPicker(option))
                    } label: {
                        if option == state.pickerSort {
                            Label(option.title, systemImage: "checkmark")
                        } else {
                            Text(option.title)
                        }
                    }
                }
            } label: {
                Image(material: "tune")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(palette.tabActive)
                    .frame(width: 34, height: 34)
                    .contentShape(Circle())
            }
            .accessibilityLabel("Sort exercises, currently \(state.pickerSort.title)")
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 42)
        .homeGlass(opacity: 0.7)
        .designAnchor("picker.search")
        .padding(.horizontal, Metrics.Spacing.screenMargin)
        .padding(.bottom, 12)
    }

    private func exerciseRow(_ exercise: AddExercisePresentation) -> some View {
        Button {
            playCue(.menuSelect)
            send(.addExercise(exercise.exerciseID))
        } label: {
            HStack(spacing: 12) {
                ExerciseThumbnailView(exerciseID: exercise.exerciseID, cornerRadius: 13)
                    .frame(width: 48, height: 48)

                VStack(alignment: .leading, spacing: 3) {
                    Text(exercise.name)
                        .font(HomeStyle.sans(.callout, weight: .medium))
                        .foregroundStyle(palette.textPrimary)
                    Text("\(exercise.muscles) · \(exercise.target)")
                        .font(HomeStyle.metadata)
                        .foregroundStyle(palette.textSecondary)
                    // At accessibility sizes the badge sits under the text, so neither breaks mid-word.
                    if dynamicTypeSize.isAccessibilitySize { inRoutineBadge(exercise) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if !dynamicTypeSize.isAccessibilitySize { inRoutineBadge(exercise) }

                Image(material: "add")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(RePhaseColors.buttonGradient, in: Circle())
            }
            .padding(10)
            .frame(maxWidth: .infinity, minHeight: rowHeight(for: exercise))
            .homeGlass(opacity: 0.6)
            .contentShape(RePhasePanelShape())
            .designAnchor(rowAnchor(for: exercise.exerciseID))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Add \(exercise.name), \(exercise.target)")
        .accessibilityHint(exercise.inRoutineCount > 0 ? "Already in this routine. Adds another occurrence." : "Adds this exercise to the routine.")
    }

    @ViewBuilder
    private func inRoutineBadge(_ exercise: AddExercisePresentation) -> some View {
        if exercise.inRoutineCount > 0 {
            Text(exercise.inRoutineCount > 1 ? "In routine ×\(exercise.inRoutineCount)" : "In routine")
                .font(HomeStyle.caption)
                .foregroundStyle(palette.success)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(palette.success.opacity(0.14), in: Capsule())
        }
    }

    private var searchBinding: Binding<String> {
        Binding(get: { state.pickerSearchText }, set: { send(.pickerSearchChanged($0)) })
    }

    private func rowHeight(for exercise: AddExercisePresentation) -> CGFloat {
        switch exercise.exerciseID.rawValue {
        case "shoulder_press", "hammer_curl", "triceps_extension": return 70
        default: return 68
        }
    }

    private func rowAnchor(for id: ExerciseID) -> String {
        switch id.rawValue {
        case "shoulder_press": return "picker.exercise.shoulderPress"
        case "hammer_curl": return "picker.exercise.hammerCurl"
        case "air_squat": return "picker.exercise.airSquat"
        case "push_up": return "picker.exercise.pushUp"
        default: return "picker.exercise.\(id.rawValue)"
        }
    }
}
