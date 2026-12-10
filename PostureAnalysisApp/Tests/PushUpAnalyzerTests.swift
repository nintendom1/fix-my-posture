import XCTest
@testable import PostureAnalysisApp

final class PushUpAnalyzerTests: XCTestCase {
    private let motion = PushUpExercise.definition().guide.motion

    func testGuideDemonstrationCountsOncePerLoopAtAnyScaleAndProportions() {
        for (scale, upperArm, forearm, mirrored) in [(CGFloat(1), CGFloat(1), CGFloat(1), false), (0.5, 1, 1, true), (2, 1, 1, false),
                                                      (1, 0.85, 1, false), (1, 1.15, 1, true), (1, 1, 0.85, false), (1, 1, 1.15, false)] {
            let result = run(motion, scale: scale, upperArm: upperArm, forearm: forearm, mirrored: mirrored)
            XCTAssertEqual(result.reps, 3, "scale \(scale), upper \(upperArm), forearm \(forearm), mirrored \(mirrored)")
            XCTAssertTrue(result.forms.allSatisfy { $0.flags.isEmpty }, "The demonstration raises no cues: \(result.forms)")
        }
    }

    func testShallowPushUpDoesNotCountAndAsksToGoLower() {
        let result = run(variant([ArmAngles(upperArmElevation: -45, forearmElevation: -135)]))
        XCTAssertEqual(result.reps, 0)
        XCTAssertEqual(result.forms.count, 3)
        XCTAssertTrue(result.forms.allSatisfy { $0.flags == [.pushUpLower] })
    }

    func testFastLoweringAsksForControl() {
        var keyframes = motion.keyframes
        keyframes[1].moveDuration = 0.5
        let result = run(ArmMotion(keyframes: keyframes, holdsDumbbells: false))
        XCTAssertEqual(result.reps, 3)
        XCTAssertTrue(result.forms.allSatisfy { $0.flags == [.pushUpControlledLowering] }, "\(result.forms)")
    }

    func testGoingBackDownWithoutStraighteningAsksToPushAllTheWayUp() {
        let bottom = motion.topAngles
        let result = run(variant([bottom, ArmAngles(upperArmElevation: -50, forearmElevation: -130), bottom]))
        XCTAssertEqual(result.reps, 3, "Only straight arms end a rep.")
        XCTAssertEqual(result.forms.filter { $0.flags.contains(.pushUpFullExtension) }.count, 3)
    }

    func testBottomShoulderDropoutsBridgeAtAndBelowTheGapLimit() {
        for gap in [0.3, 0.7, 0.8] {
            let result = runWithGap(gap, at: .bottom)
            XCTAssertEqual(result.reps, 1, "A bottom dropout of \(gap) s counts once.")
            XCTAssertTrue(result.rejections.isEmpty, "A bottom dropout of \(gap) s is tolerated.")
            XCTAssertEqual(result.lockedAtRecovery, true, "A bottom dropout of \(gap) s keeps the locked reference.")
        }
    }

    func testOnlyABridgedBottomGapReportsItsDuration() throws {
        let bridged = runWithGap(0.5, at: .bottom)
        XCTAssertEqual(bridged.bridgedBottomGaps.count, 1)
        let gap = try XCTUnwrap(bridged.bridgedBottomGaps.first)
        XCTAssertEqual(gap.duration, 0.5, accuracy: 0.000_001)
        XCTAssertEqual(gap.maximum, 0.8, accuracy: 0.000_001)

        XCTAssertTrue(run(motion).bridgedBottomGaps.isEmpty, "A clean rep has no bridged-gap information.")
        XCTAssertTrue(runWithGap(0.9, at: .bottom).bridgedBottomGaps.isEmpty,
                      "A rejected gap is not reported as bridged.")
    }

    func testBottomGapLimitRejectsLongerDropouts() {
        let result = runWithGap(0.9, at: .bottom)
        XCTAssertEqual(result.reps, 0)
        XCTAssertEqual(result.rejections.count, 1)
        XCTAssertEqual(result.lockedAtRecovery, false)
    }

    func testGapsDuringDescentAndAscentStillRejectTheAttempt() {
        for phase in [GapPhase.descent, .ascent] {
            let result = runWithGap(0.3, at: phase)
            XCTAssertEqual(result.reps, 0, "A gap during \(phase) does not count.")
            XCTAssertEqual(result.rejections.count, 1, "A gap during \(phase) is reported.")
            XCTAssertEqual(result.lockedAtRecovery, false, "A gap during \(phase) clears the reference.")
        }
    }

    func testBottomGapRejectsMovedWristsAndRulersThenCountsTheNextCleanRep() {
        let ruler = ExerciseDemoFigureView.upperArm + ExerciseDemoFigureView.forearm
        let movedWrists = runWithGap(0.3, at: .bottom,
                                     translation: CGPoint(x: ruler * 0.3, y: 0), followingCleanRep: true)
        XCTAssertEqual(movedWrists.rejections.count, 1)
        XCTAssertEqual(movedWrists.lockedAtRecovery, false)
        XCTAssertEqual(movedWrists.reps, 1, "A clean rep counts after translated hands reacquire the start.")

        let movedRuler = runWithGap(0.3, at: .bottom, scale: 0.7, followingCleanRep: true)
        XCTAssertEqual(movedRuler.rejections.count, 1)
        XCTAssertEqual(movedRuler.lockedAtRecovery, false)
        XCTAssertEqual(movedRuler.reps, 1, "A clean rep counts after a scaled ruler reacquires the start.")
    }

    func testBottomGapChecksBothSidesOfWristAndRulerStabilityLimits() {
        let ruler = ExerciseDemoFigureView.upperArm + ExerciseDemoFigureView.forearm
        for (shift, shouldBridge) in [(CGFloat(0.14), true), (0.16, false)] {
            let result = runWithGap(0.3, at: .bottom,
                                    translation: CGPoint(x: ruler * shift, y: 0))
            XCTAssertEqual(result.lockedAtRecovery, shouldBridge, "Wrist shift \(shift) of the ruler.")
        }
        for (scale, shouldBridge) in [(CGFloat(0.82), true), (0.78, false)] {
            let result = runWithGap(0.3, at: .bottom, scale: scale)
            XCTAssertEqual(result.lockedAtRecovery, shouldBridge, "Ruler scale \(scale).")
        }
    }

    func testEightCleanPushUpsStillCountEight() {
        XCTAssertEqual(run(motion, loops: 8).reps, 8)
    }

    @MainActor
    func testPlantedHandsAtBottomEdgeStillCountRep() {
        let estimated = runOffscreen(completeEdges: true)
        XCTAssertEqual(estimated, 1)
        XCTAssertEqual(runOffscreen(completeEdges: false), 0)
    }

    // MARK: - Face-down bottoms

    func testAFaceDownHoldWithFaintShouldersCountsOnce() {
        let result = runFaceDownHold()
        XCTAssertEqual(result.reps, 1)
        XCTAssertTrue(result.rejections.isEmpty, "\(result.rejections)")
    }

    func testAFaceDownHoldNeedsEveryElbowAndWristConfident() {
        for joint in [LandmarkType.leftElbow, .rightElbow, .leftWrist, .rightWrist] {
            for (confidence, reps) in [(0.6, 1), (0.59, 0)] {
                let result = runFaceDownHold(confidences: [joint: confidence])
                XCTAssertEqual(result.reps, reps, "\(joint.rawValue) at \(confidence)")
                XCTAssertEqual(result.rejections.count, 1 - reps, "\(joint.rawValue) at \(confidence)")
            }
        }
    }

    func testFaintShouldersBelowTheDropFloorAreStillLost() {
        for (confidence, reps) in [(0.3, 1), (0.29, 0)] {
            let result = runFaceDownHold(shoulderConfidence: confidence)
            XCTAssertEqual(result.reps, reps, "shoulders at \(confidence)")
            XCTAssertEqual(result.rejections.count, 1 - reps, "shoulders at \(confidence)")
        }
    }

    func testFaintShouldersThatJumpSidewaysAreNotUsed() {
        let ruler = ExerciseDemoFigureView.upperArm + ExerciseDemoFigureView.forearm
        // From the last confident shoulder, partway down, these land about 0.18 and 0.38 arm lengths out.
        for (shift, reps) in [(CGFloat(0.2), 1), (0.4, 0)] {
            let result = runFaceDownHold(shoulderShift: shift * ruler)
            XCTAssertEqual(result.reps, reps, "shoulders moved out \(shift) arm lengths")
            XCTAssertEqual(result.rejections.count, 1 - reps, "shoulders moved out \(shift) arm lengths")
        }
    }

    func testAFaceDownHoldStillBridgesAShortBottomDropout() {
        let result = runFaceDownHold(dropout: 20..<25)
        XCTAssertEqual(result.reps, 1)
        XCTAssertTrue(result.rejections.isEmpty, "\(result.rejections)")
        XCTAssertEqual(result.bridgedBottomGaps.count, 1)
    }

    func testFaintShouldersCountThroughAFaceDownLockout() {
        // Straight arms a little below Up while lowering don't lower the ceiling, so the faint press reaches Up and
        // confirms it before the face comes back.
        let result = runFaceDownHold(faintLockout: 0.5)
        XCTAssertEqual(result.reps, 1)
        XCTAssertTrue(result.rejections.isEmpty, "\(result.rejections)")
    }

    func testEightFaceDownPushUpsCountEight() {
        let result = runFaceDownHold(seconds: 1, reps: 8)
        XCTAssertEqual(result.reps, 8)
        XCTAssertTrue(result.rejections.isEmpty, "\(result.rejections)")
    }

