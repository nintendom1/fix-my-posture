import XCTest
@testable import PostureAnalysisApp

/// #27 phase 4: sit-to-stands filmed side-on.
final class SitToStandSideAnalyzerTests: XCTestCase {
    private let front = SitToStandExercise.definition()
    private let side = SitToStandExercise.definition(view: .side)
    private let partialSide = SitToStandExercise.definition(configuration: .partialRange, view: .side)
    private let both: Set<BodySide> = [.left, .right]

    // MARK: - Counting

    func testCountsFromEitherSideAtAnyScaleAndProportions() {
        let bodies = [
            Body(), Body(scale: 0.5), Body(scale: 2),
            Body(thigh: 0.85), Body(thigh: 1.15), Body(shin: 0.85), Body(shin: 1.15),
            Body(torso: 0.85), Body(torso: 1.15), Body(facing: -1)
        ]
        for near in BodySide.allCases {
            for body in bodies {
                let player = Player(side, body: body, near: near)
                player.play(side.guide.motion, loops: 3)
                let label = "\(near), \(body)"
                XCTAssertEqual(player.reps.count, 3, label)
                XCTAssertTrue(player.reps.allSatisfy { $0.sides == both }, "Both sides are credited: \(label)")
                XCTAssertEqual(player.forms.count, 3, label)
                XCTAssertTrue(player.forms.allSatisfy { $0.flags.isEmpty }, "\(label): \(player.forms)")
                for (form, rep) in zip(player.forms, player.reps) {
                    XCTAssertLessThan(form.timestamp, rep.timestamp, label)
                }
                XCTAssertEqual(player.readSides, [near], "Only the near side is read: \(label)")
                XCTAssertEqual(player.thresholdSides, [near], label)
                XCTAssertEqual(player.endSides, [near], label)
            }
        }
    }

    func testTheSideGuidesReadTheSameSignalsAsTheFrontOnes() {
        for (definition, seated) in [(side, 0.74), (partialSide, 0.82)] {
            let player = Player(definition)
            player.play(definition.guide.motion, loops: 2)
            let secondLoop = player.signals.dropFirst(Int((definition.guide.motion.duration * 10).rounded()))
            XCTAssertEqual(secondLoop.min() ?? .nan, seated, accuracy: 0.01, definition.displayName)
            XCTAssertEqual(secondLoop.max() ?? .nan, 1, accuracy: 0.01, definition.displayName)
        }
    }

    func testPartialRangeCountsOnlyInTheSidePartialVariant() throws {
        let partial = try XCTUnwrap(side.reducedRange?())
        for body in [Body(), Body(thigh: 0.85), Body(shin: 1.15), Body(torso: 0.85)] {
            let own = Player(partial, body: body)
            own.play(partial.guide.motion, loops: 3)
            XCTAssertEqual(own.reps.count, 3, "\(body)")

            let full = Player(partial, body: body)
            full.play(side.guide.motion, loops: 3)
            XCTAssertEqual(full.reps.count, 3, "A full rep counts for the partial variant: \(body)")

            let tooShallow = Player(side, body: body)
            tooShallow.play(partial.guide.motion, loops: 3)
            XCTAssertEqual(tooShallow.reps.count, 0, "\(body)")
        }
    }

    func testSeatAndStandLinesCountOnBothSidesOfEachBoundary() {
        // (variant, seated signal, standing signal, reps)
        let cases: [(ExerciseDefinition, Double, Double, Int)] = [
            (side, 0.79, 1, 1), (side, 0.81, 1, 0),
            (side, 0.76, 0.91, 1), (side, 0.76, 0.89, 0),
            (partialSide, 0.85, 1, 1), (partialSide, 0.87, 1, 0),
            (partialSide, 0.80, 0.91, 1), (partialSide, 0.80, 0.89, 0)
        ]
        for (definition, seated, standing, expected) in cases {
            let player = Player(definition)
            player.feed(1, count: 15)
            player.rep(seated: seated, standing: standing)
            XCTAssertEqual(player.reps.count, expected, "\(definition.displayName): \(seated) to \(standing)")
        }
    }

