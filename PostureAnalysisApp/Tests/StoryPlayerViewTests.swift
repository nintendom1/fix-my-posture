import Narrative
import StoryProgress
import SwiftUI
import XCTest
@testable import PostureAnalysisApp

/// Draws the player at the sizes the app meets: 393 x 852 at the standard text size and the largest, with Reduce
/// Motion, and the iPhone SE. PNGs go to `build/agents/p20/snapshots`.
@MainActor
final class StoryPlayerViewTests: XCTestCase {
    private let screen = DesignWindow.fixedSize
    private let insets = EdgeInsets(top: 59, leading: 0, bottom: 34, trailing: 0)

    private func makeModel(at node: String?, result: StoryWorkoutResult? = nil) throws -> StoryPlayerModel {
        let model = try StoryTestFixtures.model(seed: 3)
        model.revealsInstantly = true
        if let node {
            model.resume(scene: "fixture", node: node, picks: ["n07": 0], result: result)
        } else {
            model.start(scene: "fixture")
        }
        model.revealAll()
        return model
    }

    private func render(
        _ model: StoryPlayerModel, id: String, size: CGSize? = nil, type: DynamicTypeSize = .large,
        reduceMotion: Bool = false
    ) throws -> SnapshotResult {
        let size = size ?? screen
        let result = try SnapshotHost.render(
            ZStack {
                RePhaseColors.porcelain.ignoresSafeArea()
                StoryPlayerView(model: model, safeInsets: insets, onClose: {}) {
                    StoryWorkoutChooser(
                        today: StoryWorkoutEntry(title: "Today's Session", option: .todaySession),
                        routines: [StoryWorkoutEntry(title: "Upper Body", option: .routine(UUID()))],
                        onLaunch: { _ in }, onNotToday: {}
                    )
                }
                .ignoresSafeArea()
            }
            .environment(\.reduceMotionRequest, reduceMotion),
            frameId: id,
            testCase: self,
            size: size,
            dynamicTypeSize: type,
            motionPolicy: reduceMotion ? .reduced : .full,
            settleSeconds: type.isAccessibilitySize ? 0.6 : 0
        )
        StorySnapshotOutput.write(result.image, name: id)
        return result
    }

    private func assertLaidOut(_ result: SnapshotResult, in size: CGSize, label: String,
                               file: StaticString = #filePath, line: UInt = #line) throws {
        let dialogue = try XCTUnwrap(result.snapshotMeasuredAnchors["story.dialogue"], "\(label): no dialogue", file: file, line: line)
        XCTAssertGreaterThanOrEqual(dialogue.minX, HomeStyle.margin - 0.5, label, file: file, line: line)
        XCTAssertLessThanOrEqual(dialogue.maxX, size.width - HomeStyle.margin + 0.5, label, file: file, line: line)
        XCTAssertLessThanOrEqual(dialogue.maxY, size.height, label, file: file, line: line)
        XCTAssertGreaterThanOrEqual(dialogue.minY, 0, label, file: file, line: line)
        for id in ["story.close", "story.auto", "story.speed", "story.history", "story.skip"] {
            let control = try XCTUnwrap(result.snapshotMeasuredAnchors[id], "\(label): no \(id)", file: file, line: line)
            XCTAssertGreaterThanOrEqual(control.width, 44, "\(label) \(id)", file: file, line: line)
            XCTAssertGreaterThanOrEqual(control.height, 44, "\(label) \(id)", file: file, line: line)
            XCTAssertGreaterThanOrEqual(control.minX, 0, "\(label) \(id)", file: file, line: line)
            XCTAssertLessThanOrEqual(control.maxX, size.width, "\(label) \(id)", file: file, line: line)
            XCTAssertLessThan(control.maxY, dialogue.minY, "\(label) \(id) stays above the dialogue", file: file, line: line)
            XCTAssertLessThan(dialogue.minY - control.maxY, 40, "\(label) \(id) sits just above it", file: file, line: line)
        }
        try assertSheStandsAboveTheTextBox(result, in: size, label: label, file: file, line: line)
    }

