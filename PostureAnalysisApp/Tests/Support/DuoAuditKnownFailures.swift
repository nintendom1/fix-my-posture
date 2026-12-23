import SwiftUI
@testable import PostureAnalysisApp

/// A defect the audit finds today, kept so the suite stays green while it is listed. Per cell the violations found
/// must equal the entries that match it: a new one fails, and one that no longer happens fails as fixed until its
/// entry is removed. Every entry must match at least one cell.
struct KnownFailure: Hashable {
    let screen: String
    /// Each state listed must show the violation in at least one of its cells.
    let states: [String]
    /// Nil: every variant.
    var variant: String?
    let postures: [String]
    /// Nil: every text size.
    var sizes: Set<DynamicTypeSize>?
    let id: ViolationID
    /// Set when it only reproduces on newer rendering, so CI (iOS 18) neither expects nor misses it.
    var minimumOS: Int?
    /// Set when newer rendering no longer shows it.
    var maximumOS: Int?
    let note: String

    /// Whether this entry is expected on the OS the tests run on.
    var appliesHere: Bool {
        let major = ProcessInfo.processInfo.operatingSystemVersion.majorVersion
        return major >= (minimumOS ?? 0) && major <= (maximumOS ?? .max)
    }

    func matches(screen: String, state: String, variant cellVariant: String, posture: String,
                 size: DynamicTypeSize) -> Bool {
        guard self.screen == screen, states.contains(state), postures.contains(posture) else { return false }
        if let variant, variant != cellVariant { return false }
        if let sizes, !sizes.contains(size) { return false }
        if !appliesHere { return false }
        return true
    }
}

extension ViolationID {
    static func r(_ rule: String, _ anchor: String, _ counterpart: String) -> ViolationID {
        ViolationID(rule, anchor, counterpart)
    }
}