    func testHoldingAndWobblingAtTheSeatNeverCountsARepTwice() {
        let player = Player(side)
        player.feed(1, count: 15)
        player.rep()
        XCTAssertEqual(player.reps.count, 1)
        for _ in 0..<6 {
            player.feed(0.81, count: 6)
            player.feed(0.78, count: 6)
        }
        XCTAssertEqual(player.reps.count, 1)
    }

    func testEightRepsWithNearThresholdReturnsKeepCounting() {
        let player = Player(side)
        player.feed(1, count: 15)
        player.feed(0.74, count: 8)
        for _ in 0..<8 {
            player.move(0.77, 0.91)
            player.feed(0.91, count: 5)
            player.move(0.91, 0.77)
            player.feed(0.77, count: 5)
        }
        XCTAssertEqual(player.reps.count, 8)
    }

    /// No reference lock expires, however long the rep takes.
    func testASlowRepWithLongPausesStillCounts() {
        let player = Player(side)
        player.feed(1, count: 15)
        player.feed(0.74, count: 8)
        player.move(0.74, 0.85, count: 60)
        player.feed(0.85, count: 150)
        player.move(0.85, 1, count: 60)
        player.feed(1, count: 150)
        player.move(1, 0.85, count: 60)
        player.feed(0.85, count: 150)
        player.move(0.85, 0.74, count: 60)
        player.feed(0.74, count: 8)
        XCTAssertEqual(player.reps.count, 1)
        XCTAssertTrue(player.rejections.isEmpty, "\(player.rejections)")
    }

    func testStartingStandingHoldsNoStartPosition() {
        let player = Player(side)
        player.feed(1, count: 30)
        XCTAssertFalse(player.startHeld)
        player.feed(0.74, count: 10)
        XCTAssertTrue(player.startHeld)
    }

    // MARK: - Choosing a side

    func testASwitchOnContiguousFramesKeepsTheRep() {
        // The right foot sits well over the front view's relocation tolerance away from the left one.
        for shift in [CGPoint(x: 60, y: 0), CGPoint(x: -45, y: 25)] {
            let player = Player(side)
            player.farShift = shift
            player.feed(1, count: 15, far: 0.5)
            player.feed(0.74, count: 8, far: 0.5)
            player.move(0.74, 1, far: 0.5)
            player.feed(1, count: 5, far: 0.5)
            player.feed(1, count: 15, near: 0.5, far: 0.95)
            XCTAssertEqual(player.lastReadSide, .right)
            player.move(1, 0.74, near: 0.5, far: 0.95)
            player.feed(0.74, count: 8, near: 0.5, far: 0.95)
            XCTAssertEqual(player.reps.count, 1, "\(shift)")
            XCTAssertTrue(player.rejections.isEmpty, "\(player.rejections)")

            player.move(0.74, 1, near: 0.5, far: 0.95)
            player.feed(1, count: 8, near: 0.5, far: 0.95)
            player.move(1, 0.74, near: 0.5, far: 0.95)
            player.feed(0.74, count: 8, near: 0.5, far: 0.95)
            XCTAssertEqual(player.reps.count, 2, "\(shift)")
        }
    }

    func testThresholdLinesFollowTheSideSwitchedTo() throws {
        let player = Player(side)
        player.farShift = CGPoint(x: 60, y: 25)
        player.feed(1, count: 15, far: 0.5)
        let before = try XCTUnwrap(player.thresholds[.left]).startLine
        player.feed(1, count: 5, near: 0.5, far: 0.95)
        let after = try XCTUnwrap(player.thresholds[.right]).startLine
        XCTAssertEqual(after.from.x, before.from.x + 60, accuracy: 0.5)
        XCTAssertEqual(after.from.y, before.from.y + 25, accuracy: 0.5)
    }

