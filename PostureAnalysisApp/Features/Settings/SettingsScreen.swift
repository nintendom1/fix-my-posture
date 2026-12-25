import SwiftUI

struct SettingsScreen: View {
    @State private var viewModel: SettingsViewModel

    private let coachPurple = RePhaseColors.buttonStart
    private let workoutOrange = RePhaseColors.navSelected
    private let cameraBlue = RePhaseColors.buttonEnd
    private let aboutGreen = RePhaseColors.panelAccent
    private let aboutNeutral = RePhaseColors.mutedInk

    init(viewModel: SettingsViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        NavigationStack(path: $viewModel.path) {
            settingsHome
                .navigationDestination(for: SettingsDestination.self, destination: destination(for:))
        }
        .tint(ColorTokens.palette(for: .light).tabActive)
        .environment(\.colorScheme, .light)
        .preferredColorScheme(.light)
        .task { await viewModel.refreshReminderAuthorization() }
    }

    private var settingsHome: some View {
        ZStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Spacer()
                        TapButton(cue: .menuBack, action: { viewModel.done() }) {
                            Text("Done")
                                .font(HomeStyle.button)
                                .foregroundStyle(ColorTokens.palette(for: .light).tabActive)
                                .lineLimit(1)
                                .fixedSize()
                                .frame(minWidth: 44, minHeight: 44)
                                .contentShape(Rectangle())
                                .designAnchor("settings.done", role: .control)
                        }
                        .frame(minWidth: 44, minHeight: 44)
                        .buttonStyle(.tap(.control))
                        .accessibilityIdentifier("settingsDoneButton")
                        .restsClear(in: "settings.content")
                    }

