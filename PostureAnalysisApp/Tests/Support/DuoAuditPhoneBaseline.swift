import SwiftUI
@testable import PostureAnalysisApp

/// Defects ordinary iPhones have today (rule R8). The set may only shrink, by a change that keeps
/// `LayoutGoldens.json` passing; it never grows, and nothing here is fixed by changing phone behaviour in this run.
enum DuoAuditPhoneBaseline {
    static let all: [KnownFailure] = [
        KnownFailure(screen: "complete", states: ["withHistory"], variant: "longName", postures: ["se"], sizes: [.large], id: .r("R6", "complete.exercise.0", "height"), note: "Shown in full on two lines, shrunk a little; the audit measures wrapped text at full size"),
    ]
}
