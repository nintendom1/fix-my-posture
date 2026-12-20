import StoryProgress
import SwiftUI

/// Settings → Developer diagnostics → Persona debug.
struct PersonaDebugScreen: View {
    @Bindable var viewModel: PersonaDebugViewModel
    @State private var isResetConfirmationPresented = false

    var body: some View {
        SettingsSubpage(title: "Persona debug") {
            statusCard
            sentSection
            suppressedSection
            previewSection
        }
        .task { viewModel.refresh() }
        .sheet(item: $viewModel.selectedTrace) { trace in
            PersonaDecisionTraceDetailView(
                trace: trace,
                otherCandidates: viewModel.otherCandidates(for: trace),
                viewModel: viewModel
            )
            .fullWidthSheet()
        }
        .alert("Reset Persona?", isPresented: $isResetConfirmationPresented) {
            Button("Reset", role: .destructive) {
                Task { await viewModel.resetPersona() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This clears the notification memory and the tones. Your workouts, assessments, and settings stay.")
        }
    }

    private var statusCard: some View {
        debugCard {
            VStack(alignment: .leading, spacing: 10) {
                Text("Persona status")
                    .font(HomeStyle.serif(.headline, weight: .medium))
                    .foregroundStyle(ColorTokens.palette(for: .light).textPrimary)

                statusLine(
                    "Extra Personable",
                    value: viewModel.status.extraPersonableEnabled ? "On" : "Off"
                )
                statusLine("Availability", value: availabilityLabel)
                statusLine(
                    "Story stage",
                    value: viewModel.voice.reason.isEmpty
                        ? PersonaDebugViewModel.stageLabel(viewModel.voice.stage) : viewModel.voice.reason
                )
                statusLine("Her memory covers", value: viewModel.memoryLabel)
                statusLine("Next stage change", value: viewModel.nextStageChangeLabel)
                statusLine("Familiarity", value: familiarityLabel(viewModel.status.familiarity))
                statusLine("Trajectory", value: trajectoryLabel(viewModel.status.trajectory))
                statusLine("Cooling", value: coolingLabel(viewModel.status.cooling))
                statusLine(
                    "Standalone today",
                    value: "\(viewModel.status.standaloneCountToday) / \(viewModel.status.dailyCap)"
                )
                statusLine(
                    "Quiet hours",
                    value: "\(viewModel.status.quietHoursSummary) · \(viewModel.status.isQuietNow ? "quiet now" : "not quiet now")"
                )
                statusLine("Pending", value: "\(viewModel.status.pendingCount)")
                if let resetDate = viewModel.status.personaResetDate {
                    statusLine("Reset date", value: viewModel.resetDateLabel(resetDate))
                }

                HStack(spacing: 12) {
                    TapButton("Run detectors now") {
                        Task { await viewModel.runDetectorsNow() }
                    }
                    .font(HomeStyle.metadata)
                    .foregroundStyle(ColorTokens.palette(for: .light).tabActive)
                    .accessibilityIdentifier("personaDebugRunDetectors")

                    Spacer(minLength: 4)

                    TapButton("Reset Persona…") {
                        isResetConfirmationPresented = true
                    }
                    .font(HomeStyle.metadata)
                    .foregroundStyle(ColorTokens.palette(for: .light).danger)
                    .accessibilityIdentifier("personaDebugReset")
                }
                .padding(.top, 4)
            }
        }
        .accessibilityIdentifier("personaDebugStatus")
    }

    private var availabilityLabel: String {
        if viewModel.loadError != nil { return "Content unavailable" }
        if viewModel.status.isActive { return "Active" }
        return viewModel.status.extraPersonableEnabled ? "Reminders off or Plain style" : "Inactive"
    }

    private var sentSection: some View {
        section(title: "Last 10 sent") {
            if viewModel.sent.isEmpty {
                emptyMessage("No persona notifications have been sent.")
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(viewModel.sent.enumerated()), id: \.element.id) { index, trace in
                        TapButton(action: { viewModel.selectTrace(trace) }) {
                            sentRow(trace)
                        }
                        .buttonStyle(.tap(.card))
                        .accessibilityLabel("\(trace.title ?? trace.observation.contentKey), \(PersonaDebugViewModel.deliveryDescription(trace.delivery))")
                        if index < viewModel.sent.count - 1 { rowDivider }
                    }
                }
            }
        }
        .accessibilityIdentifier("personaDebugSent")
    }

