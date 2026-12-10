import CoreGraphics
import Foundation

/// Side-on thresholds and timing. The fields stay flat so recordings can be tuned independently of the front view.
/// Heights are in forearm lengths. An arm is about 2.13 forearms long, so these are the front view's arm-length
/// thresholds times that: Start 0.6 becomes 1.25, and Top 0.8 becomes 1.7.
struct ShoulderPressSideConfiguration: Codable, Equatable {
    /// Start: the wrist is at most this far above the shoulder in forearm lengths, with the forearm pointing up.
    var bottomMaxRatio: Double = 1.25
    /// Start also requires a bent elbow.
    var bottomMaxElbowAngle: Double = 115
    /// Top: the wrist rises this far above the shoulder in forearm lengths.
    var topMinRatio: Double = 1.7
    /// Top also requires a nearly straight elbow.
    var topMinElbowAngle: Double = 140
    var confirmationSamples = 2
    var minimumRepDuration: TimeInterval = 0.8
    var maximumSampleGap: TimeInterval = 0.28
    var minimumJointConfidence: Double = 0.4
    var rulerWindow = 10
    var shoulderSmoothing: CGFloat = 0.4
    var referenceTimeout: TimeInterval = 6

    // Form coaching. The guide's own demonstration raises none of these.

    /// A wrist rising this far above where it rested starts an attempt, counted or not.
    var attemptMinimumRise: Double = 0.4
    /// "Press all the way up": the arm missed the Top, or its peak elbow angle stayed below this.
    var fullExtensionElbowAngle: Double = 155
    /// "Lower to just above your shoulders": after the Top, the wrist dipped this far and pressed up again.
    var returnDip: Double = 0.4
    /// "Lower with control": the wrist took less than this to travel from the Top line to the Start line.
    var minimumDescentTime: TimeInterval = 0.15
    /// "Keep your body upright": the torso leaned back this many degrees from where it was at the start of the set.
    /// Skipped while the near hip isn't visible.
    var leanTolerance: Double = 12
    /// Without a nose, the elbow shows which way the person faces only when it's at least this far in front of or
    /// behind the shoulder, in forearm lengths.
    var facingElbowReach: Double = 0.3
    /// "Press straight up": at the top, the wrist was this far in front of or behind the shoulder, in forearm lengths.
    var driftTolerance: Double = 0.6
    /// Samples at the Top within this height of the highest one count as "at the top" for the drift.
    var topWindow: Double = 0.15
    /// Samples at the start position that set the lean baseline.
    var leanBaselineSamples = 5

    static let standard = ShoulderPressSideConfiguration()
}

/// Counts side-on shoulder presses from the arm nearer the phone. Each completed rep is credited to both sides.
/// The wrist height above the shoulder is measured in the longest recent forearm length; the forearm stays upright
/// through a press, so it keeps its full length in the picture.
final class ShoulderPressSideAnalyzer: ExerciseAnalyzing {
    let epoch: Int
    private let configuration: ShoulderPressSideConfiguration
    private var nearArm = NearArmSelector()
    private var trackingSide: BodySide?
    private var tracker: HysteresisPhaseTracker
    private var lastSample: TimeInterval?
    /// When the tracker last confirmed the start.
    private var startConfirmedAt: TimeInterval?
    /// The last frame processed without counting. An arm unseen since then would have lost its attempt.
    private var countingStoppedAt: TimeInterval?
    private var recentForearms: [CGFloat] = []
    private var smoothedShoulderY: CGFloat?
    private var locked: Reference?
    private var awayFromStartSince: TimeInterval?
    private var cycle: Cycle = .awaitingStart
    private var lastThresholds: [BodySide: ArmThresholds] = [:]
    /// +1 when the person faces larger x. The first clear reading holds until a gap or side switch, so neither leaning
    /// back nor losing the nose can turn it around.
    private var heldFacing: CGFloat?
    private var formMonitor: ShoulderPressFormMonitor

