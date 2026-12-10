import CoreGraphics
import Foundation

/// Counts push-ups seen by a phone on the floor facing the head: arms straight (Up, the start), shoulders
/// down toward the hands (Down, the counted end), and up again. Both arms move together, so one signal
/// averaged over both arms drives one tracker. Following the analyzers' convention, the start position is
/// `MovementZone.bottom` and the counted end is `.top`.
///
/// The hands' height and the arm ruler are locked at the Up position, so the lines hold still. With the face down,
/// a low-confidence shoulder still counts under the configuration's `supportedShoulders` rule, as in framing.
final class PushUpAnalyzer: ExerciseAnalyzing {
    let epoch: Int
    private let configuration: PushUpConfiguration
    private var shoulderSupport: SupportedShoulders
    private var tracker: HysteresisPhaseTracker
    private var lastSample: Sample?
    private var recentArms: [CGFloat] = []
    private var smoothedWristY: CGFloat?
    private var locked: Reference?
    private var awayFromStartSince: TimeInterval?
    private var cycle: Cycle = .awaitingStart
    private var lastThresholds: [BodySide: ArmThresholds] = [:]
    private var formMonitor: PushUpFormMonitor
    /// When the tracker last confirmed Up, and when the attempt in progress reached Down, for a camera-view change.
    private var startConfirmedAt: TimeInterval?
    private var downReachedAt: TimeInterval?
    /// The last frame processed without counting. Arms unseen since then would have lost their attempt.
    private var countingStoppedAt: TimeInterval?
    /// The attempt in progress came from the other camera view.
    private var resumed = false

    private enum Cycle {
        case awaitingStart
        case active(movementStart: TimeInterval, reachedDown: Bool)
    }

    private struct Reference {
        var wristY: CGFloat
        var ruler: CGFloat
    }

    private struct Sample {
        var time: TimeInterval
        var zone: MovementZone
        var leftWrist: CGPoint
        var rightWrist: CGPoint
        var leftRuler: CGFloat
        var rightRuler: CGFloat
    }

    private struct Measurement {
        var leftRatio: Double
        var rightRatio: Double
        var ratio: Double
        var zone: MovementZone
    }

    init(epoch: Int, configuration: PushUpConfiguration = .standard) {
        self.epoch = epoch
        self.configuration = configuration
        shoulderSupport = SupportedShoulders(rule: configuration.supportedShoulders,
                                             minimumConfidence: configuration.minimumJointConfidence)
        tracker = HysteresisPhaseTracker(requiredSamples: configuration.confirmationSamples)
        formMonitor = PushUpFormMonitor(configuration: configuration)
    }

