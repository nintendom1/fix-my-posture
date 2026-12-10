import XCTest
@testable import PostureAnalysisApp

final class ShoulderPressSideAnalyzerTests: XCTestCase {
    private var front: ExerciseDefinition { ShoulderPressExercise.definition() }
    private var side: ExerciseDefinition { ShoulderPressExercise.definition(view: .side) }
    private var sideMotion: ArmMotion { side.guide.motion }
    private var start: ArmAngles { sideMotion.startAngles }
    private var top: ArmAngles { sideMotion.topAngles }
    /// Past the Start line and short of the Top line.
    private var halfway: ArmAngles { ArmAngles(upperArmElevation: 30, forearmElevation: 90) }

    // MARK: - Definitions

    func testFrontDefinitionKeepsItsSetupGuideAndCoachingCopy() {
        let exercise = front
        XCTAssertEqual(exercise.id, ExerciseID(rawValue: "shoulder_press"))
        XCTAssertEqual(exercise.displayName, "Dumbbell Shoulder Press")
        XCTAssertEqual(exercise.presentation, ExercisePresentation(
            shortName: "Shoulder Press",
            muscles: ["Shoulders", "Triceps"],
            filterGroups: [.upper, .dumbbells],
            gradient: ExerciseGradient(token: .press, stops: ["#7c4dff", "#b06cff"], angle: 135),
            symbolName: "dumbbell.fill",
            equipmentLine: "Two dumbbells",
            cameraSetupLine: "Front or side-on, room overhead",
            watchesFor: [
                WatchItem(cueID: .pressFullExtension, text: "Full extension at the top"),
                WatchItem(cueID: .pressReturnToStart, text: "Lowering to just above your shoulders"),
                WatchItem(cueID: .pressControlledLowering, text: "A controlled descent"),
                WatchItem(cueID: .pressEvenArms, text: "Both arms pressing evenly"),
                WatchItem(cueID: .pressTorsoCentered, text: "Torso staying centered")
            ]
        ))
        XCTAssertEqual(exercise.spokenName, "dumbbell shoulder press")
        XCTAssertEqual(exercise.sets, 2)
        XCTAssertEqual(exercise.targetReps, 8...10)
        XCTAssertEqual(exercise.autoCompleteReps, 10)
        XCTAssertEqual(exercise.targetRangeAnnouncementReps, 8)
        XCTAssertEqual(exercise.restSeconds, 90)
        XCTAssertEqual(exercise.requiredJoints,
                       [.leftShoulder, .rightShoulder, .leftElbow, .rightElbow, .leftWrist, .rightWrist])
        XCTAssertEqual(exercise.anyOfRequiredJoints, [])
        XCTAssertEqual(exercise.focusSegments, [
            FocusSegment(from: .leftShoulder, to: .leftElbow, style: .limb),
            FocusSegment(from: .leftElbow, to: .leftWrist, style: .limb),
            FocusSegment(from: .rightShoulder, to: .rightElbow, style: .limb),
            FocusSegment(from: .rightElbow, to: .rightWrist, style: .limb),
            FocusSegment(from: .leftShoulder, to: .rightShoulder, style: .reference),
            FocusSegment(from: .leftHip, to: .rightHip, style: .reference)
        ])
        XCTAssertEqual(exercise.headroomArmLengths, 1.05)
        XCTAssertFalse(exercise.countsArmsIndependently)
        XCTAssertEqual(exercise.setupLine, "Face the phone and hold a dumbbell in each hand just above your shoulders.")
        XCTAssertEqual(exercise.voiceAliases,
                       ["dumbbell shoulder press", "shoulder press", "shoulder presses", "dumbbell press", "overhead press"])
        XCTAssertEqual(exercise.cameraView, .front)
        XCTAssertEqual(exercise.views, [.front, .side])
        XCTAssertTrue(exercise.startsByHolding)
        XCTAssertFalse(exercise.perSide)
        XCTAssertEqual(exercise.doseUnit, .reps)
        XCTAssertEqual(exercise.tracking, .camera)
        XCTAssertEqual(exercise.equipment, .dumbbells)

        XCTAssertEqual(exercise.guide.summary, "2 sets × 8–10 reps · Two dumbbells · Room to reach overhead")
        XCTAssertEqual(exercise.guide.steps, [
            GuideStep(title: "Start", detail: "Stand tall facing the phone. Hold a dumbbell in each hand just above your shoulders, elbows bent and out to the sides."),
            GuideStep(title: "Press", detail: "Push both dumbbells straight up until your arms are straight overhead."),
            GuideStep(title: "Lower", detail: "Bring them back down to your shoulders with control. That's one rep.")
        ])
        XCTAssertEqual(exercise.guide.tip, "Pick a weight you can lift 8 to 10 times with control.")
        XCTAssertEqual(exercise.guide.walkthrough,
                       "This is the dumbbell shoulder press. Start by standing tall, facing the phone. "
                        + "Hold a dumbbell in each hand just above your shoulders, with your elbows bent and out to the sides. "
                        + "Press both dumbbells straight up until your arms are straight overhead. "
                        + "Then lower them back down to your shoulders with control. That's one rep.")
        XCTAssertEqual(exercise.guide.startPositionInstruction, "Hold the dumbbells just above your shoulders")
        XCTAssertEqual(exercise.guide.motion.startAngles, ArmAngles(upperArmElevation: -10, forearmElevation: 88))
        XCTAssertEqual(exercise.guide.motion.topAngles, ArmAngles(upperArmElevation: 78, forearmElevation: 85))

        let arms: Set<LandmarkType> = [.leftElbow, .rightElbow, .leftWrist, .rightWrist]
        XCTAssertEqual(exercise.coachingCues, [
            .corrective(.pressFullExtension, "Press all the way up.", trigger: .perRep, priority: 50, joints: arms),
            .corrective(.pressReturnToStart, "Lower to just above your shoulders.", trigger: .perRep, priority: 40, joints: arms),
            .corrective(.pressControlledLowering, "Lower with control.", trigger: .perRep, priority: 30, joints: arms),
            .corrective(.pressTorsoCentered, "Keep your torso centered.", trigger: .continuous, priority: 20,
                        joints: [.leftShoulder, .rightShoulder, .leftHip, .rightHip]),
            .corrective(.pressEvenArms, "Press both arms evenly.", trigger: .perRep, priority: 10, joints: arms)
        ])
        XCTAssertEqual(exercise.reminders.map(\.text),
                       ["Brace your core.", "Breathe out as you press.", "Keep your ribs down."])
        XCTAssertEqual(exercise.motionEnvelope, MotionEnvelope(above: 1.05, below: 0.3, outward: 0.75))
        XCTAssertTrue(exercise.makeAnalyzer(1) is ShoulderPressAnalyzer)
    }

