import CoreGraphics
import Foundation

/// Side-on thresholds and timing. The fields stay flat so recordings can be tuned independently of the front view.
/// The depth signal and its two thresholds are the front view's: from either angle, hip height above the knee in
/// thigh lengths is the cosine of the thigh's angle from vertical.
struct AirSquatSideConfiguration: Codable, Equatable {
    /// Standing: the hip is at least this many thigh lengths above the knee.
    var standMinRatio: Double = 0.85
    /// Squat: the hip is at most this far above the knee.
    var squatMaxRatio: Double = 0.45
    var confirmationSamples = 2
    var minimumRepDuration: TimeInterval = 1.0
    var maximumSampleGap: TimeInterval = 0.28
    var minimumJointConfidence: Double = 0.4
    var rulerWindow = 10
    var kneeSmoothing: CGFloat = 0.4
    var referenceTimeout: TimeInterval = 8

    // Form coaching. The guide's own demonstration raises none of these.

    /// Hips dropping this far below standing starts an attempt, counted or not.
    var attemptMinimumDrop: Double = 0.3
    /// "Stand all the way up": after the squat, rose this far and squatted again without standing.
    var returnRise: Double = 0.3
    /// "Keep your chest up": at the deepest point, the torso was tipped more than this many degrees from upright.
    /// A bodyweight squat leans about 30–45°; the demo leans 38°. Skipped while the near shoulder isn't visible.
    var maximumTorsoPitch: Double = 55

    static let standard = AirSquatSideConfiguration()
}

/// Counts side-on air squats from the leg nearer the phone: standing (Start, `MovementZone.bottom`), down to the
/// squat (the counted end, `.top`), and standing again. Each completed rep is credited to both sides. The thigh is
/// its own ruler (longest recent hip-to-knee length, locked while standing).
final class AirSquatSideAnalyzer: ExerciseAnalyzing {
    let epoch: Int
    private let configuration: AirSquatSideConfiguration
    private var nearLeg = NearLegSelector()
    private var trackingSide: BodySide?
    private var tracker: HysteresisPhaseTracker
    private var lastSample: TimeInterval?
    /// When the tracker last confirmed standing.
    private var startConfirmedAt: TimeInterval?
    /// The last frame processed without counting. A leg unseen since then would have lost its attempt.
    private var countingStoppedAt: TimeInterval?
    private var recentThighs: [CGFloat] = []
    private var smoothedKneeY: CGFloat?
    private var locked: Reference?
    private var awayFromStartSince: TimeInterval?
    private var cycle: Cycle = .awaitingStart
    private var lastThresholds: [BodySide: ArmThresholds] = [:]
    /// +1 when the person faces larger x. The first clear reading holds until a gap or leg switch, so neither a
    /// turned head nor a lost nose can flip the lines.
    private var heldFacing: CGFloat?
    /// The leg and ankle height the knee reference was last measured against.
    private var lastAnkle: (side: BodySide, y: CGFloat)?
    private var formMonitor: AirSquatSideFormMonitor

    private enum Cycle {
        case awaitingStart
        /// `squatReachedAt` is when the squat was confirmed, nil until then.
        case active(movementStart: TimeInterval, squatReachedAt: TimeInterval?)
    }

    /// Knee height and thigh length the hip is measured against.
    private struct Reference {
        var kneeY: CGFloat
        var ruler: CGFloat
    }

    init(epoch: Int, configuration: AirSquatSideConfiguration = .standard) {
        self.epoch = epoch
        self.configuration = configuration
        tracker = HysteresisPhaseTracker(requiredSamples: configuration.confirmationSamples)
        formMonitor = AirSquatSideFormMonitor(configuration: configuration)
    }

