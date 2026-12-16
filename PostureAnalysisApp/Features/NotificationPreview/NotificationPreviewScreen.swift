import SwiftUI

/// Developer page: pick any character notification, set a delay, and send it to this iPhone.
struct NotificationPreviewScreen: View {
    @Bindable var viewModel: NotificationPreviewViewModel
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        SettingsSubpage(title: "Notification preview") {
            if let loadError = viewModel.loadError {
                card { bodyText(loadError) }
            } else {
                previewCard
                controlsCard
                if viewModel.hasDiagnostics { diagnosticsCard }
                Text(explanation)
                    .font(HomeStyle.caption)
                    .foregroundStyle(ColorTokens.palette(for: .light).textSubtle)
                    .padding(.horizontal, 4)
                scenarioGroup(title: "Reminders", kind: .nudge)
                scenarioGroup(title: "After a workout", kind: .acknowledgment)
                if !viewModel.adaptiveEntries.isEmpty { adaptiveGroup }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if viewModel.loadError == nil { sendBar }
        }
        .task {
            await viewModel.refreshAuthorization()
            await viewModel.refreshDiagnostics()
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task {
                await viewModel.refreshAuthorization()
                await viewModel.refreshDiagnostics()
            }
        }
    }

    private var explanation: String {
        "After you tap Send, lock your phone or press Home to see it as a real notification. "
            + "Reminders only appear when the app isn't open. Post-workout messages also appear while it is."
    }

    // MARK: Preview