    func testInViewSideSharesIdentityAndDoseAndBuildsSideDefinition() throws {
        let exercise = front
        let side = exercise.inView(.side)
        XCTAssertEqual(side.cameraView, .side)
        XCTAssertEqual(side.id, exercise.id)
        XCTAssertEqual(side.displayName, exercise.displayName)
        XCTAssertEqual(side.presentation, exercise.presentation)
        XCTAssertEqual(side.spokenName, exercise.spokenName)
        XCTAssertEqual(side.voiceAliases, exercise.voiceAliases)
        XCTAssertEqual(side.sets, exercise.sets)
        XCTAssertEqual(side.targetReps, exercise.targetReps)
        XCTAssertEqual(side.autoCompleteReps, exercise.autoCompleteReps)
        XCTAssertEqual(side.targetRangeAnnouncementReps, exercise.targetRangeAnnouncementReps)
        XCTAssertEqual(side.restSeconds, exercise.restSeconds)
        XCTAssertEqual(side.perSide, exercise.perSide)
        XCTAssertEqual(side.doseUnit, exercise.doseUnit)
        XCTAssertEqual(side.tracking, exercise.tracking)
        XCTAssertEqual(side.startsByHolding, exercise.startsByHolding)
        XCTAssertEqual(side.equipment, exercise.equipment)
        XCTAssertEqual(side.reminders, exercise.reminders)
        XCTAssertEqual(side.requiredJoints, [])
        XCTAssertEqual(side.anyOfRequiredJoints,
                       [[.leftShoulder, .leftElbow, .leftWrist], [.rightShoulder, .rightElbow, .rightWrist]])
        XCTAssertEqual(side.setupLine,
                       "Stand side-on to the phone with the dumbbells just above your shoulders. The arm nearer the phone is counted.")
        XCTAssertEqual(side.coachingCues.map(\.id), [
            .pressFullExtension, .pressReturnToStart, .pressControlledLowering, .pressBodyUpright, .pressStraightUp
        ])
        XCTAssertEqual(side.coachingCues.suffix(2).map(\.text), ["Keep your body upright.", "Press straight up."])
        XCTAssertEqual(CoachingCueID.pressBodyUpright.rawValue, "press.body_upright")
        XCTAssertEqual(CoachingCueID.pressStraightUp.rawValue, "press.straight_up")
        XCTAssertTrue(side.makeAnalyzer(1) is ShoulderPressSideAnalyzer)
        XCTAssertEqual(try XCTUnwrap(side.buildView?(.front)).cameraView, .front)
        XCTAssertEqual(try XCTUnwrap(exercise.buildView?(.side)).cameraView, .side)
    }

    func testSideDiagnosticsRebuildsTheSideViewAndConfiguration() throws {
        var tuning = ShoulderPressSideConfiguration.standard
        tuning.topMinRatio = 1.8
        let exercise = ShoulderPressExercise.definition(view: .side, sideConfiguration: tuning)
        let diagnostics = try XCTUnwrap(exercise.diagnostics)
        let rebuilt = try diagnostics.rebuild(JSONEncoder().encode(tuning))
        XCTAssertEqual(rebuilt.cameraView, .side)
        XCTAssertEqual(rebuilt.id, exercise.id)
        XCTAssertEqual(rebuilt.presentation, exercise.presentation)
        let rebuiltDiagnostics = try XCTUnwrap(rebuilt.diagnostics)
        let rebuiltConfiguration = try JSONDecoder().decode(
            ShoulderPressSideConfiguration.self,
            from: Data(rebuiltDiagnostics.configurationJSON.utf8)
        )
        XCTAssertEqual(rebuiltConfiguration, tuning)
    }

    // MARK: - Counting

    @MainActor
    func testGuideDemonstrationCountsOneRepPerLoopWithNoCues() {
        let result = run(sideMotion)
        XCTAssertEqual(result.events.count, 3)
        XCTAssertEqual(result.forms.count, 3)
        XCTAssertTrue(result.forms.allSatisfy { $0.flags.isEmpty }, "\(result.forms)")
        XCTAssertTrue(result.signals.allSatisfy(\.isEmpty))
    }