    func testAClearerFarSideTakesOverOnTheSelectorsThirdFrame() {
        let player = Player(side)
        player.feed(1, count: 15, far: 0.5)
        for frame in 1..<NearLegSelector.switchFrames {
            player.feed(1, near: 0.5, far: 0.95)
            XCTAssertEqual(player.lastReadSide, .left, "frame \(frame)")
        }
        player.feed(1, near: 0.5, far: 0.95)
        XCTAssertEqual(player.lastReadSide, .right)
    }

    func testEveryFrameIsReadWhileTheNearLegIsHidden() {
        let player = Player(side)
        player.feed(1, count: 15, far: 0.6)
        for frame in 1...6 {
            let before = player.signals.count
            player.feed(1, near: 0.1, far: 0.6)
            XCTAssertEqual(player.signals.count, before + 1, "frame \(frame)")
            XCTAssertEqual(player.lastReadSide, .right, "frame \(frame)")
        }
    }

    /// The far leg is lent, then switched to, and the near leg is lent back before the switch back.
    func testANearLegDropoutMidRepKeepsTheRepAndTheLines() throws {
        for dropout in 1...4 {
            for shift in [CGPoint(x: 60, y: 0), CGPoint(x: -45, y: 25)] {
                let label = "\(dropout) frames, \(shift)"
                let player = Player(side)
                player.farShift = shift
                player.feed(1, count: 15, far: 0.6)
                player.feed(0.74, count: 8, far: 0.6)
                let before = try XCTUnwrap(player.thresholds[.left], label).startLine
                player.move(0.74, 0.86, count: 5, far: 0.6)
                player.move(0.86, 0.92, count: dropout, near: 0.1, far: 0.6)
                XCTAssertEqual(player.lastReadSide, .right, label)
                player.move(0.92, 1, count: 5, far: 0.6)
                player.feed(1, count: 15, far: 0.6)
                player.move(1, 0.74, far: 0.6)
                player.feed(0.74, count: 8, far: 0.6)

                XCTAssertEqual(player.reps.count, 1, label)
                XCTAssertTrue(player.rejections.isEmpty, "\(label): \(player.rejections)")
                XCTAssertEqual(player.lastReadSide, .left, label)
                let after = try XCTUnwrap(player.thresholds[.left], label).startLine
                XCTAssertEqual(after.from.x, before.from.x, accuracy: 0.5, label)
                XCTAssertEqual(after.from.y, before.from.y, accuracy: 0.5, label)
            }
        }
    }

    func testAGapReleasesTheSideAndCountsOnTheOtherAtANewPlace() {
        let player = Player(side)
        player.feed(0.74, count: 8)
        player.move(0.74, 1)
        player.feed(1, count: 5)
        XCTAssertEqual(player.reps.count, 0)
        player.time += 1
        player.near = .right
        player.body = Body(scale: 0.7, offset: CGPoint(x: 700, y: 1200), facing: -1)
        player.feed(0.74, count: 10)
        XCTAssertEqual(player.reps.count, 0, "The half-finished rep isn't carried over a gap")
        XCTAssertTrue(player.rejections.contains { rejection in
            if case .trackingGap = rejection.reason { return true }
            return false
        })
        XCTAssertEqual(player.lastReadSide, .right)
        player.rep()
        player.rep()
        XCTAssertEqual(player.reps.count, 2)
    }

    func testASideWithoutItsShoulderIsNeverChosen() {
        let player = Player(side)
        player.farShift = .zero
        player.hiddenNearShoulder = true
        player.feed(1, count: 15, near: 0.95, far: 0.6)
        XCTAssertEqual(player.readSides, [.right])
    }

    // MARK: - Estimated joints and form