    private var previewCard: some View {
        card {
            VStack(alignment: .leading, spacing: 14) {
                if let preview = viewModel.preview {
                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(preview.title)
                                .font(HomeStyle.sans(.body, weight: .medium))
                                .foregroundStyle(ColorTokens.palette(for: .light).textPrimary)
                                .accessibilityIdentifier("notificationPreviewTitle")
                            Text(preview.body)
                                .font(HomeStyle.body)
                                .foregroundStyle(ColorTokens.palette(for: .light).textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityIdentifier("notificationPreviewBody")
                        }
                        Spacer(minLength: 8)
                        Image(preview.imageAssetName)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 72, height: 72)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .accessibilityHidden(true)
                    }
                    Text("\(preview.artLabel) · \(preview.kind.rawValue)")
                        .font(HomeStyle.caption)
                        .foregroundStyle(ColorTokens.palette(for: .light).textSubtle)
                    if !viewModel.previewActionTitles.isEmpty {
                        Text("Button: \(viewModel.previewActionTitles.joined(separator: ", "))")
                            .font(HomeStyle.caption)
                            .foregroundStyle(ColorTokens.palette(for: .light).textSubtle)
                            .accessibilityIdentifier("notificationPreviewAction")
                    }
                }
                variantRow
            }
        }
    }

    private var variantRow: some View {
        HStack(spacing: 12) {
            stepButton(systemName: "chevron.left", label: "Previous variant") { viewModel.stepVariant(by: -1) }
            Text("Variant \(viewModel.variantIndex + 1) of \(max(viewModel.variantCount, 1))")
                .font(HomeStyle.metadata)
                .foregroundStyle(ColorTokens.palette(for: .light).textMuted)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("notificationPreviewVariant")
            stepButton(systemName: "chevron.right", label: "Next variant") { viewModel.stepVariant(by: 1) }
        }
    }

    private func stepButton(systemName: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 15, weight: .heavy))
                .foregroundStyle(ColorTokens.palette(for: .light).tabActive)
                .frame(width: 44, height: 36)
                .background(RePhaseColors.controlFill, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    // MARK: Delay

    private var controlsCard: some View {
        card {
            Stepper(value: $viewModel.delaySeconds, in: NotificationPreviewDelay.range) {
                HStack {
                    Text("Delay")
                        .font(HomeStyle.sans(.body, weight: .medium))
                        .foregroundStyle(ColorTokens.palette(for: .light).textPrimary)
                    Spacer(minLength: 8)
                    Text("\(viewModel.delaySeconds) s")
                        .font(HomeStyle.sans(.callout))
                        .foregroundStyle(ColorTokens.palette(for: .light).textMuted)
                        .accessibilityIdentifier("notificationPreviewDelayValue")
                }
            }
            .accessibilityIdentifier("notificationPreviewDelayStepper")
        }
    }

    // MARK: Diagnostics

    private var diagnosticsCard: some View {
        card {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("On this iPhone")
                        .font(HomeStyle.sans(.body, weight: .medium))
                        .foregroundStyle(ColorTokens.palette(for: .light).textPrimary)
                    Spacer(minLength: 8)
                    Button("Refresh") { Task { await viewModel.refreshDiagnostics() } }
                        .font(HomeStyle.metadata)
                        .foregroundStyle(ColorTokens.palette(for: .light).tabActive)
                        .accessibilityIdentifier("notificationDiagnosticsRefreshButton")
                }
                if let diagnostics = viewModel.diagnostics {
                    diagnosticsLine(diagnostics.settings.joined(separator: " · "), muted: true)
                    diagnosticsLine(
                        "Reminders queued: \(diagnostics.pendingReminders.count) · "
                            + "Replies or previews queued: \(diagnostics.pending.count - diagnostics.pendingReminders.count) · "
                            + "Delivered: \(diagnostics.delivered.count)"
                    )
                    ForEach(Array(diagnostics.pending.prefix(5).enumerated()), id: \.offset) { _, pending in
                        diagnosticsEntry(
                            "\(pending.fireDate.map(shortDate) ?? "no date") · \(pending.title)",
                            body: pending.body,
                            category: pending.category
                        )
                    }
                    if diagnostics.pending.count > 5 {
                        diagnosticsLine("and \(diagnostics.pending.count - 5) more", muted: true)
                    }
                    if !diagnostics.delivered.isEmpty {
                        diagnosticsLine("Delivered, newest first")
                        ForEach(Array(diagnostics.delivered.prefix(5).enumerated()), id: \.offset) { _, delivered in
                            diagnosticsEntry(
                                "\(shortDate(delivered.date)) · \(delivered.title)",
                                body: delivered.body,
                                category: delivered.category
                            )
                        }
                    }
                    ForEach(Array(diagnostics.recentEvents.suffix(6).enumerated()), id: \.offset) { _, event in
                        Text(event)
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundStyle(ColorTokens.palette(for: .light).textSubtle)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    diagnosticsLine("Reading…", muted: true)
                }
            }
        }
        .accessibilityIdentifier("notificationDiagnosticsCard")
    }

    private func diagnosticsLine(_ text: String, muted: Bool = false) -> some View {
        Text(text)
            .font(HomeStyle.sans(.footnote))
            .foregroundStyle(muted ? ColorTokens.palette(for: .light).textMuted : ColorTokens.palette(for: .light).textPrimary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func diagnosticsEntry(
        _ heading: String,
        body: String,
        category: NotificationDiagnosticsSnapshot.Category
    ) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            diagnosticsLine(heading, muted: true)
            diagnosticsLine(body, muted: true)
            Text(category.summary)
                .font(.system(.caption2, design: .monospaced))
                .foregroundStyle(ColorTokens.palette(for: .light).textSubtle)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func shortDate(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .shortened)
    }

    // MARK: Scenarios

    private func scenarioGroup(title: String, kind: NotificationScenario.Kind) -> some View {
        let scenarios = viewModel.scenarios(of: kind)
        return group(title: title) {
            ForEach(Array(scenarios.enumerated()), id: \.element.id) { index, scenario in
                selectionRow(
                    id: scenario.id,
                    name: scenario.name,
                    imageAssetName: scenario.art[0].assetName,
                    artLabel: scenario.art[0].label,
                    showsSeparator: index > 0
                )
            }
        }
    }

    private var adaptiveGroup: some View {
        group(title: "Today's Session") {
            ForEach(Array(viewModel.adaptiveEntries.enumerated()), id: \.element.id) { index, entry in
                selectionRow(
                    id: entry.id,
                    name: entry.id,
                    imageAssetName: entry.imageAssetName,
                    artLabel: entry.artLabel,
                    showsSeparator: index > 0
                )
            }
        }
    }

    private func group<Rows: View>(title: String, @ViewBuilder rows: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(HomeStyle.metadata)
                .tracking(1)
                .textCase(.uppercase)
                .foregroundStyle(ColorTokens.palette(for: .light).textMuted)
                .padding(.horizontal, 4)
            VStack(spacing: 0, content: rows)
            .menuCard()
        }
        .padding(.top, 8)
    }

    private func selectionRow(
        id: String,
        name: String,
        imageAssetName: String,
        artLabel: String,
        showsSeparator: Bool
    ) -> some View {
        let isSelected = viewModel.selectedID == id
        return Button {
            viewModel.select(id)
        } label: {
            HStack(spacing: 12) {
                Image(imageAssetName)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                        .font(HomeStyle.sans(.subheadline, weight: .medium))
                        .foregroundStyle(ColorTokens.palette(for: .light).textPrimary)
                        .multilineTextAlignment(.leading)
                    Text(artLabel)
                        .font(HomeStyle.caption)
                        .foregroundStyle(ColorTokens.palette(for: .light).textSubtle)
                }
                Spacer(minLength: 8)
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 14, weight: .heavy))
                        .foregroundStyle(ColorTokens.palette(for: .light).tabActive)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
            .background(isSelected ? RePhaseColors.controlFill : Color.clear)
            .overlay(alignment: .top) {
                if showsSeparator { Rectangle().fill(RePhaseColors.separator).frame(height: 1) }
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("notificationPreviewScenario.\(id)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: Send

    private var sendBar: some View {
        VStack(spacing: 8) {
            if viewModel.authorization == .denied {
                Button("Open Notification Settings", action: viewModel.openNotificationSettings)
                    .font(HomeStyle.metadata)
                    .foregroundStyle(ColorTokens.palette(for: .light).tabActive)
            }
            Button {
                Task { await viewModel.send() }
            } label: {
                Text(sendTitle)
                    .font(HomeStyle.button)
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(
                        ColorTokens.palette(for: .light).brand.opacity(viewModel.isBusy ? 0.5 : 1),
                        in: RePhaseButtonShape()
                    )
            }
            .buttonStyle(.plain)
            .disabled(viewModel.isBusy || viewModel.preview == nil)
            .accessibilityIdentifier("notificationPreviewSendButton")
            if case .failed(let message) = viewModel.sendState {
                Text(message)
                    .font(HomeStyle.caption)
                    .foregroundStyle(ColorTokens.palette(for: .light).danger)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(ColorTokens.palette(for: .light).backgroundPrimary.opacity(0.94))
    }

    private var sendTitle: String {
        switch viewModel.sendState {
        case .idle, .failed:
            "Send in \(viewModel.delaySeconds) s"
        case .countingDown(let seconds):
            "Arriving in \(seconds) s. Lock your phone now"
        case .sent:
            "Sent. Send again"
        }
    }

    // MARK: Pieces

    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .homeGlass(opacity: 0.6)
    }

    private func bodyText(_ text: String) -> some View {
        Text(text)
            .font(HomeStyle.sans(.callout))
            .foregroundStyle(ColorTokens.palette(for: .light).textPrimary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
