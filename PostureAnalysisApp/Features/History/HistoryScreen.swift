import SwiftUI

struct HistoryScreen: View {
    let viewModel: HistoryViewModel

    @Environment(\.dismiss) private var dismiss
    @State private var selectedRecordID: UUID?
    @State private var isDetailPresented = false

    private let palette = ColorTokens.palette(for: .light)

    var body: some View {
        List {
            TapButton(cue: .menuBack, action: { dismiss() }) {
                HStack(spacing: 4) {
                    Image(material: "chevron_left")
                        .font(.system(size: 22, weight: .bold))
                        .frame(width: 22)
                    Text("Progress")
                        .font(HomeStyle.button)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .allowsTightening(true)
                }
                .foregroundStyle(palette.tabActive)
                .frame(minHeight: 36, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.tap(.control))
            .designAnchor("history.back")
            .frame(minHeight: 44, alignment: .topLeading)
            .listRowInsets(EdgeInsets(top: 4, leading: 14, bottom: 0, trailing: 20))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)

            Text("Workout History")
                .font(HomeStyle.homeTitle)
                .foregroundStyle(palette.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .designAnchor("history.title")
                .padding(.top, 10)
                .frame(minHeight: 48, alignment: .topLeading)
                .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)

            if viewModel.state.groups.isEmpty {
                emptyState
                    .listRowInsets(EdgeInsets(top: 14, leading: 20, bottom: 0, trailing: 20))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            } else {
                ForEach(Array(viewModel.state.groups.enumerated()), id: \.element.id) { groupIndex, group in
                    groupHeading(group)
                        .padding(.top, 6)
                        .padding(.bottom, 8)
                        .frame(minHeight: 30, alignment: .bottom)
                        .listRowInsets(EdgeInsets(top: groupIndex == 0 ? 14 : 6, leading: 20, bottom: 0, trailing: 20))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)

                    ForEach(Array(group.records.enumerated()), id: \.element.id) { recordIndex, record in
                        TapButton(action: {
                            guard viewModel.openRecord(id: record.id) != nil else { return }
                            selectedRecordID = record.id
                            isDetailPresented = true
                        }) {
                            HistoryWorkoutCard(
                                record: record,
                                badgeColor: badgeColor(for: record, index: recordIndex),
                                anchor: designAnchor(for: record)
                            )
                        }
                        .buttonStyle(.tap(.card))
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                viewModel.delete(recordID: record.id)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                            .tint(palette.danger)
                        }
                        .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 8, trailing: 20))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollIndicators(.hidden)
        .contentMargins(.top, 0, for: .scrollContent)
        .environment(\.defaultMinListRowHeight, 0)
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(isPresented: $isDetailPresented) {
            if let selectedRecordID, let record = viewModel.openRecord(id: selectedRecordID) {
                HistoryWorkoutDetailScreen(record: record, viewModel: viewModel)
            } else {
                Text("This workout is no longer available.")
                    .foregroundStyle(palette.textSecondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .lightMenuScreen()
            }
        }
        .onAppear { viewModel.refresh() }
        .lightMenuScreen()
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("No workouts yet")
                .font(HomeStyle.serif(.headline, weight: .medium))
                .foregroundStyle(palette.textPrimary)
            Text("Workouts you finish are saved here with their sets, reps, and weights.")
                .font(HomeStyle.body)
                .foregroundStyle(palette.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .homeGlass(opacity: 0.6)
    }

    private func groupHeading(_ group: HistoryWeekGrouping.Week) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(group.title)
                .font(HomeStyle.metadata)
                .tracking(1)
                .textCase(.uppercase)
                .foregroundStyle(palette.textMuted)
                .modifier(OptionalHistoryAnchor(name: group.title == "Last week" ? "history.date.lastWeek" : nil))
            Spacer(minLength: 8)
            Text(group.summary)
                .font(HomeStyle.metadata)
                .foregroundStyle(palette.textSubtle)
                .modifier(OptionalHistoryAnchor(name: groupIndexAnchor(group)))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func groupIndexAnchor(_ group: HistoryWeekGrouping.Week) -> String? {
        if group.title == "This week" { return "history.week" }
        return nil
    }

    private func designAnchor(for record: WorkoutRecord) -> String? {
        if record.planName == "Upper Body" { return "history.workout.upperBody" }
        if record.planName == "Quick Strength" { return "history.workout.quickStrength" }
        return nil
    }

    /// Fill behind the white date; every color here is dark enough for it.
    private func badgeColor(for record: WorkoutRecord, index: Int) -> Color {
        if record.planName == "Upper Body" { return RePhaseColors.buttonStart }
        if record.planName == "Quick Strength" { return RePhaseColors.navSelected }
        if record.planName == "Lower Body" || record.planName == "Legs & Push" { return palette.success }
        return index.isMultiple(of: 2) ? RePhaseColors.deepSlate : RePhaseColors.buttonEnd
    }
}

private struct HistoryWorkoutCard: View {
    let record: WorkoutRecord
    let badgeColor: Color
    let anchor: String?

    private let palette = ColorTokens.palette(for: .light)

    private var stats: WorkoutCompletionStats { WorkoutCompletionStats(record: record) }
    private var title: String { record.planName ?? record.entries.first?.name ?? "Workout" }
    private var chips: [String] {
        stats.exerciseRows.map { row in
            guard let weight = row.weightLabel else { return row.name }
            return "\(row.name) \(weight)"
        }
    }
    private var cardHeight: CGFloat { chips.count > 3 ? 136 : 107 }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                VStack(spacing: 2) {
                    Text(Self.month(record.startedAt))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white)
                    Text(Self.day(record.startedAt))
                        .font(.system(size: 17, weight: .medium, design: .serif))
                        .foregroundStyle(.white)
                }
                .frame(width: 44, height: 44)
                .background(badgeColor, in: RePhaseButtonShape())
                .modifier(OptionalHistoryAnchor(name: Self.day(record.startedAt) == "14" ? "history.date.thisWeek" : nil))
                .accessibilityElement(children: .combine)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(HomeStyle.sans(.body, weight: .medium))
                        .foregroundStyle(palette.textPrimary)
                    Text(meta)
                        .font(HomeStyle.metadata)
                        .foregroundStyle(palette.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(material: "chevron_right")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(palette.textSubtle)
            }
            .frame(minHeight: 44)
            .padding(.leading, 1)

            HistoryChipFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(Array(chips.enumerated()), id: \.offset) { _, chip in
                    Text(chip)
                        .font(HomeStyle.caption)
                        .foregroundStyle(palette.textPrimary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(RePhaseColors.memoryGlass.opacity(0.7), in: Capsule())
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(minHeight: cardHeight, alignment: .topLeading)
        .homeGlass(opacity: 0.6)
        .contentShape(RePhasePanelShape())
        .modifier(OptionalHistoryAnchor(name: anchor))
    }

    private var meta: String {
        let duration = stats.durationLabel == "<1m"
            ? "<1 min"
            : stats.durationLabel.replacingOccurrences(of: "m", with: " min")
        return "\(duration) · \(stats.totalSets) \(stats.totalSets == 1 ? "set" : "sets") · \(stats.totalReps) \(stats.totalReps == 1 ? "rep" : "reps")"
    }

    private static func month(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "MMM"
        return formatter.string(from: date).uppercased()
    }

    private static func day(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "d"
        return formatter.string(from: date)
    }
}

private struct OptionalHistoryAnchor: ViewModifier {
    let name: String?

    @ViewBuilder
    func body(content: Content) -> some View {
        if let name { content.designAnchor(name) }
        else { content }
    }
}

private struct HistoryChipFlowLayout: Layout {
    let horizontalSpacing: CGFloat
    let verticalSpacing: CGFloat

    /// A chip's natural size, or its wrapped size when it is wider than the card (large text sizes).
    private func chipSize(_ subview: LayoutSubview, maxWidth: CGFloat) -> CGSize {
        let size = subview.sizeThatFits(.unspecified)
        guard size.width > maxWidth else { return size }
        return subview.sizeThatFits(ProposedViewSize(width: maxWidth, height: nil))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = chipSize(subview, maxWidth: width)
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + verticalSpacing
                rowHeight = 0
            }
            x += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: proposal.width ?? x, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = chipSize(subview, maxWidth: bounds.width)
            if x > bounds.minX, x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + verticalSpacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
