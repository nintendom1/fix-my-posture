import SwiftUI

struct WorkoutCompleteScreen: View {
    let viewModel: WorkoutCompleteViewModel
    let onDone: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.windowShape) private var windowShape
    @Environment(\.windowChrome) private var windowChrome
    @Environment(\.designAuditEnabled) private var designAuditEnabled

    private let palette = ColorTokens.palette(for: .light)
    /// For the two buttons that fill half the screen beside a fold.
    private static let bigButtonFont = HomeStyle.sans(.title2, weight: .semibold)

    var body: some View {
        GeometryReader { proxy in
            let frame = proxy.frame(in: .global)
            let layout = WorkoutCompleteLayout.make(
                frame: frame, shape: windowShape, isMirrored: windowChrome.isMirrored,
                rowCount: viewModel.state.stats.exerciseRows.count, offersHistory: viewModel.offersHistory)
            ZStack(alignment: .topLeading) {
                // The same scroll view in every shape, so folding keeps its position; only its frame moves.
                ScrollView {
                    VStack(spacing: layout.isSplit ? 12 : 18) {
                        if !layout.isSplit { header(origin: frame.origin) }
                        successHero(checkSize: layout.checkSize, compact: layout.isSplit)
                        metricGroup
                        exerciseRows
                        if !layout.isSplit {
                            doneButton(height: Metrics.Size.primaryCTA)
                            if viewModel.offersHistory { historyButton }
                        }
                    }
                    .padding(.horizontal, layout.isSplit ? 0 : Metrics.Spacing.screenMargin)
                    .padding(.bottom, layout.isSplit ? 0 : 28)
                    // Centres a short list in its half; nil keeps the phone page as it was.
                    .frame(minHeight: layout.isSplit ? layout.results.height : nil)
                    .coordinateSpace(name: "complete.content")
                    .designAuditScrollContent("complete")
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(layout.isSplit ? .basedOnSize : .automatic)
                .frame(width: layout.results.width, height: layout.results.height)
                .designAuditScrollViewport("complete")
                .offset(x: layout.results.minX, y: layout.results.minY)

                if layout.isSplit {
                    doneButton(height: layout.done.height, font: Self.bigButtonFont)
                        .frame(width: layout.done.width, height: layout.done.height)
                        .offset(x: layout.done.minX, y: layout.done.minY)
                    if viewModel.offersHistory {
                        historyButton(height: layout.history.height)
                            .frame(width: layout.history.width, height: layout.history.height)
                            .offset(x: layout.history.minX, y: layout.history.minY)
                    }
                    closeButton(size: WorkoutCompleteLayout.closeSize)
                        .frame(width: layout.close.width, height: layout.close.height)
                        .offset(x: layout.close.minX, y: layout.close.minY)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            // The view the layout was made for: its rectangles are relative to this.
            .designAnchor("complete.container", role: .container)
            let _ = DesignAudit.publish("complete", layout, enabled: designAuditEnabled)
        }
        .lightMenuScreen()
    }

    private func header(origin: CGPoint) -> some View {
        HStack(alignment: .top) {
            Spacer(minLength: 0)
            // Only Close moves, and only when it would sit on the clock.
            closeButton(size: 40)
                .frame(height: 44)
                .restsClear(in: "complete.content", origin: origin)
        }
        .frame(minHeight: 44)
    }

    /// 40 pt in the ordinary page's 44 pt row; a split page's stands alone, at 44 pt. Either takes taps over 44 pt.
    private func closeButton(size: CGFloat) -> some View {
        let outset = (WorkoutCompleteLayout.closeSize - size) / 2
        let tap = EdgeInsets(top: outset, leading: outset, bottom: outset, trailing: outset)
        return TapButton(cue: .menuBack, action: { finish() }) {
            Image(material: "close")
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundStyle(palette.textPrimary)
                .frame(width: size, height: size)
                .background(RePhaseColors.controlFill, in: Circle())
                .tapArea(tap)
        }
        .buttonStyle(.tap(.icon))
        .accessibilityLabel("Close")
        .accessibilityIdentifier("completeCloseButton")
        .designAnchor("complete.close", role: .control)
        .padding(tap.negated)
    }

    private func successHero(checkSize: CGFloat, compact: Bool) -> some View {
        VStack(spacing: 10) {
            Image(material: "check_circle")
                .font(.system(size: checkSize * 64 / WorkoutCompleteLayout.fullCheckSize, weight: .black, design: .rounded))
                .foregroundStyle(RePhaseColors.ink)
                .frame(width: checkSize, height: checkSize)
                .background(RePhaseColors.startButtonGradient, in: Circle())
                .shadow(color: palette.success.opacity(0.25), radius: 18)
                .overlay(Circle().strokeBorder(Color.white, lineWidth: 1))
                .designAnchor("complete.check")
                .accessibilityHidden(true)

            Text(viewModel.state.title)
                .font(HomeStyle.homeTitle)
                .foregroundStyle(palette.textPrimary)
                .multilineTextAlignment(.center)
                .designAnchor("complete.title", role: .text,
                              reference: Text(viewModel.state.title).font(HomeStyle.homeTitle))
                .padding(.top, compact ? 4 : 16)

            Text(viewModel.state.subtitle)
                .font(HomeStyle.sans(.callout))
                .foregroundStyle(palette.textSecondary)
                .multilineTextAlignment(.center)
                .designAnchor("complete.subtitle")
        }
        .frame(maxWidth: .infinity)
        .padding(.top, compact ? 0 : 6)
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
                        .designAnchor("complete.stat.\(metric.id).value", role: .text,
                                      reference: Text(metric.value).font(HomeStyle.serif(.title2, weight: .medium))
                                          .monospacedDigit(),
                                      singleLine: true, minimumScale: 0.5)
                    Text(metric.title)
                        .font(HomeStyle.caption)
                        .foregroundStyle(palette.textMuted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .designAnchor("complete.stat.\(metric.id).title", role: .text,
                                      reference: Text(metric.title).font(HomeStyle.caption),
                                      singleLine: true, minimumScale: 0.5)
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
        .designAnchor("complete.stats", role: .text)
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
                    exerciseText(row, index: index)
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
    private func exerciseText(_ row: WorkoutCompletionStats.ExerciseRow, index: Int) -> some View {
        let stacked = dynamicTypeSize.isAccessibilitySize
        // A foldable's columns are narrow, so a name takes what lines it needs there.
        let wraps = stacked || windowShape != .phone
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(spacing: 10))
        layout {
            Group {
                if wraps {
                    exerciseName(row, index: index, lines: nil)
                } else {
                    // One line, shrunk if need be; a second line only for a name too long even then.
                    ViewThatFits(in: .horizontal) {
                        ScaledIdealWidth(scale: Self.nameScale) { exerciseName(row, index: index, lines: 1) }
                        exerciseName(row, index: index, lines: 2)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(row.detail)
                .font(HomeStyle.metadata)
                .foregroundStyle(palette.textSecondary)
                .lineLimit(stacked ? nil : 1)
                .minimumScaleFactor(0.65)
                .fixedSize(horizontal: !stacked, vertical: stacked)
        }
    }

    private static let nameScale: CGFloat = 0.78

    private func exerciseName(_ row: WorkoutCompletionStats.ExerciseRow, index: Int, lines: Int?) -> some View {
        let font = HomeStyle.sans(.subheadline, weight: .medium)
        return Text(row.name)
            .font(font)
            .foregroundStyle(palette.textPrimary)
            .lineLimit(lines)
            .minimumScaleFactor(lines == nil ? 1 : Self.nameScale)
            .fixedSize(horizontal: false, vertical: lines != 1)
            .designAnchor("complete.exercise.\(index)", role: .text, reference: Text(row.name).font(font),
                          singleLine: lines == 1, minimumScale: Self.nameScale)
    }

    private func doneButton(height: CGFloat, font: Font = HomeStyle.button) -> some View {
        TapButton(action: { finish() }) {
            Text("Done")
                .font(font)
                .foregroundStyle(Color.white)
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .background(RePhaseColors.buttonGradient, in: RePhaseButtonShape())
        }
        .buttonStyle(.tap(.card))
        .accessibilityIdentifier("workoutCompleteDoneButton")
        .designAnchor("complete.done", role: .control)
    }

    /// Today's small text button, under Done on the page.
    private var historyButton: some View {
        // 18 pt of text, 44 pt of target: the gap to Done above is 14 pt, so the two stay apart.
        let tap = EdgeInsets.vertical(13)
        return historyAction(label: Text("View in history").font(HomeStyle.button).frame(height: 18), tap: tap)
            .padding(tap.negated)
            .padding(.top, -4)
    }

    /// The big button beside the fold.
    private func historyButton(height: CGFloat) -> some View {
        historyAction(label: Text("View in history")
            .font(Self.bigButtonFont)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(RePhaseColors.controlFill, in: RePhaseButtonShape()))
    }

    private func historyAction(label: some View, tap: EdgeInsets = EdgeInsets()) -> some View {
        TapButton(action: {
            onDone()
            viewModel.viewHistory()
        }) {
            label
                .foregroundStyle(palette.tabActive)
                .frame(maxWidth: .infinity)
                .tapArea(tap)
                .designAnchor("complete.history", role: .control)
        }
        .buttonStyle(.tap(.control))
        .accessibilityIdentifier("workoutCompleteHistoryButton")
    }

    private func finish() {
        onDone()
        viewModel.done()
    }
}

/// Asks `ViewThatFits` for only `scale` of its content's one-line width, so text that may shrink that far counts as
/// fitting. Laid out, it is its content.
private struct ScaledIdealWidth: Layout {
    let scale: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        var size = subviews[0].sizeThatFits(proposal)
        if proposal.width == nil { size.width *= scale }
        return size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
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