    private enum Cycle {
        case awaitingStart
        /// `topReachedAt` is when the arm reached the top, nil until then.
        case active(movementStart: TimeInterval, topReachedAt: TimeInterval?)
    }

    private struct Reference {
        var shoulderY: CGFloat
        var ruler: CGFloat
    }

    init(epoch: Int, configuration: ShoulderPressSideConfiguration = .standard) {
        self.epoch = epoch
        self.configuration = configuration
        tracker = HysteresisPhaseTracker(requiredSamples: configuration.confirmationSamples)
        formMonitor = Self.makeFormMonitor(configuration)
    }

    func process(_ frame: PoseFrame, counting: Bool) -> ExerciseAnalysis {
        var analysis = ExerciseAnalysis()
        if !counting { countingStoppedAt = frame.timestamp }
        guard let selected = nearArm.select(in: frame, minimumConfidence: configuration.minimumJointConfidence) else {
            analysis.thresholds = lastThresholds
            analysis.formReadings = formMonitor.readings
            return analysis
        }

        let side = selected.side
        let arm = selected.arm
        let time = frame.timestamp
        let gap = lastSample.map { time - $0 } ?? 0
        let hadGap = lastSample != nil && gap > configuration.maximumSampleGap
        defer {
            if hadGap { nearArm = NearArmSelector() }
        }
        let switched = trackingSide.map { $0 != side } ?? false
        if switched || hadGap {
            let stage = activeStage
            if switched, let rejection = RepRejection.lost(at: time, .sideSwitched(stage: stage ?? .atStart)) {
                analysis.rejections.append(rejection)
            } else if hadGap, let rejection = RepRejection.lost(at: time, .trackingGap(
                seconds: gap, maximum: configuration.maximumSampleGap, stage: stage ?? .atStart)) {
                analysis.rejections.append(rejection)
            }
            resetTracking()
        }
        trackingSide = side
        lastSample = time

        let live = liveReference(for: arm)
        let reference = locked ?? live
        let signal = Double((reference.shoulderY - arm.wrist.y) / reference.ruler)
        let zone = classify(signal: signal, elbowAngle: arm.elbowAngle, forearmPointsUp: arm.wrist.y < arm.elbow.y)
        let newlyConfirmed = tracker.update(zone)
        if newlyConfirmed == .bottom { startConfirmedAt = time }
        updateLock(zone: zone, live: live, at: time)

        heldFacing = heldFacing ?? clearFacing(arm, zone: zone, ruler: reference.ruler, in: frame)
        // Until there's a clear reading the lines follow the elbow, and the lean isn't judged.
        let facing = heldFacing ?? (arm.elbow.x >= arm.shoulder.x ? 1 : -1)

        analysis.readings[side] = ArmReading(signal: signal, elbowAngle: arm.elbowAngle, zone: zone)
        let thresholdReference = locked ?? live
        lastThresholds = [side: makeThresholds(arm: arm, facing: facing, reference: thresholdReference)]
        analysis.thresholds = lastThresholds
        analysis.endPositionSides = tracker.confirmed == .top ? [side] : []
        analysis.startPositionHeld = tracker.confirmed == .bottom

        let formJoints: Set<LandmarkType> = [side.shoulder, side.elbow, side.wrist, side.hip]
        if !frame.estimatedJoints.isDisjoint(with: formJoints) {
            formMonitor.invalidate()
            analysis.formReadings = formMonitor.readings
        } else {
            let formSample = ShoulderPressFormMonitor.ArmSample(
                height: signal,
                elbowAngle: arm.elbowAngle,
                zone: zone,
                confirmed: tracker.confirmed,
                wristDrift: Double((arm.wrist.x - arm.shoulder.x) / reference.ruler)
            )
            let form = formMonitor.update(at: time, arms: [side: formSample],
                                          torsoOffset: heldFacing.flatMap {
                                              backwardLean(side: side, arm: arm, facing: $0, in: frame)
                                          },
                                          counting: counting)
            analysis.repForms = form.repForms
            analysis.formSignals = form.signals
            analysis.formReadings = formMonitor.readings
        }

        guard counting else {
            if let rejection = RepRejection.lost(at: time, .countingStopped(stage: activeStage ?? .atStart)) {
                if case .active = cycle { analysis.rejections.append(rejection) }
            }
            cycle = .awaitingStart
            return analysis
        }

        switch cycle {
        case .awaitingStart:
            if tracker.confirmed == .bottom {
                cycle = .active(movementStart: time, topReachedAt: nil)
            }
        case .active(var movementStart, var topReachedAt):
            if topReachedAt == nil, zone == .bottom { movementStart = time }
            if newlyConfirmed == .top { topReachedAt = topReachedAt ?? time }
            // Only a resumed attempt can be past the top while the tracker holds the start: this view confirmed the
            // return during its warm-up, so the attempt ends on this first counting frame.
            if newlyConfirmed == .bottom || (topReachedAt != nil && tracker.confirmed == .bottom) {
                if topReachedAt != nil {
                    let duration = time - movementStart
                    if duration >= configuration.minimumRepDuration {
                        analysis.repEvents.append(RepEvent(epoch: epoch, timestamp: time, sides: Set(BodySide.allCases)))
                    } else {
                        analysis.rejections.append(RepRejection(timestamp: time, reason: .tooFast(
                            duration: duration, minimum: configuration.minimumRepDuration)))
                    }
                }
                movementStart = time
                topReachedAt = nil
            }
            cycle = .active(movementStart: movementStart, topReachedAt: topReachedAt)
        }

        return analysis
    }

