import Narrative
import StoryProgress
import SwiftUI
import XCTest
@testable import PostureAnalysisApp

/// Behaviour the owner asked for after playing the story on a phone: text that never moves while it types, her art
/// centered above the text box with its cut edge hidden, fades for every appearance, a way back out of the workout
/// step and a Close that says what it keeps.
@MainActor
final class StoryPlayFeedbackTests: XCTestCase {
    private let phone = CGSize(width: 393, height: 852)
    private let small = CGSize(width: 375, height: 667)

    // MARK: Typing

    func testTheUntypedRestIsInTheTextButDrawnClear() {
        let text = "I have been coming here for a while."
        for count in [0, 7, text.count] {
            let drawn = StoryTypedText.attributed(text, revealedCount: count)
            XCTAssertEqual(String(drawn.characters), text, "the whole line is laid out at every step")
            let clear = drawn.runs.filter { $0.foregroundColor == .clear }
                .reduce(0) { $0 + drawn[$1.range].characters.count }
            XCTAssertEqual(clear, text.count - count)
        }
    }

    /// Every dark pixel of the half-typed line is dark in the finished line, so no word moved to another row.
    func testNoWordMovesWhileALineTypes() throws {
        let text = "The prices were reasonable and nobody tried to pitch me anything extraordinary or complicated."
        func ink(_ count: Int) throws -> [Bool] {
            let result = try SnapshotHost.render(
                StoryTypedText(text: text, revealedCount: count)
                    .font(HomeStyle.serif(.title3))
                    .foregroundStyle(Color.black)
                    .frame(width: 290, alignment: .leading)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.white),
                frameId: "story-typed-\(count)", testCase: self, size: CGSize(width: 393, height: 200),
                motionPolicy: .reduced, colorScheme: .light, imageScale: 3
            )
            StorySnapshotOutput.write(result.drawn, name: "story-typed-\(count)")
            return try Self.darkPixels(result.image)
        }
        let full = try ink(text.count)
        // Stops in the middle of a long word near the end of a row.
        for count in [30, 55, 80] {
            let partial = try ink(count)
            XCTAssertGreaterThan(partial.filter { $0 }.count, 0)
            XCTAssertLessThan(partial.filter { $0 }.count, full.filter { $0 }.count)
            let strays = zip(partial, full).filter { $0 && !$1 }.count
            XCTAssertEqual(strays, 0, "\(count) characters: typed words sit where they end up")
        }
    }

    private static func darkPixels(_ image: UIImage) throws -> [Bool] {
        let cgImage = try XCTUnwrap(image.cgImage)
        let (width, height) = (cgImage.width, cgImage.height)
        var bytes = [UInt8](repeating: 0, count: width * height)
        let context = try XCTUnwrap(CGContext(
            data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        ))
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        return bytes.map { $0 < 128 }
    }

    // MARK: Where she stands

    /// Every staging beat leaves the cut bottom edge of her art below the top of the floor, on both phones, at the
    /// standard and the largest text size.
    func testTheCutEdgeStaysBehindTheFloorInEveryBeat() {
        let beats = [
            NarrativeSprite(expression: "normal"),
            NarrativeSprite(expression: "normal", scale: 0.8),
            NarrativeSprite(expression: "normal", scale: 1.6),
            NarrativeSprite(expression: "normal", x: 0.5),
            NarrativeSprite(expression: "normal", y: 0.4),
            NarrativeSprite(expression: "normal", y: 1),
            NarrativeSprite(art: .full, visible: false, expression: "normal")
        ]
        for size in [phone, small] {
            for scaled in [StoryStagingMath.dialogueBaseHeight, 500] {
                let height = StoryStagingMath.dialogueHeight(scaled: scaled, screenHeight: size.height)
                let floorTop = StoryStagingMath.floorTop(screenHeight: size.height, safeBottom: 34, dialogueHeight: height)
                let frame = StoryStagingMath.spriteFrame(in: size, safeTop: 59, floorTop: floorTop, aspect: 0.894)
                for sprite in beats {
                    for effect in [NarrativeStageEffect.none, .zoomToFace] {
                        for reduceMotion in [false, true] {
                            let zoom = StoryStagingMath.zoom(sprite, effect: effect, reduceMotion: reduceMotion)
                            let anchor = frame.minY + frame.height * StoryStagingMath.faceAnchor.y
                            let lowered = StoryStagingMath.placement(sprite, reduceMotion: reduceMotion, in: size).height
                            // Zoom is about her face; the sprite's own scale and offsets never raise the bottom.
                            let bottom = anchor + (frame.maxY - anchor) * zoom + lowered * zoom
                            XCTAssertGreaterThanOrEqual(bottom, floorTop + 22, "\(size) \(scaled) \(sprite) \(effect)")
                        }
                    }
                }
            }
        }
    }

    func testHerEyesSitHalfwayBetweenTheSafeTopAndTheTextBox() {
        for size in [phone, small] {
            let height = StoryStagingMath.dialogueHeight(scaled: 170, screenHeight: size.height)
            let floorTop = StoryStagingMath.floorTop(screenHeight: size.height, safeBottom: 34, dialogueHeight: height)
            let frame = StoryStagingMath.spriteFrame(in: size, safeTop: 59, floorTop: floorTop, aspect: 0.894)
            let eyes = frame.minY + frame.height * StoryStagingMath.faceAnchor.y
            XCTAssertEqual(eyes, (59 + floorTop) / 2, accuracy: 0.5)
            XCTAssertEqual(frame.midX, size.width / 2, accuracy: 0.5)
        }
    }

    // MARK: Appearing and disappearing

    func testEveryAppearanceAndDisappearanceFadesWithASmallSlide() {
        XCTAssertTrue(StoryStagingMath.isPresent(NarrativeSprite(expression: "sad")))
        XCTAssertFalse(StoryStagingMath.isPresent(NarrativeSprite(art: .full, visible: false, expression: "sad")))
        XCTAssertFalse(StoryStagingMath.isPresent(NarrativeSprite(expression: "sad", y: 1)), "slid out")
        XCTAssertTrue(StoryStagingMath.isPresent(NarrativeSprite(expression: "smile", y: 0.5)), "only lowered")

        XCTAssertEqual(StoryStagingMath.presenceShift(isPresent: false, reduceMotion: false), StoryStagingMath.presenceSlide)
        XCTAssertEqual(StoryStagingMath.presenceShift(isPresent: true, reduceMotion: false), 0)
        XCTAssertEqual(StoryStagingMath.presenceShift(isPresent: false, reduceMotion: true), 0, "fade only")
        let out = NarrativeSprite(expression: "sad", y: 1)
        XCTAssertEqual(StoryStagingMath.placement(out, reduceMotion: true, in: phone).height, 0, "fade only")
        XCTAssertGreaterThan(StoryStagingMath.placement(out, reduceMotion: false, in: phone).height, 0)

        var staging = StoryStaging.initial
        XCTAssertEqual(StoryStagingMath.presenceDuration(for: staging, reduceMotion: false), 0.3, "with no duration too")
        staging.effect = .dissolve
        staging.duration = 1
        XCTAssertEqual(StoryStagingMath.presenceDuration(for: staging, reduceMotion: false), 1)
        XCTAssertEqual(StoryStagingMath.presenceDuration(for: staging, reduceMotion: true), 0.3)
    }

    // MARK: Close

    private func playedFixture(to node: String, result: StoryWorkoutResult? = nil) throws -> StoryPlayerModel {
        let model = try StoryTestFixtures.model(seed: 3)
        model.revealsInstantly = true
        model.resume(scene: "fixture", node: node, picks: ["n07": 0], result: result)
        return model
    }

    func testTheCloseNoticeSaysWhatIsKeptAtEachPoint() throws {
        let reading = try playedFixture(to: "n06")
        XCTAssertEqual(reading.closeState, .beforeWorkout)
        XCTAssertTrue(reading.closeNotice.contains("picks up where you left off"))
        XCTAssertFalse(reading.closeNotice.contains("week"))

        reading.closeContext = { (saves: true, weekRunning: true, savedWorkout: false) }
        XCTAssertTrue(reading.closeNotice.contains("If this week ends first"))

        let choosing = try playedFixture(to: "n13")
        XCTAssertEqual(choosing.closeState, .choosingWorkout)
        XCTAssertTrue(choosing.closeNotice.contains("No workout is recorded yet"))

        let after = try playedFixture(to: "n18", result: .complete)
        after.closeContext = { (saves: true, weekRunning: false, savedWorkout: true) }
        XCTAssertEqual(after.closeState, .afterWorkout(savedWorkout: true))
        XCTAssertTrue(after.closeNotice.contains("Your workout and your place are saved"))
        after.closeContext = { (saves: true, weekRunning: false, savedWorkout: false) }
        XCTAssertTrue(after.closeNotice.contains("your choice"), "after Not today there is no workout to keep")

        reading.closeContext = { (saves: false, weekRunning: false, savedWorkout: false) }
        XCTAssertEqual(reading.closeState, .replay)
        XCTAssertTrue(reading.closeNotice.contains("lose your place"))
    }

    // MARK: Never mind

    private func host() throws -> StoryHost {
        let host = StoryHost(content: try StoryTestFixtures.content(), state: StoryState(), config: .placeholderDefault,
                             now: { Date(timeIntervalSince1970: 1_800_000_000) })
        return host
    }

    /// "Never mind" is `endVisit` alone: the visit stays open at the workout step, and Continue Story returns to it.
    func testLeavingTheWorkoutStepKeepsTheVisitOpenWithNoPenalty() throws {
        let host = try host()
        host.beginVisit(scene: nil)
        // The fixture story has no `first-run`, so the scene is started by name through the saved-visit path.
        host.keeper.apply(.visitStarted(sceneID: "fixture"))
        host.endVisit()
        host.beginVisit()
        let model = try XCTUnwrap(host.model)
        model.revealsInstantly = true
        for _ in 0..<40 where model.phase != .awaitingWorkout {
            if case .waiting = model.phase { model.waitFinished() } else { model.advance() }
        }
        XCTAssertEqual(model.phase, .awaitingWorkout)
        let before = host.state

        host.endVisit()

        XCTAssertEqual(host.state, before, "nothing is recorded")
        XCTAssertNil(host.state.activeVisit?.result)
        host.beginVisit()
        XCTAssertEqual(host.model?.phase, .awaitingWorkout)
    }

    func testTheChooserShowsItsWayOutOnEveryPage() throws {
        let many = (1...14).map { StoryWorkoutEntry(title: "Routine \($0)", option: .routine(UUID())) }
        for (page, id, ways) in [
            (StoryWorkoutChooser.Page.root, "root", ["story.workout.notToday", "story.workout.neverMind"]),
            (.routines, "routines", ["story.workout.back"]),
            (.quickStart, "quickStart", ["story.workout.back"])
        ] {
            for size in [phone, small] {
                let result = try SnapshotHost.render(
                    StoryWorkoutChooser(today: StoryWorkoutEntry(title: "Today's Session", option: .todaySession),
                                        routines: many, exercises: many, page: page,
                                        onLaunch: { _ in }, onNotToday: {})
                        .padding(HomeStyle.margin)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                        .background(RePhaseColors.porcelain),
                    frameId: "story-chooser-\(id)-\(Int(size.height))", testCase: self, size: size,
                    motionPolicy: .reduced, colorScheme: .light
                )
                StorySnapshotOutput.write(result.drawn, name: "story-chooser-\(id)-\(Int(size.height))")
                let panel = try XCTUnwrap(result.snapshotMeasuredAnchors["story.workout"])
                for way in ways {
                    let button = try XCTUnwrap(result.snapshotMeasuredAnchors[way], "\(id) \(way)")
                    XCTAssertGreaterThanOrEqual(button.height, 44, "\(id) \(way)")
                    XCTAssertTrue(panel.insetBy(dx: -0.5, dy: -0.5).contains(button), "\(id) \(way) is in view")
                }
            }
        }
    }
}