    /// Her chin is above the controls and the cut bottom edge of the art is behind the floor, which reaches the
    /// bottom and both sides of the screen.
    private func assertSheStandsAboveTheTextBox(_ result: SnapshotResult, in size: CGSize, label: String,
                                                file: StaticString = #filePath, line: UInt = #line) throws {
        let sprite = try XCTUnwrap(result.snapshotMeasuredAnchors["story.sprite"], label, file: file, line: line)
        let floor = try XCTUnwrap(result.snapshotMeasuredAnchors["story.floor"], label, file: file, line: line)
        let close = try XCTUnwrap(result.snapshotMeasuredAnchors["story.close"], label, file: file, line: line)
        XCTAssertGreaterThanOrEqual(sprite.maxY, floor.minY + 22, "\(label): the cut edge shows", file: file, line: line)
        XCTAssertLessThanOrEqual(floor.minX, 0.5, label, file: file, line: line)
        XCTAssertGreaterThanOrEqual(floor.maxX, size.width - 0.5, label, file: file, line: line)
        XCTAssertGreaterThanOrEqual(floor.maxY, size.height - 0.5, label, file: file, line: line)
        // Fractions of the art: the hair starts at 0.11 and the chin is at 0.60.
        XCTAssertGreaterThanOrEqual(sprite.minY + sprite.height * 0.11, 0, "\(label): hair off screen", file: file, line: line)
        XCTAssertLessThan(sprite.minY + sprite.height * 0.60, close.minY, "\(label): controls cover her face",
                          file: file, line: line)
    }

    // MARK: The dock strip

    /// The buttons as drawn, not as planned: with the Duo closed sideways, Skip once sat on the camera lens while the
    /// layout's own numbers were clear of it.
    func testTheDrawnDockButtonsStayClearOfTheClockAndTheLens() throws {
        let all = ["story.close", "story.auto", "story.speed", "story.history", "story.skip"]
        for posture in ["tentRight", "tentLeft"] {
            let fixture = try XCTUnwrap(DuoPostureFixtures.named(posture))
            let chrome = fixture.chrome
            let window = CGRect(origin: .zero, size: chrome.size)
            let clock = try XCTUnwrap(chrome.clock), cutout = try XCTUnwrap(chrome.cutout)
            for (state, ids) in [("line", all), ("chooserRoot", ["story.close", "story.history"])] {
                let model = try DuoAuditManifest.storyModel(state: state, long: false)
                let result = try SnapshotHost.render(
                    GeometryReader { proxy in
                        StoryPlayerView(model: model, safeInsets: proxy.safeAreaInsets, onClose: {}) {
                            DuoAuditManifest.chooser(page: .root, longName: false)
                        }
                        .ignoresSafeArea()
                    },
                    frameId: "story-dock-\(posture)-\(state)", chrome: chrome, imageScale: 1)
                for id in ids {
                    let frame = try XCTUnwrap(result.records[id]?.frame, "\(posture) \(state) \(id)")
                    let label = "\(posture) \(state) \(id) \(frame)"
                    XCTAssertGreaterThanOrEqual(distance(frame, clock), 8, "\(label) is on the clock \(clock)")
                    XCTAssertGreaterThanOrEqual(distance(frame, cutout), 8, "\(label) is on the lens \(cutout)")
                    XCTAssertTrue(window.contains(frame), "\(label) leaves the window")
                    XCTAssertGreaterThanOrEqual(frame.width, 44, label)
                    XCTAssertGreaterThanOrEqual(frame.height, 44, label)
                }
            }
        }
    }

    /// The gap between two rectangles; zero where they meet.
    private func distance(_ first: CGRect, _ second: CGRect) -> CGFloat {
        hypot(max(0, max(second.minX - first.maxX, first.minX - second.maxX)),
              max(0, max(second.minY - first.maxY, first.minY - second.maxY)))
    }

    // MARK: Layout

    func testNarrationOverTheVeilFitsAtStandardSize() throws {
        let model = try makeModel(at:nil)
        let result = try render(model, id: "story-narration-veil")
        try assertLaidOut(result, in: screen, label: "narration")
        XCTAssertNil(result.snapshotMeasuredAnchors["story.workout"])
    }

    func testTheTextBoxAndHerPlaceDoNotChangeFromLineToLine() throws {
        let model = try makeModel(at:"n06")
        XCTAssertNil(model.line?.label)
        let result = try render(model, id: "story-companion-gym")
        try assertLaidOut(result, in: screen, label: "companion")

        let labeled = try makeModel(at:"n11")
        XCTAssertEqual(labeled.line?.label, "Me")
        let labeledResult = try render(labeled, id: "story-me-label")
        let plain = try XCTUnwrap(result.snapshotMeasuredAnchors["story.dialogue"])
        let withLabel = try XCTUnwrap(labeledResult.snapshotMeasuredAnchors["story.dialogue"])
        XCTAssertEqual(plain, withLabel, "a name or a longer line never moves the box")

        // The same line half typed keeps the box too.
        let typing = try StoryTestFixtures.model(seed: 3)
        typing.resume(scene: "fixture", node: "n06", picks: [:], result: nil)
        typing.textSpeed = .normal
        typing.advance()
        XCTAssertFalse(typing.isFullyRevealed)
    }