    func testSupportedShouldersCheckBothSidesOfEachLimit() {
        let both: Set<LandmarkType> = [.leftShoulder, .rightShoulder]
        let rightOnly: Set<LandmarkType> = [.rightShoulder]
        let ruler: CGFloat = 400
        let bottom: [LandmarkType: CGPoint] = [.leftShoulder: CGPoint(x: 600, y: 1250),
                                               .rightShoulder: CGPoint(x: 400, y: 1250)]
        func movingLeft(to point: CGPoint) -> [LandmarkType: CGPoint] {
            var moved = bottom
            moved[.leftShoulder] = point
            return moved
        }
        /// The faint shoulders a fresh rule accepts `gap` seconds after one confident Up frame.
        func accepted(_ moved: [LandmarkType: CGPoint], _ confidences: [LandmarkType: Double],
                      after gap: TimeInterval = 0.1) -> Set<LandmarkType> {
            var shoulders = SupportedShoulders(rule: PushUpConfiguration.standard.supportedShoulders, minimumConfidence: 0.4)
            _ = shoulders.update(Self.armsFrame(at: 0))
            return shoulders.update(Self.armsFrame(moved, confidences: confidences, at: gap))
        }

        XCTAssertEqual(accepted(bottom, Self.faint(shoulders: 0.3)), both)
        XCTAssertEqual(accepted(bottom, Self.faint(shoulders: 0.399)), both)
        XCTAssertEqual(accepted(bottom, Self.faint(shoulders: 0.299)), [])
        XCTAssertEqual(accepted(bottom, Self.faint(shoulders: 0.4)), [], "A confident shoulder needs no support.")

        for joint in [LandmarkType.leftElbow, .rightElbow, .leftWrist, .rightWrist] {
            XCTAssertEqual(accepted(bottom, Self.faint(joint, at: 0.6)), both, joint.rawValue)
            XCTAssertEqual(accepted(bottom, Self.faint(joint, at: 0.599)), [], joint.rawValue)
        }

        for direction in [CGFloat(1), -1] {
            let cases: [(CGFloat, Set<LandmarkType>)] = [(0.299, both), (0.301, rightOnly)]
            for (drift, expected) in cases {
                let moved = movingLeft(to: CGPoint(x: 600 + direction * drift * ruler, y: 1250))
                XCTAssertEqual(accepted(moved, Self.faint()), expected, "sideways \(direction * drift) arm lengths")
            }
        }

        // Between the Up height and the wrist.
        let heights: [(CGFloat, Set<LandmarkType>)] = [(1000, both), (999, rightOnly), (1400, both), (1401, rightOnly)]
        for (y, expected) in heights {
            XCTAssertEqual(accepted(movingLeft(to: CGPoint(x: 600, y: y)), Self.faint()), expected, "left shoulder y \(y)")
        }

        // The last confident shoulder is kept as long as a bottom gap.
        XCTAssertEqual(accepted(bottom, Self.faint(), after: 0.8), both)
        XCTAssertEqual(accepted(bottom, Self.faint(), after: 0.81), [])
    }

    func testSupportedShouldersFollowOnlyConfidentShoulders() {
        let rule = PushUpConfiguration.standard.supportedShoulders
        func left(_ x: CGFloat, _ y: CGFloat) -> [LandmarkType: CGPoint] { [.leftShoulder: CGPoint(x: x, y: y)] }

        // Faint shoulders keep the reference alive past the gap limit but never move it: each step stays within
        // 0.3 arm lengths of the one before, yet the last is 0.4 from the confident Up shoulder.
        var drifting = SupportedShoulders(rule: rule, minimumConfidence: 0.4)
        _ = drifting.update(Self.armsFrame(at: 0))
        XCTAssertTrue(drifting.update(Self.armsFrame(left(680, 1250), confidences: Self.faint(), at: 0.5))
            .contains(.leftShoulder))
        XCTAssertTrue(drifting.update(Self.armsFrame(left(700, 1250), confidences: Self.faint(), at: 1.0))
            .contains(.leftShoulder), "Faint shoulders refresh the reference's lifetime.")
        XCTAssertFalse(drifting.update(Self.armsFrame(left(760, 1250), confidences: Self.faint(), at: 1.5))
            .contains(.leftShoulder), "Drift is measured from the last confident shoulder.")

        // A confident shoulder mid-descent (elbow about 135°) becomes the sideways reference, while the ceiling stays
        // at the straight-arm Up shoulder.
        var descending = SupportedShoulders(rule: rule, minimumConfidence: 0.4)
        _ = descending.update(Self.armsFrame(at: 0))
        _ = descending.update(Self.armsFrame(left(700, 1100), at: 0.1))
        XCTAssertTrue(descending.update(Self.armsFrame(left(780, 1050), confidences: Self.faint(), at: 0.2))
            .contains(.leftShoulder))
        XCTAssertFalse(descending.update(Self.armsFrame(left(700, 999), confidences: Self.faint(), at: 0.3))
            .contains(.leftShoulder))

        var reset = SupportedShoulders(rule: rule, minimumConfidence: 0.4)
        _ = reset.update(Self.armsFrame(at: 0))
        reset.reset()
        XCTAssertEqual(reset.update(Self.armsFrame(left(600, 1250), confidences: Self.faint(), at: 0.1)), [])

        var neverConfident = SupportedShoulders(rule: rule, minimumConfidence: 0.4)
        XCTAssertEqual(neverConfident.update(Self.armsFrame(left(600, 1250), confidences: Self.faint(), at: 0)), [])

        var withoutRule = SupportedShoulders(rule: nil, minimumConfidence: 0.4)
        _ = withoutRule.update(Self.armsFrame(at: 0))
        XCTAssertEqual(withoutRule.update(Self.armsFrame(left(600, 1250), confidences: Self.faint(), at: 0.1)), [])
    }

    func testASupportFloorAtTheUsualMinimumTurnsTheRuleOff() {
        var configuration = PushUpConfiguration()
        configuration.supportedShoulderConfidence = 0.399
        XCTAssertEqual(configuration.supportedShoulders?.minimumConfidence, 0.399)
        configuration.supportedShoulderConfidence = 0.4
        XCTAssertNil(configuration.supportedShoulders)
        XCTAssertNil(PushUpExercise.definition(configuration: configuration).supportedShoulders)
    }

    func testSupportedShouldersTakeTheCeilingFromTheLatestStraightArmRun() {
        let rule = PushUpConfiguration.standard.supportedShoulders
        let both: Set<LandmarkType> = [.leftShoulder, .rightShoulder]
        let rightOnly: Set<LandmarkType> = [.rightShoulder]

        // Standing (400 px higher) or kneeling (150 px higher) with straight arms, then a bend and the plank Up: a
        // faint shoulder between the two heights is above the plank Up, so it isn't accepted. Without the bend the
        // straight-arm run goes on, and its highest shoulder stays the ceiling.
        let aboveUp: [LandmarkType: CGPoint] = [.leftShoulder: CGPoint(x: 600, y: 900),
                                                .rightShoulder: CGPoint(x: 400, y: 1250)]
        for lift in [CGFloat(400), 150] {
            for (bends, expected) in [(true, rightOnly), (false, both)] {
                var shoulders = SupportedShoulders(rule: rule, minimumConfidence: 0.4)
                _ = shoulders.update(Self.armsFrame(Self.upArms.mapValues { CGPoint(x: $0.x, y: $0.y - lift) }, at: 0))
                if bends { _ = shoulders.update(Self.armsFrame(Self.elbows(at: 120), at: 0.1)) }
                _ = shoulders.update(Self.armsFrame(at: 0.2))
                XCTAssertEqual(shoulders.update(Self.armsFrame(aboveUp, confidences: Self.faint(), at: 0.3)), expected,
                               "An earlier shoulder \(lift) px higher, bend between: \(bends)")
                XCTAssertEqual(shoulders.update(Self.armsFrame([.leftShoulder: CGPoint(x: 600, y: 1000)],
                                                               confidences: Self.faint(), at: 0.4)), both)
            }
        }

        // Straight arms lowering from Up (elbows still at 150.1°, shoulders near y 1027) keep the Up ceiling, so a
        // face-down press can reach Up again with faint shoulders.
        let belowUp: [LandmarkType: CGPoint] = [.leftShoulder: CGPoint(x: 650, y: 1010),
                                                .rightShoulder: CGPoint(x: 400, y: 1250)]
        var lowering = SupportedShoulders(rule: rule, minimumConfidence: 0.4)
        _ = lowering.update(Self.armsFrame(at: 0))
        _ = lowering.update(Self.armsFrame(Self.elbows(at: 150.1), at: 0.1))
        XCTAssertEqual(lowering.update(Self.armsFrame(belowUp, confidences: Self.faint(), at: 0.2)), both)
        XCTAssertEqual(lowering.update(Self.armsFrame(Self.upArms, confidences: Self.faint(), at: 0.3)), both,
                       "A faint shoulder back at Up is accepted.")

        // After a bend, the first straight arm (elbow at least 150°) starts a new run, here at about y 1027. A
        // higher straight arm later in the run raises the ceiling again.
        for (angle, expected) in [(150.1, rightOnly), (149.9, both)] {
            var shoulders = SupportedShoulders(rule: rule, minimumConfidence: 0.4)
            _ = shoulders.update(Self.armsFrame(at: 0))
            _ = shoulders.update(Self.armsFrame(Self.elbows(at: 120), at: 0.1))
            _ = shoulders.update(Self.armsFrame(Self.elbows(at: angle), at: 0.2))
            XCTAssertEqual(shoulders.update(Self.armsFrame(belowUp, confidences: Self.faint(), at: 0.3)), expected,
                           "elbows at \(angle)° after a bend")
        }
        var raised = SupportedShoulders(rule: rule, minimumConfidence: 0.4)
        _ = raised.update(Self.armsFrame(at: 0))
        _ = raised.update(Self.armsFrame(Self.elbows(at: 120), at: 0.1))
        _ = raised.update(Self.armsFrame(Self.elbows(at: 150.1), at: 0.2))
        _ = raised.update(Self.armsFrame(at: 0.3))
        XCTAssertEqual(raised.update(Self.armsFrame(belowUp, confidences: Self.faint(), at: 0.4)), both)
    }

    func testABentArmInheritsOnlyALiveCeiling() {
        let rule = PushUpConfiguration.standard.supportedShoulders
        let both: Set<LandmarkType> = [.leftShoulder, .rightShoulder]
        let bent = Self.elbows(at: 120)
        // A confident bent arm keeps the Up ceiling only while that side's reference is live (0.8 s).
        for (gap, expected) in [(0.8, both), (0.81, Set<LandmarkType>())] {
            var shoulders = SupportedShoulders(rule: rule, minimumConfidence: 0.4)
            _ = shoulders.update(Self.armsFrame(at: 0))
            _ = shoulders.update(Self.armsFrame(bent, at: gap))
            XCTAssertEqual(shoulders.update(Self.armsFrame(bent, confidences: Self.faint(), at: gap + 0.1)), expected,
                           "a bent arm \(gap) s after Up")
        }
    }

    func testEstimatedElbowsAndWristsNeitherSupportNorRefresh() {
        let rule = PushUpConfiguration.standard.supportedShoulders
        let both: Set<LandmarkType> = [.leftShoulder, .rightShoulder]
        let bottom: [LandmarkType: CGPoint] = [.leftShoulder: CGPoint(x: 600, y: 1250),
                                               .rightShoulder: CGPoint(x: 400, y: 1250)]
        for joint in [LandmarkType.leftElbow, .rightElbow, .leftWrist, .rightWrist] {
            let cases: [(Set<LandmarkType>, Set<LandmarkType>)] = [([joint], []), ([], both)]
            for (estimated, expected) in cases {
                var shoulders = SupportedShoulders(rule: rule, minimumConfidence: 0.4)
                _ = shoulders.update(Self.armsFrame(at: 0))
                let frame = Self.armsFrame(bottom, confidences: Self.faint(joint, at: 0.8), estimated: estimated, at: 0.1)
                XCTAssertEqual(shoulders.update(frame), expected, "\(joint.rawValue) at 0.8, estimated: \(!estimated.isEmpty)")
            }
        }

        // A confident arm with an estimated wrist doesn't refresh its side, so that side expires 0.8 s after Up.
        var shoulders = SupportedShoulders(rule: rule, minimumConfidence: 0.4)
        _ = shoulders.update(Self.armsFrame(at: 0))
        _ = shoulders.update(Self.armsFrame(estimated: [.leftWrist], at: 0.5))
        XCTAssertEqual(shoulders.update(Self.armsFrame(bottom, confidences: Self.faint(), at: 0.9)), [.rightShoulder])
    }

