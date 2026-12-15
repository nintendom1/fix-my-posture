import Foundation

/// Whether camera tracking of an item can be used at all. Only `reliable` evidence can ever contribute to a
/// recommendation; the other states are explicit so that none of them reads as "zero reps" or "couldn't do it".
public enum TrackingEvidenceStatus: String, Codable, CaseIterable, Sendable {
    /// The camera followed the item and nothing contradicts what it saw.
    case reliable
    /// The camera ran, but what it saw is doubtful (for example, the user corrected its count).
    case lowConfidence
    /// The camera lost the body, so what it saw says nothing about the user.
    case failed
    /// Nothing was tracked: a self-reported or timed item, or an item never attempted.
    case unavailable
}

/// Supplemental camera evidence about one item (#115). It sits beside the user's own feedback and never replaces
/// it: Too Hard / Okay / Easy and the confirmed amount stay authoritative. The policy ignores it unless
/// `PolicyParameters.usesTrackingEvidence` is true, and even then it only moves confidence or suggests a form check.
/// The flag controls reading only: the app records this on new facts, and exports carry it, while the flag is off.
///
/// Every measure is optional and nil when not measured. Measures are fractions in 0...1, higher is better.
public struct TrackingEvidence: Codable, Hashable, Sendable {
    public let status: TrackingEvidenceStatus
    /// The tracker's counted amount in the item's unit (reps, or seconds), the smallest set when there are several.
    /// Not necessarily what the user confirmed. Zero or more. The policy never reads it.
    public let trackedAmount: Int?
    /// Share of the exercise's target range of motion the reps reached.
    public let rangeOfMotion: Double?
    /// How alike the reps' durations were.
    public let tempoConsistency: Double?
    /// How well the camera view suited measuring this exercise.
    public let setupConfidence: Double?

    /// Normalizes the values: only `reliable` evidence keeps measures, `unavailable` keeps nothing, measures are
    /// clamped to 0...1, and a non-finite measure counts as not measured.
    public init(status: TrackingEvidenceStatus, trackedAmount: Int? = nil, rangeOfMotion: Double? = nil,
                tempoConsistency: Double? = nil, setupConfidence: Double? = nil) {
        let isReliable = status == .reliable
        self.status = status
        self.trackedAmount = status == .unavailable ? nil : trackedAmount.map { max(0, $0) }
        self.rangeOfMotion = isReliable ? Self.unitFraction(rangeOfMotion) : nil
        self.tempoConsistency = isReliable ? Self.unitFraction(tempoConsistency) : nil
        self.setupConfidence = isReliable ? Self.unitFraction(setupConfidence) : nil
    }

    public static let unavailable = TrackingEvidence(status: .unavailable)

    private enum CodingKeys: String, CodingKey {
        case status
        case trackedAmount
        case rangeOfMotion
        case tempoConsistency
        case setupConfidence
    }

    /// Decodes through the normalizing initializer.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(status: try c.decode(TrackingEvidenceStatus.self, forKey: .status),
                  trackedAmount: try c.decodeIfPresent(Int.self, forKey: .trackedAmount),
                  rangeOfMotion: try c.decodeIfPresent(Double.self, forKey: .rangeOfMotion),
                  tempoConsistency: try c.decodeIfPresent(Double.self, forKey: .tempoConsistency),
                  setupConfidence: try c.decodeIfPresent(Double.self, forKey: .setupConfidence))
    }

    private static func unitFraction(_ value: Double?) -> Double? {
        guard let value, value.isFinite else { return nil }
        return min(1, max(0, value))
    }
}