                    Text("Settings")
                        .font(HomeStyle.homeTitle)
                        .foregroundStyle(ColorTokens.palette(for: .light).textPrimary)
                        .designAnchor("settings.title", role: .text,
                                      reference: Text("Settings").font(HomeStyle.homeTitle))
                        .restsClear(in: "settings.content")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 8)

                    if viewModel.homeSections.contains(.adaptiveTraining),
                       let adaptiveTraining = viewModel.adaptiveTraining {
                        adaptiveTrainingGroup(adaptiveTraining)
                    }
                    coachGroup
                    soundGroup
                    workoutGroup
                    cameraPostureGroup
                    aboutGroup
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .hardwareColumn(margin: 20)
                .padding(.bottom, 28)
                .coordinateSpace(name: "settings.content")
                .designAuditScrollContent("settings")
            }
            .scrollIndicators(.hidden)
            .designAuditScrollViewport("settings")
        }
        .lightMenuScreen()
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { viewModel.adaptiveTraining?.refresh() }
    }

    private var coachGroup: some View {
        settingsGroup(
            title: "Coach",
            titleAnchor: "settings.coachingGroup",
            footer: "Coaching briefly lowers your music while it speaks."
        ) {
            SettingsRow(
                icon: "record_voice_over",
                title: "Spoken coaching",
                iconColor: coachPurple,
                toggle: binding(\.spokenCoachingEnabled)
            )
            .designAnchor("settings.spokenCoaching")

            SettingsRow(
                icon: "mic",
                title: "Voice commands",
                iconColor: coachPurple,
                toggle: binding(\.voiceCommandsEnabled),
                showsSeparator: true
            )
            .designAnchor("settings.voiceCommands")

            SettingsRow(
                icon: "help",
                title: "What you can say",
                iconColor: coachPurple,
                showsChevron: true,
                showsSeparator: true,
                action: { viewModel.navigate(to: .voiceCommandsHelp) }
            )
            .designAnchor("settings.voiceHelp")

            SettingsRow(
                icon: "timer",
                title: "Rest between sets",
                iconColor: coachPurple,
                value: viewModel.restPolicyLabel,
                showsChevron: true,
                showsSeparator: true,
                action: { viewModel.navigate(to: .restPolicy) }
            )
            .designAnchor("settings.restBetweenSets")
        }
    }

    private var soundGroup: some View {
        settingsGroup(
            title: "Sound",
            titleAnchor: nil,
            footer: "Music is quiet by default and stays silent while another app plays audio. "
                + "Workouts are silent for now."
        ) {
            SettingsRow(
                icon: "volume_up",
                title: "Music",
                iconColor: coachPurple,
                toggle: binding(\.musicEnabled)
            )
            .accessibilityIdentifier("settingsMusicToggle")

            SettingsVolumeRow(
                title: "Music volume",
                value: binding(\.musicVolume),
                isDisabled: !viewModel.musicEnabled,
                identifier: "settingsMusicVolume"
            )

            SettingsRow(
                icon: "graphic_eq",
                title: "Effects",
                iconColor: coachPurple,
                toggle: binding(\.effectsEnabled),
                showsSeparator: true
            )
            .accessibilityIdentifier("settingsEffectsToggle")

            SettingsVolumeRow(
                title: "Effects volume",
                value: binding(\.effectsVolume),
                isDisabled: !viewModel.effectsEnabled,
                identifier: "settingsEffectsVolume"
            )

            // Hidden until there is workout music; the saved choice and the gate stay for when it ships.
            if AudioGate.workoutMusicShips {
                SettingsRow(
                    icon: "fitness_center",
                    title: "Music during workouts",
                    iconColor: coachPurple,
                    toggle: binding(\.musicDuringWorkouts),
                    showsSeparator: true
                )
                .accessibilityIdentifier("settingsMusicDuringWorkoutsToggle")
            }
        }
    }

    private func adaptiveTrainingGroup(_ model: AdaptiveTrainingSettingsViewModel) -> some View {
        settingsGroup(title: "Adaptive Training", titleAnchor: nil) {
            SettingsRow(
                icon: "fitness_center",
                title: "Adaptive Training",
                iconColor: coachPurple,
                value: model.rowValue,
                showsChevron: true,
                action: { viewModel.navigate(to: .adaptiveTraining) }
            )
            .accessibilityIdentifier("settingsAdaptiveTrainingRow")
        }
    }

    private var workoutGroup: some View {
        settingsGroup(title: "Workout", titleAnchor: "settings.workoutGroup",
                      footer: "Joint angles shows each side's joint angle and rep position, the weight, "
                          + "and your last rep's form readings during a workout.") {
            SettingsRow(
                icon: "scale",
                title: "Weight units",
                iconColor: workoutOrange,
                value: viewModel.weightUnitLabel,
                showsChevron: true,
                action: { viewModel.navigate(to: .weightUnit) }
            )
            .designAnchor("settings.weightUnits")

            SettingsRow(
                icon: "play_circle",
                title: "Start by holding position",
                iconColor: workoutOrange,
                toggle: binding(\.startByHoldingEnabled),
                showsSeparator: true
            )
            .designAnchor("settings.startByHolding")

            SettingsRow(
                icon: "straighten",
                title: "Joint angles",
                iconColor: workoutOrange,
                toggle: binding(\.showsJointAngles),
                showsSeparator: true
            )
            .designAnchor("settings.jointAngles")

            SettingsRow(
                icon: "notifications",
                title: "Workout reminders",
                iconColor: workoutOrange,
                value: viewModel.workoutRemindersValue,
                valueAnchor: "settings.reminders.value",
                showsChevron: true,
                showsSeparator: true,
                action: { viewModel.navigate(to: .workoutReminders) }
            )
            .designAnchor("settings.reminders")
        }
        .padding(.top, 3)
    }

    private var cameraPostureGroup: some View {
        settingsGroup(title: "Camera & Posture", titleAnchor: "settings.cameraPostureGroup") {
            SettingsRow(
                icon: "photo_camera",
                title: "Camera & framing",
                iconColor: cameraBlue,
                showsChevron: true,
                action: { viewModel.navigate(to: .cameraAndFraming) }
            )
            .designAnchor("settings.cameraFraming")

            SettingsRow(
                icon: "screen_rotation",
                title: "Tilt warnings",
                iconColor: cameraBlue,
                toggle: binding(\.tiltWarningsEnabled),
                showsSeparator: true
            )
            .designAnchor("settings.tiltWarnings")

            SettingsRow(
                icon: "accessibility_new",
                title: "Posture display",
                iconColor: cameraBlue,
                showsChevron: true,
                showsSeparator: true,
                action: { viewModel.navigate(to: .postureDisplay) }
            )
            .designAnchor("settings.postureDisplay")
        }
    }

    private var aboutGroup: some View {
        settingsGroup(
            title: "About",
            titleAnchor: nil,
            footer: "Camera frames are analyzed on this iPhone and never recorded."
        ) {
            SettingsRow(
                icon: "lock",
                title: "Privacy",
                iconColor: aboutGreen,
                value: "On-device",
                showsChevron: true,
                action: { viewModel.navigate(to: .privacy) }
            )
            SettingsRow(
                icon: "info",
                title: "About & medical notice",
                iconColor: aboutNeutral,
                showsChevron: true,
                showsSeparator: true,
                action: { viewModel.navigate(to: .about) }
            )
            SettingsRow(
                icon: "description",
                title: "Acknowledgements",
                iconColor: aboutNeutral,
                showsChevron: true,
                showsSeparator: true,
                action: { viewModel.navigate(to: .acknowledgements) }
            )
            SettingsRow(
                icon: "code",
                title: "Developer diagnostics",
                iconColor: aboutNeutral,
                showsChevron: true,
                showsSeparator: true,
                action: { viewModel.navigate(to: .developerDiagnostics) }
            )
        }
    }

    @ViewBuilder
    private func settingsGroup<Content: View>(
        title: String,
        titleAnchor: String?,
        footer: String? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(HomeStyle.metadata)
                .tracking(1)
                .textCase(.uppercase)
                .foregroundStyle(ColorTokens.palette(for: .light).textMuted)
                .modifier(SettingsAnchor(name: titleAnchor))
                .padding(.horizontal, 4)

            VStack(spacing: 0, content: content)
                .menuCard()

            if let footer {
                Text(footer)
                    .font(HomeStyle.caption)
                    .lineSpacing(2)
                    .foregroundStyle(ColorTokens.palette(for: .light).textSubtle)
                    .padding(.horizontal, 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .restsClear(in: "settings.content")
        .padding(.top, 18)
    }

    @ViewBuilder
    private func destination(for destination: SettingsDestination) -> some View {
        switch destination {
        case .voiceCommandsHelp:
            VoiceCommandsHelpView(
                sections: VoiceCommandHelp.sections(exercises: ExerciseCatalog.all),
                suggestions: [],
                micStatus: viewModel.voiceCommandsEnabled ? .off : .muted,
                isMicMuted: !viewModel.voiceCommandsEnabled,
                isCoachMuted: !viewModel.spokenCoachingEnabled,
                onSetMicMuted: { viewModel.voiceCommandsEnabled = !$0 },
                onSetCoachMuted: { viewModel.spokenCoachingEnabled = !$0 },
                progressLine: nil,
                onRetry: {},
                onOpenSettings: {},
                onDone: viewModel.popToPreviousPage,
                wrapsInNavigationStack: false,
                isStandaloneHelp: true
            )
        case .restPolicy:
            SettingsRestPolicyPage(viewModel: viewModel)
        case .weightUnit:
            SettingsWeightUnitPage(viewModel: viewModel)
        case .workoutReminders:
            WorkoutRemindersSettingsPage(viewModel: viewModel)
        case .cameraAndFraming:
            SettingsCameraFramingPage(viewModel: viewModel)
        case .postureDisplay:
            SettingsPostureDisplayPage(viewModel: viewModel)
        case .privacy:
            SettingsPrivacyPage(recordsWorkouts: viewModel.workoutRecordings?.isRecordingEnabled ?? false)
        case .about:
            SettingsAboutPage()
        case .acknowledgements:
            AcknowledgementsView(wrapsInNavigationStack: false)
        case .developerDiagnostics:
            SettingsDeveloperDiagnosticsPage(viewModel: viewModel)
        case .notificationPreview:
            if let preview = viewModel.notificationPreview {
                NotificationPreviewScreen(viewModel: preview)
            }
        case .personaDebug:
            if let personaDebug = viewModel.personaDebug {
                PersonaDebugScreen(viewModel: personaDebug)
            }
        case .adaptiveDebug:
            if let adaptiveDebug = viewModel.adaptiveDebug {
                AdaptiveDebugScreen(viewModel: adaptiveDebug)
            }
        case .workoutRecordings:
            if let workoutRecordings = viewModel.workoutRecordings {
                WorkoutRecordingsScreen(viewModel: workoutRecordings)
            }
        case .adaptiveTraining:
            if let adaptiveTraining = viewModel.adaptiveTraining {
                AdaptiveTrainingSettingsPage(viewModel: adaptiveTraining)
            }
        case .calibration:
            if let calibration = viewModel.calibration {
                CalibrationScreen(viewModel: calibration)
            }
        }
    }

    private func binding<Value>(_ keyPath: ReferenceWritableKeyPath<SettingsViewModel, Value>) -> Binding<Value> {
        Binding(get: { viewModel[keyPath: keyPath] }, set: { viewModel[keyPath: keyPath] = $0 })
    }
}

private struct WorkoutRemindersSettingsPage: View {
    @Bindable var viewModel: SettingsViewModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// A label beside its picker, stacked at accessibility sizes.
    private var pickerRowLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout())
    }

    private let reminderOrange = RePhaseColors.navSelected

    var body: some View {
        ZStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(spacing: 0) {
                        SettingsRow(
                            icon: "notifications",
                            title: "Workout Reminders",
                            iconColor: reminderOrange,
                            toggle: Binding(
                                get: { viewModel.workoutRemindersEnabled },
                                set: { viewModel.workoutRemindersEnabled = $0 }
                            )
                        )

                        if viewModel.workoutRemindersEnabled {
                            settingDivider
                            repeatPicker
                            settingDivider
                            if viewModel.workoutReminderSettings.recurrence == .everyOtherDay {
                                dateRow(title: "Starts", selection: startDateBinding, components: .date)
                                settingDivider
                            } else if viewModel.workoutReminderSettings.recurrence == .weekly {
                                weekdayPicker
                                settingDivider
                            }
                            dateRow(title: "Time", selection: timeBinding, components: .hourAndMinute)
                            settingDivider
                            stylePicker
                        }
                    }
                    .menuCard()

                    if viewModel.workoutRemindersEnabled {
                        Text(styleFooter)
                            .font(HomeStyle.caption)
                            .foregroundStyle(ColorTokens.palette(for: .light).textSubtle)
                            .padding(.horizontal, 4)

                        if viewModel.workoutReminderSettings.style == .character {
                            extraPersonableCard
                        }

                        if viewModel.reminderAuthorization == .denied {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Notifications are turned off for \(Branding.installedName).")
                                    .font(HomeStyle.metadata)
                                    .foregroundStyle(ColorTokens.palette(for: .light).textMuted)
                                TapButton("Open Notification Settings", action: viewModel.openNotificationSettings)
                                    .font(HomeStyle.button)
                                    .foregroundStyle(ColorTokens.palette(for: .light).tabActive)
                            }
                            .padding(.horizontal, 4)
                        } else {
                            Text("Reminders are scheduled on this iPhone and can be changed at any time.")
                                .font(HomeStyle.caption)
                                .foregroundStyle(ColorTokens.palette(for: .light).textSubtle)
                                .padding(.horizontal, 4)
                        }
                    }
                }
                .padding(20)
            }
            .scrollIndicators(.hidden)
        }
        .navigationTitle("Workout Reminders")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .lightMenuScreen()
        .task { await viewModel.refreshReminderAuthorization() }
        .alert("Reset Persona?", isPresented: personaResetConfirmationBinding) {
            Button("Reset", role: .destructive) {
                Task { await viewModel.confirmPersonaReset() }
            }
            Button("Cancel", role: .cancel) {
                viewModel.cancelPersonaReset()
            }
        } message: {
            Text("She’ll get to know you again from scratch. Your workouts, assessments, and settings stay.")
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { await viewModel.refreshReminderAuthorization() }
        }
    }

    private var repeatPicker: some View {
        pickerRowLayout {
            Text("Repeat")
                .font(HomeStyle.sans(.body, weight: .medium))
                .foregroundStyle(ColorTokens.palette(for: .light).textPrimary)
            Spacer(minLength: 8)
            Picker("Repeat", selection: Binding(
                get: { viewModel.workoutReminderSettings.recurrence },
                set: { recurrence in viewModel.selectReminderRecurrence(recurrence) }
            )) {
                ForEach(WorkoutReminderRecurrence.allCases) { recurrence in
                    Text(recurrence.title).tag(recurrence)
                }
            }
            .pickerStyle(.menu)
            .tint(ColorTokens.palette(for: .light).textMuted)
            .accessibilityIdentifier("workoutReminderRecurrencePicker")
        }
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .padding(.horizontal, 16)
    }

    private var extraPersonableCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsRow(
                icon: "visibility",
                title: "Extra Personable",
                iconColor: reminderOrange,
                toggle: Binding(
                    get: { viewModel.extraPersonableEnabled },
                    set: { viewModel.extraPersonableEnabled = $0 }
                )
            )
            Text("She may occasionally notice progress, habits, and patterns from your workout and posture history.")
                .font(HomeStyle.caption)
                .foregroundStyle(ColorTokens.palette(for: .light).textSubtle)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16)
                .padding(.bottom, 14)

            SettingsRow(
                icon: "restart_alt",
                title: "Reset Persona",
                iconColor: reminderOrange,
                showsSeparator: true,
                action: viewModel.requestPersonaReset
            )
            .accessibilityIdentifier("settingsResetPersona")
        }
        .menuCard()
        .accessibilityIdentifier("settingsExtraPersonableCard")
    }

    private var personaResetConfirmationBinding: Binding<Bool> {
        Binding(
            get: { viewModel.isPersonaResetConfirmationPresented },
            set: { isPresented in
                if !isPresented { viewModel.cancelPersonaReset() }
            }
        )
    }

    private var stylePicker: some View {
        pickerRowLayout {
            Text("Style")
                .font(HomeStyle.sans(.body, weight: .medium))
                .foregroundStyle(ColorTokens.palette(for: .light).textPrimary)
            Spacer(minLength: 8)
            Picker("Style", selection: Binding(
                get: { viewModel.workoutReminderSettings.style },
                set: { style in viewModel.updateReminderSettings { $0.style = style } }
            )) {
                ForEach(WorkoutReminderStyle.allCases) { style in
                    Text(style.title).tag(style)
                }
            }
            .pickerStyle(.menu)
            .tint(ColorTokens.palette(for: .light).textMuted)
            .accessibilityIdentifier("workoutReminderStylePicker")
        }
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .padding(.horizontal, 16)
    }

    private var styleFooter: String {
        switch viewModel.workoutReminderSettings.style {
        case .character:
            "Your character sends messages that change with your streak, may follow up later in the day, and replies after you finish a workout."
        case .plain:
            "One reminder at your chosen time."
        }
    }

    private var weekdayPicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Days")
                .font(HomeStyle.sans(.body, weight: .medium))
                .foregroundStyle(ColorTokens.palette(for: .light).textPrimary)
            HStack(spacing: 6) {
                ForEach(1...7, id: \.self) { weekday in
                    let selected = viewModel.workoutReminderSettings.weekdays.contains(weekday)
                    let label = shortWeekdayLabels[weekday - 1]
                    TapButton(action: {
                        viewModel.updateReminderSettings { settings in
                            if settings.weekdays.contains(weekday) {
                                guard settings.weekdays.count > 1 else { return }
                                settings.weekdays.remove(weekday)
                            } else {
                                settings.weekdays.insert(weekday)
                            }
                        }
                    }) {
                        Text(label)
                            .font(HomeStyle.sans(.subheadline, weight: .medium))
                            .foregroundStyle(selected ? Color.white : ColorTokens.palette(for: .light).textMuted)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(
                                selected ? ColorTokens.palette(for: .light).tabActive : RePhaseColors.controlFill,
                                in: Circle()
                            )
                    }
                    .buttonStyle(.tap(.icon))
                    .accessibilityLabel(weekdayNames[weekday - 1])
                    .accessibilityValue(selected ? "Selected" : "Not selected")
                    .accessibilityIdentifier("workoutReminderWeekday\(weekday)")
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func dateRow(title: String, selection: Binding<Date>, components: DatePickerComponents) -> some View {
        HStack {
            Text(title)
                .font(HomeStyle.sans(.body, weight: .medium))
                .foregroundStyle(ColorTokens.palette(for: .light).textPrimary)
            Spacer(minLength: 8)
            DatePicker(title, selection: selection, displayedComponents: components)
                .labelsHidden()
                .datePickerStyle(.compact)
                .tint(ColorTokens.palette(for: .light).tabActive)
                .accessibilityIdentifier(title == "Time" ? "workoutReminderTimePicker" : "workoutReminderStartDatePicker")
        }
        .frame(minHeight: 52)
        .padding(.horizontal, 16)
    }

    private var timeBinding: Binding<Date> {
        Binding(
            get: {
                var components = Calendar.current.dateComponents([.year, .month, .day], from: Date())
                components.hour = viewModel.workoutReminderSettings.hour
                components.minute = viewModel.workoutReminderSettings.minute
                return Calendar.current.date(from: components) ?? Date()
            },
            set: { date in
                let components = Calendar.current.dateComponents([.hour, .minute], from: date)
                viewModel.updateReminderSettings {
                    $0.hour = components.hour ?? $0.hour
                    $0.minute = components.minute ?? $0.minute
                }
            }
        )
    }

    private var startDateBinding: Binding<Date> {
        Binding(
            get: { viewModel.workoutReminderSettings.everyOtherDayStartDate },
            set: { date in viewModel.updateReminderSettings { $0.everyOtherDayStartDate = date } }
        )
    }

    private var settingDivider: some View {
        Rectangle().fill(RePhaseColors.separator).frame(height: 1)
    }

    private var shortWeekdayLabels: [String] {
        DateFormatter().veryShortWeekdaySymbols ?? ["S", "M", "T", "W", "T", "F", "S"]
    }

    private var weekdayNames: [String] {
        DateFormatter().weekdaySymbols ?? ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
    }
}

private struct SettingsAnchor: ViewModifier {
    let name: String?

    @ViewBuilder
    func body(content: Content) -> some View {
        if let name {
            content.designAnchor(name)
        } else {
            content
        }
    }
}