    func process(_ frame: PoseFrame, counting: Bool) -> ExerciseAnalysis {
        var analysis = ExerciseAnalysis()
        let confidence = configuration.minimumJointConfidence
        let supported = shoulderSupport.update(frame)
        if !counting { countingStoppedAt = frame.timestamp }
        guard let left = ArmGeometry.arm(.left, in: frame, minimumConfidence: confidence, supported: supported),
              let right = ArmGeometry.arm(.right, in: frame, minimumConfidence: confidence, supported: supported) else {
            analysis.thresholds = lastThresholds
            analysis.formReadings = formMonitor.readings
            return analysis
        }
        let time = frame.timestamp
        var live = liveReference(left: left, right: right)
        var reference = locked ?? live
        var measurement = measure(left: left, right: right, reference: reference)

        if let last = lastSample, time - last.time > configuration.maximumSampleGap {
            let gap = time - last.time
            if canBridgeBottomGap(from: last, to: measurement.zone, leftWrist: left.wrist, rightWrist: right.wrist,
                                  leftRuler: left.armLength, rightRuler: right.armLength, after: gap) {
                analysis.bridgedBottomGaps.append(BridgedBottomGap(timestamp: time, duration: gap,
                                                                   maximum: configuration.maximumBottomGap))
                if case .active(let movementStart, let reachedDown) = cycle {
                    if !reachedDown { downReachedAt = time }
                    cycle = .active(movementStart: movementStart, reachedDown: true)
                }
            } else {
                if case .active(_, let reachedDown) = cycle,
                   let lost = RepRejection.lost(at: time, .trackingGap(
                    seconds: gap, maximum: configuration.maximumSampleGap,
                    stage: .of(reachedEnd: reachedDown, zones: [tracker.lastZone ?? .bottom]))) {
                    analysis.rejections.append(lost)
                }
                resetAfterTrackingGap()
                live = liveReference(left: left, right: right)
                reference = locked ?? live
                measurement = measure(left: left, right: right, reference: reference)
            }
        }

        analysis.readings[.left] = ArmReading(signal: measurement.leftRatio, elbowAngle: left.elbowAngle,
                                               zone: classify(measurement.leftRatio, left.elbowAngle))
        analysis.readings[.right] = ArmReading(signal: measurement.rightRatio, elbowAngle: right.elbowAngle,
                                                zone: classify(measurement.rightRatio, right.elbowAngle))
        let ratio = measurement.ratio
        let zone = measurement.zone
        let newlyConfirmed = tracker.update(zone)
        if newlyConfirmed == .bottom { startConfirmedAt = time }
        updateLock(zone: zone, live: live, at: time)
        lastSample = Sample(time: time, zone: zone, leftWrist: left.wrist, rightWrist: right.wrist,
                            leftRuler: left.armLength, rightRuler: right.armLength)

        lastThresholds = [.left: makeThresholds(left: left, right: right, reference: reference)]
        analysis.thresholds = lastThresholds
        analysis.endPositionSides = tracker.confirmed == .top ? Set(BodySide.allCases) : []
        analysis.startPositionHeld = tracker.confirmed == .bottom

        if !frame.estimatedJoints.isDisjoint(with: Set(BodySide.allCases.flatMap(\.armJoints))) {
            formMonitor.invalidate()
        }
        let form = formMonitor.update(at: time, ratio: ratio, zone: zone, confirmed: tracker.confirmed, counting: counting)
        analysis.repForms = form
        analysis.formReadings = formMonitor.readings

        guard counting else {
            if case .active(_, let reachedDown) = cycle,
               let lost = RepRejection.lost(at: time, .countingStopped(stage: .of(reachedEnd: reachedDown, zones: [zone]))) {
                analysis.rejections.append(lost)
            }
            cycle = .awaitingStart
            resumed = false
            return analysis
        }
        switch cycle {
        case .awaitingStart:
            if tracker.confirmed == .bottom { cycle = .active(movementStart: time, reachedDown: false) }
        case .active(var movementStart, var reachedDown):
            if !reachedDown, zone == .bottom { movementStart = time }
            if newlyConfirmed == .top {
                if !reachedDown { downReachedAt = time }
                reachedDown = true
            }
            // A resumed attempt whose return this view confirmed during its warm-up ends on this first counting frame.
            if newlyConfirmed == .bottom || (resumed && tracker.confirmed == .bottom) {
                resumed = false
                if reachedDown, time - movementStart >= configuration.minimumRepDuration {
                    analysis.repEvents.append(RepEvent(epoch: epoch, timestamp: time, sides: Set(BodySide.allCases)))
                } else if reachedDown {
                    analysis.rejections.append(RepRejection(timestamp: time, reason: .tooFast(
                        duration: time - movementStart, minimum: configuration.minimumRepDuration)))
                }
                movementStart = time
                reachedDown = false
            }
            cycle = .active(movementStart: movementStart, reachedDown: reachedDown)
        }
        return analysis
    }

    // MARK: - Camera-view hand-off

    /// The push-up past the Down line. It carries while the arms are hidden, unless counting stopped after they were
    /// last seen.
    func attemptInProgress() -> RepAttemptInProgress? {
        guard case .active(let start, true) = cycle, let downReachedAt, let lastSample,
              countingStoppedAt.map({ $0 < lastSample.time }) ?? true else { return nil }
        return RepAttemptInProgress(movementStart: start, reachedEnd: downReachedAt, sides: Set(BodySide.allCases))
    }

    /// Continues a push-up the side view took past Down, which counts once this view confirms Up.
    func resume(_ attempt: RepAttemptInProgress) {
        guard !attempt.sides.isEmpty, lastSample != nil else { return }
        if case .active(_, true) = cycle { return }
        if tracker.confirmed == .bottom, (startConfirmedAt ?? -.infinity) <= attempt.reachedEnd { return }
        cycle = .active(movementStart: attempt.movementStart, reachedDown: true)
        downReachedAt = attempt.reachedEnd
        resumed = true
    }

