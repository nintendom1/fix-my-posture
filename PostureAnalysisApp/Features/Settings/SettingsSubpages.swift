import SwiftUI

struct SettingsRestPolicyPage: View {
    @Bindable var viewModel: SettingsViewModel

    private let choices: [(String, String, RestPolicy)] = [
        ("Exercise default", "Use the rest duration set by each exercise.", .exerciseDefault),
        ("30 seconds", "", .fixed(seconds: 30)),
        ("60 seconds", "", .fixed(seconds: 60)),
        ("90 seconds", "", .fixed(seconds: 90)),
        ("120 seconds", "", .fixed(seconds: 120))
    ]

    var body: some View {
        SettingsSubpage(title: "Rest between sets") {
            SettingsChoiceCard {
                ForEach(Array(choices.enumerated()), id: \.offset) { index, choice in
                    SettingsChoiceRow(
                        title: choice.0,
                        detail: choice.1,
                        isSelected: viewModel.restPolicy == choice.2,
                        showsSeparator: index > 0
                    ) {
                        viewModel.restPolicy = choice.2
                    }
                }
            }
        }
    }
}

struct SettingsWeightUnitPage: View {
    @Bindable var viewModel: SettingsViewModel

    var body: some View {
        SettingsSubpage(title: "Weight units") {
            SettingsChoiceCard {
                SettingsChoiceRow(title: "Pounds (lb)", isSelected: viewModel.weightUnit == .lb) {
                    viewModel.weightUnit = .lb
                }
                SettingsChoiceRow(title: "Kilograms (kg)", isSelected: viewModel.weightUnit == .kg, showsSeparator: true) {
                    viewModel.weightUnit = .kg
                }
            }
        }
    }
}

struct SettingsCameraFramingPage: View {
    @Bindable var viewModel: SettingsViewModel

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private let cameraBlue = RePhaseColors.buttonEnd

    var body: some View {
        let refreshRateLayout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(spacing: 12))
        SettingsSubpage(title: "Camera & framing") {
            SettingsChoiceCard {
                SettingsRow(
                    icon: "straighten",
                    title: "Camera tilt compensation",
                    iconColor: cameraBlue,
                    toggle: binding(\.cameraTiltCompensationEnabled)
                )
                SettingsRow(
                    icon: "photo_camera",
                    title: "Horizon line",
                    iconColor: cameraBlue,
                    toggle: binding(\.showHorizonLine),
                    showsSeparator: true
                )
                SettingsRow(
                    icon: "visibility",
                    title: "Alignment targets",
                    iconColor: cameraBlue,
                    toggle: binding(\.showAlignmentTargets),
                    showsSeparator: true
                )
                HStack(spacing: 12) {
                    SettingsIconTile(icon: "graphic_eq", color: cameraBlue)
                    refreshRateLayout {
                        Text("Feedback refresh rate")
                            .font(HomeStyle.sans(.body, weight: .medium))
                            .foregroundStyle(ColorTokens.palette(for: .light).textPrimary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Picker("Feedback refresh rate", selection: binding(\.feedbackRefreshRate)) {
                            Text("2 / sec").tag(2)
                            Text("5 / sec").tag(5)
                            Text("10 / sec").tag(10)
                        }
                        .pickerStyle(.menu)
                        .tint(ColorTokens.palette(for: .light).textMuted)
                    }
                }
                .frame(minHeight: 53)
                .padding(.horizontal, 14)
                .padding(.top, 1)
                .overlay(alignment: .top) {
                    Rectangle().fill(RePhaseColors.separator).frame(height: 1)
                }
            }
            Text("These controls apply to live camera feedback and saved photo reports.")
                .font(HomeStyle.caption)
                .foregroundStyle(ColorTokens.palette(for: .light).textSubtle)
                .padding(.horizontal, 4)
        }
    }

    private func binding<Value>(_ keyPath: ReferenceWritableKeyPath<SettingsViewModel, Value>) -> Binding<Value> {
        Binding(get: { viewModel[keyPath: keyPath] }, set: { viewModel[keyPath: keyPath] = $0 })
    }
}

struct SettingsPostureDisplayPage: View {
    @Bindable var viewModel: SettingsViewModel

    private let cameraBlue = RePhaseColors.buttonEnd