    // MARK: - Helpers

    /// Up, then each pose in turn (with 0.3 s holds), then up.
    private func variant(_ poses: [ArmAngles]) -> ArmMotion {
        var keyframes = [ArmKeyframe(angles: motion.startAngles, moveDuration: 0, holdDuration: 1.0, stepIndex: 0)]
        for pose in poses { keyframes.append(ArmKeyframe(angles: pose, moveDuration: 1.2, holdDuration: 0.3, stepIndex: 1)) }
        keyframes.append(ArmKeyframe(angles: motion.startAngles, moveDuration: 1.0, holdDuration: 0, stepIndex: 2))
        return ArmMotion(keyframes: keyframes, holdsDumbbells: false)
    }

    private struct Run {
        var reps = 0
        var forms: [RepForm] = []
        var rejections: [RepRejection] = []
        var bridgedBottomGaps: [BridgedBottomGap] = []
        var lockedAtRecovery: Bool?
    }

    private enum GapPhase: Equatable {
        case bottom
        case descent
        case ascent
    }

    /// Samples `motion` at 10 Hz for three loops on the floor-view figure, with hands planted and the
    /// shoulders placed by the arm pose, at the given scale and arm proportions.
    private func run(_ motion: ArmMotion, scale: CGFloat = 1, upperArm: CGFloat = 1, forearm: CGFloat = 1,
                     mirrored: Bool = false, loops: Int = 3) -> Run {
        let analyzer = PushUpAnalyzer(epoch: 1)
        var result = Run()
        for index in 0..<(Int(motion.duration * 10) * loops) {
            let time = Double(index) / 10
            let angles = motion.sample(at: time).angles
            var joints: [LandmarkType: CGPoint] = [:]
            for side in BodySide.allCases {
                guard let hand = ExerciseDemoFigureView.floorHands[side] else { continue }
                let arm = ArmMotion.place(shoulder: .zero, outward: side == .left ? 1 : -1,
                                          upperArm: ExerciseDemoFigureView.upperArm * upperArm,
                                          forearm: ExerciseDemoFigureView.forearm * forearm, angles: angles)
                let shoulder = CGPoint(x: hand.x - arm.wrist.x, y: hand.y - arm.wrist.y)
                joints[side.shoulder] = shoulder
                joints[side.elbow] = CGPoint(x: shoulder.x + arm.elbow.x, y: shoulder.y + arm.elbow.y)
                joints[side.wrist] = hand
            }
            let landmarks = Dictionary(uniqueKeysWithValues: joints.map { type, point in
                let x = mirrored ? 300 - point.x : point.x
                return (type, Landmark(type: type, normalizedLocation: .zero,
                                       imageLocation: CGPoint(x: x * scale + 300, y: point.y * scale + 200), confidence: 0.9))
            })
            let analysis = analyzer.process(PoseFrame(pose: BodyPose(landmarks: landmarks, imageWidth: 1080, imageHeight: 1920),
                                                      timestamp: time), counting: true)
            result.reps += analysis.repEvents.count
            result.forms += analysis.repForms
            result.bridgedBottomGaps += analysis.bridgedBottomGaps
        }
        return result
    }

    /// Each rep at 10 Hz: Up, a confident descent, then a face-down Down hold of `hold` seconds and the first half of
    /// the press with faint shoulders, then Up. Face-down frames use the given confidences and shoulder shift, and
    /// hold frames whose index is in `dropout` lose the shoulders entirely. With a `faintLockout`, the descent opens
    /// with two confident straight-arm frames a little below Up (elbows at 152°), and the faint shoulders go on
    /// through Up for that long.
    private func runFaceDownHold(seconds hold: TimeInterval = 5, shoulderConfidence: Double = 0.33,
                                 confidences: [LandmarkType: Double] = [:], shoulderShift: CGFloat = 0,
                                 dropout: Range<Int> = 0..<0, faintLockout: TimeInterval = 0, reps: Int = 1) -> Run {
        let analyzer = PushUpAnalyzer(epoch: 3)
        var result = Run()
        let up = motion.sample(at: 0).angles
        let nearUp = ArmAngles(upperArmElevation: -76, forearmElevation: -104)
        let middle = motion.sample(at: 1.75).angles
        let down = motion.sample(at: 2.5).angles
        let lockoutFrames = Int((faintLockout * 10).rounded())
        var sample = 0
        func feed(_ angles: ArmAngles, faceDown: Bool = false, shoulders: Double? = nil) {
            let time = Double(sample) / 10
            sample += 1
            guard faceDown else {
                _ = process(angles, at: time, analyzer: analyzer, result: &result)
                return
            }
            _ = process(angles, at: time, analyzer: analyzer, result: &result,
                        shoulderConfidence: shoulders ?? shoulderConfidence, armConfidence: 0.75,
                        confidences: confidences, shoulderShift: shoulderShift)
        }
        for _ in 0..<reps {
            for _ in 0..<5 { feed(up) }
            if lockoutFrames > 0 { for _ in 0..<2 { feed(nearUp) } }
            for _ in 0..<2 { feed(middle) }
            for index in 0..<Int((hold * 10).rounded()) {
                feed(down, faceDown: true, shoulders: dropout.contains(index) ? 0.2 : nil)
            }
            for _ in 0..<2 { feed(middle, faceDown: true) }
            for _ in 0..<lockoutFrames { feed(up, faceDown: true) }
            for _ in 0..<3 { feed(up) }
        }
        return result
    }

    /// Straight 400 px arms at Up, shoulders at y 1000 and hands at y 1400.
    private static let upArms: [LandmarkType: CGPoint] = [
        .leftShoulder: CGPoint(x: 600, y: 1000), .leftElbow: CGPoint(x: 600, y: 1200),
        .leftWrist: CGPoint(x: 600, y: 1400), .rightShoulder: CGPoint(x: 400, y: 1000),
        .rightElbow: CGPoint(x: 400, y: 1200), .rightWrist: CGPoint(x: 400, y: 1400)
    ]

    /// Shoulders that bend both `upArms` elbows to `angle` degrees, swinging each upper arm outward.
    private static func elbows(at angle: Double) -> [LandmarkType: CGPoint] {
        let radians = angle * .pi / 180
        let outward = 200 * CGFloat(sin(radians))
        let y = 1200 + 200 * CGFloat(cos(radians))
        return [.leftShoulder: CGPoint(x: 600 + outward, y: y), .rightShoulder: CGPoint(x: 400 - outward, y: y)]
    }

    /// `upArms`, with `moved` relocating joints and `estimated` marking joints placed past the frame edge.
    private static func armsFrame(_ moved: [LandmarkType: CGPoint] = [:], confidences: [LandmarkType: Double] = [:],
                                  estimated: Set<LandmarkType> = [], at time: TimeInterval) -> PoseFrame {
        let landmarks = Dictionary(uniqueKeysWithValues: upArms.map { type, point in
            (type, Landmark(type: type, normalizedLocation: .zero, imageLocation: moved[type] ?? point,
                            confidence: confidences[type] ?? 0.9))
        })
        var frame = PoseFrame(pose: BodyPose(landmarks: landmarks, imageWidth: 1080, imageHeight: 1920), timestamp: time)
        frame.estimatedJoints = estimated
        return frame
    }

    /// Face-down confidences: faint shoulders and clearly seen arms, with `joint` at `confidence` when given.
    private static func faint(shoulders: Double = 0.33, _ joint: LandmarkType? = nil,
                              at confidence: Double = 0.75) -> [LandmarkType: Double] {
        var confidences: [LandmarkType: Double] = [.leftShoulder: shoulders, .rightShoulder: shoulders,
                                                   .leftElbow: 0.75, .rightElbow: 0.75,
                                                   .leftWrist: 0.75, .rightWrist: 0.75]
        if let joint { confidences[joint] = confidence }
        return confidences
    }

    private func runWithGap(_ gap: TimeInterval, at phase: GapPhase, translation: CGPoint = .zero,
                            scale: CGFloat = 1, followingCleanRep: Bool = false) -> Run {
        let analyzer = PushUpAnalyzer(epoch: 2)
        var result = Run()
        let up = motion.sample(at: 0).angles
        let middle = motion.sample(at: 1.75).angles
        let down = motion.sample(at: 2.5).angles
        func feed(_ angles: ArmAngles, _ time: TimeInterval) {
            _ = process(angles, at: time, analyzer: analyzer, result: &result)
        }
        func feedTransformed(_ angles: ArmAngles, _ time: TimeInterval, translation: CGPoint, scale: CGFloat) {
            _ = process(angles, at: time, analyzer: analyzer, result: &result,
                        translation: translation, scale: scale)
        }

        feed(up, 0)
        feed(up, 0.1)
        let gapStart: TimeInterval
        let beforeGap: ArmAngles
        switch phase {
        case .bottom:
            feed(middle, 0.2)
            feed(down, 0.3)
            gapStart = 0.3
            beforeGap = down
        case .descent:
            feed(middle, 0.2)
            gapStart = 0.2
            beforeGap = middle
        case .ascent:
            feed(middle, 0.2)
            feed(down, 0.3)
            feed(down, 0.4)
            feed(middle, 0.5)
            gapStart = 0.5
            beforeGap = middle
        }

        let resume = gapStart + gap
        var missing = gapStart + 0.1
        while missing < resume - 0.000_001 {
            _ = process(beforeGap, at: missing, analyzer: analyzer, result: &result,
                        shoulderConfidence: 0.2, counting: false)
            missing += 0.1
        }
        let recovery = process(phase == .bottom ? down : middle, at: resume, analyzer: analyzer, result: &result,
                              translation: translation, scale: scale)
        result.lockedAtRecovery = recovery.thresholds.values.contains(where: \.isLocked)

        switch phase {
        case .bottom:
            feedTransformed(down, resume + 0.1, translation: translation, scale: scale)
            feedTransformed(middle, resume + 0.2, translation: translation, scale: scale)
            feedTransformed(up, resume + 0.3, translation: translation, scale: scale)
            feedTransformed(up, resume + 0.4, translation: translation, scale: scale)
            if followingCleanRep {
                feedTransformed(up, resume + 0.5, translation: translation, scale: scale)
                feedTransformed(up, resume + 0.6, translation: translation, scale: scale)
                feedTransformed(middle, resume + 0.7, translation: translation, scale: scale)
                feedTransformed(middle, resume + 0.8, translation: translation, scale: scale)
                feedTransformed(down, resume + 0.9, translation: translation, scale: scale)
                feedTransformed(down, resume + 1.0, translation: translation, scale: scale)
                feedTransformed(middle, resume + 1.1, translation: translation, scale: scale)
                feedTransformed(middle, resume + 1.2, translation: translation, scale: scale)
                feedTransformed(middle, resume + 1.3, translation: translation, scale: scale)
                feedTransformed(up, resume + 1.4, translation: translation, scale: scale)
                feedTransformed(up, resume + 1.5, translation: translation, scale: scale)
            }
        case .descent:
            feed(middle, resume + 0.1)
            feed(down, resume + 0.2)
            feed(down, resume + 0.3)
            feed(middle, resume + 0.4)
            feed(up, resume + 0.5)
            feed(up, resume + 0.6)
        case .ascent:
            feed(up, resume + 0.1)
            feed(up, resume + 0.2)
        }
        return result
    }