    @MainActor
    func testCountsAtHalfAndDoubleSpeedWithFifteenPercentArmVariationFromEitherSide() {
        let proportions: [(upperArm: CGFloat, forearm: CGFloat)] = [(0.85, 1.15), (1.15, 0.85), (0.85, 0.85), (1.15, 1.15)]
        for speed in [0.5, 2.0] {
            for proportion in proportions {
                for rightArm in [false, true] {
                    let result = run(sideMotion, loops: 2, speed: speed, scale: CGFloat(speed),
                                     upperArm: proportion.upperArm, forearm: proportion.forearm,
                                     rightArm: rightArm, mirrored: rightArm)
                    let label = "speed \(speed), upper \(proportion.upperArm), forearm \(proportion.forearm), right \(rightArm)"
                    XCTAssertEqual(result.events.count, 2, label)
                    XCTAssertTrue(result.events.allSatisfy { $0.sides == Set(BodySide.allCases) },
                                  "Each near-arm rep credits both sides. \(label)")
                }
            }
        }
    }

    @MainActor
    func testHalfPressDoesNotCountAndAsksToPressAllTheWayUp() {
        let result = run(press(to: halfway), loops: 1)
        XCTAssertTrue(result.events.isEmpty)
        XCTAssertEqual(result.forms.map(\.flags), [[.pressFullExtension]])
    }

    @MainActor
    func testTheTopLineSitsAtOnePointSevenForearms() {
        // A straight arm reads 2.13 × sin(elevation) forearms: 55° is 1.74 and 51° is 1.65.
        XCTAssertEqual(run(press(to: straight(55)), loops: 1).events.count, 1)
        XCTAssertTrue(run(press(to: straight(51)), loops: 1).events.isEmpty)
    }

    @MainActor
    func testTheStartLineSitsAtOnePointTwoFiveForearms() {
        // With the forearm upright, an upper arm at 10° reads 1.20 forearms and at 16° reads 1.31.
        let inside = ArmAngles(upperArmElevation: 10, forearmElevation: 90)
        let outside = ArmAngles(upperArmElevation: 16, forearmElevation: 90)
        XCTAssertEqual(run(press(from: inside, to: top), loops: 1).events.count, 1)
        XCTAssertTrue(run(press(from: outside, to: top), loops: 1).events.isEmpty)
    }

    @MainActor
    func testEightRepsReturningJustInsideTheStartLineAllCount() {
        let nearThreshold = ArmAngles(upperArmElevation: 11, forearmElevation: 90)
        XCTAssertEqual(run(press(from: nearThreshold, to: top), loops: 8).events.count, 8)
    }

    @MainActor
    func testPressingAgainFromMidwayDoesNotCountTwice() {
        let repress = ArmMotion(keyframes: [
            ArmKeyframe(angles: start, moveDuration: 0, holdDuration: 1.0, stepIndex: 0),
            ArmKeyframe(angles: top, moveDuration: 1.0, holdDuration: 0.4, stepIndex: 1),
            ArmKeyframe(angles: halfway, moveDuration: 0.8, holdDuration: 0.2, stepIndex: 2),
            ArmKeyframe(angles: top, moveDuration: 0.8, holdDuration: 0.4, stepIndex: 1),
            ArmKeyframe(angles: start, moveDuration: 1.5, holdDuration: 0, stepIndex: 2)
        ])
        let result = run(repress, loops: 1)
        XCTAssertEqual(result.events.count, 1, "Only returning to the start ends the rep.")
        XCTAssertTrue(result.forms.contains { $0.flags.contains(.pressReturnToStart) })
    }

    // MARK: - Form coaching

    @MainActor
    func testBentElbowAtTheTopAsksToPressAllTheWayUp() {
        // Both reach the Top; their elbow angles are 150° and 160°.
        let bent = run(press(to: ArmAngles(upperArmElevation: 68, forearmElevation: 98)), loops: 1)
        XCTAssertEqual(bent.events.count, 1)
        XCTAssertEqual(bent.forms.map(\.flags), [[.pressFullExtension]])
        let straightEnough = run(press(to: ArmAngles(upperArmElevation: 74, forearmElevation: 94)), loops: 1)
        XCTAssertEqual(straightEnough.forms.map(\.flags), [[]])
    }

    @MainActor
    func testDroppingTheWeightAsksToLowerWithControl() {
        let dropped = run(press(to: top, lowering: 0.3), loops: 1)
        XCTAssertTrue(dropped.forms.contains { $0.flags.contains(.pressControlledLowering) }, "\(dropped.forms)")
        let controlled = run(press(to: top, lowering: 1.5), loops: 1)
        XCTAssertFalse(controlled.forms.contains { $0.flags.contains(.pressControlledLowering) })
    }

    @MainActor
    func testPressingOutInFrontOrBehindAsksToPressStraightUp() {
        // A straight arm's wrist sits 2.13 × cos(elevation) forearms from the shoulder: 73° is 0.62, 74.2° is 0.58.
        let forward = run(press(to: straight(73)), loops: 1)
        XCTAssertEqual(forward.forms.map(\.flags), [[.pressStraightUp]])
        XCTAssertEqual(forward.events.count, 1, "Form coaching does not change counting.")
        XCTAssertEqual(run(press(to: straight(74.2)), loops: 1).forms.map(\.flags), [[]])

        let behind = run(press(to: straight(107)), loops: 1)
        XCTAssertEqual(behind.forms.map(\.flags), [[.pressStraightUp]])
        XCTAssertEqual(run(press(to: straight(105.8)), loops: 1).forms.map(\.flags), [[]])

        let mirrored = run(press(to: straight(73)), loops: 1, mirrored: true)
        XCTAssertEqual(mirrored.forms.map(\.flags), [[.pressStraightUp]])
    }