    func testAnEstimatedNearJointSkipsFormButStillCounts() {
        for joint in [LandmarkType.leftShoulder, .leftHip, .leftKnee, .leftAnkle] {
            let player = Player(side)
            player.estimated = [joint]
            player.play(side.guide.motion, loops: 2)
            XCTAssertEqual(player.reps.count, 2, "\(joint)")
            XCTAssertTrue(player.forms.isEmpty, "\(joint): \(player.forms)")
        }
        let farEstimate = Player(side)
        farEstimate.estimated = [.rightAnkle]
        farEstimate.play(side.guide.motion, loops: 2)
        XCTAssertEqual(farEstimate.forms.count, 2, "The far side isn't used")
    }

    func testSideCuesAreStandingAllTheWayUpAndSittingSlowly() {
        let short = Player(side)
        short.feed(1, count: 15)
        short.feed(0.6, count: 8)
        short.feed(0.87, count: 6)
        short.feed(0.6, count: 8)
        XCTAssertEqual(short.reps.count, 0)
        XCTAssertEqual(short.forms.map(\.flags), [[.sitToStandTall]])

        let plop = Player(side)
        plop.feed(1, count: 15)
        plop.feed(0.6, count: 8)
        plop.move(0.6, 1)
        plop.feed(1, count: 5)
        plop.move(1, 0.6, count: 3)
        plop.feed(0.6, count: 8)
        XCTAssertEqual(plop.reps.count, 1)
        XCTAssertEqual(plop.forms.map(\.flags), [[.sitToStandControl]])
        XCTAssertEqual(plop.formReadings.map(\.label), ["rise", "sit s"])
    }

    // MARK: - Definition

    func testTheFrontDefinitionIsUnchanged() {
        XCTAssertEqual(front.cameraView, .front)
        XCTAssertEqual(front.views, [.front, .side])
        XCTAssertEqual(front.requiredJoints,
                       [.leftShoulder, .rightShoulder, .leftHip, .rightHip, .leftAnkle, .rightAnkle])
        XCTAssertTrue(front.anyOfRequiredJoints.isEmpty)
        XCTAssertEqual(front.setupLine, "Put a sturdy chair behind you, face the phone, and step back until your whole body is in view, head to feet.")
        XCTAssertEqual(front.guide.startPositionInstruction, "Sit near the front of the chair")
        XCTAssertTrue(front.guide.motion.chair)
        XCTAssertEqual(front.coachingCues.map(\.id), [.sitToStandTall, .sitToStandControl, .sitToStandKnees])
        XCTAssertEqual(front.motionEnvelope.outward, 0.3)
        XCTAssertTrue(front.makeAnalyzer(1) is SitToStandAnalyzer)
        XCTAssertEqual(front.presentation.cameraSetupLine, "Front or side-on, full body, chair")
    }

    func testTheSideViewKeepsTheExercisesIdentityAndDose() {
        var dosed = front
        dosed.sets = 3
        dosed.targetReps = 4...6
        dosed.autoCompleteReps = 6
        let viewed = dosed.inView(.side)
        XCTAssertEqual(viewed.cameraView, .side)
        XCTAssertEqual(viewed.id, front.id)
        XCTAssertEqual(viewed.displayName, front.displayName)
        XCTAssertEqual(viewed.spokenName, front.spokenName)
        XCTAssertEqual(viewed.voiceAliases, front.voiceAliases)
        XCTAssertEqual(viewed.presentation.gradient.token, front.presentation.gradient.token)
        XCTAssertEqual(viewed.sets, 3)
        XCTAssertEqual(viewed.targetReps, 4...6)
        XCTAssertEqual(viewed.autoCompleteReps, 6)
        XCTAssertTrue(viewed.makeAnalyzer(1) is SitToStandSideAnalyzer)
        XCTAssertTrue(viewed.requiredJoints.isEmpty)
        XCTAssertEqual(viewed.anyOfRequiredJoints, [
            [.leftShoulder, .leftHip, .leftKnee, .leftAnkle], [.rightShoulder, .rightHip, .rightKnee, .rightAnkle]
        ])
        XCTAssertEqual(viewed.coachingCues.map(\.id), [.sitToStandTall, .sitToStandControl])
        XCTAssertTrue(viewed.setupLine.hasPrefix("Sit side-on to the phone"))
        XCTAssertEqual(viewed.inView(.front).cameraView, .front)
    }

