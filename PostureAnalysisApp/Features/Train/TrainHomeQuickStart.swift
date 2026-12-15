import SwiftUI

extension TrainHomeScreen {
    /// "Quick Start" and the All Exercises link. Direct Training: it never needs a story scene.
    var quickStartHeader: some View {
        let title = Text("Quick Start")
            .font(HomeStyle.serif(.title3))
            .foregroundStyle(HomeStyle.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.9)
            .accessibilityAddTraits(.isHeader)
            .designAnchor("train.quickStart.title")
        let all = Button { send(.openLibrary) } label: {
            Text("All Exercises ›")
                .font(HomeStyle.sans(.subheadline, weight: .semibold))
                .foregroundStyle(RePhaseColors.navSelected)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                .designAnchor("train.quickStart.all")
        }
        .buttonStyle(.plain)
        .accessibilityLabel(HomeAccessibility.allExercises)
        return Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 0) { title; all }
            } else {
                HStack(alignment: .center) {
                    title
                    Spacer(minLength: 8)
                    all
                }
            }
        }
    }

    /// The Quick Start tiles in two columns, or one at accessibility text sizes.
    var quickStartGrid: some View {
        LazyVGrid(columns: tileColumns, alignment: .center, spacing: 10) {
            ForEach(Array(state.exercises.enumerated()), id: \.element.id) { index, exercise in
                Button { send(.startExercise(exercise.id)) } label: {
                    ExerciseTileView(
                        exercise: exercise,
                        thumbAnchor: "train.quickStart.tile\(index).thumb"
                    )
                    .contentShape(RePhasePanelShape())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(HomeAccessibility.exerciseTile(name: exercise.name, target: exercise.target))
                .designAnchor("train.quickStart.tile\(index)")
            }
        }
    }

    private var tileColumns: [GridItem] {
        if dynamicTypeSize.isAccessibilitySize {
            return [GridItem(.flexible())]
        }
        return [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
    }
}

private struct ExerciseTileView: View {
    /// The thumbnail's height. The tile grows below it with the text.
    static let thumbnailHeight: CGFloat = 64

    let exercise: TrainExerciseTile
    let thumbAnchor: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ExerciseThumbnailView(exerciseID: exercise.id)
                .frame(height: Self.thumbnailHeight)
                .designAnchor(thumbAnchor)

            VStack(alignment: .leading, spacing: 2) {
                Text(exercise.name)
                    .font(HomeStyle.sans(.subheadline, weight: .bold))
                    .foregroundStyle(HomeStyle.ink)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(exercise.target)
                    .font(HomeStyle.sans(.caption, weight: .semibold))
                    .foregroundStyle(HomeStyle.muted)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .rePhasePanel()
    }
}