    @MainActor
    func testLeaningBackAsksToKeepTheBodyUpright() {
        for mirrored in [false, true] {
            let leaning = run(sideMotion, mirrored: mirrored, lean: { $0 >= 4.5 ? 13 : 0 })
            XCTAssertTrue(leaning.signals.prefix(45).allSatisfy(\.isEmpty), "mirrored \(mirrored)")
            XCTAssertTrue(leaning.signals.dropFirst(45).allSatisfy { $0.contains(.pressBodyUpright) },
                          "mirrored \(mirrored)")
            XCTAssertEqual(leaning.events.count, 3)
        }
        XCTAssertTrue(run(sideMotion, lean: { $0 >= 4.5 ? 11 : 0 }).signals.allSatisfy(\.isEmpty))
        XCTAssertTrue(run(sideMotion, lean: { $0 >= 4.5 ? -25 : 0 }).signals.allSatisfy(\.isEmpty),
                      "Leaning forward isn't this cue.")
    }

    @MainActor
    func testThereIsNoLeanReadingWithoutTheHip() throws {
        let noHip = run(sideMotion, hips: false, lean: { $0 >= 4.5 ? 25 : 0 })
        XCTAssertTrue(noHip.signals.allSatisfy(\.isEmpty))
        XCTAssertEqual(noHip.events.count, 3)
        let lean = try XCTUnwrap(noHip.formReadings.first { $0.label == "lean" })
        XCTAssertEqual(lean.value, "–")
    }

    @MainActor
    func testEveryFormArrivesBeforeItsRepWithExactlyTwoSamplesAtEachEnd() {
        let rep = Array(repeating: halfway, count: 4) + [top, top] + Array(repeating: halfway, count: 4) + [start, start]
        let analyzer = ShoulderPressSideAnalyzer(epoch: 2)
        var events: [RepEvent] = []
        var forms: [RepForm] = []
        for (index, angles) in (Array(repeating: start, count: 6) + rep + rep + rep).enumerated() {
            let analysis = analyzer.process(sideFrame(angles: angles, at: Double(index) / 10), counting: true)
            events += analysis.repEvents
            forms += analysis.repForms
        }
        XCTAssertEqual(events.count, 3)
        XCTAssertEqual(forms.count, 3)
        for (form, event) in zip(forms, events) {
            XCTAssertLessThan(form.timestamp, event.timestamp)
        }
    }

    @MainActor
    func testOneStraySampleAwayFromTheStartIsNotAnAttempt() {
        let analyzer = ShoulderPressSideAnalyzer(epoch: 3)
        var forms: [RepForm] = []
        let frames = Array(repeating: start, count: 6) + [halfway] + Array(repeating: start, count: 6)
        for (index, angles) in frames.enumerated() {
            forms += analyzer.process(sideFrame(angles: angles, at: Double(index) / 10), counting: true).repForms
        }
        XCTAssertTrue(forms.isEmpty, "\(forms)")
    }

    @MainActor
    func testEstimatedNearJointSkipsFormButDoesNotStopCounting() {
        for joint in [LandmarkType.leftShoulder, .leftElbow, .leftWrist, .leftHip] {
            let result = run(press(to: straight(73)), loops: 1, estimatedJoints: [joint],
                             lean: { $0 >= 1.2 ? 25 : 0 })
            XCTAssertEqual(result.events.count, 1, "\(joint)")
            XCTAssertTrue(result.forms.isEmpty, "\(joint)")
            XCTAssertTrue(result.signals.allSatisfy(\.isEmpty), "\(joint)")
        }
    }

    // MARK: - Losing an attempt

    @MainActor
    func testSwitchingArmsRejectsAndResetsBeforeCountingTheNewArm() {
        let analyzer = ShoulderPressSideAnalyzer(epoch: 4)
        var events: [RepEvent] = []
        var rejections: [RepRejection] = []
        for index in 0...37 {
            let angles: ArmAngles
            switch index {
            case 0...5, 13...22, 30...: angles = start
            default: angles = top
            }
            let analysis = analyzer.process(sideFrame(angles: angles, rightArm: index >= 13, at: Double(index) / 10),
                                            counting: true)
            events += analysis.repEvents
            rejections += analysis.rejections
        }

        XCTAssertTrue(rejections.contains { rejection in
            if case .sideSwitched(.reachedEnd) = rejection.reason { return true }
            return false
        })
        XCTAssertEqual(events.count, 1)
        XCTAssertTrue(events.allSatisfy { $0.sides == Set(BodySide.allCases) })
    }

    @MainActor
    func testGapRejectsTheAttemptAndCountsAfterReacquiringAMovedPose() {
        let analyzer = ShoulderPressSideAnalyzer(epoch: 5)
        var events: [RepEvent] = []
        var rejections: [RepRejection] = []
        for index in 0...12 {
            let analysis = analyzer.process(sideFrame(angles: index <= 5 ? start : top, at: Double(index) / 10),
                                            counting: true)
            events += analysis.repEvents
            rejections += analysis.rejections
        }
        let moved = CGPoint(x: 120, y: 90)
        for index in 20...43 {
            let angles = index <= 25 || index >= 34 ? start : top
            let analysis = analyzer.process(sideFrame(angles: angles, scale: 1.2, translation: moved,
                                                      at: Double(index) / 10), counting: true)
            events += analysis.repEvents
            rejections += analysis.rejections
        }

        XCTAssertTrue(rejections.contains { rejection in
            if case .trackingGap(_, _, .reachedEnd) = rejection.reason { return true }
            return false
        })
        XCTAssertEqual(events.count, 1)
    }

