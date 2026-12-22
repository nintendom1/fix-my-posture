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
        KnownFailure(screen: "complete", states: ["withHistory", "withoutHistory"], postures: ["closed", "flat", "splitFlat", "splitBook", "tall", "splitLeft", "splitLeftBook"], id: .r("R2", "complete.close", "window"), note: "40 pt close button (WorkoutCompleteScreen header)"),
        KnownFailure(screen: "complete", states: ["withHistory"], postures: ["closed", "flat", "splitFlat", "splitBook", "tall", "splitLeft", "splitLeftBook"], id: .r("R2", "complete.history", "window"), note: "18 pt text button (WorkoutCompleteScreen historyButton)"),
        KnownFailure(screen: "complete", states: ["withHistory"], variant: "longName", postures: ["closed", "tentRight", "tentLeft", "book", "splitFlat", "splitBook"], sizes: [.large], id: .r("R6", "complete.exercise.0", "width"), note: "Single line truncates (needs more than its frame at its minimum scale)"),
        KnownFailure(screen: "home", states: ["root"], postures: ["tall"], sizes: [.large], id: .r("R1", "train.cycleDay", "cutout"), note: "Within 8 pt of the cutout"),
        KnownFailure(screen: "home", states: ["root"], postures: ["tall"], sizes: [.large], id: .r("R1", "train.hero.continue", "cutout"), note: "Within 8 pt of the cutout"),
        KnownFailure(screen: "home", states: ["root"], postures: ["flat", "book", "splitFlat", "splitBook"], sizes: [.accessibility5], id: .r("R1", "train.title", "cutout"), note: "Within 8 pt of the cutout"),
        KnownFailure(screen: "home", states: ["root"], postures: ["closed", "splitFlat", "splitBook", "laptop"], sizes: [.large], id: .r("R5", "train.hero.sprite", "cutEdge"), note: "Her cut edge shows at the hero picture's bottom edge"),
        KnownFailure(screen: "home", states: ["root"], postures: ["splitLeft", "splitLeftBook"], sizes: [.large], id: .r("R5", "train.hero.sprite", "cutEdge"), maximumOS: 26, note: "Her cut edge shows at the hero picture's bottom edge (11 pixels; iOS 27 draws none)"),
        KnownFailure(screen: "posture", states: ["root"], postures: ["flat", "book", "splitFlat", "splitBook"], id: .r("R1", "posture.title", "cutout"), note: "Within 8 pt of the cutout"),
        KnownFailure(screen: "posture", states: ["root"], postures: ["book"], id: .r("R1", "posture.title", "division"), note: "Crosses the active fold or split division"),
        KnownFailure(screen: "progress", states: ["root"], postures: ["flat", "book", "splitFlat", "splitBook"], id: .r("R1", "progress.title", "cutout"), note: "Within 8 pt of the cutout"),
        KnownFailure(screen: "progress", states: ["root"], postures: ["book"], id: .r("R1", "progress.title", "division"), note: "Crosses the active fold or split division"),
        KnownFailure(screen: "rating", states: ["rating"], postures: ["laptop"], sizes: [.accessibility5], id: .r("R1", "rating.row.0", "division"), note: "Crosses the active fold or split division"),
        KnownFailure(screen: "rating", states: ["rating"], postures: ["tentRight", "tentLeft"], sizes: [.accessibility5], id: .r("R6", "rating.row.0", "window"), note: "Text runs off the window or past its scroll content"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["flat", "book", "splitFlat", "splitBook"], id: .r("R1", "settings.title", "cutout"), note: "Within 8 pt of the cutout"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["book"], id: .r("R1", "settings.title", "division"), note: "Crosses the active fold or split division"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["closed", "tentRight", "tentLeft", "flat", "book", "splitFlat", "splitBook", "laptop", "tall", "splitLeft", "splitLeftBook"], id: .r("R2", "settings.done", "window"), note: "Done is 20 pt tall"),
        KnownFailure(screen: "sheet", states: ["adaptiveInvitation"], postures: ["book"], id: .r("R1", "adaptive.accept", "division"), note: "Crosses the active fold or split division"),
        KnownFailure(screen: "sheet", states: ["adaptiveInvitation"], postures: ["tentRight"], id: .r("R1", "adaptive.notNow", "clock"), note: "Within 8 pt of the clock"),
        KnownFailure(screen: "sheet", states: ["adaptiveInvitation"], postures: ["tentRight"], id: .r("R1", "adaptive.notNow", "cutout"), note: "Within 8 pt of the cutout"),
        KnownFailure(screen: "sheet", states: ["adaptiveInvitation"], postures: ["book"], id: .r("R1", "adaptive.notNow", "division"), note: "Crosses the active fold or split division"),
        KnownFailure(screen: "sheet", states: ["adaptiveInvitation"], postures: ["tentLeft"], id: .r("R1", "adaptive.title", "clock"), note: "Within 8 pt of the clock"),
        KnownFailure(screen: "sheet", states: ["adaptiveInvitation"], postures: ["book"], id: .r("R1", "adaptive.title", "division"), maximumOS: 26, note: "Crosses the active fold or split division (iOS 27's smaller sheet clears it)"),
        KnownFailure(screen: "sheet", states: ["adaptiveInvitation"], postures: ["closed", "flat", "book", "splitFlat", "splitBook", "laptop", "tall", "splitLeft", "splitLeftBook"], id: .r("R2", "adaptive.notNow", "window"), minimumOS: 27, note: "iOS 27 draws the sheet scaled ~0.96: Not now is 42 pt tall"),
        KnownFailure(screen: "sheet", states: ["adaptiveInvitation"], postures: ["tentLeft"], id: .r("R4", "adaptive.title", "strip"), note: "Under the dock strip"),
        KnownFailure(screen: "story", states: ["line", "narration"], postures: ["tentRight"], id: .r("R1", "story.skip", "clock"), note: "Follows the R3 offset: Skip lands on the clock block and cutout (tent)"),
        KnownFailure(screen: "story", states: ["line", "narration"], postures: ["tentRight"], id: .r("R1", "story.skip", "cutout"), note: "Follows the R3 offset: Skip lands on the clock block and cutout (tent)"),
        KnownFailure(screen: "story", states: ["line", "narration"], postures: ["closed", "tentRight", "tentLeft", "flat", "book", "splitFlat", "splitBook"], id: .r("R3", "story.auto", "planned"), note: "Drawn 52 pt below `controls`: the view adds `controlsOffset` to a one-row slot (plan: tent/strip column)"),
        KnownFailure(screen: "story", states: ["chooserRoot"], postures: ["tentRight", "tentLeft", "flat", "book"], sizes: [.large], id: .r("R3", "story.choices", "planned"), note: "Chooser card hugs its buttons instead of filling `menu`"),
        KnownFailure(screen: "story", states: ["chooserList", "chooserRoot", "failed", "line", "narration"], postures: ["closed", "tentRight", "tentLeft", "flat", "book", "splitFlat", "splitBook"], id: .r("R3", "story.close", "planned"), note: "Drawn 52 pt below `controls`: the view adds `controlsOffset` to a one-row slot (plan: tent/strip column)"),
        KnownFailure(screen: "story", states: ["chooserList", "chooserRoot", "failed", "line", "narration"], postures: ["closed", "tentRight", "tentLeft", "flat", "book", "splitFlat", "splitBook"], id: .r("R3", "story.history", "planned"), note: "Drawn 52 pt below `controls`: the view adds `controlsOffset` to a one-row slot (plan: tent/strip column)"),
        KnownFailure(screen: "story", states: ["line", "narration"], postures: ["closed", "tentRight", "tentLeft", "flat", "book", "splitFlat", "splitBook"], id: .r("R3", "story.skip", "planned"), note: "Drawn 52 pt below `controls`: the view adds `controlsOffset` to a one-row slot (plan: tent/strip column)"),
        KnownFailure(screen: "story", states: ["line", "narration"], postures: ["closed", "tentRight", "tentLeft", "flat", "book", "splitFlat", "splitBook"], id: .r("R3", "story.speed", "planned"), note: "Drawn 52 pt below `controls`: the view adds `controlsOffset` to a one-row slot (plan: tent/strip column)"),
        KnownFailure(screen: "story", states: ["line", "narration"], postures: ["closed", "splitFlat", "splitBook"], id: .r("R4", "story.floor", "strip"), note: "The floor runs under the dock strip (R4 vs R5 footprint: decide in P4)"),
        KnownFailure(screen: "story", states: ["chooserList", "chooserRoot"], postures: ["closed", "tentRight", "tentLeft", "splitFlat", "splitBook"], id: .r("R5", "story.choices", "bottom"), note: "Choices card stops above the bottom edge and inside side margins: backdrop shows below/beside it"),
        KnownFailure(screen: "story", states: ["chooserList", "chooserRoot"], postures: ["closed", "tentRight", "tentLeft", "splitFlat", "splitBook"], id: .r("R5", "story.choices", "footprint"), note: "Choices card stops above the bottom edge and inside side margins: backdrop shows below/beside it"),
        KnownFailure(screen: "story", states: ["chooserList", "chooserRoot"], postures: ["closed", "splitFlat", "splitBook"], sizes: [.large], id: .r("R5", "story.sprite", "cutEdge"), note: "At the chooser the floor steps aside and the card does not cover her cut edge"),
        KnownFailure(screen: "story", states: ["chooserRoot"], postures: ["laptop"], sizes: [.accessibility5], id: .r("R6", "story.workout.neverMind.label", "height"), note: "Wrapped text is taller than its frame: clipped"),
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
        ("book: hud.dock close leaves the window", "HUD dock starts below the clock even when the clock is at the strip's bottom (dockTop assumes a top clock)"),
        ("book: hud.dock microphone leaves the window", "HUD dock starts below the clock even when the clock is at the strip's bottom (dockTop assumes a top clock)"),
        ("book: hud.dock speaker leaves the window", "HUD dock starts below the clock even when the clock is at the strip's bottom (dockTop assumes a top clock)"),
        ("closed: hud.dock close leaves the window", "HUD dock starts below the clock even when the clock is at the strip's bottom (dockTop assumes a top clock)"),
        ("closed: hud.dock close meets an occlusion (R1)", "HUD dock column starts below the clock but not below a cutout reaching past it"),
        ("closed: hud.dock microphone leaves the window", "HUD dock starts below the clock even when the clock is at the strip's bottom (dockTop assumes a top clock)"),
        ("closed: hud.dock speaker leaves the window", "HUD dock starts below the clock even when the clock is at the strip's bottom (dockTop assumes a top clock)"),
        ("flat: hud.dock close leaves the window", "HUD dock starts below the clock even when the clock is at the strip's bottom (dockTop assumes a top clock)"),
        ("flat: hud.dock microphone leaves the window", "HUD dock starts below the clock even when the clock is at the strip's bottom (dockTop assumes a top clock)"),
        ("flat: hud.dock speaker leaves the window", "HUD dock starts below the clock even when the clock is at the strip's bottom (dockTop assumes a top clock)"),
        ("laptop: complete done meets an occlusion (R1)", "Flat-half actions ignore an occlusion moved onto the flat half"),
        ("laptop: complete history meets an occlusion (R1)", "Flat-half actions ignore an occlusion moved onto the flat half"),
        ("splitBook: hud.dock close leaves the window", "HUD dock starts below the clock even when the clock is at the strip's bottom (dockTop assumes a top clock)"),
        ("splitBook: hud.dock microphone leaves the window", "HUD dock starts below the clock even when the clock is at the strip's bottom (dockTop assumes a top clock)"),
        ("splitBook: hud.dock speaker leaves the window", "HUD dock starts below the clock even when the clock is at the strip's bottom (dockTop assumes a top clock)"),
        ("splitFlat: hud.dock close leaves the window", "HUD dock starts below the clock even when the clock is at the strip's bottom (dockTop assumes a top clock)"),
        ("splitFlat: hud.dock microphone leaves the window", "HUD dock starts below the clock even when the clock is at the strip's bottom (dockTop assumes a top clock)"),
        ("splitFlat: hud.dock speaker leaves the window", "HUD dock starts below the clock even when the clock is at the strip's bottom (dockTop assumes a top clock)"),
        ("tentLeft: story auto meets an occlusion (R1)", "Story strip column ignores a cutout at the other end of the strip (stripColumn fallback)"),
        ("tentLeft: story close meets an occlusion (R1)", "Story strip column ignores a cutout at the other end of the strip (stripColumn fallback)"),
        ("tentLeft: story skip meets an occlusion (R1)", "Story strip column ignores a cutout at the other end of the strip (stripColumn fallback)"),
        ("tentRight: hud.dock close leaves the window", "HUD dock starts below the clock even when the clock is at the strip's bottom (dockTop assumes a top clock)"),
        ("tentRight: hud.dock microphone leaves the window", "HUD dock starts below the clock even when the clock is at the strip's bottom (dockTop assumes a top clock)"),
        ("tentRight: hud.dock speaker leaves the window", "HUD dock starts below the clock even when the clock is at the strip's bottom (dockTop assumes a top clock)"),
        ("tentRight: story auto meets an occlusion (R1)", "Story strip column ignores a cutout at the other end of the strip (stripColumn fallback)"),
        ("tentRight: story close meets an occlusion (R1)", "Story strip column ignores a cutout at the other end of the strip (stripColumn fallback)"),
        ("tentRight: story history meets an occlusion (R1)", "Story strip column ignores a cutout at the other end of the strip (stripColumn fallback)"),
        ("tentRight: story skip meets an occlusion (R1)", "Story strip column ignores a cutout at the other end of the strip (stripColumn fallback)"),
    ]
}
