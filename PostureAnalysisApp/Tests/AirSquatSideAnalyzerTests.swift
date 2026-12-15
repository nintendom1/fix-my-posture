import XCTest
@testable import PostureAnalysisApp

/// Side-on frames here are described by the depth signal itself: `ratio` is the hip's height above the knee in thigh
/// lengths, 1 standing and about 0.2 with the thighs near level.
final class AirSquatSideAnalyzerTests: XCTestCase {
    private var front: ExerciseDefinition { AirSquatExercise.definition() }
    private var side: ExerciseDefinition { AirSquatExercise.definition(view: .side) }
    private let both = Set(BodySide.allCases)

    // MARK: - Definitions

    func testFrontDefinitionKeepsItsSetupGuideAndCoachingCopy() {
        let exercise = front
        XCTAssertEqual(exercise.id, ExerciseID(rawValue: "air_squat"))
        XCTAssertEqual(exercise.displayName, "Air Squat")
        XCTAssertEqual(exercise.presentation, ExercisePresentation(
            shortName: "Air Squat",
            muscles: ["Legs", "Glutes"],
            filterGroups: [.lower, .bodyweight],
            gradient: ExerciseGradient(token: .squat, stops: ["#ff6f91", "#ffa36c"], angle: 135),
            symbolName: "figure.strengthtraining.traditional",
            equipmentLine: "Bodyweight",
            cameraSetupLine: "Front or side-on, full body",
            watchesFor: [
                WatchItem(cueID: .squatDeeper, text: "Depth of each squat"),
                WatchItem(cueID: .squatKneesOut, text: "Knees tracking outward"),
                WatchItem(cueID: .squatStandUp, text: "Standing fully between reps")
            ]
        ))
        XCTAssertEqual(exercise.spokenName, "air squat")
        XCTAssertEqual(exercise.sets, 2)
        XCTAssertEqual(exercise.targetReps, 15...15)
        XCTAssertEqual(exercise.autoCompleteReps, 15)
        XCTAssertNil(exercise.targetRangeAnnouncementReps)
        XCTAssertEqual(exercise.restSeconds, 60)
        XCTAssertEqual(exercise.requiredJoints,
                       [.leftHip, .rightHip, .leftKnee, .rightKnee, .leftAnkle, .rightAnkle])
        XCTAssertEqual(exercise.anyOfRequiredJoints, [])
        XCTAssertEqual(exercise.focusSegments, [
            FocusSegment(from: .leftHip, to: .leftKnee, style: .limb),
            FocusSegment(from: .leftKnee, to: .leftAnkle, style: .limb),
            FocusSegment(from: .rightHip, to: .rightKnee, style: .limb),
            FocusSegment(from: .rightKnee, to: .rightAnkle, style: .limb),
            FocusSegment(from: .leftHip, to: .rightHip, style: .reference),
            FocusSegment(from: .leftShoulder, to: .rightShoulder, style: .reference)
        ])
        XCTAssertNil(exercise.headroomArmLengths)
        XCTAssertFalse(exercise.countsArmsIndependently)
        XCTAssertEqual(exercise.setupLine,
                       "Face the phone and step back until your whole body is in view, feet about shoulder-width apart.")
        XCTAssertEqual(exercise.voiceAliases, ["air squats", "air squat", "squats", "squat", "bodyweight squats"])
        XCTAssertEqual(exercise.cameraView, .front)
        XCTAssertEqual(exercise.views, [.front, .side])
        XCTAssertFalse(exercise.startsByHolding)
        XCTAssertEqual(exercise.equipment, .bodyweight)
        XCTAssertEqual(exercise.plantedJoints, [.leftAnkle, .rightAnkle])
        XCTAssertEqual(exercise.motionEnvelope, MotionEnvelope(above: 0.4, below: 2.4, outward: 0.3))

        XCTAssertEqual(exercise.guide.summary, "2 sets × 15 reps · No equipment · Whole body in view")
        XCTAssertEqual(exercise.guide.steps, [
            GuideStep(title: "Start", detail: "Face the phone and step back until your whole body is in view. Stand tall with your feet about shoulder-width apart."),
            GuideStep(title: "Squat", detail: "Push your hips back and bend your knees until your thighs are about level with the floor, knees over your toes."),
            GuideStep(title: "Stand", detail: "Drive through your heels to stand all the way up. That's one rep.")
        ])
        XCTAssertEqual(exercise.guide.tip,
                       "Say \u{201C}start\u{201D} or tap Start when you're ready; standing still won't start the set.")
        XCTAssertEqual(exercise.guide.walkthrough,
                       "This is the air squat. Face the phone and step back until your whole body is in view. "
                        + "Stand tall with your feet about shoulder-width apart. "
                        + "Push your hips back and bend your knees until your thighs are about level with the floor, keeping your knees over your toes. "
                        + "Then drive through your heels to stand all the way up. That's one rep.")
        XCTAssertEqual(exercise.guide.startPositionInstruction, "Stand tall, feet shoulder-width apart")
        XCTAssertEqual(exercise.guide.motion.topLegs, LegPose(hipDrop: 0.9, kneeSpread: 0.3))

        let legs: Set<LandmarkType> = [.leftHip, .rightHip, .leftKnee, .rightKnee]
        XCTAssertEqual(exercise.coachingCues, [
            .corrective(.squatDeeper, "Squat a little deeper.", trigger: .perRep, priority: 50, joints: legs),
            .corrective(.squatStandUp, "Stand all the way up.", trigger: .perRep, priority: 40, joints: legs),
            .corrective(.squatKneesOut, "Keep your knees in line with your toes.", trigger: .continuous, priority: 20,
                        joints: [.leftKnee, .rightKnee, .leftAnkle, .rightAnkle]),
            .corrective(.squatChestUp, "Keep your chest up.", trigger: .continuous, priority: 10,
                        joints: [.leftShoulder, .rightShoulder, .leftHip, .rightHip])
        ])
        XCTAssertEqual(exercise.reminders.map(\.text),
                       ["Weight in your heels.", "Brace your core.", "Breathe in on the way down."])
        XCTAssertTrue(exercise.makeAnalyzer(1) is AirSquatAnalyzer)
    }