    private func process(_ angles: ArmAngles, at time: TimeInterval, analyzer: PushUpAnalyzer, result: inout Run,
                         shoulderConfidence: Double = 0.9, armConfidence: Double = 0.9,
                         confidences: [LandmarkType: Double] = [:], shoulderShift: CGFloat = 0,
                         translation: CGPoint = .zero, scale: CGFloat = 1, counting: Bool = true) -> ExerciseAnalysis {
        let analysis = analyzer.process(pushUpFrame(angles, at: time, shoulderConfidence: shoulderConfidence,
                                                    armConfidence: armConfidence, confidences: confidences,
                                                    shoulderShift: shoulderShift, translation: translation,
                                                    scale: scale), counting: counting)
        result.reps += analysis.repEvents.count
        result.forms += analysis.repForms
        result.rejections += analysis.rejections
        result.bridgedBottomGaps += analysis.bridgedBottomGaps
        return analysis
    }

    /// `confidences` overrides single joints; `shoulderShift` moves each shoulder outward by that many pixels.
    private func pushUpFrame(_ angles: ArmAngles, at time: TimeInterval, shoulderConfidence: Double = 0.9,
                             armConfidence: Double = 0.9, confidences: [LandmarkType: Double] = [:],
                             shoulderShift: CGFloat = 0, translation: CGPoint = .zero, scale: CGFloat = 1) -> PoseFrame {
        var joints: [LandmarkType: (CGPoint, Double)] = [:]
        for side in BodySide.allCases {
            guard let hand = ExerciseDemoFigureView.floorHands[side] else { continue }
            let outward: CGFloat = side == .left ? 1 : -1
            let arm = ArmMotion.place(shoulder: .zero, outward: outward,
                                      upperArm: ExerciseDemoFigureView.upperArm,
                                      forearm: ExerciseDemoFigureView.forearm, angles: angles)
            let shoulder = CGPoint(x: hand.x - arm.wrist.x, y: hand.y - arm.wrist.y)
            let elbow = CGPoint(x: shoulder.x + arm.elbow.x, y: shoulder.y + arm.elbow.y)
            func point(_ location: CGPoint) -> CGPoint {
                CGPoint(x: (location.x - hand.x) * scale + hand.x + translation.x + 300,
                        y: (location.y - hand.y) * scale + hand.y + translation.y + 200)
            }
            let shifted = CGPoint(x: point(shoulder).x + outward * shoulderShift, y: point(shoulder).y)
            joints[side.shoulder] = (shifted, confidences[side.shoulder] ?? shoulderConfidence)
            joints[side.elbow] = (point(elbow), confidences[side.elbow] ?? armConfidence)
            joints[side.wrist] = (point(hand), confidences[side.wrist] ?? armConfidence)
        }
        let landmarks = Dictionary(uniqueKeysWithValues: joints.map { type, value in
            (type, Landmark(type: type, normalizedLocation: .zero, imageLocation: value.0,
                            confidence: value.1))
        })
        return PoseFrame(pose: BodyPose(landmarks: landmarks, imageWidth: 1080, imageHeight: 1920), timestamp: time)
    }

    @MainActor
    private func runOffscreen(completeEdges: Bool) -> Int {
        let exercise = PushUpExercise.definition()
        let motion = exercise.guide.motion
        let analyzer = exercise.makeAnalyzer(1)
        var estimator = OffscreenJointEstimator(joints: exercise.focusJoints, plantedJoints: exercise.plantedJoints)
        var reps = 0
        for index in 0...Int(motion.duration * 10) {
            let time = Double(index) / 10
            let angles = motion.sample(at: time).angles
            var joints: [LandmarkType: CGPoint] = [:]
            for side in BodySide.allCases {
                guard let hand = ExerciseDemoFigureView.floorHands[side] else { continue }
                let arm = ArmMotion.place(shoulder: .zero, outward: side == .left ? 1 : -1,
                                          upperArm: ExerciseDemoFigureView.upperArm,
                                          forearm: ExerciseDemoFigureView.forearm, angles: angles)
                let shoulder = CGPoint(x: hand.x - arm.wrist.x, y: hand.y - arm.wrist.y)
                joints[side.shoulder] = shoulder
                joints[side.elbow] = CGPoint(x: shoulder.x + arm.elbow.x, y: shoulder.y + arm.elbow.y)
                joints[side.wrist] = hand
            }
            let landmarks = Dictionary(uniqueKeysWithValues: joints.compactMap { type, point -> (LandmarkType, Landmark)? in
                if [.leftWrist, .rightWrist].contains(type), (2.4...3.8).contains(time) { return nil }
                let pixel = CGPoint(x: point.x + 300, y: point.y + 1490)
                return (type, Landmark(type: type,
                                       normalizedLocation: CoordinateConverter.imagePixelToNormalized(
                                        pixel: pixel, imageWidth: 1080, imageHeight: 1920),
                                       imageLocation: pixel,
                                       confidence: 0.9))
            })
            let raw = PoseFrame(pose: BodyPose(landmarks: landmarks, imageWidth: 1080, imageHeight: 1920), timestamp: time)
            let completed = completeEdges ? estimator.complete(raw) : raw
            reps += analyzer.process(completed, counting: true).repEvents.count
        }
        return reps
    }

    // MARK: - Phone distance

    func testAPhoneTooCloseAsksToMoveItFartherWithoutBlockingTracking() {
        let pushUp = PushUpExercise.definition()
        var framing = Self.framing(for: pushUp)
        // A shoulder span over the setup limit gives distance guidance.
        var status = framing.evaluate(Self.plank(shoulderSpan: 0.25, at: 0))
        XCTAssertEqual(status.guidance, .movePhoneFartherFloor)
        status = framing.evaluate(Self.plank(shoulderSpan: 0.25, at: 0.7))
        XCTAssertTrue(status.isReliable, "Too close holds setup but never stops counting mid-set.")
        XCTAssertEqual(status.guidance, .movePhoneFartherFloor)
        XCTAssertEqual(FramingGuidance.movePhoneFartherFloor.spokenText,
                       "Move the phone farther from your hands, so you stay in view at the bottom.")
    }

    func testAPhoneFarEnoughAwayGivesNoDistanceGuidance() {
        var framing = Self.framing(for: PushUpExercise.definition())
        XCTAssertNil(framing.evaluate(Self.plank(shoulderSpan: 0.18, at: 0)).guidance)
    }

    func testTheDistanceWarningClearsOnlyWellBelowTheLimit() {
        var framing = Self.framing(for: PushUpExercise.definition())
        let spans: [(CGFloat, FramingGuidance?)] = [(0.229, nil), (0.231, .movePhoneFartherFloor),
                                                     (0.211, .movePhoneFartherFloor), (0.209, nil),
                                                     (0.211, nil), (0.231, .movePhoneFartherFloor)]
        for (index, (span, expected)) in spans.enumerated() {
            XCTAssertEqual(framing.evaluate(Self.plank(shoulderSpan: span, at: Double(index) / 10)).guidance, expected,
                           "span \(span)")
        }
    }

    func testWorkingLikeSetupPassesShoulderAndWristLimits() {
        var framing = Self.framing(for: PushUpExercise.definition())
        let status = framing.evaluate(Self.plank(shoulderSpan: 0.19, wristHeightFraction: 0.56, at: 0))

        XCTAssertNil(status.guidance)
    }

    func testWristRoomIsJudgedByTheLowerWrist() {
        // Push-ups set no wrist limit, so the generic check is exercised with an explicit 0.64. Only the lower wrist is
        // past the limit; the two wrists' average (0.63) is inside it.
        let wrists: [(left: CGFloat, right: CGFloat)] = [(0.56, 0.70), (0.70, 0.56)]
        for (left, right) in wrists {
            var framing = Self.framing(for: PushUpExercise.definition(), wristLimit: 0.64)
            let status = framing.evaluate(Self.plank(shoulderSpan: 0.19, wristHeightFraction: left,
                                                     rightWristHeightFraction: right, at: 0))
            XCTAssertEqual(status.guidance, .movePhoneFartherFloor, "left wrist \(left), right wrist \(right)")
        }
    }

    func testHandsMustStayHighEnoughAndWristGuidanceUsesHysteresis() {
        var framing = Self.framing(for: PushUpExercise.definition(), wristLimit: 0.64)
        let wristHeights: [(CGFloat, FramingGuidance?)] = [
            (0.639, nil), (0.641, .movePhoneFartherFloor), (0.73, .movePhoneFartherFloor),
            (0.63, .movePhoneFartherFloor),
            (0.621, .movePhoneFartherFloor), (0.619, nil), (0.621, nil), (0.641, .movePhoneFartherFloor)
        ]

        for (index, (height, expected)) in wristHeights.enumerated() {
            let status = framing.evaluate(Self.plank(shoulderSpan: 0.18, wristHeightFraction: height,
                                                     at: Double(index) / 10))
            XCTAssertEqual(status.guidance, expected, "wrist height \(height)")
        }
    }

    func testOtherExercisesIgnoreShoulderSpan() {
        let squat = AirSquatExercise.definition()
        XCTAssertNil(squat.maximumShoulderSpan)
        XCTAssertNil(squat.maximumWristHeightFraction)
        XCTAssertEqual(PushUpExercise.definition().maximumShoulderSpan, 0.23)
        XCTAssertNil(PushUpExercise.definition().maximumWristHeightFraction)
    }

    func testLowHandsDoNotHoldPushUpOrOtherFraming() {
        // On device the hands sat 0.72-0.78 down the frame at every distance, so push-ups set no wrist limit.
        let pose = Self.plank(shoulderSpan: 0.18, wristHeightFraction: 0.73, at: 0)
        var pushUpFraming = Self.framing(for: PushUpExercise.definition())
        var shoulderPressFraming = Self.framing(for: ShoulderPressExercise.definition())

        XCTAssertNil(pushUpFraming.evaluate(pose).guidance)
        XCTAssertNil(shoulderPressFraming.evaluate(pose).guidance)
    }

