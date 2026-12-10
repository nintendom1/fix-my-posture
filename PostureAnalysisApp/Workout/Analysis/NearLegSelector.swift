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
/// one unless the other is clearly more confident, so tracking doesn't flip between overlapping legs.
struct NearLegSelector {
    /// The other leg must be this much more confident before tracking switches to it.
    static let switchMargin = 0.2
    private(set) var side: BodySide?

    /// The leg to track, and whether tracking just switched to it.
    mutating func select(in frame: PoseFrame, minimumConfidence: Double) -> (side: BodySide, leg: LegPoints, switched: Bool)? {
        let candidates = BodySide.allCases.compactMap { side -> (BodySide, LegPoints, Double)? in
            guard let hip = frame.point(side.hip, minimumConfidence: minimumConfidence),
                  let knee = frame.point(side.knee, minimumConfidence: minimumConfidence),
                  let ankle = frame.point(side.ankle, minimumConfidence: minimumConfidence) else { return nil }
            let confidence = [side.hip, side.knee, side.ankle].compactMap { frame.pose[$0]?.confidence }.min() ?? 0
            return (side, LegPoints(hip: hip, knee: knee, ankle: ankle), confidence)
        }
        guard let best = candidates.max(by: { $0.2 < $1.2 }) else { return nil }
        var choice = best
        if let current = candidates.first(where: { $0.0 == side }), best.2 - current.2 < Self.switchMargin {
            choice = current
        }
        let switched = choice.0 != side
        side = choice.0
        return (choice.0, choice.1, switched)
    }

    /// Forgets the chosen leg, so the next selection takes the most confident one. Used after a tracking gap,
    /// when the person may have turned around.
    mutating func release() {
        side = nil
    }
}
