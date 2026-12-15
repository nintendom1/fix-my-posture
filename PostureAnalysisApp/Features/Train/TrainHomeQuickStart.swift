import SwiftUI

extension TrainHomeScreen {
    var quickStart: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                Text("Quick Start")
                    .font(.system(size: 21, weight: .black, design: .rounded))
                    .foregroundStyle(ColorTokens.palette().textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.9)
                    .frame(width: 117, height: 24, alignment: .leading)
                    .designAnchor("train.quickStart.title")

                Spacer(minLength: 8)

                Button { send(.openLibrary) } label: {
                    Text("All Exercises")
                        .font(Font.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(ColorTokens.palette().tabActive)
                        .frame(height: 18, alignment: .center)
                        .contentShape(Rectangle())
                        .designAnchor("train.quickStart.all")
                        .padding(.top, 5)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("All Exercises")
            }
            .frame(height: 24)

            LazyVGrid(columns: tileColumns, alignment: .center, spacing: 10) {
                ForEach(Array(state.exercises.enumerated()), id: \.element.id) { index, exercise in
                    Button { send(.startExercise(exercise.id)) } label: {
                        ExerciseTileView(
                            exercise: exercise,
                            thumbAnchor: "train.quickStart.tile\(index).thumb"
                        )
                            .frame(height: tileHeight)
                            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(exercise.name), \(exercise.target)")
                    .designAnchor("train.quickStart.tile\(index)")
                }
            }
        }
    }
}

private struct ExerciseTileView: View {
    let exercise: TrainExerciseTile
    let thumbAnchor: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ExerciseThumbnailView(exerciseID: exercise.id)
                .frame(height: 88)
                .designAnchor(thumbAnchor)

            Text(exercise.name)
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundStyle(ColorTokens.palette().textPrimary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, minHeight: 17.25, maxHeight: 17.25, alignment: .leading)

            Text(exercise.target)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(ColorTokens.palette().textMuted)
                .lineLimit(1)
                .frame(maxWidth: .infinity, minHeight: 14, maxHeight: 14, alignment: .leading)
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.white.opacity(0.06))
                .overlay {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.07), lineWidth: 1)
                }
        }
    }
}