    func testPartialRangeComposesWithEitherView() throws {
        let frontPartial = try XCTUnwrap(front.reducedRange?())
        for partial in [try XCTUnwrap(front.inView(.side).reducedRange?()), frontPartial.inView(.side)] {
            XCTAssertEqual(partial.cameraView, .side)
            XCTAssertEqual(partial.displayName, "Partial Sit-to-Stand")
            XCTAssertEqual(partial.spokenName, "partial sit to stand")
            XCTAssertNil(partial.reducedRange)
            XCTAssertTrue(partial.isReducedRangeVariant)
            let back = partial.inView(.front)
            XCTAssertEqual(back.cameraView, .front)
            XCTAssertEqual(back.displayName, "Partial Sit-to-Stand")
            XCTAssertNil(back.reducedRange)
            let player = Player(partial)
            player.play(partial.guide.motion, loops: 2)
            XCTAssertEqual(player.reps.count, 2)
        }
    }

    func testDiagnosticsRebuildEachViewAndTheSidePartialRange() throws {
        var tuning = SitToStandConfiguration.standard
        tuning.seatedMaxRatio = 0.7
        let tuned = SitToStandExercise.definition(view: .side, sideConfiguration: tuning)
        let rebuilt = try XCTUnwrap(tuned.diagnostics).rebuild(JSONEncoder().encode(tuning))
        XCTAssertEqual(rebuilt.cameraView, .side)
        let json = try XCTUnwrap(rebuilt.diagnostics).configurationJSON
        let decoded = try JSONDecoder().decode(SitToStandConfiguration.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.seatedMaxRatio, 0.7)
        let shallow = Player(rebuilt)
        shallow.feed(1, count: 15)
        shallow.rep(seated: 0.74)
        XCTAssertEqual(shallow.reps.count, 0, "The rebuilt view runs the recorded seat line")

        let partial = try XCTUnwrap(side.reducedRange?())
        let rebuiltPartial = try XCTUnwrap(partial.diagnostics)
            .rebuild(JSONEncoder().encode(SitToStandConfiguration.partialRange))
        XCTAssertEqual(rebuiltPartial.cameraView, .side)
        XCTAssertEqual(rebuiltPartial.displayName, "Partial Sit-to-Stand")

        let rebuiltFront = try XCTUnwrap(front.diagnostics)
            .rebuild(JSONEncoder().encode(SitToStandConfiguration.standard))
        XCTAssertEqual(rebuiltFront.cameraView, .front)
    }

    func testTheSidePartialRangeKeepsATunedSideConfiguration() throws {
        var tuning = SitToStandConfiguration.standard
        tuning.seatedMaxRatio = 0.7
        tuning.minimumSitDuration = 0.5
        tuning.minimumRepDuration = 2
        let tunedSide = SitToStandExercise.definition(view: .side, sideConfiguration: tuning)
        let tunedFront = SitToStandExercise.definition(sideConfiguration: tuning)
        let partials = [try XCTUnwrap(tunedSide.reducedRange?()),
                        try XCTUnwrap(tunedFront.reducedRange?()).inView(.side)]
        for partial in partials {
            let recorded = try configuration(of: partial)
            XCTAssertTrue(recorded.partial)
            // As far from the stock partial values as the tuning is from the stock full ones.
            XCTAssertEqual(recorded.seatedMaxRatio, 0.76, accuracy: 0.0001)
            XCTAssertEqual(recorded.minimumSitDuration, 0.4, accuracy: 0.0001)
            XCTAssertEqual(recorded.minimumRepDuration, 2)
        }

        let stock = try configuration(of: XCTUnwrap(side.reducedRange?()))
        XCTAssertEqual(stock.seatedMaxRatio, SitToStandConfiguration.partialRange.seatedMaxRatio)
        XCTAssertEqual(stock.minimumSitDuration, SitToStandConfiguration.partialRange.minimumSitDuration)
    }

