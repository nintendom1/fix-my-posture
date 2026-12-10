import Foundation

/// What supplemental tracking evidence says about a rated item. It has no case that changes a dose or a rung.
enum TrackingAssessment: Equatable {
    /// Missing, failed, doubtful, unmeasured, or middling evidence.
    case noContribution
    /// Every form measure is good and the setup is known to be good: confidence may go up one step.
    case corroborates
    /// A form measure is poor: confidence goes down one step and a form check is suggested.
    case suggestsFormCheck

    /// A form measure below this suggests a form check.
    static let formCheckBelow = 0.5
    /// Every form measure at or above this corroborates the rating.
    static let corroboratesFrom = 0.8
    /// A setup confidence below this means the other measures can't be trusted. An unmeasured setup can't
    /// corroborate, though a poor measure still suggests a form check.
    static let minimumSetupConfidence = 0.5

    init(_ evidence: TrackingEvidence) {
        let measures = [evidence.rangeOfMotion, evidence.tempoConsistency].compactMap { $0 }
        guard evidence.status == .reliable,
              evidence.setupConfidence.map({ $0 >= Self.minimumSetupConfidence }) ?? true,
              !measures.isEmpty else {
            self = .noContribution
            return
        }
        if measures.contains(where: { $0 < Self.formCheckBelow }) {
            self = .suggestsFormCheck
        } else if evidence.setupConfidence != nil, measures.allSatisfy({ $0 >= Self.corroboratesFrom }) {
            self = .corroborates
        } else {
            self = .noContribution
        }
    }
}
