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
    static let all: [KnownFailure] = listed + systemTabBar

    /// The system decides where its tab bar's buttons go and how tall they are. Both bars put the middle
    /// one on the fold in book, and the last one beside the tent's clock. The flat bar of iOS 18 also spreads them onto
    /// the split's edges and the tent's camera; the floating glass bar avoids those, but is compact in a tent. Only a
    /// test's window shows any of this: on a real Duo the bar stands in the strip.
    private static let systemTabBar: [KnownFailure] = ["home", "posture", "progress", "routines", "settings"].flatMap { screen in
        func crossing(_ tab: String, _ counterpart: String, _ posture: String, maximumOS: Int? = nil) -> KnownFailure {
            KnownFailure(screen: screen, states: ["root"], postures: [posture], id: .r("R1", tab, counterpart),
                         maximumOS: maximumOS, note: "The system draws this tab bar button there")
        }
        let compact = AppTab.allCases.indices.map { index in
            KnownFailure(screen: screen, states: ["root"], postures: ["tentRight", "tentLeft"],
                         id: .r("R2", "tabBar.tab\(index)", "size"), minimumOS: 26,
                         note: "The system's compact tab bar buttons are 36 pt tall")
        }
        return [crossing("tabBar.tab2", "division", "book"),
                crossing("tabBar.tab0", "division", "splitBook", maximumOS: 25),
                crossing("tabBar.tab4", "division", "splitLeftBook", maximumOS: 25),
                crossing("tabBar.tab4", "clock", "tentRight"),
                crossing("tabBar.tab4", "cutout", "tentRight", maximumOS: 25)] + compact
    }

    private static let listed: [KnownFailure] = [
        KnownFailure(screen: "settings", states: ["root"], postures: ["closed", "tentRight", "tentLeft", "flat", "book", "splitFlat", "splitBook", "laptop", "tall", "splitLeft", "splitLeftBook"], id: .r("R2", "settings.slider.settingsEffectsVolume", "size"), note: "The system slider is 31 pt tall or less"),
        KnownFailure(screen: "settings", states: ["root"], postures: ["closed", "tentRight", "tentLeft", "flat", "book", "splitFlat", "splitBook", "laptop", "tall", "splitLeft", "splitLeftBook"], id: .r("R2", "settings.slider.settingsMusicVolume", "size"), note: "The system slider is 31 pt tall or less"),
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