    private var suppressedSection: some View {
        section(title: "Recently suppressed") {
            if viewModel.suppressed.isEmpty {
                emptyMessage("No recently suppressed observations.")
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(viewModel.suppressed.enumerated()), id: \.element.id) { index, trace in
                        TapButton(action: { viewModel.selectTrace(trace) }) {
                            suppressedRow(trace)
                        }
                        .buttonStyle(.tap(.card))
                        if index < viewModel.suppressed.count - 1 { rowDivider }
                    }
                }
            }
        }
        .accessibilityIdentifier("personaDebugSuppressed")
    }

    private var previewSection: some View {
        section(title: "Content preview") {
            VStack(alignment: .leading, spacing: 14) {
                sourcePicker

                if hasSelection {
                    if viewModel.source == .persona {
                        contentKeyPicker
                        tonePicker
                        familiarityPicker
                        Toggle("Intro", isOn: $viewModel.intro)
                            .tint(ColorTokens.palette(for: .light).brand)
                            .font(HomeStyle.sans(.footnote))
                            .accessibilityIdentifier("personaDebugIntroToggle")
                    } else {
                        scenarioPicker
                    }
                    stagePicker
                    daysBackStepper
                    variantStepper
                } else {
                    emptyMessage(viewModel.loadError ?? "No content is available.")
                }

                if let preview = viewModel.preview {
                    previewCard(preview)
                } else if hasSelection {
                    emptyMessage("No copy is available for these selections.")
                }

                TapButton(action: { Task { await viewModel.send() } }) {
                    Text(viewModel.isSending ? "Scheduling…" : "Send")
                        .font(HomeStyle.button)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(
                            ColorTokens.palette(for: .light).brand.opacity(viewModel.isSending ? 0.55 : 1),
                            in: RePhaseButtonShape()
                        )
                }
                .buttonStyle(.tap(.card))
                .disabled(viewModel.isSending || viewModel.preview == nil)
                .accessibilityIdentifier("personaDebugSend")

                sendStatus
            }
        }
        .accessibilityIdentifier("personaDebugPreview")
    }

    private var hasSelection: Bool {
        viewModel.source == .persona ? !viewModel.contentKeys.isEmpty : !viewModel.scenarios.isEmpty
    }

    private var sourcePicker: some View {
        Picker("Message", selection: $viewModel.source) {
            ForEach(PersonaDebugViewModel.PreviewSource.allCases, id: \.self) { source in
                Text(source == .persona ? "Persona line" : "Reminder or acknowledgment").tag(source)
            }
        }
        .pickerStyle(.menu)
        .tint(ColorTokens.palette(for: .light).tabActive)
        .accessibilityIdentifier("personaDebugSourcePicker")
    }

    private var scenarioPicker: some View {
        Picker("Scenario", selection: Binding(
            get: { viewModel.selectedScenarioID ?? "" },
            set: { viewModel.selectScenario($0) }
        )) {
            ForEach(viewModel.scenarios, id: \.id) { scenario in
                Text(scenario.id).tag(scenario.id)
            }
        }
        .pickerStyle(.menu)
        .tint(ColorTokens.palette(for: .light).tabActive)
        .accessibilityIdentifier("personaDebugScenarioPicker")
    }

    private var stagePicker: some View {
        Picker("Stage", selection: $viewModel.previewStage) {
            ForEach(StoryVoiceStage.allCases, id: \.self) { stage in
                Text(PersonaDebugViewModel.stageLabel(stage)).tag(stage)
            }
        }
        .pickerStyle(.menu)
        .tint(ColorTokens.palette(for: .light).tabActive)
        .accessibilityIdentifier("personaDebugStagePicker")
    }

    private var contentKeyPicker: some View {
        Picker("Content key", selection: Binding(
            get: { viewModel.selectedContentKey ?? "" },
            set: { viewModel.selectContentKey($0) }
        )) {
            ForEach(viewModel.contentKeys, id: \.self) { key in
                Text(key).tag(key)
            }
        }
        .pickerStyle(.menu)
        .tint(ColorTokens.palette(for: .light).tabActive)
        .accessibilityIdentifier("personaDebugContentKeyPicker")
    }

    private var tonePicker: some View {
        Picker("Tone", selection: $viewModel.tone) {
            ForEach(PersonaTone.allCases, id: \.self) { tone in
                Text(toneLabel(tone)).tag(tone)
            }
        }
        .pickerStyle(.menu)
        .tint(ColorTokens.palette(for: .light).tabActive)
        .accessibilityIdentifier("personaDebugTonePicker")
    }

    private var familiarityPicker: some View {
        Picker("Familiarity", selection: $viewModel.familiarity) {
            ForEach(PersonaFamiliarity.allCases, id: \.self) { familiarity in
                Text(familiarityLabel(familiarity)).tag(familiarity)
            }
        }
        .pickerStyle(.menu)
        .tint(ColorTokens.palette(for: .light).tabActive)
        .accessibilityIdentifier("personaDebugFamiliarityPicker")
    }

    private var daysBackStepper: some View {
        stepperRow(
            "Days back: \(viewModel.daysBack)",
            identifier: "personaDebugDaysBack",
            noun: "day back",
            step: viewModel.stepDaysBack
        )
    }

    private var variantStepper: some View {
        stepperRow(
            "Variant \(viewModel.variantIndex + 1) of \(viewModel.variantCount)",
            identifier: "personaDebugVariant",
            noun: "variant",
            step: viewModel.stepVariant
        )
    }

    private func stepperRow(
        _ label: String,
        identifier: String,
        noun: String,
        step: @escaping (Int) -> Void
    ) -> some View {
        HStack(spacing: 12) {
            TapButton(action: { step(-1) }) {
                Image(systemName: "chevron.left")
                    .foregroundStyle(ColorTokens.palette(for: .light).tabActive)
                    .frame(width: 42, height: 36)
                    .background(RePhaseColors.controlFill, in: Capsule())
            }
            .buttonStyle(.tap(.icon))
            .accessibilityLabel("Previous \(noun)")

            Text(label)
                .font(HomeStyle.metadata)
                .foregroundStyle(ColorTokens.palette(for: .light).textMuted)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier(identifier)

            TapButton(action: { step(1) }) {
                Image(systemName: "chevron.right")
                    .foregroundStyle(ColorTokens.palette(for: .light).tabActive)
                    .frame(width: 42, height: 36)
                    .background(RePhaseColors.controlFill, in: Capsule())
            }
            .buttonStyle(.tap(.icon))
            .accessibilityLabel("Next \(noun)")
        }
    }

    private func previewCard(_ preview: NotificationVoicePreview) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text(preview.content.title)
                    .font(HomeStyle.button)
                    .foregroundStyle(ColorTokens.palette(for: .light).textPrimary)
                Text(preview.content.body)
                    .font(HomeStyle.sans(.footnote))
                    .foregroundStyle(ColorTokens.palette(for: .light).textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Memory: \(preview.tag.rawValue)")
                    .font(HomeStyle.caption)
                    .foregroundStyle(ColorTokens.palette(for: .light).textSubtle)
                    .accessibilityIdentifier("personaDebugPreviewMemory")
                Text("Art: \(preview.hasArt ? preview.content.artLabel : "none")")
                    .font(HomeStyle.caption)
                    .foregroundStyle(ColorTokens.palette(for: .light).textSubtle)
                Text(preview.templateID.map { "Template ID: \($0)" } ?? "Scenario ID: \(preview.content.scenarioID)")
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(ColorTokens.palette(for: .light).textSubtle)
                    .textSelection(.enabled)
                if let category = viewModel.previewCategoryIdentifier {
                    Text("Category: \(category)")
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(ColorTokens.palette(for: .light).textSubtle)
                        .textSelection(.enabled)
                }
                if !viewModel.previewActionTitles.isEmpty {
                    Text("Button: \(viewModel.previewActionTitles.joined(separator: ", "))")
                        .font(HomeStyle.caption)
                        .foregroundStyle(ColorTokens.palette(for: .light).textSubtle)
                        .accessibilityIdentifier("personaDebugPreviewAction")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if let assetName = preview.content.artAssetName {
                Image(assetName)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 64, height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .accessibilityHidden(true)
            }
        }
        .padding(14)
        .background(RePhaseColors.controlFill, in: RePhasePanelShape())
    }

    @ViewBuilder
    private var sendStatus: some View {
        switch viewModel.sendState {
        case .idle, .sending:
            EmptyView()
        case .sent:
            statusMessage("Preview scheduled.")
        case .failed(let message):
            statusMessage(message)
        }
    }

    private func sentRow(_ trace: PersonaDecisionTrace) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(viewModel.shortTime(for: trace.fireDate ?? trace.decidedAt))
                    Spacer(minLength: 8)
                    Text(viewModel.sentRowLabel(trace))
                }
                .font(HomeStyle.sans(.caption2, weight: .medium))
                .foregroundStyle(ColorTokens.palette(for: .light).textSubtle)

                Text(trace.title ?? trace.observation.contentKey)
                    .font(HomeStyle.sans(.subheadline, weight: .medium))
                    .foregroundStyle(ColorTokens.palette(for: .light).textPrimary)
                    .multilineTextAlignment(.leading)
                Text([
                    trace.family.rawValue.capitalized, trace.salience.rawValue.uppercased(),
                    trace.stage.map(PersonaDebugViewModel.stageLabel)
                ].compactMap { $0 }.joined(separator: " · "))
                    .font(HomeStyle.sans(.caption))
                    .foregroundStyle(ColorTokens.palette(for: .light).textMuted)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(ColorTokens.palette(for: .light).textSubtle)
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }

    private func suppressedRow(_ trace: PersonaDecisionTrace) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("\(trace.family.rawValue).\(trace.observation.key.kind)")
                    .font(HomeStyle.metadata)
                    .foregroundStyle(ColorTokens.palette(for: .light).textPrimary)
                Spacer(minLength: 8)
                Text(viewModel.shortTime(for: trace.decidedAt))
                    .font(HomeStyle.sans(.caption2, weight: .medium))
                    .foregroundStyle(ColorTokens.palette(for: .light).textSubtle)
            }
            Text([
                PersonaDebugViewModel.skipDescription(trace) ?? "No suppression reason",
                trace.stage.map(PersonaDebugViewModel.stageLabel)
            ].compactMap { $0 }.joined(separator: " · "))
                .font(HomeStyle.sans(.caption))
                .foregroundStyle(ColorTokens.palette(for: .light).textMuted)
                .multilineTextAlignment(.leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }

    private func section<Content: View>(
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(HomeStyle.metadata)
                .tracking(1)
                .foregroundStyle(ColorTokens.palette(for: .light).textMuted)
                .padding(.horizontal, 4)
            debugCard(content: content)
        }
        .padding(.top, 6)
    }

    private func debugCard<Content: View>(
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 0, content: content)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .homeGlass(opacity: 0.6)
    }

    private func statusLine(_ title: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title)
                .foregroundStyle(ColorTokens.palette(for: .light).textMuted)
            Spacer(minLength: 8)
            Text(value)
                .foregroundStyle(ColorTokens.palette(for: .light).textPrimary)
                .multilineTextAlignment(.trailing)
        }
        .font(HomeStyle.sans(.footnote))
    }

    private var rowDivider: some View {
        Rectangle().fill(RePhaseColors.separator).frame(height: 1)
    }

    private func emptyMessage(_ message: String) -> some View {
        Text(message)
            .font(HomeStyle.sans(.footnote))
            .foregroundStyle(ColorTokens.palette(for: .light).textMuted)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func statusMessage(_ message: String) -> some View {
        Text(message)
            .font(HomeStyle.sans(.caption))
            .foregroundStyle(ColorTokens.palette(for: .light).textMuted)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func familiarityLabel(_ familiarity: PersonaFamiliarity) -> String {
        switch familiarity {
        case .new: "New"
        case .familiar: "Familiar"
        case .established: "Established"
        case .longTerm: "Long term"
        }
    }

    private func toneLabel(_ tone: PersonaTone) -> String {
        tone.rawValue.capitalized
    }

    private func trajectoryLabel(_ trajectory: PersonaTrajectory) -> String {
        trajectory.rawValue.capitalized
    }

    private func coolingLabel(_ cooling: PersonaCoolingLevel) -> String {
        cooling.rawValue.capitalized
    }
}

private struct PersonaDecisionTraceDetailView: View {
    let trace: PersonaDecisionTrace
    let otherCandidates: [PersonaDecisionTrace]
    let viewModel: PersonaDebugViewModel

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        detailCard {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(trace.title ?? trace.observation.contentKey)
                                    .font(HomeStyle.serif(.title3, weight: .medium))
                                    .foregroundStyle(ColorTokens.palette(for: .light).textPrimary)
                                Text(trace.body ?? "No body copy recorded.")
                                    .font(HomeStyle.body)
                                    .foregroundStyle(ColorTokens.palette(for: .light).textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }

                        detailCard {
                            VStack(alignment: .leading, spacing: 8) {
                                detailLine("Family", value: trace.family.rawValue.capitalized)
                                detailLine("Salience", value: trace.salience.rawValue.uppercased())
                                detailLine("Delivery", value: PersonaDebugViewModel.deliveryDescription(trace.delivery))
                                detailLine("Observation key", value: trace.observation.key.string)
                                detailLine("Familiarity", value: familiarityLabel(trace.familiarity))
                                detailLine("Trajectory", value: trace.trajectory.rawValue.capitalized)
                                detailLine("Tone", value: trace.tone.map { $0.rawValue.capitalized } ?? "None")
                                detailLine("Template ID", value: trace.templateID ?? "None")
                                detailLine(
                                    "Voice stage",
                                    value: trace.stage.map(PersonaDebugViewModel.stageLabel) ?? "None"
                                )
                                detailLine(
                                    "Standalone count that day",
                                    value: "\(trace.standaloneCountToday) / \(PersonaPolicy.standard.dailyStandaloneCap)"
                                )
                                detailLine("Cooling", value: trace.cooling.rawValue.capitalized)
                                detailLine("Quiet/deferred", value: trace.quietDeferred ? "Yes" : "No")
                                detailLine("Recent similar count", value: "\(trace.recentSimilarCount)")
                                detailLine(
                                    "Suppression reason",
                                    value: PersonaDebugViewModel.skipDescription(trace) ?? "None"
                                )
                            }
                        }

                        detailCard {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Evidence")
                                    .font(HomeStyle.metadata)
                                    .foregroundStyle(ColorTokens.palette(for: .light).textPrimary)
                                ForEach(Array(trace.observation.evidence.lines.enumerated()), id: \.offset) { _, line in
                                    Text("• \(line)")
                                        .font(HomeStyle.sans(.footnote))
                                        .foregroundStyle(ColorTokens.palette(for: .light).textMuted)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }

                        detailCard {
                            VStack(spacing: 8) {
                                meterRow(
                                    "Familiarity",
                                    dots: PersonaDebugMeters.familiarityDots(trace.familiarity),
                                    value: familiarityLabel(trace.familiarity)
                                )
                                meterRow(
                                    "Trajectory",
                                    dots: PersonaDebugMeters.trajectoryDots(trace.trajectory),
                                    value: trace.trajectory.rawValue.capitalized
                                )
                                meterRow(
                                    "Evidence",
                                    dots: PersonaDebugMeters.evidenceDots(strength: trace.observation.evidence.strength),
                                    value: "\(trace.observation.evidence.strength) / 5"
                                )
                                meterRow(
                                    "Repetition risk",
                                    dots: PersonaDebugMeters.repetitionRiskDots(recentSimilarCount: trace.recentSimilarCount),
                                    value: "\(trace.recentSimilarCount)"
                                )
                                meterRow(
                                    "Cooling",
                                    dots: PersonaDebugMeters.coolingDots(trace.cooling),
                                    value: trace.cooling.rawValue.capitalized
                                )
                                Text("Salience \(trace.salience.rawValue.uppercased())")
                                    .font(HomeStyle.metadata)
                                    .foregroundStyle(ColorTokens.palette(for: .light).textPrimary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.top, 2)
                            }
                        }

                        detailCard {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Other candidates considered")
                                    .font(HomeStyle.metadata)
                                    .foregroundStyle(ColorTokens.palette(for: .light).textPrimary)
                                if otherCandidates.isEmpty {
                                    detailLine("Candidates", value: "None")
                                } else {
                                    ForEach(otherCandidates) { candidate in
                                        detailLine(
                                            candidate.observation.key.string,
                                            value: "\(candidate.salience.rawValue.uppercased()) · \(PersonaDebugViewModel.skipDescription(candidate) ?? PersonaDebugViewModel.deliveryDescription(candidate.delivery))"
                                        )
                                    }
                                }
                                Text("Why: \(trace.whyThisWon)")
                                    .font(HomeStyle.sans(.footnote))
                                    .foregroundStyle(ColorTokens.palette(for: .light).textMuted)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .padding(.top, 4)
                            }
                        }
                    }
                    .padding(20)
                }
                .scrollIndicators(.hidden)
            }
            .lightMenuScreen()
            .navigationTitle("Persona decision")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    TapButton("Done", cue: .menuBack) { dismiss() }
                        .font(HomeStyle.sans(.subheadline, weight: .medium))
                }
            }
        }
    }

    private func detailCard<Content: View>(
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 0, content: content)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .homeGlass(opacity: 0.6)
    }

    private func detailLine(_ title: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title)
                .foregroundStyle(ColorTokens.palette(for: .light).textMuted)
            Spacer(minLength: 8)
            Text(value)
                .foregroundStyle(ColorTokens.palette(for: .light).textPrimary)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
        .font(HomeStyle.sans(.caption))
    }

    private func meterRow(_ title: String, dots: Int, value: String) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(HomeStyle.sans(.caption))
                .foregroundStyle(ColorTokens.palette(for: .light).textMuted)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(meterText(dots))
                .font(HomeStyle.metadata)
                .foregroundStyle(ColorTokens.palette(for: .light).tabActive)
                .accessibilityLabel("\(dots) of 4")
            Text(value)
                .font(HomeStyle.caption)
                .foregroundStyle(ColorTokens.palette(for: .light).textPrimary)
                .frame(minWidth: 68, alignment: .trailing)
        }
    }

    private func meterText(_ dots: Int) -> String {
        let filled = min(4, max(0, dots))
        return String(repeating: "●", count: filled) + String(repeating: "○", count: 4 - filled)
    }

    private func familiarityLabel(_ familiarity: PersonaFamiliarity) -> String {
        switch familiarity {
        case .new: "New"
        case .familiar: "Familiar"
        case .established: "Established"
        case .longTerm: "Long term"
        }
    }
}