    // MARK: - Face-down framing

    func testPushUpFramingStaysReliableThroughAFaceDownHold() {
        for (shoulders, arms) in [(0.33, 0.75), (0.3, 0.6)] {
            let statuses = faceDownFramingStatuses(for: PushUpExercise.definition(), shoulderConfidence: shoulders,
                                                   armConfidence: arms)
            XCTAssertTrue(statuses.dropFirst(7).allSatisfy { $0.isReliable && $0.guidance == nil },
                          "shoulders \(shoulders), arms \(arms): \(statuses)")
        }
    }

    func testFaceDownFramingIsLostWithUnclearArmsOrShouldersBelowTheFloor() {
        for (shoulders, arms) in [(0.33, 0.59), (0.29, 0.75)] {
            let statuses = faceDownFramingStatuses(for: PushUpExercise.definition(), shoulderConfidence: shoulders,
                                                   armConfidence: arms)
            XCTAssertEqual(statuses.dropFirst(7).first?.isReliable, true)
            XCTAssertEqual(statuses.last, FramingStatus(isReliable: false, guidance: .stepBackFloor),
                           "shoulders \(shoulders), arms \(arms)")
        }
    }

    func testOtherExercisesKeepTheUsualShoulderConfidence() {
        XCTAssertEqual(ExerciseCatalog.all.filter { $0.supportedShoulders != nil }.map(\.id), [.pushUp])
        let statuses = faceDownFramingStatuses(for: ShoulderPressExercise.definition())
        XCTAssertEqual(statuses.dropFirst(7).first?.isReliable, true)
        XCTAssertEqual(statuses.last?.isReliable, false, "The same faint shoulders still lose shoulder-press framing.")
    }

    /// One framing status per 0.1 s: Up, a confident descent, then a five-second face-down Down hold.
    private func faceDownFramingStatuses(for exercise: ExerciseDefinition, shoulderConfidence: Double = 0.33,
                                         armConfidence: Double = 0.75) -> [FramingStatus] {
        var framing = Self.framing(for: exercise)
        let up = motion.sample(at: 0).angles
        let middle = motion.sample(at: 1.75).angles
        let down = motion.sample(at: 2.5).angles
        let poses = Array(repeating: up, count: 8) + [middle, middle] + Array(repeating: down, count: 50)
        return poses.enumerated().map { index, angles in
            let time = Double(index) / 10
            guard index >= 10 else { return framing.evaluate(pushUpFrame(angles, at: time)) }
            return framing.evaluate(pushUpFrame(angles, at: time, shoulderConfidence: shoulderConfidence,
                                                armConfidence: armConfidence))
        }
    }

    private static func framing(for exercise: ExerciseDefinition, wristLimit: CGFloat? = nil) -> FramingEvaluator {
        FramingEvaluator(requiredJoints: exercise.requiredJoints, anyOfRequiredJoints: exercise.anyOfRequiredJoints,
                         headroomArmLengths: exercise.headroomArmLengths, sideroomArmLengths: exercise.sideroomArmLengths,
                         maximumShoulderSpan: exercise.maximumShoulderSpan,
                         maximumWristHeightFraction: wristLimit ?? exercise.maximumWristHeightFraction,
                         supportedShoulders: exercise.supportedShoulders, cameraView: exercise.cameraView)
    }

    /// A centered top-of-plank pose seen from the floor, straight arms, with the shoulders `shoulderSpan` of the width
    /// apart. The right wrist sits at `rightWristHeightFraction` when given, otherwise level with the left.
    private static func plank(shoulderSpan: CGFloat, wristHeightFraction: CGFloat = 0.56,
                              rightWristHeightFraction: CGFloat? = nil, at time: TimeInterval) -> PoseFrame {
        let width: CGFloat = 1080, height: CGFloat = 1920
        let half = shoulderSpan * width / 2
        let shoulderY = height * 0.41
        let leftWristY = height * wristHeightFraction
        let rightWristY = height * (rightWristHeightFraction ?? wristHeightFraction)
        let points: [LandmarkType: CGPoint] = [
            .leftShoulder: CGPoint(x: 540 + half, y: shoulderY), .rightShoulder: CGPoint(x: 540 - half, y: shoulderY),
            .leftElbow: CGPoint(x: 540 + half, y: (shoulderY + leftWristY) / 2),
            .rightElbow: CGPoint(x: 540 - half, y: (shoulderY + rightWristY) / 2),
            .leftWrist: CGPoint(x: 540 + half, y: leftWristY), .rightWrist: CGPoint(x: 540 - half, y: rightWristY)
        ]
        let landmarks = Dictionary(uniqueKeysWithValues: points.map { type, point in
            (type, Landmark(type: type,
                            normalizedLocation: CoordinateConverter.imagePixelToNormalized(pixel: point, imageWidth: width,
                                                                                         imageHeight: height),
                            imageLocation: point, confidence: 0.9))
        })
        return PoseFrame(pose: BodyPose(landmarks: landmarks, imageWidth: width, imageHeight: height), timestamp: time)
    }
}

// MARK: - Side-on view

/// One side-on pose: how high the shoulder is above the planted hand (in arm lengths), the elbow angle, and how far
/// the hips are off the shoulder–ankle line (positive sags, negative pikes).
private struct SidePose {
    var height: Double
    var elbow: Double
    var bend: Double = 0

    static let up = SidePose(height: 0.97, elbow: 170)
    static let down = SidePose(height: 0.62, elbow: 85)

    func with(bend: Double) -> SidePose { SidePose(height: height, elbow: elbow, bend: bend) }
}

/// Feeds an analyzer one side-on frame every 0.1 s.
private struct SidePlayer {
    let analyzer: ExerciseAnalyzing
    var time: TimeInterval = 0
    var mirrored = false
    var scale: CGFloat = 1
    var shift = CGPoint.zero
    var includesAnkle = true
    var estimated: Set<LandmarkType> = []
    var counting = true
    var current = SidePose.up
    var reps: [RepEvent] = []
    var forms: [RepForm] = []
    var rejections: [RepRejection] = []

    var flags: Set<CoachingCueID> { forms.reduce(into: []) { $0.formUnion($1.flags) } }

    @discardableResult
    mutating func step(_ pose: SidePose) -> ExerciseAnalysis {
        let output = analyzer.process(PushUpAnalyzerTests.sideFrame(pose, at: time, mirrored: mirrored, scale: scale,
                                                                    shift: shift, includesAnkle: includesAnkle,
                                                                    estimated: estimated), counting: counting)
        current = pose
        reps += output.repEvents
        forms += output.repForms
        rejections += output.rejections
        time += 0.1
        return output
    }

    mutating func hold(_ pose: SidePose, _ frames: Int = 4) {
        for _ in 0..<frames { step(pose) }
    }

    /// Moves smoothly to `pose`, then holds it. The body line bends with the movement.
    mutating func move(to pose: SidePose, frames: Int = 6, hold: Int = 4) {
        let from = current
        for index in 1...frames {
            let t = Double(index) / Double(frames)
            step(SidePose(height: from.height + (pose.height - from.height) * t,
                          elbow: from.elbow + (pose.elbow - from.elbow) * t,
                          bend: from.bend + (pose.bend - from.bend) * t))
        }
        self.hold(pose, hold)
    }

    mutating func rep(bottom: SidePose = .down) {
        move(to: bottom)
        move(to: .up)
    }
}

extension PushUpAnalyzerTests {
    private var floorView: ExerciseDefinition { PushUpExercise.definition() }
    private var sideView: ExerciseDefinition { PushUpExercise.definition(view: .side) }

    private func sidePlayer(epoch: Int = 1) -> SidePlayer {
        var player = SidePlayer(analyzer: sideView.makeAnalyzer(epoch))
        player.hold(.up)
        return player
    }

    /// A plank seen from the side, facing larger x unless mirrored. The joints are solved from the pose's own
    /// measurements, so a threshold can be tested on both sides.
    fileprivate static func sideFrame(_ pose: SidePose, at time: TimeInterval, mirrored: Bool, scale: CGFloat,
                                      shift: CGPoint, includesAnkle: Bool,
                                      estimated: Set<LandmarkType>) -> PoseFrame {
        let segment: CGFloat = 66
        let length = segment * 2
        let wrist = CGPoint(x: 260, y: 440)
        let reach = length * CGFloat(sin(pose.elbow * .pi / 360))
        let height = length * CGFloat(pose.height)
        let shoulder = CGPoint(x: wrist.x + max(0, reach * reach - height * height).squareRoot(), y: wrist.y - height)
        // Both arm segments are equal, so the elbow sits square off the middle of shoulder to wrist, toward the feet.
        let middle = ArmGeometry.midpoint(shoulder, wrist)
        let off = max(0, segment * segment - reach * reach / 4).squareRoot()
        let distance = max(ArmGeometry.distance(shoulder, wrist), 1)
        let elbow = CGPoint(x: middle.x - (wrist.y - shoulder.y) / distance * off,
                            y: middle.y + (wrist.x - shoulder.x) / distance * off)
        let ankle = CGPoint(x: 40, y: 440)
        let body = max(ArmGeometry.distance(shoulder, ankle), 1)
        let sag = CGFloat(tan(pose.bend * .pi / 360)) * body / 2
        let hipMiddle = ArmGeometry.midpoint(shoulder, ankle)
        let hip = CGPoint(x: hipMiddle.x - (shoulder.y - ankle.y) / body * sag,
                          y: hipMiddle.y + (shoulder.x - ankle.x) / body * sag)
        var joints: [LandmarkType: CGPoint] = [.leftShoulder: shoulder, .leftElbow: elbow, .leftWrist: wrist,
                                               .leftHip: hip]
        if includesAnkle { joints[.leftAnkle] = ankle }
        return placed(joints, at: time, mirrored: mirrored, scale: scale, shift: shift, estimated: estimated)
    }

    private static func placed(_ joints: [LandmarkType: CGPoint], at time: TimeInterval, mirrored: Bool = false,
                               scale: CGFloat = 1, shift: CGPoint = .zero,
                               estimated: Set<LandmarkType> = []) -> PoseFrame {
        let source = mirrored ? ReadyPoseFixtures.mirrored(joints) : joints
        let landmarks = Dictionary(uniqueKeysWithValues: source.map { type, point in
            let pixel = CGPoint(x: 540 + (point.x - 150) * 3 * scale + shift.x,
                                y: 1000 + (point.y - 300) * 3 * scale + shift.y)
            return (type, Landmark(type: type,
                                   normalizedLocation: CoordinateConverter.imagePixelToNormalized(
                                    pixel: pixel, imageWidth: 1080, imageHeight: 1920),
                                   imageLocation: pixel, confidence: 0.9))
        })
        return PoseFrame(pose: BodyPose(landmarks: landmarks, imageWidth: 1080, imageHeight: 1920), timestamp: time,
                         estimatedJoints: estimated)
    }