    func testInViewSideSharesIdentityAndDoseAndBuildsSideDefinition() throws {
        var exercise = front
        exercise.sets = 3
        exercise.targetReps = 8...8
        exercise.autoCompleteReps = 8
        let side = exercise.inView(.side)
        XCTAssertEqual(side.cameraView, .side)
        XCTAssertEqual(side.id, exercise.id)
        XCTAssertEqual(side.displayName, exercise.displayName)
        XCTAssertEqual(side.presentation, exercise.presentation)
        XCTAssertEqual(side.spokenName, exercise.spokenName)
        XCTAssertEqual(side.voiceAliases, exercise.voiceAliases)
        XCTAssertEqual(side.sets, 3)
        XCTAssertEqual(side.targetReps, 8...8)
        XCTAssertEqual(side.autoCompleteReps, 8)
        XCTAssertEqual(side.restSeconds, exercise.restSeconds)
        XCTAssertEqual(side.startsByHolding, exercise.startsByHolding)
        XCTAssertEqual(side.equipment, exercise.equipment)
        XCTAssertEqual(side.reminders, exercise.reminders)
        XCTAssertEqual(side.requiredJoints, [])
        XCTAssertEqual(side.anyOfRequiredJoints, [
            [.leftShoulder, .leftHip, .leftKnee, .leftAnkle], [.rightShoulder, .rightHip, .rightKnee, .rightAnkle]
        ])
        XCTAssertEqual(side.setupLine,
                       "Stand side-on to the phone with your whole body in view. The leg nearer the phone is counted.")
        XCTAssertEqual(side.coachingCues.map(\.id), [.squatDeeper, .squatStandUp, .squatChestUp])
        XCTAssertEqual(side.coachingCues.last?.text, "Keep your chest up.")
        XCTAssertEqual(side.coachingCues.last?.trigger, .perRep)
        XCTAssertEqual(CoachingCueID.squatChestUp.rawValue, "squat.chest_up")
        XCTAssertTrue(side.makeAnalyzer(1) is AirSquatSideAnalyzer)
        XCTAssertEqual(try XCTUnwrap(side.buildView?(.front)).cameraView, .front)
        XCTAssertEqual(try XCTUnwrap(exercise.buildView?(.side)).cameraView, .side)
    }

    func testDiagnosticsRebuildEachViewWithItsOwnConfiguration() throws {
        var tuning = AirSquatSideConfiguration.standard
        tuning.squatMaxRatio = 0.4
        let exercise = AirSquatExercise.definition(view: .side, sideConfiguration: tuning)
        let rebuilt = try XCTUnwrap(exercise.diagnostics).rebuild(JSONEncoder().encode(tuning))
        XCTAssertEqual(rebuilt.cameraView, .side)
        XCTAssertEqual(rebuilt.id, exercise.id)
        let json = try XCTUnwrap(rebuilt.diagnostics).configurationJSON
        XCTAssertEqual(try JSONDecoder().decode(AirSquatSideConfiguration.self, from: Data(json.utf8)), tuning)

        let frontRebuilt = try XCTUnwrap(front.diagnostics)
            .rebuild(JSONEncoder().encode(AirSquatConfiguration.standard))
        XCTAssertEqual(frontRebuilt.cameraView, .front)
    }

