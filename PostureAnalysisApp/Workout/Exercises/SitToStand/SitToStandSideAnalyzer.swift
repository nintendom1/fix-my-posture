import CoreGraphics
import Foundation

/// Counts side-on sit-to-stands from the side nearer the phone. Side-on, the shoulder-to-ankle and hip-to-ankle
/// heights read the same way as from the front, so the near side stands in for both sides of a
/// `SitToStandAnalyzer`: the same seat and stand lines, rulers, and rep rule, with both sides credited. Like the
/// front, the standing ruler never expires, so a slow rep still counts.
///
/// `NearLegSelector` picks the side and debounces a change, lending the other side while the near one is hidden.
/// The rep in progress continues on whichever side is read. Only a tracking gap releases the side and starts over.
final class SitToStandSideAnalyzer: ExerciseAnalyzing {
    let epoch: Int
    private let configuration: SitToStandConfiguration
    private var nearLeg = NearLegSelector()
    private let core: SitToStandAnalyzer
    private var lastSample: TimeInterval?
    /// The last frame processed without counting. A side unseen since then would have lost its attempt.
    private var countingStoppedAt: TimeInterval?
    /// Moves the read side's joints onto the side first read, so changing sides doesn't read as the feet moving.
    /// The signal is a height above the ankle, which a shift doesn't change.
    private var offset = CGVector.zero
    /// The side last read, and the ankle it gave the core (shifted).
    private var lastRead: (side: BodySide, ankle: CGPoint)?
    private var lastThresholds: [BodySide: ArmThresholds] = [:]
    private var lastFormReadings: [FormReading] = []

    init(epoch: Int, configuration: SitToStandConfiguration = .standard) {
        self.epoch = epoch
        self.configuration = configuration
        core = SitToStandAnalyzer(epoch: epoch, configuration: configuration)
    }

    func process(_ frame: PoseFrame, counting: Bool) -> ExerciseAnalysis {
        let time = frame.timestamp
        if !counting { countingStoppedAt = time }
        // After a gap the person may have turned around, so the side is chosen afresh.
        if let lastSample, time - lastSample > configuration.maximumSampleGap {
            nearLeg.release()
            offset = .zero
            lastRead = nil
        }
        guard let selected = nearLeg.select(in: withShoulders(frame),
                                            minimumConfidence: configuration.minimumJointConfidence) else {
            var analysis = ExerciseAnalysis()
            analysis.thresholds = lastThresholds
            analysis.formReadings = lastFormReadings
            return analysis
        }
        lastSample = time
        let side = selected.side
        follow(side, ankle: selected.leg.ankle)

        let seen = core.process(mirrored(frame, from: side), counting: counting)
        var analysis = ExerciseAnalysis()
        analysis.repEvents = seen.repEvents
        analysis.repForms = seen.repForms
        analysis.rejections = seen.rejections
        analysis.startPositionHeld = seen.startPositionHeld
        analysis.endPositionSides = seen.endPositionSides.isEmpty ? [] : [side]
        analysis.readings = seen.readings[.left].map { [side: $0] } ?? [:]
        lastThresholds = seen.thresholds[.left].map { [side: unshifted($0)] } ?? [:]
        analysis.thresholds = lastThresholds
        // The gap between the knees can't be seen from the side.
        lastFormReadings = seen.formReadings.filter { $0.label != "knee gap" }
        analysis.formReadings = lastFormReadings
        return analysis
    }

    // MARK: - Camera-view hand-off

    /// The core's attempt. It carries while the near side is hidden, unless counting stopped after it was last seen.
    func attemptInProgress() -> RepAttemptInProgress? {
        guard let lastSample, countingStoppedAt.map({ $0 < lastSample }) ?? true else { return nil }
        return core.attemptInProgress()
    }

    func resume(_ attempt: RepAttemptInProgress) {
        core.resume(attempt)
    }

    // MARK: - Private

    /// Recomputes `offset` whenever the side read changes, whether the selector switched to it, only lent it, or
    /// went back to the near side after lending.
    private func follow(_ side: BodySide, ankle: CGPoint) {
        if let lastRead, lastRead.side != side {
            offset = CGVector(dx: lastRead.ankle.x - ankle.x, dy: lastRead.ankle.y - ankle.y)
        }
        lastRead = (side, CGPoint(x: ankle.x + offset.dx, y: ankle.y + offset.dy))
    }

    /// The frame without the hip of any side whose shoulder is hidden, so only a side with every joint the signal
    /// needs can be chosen.
    private func withShoulders(_ frame: PoseFrame) -> PoseFrame {
        var usable = frame
        for side in BodySide.allCases
        where frame.point(side.shoulder, minimumConfidence: configuration.minimumJointConfidence) == nil {
            usable.pose.landmarks[side.hip] = nil
        }
        return usable
    }

    /// The near side's joints under both sides' labels, shifted by `offset`. Only a near joint's estimate counts;
    /// the far side is unused.
    private func mirrored(_ frame: PoseFrame, from near: BodySide) -> PoseFrame {
        var landmarks: [LandmarkType: Landmark] = [:]
        var estimated: Set<LandmarkType> = []
        for side in BodySide.allCases {
            for (source, target) in [(near.shoulder, side.shoulder), (near.hip, side.hip),
                                     (near.knee, side.knee), (near.ankle, side.ankle)] {
                if let landmark = frame.pose[source] {
                    let location = CGPoint(x: landmark.imageLocation.x + offset.dx,
                                           y: landmark.imageLocation.y + offset.dy)
                    landmarks[target] = Landmark(type: target, normalizedLocation: landmark.normalizedLocation,
                                                 imageLocation: location, confidence: landmark.confidence)
                }
                if frame.estimatedJoints.contains(source) { estimated.insert(target) }
            }
        }
        var result = frame
        result.pose.landmarks = landmarks
        result.estimatedJoints = estimated
        return result
    }

    /// The core's lines moved back onto the tracked side.
    private func unshifted(_ thresholds: ArmThresholds) -> ArmThresholds {
        func back(_ line: ThresholdLine) -> ThresholdLine {
            ThresholdLine(from: CGPoint(x: line.from.x - offset.dx, y: line.from.y - offset.dy),
                          to: CGPoint(x: line.to.x - offset.dx, y: line.to.y - offset.dy), label: line.label)
        }
        return ArmThresholds(startLine: back(thresholds.startLine), topLine: back(thresholds.topLine),
                             isLocked: thresholds.isLocked, confirmed: thresholds.confirmed)
    }
}