    // MARK: - Camera-view hand-off

    /// The tracked arm's press past the Top line, for both sides, since one rep here credits both. It carries while
    /// the arm is hidden, unless counting stopped after it was last seen.
    func attemptInProgress() -> RepAttemptInProgress? {
        guard case .active(let start, let top?) = cycle, let lastSample,
              countingStoppedAt.map({ $0 < lastSample }) ?? true else { return nil }
        return RepAttemptInProgress(movementStart: start, reachedEnd: top, sides: Set(BodySide.allCases))
    }

    /// A carried press continues on the tracked arm, which counts it once its own tracker confirms the start. As from
    /// the front, only a press both arms took to the top is a rep, so a one-arm front attempt is dropped.
    func resume(_ attempt: RepAttemptInProgress) {
        guard attempt.sides.isSuperset(of: BodySide.allCases), lastSample != nil else { return }
        if case .active(_, .some) = cycle { return }
        if tracker.confirmed == .bottom, (startConfirmedAt ?? -.infinity) <= attempt.reachedEnd { return }
        cycle = .active(movementStart: attempt.movementStart, topReachedAt: attempt.reachedEnd)
    }

    private var activeStage: RepAttemptStage? {
        guard case .active(_, let topReachedAt) = cycle else { return nil }
        return .of(reachedEnd: topReachedAt != nil, zones: [tracker.lastZone ?? .bottom])
    }

    private func resetTracking() {
        tracker.reset()
        startConfirmedAt = nil
        cycle = .awaitingStart
        recentForearms = []
        smoothedShoulderY = nil
        locked = nil
        awayFromStartSince = nil
        lastThresholds = [:]
        heldFacing = nil
        formMonitor = Self.makeFormMonitor(configuration)
    }

    private func classify(signal: Double, elbowAngle: Double, forearmPointsUp: Bool) -> MovementZone {
        if signal <= configuration.bottomMaxRatio, elbowAngle <= configuration.bottomMaxElbowAngle, forearmPointsUp {
            return .bottom
        }
        if signal >= configuration.topMinRatio, elbowAngle >= configuration.topMinElbowAngle { return .top }
        return .middle
    }