    private func configuration(of definition: ExerciseDefinition) throws -> SitToStandConfiguration {
        let json = try XCTUnwrap(definition.diagnostics).configurationJSON
        return try JSONDecoder().decode(SitToStandConfiguration.self, from: Data(json.utf8))
    }

    // MARK: - Turning mid-rep

    func testAStandCarriesToEitherViewAndCountsOnceWhenSittingDown() throws {
        for (from, to) in [(front, side), (side, front), (side, side)] {
            let label = "\(from.cameraView) to \(to.cameraView)"
            let source = standingMidRep(from)
            let carried = try XCTUnwrap(source.analyzer.attemptInProgress(), label)
            XCTAssertEqual(carried.sides, both)

            let turned = Player(to)
            turned.time = source.time
            turned.feed(1, count: 10)
            turned.analyzer.resume(carried)
            turned.move(1, 0.74)
            turned.feed(0.74, count: 8)
            XCTAssertEqual(turned.reps.count, 1, label)
            turned.rep()
            XCTAssertEqual(turned.reps.count, 2, label)
        }
    }

    func testAReturnSeenDuringTheWarmUpCountsOnTheFirstCountingFrame() throws {
        let source = standingMidRep(side)
        let carried = try XCTUnwrap(source.analyzer.attemptInProgress())
        let turned = Player(front)
        turned.time = source.time
        turned.feed(1, count: 8)
        turned.move(1, 0.74)
        turned.feed(0.74, count: 8)
        XCTAssertEqual(turned.reps.count, 0)
        turned.analyzer.resume(carried)
        turned.feed(0.74, count: 1)
        XCTAssertEqual(turned.reps.count, 1)
        turned.feed(0.74, count: 10)
        XCTAssertEqual(turned.reps.count, 1)
    }

    func testAViewThatOnlySawTheSeatCountsTheCarriedRepWhenItStandsAgain() throws {
        let source = standingMidRep(front)
        let carried = try XCTUnwrap(source.analyzer.attemptInProgress())
        let turned = Player(side)
        turned.time = source.time
        turned.feed(0.74, count: 10)
        turned.analyzer.resume(carried)
        XCTAssertEqual(turned.reps.count, 0)
        turned.move(0.74, 1)
        turned.feed(1, count: 8)
        XCTAssertEqual(turned.reps.count, 1)
        turned.move(1, 0.74)
        turned.feed(0.74, count: 8)
        XCTAssertEqual(turned.reps.count, 2)
    }

    func testAViewThatSawTheSeatBeforeTheStandKeepsItsOwnAttempt() {
        let analyzer = Player(side)
        analyzer.feed(1, count: 15)
        analyzer.feed(0.74, count: 8)
        analyzer.analyzer.resume(RepAttemptInProgress(movementStart: -1, reachedEnd: analyzer.time, sides: both))
        XCTAssertNil(analyzer.analyzer.attemptInProgress())
        analyzer.feed(0.74, count: 8)
        XCTAssertEqual(analyzer.reps.count, 0)
    }

    func testOnlyAnAttemptThisViewWouldCountCarries() {
        for definition in [front, side] {
            let label = "\(definition.cameraView)"
            let seated = Player(definition)
            seated.feed(1, count: 15)
            seated.feed(0.74, count: 8)
            XCTAssertNil(seated.analyzer.attemptInProgress(), "Not stood up yet: \(label)")

            let credited = Player(definition)
            credited.feed(1, count: 15)
            credited.rep()
            XCTAssertNil(credited.analyzer.attemptInProgress(), "Already counted: \(label)")

            let stopped = standingMidRep(definition)
            stopped.feed(1, count: 1, counting: false)
            XCTAssertNil(stopped.analyzer.attemptInProgress(), "Counting stopped: \(label)")

            let movedFeet = Player(definition)
            movedFeet.feed(1, count: 15)
            movedFeet.feed(0.74, count: 8)
            movedFeet.body.offset.y -= 40
            movedFeet.feed(1, count: 5)
            XCTAssertNil(movedFeet.analyzer.attemptInProgress(), "The feet left the floor line: \(label)")
        }
    }