    private func measure(left: ArmPoints, right: ArmPoints, reference: Reference) -> Measurement {
        let leftRatio = Double((reference.wristY - left.shoulder.y) / reference.ruler)
        let rightRatio = Double((reference.wristY - right.shoulder.y) / reference.ruler)
        let ratio = (leftRatio + rightRatio) / 2
        let zone = classify(ratio, (left.elbowAngle + right.elbowAngle) / 2)
        return Measurement(leftRatio: leftRatio, rightRatio: rightRatio, ratio: ratio, zone: zone)
    }

    private func canBridgeBottomGap(from last: Sample, to zone: MovementZone, leftWrist: CGPoint,
                                    rightWrist: CGPoint, leftRuler: CGFloat, rightRuler: CGFloat,
                                    after gap: TimeInterval) -> Bool {
        guard gap <= configuration.maximumBottomGap + 0.000_001,
              last.zone == .top, zone == .top,
              last.leftRuler > 0, last.rightRuler > 0 else { return false }
        let wristLimit = (last.leftRuler + last.rightRuler) / 2 * configuration.maximumBottomWristShift
        let leftRulerChange = abs(Double(leftRuler - last.leftRuler)) / Double(last.leftRuler)
        let rightRulerChange = abs(Double(rightRuler - last.rightRuler)) / Double(last.rightRuler)
        return ArmGeometry.distance(last.leftWrist, leftWrist) <= wristLimit
            && ArmGeometry.distance(last.rightWrist, rightWrist) <= wristLimit
            && leftRulerChange <= configuration.maximumBottomRulerChange
            && rightRulerChange <= configuration.maximumBottomRulerChange
    }

    private func resetAfterTrackingGap() {
        tracker.reset()
        cycle = .awaitingStart
        startConfirmedAt = nil
        resumed = false
        locked = nil
        awayFromStartSince = nil
        recentArms.removeAll()
        smoothedWristY = nil
        lastThresholds = [:]
        formMonitor.invalidate()
    }

    /// Up is the start (`.bottom`); Down is the counted end (`.top`).
    private func classify(_ ratio: Double, _ elbowAngle: Double) -> MovementZone {
        if ratio >= configuration.upMinRatio, elbowAngle >= configuration.upMinElbowAngle { return .bottom }
        if ratio <= configuration.downMaxRatio, elbowAngle <= configuration.downMaxElbowAngle { return .top }
        return .middle
    }

    private func liveReference(left: ArmPoints, right: ArmPoints) -> Reference {
        recentArms.append((left.armLength + right.armLength) / 2)
        if recentArms.count > configuration.rulerWindow { recentArms.removeFirst(recentArms.count - configuration.rulerWindow) }
        let wristY = (left.wrist.y + right.wrist.y) / 2
        let previous = smoothedWristY ?? wristY
        let smoothed = previous + (wristY - previous) * configuration.wristSmoothing
        smoothedWristY = smoothed
        return Reference(wristY: smoothed, ruler: max(recentArms.max() ?? 1, 1))
    }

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

    /// Lines across both shoulders: they rise above Up and sink below Down.
    private func makeThresholds(left: ArmPoints, right: ArmPoints, reference: Reference) -> ArmThresholds {
        let minX = min(left.shoulder.x, right.shoulder.x) - 0.3 * reference.ruler
        let maxX = max(left.shoulder.x, right.shoulder.x) + 0.3 * reference.ruler
        func line(ratio: Double, label: String) -> ThresholdLine {
            let y = reference.wristY - CGFloat(ratio) * reference.ruler
            return ThresholdLine(from: CGPoint(x: minX, y: y), to: CGPoint(x: maxX, y: y), label: label)
        }
        let confirmed: RepCheckpoint?
        switch tracker.confirmed {
        case .bottom: confirmed = .start
        case .top: confirmed = .top
        default: confirmed = nil
        }
        return ArmThresholds(startLine: line(ratio: configuration.upMinRatio, label: "Up ↑"),
                             topLine: line(ratio: configuration.downMaxRatio, label: "Down ↓"),
                             isLocked: locked != nil, confirmed: confirmed)
    }
}