    // MARK: Counting

    func testSideDemoCountsFromEitherSideAtHalfAndDoubleSizeAndWithSegmentVariation() {
        let motion = sideView.guide.motion
        let cases: [(scale: CGFloat, upper: CGFloat, forearm: CGFloat)] = [
            (1, 1, 1), (0.5, 1, 1), (2, 1, 1), (1, 1.15, 1), (1, 0.85, 1), (1, 1, 1.15), (1, 1, 0.85)
        ]
        for mirrored in [false, true] {
            for (scale, upper, forearm) in cases {
                let name = "scale \(scale), upper \(upper), forearm \(forearm), mirrored \(mirrored)"
                let analyzer = sideView.makeAnalyzer(1)
                var reps: [RepEvent] = []
                var forms: [RepForm] = []
                for index in 0...Int(motion.duration * 30) {
                    let time = Double(index) / 10
                    let joints = ExerciseDemoFigureView.plantedPushUpPose(
                        for: motion.sample(at: time).angles, layout: .floor,
                        upperArm: ExerciseDemoFigureView.upperArm * upper,
                        forearm: ExerciseDemoFigureView.forearm * forearm).jointLocations
                    let output = analyzer.process(Self.placed(joints, at: time, mirrored: mirrored, scale: scale),
                                                  counting: true)
                    reps += output.repEvents
                    forms += output.repForms
                }
                XCTAssertEqual(reps.count, 3, name)
                XCTAssertTrue(reps.allSatisfy { $0.sides == Set(BodySide.allCases) }, name)
                XCTAssertEqual(forms.count, 3, name)
                XCTAssertTrue(forms.allSatisfy { $0.flags.isEmpty }, "\(name): \(forms)")
            }
        }
    }

    func testSideDepthNeedsBothTheHeightAndTheElbowLines() {
        let cases: [(SidePose, Int)] = [
            (SidePose(height: 0.73, elbow: 105), 1), (SidePose(height: 0.77, elbow: 105), 0),
            (SidePose(height: 0.70, elbow: 108), 1), (SidePose(height: 0.70, elbow: 112), 0)
        ]
        for (bottom, expected) in cases {
            var player = sidePlayer()
            player.rep(bottom: bottom)
            XCTAssertEqual(player.reps.count, expected, "\(bottom)")
            XCTAssertEqual(player.flags, expected == 1 ? [] : [.pushUpLower], "\(bottom)")
        }
    }

    func testSideReturnNeedsBothUpLines() {
        let cases: [(SidePose, Int)] = [
            (SidePose(height: 0.82, elbow: 170), 1), (SidePose(height: 0.78, elbow: 170), 0),
            (SidePose(height: 0.90, elbow: 152), 1), (SidePose(height: 0.90, elbow: 148), 0)
        ]
        for (top, expected) in cases {
            var player = sidePlayer()
            player.move(to: .down)
            player.move(to: top)
            XCTAssertEqual(player.reps.count, expected, "\(top)")
        }
    }

    func testSideHoldingOrJitteringAtEitherEndCountsOnce() {
        var player = sidePlayer()
        player.move(to: .down, hold: 10)
        player.move(to: SidePose(height: 0.76, elbow: 108), frames: 2, hold: 1)
        player.move(to: .down, frames: 2)
        player.move(to: .up, hold: 10)
        player.move(to: SidePose(height: 0.78, elbow: 148), frames: 2, hold: 1)
        player.move(to: .up, frames: 2, hold: 10)
        XCTAssertEqual(player.reps.count, 1)
    }

    func testASlowSidePushUpWithALongPauseAtTheBottomCounts() {
        var player = sidePlayer()
        player.move(to: .down, frames: 20, hold: 90)
        player.move(to: .up, frames: 20)
        XCTAssertEqual(player.reps.count, 1, "\(player.rejections)")
        XCTAssertEqual(player.rejections, [])
        player.rep()
        XCTAssertEqual(player.reps.count, 2, "The lock is taken again at the next Up.")
    }

    // MARK: Gaps and sides

    func testSideGapDropsTheRepAndAMovedSmallerPoseCountsAfterwards() {
        var player = sidePlayer()
        player.move(to: .down)
        player.time += 0.5
        player.scale = 0.6
        player.shift = CGPoint(x: -120, y: 200)
        player.hold(.up)
        XCTAssertEqual(player.reps.count, 0)
        XCTAssertEqual(player.rejections.count, 1)
        player.rep()
        XCTAssertEqual(player.reps.count, 1)
    }

    func testSideBriefDropoutKeepsTheArmAndTheRep() {
        var player = sidePlayer()
        player.move(to: .down)
        // The near arm is gone for a frame while the far one is seen: neither a switch nor a reset.
        player.mirrored = true
        player.hold(.down, 1)
        player.mirrored = false
        player.move(to: .up)
        XCTAssertEqual(player.reps.count, 1, "\(player.rejections)")
    }

    func testSideTurningAroundAfterAGapStartsAfreshOnTheOtherArm() {
        var player = sidePlayer()
        player.move(to: .down)
        player.time += 0.5
        player.mirrored = true
        player.current = .up
        player.hold(.up)
        XCTAssertEqual(player.reps.count, 0, "The half-finished push-up isn't carried over.")
        player.rep()
        XCTAssertEqual(player.reps.count, 1)
        XCTAssertEqual(player.reps.first?.sides, Set(BodySide.allCases))
    }

    // MARK: Form

    func testSideBodyLineCueFiresForSagAndPikeAtTheBottomOnly() {
        for (bend, flagged) in [(23.0, true), (-23.0, true), (17.0, false), (-17.0, false)] {
            var player = sidePlayer()
            player.rep(bottom: SidePose.down.with(bend: bend))
            XCTAssertEqual(player.reps.count, 1, "bend \(bend)")
            XCTAssertEqual(player.flags, flagged ? [.pushUpBodyLine] : [], "bend \(bend)")
        }

        var sagAtTheTop = sidePlayer()
        sagAtTheTop.hold(SidePose.up.with(bend: 30))
        sagAtTheTop.rep()
        XCTAssertEqual(sagAtTheTop.flags, [])
    }

    func testSideBodyLineIsSkippedWithoutTheAnkle() {
        var player = sidePlayer()
        player.includesAnkle = false
        player.rep(bottom: SidePose.down.with(bend: 35))
        XCTAssertEqual(player.reps.count, 1)
        XCTAssertEqual(player.flags, [])
    }

    func testSideEstimatedHipSkipsFormButStillCounts() {
        var player = sidePlayer()
        player.estimated = [.leftHip]
        player.rep(bottom: SidePose.down.with(bend: 35))
        XCTAssertEqual(player.reps.count, 1)
        XCTAssertEqual(player.forms, [])
    }

    func testSideReturnWithoutStraighteningAsksForTheFullPush() {
        var player = sidePlayer()
        player.move(to: .down)
        player.move(to: SidePose(height: 0.78, elbow: 130))
        player.move(to: .down)
        player.move(to: .up)
        XCTAssertEqual(player.reps.count, 1)
        XCTAssertTrue(player.flags.contains(.pushUpFullExtension), "\(player.forms)")
    }

    // MARK: Camera-view hand-off

    func testASidePushUpPastDownCountsInTheFloorViewAndBack() throws {
        var side = sidePlayer()
        side.move(to: .down)
        let fromSide = try XCTUnwrap(side.analyzer.attemptInProgress())
        let floor = floorView.makeAnalyzer(2)
        let down = motion.sample(at: 2.5).angles
        var reps = 0
        _ = floor.process(pushUpFrame(down, at: side.time), counting: true)
        floor.resume(fromSide)
        for index in 1...4 {
            reps += floor.process(pushUpFrame(motion.startAngles, at: side.time + Double(index) / 10),
                                  counting: true).repEvents.count
        }
        XCTAssertEqual(reps, 1)

        let source = floorView.makeAnalyzer(3)
        let sequence = [motion.startAngles, motion.startAngles, down, down, down]
        for (index, angles) in sequence.enumerated() {
            _ = source.process(pushUpFrame(angles, at: Double(index) / 10), counting: true)
        }
        let fromFloor = try XCTUnwrap(source.attemptInProgress())
        var target = SidePlayer(analyzer: sideView.makeAnalyzer(4))
        target.time = 1
        target.step(.down)
        target.analyzer.resume(fromFloor)
        target.current = .down
        target.move(to: .up)
        XCTAssertEqual(target.reps.count, 1)
    }

    /// The new view may confirm Up during its warm-up; the carried push-up then counts on its first live frame.
    func testACarriedPushUpCountsWhenTheNewViewAlreadySawTheReturn() {
        let attempt = RepAttemptInProgress(movementStart: 0, reachedEnd: 0.5, sides: Set(BodySide.allCases))
        var side = SidePlayer(analyzer: sideView.makeAnalyzer(1))
        side.time = 1
        side.counting = false
        side.hold(.up, 3)
        side.analyzer.resume(attempt)
        side.counting = true
        side.hold(.up, 3)
        XCTAssertEqual(side.reps.count, 1)

        let floor = floorView.makeAnalyzer(2)
        for index in 0..<3 {
            _ = floor.process(pushUpFrame(motion.startAngles, at: 1 + Double(index) / 10), counting: false)
        }
        floor.resume(attempt)
        var reps = 0
        for index in 3..<6 {
            reps += floor.process(pushUpFrame(motion.startAngles, at: 1 + Double(index) / 10),
                                  counting: true).repEvents.count
        }
        XCTAssertEqual(reps, 1)
    }

    /// A view that has held Up since before the carried Down saw no push-up of its own to finish.
    func testACarriedPushUpIsDroppedWhenTheNewViewWasUpBeforeIt() {
        // Long enough before the frames below that a wrongly accepted attempt would count, not read as too fast.
        let attempt = RepAttemptInProgress(movementStart: 0, reachedEnd: 5, sides: Set(BodySide.allCases))
        var side = SidePlayer(analyzer: sideView.makeAnalyzer(1))
        side.time = 2
        side.hold(.up)
        side.analyzer.resume(attempt)
        side.hold(.up)
        XCTAssertEqual(side.reps.count, 0)

        let floor = floorView.makeAnalyzer(2)
        var reps = 0
        for index in 0..<6 {
            if index == 3 { floor.resume(attempt) }
            reps += floor.process(pushUpFrame(motion.startAngles, at: 2 + Double(index) / 10),
                                  counting: true).repEvents.count
        }
        XCTAssertEqual(reps, 0)
    }