    func testSideThresholdsMatchTheFrontViews() {
        XCTAssertEqual(AirSquatSideConfiguration.standard.standMinRatio, AirSquatConfiguration.standard.standMinRatio)
        XCTAssertEqual(AirSquatSideConfiguration.standard.squatMaxRatio, AirSquatConfiguration.standard.squatMaxRatio)
        XCTAssertEqual(AirSquatSideConfiguration.standard.minimumRepDuration,
                       AirSquatConfiguration.standard.minimumRepDuration)
    }

    // MARK: - Counting

    @MainActor
    func testGuideDemonstrationCountsOneRepPerLoopWithNoCuesFacingEitherWay() {
        for mirrored in [false, true] {
            let exercise = side
            let analyzer = exercise.makeAnalyzer(1)
            var result = Run()
            for index in 0..<Int(exercise.guide.motion.duration * 30) {
                let time = Double(index) / 10
                result.add(analyzer.process(ReadyPoseFixtures.demoFrame(exercise, motionTime: time, at: time,
                                                                        mirrored: mirrored), counting: true))
            }
            XCTAssertEqual(result.events.count, 3, "mirrored \(mirrored)")
            XCTAssertEqual(result.forms.map(\.flags), [[], [], []], "mirrored \(mirrored)")
            XCTAssertTrue(result.signals.allSatisfy(\.isEmpty))
        }
    }

    func testCountsAtHalfAndDoubleSpeedWithFifteenPercentLegVariationFromEitherSide() {
        let proportions: [(thigh: CGFloat, shin: CGFloat)] = [(0.85, 1.15), (1.15, 0.85), (0.85, 0.85), (1.15, 1.15)]
        for speed in [0.5, 2.0] {
            for proportion in proportions {
                for rightLeg in [false, true] {
                    var body = Body()
                    body.thigh = proportion.thigh
                    body.shin = proportion.shin
                    body.scale = CGFloat(speed)
                    body.rightLeg = rightLeg
                    body.mirrored = rightLeg
                    body.kneeTravel = 30
                    let result = run(ramp([1, 0.2, 1], speed: speed) + ramp([1, 0.2, 1], speed: speed), body: body)
                    let label = "speed \(speed), thigh \(proportion.thigh), shin \(proportion.shin), right \(rightLeg)"
                    XCTAssertEqual(result.events.count, 2, label)
                    XCTAssertTrue(result.events.allSatisfy { $0.sides == both },
                                  "Each near-leg rep credits both sides. \(label)")
                }
            }
        }
    }

    func testTheSquatLineSitsAtFortyFiveHundredths() {
        XCTAssertEqual(run(ramp([1, 0.44, 1])).events.count, 1)
        let shallow = run(ramp([1, 0.46, 1]))
        XCTAssertTrue(shallow.events.isEmpty)
        XCTAssertEqual(shallow.forms.map(\.flags), [[.squatDeeper]])
    }

    func testTheStandLineSitsAtEightyFiveHundredths() {
        XCTAssertEqual(run(ramp([1, 0.2, 0.86])).events.count, 1)
        XCTAssertTrue(run(ramp([1, 0.2, 0.84])).events.isEmpty)
    }

    func testEightRepsReturningJustInsideTheStandLineAllCount() {
        var ratios = ramp([1, 0.2, 0.86])
        for _ in 0..<7 { ratios += ramp([0.86, 0.2, 0.86]) }
        XCTAssertEqual(run(ratios).events.count, 8)
    }

    func testSquattingAgainFromHalfwayCountsOnceAndAsksToStandUp() {
        let result = run(ramp([1, 0.2, 0.65, 0.2, 1]))
        XCTAssertEqual(result.events.count, 1, "Only standing all the way up ends a rep.")
        XCTAssertEqual(result.forms.map(\.flags), [[.squatStandUp], []])
    }

    // MARK: - Form coaching

    func testChestCueSitsAtFiftyFiveDegreesAndFacingEitherWay() {
        for mirrored in [false, true] {
            var body = Body()
            body.mirrored = mirrored
            let ratios = ramp([1, 0.2, 1])
            let leaning = run(ratios, body: body, pitch: { $0 < 0.5 ? 56 : 5 })
            XCTAssertEqual(leaning.forms.map(\.flags), [[.squatChestUp]], "mirrored \(mirrored)")
            XCTAssertEqual(leaning.events.count, 1, "Form coaching does not change counting.")
            XCTAssertEqual(run(ratios, body: body, pitch: { $0 < 0.5 ? 54 : 5 }).forms.map(\.flags), [[]],
                           "mirrored \(mirrored)")
        }
    }

    func testChestIsJudgedAtTheDeepestPointOnly() {
        // A deep lean on the way down and up, upright at the bottom.
        let result = run(ramp([1, 0.2, 1]), pitch: { $0 > 0.3 && $0 < 0.8 ? 70 : 30 })
        XCTAssertEqual(result.forms.map(\.flags), [[]])
    }

