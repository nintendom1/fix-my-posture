import SwiftUI
@testable import PostureAnalysisApp

/// Defects ordinary iPhones have today (rule R8). The set may only shrink, by a change that keeps
/// `LayoutGoldens.json` passing; it never grows, and nothing here is fixed by changing phone behaviour in this run.
enum DuoAuditPhoneBaseline {
    static let all: [KnownFailure] = [
        KnownFailure(screen: "complete", states: ["withHistory"], variant: "longName", postures: ["se", "pro"], sizes: [.large], id: .r("R6", "complete.exercise.0", "width"), note: "Single line truncates (needs more than its frame at its minimum scale)"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["se", "pro", "proMax"], id: .r("R2", "settings.slider.settingsEffectsVolume", "size"), note: "The system slider is 31 pt tall or less"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["se", "pro", "proMax"], id: .r("R2", "settings.slider.settingsMusicVolume", "size"), note: "The system slider is 31 pt tall or less"),
    ]
}