    func testNothingIsCarriedBeforeDownOrAfterCountingStops() {
        var shallow = sidePlayer()
        shallow.move(to: SidePose(height: 0.82, elbow: 130))
        XCTAssertNil(shallow.analyzer.attemptInProgress())

        var stopped = sidePlayer()
        stopped.move(to: .down)
        XCTAssertNotNil(stopped.analyzer.attemptInProgress())
        stopped.counting = false
        // The arm is hidden when counting stops, so the analyzer's cycle never hears of it.
        _ = stopped.analyzer.process(PoseFrame(pose: BodyPose(landmarks: [:], imageWidth: 1080, imageHeight: 1920),
                                               timestamp: stopped.time), counting: false)
        XCTAssertNil(stopped.analyzer.attemptInProgress())

        let floor = floorView.makeAnalyzer(2)
        let down = motion.sample(at: 2.5).angles
        for (index, angles) in [motion.startAngles, motion.startAngles, down, down].enumerated() {
            _ = floor.process(pushUpFrame(angles, at: Double(index) / 10), counting: true)
        }
        XCTAssertNotNil(floor.attemptInProgress())
        _ = floor.process(PoseFrame(pose: BodyPose(landmarks: [:], imageWidth: 1080, imageHeight: 1920),
                                    timestamp: 0.4), counting: false)
        XCTAssertNil(floor.attemptInProgress())
    }

    // MARK: The other planted push-ups

    func testWallAndInclinePushUpsKeepTheirRules() {
        let wall = PlantedPushUpConfiguration.wall
        XCTAssertEqual([wall.upMinHorizontalRatio, wall.downMaxHorizontalRatio, wall.upMinElbowAngle,
                        wall.downMaxElbowAngle], [0.75, 0.72, 150, 115])
        let incline = PlantedPushUpConfiguration.incline
        XCTAssertEqual([incline.upMinHorizontalRatio, incline.downMaxHorizontalRatio, incline.upMinElbowAngle,
                        incline.downMaxElbowAngle], [0.85, 0.7, 150, 105])
        XCTAssertEqual(PlantedPushUpConfiguration.Kind.wall.signalName, "h")
        XCTAssertEqual(PlantedPushUpConfiguration.Kind.incline.signalName, "r")
        XCTAssertEqual(PlantedPushUpConfiguration.Kind.wall.deeperCue, .wallPushUpDeeper)
        XCTAssertEqual(PlantedPushUpConfiguration.Kind.wall.bodyLineCue, .wallPushUpBodyLine)
        XCTAssertEqual(PlantedPushUpConfiguration.Kind.wall.lockoutCue, .wallPushUpLockout)
        XCTAssertEqual(PlantedPushUpConfiguration.Kind.incline.deeperCue, .inclinePushUpDeeper)
        XCTAssertEqual(PlantedPushUpConfiguration.Kind.incline.bodyLineCue, .inclinePushUpBodyLine)
        XCTAssertEqual(PlantedPushUpConfiguration.Kind.incline.lockoutCue, .inclinePushUpLockout)
    }

    /// A wall push-up held away from Up too long is still dropped, and it never carries to another view.
    func testAWallPushUpStillExpiresAndCarriesNothing() {
        let analyzer = WallPushUpAnalyzer(epoch: 1)
        let motion = WallPushUpExercise.definition().guide.motion
        var rejections: [RepRejection] = []
        var carried = false
        for index in 0..<90 {
            let angles = index < 4 ? motion.startAngles : motion.topAngles
            let joints = ExerciseDemoFigureView.wallPushUpPose(for: angles).jointLocations
            rejections += analyzer.process(Self.placed(joints, at: Double(index) / 10), counting: true).rejections
            carried = carried || analyzer.attemptInProgress() != nil
        }
        XCTAssertEqual(rejections.map(\.reason), [.referenceExpired(stage: .reachedEnd)])
        XCTAssertFalse(carried)
    }

    // MARK: Definitions

    func testTheFloorViewIsUnchanged() {
        let floor = floorView
        XCTAssertEqual(floor.cameraView, .floor)
        XCTAssertEqual(floor.usualView, .floor)
        XCTAssertEqual(floor.setupLine,
                       "Lay the phone on the floor a long step in front of your hands, tilted up to see you, and get into a plank facing it.")
        XCTAssertEqual(floor.guide.summary, "2 sets × 10 reps · No equipment · Phone on the floor")
        XCTAssertEqual(floor.coachingCues.map(\.id), [.pushUpLower, .pushUpFullExtension, .pushUpControlledLowering])
        XCTAssertEqual(floor.requiredJoints,
                       [.leftShoulder, .rightShoulder, .leftElbow, .rightElbow, .leftWrist, .rightWrist])
        XCTAssertEqual(floor.anyOfRequiredJoints, [])
        XCTAssertEqual(floor.maximumShoulderSpan, 0.23)
        XCTAssertNotNil(floor.supportedShoulders)
        XCTAssertFalse(floor.warnsAboutTilt)
        XCTAssertNil(floor.guide.motion.plantedLayout)
        XCTAssertTrue(floor.makeAnalyzer(1) is PushUpAnalyzer)
    }

    func testTheSideViewIsTheSamePushUp() {
        let floor = floorView.withTarget(sets: 3, reps: 6...8)
        let side = floor.inView(.side)
        XCTAssertEqual(floor.views, [.floor, .side])
        XCTAssertTrue(floor.hasViewChoice)
        XCTAssertTrue(floor.choosesViewAtSetup)
        XCTAssertTrue(side.choosesViewAtSetup)
        XCTAssertEqual(floor.view(for: .facing), .floor)
        XCTAssertEqual(floor.view(for: .sideOn), .side)
        XCTAssertEqual(side.cameraView, .side)
        XCTAssertEqual(side.id, floor.id)
        XCTAssertEqual(side.displayName, floor.displayName)
        XCTAssertEqual(side.spokenName, floor.spokenName)
        XCTAssertEqual(side.presentation.shortName, floor.presentation.shortName)
        XCTAssertEqual(side.voiceAliases, floor.voiceAliases)
        XCTAssertEqual(side.sets, 3)
        XCTAssertEqual(side.targetReps, 6...8)
        XCTAssertEqual(side.restSeconds, floor.restSeconds)
        XCTAssertEqual(side.coachingCues.map(\.id), [.pushUpLower, .pushUpFullExtension, .pushUpBodyLine])
        XCTAssertEqual(side.plantedJoints, [.leftWrist, .rightWrist])
        XCTAssertTrue(side.warnsAboutTilt)
        XCTAssertEqual(side.guide.motion.plantedLayout, .floor)
        XCTAssertEqual(side.inView(.floor).setupLine, floor.setupLine)
    }

    func testEachViewRebuildsFromItsRecordedTuning() throws {
        var tuned = PlantedPushUpConfiguration.floor
        tuned.downMaxHorizontalRatio = 0.66
        let side = PushUpExercise.definition(view: .side, sideConfiguration: tuned)
        let recorded = try XCTUnwrap(side.diagnostics?.configurationJSON)
        let rebuilt = try XCTUnwrap(sideView.diagnostics).rebuild(Data(recorded.utf8))
        XCTAssertEqual(rebuilt.cameraView, .side)
        let json = try XCTUnwrap(rebuilt.diagnostics?.configurationJSON)
        let configuration = try JSONDecoder().decode(PlantedPushUpConfiguration.self, from: Data(json.utf8))
        XCTAssertEqual(configuration.kind, .floor)
        XCTAssertEqual(configuration.downMaxHorizontalRatio, 0.66)

        var floorTuned = PushUpConfiguration.standard
        floorTuned.downMaxRatio = 0.44
        let floorRecorded = try XCTUnwrap(PushUpExercise.definition(configuration: floorTuned).diagnostics?.configurationJSON)
        let floorRebuilt = try XCTUnwrap(floorView.diagnostics).rebuild(Data(floorRecorded.utf8))
        XCTAssertEqual(floorRebuilt.cameraView, .floor)
        let floorJSON = try XCTUnwrap(floorRebuilt.diagnostics?.configurationJSON)
        XCTAssertEqual(try JSONDecoder().decode(PushUpConfiguration.self, from: Data(floorJSON.utf8)).downMaxRatio, 0.44)
    }

    // MARK: The view is chosen at setup

    /// Auto view, with hold-to-start off so each test says when its set starts.
    @MainActor
    private func autoHarness() -> WorkoutCoachHarness {
        let harness = WorkoutCoachHarness.make(preferences: InMemoryPreferences(), initialExercise: .pushUp,
                                               settings: WorkoutSettings(startByHolding: false))
        harness.model.onAppear(isApplicationActive: true)
        harness.camera.emit(.running)
        return harness
    }

    /// Holds the view's own Ready pose in front of the camera.
    @MainActor
    private func show(_ exercise: ExerciseDefinition, to harness: WorkoutCoachHarness, seconds: Double) throws {
        let variant = try XCTUnwrap(ReadyPoseFixtures.variants(for: exercise).first { $0.name == "full" })
        for _ in 0..<Int(seconds * 10) {
            harness.camera.emit(.frame(ReadyPoseFixtures.frame(variant, at: harness.clock.now)))
            harness.clock.advance(by: 0.1)
        }
    }

    @MainActor
    func testBeforeTheSetTheStanceChoosesThePushUpView() throws {
        let harness = autoHarness()
        try show(floorView, to: harness, seconds: 2)
        XCTAssertEqual(harness.model.session.phase, .ready)
        XCTAssertEqual(harness.model.session.exercise?.cameraView, .floor)
        try show(sideView, to: harness, seconds: 2)
        XCTAssertEqual(harness.model.session.exercise?.cameraView, .side)
        XCTAssertEqual(harness.model.session.phase, .ready)
    }

    @MainActor
    func testTheStanceCannotSwitchThePushUpViewOnceASetStarts() throws {
        for (first, other) in [(floorView, sideView), (sideView, floorView)] {
            let name = first.cameraView.rawValue
            let harness = autoHarness()
            try show(first, to: harness, seconds: 2)
            harness.model.send(.start)
            XCTAssertEqual(harness.model.session.phase, .exercising, name)
            XCTAssertEqual(harness.model.session.exercise?.cameraView, first.cameraView, name)
            let epoch = harness.model.session.analyzerEpoch
            try show(other, to: harness, seconds: 3)
            XCTAssertEqual(harness.model.session.exercise?.cameraView, first.cameraView, name)
            XCTAssertEqual(harness.model.session.analyzerEpoch, epoch, name)

            harness.model.send(.nextSet)
            XCTAssertEqual(harness.model.session.phase, .resting, name)
            try show(other, to: harness, seconds: 3)
            XCTAssertEqual(harness.model.session.exercise?.cameraView, first.cameraView, "\(name) at rest")
        }
    }