/// What the audit finds on the Duo postures today. Recorded, not fixed (P4 fixes them and removes each entry).
enum DuoAuditKnownFailures {
    static let all: [KnownFailure] = [
        KnownFailure(screen: "complete", states: ["withHistory", "withoutHistory"], postures: ["tall"], id: .r("R1", "complete.close", "clock"), note: "Within 8 pt of the clock"),
        KnownFailure(screen: "complete", states: ["withHistory", "withoutHistory"], postures: ["closed", "flat", "splitFlat", "splitBook", "tall", "splitLeft", "splitLeftBook"], id: .r("R2", "complete.close", "size"), note: "40 pt close button (WorkoutCompleteScreen header)"),
        KnownFailure(screen: "complete", states: ["withHistory"], postures: ["closed", "flat", "splitFlat", "splitBook", "tall", "splitLeft", "splitLeftBook"], id: .r("R2", "complete.history", "size"), note: "18 pt text button (WorkoutCompleteScreen historyButton)"),
        KnownFailure(screen: "complete", states: ["withHistory"], variant: "longName", postures: ["closed", "tentRight", "tentLeft", "book", "splitFlat", "splitBook"], sizes: [.large], id: .r("R6", "complete.exercise.0", "width"), note: "Single line truncates (needs more than its frame at its minimum scale)"),
        KnownFailure(screen: "home", states: ["root"], postures: ["laptop", "tall"], id: .r("R1", "train.settings", "clock"), note: "Settings button is within 8 pt of the clock"),
        KnownFailure(screen: "home", states: ["root"], postures: ["tall"], sizes: [.large], id: .r("R1", "train.cycleDay", "cutout"), note: "Within 8 pt of the cutout"),
        KnownFailure(screen: "home", states: ["root"], postures: ["tall"], sizes: [.large], id: .r("R1", "train.hero.continue", "cutout"), note: "Within 8 pt of the cutout"),
        KnownFailure(screen: "home", states: ["root"], postures: ["flat", "book", "splitFlat", "splitBook"], sizes: [.accessibility5], id: .r("R1", "train.title", "cutout"), note: "Within 8 pt of the cutout"),
        KnownFailure(screen: "home", states: ["root"], postures: ["closed", "splitFlat", "splitBook", "laptop"], sizes: [.large], id: .r("R5", "train.hero.sprite", "cutEdge"), note: "Her cut edge shows at the hero picture's bottom edge"),
        KnownFailure(screen: "home", states: ["root"], postures: ["splitLeft", "splitLeftBook"], sizes: [.large], id: .r("R5", "train.hero.sprite", "cutEdge"), maximumOS: 26, note: "Her cut edge shows at the hero picture's bottom edge (11 pixels; iOS 27 draws none)"),
        KnownFailure(screen: "posture", states: ["root"], postures: ["book"], id: .r("R1", "posture.assessment.latest", "division"), note: "The latest assessment row crosses the active fold or split division"),
        KnownFailure(screen: "posture", states: ["root"], postures: ["book", "laptop"], id: .r("R1", "posture.choosePhoto", "division"), note: "Choose Photo crosses the active fold or split division"),
        KnownFailure(screen: "posture", states: ["root"], postures: ["laptop", "tall"], id: .r("R1", "posture.liveCTA", "cutout"), note: "Start Live Check is within 8 pt of the camera cutout"),
        KnownFailure(screen: "posture", states: ["root"], postures: ["book"], id: .r("R1", "posture.liveCTA", "division"), note: "Start Live Check crosses the active fold or split division"),
        KnownFailure(screen: "posture", states: ["root"], postures: ["laptop"], id: .r("R1", "posture.takePhoto", "division"), note: "Take Photo crosses the active fold or split division"),
        KnownFailure(screen: "posture", states: ["root"], postures: ["closed", "tentRight", "tentLeft", "flat", "book", "splitFlat", "splitBook", "laptop", "tall", "splitLeft", "splitLeftBook"], id: .r("R2", "posture.seeAll", "size"), note: "\"See all\" is a 20 pt tall text button"),
        KnownFailure(screen: "posture", states: ["root"], postures: ["flat", "book", "splitFlat", "splitBook"], id: .r("R1", "posture.title", "cutout"), note: "Within 8 pt of the cutout"),
        KnownFailure(screen: "posture", states: ["root"], postures: ["book"], id: .r("R1", "posture.title", "division"), note: "Crosses the active fold or split division"),
        KnownFailure(screen: "progress", states: ["root"], postures: ["closed", "tentRight", "tentLeft", "flat", "book", "splitFlat", "splitBook", "laptop", "tall", "splitLeft", "splitLeftBook"], id: .r("R2", "progress.seeAll", "size"), note: "\"See all\" is a 20 pt tall text button"),
        KnownFailure(screen: "progress", states: ["root"], postures: ["flat", "book", "splitFlat", "splitBook"], id: .r("R1", "progress.title", "cutout"), note: "Within 8 pt of the cutout"),
        KnownFailure(screen: "progress", states: ["root"], postures: ["book"], id: .r("R1", "progress.title", "division"), note: "Crosses the active fold or split division"),
        KnownFailure(screen: "rating", states: ["rating"], postures: ["laptop"], sizes: [.accessibility5], id: .r("R1", "rating.row.0.kind", "division"), note: "rating.row.0.kind crosses the active fold or split division"),
        KnownFailure(screen: "rating", states: ["rating"], postures: ["tentRight", "tentLeft"], sizes: [.accessibility5], id: .r("R6", "rating.row.0.name", "window"), note: "The highlight's text runs off the window (its row is already listed)"),
        KnownFailure(screen: "rating", states: ["rating"], postures: ["tentRight", "tentLeft"], sizes: [.accessibility5], id: .r("R6", "rating.row.0.summary", "window"), note: "The highlight's text runs off the window (its row is already listed)"),
        KnownFailure(screen: "rating", states: ["rating"], postures: ["laptop"], sizes: [.accessibility5], id: .r("R1", "rating.row.0", "division"), note: "Crosses the active fold or split division"),
        KnownFailure(screen: "rating", states: ["rating"], postures: ["tentRight", "tentLeft"], sizes: [.accessibility5], id: .r("R6", "rating.row.0", "window"), note: "Text runs off the window or past its scroll content"),
        KnownFailure(screen: "routines", states: ["root"], postures: ["book"], id: .r("R1", "routines.card.legsPush", "division"), note: "A routine card crosses the active fold or split division"),
        KnownFailure(screen: "routines", states: ["root"], postures: ["book", "laptop"], id: .r("R1", "routines.card.quickStrength", "division"), note: "A routine card crosses the active fold or split division"),
        KnownFailure(screen: "routines", states: ["root"], postures: ["laptop"], id: .r("R1", "routines.card.quickStrength.menu", "division"), note: "A routine card's actions menu crosses the active fold or split division"),
        KnownFailure(screen: "routines", states: ["root"], postures: ["laptop", "tall"], id: .r("R1", "routines.card.upperBody", "cutout"), note: "A routine card is within 8 pt of the camera cutout"),
        KnownFailure(screen: "routines", states: ["root"], postures: ["book"], id: .r("R1", "routines.card.upperBody", "division"), note: "A routine card crosses the active fold or split division"),
        KnownFailure(screen: "routines", states: ["root"], postures: ["closed", "tentRight", "tentLeft", "flat", "book", "splitFlat", "splitBook", "laptop", "tall", "splitLeft", "splitLeftBook"], id: .r("R2", "routines.card.legsPush.menu", "size"), note: "The actions menu is 36 by 32 pt"),
        KnownFailure(screen: "routines", states: ["root"], postures: ["closed", "tentRight", "tentLeft", "flat", "book", "splitFlat", "splitBook", "laptop", "tall", "splitLeft", "splitLeftBook"], id: .r("R2", "routines.card.legsPush.start", "size"), note: "Start is 40 pt tall"),
        KnownFailure(screen: "routines", states: ["root"], postures: ["closed", "tentRight", "tentLeft", "flat", "book", "splitFlat", "splitBook", "laptop", "tall", "splitLeft", "splitLeftBook"], id: .r("R2", "routines.card.quickStrength.menu", "size"), note: "The actions menu is 36 by 32 pt"),
        KnownFailure(screen: "routines", states: ["root"], postures: ["closed", "tentRight", "tentLeft", "flat", "book", "splitFlat", "splitBook", "laptop", "tall", "splitLeft", "splitLeftBook"], id: .r("R2", "routines.card.quickStrength.start", "size"), note: "Start is 40 pt tall"),
        KnownFailure(screen: "routines", states: ["root"], postures: ["closed", "tentRight", "tentLeft", "flat", "book", "splitFlat", "splitBook", "laptop", "tall", "splitLeft", "splitLeftBook"], id: .r("R2", "routines.card.upperBody.menu", "size"), note: "The actions menu is 36 by 32 pt"),
        KnownFailure(screen: "routines", states: ["root"], postures: ["closed", "tentRight", "tentLeft", "flat", "book", "splitFlat", "splitBook", "laptop", "tall", "splitLeft", "splitLeftBook"], id: .r("R2", "routines.card.upperBody.start", "size"), note: "Start is 40 pt tall"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["book"], id: .r("R1", "settings.row.Effects", "division"), note: "The \"Effects\" row crosses the active fold or split division"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["book"], id: .r("R1", "settings.row.Music", "division"), note: "The \"Music\" row crosses the active fold or split division"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["book"], id: .r("R1", "settings.row.Rest between sets", "division"), note: "The \"Rest between sets\" row crosses the active fold or split division"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["laptop", "tall"], id: .r("R1", "settings.row.Spoken coaching", "cutout"), note: "The \"Spoken coaching\" row is within 8 pt of the camera cutout"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["book"], id: .r("R1", "settings.row.Spoken coaching", "division"), note: "The \"Spoken coaching\" row crosses the active fold or split division"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["laptop", "tall"], id: .r("R1", "settings.row.Voice commands", "cutout"), note: "The \"Voice commands\" row is within 8 pt of the camera cutout"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["book"], id: .r("R1", "settings.row.Voice commands", "division"), note: "The \"Voice commands\" row crosses the active fold or split division"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["book"], id: .r("R1", "settings.row.What you can say", "division"), note: "The \"What you can say\" row crosses the active fold or split division"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["book"], id: .r("R1", "settings.slider.settingsEffectsVolume", "division"), note: "The volume slider crosses the active fold or split division"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["book"], id: .r("R1", "settings.slider.settingsMusicVolume", "division"), note: "The volume slider crosses the active fold or split division"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["closed", "tentRight", "tentLeft", "flat", "book", "splitFlat", "splitBook", "laptop", "tall", "splitLeft", "splitLeftBook"], id: .r("R2", "settings.row.About & medical notice", "size"), note: "Only the switch or the row text takes taps, under 44 pt tall: the 52 pt frame around it does not"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["closed", "tentRight", "tentLeft", "flat", "book", "splitFlat", "splitBook", "laptop", "tall", "splitLeft", "splitLeftBook"], id: .r("R2", "settings.row.Acknowledgements", "size"), note: "Only the switch or the row text takes taps, under 44 pt tall: the 52 pt frame around it does not"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["closed", "tentRight", "tentLeft", "flat", "book", "splitFlat", "splitBook", "laptop", "tall", "splitLeft", "splitLeftBook"], id: .r("R2", "settings.row.Camera & framing", "size"), note: "Only the switch or the row text takes taps, under 44 pt tall: the 52 pt frame around it does not"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["closed", "tentRight", "tentLeft", "flat", "book", "splitFlat", "splitBook", "laptop", "tall", "splitLeft", "splitLeftBook"], id: .r("R2", "settings.row.Developer diagnostics", "size"), note: "Only the switch or the row text takes taps, under 44 pt tall: the 52 pt frame around it does not"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["closed", "tentRight", "tentLeft", "flat", "book", "splitFlat", "splitBook", "laptop", "tall", "splitLeft", "splitLeftBook"], id: .r("R2", "settings.row.Effects", "size"), note: "Only the switch or the row text takes taps, under 44 pt tall: the 52 pt frame around it does not"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["closed", "tentRight", "tentLeft", "flat", "book", "splitFlat", "splitBook", "laptop", "tall", "splitLeft", "splitLeftBook"], id: .r("R2", "settings.row.Music", "size"), note: "Only the switch or the row text takes taps, under 44 pt tall: the 52 pt frame around it does not"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["closed", "tentRight", "tentLeft", "flat", "book", "splitFlat", "splitBook", "laptop", "tall", "splitLeft", "splitLeftBook"], id: .r("R2", "settings.row.Posture display", "size"), note: "Only the switch or the row text takes taps, under 44 pt tall: the 52 pt frame around it does not"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["closed", "tentRight", "tentLeft", "flat", "book", "splitFlat", "splitBook", "laptop", "tall", "splitLeft", "splitLeftBook"], id: .r("R2", "settings.row.Privacy", "size"), note: "Only the switch or the row text takes taps, under 44 pt tall: the 52 pt frame around it does not"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["closed", "tentRight", "tentLeft", "flat", "book", "splitFlat", "splitBook", "laptop", "tall", "splitLeft", "splitLeftBook"], id: .r("R2", "settings.row.Rest between sets", "size"), note: "Only the switch or the row text takes taps, under 44 pt tall: the 52 pt frame around it does not"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["closed", "tentRight", "tentLeft", "flat", "book", "splitFlat", "splitBook", "laptop", "tall", "splitLeft", "splitLeftBook"], id: .r("R2", "settings.row.Spoken coaching", "size"), note: "Only the switch or the row text takes taps, under 44 pt tall: the 52 pt frame around it does not"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["closed", "tentRight", "tentLeft", "flat", "book", "splitFlat", "splitBook", "laptop", "tall", "splitLeft", "splitLeftBook"], id: .r("R2", "settings.row.Start by holding position", "size"), note: "Only the switch or the row text takes taps, under 44 pt tall: the 52 pt frame around it does not"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["closed", "tentRight", "tentLeft", "flat", "book", "splitFlat", "splitBook", "laptop", "tall", "splitLeft", "splitLeftBook"], id: .r("R2", "settings.row.Tilt warnings", "size"), note: "Only the switch or the row text takes taps, under 44 pt tall: the 52 pt frame around it does not"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["closed", "tentRight", "tentLeft", "flat", "book", "splitFlat", "splitBook", "laptop", "tall", "splitLeft", "splitLeftBook"], id: .r("R2", "settings.row.Voice commands", "size"), note: "Only the switch or the row text takes taps, under 44 pt tall: the 52 pt frame around it does not"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["closed", "tentRight", "tentLeft", "flat", "book", "splitFlat", "splitBook", "laptop", "tall", "splitLeft", "splitLeftBook"], id: .r("R2", "settings.row.Weight units", "size"), note: "Only the switch or the row text takes taps, under 44 pt tall: the 52 pt frame around it does not"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["closed", "tentRight", "tentLeft", "flat", "book", "splitFlat", "splitBook", "laptop", "tall", "splitLeft", "splitLeftBook"], id: .r("R2", "settings.row.What you can say", "size"), note: "Only the switch or the row text takes taps, under 44 pt tall: the 52 pt frame around it does not"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["closed", "tentRight", "tentLeft", "flat", "book", "splitFlat", "splitBook", "laptop", "tall", "splitLeft", "splitLeftBook"], id: .r("R2", "settings.row.Workout reminders", "size"), note: "Only the switch or the row text takes taps, under 44 pt tall: the 52 pt frame around it does not"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["closed", "tentRight", "tentLeft", "flat", "book", "splitFlat", "splitBook", "laptop", "tall", "splitLeft", "splitLeftBook"], id: .r("R2", "settings.slider.settingsEffectsVolume", "size"), note: "The system slider is 31 pt tall or less"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["closed", "tentRight", "tentLeft", "flat", "book", "splitFlat", "splitBook", "laptop", "tall", "splitLeft", "splitLeftBook"], id: .r("R2", "settings.slider.settingsMusicVolume", "size"), note: "The system slider is 31 pt tall or less"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["flat", "book", "splitFlat", "splitBook"], id: .r("R1", "settings.title", "cutout"), note: "Within 8 pt of the cutout"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["book"], id: .r("R1", "settings.title", "division"), note: "Crosses the active fold or split division"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["closed", "tentRight", "tentLeft", "flat", "book", "splitFlat", "splitBook", "laptop", "tall", "splitLeft", "splitLeftBook"], id: .r("R2", "settings.done", "size"), note: "Done is 20 pt tall"),
        KnownFailure(screen: "sheet", states: ["adaptiveInvitation"], postures: ["closed", "tentRight", "tentLeft", "flat", "book", "splitFlat", "splitBook", "laptop", "tall", "splitLeft", "splitLeftBook"], id: .r("R2", "adaptive.notNow", "size"), note: "The tap target is the 20 pt text: the 44 pt frame around it does not take taps"),
        KnownFailure(screen: "sheet", states: ["adaptiveInvitation"], postures: ["book"], id: .r("R1", "adaptive.accept", "division"), note: "Crosses the active fold or split division"),
        KnownFailure(screen: "sheet", states: ["adaptiveInvitation"], postures: ["tentRight"], id: .r("R1", "adaptive.notNow", "clock"), note: "Within 8 pt of the clock"),
        KnownFailure(screen: "sheet", states: ["adaptiveInvitation"], postures: ["tentRight"], id: .r("R1", "adaptive.notNow", "cutout"), note: "Within 8 pt of the cutout"),
        KnownFailure(screen: "sheet", states: ["adaptiveInvitation"], postures: ["book"], id: .r("R1", "adaptive.notNow", "division"), note: "Crosses the active fold or split division"),
        KnownFailure(screen: "sheet", states: ["adaptiveInvitation"], postures: ["tentLeft"], id: .r("R1", "adaptive.title", "clock"), note: "Within 8 pt of the clock"),
        KnownFailure(screen: "sheet", states: ["adaptiveInvitation"], postures: ["book"], id: .r("R1", "adaptive.title", "division"), maximumOS: 26, note: "Crosses the active fold or split division (iOS 27's smaller sheet clears it)"),
        KnownFailure(screen: "sheet", states: ["adaptiveInvitation"], postures: ["tentLeft"], id: .r("R4", "adaptive.title", "strip"), note: "Under the dock strip"),
        KnownFailure(screen: "story", states: ["chooserRoot"], postures: ["tentRight", "tentLeft", "flat", "book"], sizes: [.large], id: .r("R3", "story.choices", "planned"), note: "Chooser card hugs its buttons instead of filling `menu`"),
        KnownFailure(screen: "story", states: ["line", "narration"], postures: ["closed", "splitFlat", "splitBook"], id: .r("R4", "story.floor", "strip"), note: "The floor runs under the dock strip (R4 vs R5 footprint: decide in P4)"),
        KnownFailure(screen: "story", states: ["chooserList", "chooserRoot"], postures: ["closed", "tentRight", "tentLeft", "splitFlat", "splitBook"], id: .r("R5", "story.choices", "bottom"), note: "Choices card stops above the bottom edge and inside side margins: backdrop shows below/beside it"),
        KnownFailure(screen: "story", states: ["chooserList", "chooserRoot"], postures: ["closed", "tentRight", "tentLeft", "splitFlat", "splitBook"], id: .r("R5", "story.choices", "footprint"), note: "Choices card stops above the bottom edge and inside side margins: backdrop shows below/beside it"),
        KnownFailure(screen: "story", states: ["chooserList", "chooserRoot"], postures: ["closed", "splitFlat", "splitBook"], sizes: [.large], id: .r("R5", "story.sprite", "cutEdge"), note: "At the chooser the floor steps aside and the card does not cover her cut edge"),
        KnownFailure(screen: "story", states: ["chooserRoot"], postures: ["laptop"], sizes: [.accessibility5], id: .r("R6", "story.workout.neverMind.label", "height"), note: "Wrapped text is taller than its frame: clipped"),
        KnownFailure(screen: "workout", states: ["tilt"], postures: ["book"], id: .r("R4", "component.hudPill.message", "strip"), note: "The cue's text is under the dock strip (the pill is already listed)"),
        KnownFailure(screen: "workout", states: ["bonus"], postures: ["closed"], id: .r("R1", "camera.bonusCard", "clock"), note: "Within 8 pt of the clock"),
        KnownFailure(screen: "workout", states: ["bonus"], postures: ["splitBook"], id: .r("R1", "camera.bonusCard", "division"), note: "Crosses the active fold or split division"),
        KnownFailure(screen: "workout", states: ["effort"], postures: ["closed", "splitFlat", "splitBook"], id: .r("R1", "camera.effortCard", "clock"), note: "Within 8 pt of the clock"),
        KnownFailure(screen: "workout", states: ["effort"], postures: ["splitBook"], id: .r("R1", "camera.effortCard", "division"), note: "Crosses the active fold or split division"),
        KnownFailure(screen: "workout", states: ["tooHard"], postures: ["splitBook"], id: .r("R1", "camera.tooHardCard", "division"), note: "Crosses the active fold or split division"),
        KnownFailure(screen: "workout", states: ["active", "bonus", "effort", "paused", "ready", "rest", "tilt", "tooHard"], postures: ["closed", "splitFlat", "splitBook"], id: .r("R3", "camera.toolbar", "planned"), note: "Drawn off its planned rectangle"),
        KnownFailure(screen: "workout", states: ["active", "bonus", "effort", "paused", "ready", "rest", "tilt", "tooHard"], postures: ["tentRight", "tentLeft", "book"], id: .r("R4", "camera.close", "strip"), note: "Book/tent HUD keeps Close in its panel, not the strip (P4: tent as dock)"),
        KnownFailure(screen: "workout", states: ["ready", "tilt"], postures: ["book"], id: .r("R4", "camera.statePill", "strip"), note: "Under the dock strip"),
        KnownFailure(screen: "workout", states: ["active"], variant: "longName", postures: ["closed", "tentRight", "tentLeft", "flat", "book", "splitFlat", "splitBook", "laptop", "tall", "splitLeft", "splitLeftBook"], id: .r("R6", "camera.title", "width"), note: "Single line truncates (needs more than its frame at its minimum scale)"),
        KnownFailure(screen: "workout", states: ["active", "bonus", "effort", "paused", "ready", "rest", "tilt", "tooHard"], postures: ["tentLeft", "book"], id: .r("R9", "camera.close", "strip"), note: "Close stands on the far side from the strip"),
    ]