/// Watches push-up attempts for form cues; counting never depends on it. An attempt begins once the arms
/// settle straight and the shoulders drop `attemptMinimumDrop`, and ends when the arms settle straight again.
struct PushUpFormMonitor {
    private struct Attempt {
        var upRatio: Double
        var lowest: Double
        var started = false
        var reachedDown = false
        var upCrossDown: TimeInterval?
        var downCrossDown: TimeInterval?
        var highestSinceDown: Double?
    }

    private let configuration: PushUpConfiguration
    private var attempt: Attempt?
    private var settledSamples = 0
    private var previous: (time: TimeInterval, ratio: Double)?
    private var lastDepth: Double?
    private var lastDescent: TimeInterval?

    init(configuration: PushUpConfiguration) {
        self.configuration = configuration
    }

    mutating func update(at time: TimeInterval, ratio: Double, zone: MovementZone, confirmed: MovementZone?,
                         counting: Bool) -> [RepForm] {
        var forms: [RepForm] = []
        let settled = zone == .bottom && confirmed == .bottom
        settledSamples = settled ? settledSamples + 1 : 0
        guard counting else {
            attempt = nil
            previous = nil
            return forms
        }
        defer { previous = (time: time, ratio: ratio) }

        if settledSamples >= configuration.confirmationSamples {
            var waiting = Attempt(upRatio: ratio, lowest: ratio)
            if let current = attempt {
                if current.started {
                    var flags: Set<CoachingCueID> = current.reachedDown ? [] : [.pushUpLower]
                    let descent = current.upCrossDown.flatMap { up in current.downCrossDown.map { $0 - up } }
                    if let descent, descent < configuration.minimumDescentTime { flags.insert(.pushUpControlledLowering) }
                    lastDepth = current.lowest
                    lastDescent = descent
                    forms.append(RepForm(timestamp: time, flags: flags))
                } else {
                    waiting.upRatio = max(current.upRatio, ratio)
                }
            }
            attempt = waiting
            return forms
        }
        guard var current = attempt else { return forms }
        current.lowest = min(current.lowest, ratio)
        if ratio <= current.upRatio - configuration.attemptMinimumDrop { current.started = true }
        if let last = previous {
            if current.upCrossDown == nil || current.downCrossDown != nil,
               let t = Self.crossingDown(of: configuration.upMinRatio, from: last, to: (time, ratio)) {
                current.upCrossDown = t
                current.downCrossDown = nil
            }
            if current.upCrossDown != nil, current.downCrossDown == nil,
               let t = Self.crossingDown(of: configuration.downMaxRatio, from: last, to: (time, ratio)) {
                current.downCrossDown = t
            }
        }
        if confirmed == .top {
            current.reachedDown = true
            if zone == .top {
                if let high = current.highestSinceDown, high - current.lowest >= configuration.returnRise {
                    forms.append(RepForm(timestamp: time, flags: [.pushUpFullExtension]))
                }
                current.highestSinceDown = nil
            } else {
                current.highestSinceDown = max(current.highestSinceDown ?? ratio, ratio)
            }
        } else {
            current.highestSinceDown = nil
        }
        attempt = current
        return forms
    }

    mutating func invalidate() {
        attempt = nil
        previous = nil
        settledSamples = 0
    }

    var readings: [FormReading] {
        func format(_ value: Double?, _ pattern: String) -> String { value.map { String(format: pattern, $0) } ?? "–" }
        return [
            FormReading(label: "depth", value: format(lastDepth, "%.2f")),
            FormReading(label: "↓", value: format(lastDescent, "%.2fs"))
        ]
    }

    private static func crossingDown(of line: Double, from a: (time: TimeInterval, ratio: Double),
                                     to b: (time: TimeInterval, ratio: Double)) -> TimeInterval? {
        guard a.ratio >= line, b.ratio < line, a.ratio != b.ratio else { return nil }
        return a.time + (a.ratio - line) / (a.ratio - b.ratio) * (b.time - a.time)
    }
}