    @MainActor
    func testTurningAroundAfterAGapPicksTheOtherArmWithoutCarryingHalfARep() {
        let analyzer = ShoulderPressSideAnalyzer(epoch: 6)
        for index in 0...12 {
            _ = analyzer.process(sideFrame(angles: index <= 5 ? start : top, at: Double(index) / 10), counting: true)
        }
        var events: [RepEvent] = []
        // The right arm appears at the start: the left arm's press must not complete here.
        for index in 20...25 {
            events += analyzer.process(sideFrame(angles: start, mirrored: true, rightArm: true, at: Double(index) / 10),
                                       counting: true).repEvents
        }
        XCTAssertTrue(events.isEmpty)
        for index in 26...43 {
            let angles = index >= 34 ? start : top
            events += analyzer.process(sideFrame(angles: angles, mirrored: true, rightArm: true, at: Double(index) / 10),
                                       counting: true).repEvents
        }
        XCTAssertEqual(events.count, 1)
    }

    @MainActor
    func testTooFastReturnIsRejected() {
        var fastConfiguration = ShoulderPressSideConfiguration.standard
        fastConfiguration.minimumRepDuration = 10
        let fast = run(sideMotion, loops: 1, configuration: fastConfiguration)
        XCTAssertTrue(fast.events.isEmpty)
        XCTAssertTrue(fast.rejections.contains { rejection in
            if case .tooFast = rejection.reason { return true }
            return false
        })
    }

    /// 3 s up, 1 s at the top and 3 s down, all of it away from the Start: longer than the 6 s a lock is held.
    @MainActor
    func testASlowPressOutlastingTheLockStillCounts() throws {
        let analyzer = ShoulderPressSideAnalyzer(epoch: 7)
        let frames = Array(repeating: start, count: 6) + Array(repeating: halfway, count: 30)
            + Array(repeating: top, count: 10) + Array(repeating: halfway, count: 30)
            + Array(repeating: start, count: 3)
        var events: [RepEvent] = []
        var rejections: [RepRejection] = []
        var locked: [Bool] = []
        for (index, angles) in frames.enumerated() {
            let analysis = analyzer.process(sideFrame(angles: angles, at: Double(index) / 10), counting: true)
            events += analysis.repEvents
            rejections += analysis.rejections
            locked.append(try XCTUnwrap(analysis.thresholds[.left]).isLocked)
        }
        XCTAssertEqual(events.count, 1)
        XCTAssertTrue(rejections.isEmpty, "\(rejections)")
        XCTAssertEqual(locked.dropFirst(30).first, true, "The lock holds early in the press.")
        XCTAssertEqual(locked.dropFirst(70).first, false, "It's dropped after 6 s away from the start.")
    }

    @MainActor
    func testCountingStopMidRepIsRecorded() {
        let analyzer = ShoulderPressSideAnalyzer(epoch: 8)
        for (index, angles) in [start, start, top, top].enumerated() {
            _ = analyzer.process(sideFrame(angles: angles, at: Double(index) / 10), counting: true)
        }
        let stopped = analyzer.process(sideFrame(angles: top, at: 0.4), counting: false)
        XCTAssertTrue(stopped.rejections.contains { rejection in
            if case .countingStopped(.reachedEnd) = rejection.reason { return true }
            return false
        })
    }

    // MARK: - Threshold lines

    @MainActor
    func testThresholdLinesFaceTheNoseOrFallBackToTheElbow() throws {
        func line(mirrored: Bool, noseVisible: Bool) throws -> ThresholdLine {
            let analysis = ShoulderPressSideAnalyzer(epoch: 9).process(
                sideFrame(angles: start, mirrored: mirrored, noseVisible: noseVisible, at: 0), counting: true)
            return try XCTUnwrap(analysis.thresholds[.left]?.topLine)
        }
        for noseVisible in [true, false] {
            let right = try line(mirrored: false, noseVisible: noseVisible)
            XCTAssertGreaterThan(right.to.x, right.from.x, "nose \(noseVisible)")
            let left = try line(mirrored: true, noseVisible: noseVisible)
            XCTAssertLessThan(left.to.x, left.from.x, "nose \(noseVisible)")
        }
    }

    @MainActor
    func testThresholdLinesSitAboveTheShoulderInForearmLengthsAndLockDuringThePress() throws {
        let analyzer = ShoulderPressSideAnalyzer(epoch: 10)
        var analysis = ExerciseAnalysis()
        for index in 0..<4 {
            analysis = analyzer.process(sideFrame(angles: start, at: Double(index) / 10), counting: true)
        }
        let atStart = try XCTUnwrap(analysis.thresholds[.left])
        let shoulderY: CGFloat = 170 + 400
        XCTAssertEqual(atStart.startLine.y, shoulderY - 1.25 * ExerciseDemoFigureView.forearm, accuracy: 0.001)
        XCTAssertEqual(atStart.topLine.y, shoulderY - 1.7 * ExerciseDemoFigureView.forearm, accuracy: 0.001)

        // The shoulder lifts during the press; the locked lines stay put.
        analysis = analyzer.process(sideFrame(angles: top, translation: CGPoint(x: 0, y: -20), at: 0.4), counting: true)
        let pressing = try XCTUnwrap(analysis.thresholds[.left])
        XCTAssertTrue(pressing.isLocked)
        XCTAssertEqual(pressing.topLine.y, atStart.topLine.y, accuracy: 0.001)
    }

    // MARK: - Facing