    var body: some View {
        SettingsSubpage(title: "Posture display") {
            SettingsChoiceCard {
                SettingsRow(
                    icon: "straighten",
                    title: "Horizon line",
                    iconColor: cameraBlue,
                    toggle: Binding(get: { viewModel.showHorizonLine }, set: { viewModel.showHorizonLine = $0 })
                )
            }
            Text("Report overlays")
                .font(HomeStyle.metadata)
                .foregroundStyle(ColorTokens.palette(for: .light).textMuted)
                .textCase(.uppercase)
                .tracking(1)
                .padding(.horizontal, 4)
                .padding(.top, 8)
            SettingsChoiceCard {
                SettingsInfoRow(title: "Alignment targets", detail: "Available in each report; not saved.")
                SettingsInfoRow(title: "Measured landmarks", detail: "Available in each report; not saved.", showsSeparator: true)
                SettingsInfoRow(title: "Alignment reference", detail: "Available in each report; not saved.", showsSeparator: true)
                SettingsInfoRow(title: "Measurement callouts", detail: "Available in each report; not saved.", showsSeparator: true)
            }
        }
    }
}

struct SettingsPrivacyPage: View {
    /// The developer workout recordings toggle is on.
    var recordsWorkouts = false

    var body: some View {
        SettingsTextPage(
            title: "Privacy",
            paragraphs: [
                "Posture photos and live camera frames are analyzed on this iPhone. Live camera frames are never recorded.",
                "A photo assessment is saved on this device only when you choose to save it. The app has no network or cloud processing."
            ] + (recordsWorkouts ? [
                "Workout recordings are on: each workout's joint positions and coach events are saved on this iPhone, never camera images. They leave the phone only when you share or copy them."
            ] : [])
        )
    }
}

struct SettingsAboutPage: View {
    var body: some View {
        SettingsTextPage(
            title: "About & medical notice",
            paragraphs: [
                "\(Branding.installedName) measures body landmarks and angles from an image.",
                "Measurements are geometric observations relative to your own baseline. They are not medical advice or a diagnosis, and the app is not a medical device."
            ]
        )
    }
}

struct SettingsDeveloperDiagnosticsPage: View {
    let viewModel: SettingsViewModel

    var body: some View {
        SettingsSubpage(title: "Developer diagnostics") {
            Text("Diagnostics are available from an assessment report. Open a saved report and tap Developer Diagnostics. Notification preview sends any character notification to this iPhone.")
                .font(HomeStyle.sans(.callout))
                .foregroundStyle(ColorTokens.palette(for: .light).textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .homeGlass(opacity: 0.6)

            if viewModel.latestAssessmentID != nil {
                TapButton("Open latest assessment", action: viewModel.openLatestAssessment)
                    .font(HomeStyle.sans(.body, weight: .medium))
                    .foregroundStyle(ColorTokens.palette(for: .light).tabActive)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .homeGlass(opacity: 0.6)
            }

            if viewModel.notificationPreview != nil {
                TapButton("Notification preview") { viewModel.navigate(to: .notificationPreview) }
                    .font(HomeStyle.sans(.body, weight: .medium))
                    .foregroundStyle(ColorTokens.palette(for: .light).tabActive)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .homeGlass(opacity: 0.6)
                    .accessibilityIdentifier("settingsNotificationPreviewButton")
            }

            if viewModel.personaDebug != nil {
                TapButton("Persona debug") { viewModel.navigate(to: .personaDebug) }
                    .font(HomeStyle.sans(.body, weight: .medium))
                    .foregroundStyle(ColorTokens.palette(for: .light).tabActive)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .homeGlass(opacity: 0.6)
                    .accessibilityIdentifier("settingsPersonaDebugButton")
            }

            if viewModel.adaptiveDebug != nil {
                TapButton("Adaptive training") { viewModel.navigate(to: .adaptiveDebug) }
                    .font(HomeStyle.sans(.body, weight: .medium))
                    .foregroundStyle(ColorTokens.palette(for: .light).tabActive)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .homeGlass(opacity: 0.6)
                    .accessibilityIdentifier("settingsAdaptiveDebugButton")
            }

            if viewModel.workoutRecordings != nil {
                TapButton("Workout recordings") { viewModel.navigate(to: .workoutRecordings) }
                    .font(HomeStyle.sans(.body, weight: .medium))
                    .foregroundStyle(ColorTokens.palette(for: .light).tabActive)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .homeGlass(opacity: 0.6)
                    .accessibilityIdentifier("settingsWorkoutRecordingsButton")
            }

            if viewModel.canResetWeek {
                TapButton("Reset week", action: viewModel.requestWeekReset)
                    .font(HomeStyle.sans(.body, weight: .medium))
                    .foregroundStyle(ColorTokens.palette(for: .light).tabActive)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .homeGlass(opacity: 0.6)
                    .accessibilityIdentifier("settingsResetWeekButton")
            }

            if viewModel.canAdvanceDay {
                TapButton("Next day", action: viewModel.requestNextDay)
                    .font(HomeStyle.sans(.body, weight: .medium))
                    .foregroundStyle(ColorTokens.palette(for: .light).tabActive)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .homeGlass(opacity: 0.6)
                    .accessibilityIdentifier("settingsNextDayButton")
                if let note = viewModel.storyDayNote {
                    Text(note)
                        .font(HomeStyle.metadata)
                        .foregroundStyle(ColorTokens.palette(for: .light).textSecondary)
                        .accessibilityIdentifier("settingsStoryDayNote")
                }
            }

            if viewModel.canResetStory {
                TapButton("Reset story", action: viewModel.requestStoryReset)
                    .font(HomeStyle.sans(.body, weight: .medium))
                    .foregroundStyle(ColorTokens.palette(for: .light).tabActive)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .homeGlass(opacity: 0.6)
                    .accessibilityIdentifier("settingsResetStoryButton")
            }
        }
        .alert("Reset week?", isPresented: Binding(
            get: { viewModel.isWeekResetConfirmationPresented },
            set: { if !$0 { viewModel.cancelWeekReset() } }
        )) {
            Button("Reset", role: .destructive, action: viewModel.confirmWeekReset)
            Button("Cancel", role: .cancel, action: viewModel.cancelWeekReset)
        } message: {
            Text("The current story week ends now and is rated. The next one starts at Day 1. Your workouts stay.")
        }
        .alert("Reset story?", isPresented: Binding(
            get: { viewModel.isStoryResetConfirmationPresented },
            set: { if !$0 { viewModel.cancelStoryReset() } }
        )) {
            Button("Reset", role: .destructive, action: viewModel.confirmStoryReset)
            Button("Cancel", role: .cancel, action: viewModel.cancelStoryReset)
        } message: {
            Text(SettingsViewModel.storyResetMessage)
        }
        .alert("Move to the next day?", isPresented: Binding(
            get: { viewModel.isNextDayConfirmationPresented },
            set: { if !$0 { viewModel.cancelNextDay() } }
        )) {
            Button("Next day", role: .destructive, action: viewModel.confirmNextDay)
            Button("Cancel", role: .cancel, action: viewModel.cancelNextDay)
        } message: {
            Text("The story treats today as the next day, as if one night passed. Your workouts and history keep "
                + "their real dates. This cannot be undone.")
        }
    }
}

struct SettingsTextPage: View {
    let title: String
    let paragraphs: [String]