    func testThereIsNoChestCueOrLeanReadingWithoutTheShoulder() throws {
        var body = Body()
        body.shoulder = false
        let result = run(ramp([1, 0.2, 1]), body: body, pitch: { _ in 70 })
        XCTAssertEqual(result.events.count, 1)
        XCTAssertEqual(result.forms.map(\.flags), [[]])
        XCTAssertEqual(try XCTUnwrap(result.formReadings.first { $0.label == "lean" }).value, "–")
    }

    func testEveryFormArrivesBeforeItsRepWithExactlyTwoSamplesAtEachEnd() {
        let rep = Array(repeating: 0.65, count: 5) + [0.2, 0.2] + Array(repeating: 0.65, count: 5) + [1, 1]
        let result = run(Array(repeating: 1, count: 6) + rep + rep + rep)
        XCTAssertEqual(result.events.count, 3)
        XCTAssertEqual(result.forms.count, 3)
        for (form, event) in zip(result.forms, result.events) {
            XCTAssertLessThan(form.timestamp, event.timestamp)
        }
    }

    func testOneStraySampleAwayFromStandingIsNotAnAttempt() {
        let result = run(Array(repeating: 1, count: 6) + [0.6] + Array(repeating: 1, count: 6))
        XCTAssertTrue(result.forms.isEmpty, "\(result.forms)")
    }

    func testEstimatedNearJointSkipsFormButDoesNotStopCounting() {
        for joint in [LandmarkType.leftShoulder, .leftHip, .leftKnee, .leftAnkle] {
            var body = Body()
            body.estimated = [joint]
            let result = run(ramp([1, 0.2, 0.65, 0.2, 1]), body: body, pitch: { _ in 70 })
            XCTAssertEqual(result.events.count, 1, "\(joint)")
            XCTAssertTrue(result.forms.isEmpty, "\(joint)")
            XCTAssertTrue(result.signals.allSatisfy(\.isEmpty), "\(joint)")
        }
    }

    // MARK: - Losing an attempt

    func testSwitchingLegsMidRepWithoutAGapKeepsTheRep() {
        let analyzer = AirSquatSideAnalyzer(epoch: 4)
        var result = Run()
        var sidesRead: [BodySide] = []
        let ratios = ramp([1, 0.2, 1])
        for (index, ratio) in ratios.enumerated() {
            var body = Body()
            // From halfway down, only the other leg is visible.
            body.rightLeg = index >= 16
            let analysis = analyzer.process(frame(ratio, body: body, at: Double(index) / 10), counting: true)
            sidesRead += analysis.readings.keys
            result.add(analysis)
        }
        XCTAssertEqual(sidesRead.last, .right)
        XCTAssertEqual(result.events.map(\.sides), [both])
        XCTAssertTrue(result.rejections.isEmpty, "\(result.rejections)")
        XCTAssertEqual(result.forms.map(\.flags), [[]])
    }

    /// The far leg stands a little higher in the picture. Read against the near leg's knee height, its squat would
    /// look shallow.
    func testTheFarLegsSquatReadsTheSameDepthAfterASwitch() throws {
        let analyzer = AirSquatSideAnalyzer(epoch: 4)
        var result = Run()
        var deepest = 1.0
        for (index, ratio) in ramp([1, 0.2, 1]).enumerated() {
            var body = Body()
            if index >= 12 {
                body.rightLeg = true
                body.translation = CGPoint(x: 30, y: -30)
            }
            let analysis = analyzer.process(frame(ratio, body: body, at: Double(index) / 10), counting: true)
            if let reading = analysis.readings.values.first { deepest = min(deepest, reading.signal) }
            result.add(analysis)
        }
        XCTAssertEqual(deepest, 0.2, accuracy: 0.02)
        XCTAssertEqual(result.events.count, 1)
    }

    func testALegThatFlickersAtTheBottomNeitherSwitchesNorLosesTheRep() {
        let analyzer = AirSquatSideAnalyzer(epoch: 4)
        var result = Run()
        for (index, ratio) in ramp([1, 0.2, 1]).enumerated() {
            var body = Body()
            body.rightLeg = ratio < 0.5 && index.isMultiple(of: 2)
            result.add(analyzer.process(frame(ratio, body: body, at: Double(index) / 10), counting: true))
        }
        XCTAssertEqual(result.events.count, 1)
        XCTAssertTrue(result.rejections.isEmpty, "\(result.rejections)")
    }

    func testASwitchAfterAGapRejectsTheAttempt() {
        let analyzer = AirSquatSideAnalyzer(epoch: 4)
        var result = Run()
        for index in 0...12 {
            result.add(analyzer.process(frame(index <= 5 ? 1 : 0.2, at: Double(index) / 10), counting: true))
        }
        var turned = Body()
        turned.rightLeg = true
        for index in 20...30 {
            result.add(analyzer.process(frame(1, body: turned, at: Double(index) / 10), counting: true))
        }
        XCTAssertTrue(result.rejections.contains { rejection in
            if case .sideSwitched(.reachedEnd) = rejection.reason { return true }
            return false
        })
        XCTAssertTrue(result.events.isEmpty)
    }

