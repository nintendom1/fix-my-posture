import SwiftUI
@testable import PostureAnalysisApp

/// Defects ordinary iPhones have today (rule R8). The set may only shrink, by a change that keeps
/// `LayoutGoldens.json` passing; it never grows, and nothing here is fixed by changing phone behaviour in this run.
enum DuoAuditPhoneBaseline {
    static let all: [KnownFailure] = [
        KnownFailure(screen: "complete", states: ["withHistory", "withoutHistory"], postures: ["se", "pro", "proMax"], id: .r("R2", "complete.close", "size"), note: "40 pt close button (WorkoutCompleteScreen header)"),
        KnownFailure(screen: "complete", states: ["withHistory"], postures: ["se", "pro", "proMax"], id: .r("R2", "complete.history", "size"), note: "18 pt text button (WorkoutCompleteScreen historyButton)"),
        KnownFailure(screen: "complete", states: ["withHistory"], variant: "longName", postures: ["se", "pro"], sizes: [.large], id: .r("R6", "complete.exercise.0", "width"), note: "Single line truncates (needs more than its frame at its minimum scale)"),
        KnownFailure(screen: "posture", states: ["root"], postures: ["se", "pro", "proMax"], id: .r("R2", "posture.seeAll", "size"), note: "\"See all\" is a 20 pt tall text button"),
        KnownFailure(screen: "progress", states: ["root"], postures: ["se", "pro", "proMax"], id: .r("R2", "progress.seeAll", "size"), note: "\"See all\" is a 20 pt tall text button"),
        KnownFailure(screen: "routines", states: ["root"], postures: ["se", "pro", "proMax"], id: .r("R2", "routines.card.legsPush.menu", "size"), note: "The actions menu is 36 by 32 pt"),
        KnownFailure(screen: "routines", states: ["root"], postures: ["se", "pro", "proMax"], id: .r("R2", "routines.card.legsPush.start", "size"), note: "Start is 40 pt tall"),
        KnownFailure(screen: "routines", states: ["root"], postures: ["se", "pro", "proMax"], id: .r("R2", "routines.card.quickStrength.menu", "size"), note: "The actions menu is 36 by 32 pt"),
        KnownFailure(screen: "routines", states: ["root"], postures: ["se", "pro", "proMax"], id: .r("R2", "routines.card.quickStrength.start", "size"), note: "Start is 40 pt tall"),
        KnownFailure(screen: "routines", states: ["root"], postures: ["se", "pro", "proMax"], id: .r("R2", "routines.card.upperBody.menu", "size"), note: "The actions menu is 36 by 32 pt"),
        KnownFailure(screen: "routines", states: ["root"], postures: ["se", "pro", "proMax"], id: .r("R2", "routines.card.upperBody.start", "size"), note: "Start is 40 pt tall"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["se", "pro", "proMax"], id: .r("R2", "settings.row.About & medical notice", "size"), note: "Only the switch or the row text takes taps, under 44 pt tall: the 52 pt frame around it does not"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["se", "pro", "proMax"], id: .r("R2", "settings.row.Acknowledgements", "size"), note: "Only the switch or the row text takes taps, under 44 pt tall: the 52 pt frame around it does not"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["se", "pro", "proMax"], id: .r("R2", "settings.row.Camera & framing", "size"), note: "Only the switch or the row text takes taps, under 44 pt tall: the 52 pt frame around it does not"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["se", "pro", "proMax"], id: .r("R2", "settings.row.Developer diagnostics", "size"), note: "Only the switch or the row text takes taps, under 44 pt tall: the 52 pt frame around it does not"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["se", "pro", "proMax"], id: .r("R2", "settings.row.Effects", "size"), note: "Only the switch or the row text takes taps, under 44 pt tall: the 52 pt frame around it does not"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["se", "pro", "proMax"], id: .r("R2", "settings.row.Music", "size"), note: "Only the switch or the row text takes taps, under 44 pt tall: the 52 pt frame around it does not"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["se", "pro", "proMax"], id: .r("R2", "settings.row.Posture display", "size"), note: "Only the switch or the row text takes taps, under 44 pt tall: the 52 pt frame around it does not"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["se", "pro", "proMax"], id: .r("R2", "settings.row.Privacy", "size"), note: "Only the switch or the row text takes taps, under 44 pt tall: the 52 pt frame around it does not"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["pro", "proMax"], id: .r("R2", "settings.row.Rest between sets", "size"), note: "Only the switch or the row text takes taps, under 44 pt tall: the 52 pt frame around it does not"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["se", "pro", "proMax"], id: .r("R2", "settings.row.Spoken coaching", "size"), note: "Only the switch or the row text takes taps, under 44 pt tall: the 52 pt frame around it does not"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["se", "pro", "proMax"], id: .r("R2", "settings.row.Start by holding position", "size"), note: "Only the switch or the row text takes taps, under 44 pt tall: the 52 pt frame around it does not"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["se", "pro", "proMax"], id: .r("R2", "settings.row.Tilt warnings", "size"), note: "Only the switch or the row text takes taps, under 44 pt tall: the 52 pt frame around it does not"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["se", "pro", "proMax"], id: .r("R2", "settings.row.Voice commands", "size"), note: "Only the switch or the row text takes taps, under 44 pt tall: the 52 pt frame around it does not"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["se", "pro", "proMax"], id: .r("R2", "settings.row.Weight units", "size"), note: "Only the switch or the row text takes taps, under 44 pt tall: the 52 pt frame around it does not"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["se", "pro", "proMax"], id: .r("R2", "settings.row.What you can say", "size"), note: "Only the switch or the row text takes taps, under 44 pt tall: the 52 pt frame around it does not"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["se", "pro", "proMax"], id: .r("R2", "settings.row.Workout reminders", "size"), note: "Only the switch or the row text takes taps, under 44 pt tall: the 52 pt frame around it does not"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["se", "pro", "proMax"], id: .r("R2", "settings.slider.settingsEffectsVolume", "size"), note: "The system slider is 31 pt tall or less"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["se", "pro", "proMax"], id: .r("R2", "settings.slider.settingsMusicVolume", "size"), note: "The system slider is 31 pt tall or less"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["se", "pro", "proMax"], id: .r("R2", "settings.done", "size"), note: "Done is 20 pt tall"),
        KnownFailure(screen: "sheet", states: ["adaptiveInvitation"], postures: ["se", "pro", "proMax"], id: .r("R2", "adaptive.notNow", "size"), note: "The tap target is the 20 pt text: the 44 pt frame around it does not take taps"),
    ]
}
