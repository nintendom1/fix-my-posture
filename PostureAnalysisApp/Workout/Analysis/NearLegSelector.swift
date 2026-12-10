import CoreGraphics
import Foundation

/// One leg's hip, knee, and ankle in image pixels.
struct LegPoints: Equatable {
    let hip: CGPoint
    let knee: CGPoint
    let ankle: CGPoint

    var thighLength: CGFloat { ArmGeometry.distance(hip, knee) }
}

/// From the side, picks the leg nearer the phone: the most confident complete leg, staying with the current
/// one unless the other is clearly more confident for a few frames in a row, so tracking doesn't flip between
/// overlapping legs.
struct NearLegSelector {
    /// The other leg must be this much more confident before tracking switches to it.
    static let switchMargin = 0.2
    /// Consecutive frames the other leg must be clearer, or the only complete one, before tracking switches to it.
    static let switchFrames = 3
    private(set) var side: BodySide?
    private var challengerFrames = 0

    /// The leg to read this frame, and whether tracking just switched to it. While the current leg is incomplete
    /// and the switch isn't settled, this lends the other leg without switching `side`.
    mutating func select(in frame: PoseFrame, minimumConfidence: Double) -> (side: BodySide, leg: LegPoints, switched: Bool)? {
        let candidates = BodySide.allCases.compactMap { side -> (BodySide, LegPoints, Double)? in
            guard let hip = frame.point(side.hip, minimumConfidence: minimumConfidence),
                  let knee = frame.point(side.knee, minimumConfidence: minimumConfidence),
                  let ankle = frame.point(side.ankle, minimumConfidence: minimumConfidence) else { return nil }
            let confidence = [side.hip, side.knee, side.ankle].compactMap { frame.pose[$0]?.confidence }.min() ?? 0
            return (side, LegPoints(hip: hip, knee: knee, ankle: ankle), confidence)
        }
        guard let best = candidates.max(by: { $0.2 < $1.2 }) else {
            challengerFrames = 0
            return nil
        }
        if side != nil {
            let current = candidates.first(where: { $0.0 == side })
            if let current, best.2 - current.2 < Self.switchMargin {
                challengerFrames = 0
                return (current.0, current.1, false)
            }
            challengerFrames += 1
            if challengerFrames < Self.switchFrames {
                let lent = current ?? best
                return (lent.0, lent.1, false)
            }
        }
        challengerFrames = 0
        side = best.0
        return (best.0, best.1, true)
    }

    /// Forgets the chosen leg, so the next selection takes the most confident one. Used after a tracking gap,
    /// when the person may have turned around.
    mutating func release() {
        side = nil
        challengerFrames = 0
    }
}