    func testGapRejectsTheAttemptAndCountsAfterReacquiringAMovedPose() {
        let analyzer = AirSquatSideAnalyzer(epoch: 5)
        var result = Run()
        for index in 0...12 {
            result.add(analyzer.process(frame(index <= 5 ? 1 : 0.2, at: Double(index) / 10), counting: true))
        }
        var moved = Body()
        moved.scale = 1.3
        moved.translation = CGPoint(x: 140, y: -90)
        for index in 20...43 {
            let ratio: Double = index <= 25 || index >= 34 ? 1 : 0.2
            result.add(analyzer.process(frame(ratio, body: moved, at: Double(index) / 10), counting: true))
        }
        XCTAssertTrue(result.rejections.contains { rejection in
            if case .trackingGap(_, _, .reachedEnd) = rejection.reason { return true }
            return false
        })
        XCTAssertEqual(result.events.count, 1)
    }

    func testAfterAGapTheMoreVisibleLegIsChosenWithoutCarryingHalfARep() throws {
        let analyzer = AirSquatSideAnalyzer(epoch: 6)
        for index in 0...12 {
            _ = analyzer.process(frame(index <= 5 ? 1 : 0.2, at: Double(index) / 10), counting: true)
        }
        // Turned around: the right leg is now a little clearer than the left, by less than the switch margin.
        func turned(_ ratio: Double, at time: TimeInterval) -> PoseFrame {
            var near = Body()
            near.rightLeg = true
            near.mirrored = true
            var far = Body()
            far.mirrored = true
            far.confidence = 0.8
            let landmarks = frame(ratio, body: far, at: time).pose.landmarks
                .merging(frame(ratio, body: near, at: time).pose.landmarks) { _, new in new }
            return PoseFrame(pose: BodyPose(landmarks: landmarks, imageWidth: 1080, imageHeight: 1920), timestamp: time)
        }
        var events: [RepEvent] = []
        for index in 20...25 {
            let analysis = analyzer.process(turned(1, at: Double(index) / 10), counting: true)
            XCTAssertEqual(Array(analysis.readings.keys), [.right], "frame \(index)")
            events += analysis.repEvents
        }
        XCTAssertTrue(events.isEmpty)
        for index in 26...43 {
            events += analyzer.process(turned(index >= 34 ? 1 : 0.2, at: Double(index) / 10), counting: true).repEvents
        }
        XCTAssertEqual(events.count, 1)
    }

    func testATooFastReturnIsRejected() {
        var configuration = AirSquatSideConfiguration.standard
        configuration.minimumRepDuration = 10
        let fast = run(ramp([1, 0.2, 1]), configuration: configuration)
        XCTAssertTrue(fast.events.isEmpty)
        XCTAssertTrue(fast.rejections.contains { rejection in
            if case .tooFast = rejection.reason { return true }
            return false
        })
    }

    /// Three seconds down and up, with a pause at the bottom that is short of or well past the 8 s lock.
    func testASlowSquatWithAPauseAtTheBottomCountsOnce() {
        for pause in [30, 100] {
            let down = (1...30).map { 1 - 0.8 * Double($0) / 30 }
            let standing = Array(repeating: 1.0, count: 10)
            let result = run(standing + down + Array(repeating: 0.2, count: pause) + down.reversed() + standing)
            XCTAssertEqual(result.events.map(\.sides), [both], "pause \(pause)")
            XCTAssertTrue(result.rejections.isEmpty, "pause \(pause): \(result.rejections)")
            XCTAssertEqual(result.forms.map(\.flags), [[]], "pause \(pause)")
        }
    }

    func testCountingStopMidRepIsRecorded() {
        let analyzer = AirSquatSideAnalyzer(epoch: 8)
        for (index, ratio) in [1, 1, 0.2, 0.2].enumerated() {
            _ = analyzer.process(frame(ratio, at: Double(index) / 10), counting: true)
        }
        let stopped = analyzer.process(frame(0.2, at: 0.4), counting: false)
        XCTAssertTrue(stopped.rejections.contains { rejection in
            if case .countingStopped(.reachedEnd) = rejection.reason { return true }
            return false
        })
    }

    // MARK: - Threshold lines

