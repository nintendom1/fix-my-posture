import SwiftUI

extension TrainHomeScreen {
    /// "Quick Start" and the All Exercises link. Direct Training: it never needs a story scene.
    var quickStartHeader: some View {
        let title = Text("Quick Start")
            .font(HomeStyle.sectionHeading)
            .foregroundStyle(HomeStyle.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.9)
            .accessibilityAddTraits(.isHeader)
            .designAnchor("train.quickStart.title")
        let all = TapButton(action: { send(.openLibrary) }) {
            Text("All Exercises ›")
                .font(HomeStyle.sans(.subheadline, weight: .medium))
                .foregroundStyle(RePhaseColors.navSelected)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                .designAnchor("train.quickStart.all", role: .control)
        }
        .buttonStyle(.tap(.control))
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
        LazyVGrid(columns: tileColumns, alignment: .center, spacing: HomeStyle.tightSpacing) {
            ForEach(Array(state.exercises.enumerated()), id: \.element.id) { index, exercise in
                TapButton(action: { send(.startExercise(exercise.id)) }) {
                    ExerciseTileView(
                        exercise: exercise,
                        thumbAnchor: "train.quickStart.tile\(index).thumb",
                        textAnchor: "train.quickStart.tile\(index)"
                    )
                    .contentShape(RePhasePanelShape())
                }
                .buttonStyle(.tap(.card))
                .accessibilityLabel(HomeAccessibility.exerciseTile(name: exercise.name, target: exercise.target))
                .designAnchor("train.quickStart.tile\(index)", role: .control)
            }
        }
    }

    private var tileColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: HomeStyle.tightSpacing), count: homeLayout.tileColumns)
    }
}

private struct ExerciseTileView: View {
    /// The thumbnail's height. The tile grows below it with the text.
    static let thumbnailHeight: CGFloat = 88

    let exercise: TrainExerciseTile
    let thumbAnchor: String
    let textAnchor: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ExerciseThumbnailView(exerciseID: exercise.id)
                .frame(height: Self.thumbnailHeight)
                .designAnchor(thumbAnchor)

            VStack(alignment: .leading, spacing: 2) {
                Text(exercise.name)
                    .font(HomeStyle.sans(.subheadline, weight: .medium))
                    .foregroundStyle(HomeStyle.ink)
                    .lineLimit(2)
                    .designAnchor("\(textAnchor).name", role: .text,
                                  reference: Text(exercise.name).font(HomeStyle.sans(.subheadline, weight: .medium)))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(exercise.target)
                    .font(HomeStyle.caption)
                    .foregroundStyle(HomeStyle.muted)
                    .lineLimit(2)
                    .designAnchor("\(textAnchor).target", role: .text,
                                  reference: Text(exercise.target).font(HomeStyle.caption))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .homeGlass(opacity: 0.45)
    }
}
