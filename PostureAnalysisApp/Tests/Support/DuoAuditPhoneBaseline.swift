import SwiftUI
@testable import PostureAnalysisApp

/// Defects ordinary iPhones have today (rule R8). The set may only shrink, by a change that keeps
/// `LayoutGoldens.json` passing; it never grows, and nothing here is fixed by changing phone behaviour in this run.
enum DuoAuditPhoneBaseline {
    static let all: [KnownFailure] = [
        KnownFailure(screen: "sheet", states: ["adaptiveInvitation"], postures: ["se", "pro", "proMax"], id: .r("R2", "adaptive.notNow", "window"), minimumOS: 27, note: "iOS 27 draws the sheet scaled ~0.96: Not now is 42 pt tall"),
        KnownFailure(screen: "complete", states: ["withHistory", "withoutHistory"], postures: ["se", "pro", "proMax"], id: .r("R2", "complete.close", "window"), note: "40 pt close button (WorkoutCompleteScreen header)"),
        KnownFailure(screen: "complete", states: ["withHistory"], postures: ["se", "pro", "proMax"], id: .r("R2", "complete.history", "window"), note: "18 pt text button (WorkoutCompleteScreen historyButton)"),
        KnownFailure(screen: "complete", states: ["withHistory"], variant: "longName", postures: ["se", "pro"], sizes: [.large], id: .r("R6", "complete.exercise.0", "width"), note: "Single line truncates (needs more than its frame at its minimum scale)"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["se", "pro", "proMax"], id: .r("R2", "settings.done", "window"), note: "Done is 20 pt tall"),
        KnownFailure(screen: "workout", states: ["active"], variant: "longName", postures: ["se", "pro", "proMax"], id: .r("R6", "camera.title", "width"), note: "Single line truncates (needs more than its frame at its minimum scale)"),
    ]
}