    func testThresholdLinesSitAtHipHeightInThighLengthsAndLockDuringTheSquat() throws {
        let analyzer = AirSquatSideAnalyzer(epoch: 10)
        var analysis = ExerciseAnalysis()
        for index in 0..<4 {
            analysis = analyzer.process(frame(1, at: Double(index) / 10), counting: true)
        }
        let standing = try XCTUnwrap(analysis.thresholds[.left])
        let kneeY: CGFloat = 900 - 90
        XCTAssertEqual(standing.startLine.y, kneeY - 0.85 * 100, accuracy: 0.001)
        XCTAssertEqual(standing.topLine.y, kneeY - 0.45 * 100, accuracy: 0.001)
        XCTAssertEqual(standing.startLine.label, "Stand ↑")
        XCTAssertEqual(standing.topLine.label, "Squat ↓")

        var shifted = Body()
        shifted.translation = CGPoint(x: 0, y: 12)
        analysis = analyzer.process(frame(0.2, body: shifted, at: 0.4), counting: true)
        let squatting = try XCTUnwrap(analysis.thresholds[.left])
        XCTAssertTrue(squatting.isLocked)
        XCTAssertEqual(squatting.topLine.y, standing.topLine.y, accuracy: 0.001)
    }

    func testThresholdLinesReachBehindThePersonWhicheverWayTheyFace() throws {
        for noseVisible in [true, false] {
            for mirrored in [false, true] {
                var body = Body()
                body.mirrored = mirrored
                body.nose = noseVisible
                let analysis = AirSquatSideAnalyzer(epoch: 9).process(frame(0.3, body: body, at: 0), counting: true)
                let line = try XCTUnwrap(analysis.thresholds[.left]?.topLine)
                let ankleX: CGFloat = 500
                let behind = mirrored ? line.from.x - ankleX : ankleX - line.from.x
                XCTAssertEqual(behind, 120, accuracy: 0.001, "nose \(noseVisible), mirrored \(mirrored)")
            }
        }
    }

    func testTheFacingHoldsWhenTheNoseCrossesTheShoulderUntilAGap() throws {
        let analyzer = AirSquatSideAnalyzer(epoch: 11)
        /// How far the Squat line reaches toward smaller x from the ankle.
        func reach(_ ratio: Double, noseOffset: CGFloat, at index: Int) throws -> CGFloat {
            var body = Body()
            body.noseOffset = noseOffset
            let analysis = analyzer.process(frame(ratio, body: body, at: Double(index) / 10), counting: true)
            return 500 - (try XCTUnwrap(analysis.thresholds[.left]?.topLine)).from.x
        }

        for index in 0..<5 { XCTAssertEqual(try reach(1, noseOffset: 14, at: index), 120, accuracy: 0.001) }
        for index in 5..<10 { XCTAssertEqual(try reach(0.2, noseOffset: -14, at: index), 120, accuracy: 0.001) }
        XCTAssertEqual(try reach(1, noseOffset: -14, at: 20), -120, accuracy: 0.001, "A gap reads the facing again.")
    }

    // MARK: - Camera-view hand-off

    func testReportsASquatPastTheLineForBothSidesUntilItIsCreditedOrCountingStops() {
        let analyzer = AirSquatSideAnalyzer(epoch: 12)
        var index = 0
        func feed(_ ratio: Double?, counting: Bool = true) -> ExerciseAnalysis {
            defer { index += 1 }
            let time = Double(index) / 10
            return analyzer.process(ratio.map { frame($0, at: time) } ?? empty(at: time), counting: counting)
        }

        for _ in 0..<5 { _ = feed(1) }
        XCTAssertNil(analyzer.attemptInProgress(), "Standing is no attempt.")
        _ = feed(0.65)
        XCTAssertNil(analyzer.attemptInProgress(), "A squat that hasn't reached the line doesn't carry.")
        _ = feed(0.2)
        _ = feed(0.2)
        XCTAssertEqual(analyzer.attemptInProgress(), RepAttemptInProgress(movementStart: 0.4, reachedEnd: 0.7, sides: both))
        _ = feed(nil)
        XCTAssertEqual(analyzer.attemptInProgress()?.sides, both, "A briefly hidden leg still carries its squat.")

        for _ in 0..<5 { _ = feed(0.2) }
        _ = feed(1)
        XCTAssertEqual(feed(1).repEvents.count, 1)
        XCTAssertNil(analyzer.attemptInProgress(), "A credited return leaves nothing to carry.")

        for _ in 0..<3 { _ = feed(1) }
        _ = feed(0.2)
        _ = feed(0.2)
        XCTAssertNotNil(analyzer.attemptInProgress())
        _ = feed(nil, counting: false)
        XCTAssertNil(analyzer.attemptInProgress(), "Counting stopped while the leg was hidden, so its squat is lost.")
    }

    func testAResumedSquatAlreadyStandingCountsOnTheNextCountingFrameOnly() {
        func run(firstFrameCounting: Bool) -> [RepEvent] {
            let analyzer = AirSquatSideAnalyzer(epoch: 14)
            for (index, ratio) in [0.2, 0.2, 0.65, 1, 1, 1].enumerated() {
                _ = analyzer.process(frame(ratio, at: Double(index) / 10), counting: true)
            }
            analyzer.resume(RepAttemptInProgress(movementStart: -1, reachedEnd: 0.1, sides: both))
            var reps = analyzer.process(frame(1, at: 0.6), counting: firstFrameCounting).repEvents
            for index in 7..<20 {
                reps += analyzer.process(frame(1, at: Double(index) / 10), counting: true).repEvents
            }
            return reps
        }

        XCTAssertEqual(run(firstFrameCounting: true), [RepEvent(epoch: 14, timestamp: 0.6, sides: both)])
        XCTAssertEqual(run(firstFrameCounting: false), [], "A counting stop drops the carried squat.")
    }