    var body: some View {
        SettingsSubpage(title: title) {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array(paragraphs.enumerated()), id: \.offset) { _, paragraph in
                    Text(paragraph)
                        .font(HomeStyle.sans(.callout))
                        .foregroundStyle(ColorTokens.palette(for: .light).textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(16)
            .homeGlass(opacity: 0.6)
        }
    }
}

struct SettingsSubpage<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        ZStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    content
                }
                .padding(20)
            }
            .scrollIndicators(.hidden)
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .lightMenuScreen()
    }
}

private struct SettingsChoiceCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) { content }
            .menuCard()
    }
}

private struct SettingsChoiceRow: View {
    let title: String
    var detail = ""
    let isSelected: Bool
    var showsSeparator = false
    let action: () -> Void

    var body: some View {
        TapButton(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(HomeStyle.sans(.body, weight: .medium))
                        .foregroundStyle(ColorTokens.palette(for: .light).textPrimary)
                    if !detail.isEmpty {
                        Text(detail)
                            .font(HomeStyle.sans(.footnote))
                            .foregroundStyle(ColorTokens.palette(for: .light).textMuted)
                    }
                }
                Spacer(minLength: 8)
                if isSelected {
                    Image(material: "check")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(ColorTokens.palette(for: .light).tabActive)
                }
            }
            .frame(minHeight: detail.isEmpty ? 52 : 64)
            .padding(.horizontal, 16)
            .padding(.top, showsSeparator ? 1 : 0)
            .overlay(alignment: .top) {
                if showsSeparator { Rectangle().fill(RePhaseColors.separator).frame(height: 1) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.tap(.card))
    }
}

private struct SettingsInfoRow: View {
    let title: String
    let detail: String
    var showsSeparator = false

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(HomeStyle.sans(.subheadline, weight: .medium))
                .foregroundStyle(ColorTokens.palette(for: .light).textPrimary)
            Text(detail)
                .font(HomeStyle.caption)
                .foregroundStyle(ColorTokens.palette(for: .light).textMuted)
        }
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.top, showsSeparator ? 1 : 0)
        .overlay(alignment: .top) {
            if showsSeparator { Rectangle().fill(RePhaseColors.separator).frame(height: 1) }
        }
    }
}

struct SettingsIconTile: View {
    let icon: String
    let color: Color

    var body: some View {
        Image(material: icon)
            .font(.system(size: 17, weight: .semibold, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: 30, height: 30)
            .background(color, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    }
}