    /// The nose shows the facing, then drops out while the elbows sit behind the shoulders. A torso resting 8°
    /// forward must not turn into 8° back, which would read as a 16° lean.
    @MainActor
    func testLosingTheNoseDoesNotFlipTheFacingOrTheLean() throws {
        let analyzer = ShoulderPressSideAnalyzer(epoch: 23)
        let elbowBehind = ArmAngles(upperArmElevation: -100, forearmElevation: 95)
        var signals: Set<CoachingCueID> = []
        var line: ThresholdLine?
        for index in 0..<30 {
            let noseVisible = index < 10
            let analysis = analyzer.process(sideFrame(angles: noseVisible ? start : elbowBehind,
                                                      noseVisible: noseVisible, lean: -8, at: Double(index) / 10),
                                            counting: true)
            signals.formUnion(analysis.formSignals)
            line = analysis.thresholds[.left]?.topLine
        }
        XCTAssertTrue(signals.isEmpty, "\(signals)")
        let last = try XCTUnwrap(line)
        XCTAssertGreaterThan(last.to.x, last.from.x)
    }

    /// Without a nose, an elbow just behind the shoulder doesn't settle the facing; one clearly in front does.
    @MainActor
    func testAnElbowUnderTheShoulderDoesNotSettleTheFacing() throws {
        let analyzer = ShoulderPressSideAnalyzer(epoch: 24)
        let elbowUnder = ArmAngles(upperArmElevation: -92, forearmElevation: 95)
        var analysis = ExerciseAnalysis()
        for index in 0..<8 {
            analysis = analyzer.process(sideFrame(angles: elbowUnder, noseVisible: false, at: Double(index) / 10),
                                        counting: true)
        }
        XCTAssertEqual(analysis.formReadings.first { $0.label == "lean" }?.value, "–",
                       "No lean is judged while the facing is unknown.")
        for index in 8..<16 {
            analysis = analyzer.process(sideFrame(angles: start, noseVisible: false, at: Double(index) / 10),
                                        counting: true)
        }
        let line = try XCTUnwrap(analysis.thresholds[.left]?.topLine)
        XCTAssertGreaterThan(line.to.x, line.from.x)
    }

    /// A gap releases the held facing, so turning around is read afresh.
    @MainActor
    func testAGapReadsTheFacingAfresh() throws {
        let analyzer = ShoulderPressSideAnalyzer(epoch: 25)
        _ = analyzer.process(sideFrame(angles: start, at: 0), counting: true)
        let turned = analyzer.process(sideFrame(angles: start, mirrored: true, at: 1), counting: true)
        let line = try XCTUnwrap(turned.thresholds[.left]?.topLine)
        XCTAssertLessThan(line.to.x, line.from.x)
    }

    // MARK: - Camera-view hand-off

    @MainActor
    func testReportsTheTrackedPressPastTheTopForBothSidesUntilItIsCreditedOrCountingStops() {
        let analyzer = ShoulderPressSideAnalyzer(epoch: 12)
        var index = 0
        func feed(_ angles: ArmAngles?, counting: Bool = true) -> ExerciseAnalysis {
            defer { index += 1 }
            let time = Double(index) / 10
            let frame = angles.map { sideFrame(angles: $0, at: time) }
                ?? PoseFrame(pose: BodyPose(landmarks: [:], imageWidth: 1080, imageHeight: 1920), timestamp: time)
            return analyzer.process(frame, counting: counting)
        }

        for _ in 0..<5 { _ = feed(start) }
        XCTAssertNil(analyzer.attemptInProgress(), "Resting at the start is no attempt.")
        _ = feed(halfway)
        XCTAssertNil(analyzer.attemptInProgress(), "A press that hasn't reached the top doesn't carry.")
        _ = feed(top)
        _ = feed(top)
        let both = Set(BodySide.allCases)
        XCTAssertEqual(analyzer.attemptInProgress(), RepAttemptInProgress(movementStart: 0.4, reachedEnd: 0.7, sides: both),
                       "One rep here credits both sides, so both carry.")
        _ = feed(nil)
        XCTAssertEqual(analyzer.attemptInProgress()?.sides, both, "A briefly hidden arm still carries its press.")

        for _ in 0..<4 { _ = feed(top) }
        _ = feed(start)
        XCTAssertEqual(feed(start).repEvents.count, 1)
        XCTAssertNil(analyzer.attemptInProgress(), "A credited return leaves nothing to carry.")

        for _ in 0..<3 { _ = feed(start) }
        _ = feed(top)
        _ = feed(top)
        XCTAssertNotNil(analyzer.attemptInProgress())
        _ = feed(nil, counting: false)
        XCTAssertNil(analyzer.attemptInProgress(), "Counting stopped while the arm was hidden, so its press is lost.")
    }

    @MainActor
    func testAResumedPressCountsOnceWhenTheTrackedArmReachesTheStart() {
        let analyzer = warmedAtTheTop(epoch: 13)
        XCTAssertNil(analyzer.attemptInProgress())

        analyzer.resume(RepAttemptInProgress(movementStart: -1, reachedEnd: -0.5, sides: Set(BodySide.allCases)))
        XCTAssertEqual(analyzer.attemptInProgress(),
                       RepAttemptInProgress(movementStart: -1, reachedEnd: -0.5, sides: Set(BodySide.allCases)))

        var reps: [RepEvent] = []
        for (offset, angles) in ([halfway] + Array(repeating: start, count: 12)).enumerated() {
            reps += analyzer.process(sideFrame(angles: angles, at: Double(3 + offset) / 10), counting: true).repEvents
        }
        XCTAssertEqual(reps, [RepEvent(epoch: 13, timestamp: 0.5, sides: Set(BodySide.allCases))])
    }