    func testResumeIgnoresAStartSeenBeforeTheCarriedSquatAndNeedsASample() {
        let unsampled = AirSquatSideAnalyzer(epoch: 15)
        unsampled.resume(RepAttemptInProgress(movementStart: -1, reachedEnd: -0.5, sides: both))
        XCTAssertNil(unsampled.attemptInProgress())

        let analyzer = AirSquatSideAnalyzer(epoch: 16)
        for (index, ratio) in [1, 1, 1, 0.65, 0.65].enumerated() {
            _ = analyzer.process(frame(ratio, at: Double(index) / 10), counting: true)
        }
        analyzer.resume(RepAttemptInProgress(movementStart: -1, reachedEnd: 0.35, sides: both))
        XCTAssertNil(analyzer.attemptInProgress())
        var reps: [RepEvent] = []
        for index in 5..<15 {
            reps += analyzer.process(frame(1, at: Double(index) / 10), counting: true).repEvents
        }
        XCTAssertTrue(reps.isEmpty)
    }

    @MainActor
    func testASquatLoweredFacingThePhoneCountsWhenStoodUpSideOn() throws {
        let analyzer = AirSquatAnalyzer(epoch: 17)
        for index in 0..<8 {
            _ = analyzer.process(frontFrame(squatting: index >= 5, at: Double(index) / 10), counting: true)
        }
        let carried = try XCTUnwrap(analyzer.attemptInProgress())
        XCTAssertEqual(carried, RepAttemptInProgress(movementStart: 0.4, reachedEnd: 0.6, sides: both))

        let turned = AirSquatSideAnalyzer(epoch: 18)
        for index in 8..<15 {
            _ = turned.process(frame(0.2, at: Double(index) / 10), counting: true)
        }
        XCTAssertNil(turned.attemptInProgress(), "The warm-up never saw this squat start.")
        turned.resume(carried)
        var reps: [RepEvent] = []
        for index in 15..<24 {
            reps += turned.process(frame(1, at: Double(index) / 10), counting: true).repEvents
        }
        XCTAssertEqual(reps.map(\.sides), [both])
    }

    @MainActor
    func testASquatLoweredSideOnCountsWhenStoodUpFacingThePhone() throws {
        let analyzer = AirSquatSideAnalyzer(epoch: 19)
        for index in 0..<8 {
            _ = analyzer.process(frame(index >= 5 ? 0.2 : 1, at: Double(index) / 10), counting: true)
        }
        let carried = try XCTUnwrap(analyzer.attemptInProgress())

        let turned = AirSquatAnalyzer(epoch: 20)
        for index in 8..<15 {
            _ = turned.process(frontFrame(squatting: true, at: Double(index) / 10), counting: true)
        }
        XCTAssertNil(turned.attemptInProgress())
        turned.resume(carried)
        var reps: [RepEvent] = []
        for index in 15..<24 {
            reps += turned.process(frontFrame(squatting: false, at: Double(index) / 10), counting: true).repEvents
        }
        XCTAssertEqual(reps.map(\.sides), [both])
        XCTAssertNil(turned.attemptInProgress())
    }

    @MainActor
    func testTheFrontViewDropsACarriedSquatAtACountingStopAndIgnoresAnEarlierStart() {
        let analyzer = AirSquatAnalyzer(epoch: 21)
        for index in 0..<8 {
            _ = analyzer.process(frontFrame(squatting: index >= 5, at: Double(index) / 10), counting: true)
        }
        XCTAssertNotNil(analyzer.attemptInProgress())
        _ = analyzer.process(empty(at: 0.8), counting: false)
        XCTAssertNil(analyzer.attemptInProgress())

        let sawStart = AirSquatAnalyzer(epoch: 22)
        for index in 0..<4 {
            _ = sawStart.process(frontFrame(squatting: false, at: Double(index) / 10), counting: true)
        }
        sawStart.resume(RepAttemptInProgress(movementStart: -1, reachedEnd: 0.35, sides: both))
        XCTAssertNil(sawStart.attemptInProgress(), "This view saw standing before that squat.")
    }

    // MARK: - Fixtures

    private struct Run {
        var events: [RepEvent] = []
        var rejections: [RepRejection] = []
        var forms: [RepForm] = []
        var signals: [Set<CoachingCueID>] = []
        var formReadings: [FormReading] = []