    func process(_ frame: PoseFrame, counting: Bool) -> ExerciseAnalysis {
        var analysis = ExerciseAnalysis()
        let time = frame.timestamp
        if !counting { countingStoppedAt = time }
        let gap = lastSample.map { time - $0 } ?? 0
        let hadGap = gap > configuration.maximumSampleGap
        // After a gap the person may have turned around, so the leg is chosen afresh.
        if hadGap { nearLeg.release() }
        guard let selected = nearLeg.select(in: frame, minimumConfidence: configuration.minimumJointConfidence) else {
            analysis.thresholds = lastThresholds
            analysis.formReadings = formMonitor.readings
            return analysis
        }

        let side = selected.side
        let leg = selected.leg
        // The leg this frame is read from may be lent by the selector before it switches to it.
        let chosenSide = nearLeg.side ?? side
        let switched = trackingSide.map { $0 != chosenSide } ?? false
        if hadGap {
            let stage = activeStage ?? .atStart
            let reason: RepRejectionReason = switched
                ? .sideSwitched(stage: stage)
                : .trackingGap(seconds: gap, maximum: configuration.maximumSampleGap, stage: stage)
            if let rejection = RepRejection.lost(at: time, reason) {
                analysis.rejections.append(rejection)
            }
            resetTracking()
        } else if switched {
            // Both legs make the same squat, so the attempt carries on. Only the facing is read again.
            heldFacing = nil
        }
        trackingSide = chosenSide
        lastSample = time
        moveReference(to: side, ankleY: leg.ankle.y)

        let live = liveReference(for: leg)
        let reference = locked ?? live
        let signal = Double((reference.kneeY - leg.hip.y) / reference.ruler)
        let zone = classify(signal)
        let newlyConfirmed = tracker.update(zone)
        if newlyConfirmed == .bottom { startConfirmedAt = time }
        updateLock(zone: zone, live: live, at: time)

        analysis.readings[side] = ArmReading(signal: signal, elbowAngle: ArmGeometry.angle(at: leg.knee, leg.hip, leg.ankle),
                                             zone: zone)
        let shoulder = frame.point(side.shoulder, minimumConfidence: configuration.minimumJointConfidence)
        let thresholdReference = locked ?? live
        heldFacing = heldFacing ?? clearFacing(leg: leg, shoulder: shoulder, ruler: thresholdReference.ruler, in: frame)
        // Until there's a clear reading the lines follow the knee.
        let facing = heldFacing ?? (leg.knee.x >= leg.hip.x ? 1 : -1)
        lastThresholds = [side: makeThresholds(leg: leg, facing: facing, reference: thresholdReference)]
        analysis.thresholds = lastThresholds
        analysis.endPositionSides = tracker.confirmed == .top ? [side] : []
        analysis.startPositionHeld = tracker.confirmed == .bottom

        let formJoints: Set<LandmarkType> = [side.shoulder, side.hip, side.knee, side.ankle]
        if !frame.estimatedJoints.isDisjoint(with: formJoints) {
            formMonitor.invalidate()
        } else {
            let sample = AirSquatSideFormMonitor.Sample(ratio: signal, zone: zone, confirmed: tracker.confirmed,
                                                        torsoPitch: shoulder.map { torsoPitch(shoulder: $0, hip: leg.hip) })
            analysis.repForms = formMonitor.update(at: time, sample: sample, counting: counting)
        }
        analysis.formReadings = formMonitor.readings

        guard counting else {
            if case .active = cycle,
               let rejection = RepRejection.lost(at: time, .countingStopped(stage: activeStage ?? .atStart)) {
                analysis.rejections.append(rejection)
            }
            cycle = .awaitingStart
            return analysis
        }

        switch cycle {
        case .awaitingStart:
            if tracker.confirmed == .bottom {
                cycle = .active(movementStart: time, squatReachedAt: nil)
            }
        case .active(var movementStart, var squatReachedAt):
            if squatReachedAt == nil, zone == .bottom { movementStart = time }
            if newlyConfirmed == .top { squatReachedAt = squatReachedAt ?? time }
            // Only a resumed attempt can be past the squat while the tracker holds standing: this view confirmed the
            // return during its warm-up, so the attempt ends on this first counting frame.
            if newlyConfirmed == .bottom || (squatReachedAt != nil && tracker.confirmed == .bottom) {
                if squatReachedAt != nil {
                    let duration = time - movementStart
                    if duration >= configuration.minimumRepDuration {
                        analysis.repEvents.append(RepEvent(epoch: epoch, timestamp: time, sides: Set(BodySide.allCases)))
                    } else {
                        analysis.rejections.append(RepRejection(timestamp: time, reason: .tooFast(
                            duration: duration, minimum: configuration.minimumRepDuration)))
                    }
                }
                movementStart = time
                squatReachedAt = nil
            }
            cycle = .active(movementStart: movementStart, squatReachedAt: squatReachedAt)
        }

        return analysis
    }

    // MARK: - Camera-view hand-off

    /// The tracked leg's squat past the Squat line, for both sides, since one rep credits both. It carries while
    /// the leg is hidden, unless counting stopped after it was last seen.
    func attemptInProgress() -> RepAttemptInProgress? {
        guard case .active(let start, let squat?) = cycle, let lastSample,
              countingStoppedAt.map({ $0 < lastSample }) ?? true else { return nil }
        return RepAttemptInProgress(movementStart: start, reachedEnd: squat, sides: Set(BodySide.allCases))
    }