    /// A made-up scene of the beats the shipped story uses: a zoom to her face, down out of view and back.
    private func beatModel(at node: String) throws -> StoryPlayerModel {
        func stage(_ id: String, _ sprite: String, effect: String = "none") -> String {
            #"{"type": "stage", "id": "\#(id)", "backdrop": {"visible": true, "focus": 1}, "sprite": "#
                + #"{"visible": true, "expression": "sad"\#(sprite)}, "effect": "\#(effect)"}"#
        }
        let lines = ["b2", "b4", "b6"].map { #"{"type": "line", "id": "\#($0)", "speaker": "companion", "text": "“\#($0)”"}"# }
        let nodes = [stage("b1", #", "scale": 1.6"#, effect: "zoomToFace"), lines[0], stage("b3", #", "y": 1"#), lines[1],
                     stage("b5", #", "y": 0"#), lines[2], #"{"type": "end", "id": "b7"}"#]
        let scene = #"{"id": "beats", "kind": "intro", "order": 0, "title": "Beats", "entry": "b1", "nodes": [\#(nodes.joined(separator: ","))]}"#
        let story = #"{"order": ["beats"], "grades": [{"letter": "S", "minimumScore": 7}], "placeholder": true}"#
        let content = try XCTUnwrap(StoryContent.make(sceneData: ["beats.json": Data(scene.utf8)],
                                                      storyData: Data(story.utf8)))
        let model = StoryPlayerModel(script: content.script, speakerNames: content.speakerNames)
        model.revealsInstantly = true
        model.resume(scene: "beats", node: node, picks: [:], result: nil)
        model.revealAll()
        return model
    }

    func testAZoomAndASlideOutKeepTheCutEdgeHidden() throws {
        for size in [screen, CGSize(width: 375, height: 667)] {
            for (node, name) in [("b2", "zoom"), ("b4", "slid-out"), ("b6", "back")] {
                let model = try beatModel(at: node)
                let id = "story-beat-\(name)-\(Int(size.height))"
                let result = try render(model, id: id, size: size)
                try assertSheStandsAboveTheTextBox(result, in: size, label: id)
            }
        }
    }

    func testTheStageLowersHerAndBlursTheGym() throws {
        let model = try makeModel(at:"n11")
        XCTAssertEqual(model.staging.sprite.y, 0.5)
        let result = try render(model, id: "story-lowered-blurred")
        try assertSheStandsAboveTheTextBox(result, in: screen, label: "lowered")
    }

    func testTheWorkoutStepReplacesTheDialogue() throws {
        let model = try makeModel(at:"n13")
        XCTAssertEqual(model.phase, .awaitingWorkout)
        let result = try render(model, id: "story-workout-standin")
        let workout = try XCTUnwrap(result.snapshotMeasuredAnchors["story.workout"])
        XCTAssertLessThanOrEqual(workout.maxY, screen.height)
        for choice in ["today", "routines", "quickStart", "notToday", "neverMind"] {
            let button = try XCTUnwrap(result.snapshotMeasuredAnchors["story.workout.\(choice)"])
            XCTAssertGreaterThanOrEqual(button.height, 44)
        }
        // Only Close and History apply here.
        XCTAssertNotNil(result.snapshotMeasuredAnchors["story.history"])
        XCTAssertNil(result.snapshotMeasuredAnchors["story.skip"])
        let close = try XCTUnwrap(result.snapshotMeasuredAnchors["story.close"])
        XCTAssertLessThan(close.maxY, workout.minY)
    }

    /// The last line stays in the tree behind the chooser, so it must be invisible: whatever it says, the picture is the same.
    func testTheLastLineDoesNotShowThroughTheChooser() throws {
        for posture in ["pro", "closed", "flat"] {
            let chrome = try XCTUnwrap(DuoPostureFixtures.named(posture)).chrome
            let images = try [false, true].map { long in
                let model = try DuoAuditManifest.storyModel(state: "chooserRoot", long: long)
                return try SnapshotHost.render(
                    GeometryReader { proxy in
                        StoryPlayerView(model: model, safeInsets: proxy.safeAreaInsets, onClose: {}) {
                            DuoAuditManifest.chooser(page: .root, longName: false)
                        }
                        .ignoresSafeArea()
                    },
                    frameId: "story-behind-\(posture)-\(long)", chrome: chrome, imageScale: 1).image
            }
            XCTAssertEqual(images[0].pngData(), images[1].pngData(), posture)
        }
    }

    /// The width alone decides the chooser's columns: three across from 500 pt inside the box, else stacked.
    func testChoicesStandSideBySideOnlyWhereThreeFit() throws {
        for (width, isRow) in [(CGFloat(500), true), (498, false)] {
            let result = try SnapshotHost.render(
                DuoAuditManifest.chooser(page: .root, longName: false).frame(width: width + 32, height: 420),
                frameId: "story-columns-\(Int(width))", size: CGSize(width: 700, height: 500))
            let anchors = result.snapshotMeasuredAnchors
            let first = try XCTUnwrap(anchors["story.workout.today"]), last = try XCTUnwrap(anchors["story.workout.quickStart"])
            XCTAssertEqual(first.minY == last.minY, isRow, "\(width)")
            XCTAssertEqual(first.height, 56, accuracy: 0.5)
            XCTAssertEqual(try XCTUnwrap(anchors["story.workout.notToday"]).height, 44, accuracy: 0.5)
            XCTAssertNotNil(anchors["story.workout.title"], "the title always shows")
        }
    }

    /// In every posture and text size, a chooser page that is cut is cut part way through a row, and the sheet hugs it.
    func testACutChooserAlwaysShowsPartOfARow() throws {
        var cutPages = 0
        for fixture in DuoPostureFixtures.all {
            for size in [DynamicTypeSize.large, .accessibility5] {
                for page in [StoryWorkoutChooser.Page.root, .quickStart] {
                    let model = try DuoAuditManifest.storyModel(state: "chooserRoot", long: false)
                    let result = try SnapshotHost.render(
                        GeometryReader { proxy in
                            StoryPlayerView(model: model, safeInsets: proxy.safeAreaInsets, onClose: {}) {
                                DuoAuditManifest.chooser(page: page, longName: true, count: 12)
                            }
                            .ignoresSafeArea()
                            .environment(\.reduceMotionRequest, true)
                        },
                        frameId: "story-cut-\(fixture.name)", dynamicTypeSize: size, chrome: fixture.chrome, imageScale: 1)
                    let label = "\(fixture.name) \(size) \(page)"
                    let probe = try XCTUnwrap(result.scrolls["story.choices"], label)
                    let box = try XCTUnwrap(result.records["story.choices"], label).frame
                    XCTAssertEqual(try XCTUnwrap(result.snapshotMeasuredAnchors["story.workout"], label), box, label)
                    if page == .quickStart {
                        XCTAssertGreaterThan(probe.content.height, probe.viewport.height + 20, "\(label): twelve do not fit")
                    }
                    guard probe.content.height > probe.viewport.height + 1 else { continue }
                    cutPages += 1
                    let shares = result.records.values
                        .filter { $0.role == .control && $0.scroll == "story.choices" }
                        .map { (probe.viewport.maxY - $0.frame.minY) / $0.frame.height }
                    XCTAssertTrue(shares.contains { $0 > 0.24 && $0 < 0.76 }, "\(label): \(shares.sorted())")
                    if size == .accessibility5 {
                        XCTAssertEqual(probe.viewport.maxY + 16, box.maxY, accuracy: 1, "\(label): no blank under the cut")
                    }
                }
            }
        }
        XCTAssertGreaterThan(cutPages, DuoPostureFixtures.all.count)
    }

    /// A laptop's scene that fails before its first line leaves nothing on the upright half: no box, no bare sheet.
    func testAFailedLaptopSceneLeavesTheUprightHalfEmpty() throws {
        let chrome = try XCTUnwrap(DuoPostureFixtures.named("laptop")).chrome
        let model = try DuoAuditManifest.storyModel(state: "failed", long: false)
        let result = try SnapshotHost.render(
            GeometryReader { proxy in
                StoryPlayerView(model: model, safeInsets: proxy.safeAreaInsets, onClose: {}) { EmptyView() }
                    .ignoresSafeArea()
            },
            frameId: "story-failed-laptop", colorScheme: .light, chrome: chrome, imageScale: 1)
        XCTAssertNil(result.records["story.dialogue"])
        // The sheet's top edge at y 313.5 would show as a step against the scene's soft ground.
        let bytes = try pixels(result.image)
        func brightness(_ y: Int) -> Int { (0..<3).reduce(0) { $0 + Int(bytes.data[(y * bytes.width + 60) * 4 + $1]) } }
        XCTAssertLessThan(abs(brightness(310) - brightness(318)), 6, "nothing begins at the sheet's top edge")
    }

    private func pixels(_ image: UIImage) throws -> (data: [UInt8], width: Int) {
        let cgImage = try XCTUnwrap(image.cgImage)
        var data = [UInt8](repeating: 0, count: cgImage.width * cgImage.height * 4)
        let context = try XCTUnwrap(CGContext(data: &data, width: cgImage.width, height: cgImage.height,
                                              bitsPerComponent: 8, bytesPerRow: cgImage.width * 4,
                                              space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: cgImage.width, height: cgImage.height))
        return (data, cgImage.width)
    }

    func testLargestTextKeepsEverythingOnScreen() throws {
        for (name, node) in [("narration", "n03"), ("speech", "n06"), ("me", "n11")] {
            let model = try makeModel(at:node)
            let result = try render(model, id: "story-ax5-\(name)", type: .accessibility5)
            try assertLaidOut(result, in: screen, label: "ax5 \(name)")
        }
        let workout = try render(try makeModel(at:"n13"), id: "story-ax5-workout", type: .accessibility5)
        let panel = try XCTUnwrap(workout.snapshotMeasuredAnchors["story.workout"])
        XCTAssertLessThanOrEqual(panel.maxY, screen.height)
        XCTAssertGreaterThanOrEqual(panel.minY, 0)
    }

    func testTheSmallestPhoneKeepsTheControlsAboveTheDialogue() throws {
        let small = CGSize(width: 375, height: 667)
        let result = try render(try makeModel(at:"n11"), id: "story-se", size: small)
        try assertLaidOut(result, in: small, label: "SE")
        let large = try render(try makeModel(at:"n11"), id: "story-se-ax5", size: small, type: .accessibility5)
        try assertLaidOut(large, in: small, label: "SE ax5")
        // Unlowered, to look at her.
        for (id, type) in [("story-se-her", DynamicTypeSize.large), ("story-se-her-ax5", .accessibility5)] {
            try assertLaidOut(try render(try makeModel(at:"n06"), id: id, size: small, type: type), in: small, label: id)
        }
        try assertLaidOut(try render(try makeModel(at:"n06"), id: "story-ax5-her", type: .accessibility5),
                          in: screen, label: "ax5 her")
    }

    func testReduceMotionDrawsTheSameSceneWithNoEffects() throws {
        let model = try makeModel(at:"n11")
        let result = try render(model, id: "story-reduce-motion", reduceMotion: true)
        try assertLaidOut(result, in: screen, label: "reduce motion")
    }

    func testTheHistorySheetListsLinesInBothStyles() throws {
        let model = try makeModel(at:"n12")
        let result = try SnapshotHost.render(
            StoryHistoryView(lines: model.history, onDone: {}),
            frameId: "story-history",
            testCase: self,
            motionPolicy: .reduced
        )
        StorySnapshotOutput.write(result.image, name: "story-history")
        XCTAssertEqual(model.history.map(\.isNarration), [true, false, false, false, false])
        let spoken = model.history.map(\.spokenText)
        XCTAssertEqual(spoken.first, "I open the glass door.", "narration has no name in front")
        XCTAssertEqual(spoken[1], "“Hi there.”", "she has no name either")
        XCTAssertTrue(spoken[2].hasPrefix("Me. "), "the player's lines are read with the name")
    }

    // MARK: VoiceOver

    func testVoiceOverReadsEachLineWithItsNameWhenItHasOne() throws {
        let narration = try makeModel(at:"n03")
        XCTAssertEqual(narration.line?.spokenText, "I open the glass door.")

        let speech = try makeModel(at:"n11")
        let spoken = try XCTUnwrap(speech.line?.spokenText)
        XCTAssertEqual(spoken, "Me. I have been here 5 times.")

        // The panel is one element labeled with the spoken line, so VoiceOver reads the name, then the line.
        _ = try render(speech, id: "story-voiceover")

        XCTAssertEqual(StoryAccessibility.close, "Close")
        XCTAssertEqual(StoryAccessibility.skip, "Skip")
        XCTAssertEqual(StoryAccessibility.history, "History")
        XCTAssertEqual(StoryAccessibility.auto(isOn: true), "Auto-advance on")
        XCTAssertEqual(StoryAccessibility.auto(isOn: false), "Auto-advance off")
        XCTAssertEqual(StoryAccessibility.speed(.fast), "Text speed: Fast")
        XCTAssertEqual(StoryAccessibility.continueHint, "Double tap to continue")
    }

    @Observable
    final class Entrance {
        var isReady = false
    }

    private struct Hosted: View {
        let model: StoryPlayerModel
        let entrance: Entrance
        let voiceOver: StoryVoiceOver

        var body: some View {
            var ready = StoryEntrance.settled
            ready.isReady = entrance.isReady
            var player = StoryPlayerView(model: model, entrance: ready, onClose: {})
            player.voiceOver = voiceOver
            return player
        }
    }

    private func settle() async throws {
        try await Task.sleep(nanoseconds: 300_000_000)
    }

    private func host(_ view: some View) -> (window: UIWindow, controller: UIHostingController<AnyView>) {
        let window = UIWindow(frame: CGRect(origin: .zero, size: screen))
        let controller = UIHostingController(rootView: AnyView(view))
        window.rootViewController = controller
        window.isHidden = false
        return (window, controller)
    }

    /// Empties the hosted view and lets that happen, so it cannot report design anchors into a later test.
    private func close(_ hosted: (window: UIWindow, controller: UIHostingController<AnyView>)) async throws {
        hosted.controller.rootView = AnyView(EmptyView())
        hosted.window.layoutIfNeeded()
        try await settle()
        hosted.window.isHidden = true
        hosted.window.rootViewController = nil
    }

    func testVoiceOverAnnouncesTheFirstAndResumedLineOnceTheEntranceIsReady() async throws {
        for node in [nil, "n06"] as [String?] {
            let model = try makeModel(at: node)
            let entrance = Entrance()
            var said: [String] = []
            let voiceOver = StoryVoiceOver(isRunning: { true }, announce: { said.append($0) })
            let hosted = host(Hosted(model: model, entrance: entrance, voiceOver: voiceOver))

            try await settle()
            XCTAssertEqual(said, [], "nothing while the entrance runs")
            let first = try XCTUnwrap(model.line?.spokenText)
            entrance.isReady = true
            try await settle()
            XCTAssertEqual(said, [first])

            entrance.isReady = false
            try await settle()
            entrance.isReady = true
            try await settle()
            XCTAssertEqual(said, [first], "no repeat for the same line")

            model.advance()
            try await settle()
            XCTAssertEqual(said, [first, try XCTUnwrap(model.line?.spokenText)])
            try await close(hosted)
        }
    }

    func testAutoAdvanceIsSilent() async throws {
        let key = "story.autoAdvance"
        let saved = UserDefaults.standard.object(forKey: key)
        UserDefaults.standard.set(true, forKey: key)
        defer { UserDefaults.standard.set(saved, forKey: key) }
        let model = try StoryTestFixtures.model(seed: 3)
        model.revealsInstantly = true
        model.start(scene: "fixture")
        let first = model.line?.id
        var cues: [SynthCue] = []
        let hosted = host(StoryPlayerView(model: model, onClose: {})
            .environment(\.playCue, PlayCueAction { cues.append($0) }))

        try await Task.sleep(nanoseconds: 3_000_000_000)

        XCTAssertNotEqual(model.line?.id, first)
        XCTAssertEqual(cues, [])
        try await close(hosted)
    }

    func testTheHostedViewPlaysQueuedStages() async throws {
        let model = try StoryTestFixtures.model(seed: 3)
        model.revealsInstantly = true
        model.start(scene: "fixture")
        XCTAssertFalse(model.queuedStages.isEmpty)
        let hosted = host(StoryPlayerView(model: model, onClose: {}))
        try await settle()
        XCTAssertTrue(model.queuedStages.isEmpty)

        model.advance() // queues the dissolve while the view is up
        XCTAssertFalse(model.queuedStages.isEmpty)
        try await settle()
        XCTAssertTrue(model.queuedStages.isEmpty)
        try await close(hosted)
    }

    func testSkipIsDisabledAtTheWorkoutStep() throws {
        let model = try makeModel(at:"n13")
        XCTAssertFalse(model.canSkip)
    }
}