        mutating func add(_ analysis: ExerciseAnalysis) {
            events += analysis.repEvents
            rejections += analysis.rejections
            forms += analysis.repForms
            signals.append(analysis.formSignals)
            formReadings = analysis.formReadings
        }
    }

    /// A profile facing +x (before mirroring) with one leg visible.
    private struct Body {
        /// Segment lengths relative to a 100 px thigh and 90 px shin.
        var thigh: CGFloat = 1
        var shin: CGFloat = 1
        var scale: CGFloat = 1
        var translation: CGPoint = .zero
        /// How far the knee tips forward at the deepest squat, in degrees. Zero keeps the knee still, so the
        /// analyzer reads exactly the ratio asked for.
        var kneeTravel: Double = 0
        var mirrored = false
        var rightLeg = false
        var shoulder = true
        var nose = true
        /// The nose's distance in front of the shoulder; negative puts it behind.
        var noseOffset: CGFloat = 14
        var confidence = 0.9
        var estimated: Set<LandmarkType> = []
    }

    /// `pitch` tips the torso forward from upright, in degrees.
    private func frame(_ ratio: Double, body: Body = Body(), pitch: Double = 20, at time: TimeInterval) -> PoseFrame {
        let ankle = CGPoint(x: 500, y: 900)
        let thigh = 100 * body.thigh
        let shin = 90 * body.shin
        let tip = body.kneeTravel * (1 - ratio) * .pi / 180
        let knee = CGPoint(x: ankle.x + shin * CGFloat(sin(tip)), y: ankle.y - shin * CGFloat(cos(tip)))
        // Clamped: an interpolated ratio can land a rounding error above 1.
        let hip = CGPoint(x: knee.x - thigh * CGFloat(max(0, 1 - ratio * ratio).squareRoot()),
                          y: knee.y - thigh * CGFloat(ratio))
        let radians = pitch * .pi / 180
        let shoulder = CGPoint(x: hip.x + 130 * CGFloat(sin(radians)), y: hip.y - 130 * CGFloat(cos(radians)))
        let side: BodySide = body.rightLeg ? .right : .left
        var joints: [LandmarkType: CGPoint] = [side.hip: hip, side.knee: knee, side.ankle: ankle]
        if body.shoulder { joints[side.shoulder] = shoulder }
        if body.nose { joints[.nose] = CGPoint(x: shoulder.x + body.noseOffset, y: shoulder.y - 34) }

        let landmarks = Dictionary(uniqueKeysWithValues: joints.map { type, point in
            let x = body.mirrored ? 2 * ankle.x - point.x : point.x
            let location = CGPoint(x: ankle.x + (x - ankle.x) * body.scale + body.translation.x,
                                   y: ankle.y + (point.y - ankle.y) * body.scale + body.translation.y)
            return (type, Landmark(type: type, normalizedLocation: .zero, imageLocation: location,
                                   confidence: body.confidence))
        })
        return PoseFrame(pose: BodyPose(landmarks: landmarks, imageWidth: 1080, imageHeight: 1920),
                         timestamp: time, estimatedJoints: body.estimated)
    }

    private func empty(at time: TimeInterval) -> PoseFrame {
        PoseFrame(pose: BodyPose(landmarks: [:], imageWidth: 1080, imageHeight: 1920), timestamp: time)
    }

    /// The front guide standing, or at the bottom of its squat.
    @MainActor
    private func frontFrame(squatting: Bool, at time: TimeInterval) -> PoseFrame {
        ReadyPoseFixtures.demoFrame(front, motionTime: squatting ? 2.3 : 0, at: time)
    }

    /// 10 Hz depth samples: a second at the first value, then a 1.2 s move to each next one with a 0.4 s hold,
    /// and a second at the last. `speed` divides every duration.
    private func ramp(_ values: [Double], speed: Double = 1) -> [Double] {
        guard var current = values.first else { return [] }
        var result = Array(repeating: current, count: Int((10 / speed).rounded()))
        for value in values.dropFirst() {
            let steps = Int((12 / speed).rounded())
            for step in 1...steps {
                result.append(current + (value - current) * Double(step) / Double(steps))
            }
            result += Array(repeating: value, count: max(2, Int((4 / speed).rounded())))
            current = value
        }
        return result + Array(repeating: current, count: Int((10 / speed).rounded()))
    }

    /// `pitch` maps a sample's depth ratio to its torso lean.
    private func run(_ ratios: [Double], body: Body = Body(), pitch: (Double) -> Double = { _ in 20 },
                     configuration: AirSquatSideConfiguration = .standard) -> Run {
        let analyzer = AirSquatSideAnalyzer(epoch: 1, configuration: configuration)
        var result = Run()
        for (index, ratio) in ratios.enumerated() {
            result.add(analyzer.process(frame(ratio, body: body, pitch: pitch(ratio), at: Double(index) / 10),
                                        counting: true))
        }
        return result
    }
}