    /// Smooths shoulder height and keeps the longest recent forearm as the live height ruler.
    private func liveReference(for arm: ArmPoints) -> Reference {
        recentForearms.append(arm.forearmLength)
        if recentForearms.count > configuration.rulerWindow {
            recentForearms.removeFirst(recentForearms.count - configuration.rulerWindow)
        }
        let previous = smoothedShoulderY ?? arm.shoulder.y
        let shoulderY = previous + (arm.shoulder.y - previous) * configuration.shoulderSmoothing
        smoothedShoulderY = shoulderY
        return Reference(shoulderY: shoulderY, ruler: max(recentForearms.max() ?? arm.forearmLength, 1))
    }

    /// Refreshes the lock at the start and holds it while the arm is away. As from the front, a lock held too long is
    /// dropped but the attempt carries on, so a slow press still counts.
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

    /// The threshold lines extend forward past the wrist's path in the direction the person faces.
    private func makeThresholds(arm: ArmPoints, facing: CGFloat, reference: Reference) -> ArmThresholds {
        func line(signal: Double, label: String) -> ThresholdLine {
            let y = reference.shoulderY - CGFloat(signal) * reference.ruler
            return ThresholdLine(from: CGPoint(x: arm.shoulder.x - facing * 0.3 * reference.ruler, y: y),
                                 to: CGPoint(x: arm.shoulder.x + facing * reference.ruler, y: y), label: label)
        }
        let confirmed: RepCheckpoint?
        switch tracker.confirmed {
        case .bottom: confirmed = .start
        case .top: confirmed = .top
        default: confirmed = nil
        }
        return ArmThresholds(startLine: line(signal: configuration.bottomMaxRatio, label: "Start ↓"),
                             topLine: line(signal: configuration.topMinRatio, label: "Top ↑"),
                             isLocked: locked != nil, confirmed: confirmed)
    }

    /// +1 when the person faces larger x, from the nose. Without it, the elbow counts only at the start position and
    /// clearly to one side, where it sits in front; an elbow under the shoulder says nothing.
    private func clearFacing(_ arm: ArmPoints, zone: MovementZone, ruler: CGFloat, in frame: PoseFrame) -> CGFloat? {
        if let nose = frame.point(.nose, minimumConfidence: configuration.minimumJointConfidence) {
            return nose.x >= arm.shoulder.x ? 1 : -1
        }
        let reach = arm.elbow.x - arm.shoulder.x
        guard zone == .bottom, abs(reach) >= CGFloat(configuration.facingElbowReach) * ruler else { return nil }
        return reach > 0 ? 1 : -1
    }

    /// Degrees the near shoulder sits behind the near hip, negative when leaning forward; nil without the hip.
    private func backwardLean(side: BodySide, arm: ArmPoints, facing: CGFloat, in frame: PoseFrame) -> Double? {
        guard let hip = frame.point(side.hip, minimumConfidence: configuration.minimumJointConfidence) else { return nil }
        return Double(atan2((hip.x - arm.shoulder.x) * facing, hip.y - arm.shoulder.y)) * 180 / .pi
    }

    private static func makeFormMonitor(_ configuration: ShoulderPressSideConfiguration) -> ShoulderPressFormMonitor {
        var form = ShoulderPressConfiguration.standard
        form.bottomMaxHeight = configuration.bottomMaxRatio
        form.topMinHeight = configuration.topMinRatio
        form.confirmationSamples = configuration.confirmationSamples
        form.attemptMinimumRise = configuration.attemptMinimumRise
        form.fullExtensionElbowAngle = configuration.fullExtensionElbowAngle
        form.returnDip = configuration.returnDip
        form.minimumDescentTime = configuration.minimumDescentTime
        form.torsoBaselineSamples = configuration.leanBaselineSamples
        return ShoulderPressFormMonitor(configuration: form, sideOn: true,
                                        sideLeanTolerance: configuration.leanTolerance,
                                        sideDriftTolerance: configuration.driftTolerance,
                                        sideTopWindow: configuration.topWindow)
    }
}