    /// A squat is one movement of the whole body, so any carried side continues on the tracked leg, which counts it
    /// once its own tracker confirms standing.
    func resume(_ attempt: RepAttemptInProgress) {
        guard !attempt.sides.isEmpty, lastSample != nil else { return }
        if case .active(_, .some) = cycle { return }
        if tracker.confirmed == .bottom, (startConfirmedAt ?? -.infinity) <= attempt.reachedEnd { return }
        cycle = .active(movementStart: attempt.movementStart, squatReachedAt: attempt.reachedEnd)
    }

    // MARK: - Private

    private var activeStage: RepAttemptStage? {
        guard case .active(_, let squatReachedAt) = cycle else { return nil }
        return .of(reachedEnd: squatReachedAt != nil, zones: [tracker.lastZone ?? .bottom])
    }

    private func resetTracking() {
        tracker.reset()
        startConfirmedAt = nil
        cycle = .awaitingStart
        recentThighs = []
        smoothedKneeY = nil
        locked = nil
        awayFromStartSince = nil
        lastThresholds = [:]
        heldFacing = nil
        lastAnkle = nil
        formMonitor = AirSquatSideFormMonitor(configuration: configuration)
    }

    /// Both ankles are planted, but the far one sits a little higher or lower in the picture. When the frame is read
    /// from the other leg, the knee reference moves by the difference, so the depth reads the same on either leg.
    private func moveReference(to side: BodySide, ankleY: CGFloat) {
        if let lastAnkle, lastAnkle.side != side {
            let offset = ankleY - lastAnkle.y
            locked?.kneeY += offset
            smoothedKneeY? += offset
        }
        lastAnkle = (side, ankleY)
    }

    /// Standing is the start (`.bottom`); the squat is the counted end (`.top`).
    private func classify(_ ratio: Double) -> MovementZone {
        if ratio >= configuration.standMinRatio { return .bottom }
        if ratio <= configuration.squatMaxRatio { return .top }
        return .middle
    }

    /// Smooths knee height and keeps the longest recent thigh as the live height ruler.
    private func liveReference(for leg: LegPoints) -> Reference {
        recentThighs.append(leg.thighLength)
        if recentThighs.count > configuration.rulerWindow {
            recentThighs.removeFirst(recentThighs.count - configuration.rulerWindow)
        }
        let previous = smoothedKneeY ?? leg.knee.y
        let kneeY = previous + (leg.knee.y - previous) * configuration.kneeSmoothing
        smoothedKneeY = kneeY
        return Reference(kneeY: kneeY, ruler: max(recentThighs.max() ?? leg.thighLength, 1))
    }

    /// Refreshes the lock while standing and holds it while away. As from the front, a lock held too long is dropped
    /// but the attempt carries on, so a slow squat still counts.
    private func updateLock(zone: MovementZone, live: Reference, at time: TimeInterval) {
        if tracker.confirmed == .bottom, zone == .bottom {
            locked = live
            awayFromStartSince = nil
            return
        }
        guard locked != nil else { return }
        let since = awayFromStartSince ?? time
        awayFromStartSince = since
        if time - since > configuration.referenceTimeout {
            locked = nil
            awayFromStartSince = nil
        }
    }

    /// +1 when the person faces larger x, from the nose. Without it, a clearly bent knee sits in front of the hip;
    /// a straight leg says nothing.
    private func clearFacing(leg: LegPoints, shoulder: CGPoint?, ruler: CGFloat, in frame: PoseFrame) -> CGFloat? {
        if let nose = frame.point(.nose, minimumConfidence: configuration.minimumJointConfidence), let shoulder {
            return nose.x >= shoulder.x ? 1 : -1
        }
        let reach = leg.knee.x - leg.hip.x
        guard abs(reach) > 0.2 * ruler else { return nil }
        return reach > 0 ? 1 : -1
    }

    /// Lines at hip height, reaching back from the planted ankle to where the hips travel.
    private func makeThresholds(leg: LegPoints, facing: CGFloat, reference: Reference) -> ArmThresholds {
        func line(ratio: Double, label: String) -> ThresholdLine {
            let y = reference.kneeY - CGFloat(ratio) * reference.ruler
            return ThresholdLine(from: CGPoint(x: leg.ankle.x - facing * 1.2 * reference.ruler, y: y),
                                 to: CGPoint(x: leg.ankle.x + facing * 0.4 * reference.ruler, y: y), label: label)
        }
        let confirmed: RepCheckpoint?
        switch tracker.confirmed {
        case .bottom: confirmed = .start
        case .top: confirmed = .top
        default: confirmed = nil
        }
        return ArmThresholds(startLine: line(ratio: configuration.standMinRatio, label: "Stand ↑"),
                             topLine: line(ratio: configuration.squatMaxRatio, label: "Squat ↓"),
                             isLocked: locked != nil, confirmed: confirmed)
    }