    /// What the fuzz finds today, as "<posture>: <layout> <element> <check>": windows and occlusions no phone has
    /// reported yet. Exact set equality, as for the matrix.
    static let fuzz: [(finding: String, note: String)] = [
        ("laptop: complete done meets an occlusion (R1)", "Flat-half actions ignore an occlusion moved onto the flat half"),
        ("laptop: complete history meets an occlusion (R1)", "Flat-half actions ignore an occlusion moved onto the flat half"),
        ("tentLeft: story auto meets an occlusion (R1)", "Random strips too short for five 44 pt buttons 8 pt apart between the clock and the cutout (no measured posture): the column takes the largest free stretch"),
        ("tentLeft: story close meets an occlusion (R1)", "Random strips too short for five 44 pt buttons 8 pt apart between the clock and the cutout (no measured posture): the column takes the largest free stretch"),
        ("tentLeft: story skip meets an occlusion (R1)", "Random strips too short for five 44 pt buttons 8 pt apart between the clock and the cutout (no measured posture): the column takes the largest free stretch"),
        ("tentRight: story auto meets an occlusion (R1)", "Random strips too short for five 44 pt buttons 8 pt apart between the clock and the cutout (no measured posture): the column takes the largest free stretch"),
        ("tentRight: story close meets an occlusion (R1)", "Random strips too short for five 44 pt buttons 8 pt apart between the clock and the cutout (no measured posture): the column takes the largest free stretch"),
        ("tentRight: story history meets an occlusion (R1)", "Random strips too short for five 44 pt buttons 8 pt apart between the clock and the cutout (no measured posture): the column takes the largest free stretch"),
        ("tentRight: story skip meets an occlusion (R1)", "Random strips too short for five 44 pt buttons 8 pt apart between the clock and the cutout (no measured posture): the column takes the largest free stretch"),
    ]
}