    func testAHiddenSideStillCarriesUnlessCountingStoppedSince() {
        let player = standingMidRep(side)
        player.feed(1, count: 1, near: 0.1)
        XCTAssertNotNil(player.analyzer.attemptInProgress())
        player.feed(1, count: 1, near: 0.1, counting: false)
        XCTAssertNil(player.analyzer.attemptInProgress())
    }

    func testResumeNeedsASampledFrame() {
        for definition in [front, side] {
            let player = Player(definition)
            player.analyzer.resume(RepAttemptInProgress(movementStart: -1, reachedEnd: -0.5, sides: both))
            XCTAssertNil(player.analyzer.attemptInProgress())
        }
    }

    private func standingMidRep(_ definition: ExerciseDefinition) -> Player {
        let player = Player(definition)
        player.feed(1, count: 15)
        player.feed(0.74, count: 8)
        player.move(0.74, 1)
        player.feed(1, count: 5)
        return player
    }

    // MARK: - Fixtures

    /// A profile body in pixels with its near ankle at `offset`. `facing` is +1 toward larger x.
    private struct Body {
        var scale: CGFloat = 1
        var offset = CGPoint(x: 500, y: 900)
        var thigh: CGFloat = 1
        var shin: CGFloat = 1
        var torso: CGFloat = 1
        var facing: CGFloat = 1

        func joints(_ shape: FigureShape) -> [LandmarkType: CGPoint] {
            let thighLength = 85 * thigh
            let shinLength = 75 * shin
            let leg = thighLength + shinLength
            let hip = CGPoint(x: -CGFloat(shape.hipShift) * thighLength, y: -leg * (1 - CGFloat(shape.hipDrop)))
            let knee = ArmGeometry.twoBoneKnee(hip: hip, ankle: .zero, thighLength: thighLength,
                                               shinLength: shinLength, bendDirection: 1)
            let pitch = CGFloat(shape.torsoPitch ?? 0) * .pi / 180
            let shoulder = CGPoint(x: hip.x + 130 * torso * sin(pitch), y: hip.y - 130 * torso * cos(pitch))
            func place(_ point: CGPoint) -> CGPoint {
                CGPoint(x: offset.x + point.x * facing * scale, y: offset.y + point.y * scale)
            }
            return [.leftShoulder: place(shoulder), .leftHip: place(hip), .leftKnee: place(knee),
                    .leftAnkle: place(.zero)]
        }

        /// An upright-torso pose whose shoulders sit `signal` of standing height above the ankle.
        func shape(signal: Double) -> FigureShape {
            let leg = Double(85 * thigh + 75 * shin)
            let drop = max(0, (1 - signal) * (leg + Double(130 * torso)) / leg)
            return FigureShape(torsoPitch: 0, hipShift: min(0.85, drop * 2), hipDrop: drop)
        }
    }

    /// Feeds an analyzer at 10 Hz, like the camera, and collects what it reports.
    private final class Player {
        let analyzer: ExerciseAnalyzing
        let frontView: Bool
        var body: Body
        /// The side the full-confidence joints are labeled as.
        var near: BodySide
        /// Where the far side sits from the near one.
        var farShift = CGPoint.zero
        var hiddenNearShoulder = false
        var estimated: Set<LandmarkType> = []
        var time: TimeInterval = 0
        private(set) var reps: [RepEvent] = []
        private(set) var forms: [RepForm] = []
        private(set) var rejections: [RepRejection] = []
        private(set) var signals: [Double] = []
        private(set) var readSides: Set<BodySide> = []
        private(set) var thresholdSides: Set<BodySide> = []
        private(set) var endSides: Set<BodySide> = []
        private(set) var lastReadSide: BodySide?
        private(set) var thresholds: [BodySide: ArmThresholds] = [:]
        private(set) var formReadings: [FormReading] = []
        private(set) var startHeld = false