    /// A stance read just before the set started can arrive just after it.
    @MainActor
    func testALateStanceReadingChangesNothingMidSet() throws {
        let harness = autoHarness()
        try show(floorView, to: harness, seconds: 2)
        var session = harness.model.session
        var ready = session
        _ = ready.handle(.stanceObserved(StanceDetector.Observation(settled: .sideOn, turning: false)),
                         at: harness.clock.now)
        XCTAssertEqual(ready.exercise?.cameraView, .side, "At Ready it still follows the stance.")

        harness.model.send(.start)
        session = harness.model.session
        let effects = session.handle(.stanceObserved(StanceDetector.Observation(settled: .sideOn, turning: true)),
                                     at: harness.clock.now)
        XCTAssertEqual(session.exercise?.cameraView, .floor)
        XCTAssertFalse(session.isTurning)
        XCTAssertTrue(effects.isEmpty)
    }

    /// A push-up never reads as turning, so setup guidance is never held back for one.
    @MainActor
    func testAPushUpIsNeverTurning() throws {
        let harness = autoHarness()
        var session = harness.model.session
        _ = session.handle(.stanceObserved(StanceDetector.Observation(settled: nil, turning: true)),
                           at: harness.clock.now)
        XCTAssertFalse(session.isTurning)
    }

    func testThePipelineStopsReadingTheStanceDuringASet() throws {
        let variant = try XCTUnwrap(ReadyPoseFixtures.variants(for: sideView).first { $0.name == "full" })
        for (phase, reads) in [(WorkoutPhase.ready, true), (.exercising, false), (.resting, false)] {
            var pipeline = WorkoutFramePipeline(exercise: floorView, analyzerEpoch: 1)
            _ = pipeline.apply(.sessionPhase(phase))
            var observed = false
            for index in 0..<30 {
                let time = Double(index) / 10
                let output = pipeline.process(frame: ReadyPoseFixtures.frame(variant, at: time), at: time)
                observed = observed || output.events.contains { event in
                    if case .stanceObserved = event { return true }
                    return false
                }
            }
            XCTAssertEqual(observed, reads, "\(phase)")
        }
    }

    // MARK: The start hold waits for the view

    /// Auto view with hold-to-start on.
    @MainActor
    private func holdingHarness(settings: WorkoutSettings = WorkoutSettings()) -> WorkoutCoachHarness {
        let harness = WorkoutCoachHarness.make(preferences: InMemoryPreferences(), initialExercise: .pushUp,
                                               settings: settings)
        harness.model.onAppear(isApplicationActive: true)
        harness.camera.emit(.running)
        return harness
    }

    /// A side-on plank with both arms seen, so either view can follow it. `shoulderGap` is the shoulder width over
    /// the torso length: 0.1 reads side-on and 0.4 reads unclear.
    @MainActor
    private func showPlank(_ pose: SidePose = .up, shoulderGap: CGFloat = 0.1, to harness: WorkoutCoachHarness,
                           frames: Int) throws {
        for _ in 0..<frames {
            let near = Self.sideFrame(pose, at: harness.clock.now, mirrored: false, scale: 0.5,
                                      shift: CGPoint(x: -150, y: 0), includesAnkle: true, estimated: [])
            let shoulder = try XCTUnwrap(near.pose[.leftShoulder]).imageLocation
            let hip = try XCTUnwrap(near.pose[.leftHip]).imageLocation
            let gap = shoulderGap * ArmGeometry.distance(shoulder, hip)
            var joints = near.pose.landmarks.mapValues(\.imageLocation)
            let pairs: [(LandmarkType, LandmarkType)] = [
                (.leftShoulder, .rightShoulder), (.leftElbow, .rightElbow), (.leftWrist, .rightWrist),
                (.leftHip, .rightHip), (.leftAnkle, .rightAnkle)
            ]
            for (left, right) in pairs {
                if let point = joints[left] { joints[right] = CGPoint(x: point.x + gap, y: point.y) }
            }
            emit(joints, to: harness)
        }
    }

    /// Standing, facing the phone, with the arms hanging: neither view's start position.
    @MainActor
    private func showStandingFacing(to harness: WorkoutCoachHarness, frames: Int) {
        for _ in 0..<frames {
            emit([.leftShoulder: CGPoint(x: 620, y: 700), .rightShoulder: CGPoint(x: 460, y: 700),
                  .leftElbow: CGPoint(x: 640, y: 830), .rightElbow: CGPoint(x: 440, y: 830),
                  .leftWrist: CGPoint(x: 645, y: 950), .rightWrist: CGPoint(x: 435, y: 950),
                  .leftHip: CGPoint(x: 590, y: 980), .rightHip: CGPoint(x: 490, y: 980)], to: harness)
        }
    }

    /// Emits one frame of pixel joints, then moves the clock on 0.1 s.
    @MainActor
    private func emit(_ joints: [LandmarkType: CGPoint], to harness: WorkoutCoachHarness) {
        let landmarks = Dictionary(uniqueKeysWithValues: joints.map { type, pixel in
            (type, Landmark(type: type,
                            normalizedLocation: CoordinateConverter.imagePixelToNormalized(
                                pixel: pixel, imageWidth: 1080, imageHeight: 1920),
                            imageLocation: pixel, confidence: 0.9))
        })
        harness.camera.emit(.frame(PoseFrame(pose: BodyPose(landmarks: landmarks, imageWidth: 1080, imageHeight: 1920),
                                             timestamp: harness.clock.now)))
        harness.clock.advance(by: 0.1)
    }

    /// One unclear frame restarts the stance's 1.0 s hold, so the floor view's start hold would finish first.
    @MainActor
    func testTheStartHoldWaitsWhileTheStanceIsChoosingTheSideView() throws {
        let harness = holdingHarness()
        try showPlank(to: harness, frames: 8)
        try showPlank(shoulderGap: 0.4, to: harness, frames: 1)
        try showPlank(to: harness, frames: 9)
        XCTAssertEqual(harness.model.session.phase, .ready, "The floor view hasn't started a set on a side-on body.")
        XCTAssertEqual(harness.model.session.exercise?.cameraView, .floor)

        try showPlank(to: harness, frames: 25)
        XCTAssertEqual(harness.model.session.phase, .exercising)
        XCTAssertEqual(harness.model.session.exercise?.cameraView, .side)
    }

    /// Locked to the floor view, the stance settles without a switch and the hold goes ahead.
    @MainActor
    func testTheStartHoldGoesAheadOnceTheStanceSettlesWithoutASwitch() throws {
        let harness = holdingHarness(settings: WorkoutSettings(viewPreferences: [.pushUp: .locked(.facing)]))
        try showPlank(to: harness, frames: 19)
        XCTAssertEqual(harness.model.session.phase, .ready, "The hold begins when the stance settles at 1.0 s.")

        try showPlank(to: harness, frames: 8)
        XCTAssertEqual(harness.model.session.phase, .exercising)
        XCTAssertEqual(harness.model.session.exercise?.cameraView, .floor)
    }

    /// Setting up again, standing up to face the phone flips the view; the set still starts in the view of the plank.
    @MainActor
    func testStandingUpDuringSetupDoesNotLeaveTheViewFlipped() throws {
        let harness = holdingHarness()
        try showPlank(.down, to: harness, frames: 20)
        XCTAssertEqual(harness.model.session.exercise?.cameraView, .side)
        showStandingFacing(to: harness, frames: 15)
        XCTAssertEqual(harness.model.session.exercise?.cameraView, .floor)
        XCTAssertNotEqual(harness.model.session.phase, .exercising)

        try showPlank(to: harness, frames: 5)
        try showPlank(shoulderGap: 0.4, to: harness, frames: 1)
        try showPlank(to: harness, frames: 35)
        XCTAssertEqual(harness.model.session.phase, .exercising)
        XCTAssertEqual(harness.model.session.exercise?.cameraView, .side)
    }

    // MARK: The floor view's name

    func testThePushUpCallsItsFacingViewFloor() {
        let exercise = floorView
        var session = WorkoutSession(exercises: [exercise], initialExercise: exercise.id)
        _ = session.handle(.opened, at: 0)
        _ = session.handle(.framingChanged(FramingStatus(isReliable: true, guidance: nil)), at: 1)
        func spoken(_ event: WorkoutEvent, at time: TimeInterval) -> [String] {
            session.handle(event, at: time).compactMap { effect in
                guard case .speak(let utterance) = effect else { return nil }
                return utterance.text
            }
        }

        XCTAssertEqual(spoken(.stanceObserved(.init(settled: .sideOn, turning: false)), at: 2), ["Side-on view."])
        XCTAssertEqual(spoken(.stanceObserved(.init(settled: .facing, turning: false)), at: 3), ["Floor view."])
        XCTAssertEqual(spoken(.command(.setCameraView(.locked(.facing))), at: 4), ["Floor view, locked."])
        XCTAssertEqual(session.cameraViewTag, "Floor, locked")
        XCTAssertEqual(spoken(.command(.setCameraView(.auto)), at: 5), ["Auto view, floor for now."])
    }

    // MARK: A carried attempt ends when counting stops

    func testStoppingCountingForgetsThatAPushUpWasCarried() {
        let floor = floorView.makeAnalyzer(1)
        let up = motion.startAngles
        let down = motion.topAngles
        let middle = ArmAngles(upperArmElevation: -45, forearmElevation: -135)
        _ = floor.process(pushUpFrame(down, at: 0.6), counting: true)
        floor.resume(RepAttemptInProgress(movementStart: 0, reachedEnd: 0.5, sides: Set(BodySide.allCases)))
        for time in [0.7, 0.8, 0.9] { _ = floor.process(pushUpFrame(up, at: time), counting: false) }

        // 0.85 s from the last Up to the return. A leftover carried flag would restart the clock a frame late.
        var reps = 0
        for (angles, time) in [(up, 1.0), (middle, 1.1), (down, 1.25), (down, 1.4), (middle, 1.55), (up, 1.7),
                               (up, 1.85)] {
            reps += floor.process(pushUpFrame(angles, at: time), counting: true).repEvents.count
        }
        XCTAssertEqual(reps, 1)
    }

    @MainActor
    func testTenSidePushUpsFinishTheSet() throws {
        let harness = autoHarness()
        try show(sideView, to: harness, seconds: 2)
        XCTAssertEqual(harness.model.session.exercise?.cameraView, .side)
        harness.model.send(.start)
        let side = sideView
        let motion = side.guide.motion
        let frames = Int((motion.duration * 10.5 * 10).rounded())
        for index in 0..<frames where harness.model.session.phase == .exercising {
            harness.camera.emit(.frame(ReadyPoseFixtures.demoFrame(side, motionTime: Double(index) / 10,
                                                                   at: harness.clock.now)))
            harness.clock.advance(by: 0.1)
        }
        XCTAssertEqual(harness.model.session.phase, .resting)
        XCTAssertEqual(harness.model.session.progress[.pushUp]?.roundSetReps, [10])
    }
}