    @MainActor
    func testAOneArmFrontPressDoesNotCarrySideOn() {
        for arm in BodySide.allCases {
            let analyzer = warmedAtTheTop(epoch: 13)
            analyzer.resume(RepAttemptInProgress(movementStart: -1, reachedEnd: -0.5, sides: [arm]))
            XCTAssertNil(analyzer.attemptInProgress(), "Only the \(arm) arm reached the top.")
            var reps: [RepEvent] = []
            for index in 3..<15 {
                reps += analyzer.process(sideFrame(angles: start, at: Double(index) / 10), counting: true).repEvents
            }
            XCTAssertTrue(reps.isEmpty, "\(arm)")
        }
    }

    @MainActor
    func testAResumedPressAlreadyBackAtTheStartCountsOnTheNextCountingFrameOnly() {
        func run(firstFrameCounting: Bool) -> [RepEvent] {
            let analyzer = ShoulderPressSideAnalyzer(epoch: 14)
            for (index, angles) in [top, top, halfway, start, start, start].enumerated() {
                _ = analyzer.process(sideFrame(angles: angles, at: Double(index) / 10), counting: true)
            }
            analyzer.resume(RepAttemptInProgress(movementStart: -1, reachedEnd: 0.1, sides: Set(BodySide.allCases)))
            var reps = analyzer.process(sideFrame(angles: start, at: 0.6), counting: firstFrameCounting).repEvents
            for index in 7..<20 {
                reps += analyzer.process(sideFrame(angles: start, at: Double(index) / 10), counting: true).repEvents
            }
            return reps
        }

        XCTAssertEqual(run(firstFrameCounting: true), [RepEvent(epoch: 14, timestamp: 0.6, sides: Set(BodySide.allCases))])
        XCTAssertEqual(run(firstFrameCounting: false), [], "A counting stop drops the carried press.")
    }

    @MainActor
    func testResumeIgnoresAStartSeenBeforeTheCarriedTop() {
        let analyzer = ShoulderPressSideAnalyzer(epoch: 16)
        for (index, angles) in [start, start, start, halfway, halfway].enumerated() {
            _ = analyzer.process(sideFrame(angles: angles, at: Double(index) / 10), counting: true)
        }
        analyzer.resume(RepAttemptInProgress(movementStart: -1, reachedEnd: 0.35, sides: Set(BodySide.allCases)))
        XCTAssertNil(analyzer.attemptInProgress())
        var reps: [RepEvent] = []
        for index in 5..<15 {
            reps += analyzer.process(sideFrame(angles: start, at: Double(index) / 10), counting: true).repEvents
        }
        XCTAssertTrue(reps.isEmpty)
    }

    @MainActor
    func testAPressRaisedFromTheFrontCountsWhenLoweredSideOn() throws {
        let analyzer = ShoulderPressAnalyzer(epoch: 17)
        for index in 0..<8 {
            _ = analyzer.process(frontFrame(atTop: index >= 5, at: Double(index) / 10), counting: true)
        }
        let carried = try XCTUnwrap(analyzer.attemptInProgress())
        XCTAssertEqual(carried, RepAttemptInProgress(movementStart: 0.4, reachedEnd: 0.6, sides: Set(BodySide.allCases)))

        let turned = ShoulderPressSideAnalyzer(epoch: 18)
        for index in 8..<15 {
            _ = turned.process(sideFrame(angles: top, at: Double(index) / 10), counting: true)
        }
        turned.resume(carried)
        var reps: [RepEvent] = []
        for index in 15..<24 {
            reps += turned.process(sideFrame(angles: start, at: Double(index) / 10), counting: true).repEvents
        }
        XCTAssertEqual(reps.count, 1)
    }

    @MainActor
    func testAPressRaisedSideOnCountsWhenLoweredFacingThePhone() throws {
        let analyzer = ShoulderPressSideAnalyzer(epoch: 19)
        for index in 0..<8 {
            _ = analyzer.process(sideFrame(angles: index >= 5 ? top : start, at: Double(index) / 10), counting: true)
        }
        let carried = try XCTUnwrap(analyzer.attemptInProgress())

        let turned = ShoulderPressAnalyzer(epoch: 20)
        for index in 8..<15 {
            _ = turned.process(frontFrame(atTop: true, at: Double(index) / 10), counting: true)
        }
        XCTAssertNil(turned.attemptInProgress(), "The warm-up never saw this press start.")
        turned.resume(carried)
        var reps: [RepEvent] = []
        for index in 15..<24 {
            reps += turned.process(frontFrame(atTop: false, at: Double(index) / 10), counting: true).repEvents
        }
        XCTAssertEqual(reps.map(\.sides), [Set(BodySide.allCases)])
        XCTAssertNil(turned.attemptInProgress())
    }

    @MainActor
    func testTheFrontViewDropsACarriedPressAtACountingStopAndIgnoresAnEarlierStart() {
        let analyzer = ShoulderPressAnalyzer(epoch: 21)
        for index in 0..<8 {
            _ = analyzer.process(frontFrame(atTop: index >= 5, at: Double(index) / 10), counting: true)
        }
        XCTAssertNotNil(analyzer.attemptInProgress())
        _ = analyzer.process(PoseFrame(pose: BodyPose(landmarks: [:], imageWidth: 1080, imageHeight: 1920),
                                       timestamp: 0.8), counting: false)
        XCTAssertNil(analyzer.attemptInProgress())

        let sawStart = ShoulderPressAnalyzer(epoch: 22)
        for index in 0..<4 {
            _ = sawStart.process(frontFrame(atTop: false, at: Double(index) / 10), counting: true)
        }
        sawStart.resume(RepAttemptInProgress(movementStart: -1, reachedEnd: 0.35, sides: Set(BodySide.allCases)))
        XCTAssertNil(sawStart.attemptInProgress(), "This view saw the start before that top.")
    }