        init(_ exercise: ExerciseDefinition, body: Body = Body(), near: BodySide = .left) {
            analyzer = exercise.makeAnalyzer(1)
            frontView = exercise.cameraView == .front
            self.body = body
            self.near = near
        }

        func feed(_ signal: Double, count: Int = 1, near nearConfidence: Double = 0.9, far: Double? = nil,
                  counting: Bool = true) {
            for _ in 0..<count {
                process(body.shape(signal: signal), nearConfidence: nearConfidence, farConfidence: far,
                        counting: counting)
            }
        }

        /// Moves evenly between two signals.
        func move(_ start: Double, _ end: Double, count: Int = 10, near nearConfidence: Double = 0.9,
                  far: Double? = nil) {
            for index in 1...count {
                feed(start + (end - start) * Double(index) / Double(count), near: nearConfidence, far: far)
            }
        }

        /// Sits, stands, and sits again.
        func rep(seated: Double = 0.74, standing: Double = 1) {
            feed(seated, count: 8)
            move(seated, standing)
            feed(standing, count: 8)
            move(standing, seated, count: 15)
            feed(seated, count: 8)
        }

        func play(_ motion: ArmMotion, loops: Int) {
            for index in 0..<Int(motion.duration * Double(loops) * 10) {
                process(motion.sample(at: Double(index) / 10).shape, nearConfidence: 0.9, farConfidence: nil,
                        counting: true)
            }
        }

        private func process(_ shape: FigureShape, nearConfidence: Double, farConfidence: Double?, counting: Bool) {
            let joints = body.joints(shape)
            var landmarks: [LandmarkType: Landmark] = [:]
            func add(_ type: LandmarkType, at point: CGPoint, confidence: Double) {
                landmarks[type] = Landmark(type: type, normalizedLocation: .zero, imageLocation: point,
                                           confidence: confidence)
            }
            let far: BodySide = near == .left ? .right : .left
            let labels: [(LandmarkType, BodySide) -> LandmarkType] = [
                { _, side in side.shoulder }, { _, side in side.hip },
                { _, side in side.knee }, { _, side in side.ankle }
            ]
            for (source, label) in zip([LandmarkType.leftShoulder, .leftHip, .leftKnee, .leftAnkle], labels) {
                guard let point = joints[source] else { continue }
                if frontView {
                    // The front view needs both sides, level with each other.
                    add(label(source, .left), at: CGPoint(x: point.x + 20, y: point.y), confidence: nearConfidence)
                    add(label(source, .right), at: CGPoint(x: point.x - 20, y: point.y), confidence: nearConfidence)
                    continue
                }
                if !(hiddenNearShoulder && source == .leftShoulder) {
                    add(label(source, near), at: point, confidence: nearConfidence)
                }
                let farConfidence = farConfidence ?? (hiddenNearShoulder ? 0.6 : nil)
                if let farConfidence {
                    add(label(source, far), at: CGPoint(x: point.x + farShift.x, y: point.y + farShift.y),
                        confidence: farConfidence)
                }
            }
            let frame = PoseFrame(pose: BodyPose(landmarks: landmarks, imageWidth: 1080, imageHeight: 1920),
                                  timestamp: time, estimatedJoints: estimated)
            let analysis = analyzer.process(frame, counting: counting)
            reps += analysis.repEvents
            forms += analysis.repForms
            rejections += analysis.rejections
            startHeld = analysis.startPositionHeld
            formReadings = analysis.formReadings
            thresholds = analysis.thresholds
            thresholdSides.formUnion(analysis.thresholds.keys)
            endSides.formUnion(analysis.endPositionSides)
            readSides.formUnion(analysis.readings.keys)
            if let side = analysis.readings.keys.first {
                lastReadSide = side
                if let signal = analysis.readings[side]?.signal { signals.append(signal) }
            }
            time += 0.1
        }
    }
}