    /// Degrees the line from the near hip to the near shoulder is tipped from upright, in pixel geometry.
    private func torsoPitch(shoulder: CGPoint, hip: CGPoint) -> Double {
        Double(atan2(abs(shoulder.x - hip.x), hip.y - shoulder.y)) * 180 / .pi
    }
}

/// Watches side-on squat attempts for form cues; counting never depends on it. An attempt begins once the user has
/// settled standing, and counts as one after the hips stay `attemptMinimumDrop` lower for `confirmationSamples`
/// samples. It ends on the first sample back at standing, so its tip arrives before the rep counts. The chest is
/// judged at the attempt's deepest sample.
struct AirSquatSideFormMonitor {
    struct Sample {
        let ratio: Double
        let zone: MovementZone
        let confirmed: MovementZone?
        /// Degrees from upright; nil without the near shoulder.
        let torsoPitch: Double?
    }

    private struct Attempt {
        var standingRatio: Double
        var lowest: Double
        var pitchAtLowest: Double?
        var loweredSamples = 0
        /// The tracker has held standing during this attempt, so a confirmed squat belongs to it.
        var sawStanding = true
        var reachedSquat = false
        /// Highest point since the hips last left the squat while it was still the confirmed checkpoint.
        var highestSinceSquat: Double?
    }

    private let configuration: AirSquatSideConfiguration
    private var attempt: Attempt?
    private var settledSamples = 0
    private var lastDepth: Double?
    private var lastPitch: Double?

    init(configuration: AirSquatSideConfiguration) {
        self.configuration = configuration
    }

    mutating func update(at time: TimeInterval, sample: Sample, counting: Bool) -> [RepForm] {
        guard counting else {
            invalidate()
            return []
        }
        if let current = attempt, current.loweredSamples >= configuration.confirmationSamples, sample.zone == .bottom {
            // The next attempt starts here: a quick rep may leave again as soon as the tracker confirms standing,
            // which it hasn't yet.
            attempt = Attempt(standingRatio: sample.ratio, lowest: sample.ratio, sawStanding: false)
            settledSamples = 0
            return [finish(current, at: time)]
        }
        let settled = sample.zone == .bottom && sample.confirmed == .bottom
        settledSamples = settled ? settledSamples + 1 : 0
        if settledSamples >= configuration.confirmationSamples {
            let standing = max(attempt?.standingRatio ?? sample.ratio, sample.ratio)
            attempt = Attempt(standingRatio: standing, lowest: standing)
            return []
        }
        guard var current = attempt else { return [] }
        var forms: [RepForm] = []
        if sample.confirmed == .bottom { current.sawStanding = true }
        if sample.ratio < current.lowest {
            current.lowest = sample.ratio
            current.pitchAtLowest = sample.torsoPitch
        }
        if sample.ratio <= current.standingRatio - configuration.attemptMinimumDrop { current.loweredSamples += 1 }
        if sample.confirmed == .top, current.sawStanding {
            current.reachedSquat = true
            if sample.zone == .top {
                if let high = current.highestSinceSquat, high - current.lowest >= configuration.returnRise {
                    forms.append(RepForm(timestamp: time, flags: [.squatStandUp]))
                }
                current.highestSinceSquat = nil
            } else {
                current.highestSinceSquat = max(current.highestSinceSquat ?? sample.ratio, sample.ratio)
            }
        } else {
            current.highestSinceSquat = nil
        }
        attempt = current
        return forms
    }

    mutating func invalidate() {
        attempt = nil
        settledSamples = 0
    }

    var readings: [FormReading] {
        [
            FormReading(label: "depth", value: lastDepth.map { String(format: "%.2f", $0) } ?? "–"),
            FormReading(label: "lean", value: lastPitch.map { String(format: "%.0f°", $0) } ?? "–")
        ]
    }

    private mutating func finish(_ attempt: Attempt, at time: TimeInterval) -> RepForm {
        lastDepth = attempt.lowest
        lastPitch = attempt.pitchAtLowest
        var flags: [CoachingCueID] = attempt.reachedSquat ? [] : [.squatDeeper]
        if let pitch = attempt.pitchAtLowest, pitch > configuration.maximumTorsoPitch { flags.append(.squatChestUp) }
        return RepForm(timestamp: time, flags: Set(flags))
    }
}