    // MARK: - Fixtures

    private struct Run {
        var events: [RepEvent] = []
        var rejections: [RepRejection] = []
        var forms: [RepForm] = []
        var signals: [Set<CoachingCueID>] = []
        var formReadings: [FormReading] = []
    }

    /// A straight arm raised `elevation` degrees above horizontal, forward of the body below 90 and behind it above.
    private func straight(_ elevation: Double) -> ArmAngles {
        ArmAngles(upperArmElevation: elevation, forearmElevation: elevation)
    }

    /// One press from `from` (the guide's start by default) to `end` and back, holding each end.
    private func press(from: ArmAngles? = nil, to end: ArmAngles, lowering: TimeInterval = 1.5) -> ArmMotion {
        let rest = from ?? start
        return ArmMotion(keyframes: [
            ArmKeyframe(angles: rest, moveDuration: 0, holdDuration: 1.0, stepIndex: 0),
            ArmKeyframe(angles: end, moveDuration: 1.0, holdDuration: 1.0, stepIndex: 1),
            ArmKeyframe(angles: rest, moveDuration: lowering, holdDuration: 0.5, stepIndex: 2)
        ])
    }

    @MainActor
    private func warmedAtTheTop(epoch: Int) -> ShoulderPressSideAnalyzer {
        let analyzer = ShoulderPressSideAnalyzer(epoch: epoch)
        for index in 0..<3 {
            _ = analyzer.process(sideFrame(angles: top, at: Double(index) / 10), counting: true)
        }
        return analyzer
    }

    @MainActor
    private func run(_ motion: ArmMotion, loops: Int = 3, speed: Double = 1, scale: CGFloat = 1,
                     upperArm: CGFloat = 1, forearm: CGFloat = 1, rightArm: Bool = false,
                     mirrored: Bool = false, hips: Bool = true,
                     estimatedJoints: Set<LandmarkType> = [],
                     lean: (TimeInterval) -> Double = { _ in 0 },
                     configuration: ShoulderPressSideConfiguration = .standard) -> Run {
        let analyzer = ShoulderPressSideAnalyzer(epoch: 1, configuration: configuration)
        var result = Run()
        let sampleCount = Int(ceil(motion.duration * Double(loops) * 10 / speed))
        for index in 0..<sampleCount {
            let time = Double(index) / 10
            let frame = sideFrame(angles: motion.sample(at: time * speed).angles, scale: scale, upperArm: upperArm,
                                  forearm: forearm, mirrored: mirrored, rightArm: rightArm, hips: hips,
                                  lean: lean(time), estimatedJoints: estimatedJoints, at: time)
            let analysis = analyzer.process(frame, counting: true)
            result.events += analysis.repEvents
            result.rejections += analysis.rejections
            result.forms += analysis.repForms
            result.signals.append(analysis.formSignals)
            result.formReadings = analysis.formReadings
        }
        return result
    }

    /// The front guide's start or top position.
    @MainActor
    private func frontFrame(atTop: Bool, at time: TimeInterval) -> PoseFrame {
        ReadyPoseFixtures.demoFrame(front, motionTime: atTop ? 2.2 : 0, at: time)
    }

    /// A profile with one arm visible. `lean` tips the torso back from the hip, in degrees.
    @MainActor
    private func sideFrame(angles: ArmAngles, scale: CGFloat = 1, upperArm: CGFloat = 1, forearm: CGFloat = 1,
                           mirrored: Bool = false, rightArm: Bool = false, hips: Bool = true,
                           noseVisible: Bool = true, translation: CGPoint = .zero, lean: Double = 0,
                           estimatedJoints: Set<LandmarkType> = [], at time: TimeInterval) -> PoseFrame {
        let hip = CGPoint(x: 150, y: 300)
        let torso: CGFloat = 130
        let radians = lean * .pi / 180
        let shoulder = CGPoint(x: hip.x - torso * CGFloat(sin(radians)), y: hip.y - torso * CGFloat(cos(radians)))
        let arm = ArmMotion.place(shoulder: shoulder, outward: 1,
                                  upperArm: ExerciseDemoFigureView.upperArm * upperArm,
                                  forearm: ExerciseDemoFigureView.forearm * forearm,
                                  angles: angles)
        let selected: BodySide = rightArm ? .right : .left
        var joints: [LandmarkType: CGPoint] = [
            selected.shoulder: shoulder,
            selected.elbow: arm.elbow,
            selected.wrist: arm.wrist
        ]
        if hips { joints[selected.hip] = hip }
        if noseVisible { joints[.nose] = CGPoint(x: shoulder.x + 14, y: shoulder.y - 34) }

        let landmarks = Dictionary(uniqueKeysWithValues: joints.map { type, point in
            let x = mirrored ? 300 - point.x : point.x
            return (type, Landmark(type: type, normalizedLocation: .zero,
                                   imageLocation: CGPoint(x: x * scale + 300 + translation.x,
                                                          y: point.y * scale + 400 + translation.y), confidence: 0.9))
        })
        return PoseFrame(pose: BodyPose(landmarks: landmarks, imageWidth: 1080, imageHeight: 1920),
                         timestamp: time, estimatedJoints: estimatedJoints)
    }
}
