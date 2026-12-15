import SwiftUI

struct WorkoutCompleteScreen: View {
    let viewModel: WorkoutCompleteViewModel
    let onDone: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.playCue) private var playCue

    private let palette = ColorTokens.palette(for: .light)

    var body: some View {
        ZStack {
            ScrollView {
                VStack(spacing: 18) {
                    header
                    successHero
                    metricGroup
                    exerciseRows
                    doneButton
                    if viewModel.offersHistory { historyButton }
                }
                .padding(.horizontal, Metrics.Spacing.screenMargin)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
        }
        .lightMenuScreen()
    }

    private var header: some View {
        HStack {
            Spacer(minLength: 0)
            Button {
                playCue(.menuBack)
                finish()
            } label: {
                Image(material: "close")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(palette.textPrimary)
                    .frame(width: 40, height: 40)
                    .background(RePhaseColors.controlFill, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
            .accessibilityIdentifier("completeCloseButton")
            .designAnchor("complete.close")
        }
        .frame(height: 44)
    }

    private var successHero: some View {
        VStack(spacing: 10) {
            Image(material: "check_circle")
                .font(.system(size: 64, weight: .black, design: .rounded))
                .foregroundStyle(RePhaseColors.ink)
                .frame(width: 120, height: 120)
                .background(RePhaseColors.startButtonGradient, in: Circle())
                .shadow(color: palette.success.opacity(0.25), radius: 18)
                .overlay(Circle().strokeBorder(Color.white, lineWidth: 1))
                .designAnchor("complete.check")
                .accessibilityHidden(true)

            Text(viewModel.state.title)
                .font(HomeStyle.homeTitle)
                .foregroundStyle(palette.textPrimary)
                .multilineTextAlignment(.center)
                .designAnchor("complete.title")
                .padding(.top, 16)

            Text(viewModel.state.subtitle)
                .font(HomeStyle.sans(.callout))
                .foregroundStyle(palette.textSecondary)
                .multilineTextAlignment(.center)
                .designAnchor("complete.subtitle")
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 6)
    }

    private var metricGroup: some View {
        HStack(spacing: 0) {
            ForEach(viewModel.state.stats.metrics) { metric in
                VStack(spacing: 2) {
                    Text(metric.value)
                        .font(HomeStyle.serif(.title2, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(palette.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Text(metric.title)
                        .font(HomeStyle.caption)
                        .foregroundStyle(palette.textMuted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
                .frame(maxWidth: .infinity)
            }
        }
        // Four columns can't grow without limit.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.horizontal, 6)
        .padding(.vertical, 14)
        .homeGlass(opacity: 0.6)
        .padding(.top, -2)
        .designAnchor("complete.stats")
        .accessibilityElement(children: .combine)
    }

    private var exerciseRows: some View {
        VStack(spacing: 0) {
            ForEach(Array(viewModel.state.stats.exerciseRows.enumerated()), id: \.element.id) { index, row in
                if index > 0 {
                    Rectangle()
                        .fill(RePhaseColors.separator)
                        .frame(height: 1)
                        .padding(.leading, 32)
                }
                HStack(spacing: 10) {
                    Image(material: "check_circle")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(palette.success)
                        .accessibilityHidden(true)
                    exerciseText(row)
                }
                .frame(minHeight: 52)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity)
        .homeGlass(opacity: 0.6)
        .designAnchor("complete.exercises")
    }

    /// Name and detail side by side, stacked at accessibility sizes so neither runs off the screen.
    @ViewBuilder
    private func exerciseText(_ row: WorkoutCompletionStats.ExerciseRow) -> some View {
        let stacked = dynamicTypeSize.isAccessibilitySize
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(spacing: 10))
        layout {
            Text(row.name)
                .font(HomeStyle.sans(.subheadline, weight: .medium))
                .foregroundStyle(palette.textPrimary)
                .lineLimit(stacked ? nil : 1)
                .minimumScaleFactor(0.78)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(row.detail)
                .font(HomeStyle.metadata)
                .foregroundStyle(palette.textSecondary)
                .lineLimit(stacked ? nil : 1)
                .minimumScaleFactor(0.65)
                .fixedSize(horizontal: !stacked, vertical: stacked)
        }
    }

    private var doneButton: some View {
        Button {
            playCue(.menuSelect)
            finish()
        } label: {
            Text("Done")
                .font(HomeStyle.button)
                .foregroundStyle(Color.white)
                .frame(maxWidth: .infinity)
                .frame(height: Metrics.Size.primaryCTA)
                .background(RePhaseColors.buttonGradient, in: RePhaseButtonShape())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("workoutCompleteDoneButton")
        .designAnchor("complete.done")
    }

    private var historyButton: some View {
        Button {
            playCue(.menuSelect)
            onDone()
            viewModel.viewHistory()
        } label: {
            Text("View in history")
                .font(HomeStyle.button)
                .foregroundStyle(palette.tabActive)
                .frame(maxWidth: .infinity)
                .frame(height: 18)
                .contentShape(Rectangle())
                .designAnchor("complete.history")
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("workoutCompleteHistoryButton")
        .padding(.top, -4)
    }

    private func finish() {
        onDone()
        viewModel.done()
    }
}

private extension WorkoutCompletionStats.ExerciseRow {
    var detail: String {
        if outcome == .skipped, setCount == 0 { return isOptional ? "Optional, skipped" : "Skipped" }
        var parts = ["\(setCount) \(setCount == 1 ? "set" : "sets")", amountLabel]
        if let weightLabel { parts.append(weightLabel) }
        if outcome == .skipped { parts.append("Skipped") }
        return parts.joined(separator: " · ")
    }
}
