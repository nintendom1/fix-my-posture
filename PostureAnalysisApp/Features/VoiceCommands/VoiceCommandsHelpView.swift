import SwiftUI
import UIKit

/// Every voice command, readable from across the room. Opens by voice ("what can I say") or by
/// touch, and closes by voice ("close"). The workout keeps running behind it.
struct VoiceCommandsHelpView: View {
    let sections: [VoiceCommandHelp.Section]
    /// Commands that make sense right now.
    let suggestions: [VoiceCommandHelp.Entry]
    let micStatus: VoiceStatus
    let isMicMuted: Bool
    let isCoachMuted: Bool
    let onSetMicMuted: (Bool) -> Void
    let onSetCoachMuted: (Bool) -> Void
    /// Live progress, since counting continues while this is open.
    let progressLine: String?
    let onRetry: () -> Void
    let onOpenSettings: () -> Void
    let onDone: () -> Void
    var wrapsInNavigationStack = true
    var isStandaloneHelp = false

    @ScaledMetric(relativeTo: .title2) private var chipMinWidth: CGFloat = 150

    private var palette: ColorPalette { ColorTokens.palette(for: .light) }

    var body: some View {
        Group {
            if wrapsInNavigationStack {
                NavigationStack { page }
            } else {
                page
            }
        }
        .tint(palette.tabActive)
        .environment(\.colorScheme, .light)
    }

    private var page: some View {
            ZStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        if !isStandaloneHelp {
                            statusHeader
                            soundToggles
                        }
                        if !isStandaloneHelp, let banner {
                            banner
                        }
                        if !isStandaloneHelp, !suggestions.isEmpty {
                            rightNow
                        }
                        ForEach(sections) { section in
                            sectionView(section)
                        }
                        Text(isStandaloneHelp
                             ? "Voice commands are available during workouts when voice commands are turned on."
                             : "The coach doesn't listen while it's speaking. Say \u{201C}close\u{201D} to go back.")
                            .font(HomeStyle.body)
                            .foregroundStyle(palette.textMuted)
                    }
                    .padding(20)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle("Voice Commands")
            .navigationBarTitleDisplayMode(.inline)
            // No forced color scheme on the presentation: the help sheet can open over the workout camera.
            .rePhaseMenuScreen()
            .toolbarColorScheme(.light, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    TapButton("Done", cue: .menuBack, action: onDone)
                        .font(HomeStyle.button)
                        .tint(palette.tabActive)
                        .accessibilityIdentifier("voiceCommandsDoneButton")
                }
            }
    }

    private var statusHeader: some View {
        HStack(spacing: 12) {
            Image(systemName: VoiceStatusPresentation.symbol(for: micStatus))
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(headerColor)
                .frame(width: 44, height: 44)
                .background(Circle().fill(RePhaseColors.controlFill))
            VStack(alignment: .leading, spacing: 2) {
                Text(VoiceStatusPresentation.label(for: micStatus))
                    .font(HomeStyle.serif(.headline, weight: .medium))
                    .foregroundStyle(palette.textPrimary)
                if let progressLine {
                    Text(progressLine)
                        .font(HomeStyle.body)
                        .monospacedDigit()
                        .foregroundStyle(palette.textSecondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// The status colors on the light sheet (the HUD's are light-on-dark).
    private var headerColor: Color {
        switch micStatus {
        case .listening: return palette.success
        case .muted: return palette.danger
        case .needsPermission, .unavailable: return palette.warning
        case .coachSpeaking, .paused, .off, .requestingPermission: return palette.textMuted
        }
    }

    private var soundToggles: some View {
        VStack(spacing: 4) {
            Toggle(isOn: Binding(get: { !isMicMuted }, set: { onSetMicMuted(!$0) })) {
                Label("Voice commands", systemImage: "mic")
                    .font(HomeStyle.body)
                    .foregroundStyle(palette.textPrimary)
            }
            Toggle(isOn: Binding(get: { !isCoachMuted }, set: { onSetCoachMuted(!$0) })) {
                Label("Coach voice", systemImage: "speaker.wave.2")
                    .font(HomeStyle.body)
                    .foregroundStyle(palette.textPrimary)
            }
        }
        .padding(14)
        .tint(palette.tabActive)
        .homeGlass(opacity: 0.6)
    }

    /// Recovery for permission, failure, and pauses; nil while voice is working.
    private var banner: AnyView? {
        let message: String
        let button: (title: String, action: () -> Void)
        switch micStatus {
        case .needsPermission:
            message = "Voice commands need microphone and speech recognition access. Speech is recognized on this iPhone and never recorded."
            button = ("Open Settings", onOpenSettings)
        case .unavailable(let reason):
            message = reason + " The buttons still work."
            button = ("Try Again", onRetry)
        case .paused, .off:
            message = "Listening is paused, for example after a call. The buttons still work."
            button = ("Try Again", onRetry)
        case .muted:
            message = "The microphone is muted, so voice commands are off. The buttons still work."
            button = ("Unmute Microphone", { onSetMicMuted(false) })
        case .listening, .coachSpeaking, .requestingPermission:
            return nil
        }
        return AnyView(
            VStack(alignment: .leading, spacing: 10) {
                Text(message)
                    .font(HomeStyle.body)
                    .foregroundStyle(palette.textPrimary)
                TapButton(button.title, action: button.action)
                    .font(HomeStyle.button)
                    .foregroundStyle(palette.warning)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.warning.opacity(0.12), in: RePhasePanelShape())
            .overlay(RePhasePanelShape().stroke(palette.warning.opacity(0.35), lineWidth: 1))
        )
    }

    private var rightNow: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Right now")
                .font(HomeStyle.metadata)
                .tracking(1)
                .textCase(.uppercase)
                .foregroundStyle(palette.textMuted)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: chipMinWidth), spacing: 10, alignment: .leading)],
                      alignment: .leading, spacing: 10) {
                ForEach(suggestions) { entry in
                    Text("\u{201C}\(entry.title)\u{201D}")
                        .font(HomeStyle.serif(.title3, weight: .medium))
                        .foregroundStyle(palette.textPrimary)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(palette.brand.opacity(0.1), in: RePhasePanelShape())
                        .overlay(RePhasePanelShape().stroke(palette.tabActive.opacity(0.25), lineWidth: 1))
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Right now, you can say " + suggestions.map(\.title).joined(separator: ", "))
    }

    private func sectionView(_ section: VoiceCommandHelp.Section) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(section.title)
                .font(HomeStyle.metadata)
                .tracking(1)
                .textCase(.uppercase)
                .foregroundStyle(palette.textMuted)
            VStack(spacing: 8) {
              ForEach(section.entries) { entry in
                VStack(alignment: .leading, spacing: 4) {
                    Text("\u{201C}\(entry.title)\u{201D}")
                        .font(HomeStyle.serif(.title3, weight: .medium))
                        .foregroundStyle(palette.textPrimary)
                    Text(entry.detail)
                        .font(HomeStyle.body)
                        .foregroundStyle(palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if !entry.alternates.isEmpty {
                        Text("Also: " + entry.alternates.map { "\u{201C}\($0)\u{201D}" }.joined(separator: ", "))
                            .font(HomeStyle.sans(.footnote))
                            .foregroundStyle(palette.textMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if entry.isDestructive {
                        Label("Say it on its own", systemImage: "exclamationmark.bubble")
                            .font(HomeStyle.sans(.footnote))
                            .foregroundStyle(palette.warning)
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .homeGlass(opacity: 0.6)
                .accessibilityElement(children: .combine)
              }
            }
        }
    }
}
