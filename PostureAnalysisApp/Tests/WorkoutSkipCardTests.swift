import SwiftUI
import XCTest
@testable import PostureAnalysisApp

/// The card that a tap on the skip button opens: what it offers, where it stands and what closes it. Read as VoiceOver
/// reads it, in a real window, and as it is drawn.
@MainActor
final class WorkoutSkipCardTests: XCTestCase {
    private static let labels = ["Next set", "Skip to next exercise", "Switch exercise", "Restart set"]

    @Observable final class Inputs {
        var posture = "pro"
        var frameID = "camera-active"
        var card = false
        var tooHard = false
        var alone = false
        var voiceOver = false
        var switchControl = false
        var cardWait = WorkoutCameraScreen.skipCardSeconds
        @ObservationIgnored var intents: [WorkoutIntent] = []
        @ObservationIgnored var cues = 0
    }

    private struct Screen: View {
        let inputs: Inputs

        var body: some View {
            if let chrome = DuoPostureFixtures.named(inputs.posture)?.chrome {
                WorkoutCameraFixtures.screen(frameID: inputs.frameID, chrome: chrome,
                                             tooHardOfferIsOpen: inputs.tooHard, questionCardIsOpen: inputs.card,
                                             isVoiceOverRunning: { inputs.voiceOver },
                                             isSwitchControlRunning: { inputs.switchControl }, alone: inputs.alone,
                                             skipCardWaitSeconds: inputs.cardWait,
                                             onIntent: { inputs.intents.append($0) })
                    .environment(\.windowChrome, chrome)
                    .environment(\.playCue, PlayCueAction { _ in inputs.cues += 1 })
            }
        }
    }

    func testAQuickTapOpensEverythingThatAppliesNearestFirst() throws {
        try hosting(animated: false) { inputs, root, change in
            for posture in TestTier.cases(["pro", "se", "closed", "tentLeft", "tentRight", "flat", "book", "laptop"],
                                          short: ["closed", "tentLeft", "laptop"]) {
                change { inputs.posture = posture }
                let button = try self.button(root)
                XCTAssertEqual(button.accessibilityValue, "Collapsed", posture)
                XCTAssertEqual(self.offered(root), [], posture)
                change { _ = button.accessibilityActivate() }
                XCTAssertEqual(inputs.intents, [], "\(posture): the tap only opens")
                XCTAssertEqual(try self.button(root).accessibilityValue, "Expanded", posture)
                XCTAssertEqual(self.offered(root), Self.labels, "\(posture): nearest the button first")

                let chrome = try XCTUnwrap(DuoPostureFixtures.named(posture)).chrome
                let frames = try Self.labels.map { try XCTUnwrap(self.element($0, in: root), posture).accessibilityFrame }
                let skip = try self.button(root).accessibilityFrame
                let pause = try XCTUnwrap(self.element("Pause", in: root), posture).accessibilityFrame
                let window = CGRect(origin: .zero, size: chrome.size)
                    .inset(by: UIEdgeInsets(top: 20, left: 20, bottom: max(20, chrome.safeInsets.bottom), right: 20))
                for (index, frame) in frames.enumerated() {
                    let label = "\(posture) \(Self.labels[index]): \(frame), button \(skip)"
                    XCTAssertGreaterThanOrEqual(frame.height, 43.5, label)
                    XCTAssertTrue(window.insetBy(dx: -0.5, dy: -0.5).contains(frame), label)
                    XCTAssertTrue(chrome.clear(frame), label)
                    XCTAssertFalse(frame.insetBy(dx: 0.5, dy: 0.5).intersects(pause), label)
                    if posture == "laptop" {
                        XCTAssertLessThanOrEqual(frame.maxY, skip.minY - 9.5, label)
                    } else if posture == "tentLeft" {
                        XCTAssertGreaterThanOrEqual(frame.minX, skip.maxX + 9.5, label)
                    } else {
                        XCTAssertLessThanOrEqual(frame.maxX, skip.minX - 9.5, label)
                    }
                    if index > 0 {
                        // Rows of one card: a divider apart, and each as wide as the others.
                        XCTAssertEqual(frames[index - 1].minY - frame.maxY, 1, accuracy: 0.5, label)
                        XCTAssertEqual(frame.minX, frames[0].minX, accuracy: 0.5, label)
                        XCTAssertEqual(frame.width, frames[0].width, accuracy: 0.5, label)
                    }
                }
                let again = try self.button(root)
                change { _ = again.accessibilityActivate() }
                XCTAssertEqual(self.offered(root), [], "\(posture): a second tap closes")
                XCTAssertEqual(try self.button(root).accessibilityValue, "Collapsed", posture)
                XCTAssertEqual(inputs.intents, [], posture)
            }
        }
    }

    /// No touch and hold and no rotor: the card is the one way in. The mic keeps its own menu.
    func testTheButtonHasNoMenuAndNoCustomActions() throws {
        try hosting(animated: false) { inputs, root, change in
            for posture in TestTier.cases(["pro", "closed", "laptop"], short: ["closed"]) {
                change { inputs.posture = posture }
                let window = try XCTUnwrap((root as? UIView)?.window)
                let button = try self.button(root)
                XCTAssertFalse(self.offersMenu(at: button, in: window), posture)
                XCTAssertTrue(self.offersMenu(at: try XCTUnwrap(self.element("Listening for voice commands", in: root)),
                                              in: window), "\(posture): the probe finds the mic's menu")
                XCTAssertEqual(button.accessibilityCustomActions?.count ?? 0, 0, posture)
                XCTAssertEqual(button.accessibilityHint ?? "", "", posture)
            }
        }
    }

    /// The guide is hidden from VoiceOver while the card is open. When it is back, a fold must not leave the skip
    /// button with the outline of both.
    func testTheButtonKeepsItsOwnOutlineAfterTheCardClosesAndTheWindowChanges() throws {
        try hosting { inputs, root, change in
            for posture in TestTier.cases(["pro", "closed", "tentLeft", "laptop", "book", "pro"],
                                          short: ["closed", "laptop"]) {
                change { inputs.posture = posture }
                for _ in 0..<2 {
                    let button = try self.button(root)
                    XCTAssertEqual(button.accessibilityFrame.width, 44, accuracy: 0.5, posture)
                    XCTAssertEqual(button.accessibilityFrame.height, 44, accuracy: 0.5, posture)
                    change { _ = button.accessibilityActivate() }
                }
            }
        }
    }

    func testAChoiceRunsItAndClosesTheCard() throws {
        try hosting(animated: false) { inputs, root, change in
            let intents: [WorkoutIntent] = [.nextSet, .nextExercise, .changeExercise, .restartSet]
            for posture in TestTier.cases(["pro", "laptop"], short: ["laptop"]) {
                change { inputs.posture = posture }
                for (label, intent) in zip(Self.labels, intents) {
                    let button = try self.button(root)
                    change { _ = button.accessibilityActivate() }
                    let choice = try XCTUnwrap(self.element(label, in: root), "\(posture) \(label)")
                    change { _ = choice.accessibilityActivate() }
                    XCTAssertEqual(inputs.intents, [intent], "\(posture) \(label)")
                    XCTAssertEqual(self.offered(root), [], "\(posture) \(label)")
                    inputs.intents = []
                }
            }
        }
    }

    /// The card can still be tapped while it fades out, and what it offered still applies then.
    func testAChoiceRunsOnceHoweverQuicklyItIsRepeated() throws {
        try hosting { inputs, root, change in
            for label in ["Next set", "Skip to next exercise"] {
                let button = try self.button(root)
                change { _ = button.accessibilityActivate() }
                let choice = try XCTUnwrap(self.element(label, in: root))
                inputs.intents = []; inputs.cues = 0
                change { _ = choice.accessibilityActivate(); _ = choice.accessibilityActivate() }
                XCTAssertEqual(inputs.intents.count, 1, label)
                XCTAssertEqual(inputs.cues, 1, "\(label): silent the second time")
            }
            // Nor after a tap elsewhere has closed it.
            let button = try self.button(root)
            change { _ = button.accessibilityActivate() }
            let choice = try XCTUnwrap(self.element("Restart set", in: root))
            inputs.intents = []
            change { _ = button.accessibilityActivate(); _ = choice.accessibilityActivate() }
            XCTAssertEqual(inputs.intents, [])
        }
    }

    /// A finger on a faded button far from the card, as the card starts to grow.
    func testATapElsewhereWhileTheCardGrowsOnlyClosesIt() throws {
        let finger = try FingerTap()
        try hosting { inputs, root, change in
            let window = try XCTUnwrap((root as? UIView)?.window)
            for posture in TestTier.cases(["pro", "closed", "tentLeft"], short: ["tentLeft"]) {
                change { inputs.posture = posture }
                @MainActor func middle(_ label: String) throws -> CGPoint {
                    let frame = try XCTUnwrap(self.element(label, in: root), "\(posture) \(label)").accessibilityFrame
                    return CGPoint(x: frame.midX, y: frame.midY)
                }
                let skip = try middle("Next set and more"), voice = try middle("Coach voice on")
                // The finger reaches that button when nothing is open, so a silent miss cannot pass below.
                try finger.tap(voice, in: window)
                AtRest.wait(for: window)
                XCTAssertEqual(inputs.intents.count, 1, "\(posture): the coach voice button")
                inputs.intents = []

                try finger.tap(skip, in: window)
                try finger.tap(voice, in: window)
                AtRest.wait(for: window)
                XCTAssertEqual(inputs.intents, [], posture)
                XCTAssertEqual(self.offered(root), [], "\(posture): closed")
            }
        }
    }

    /// The buttons' strip stays where the hardware is, so the card does too; only its rows read the other way.
    func testTheCardStaysBesideItsButtonInARightToLeftLanguage() throws {
        for posture in TestTier.cases(["closed", "tentLeft", "tentRight", "flat", "book"], short: ["tentLeft"]) {
            let chrome = try XCTUnwrap(DuoPostureFixtures.named(posture)).chrome
            @MainActor func records(_ direction: LayoutDirection) throws -> [String: DesignAnchorRecord] {
                try SnapshotHost.render(
                    WorkoutCameraFixtures.screen(frameID: "camera-active", chrome: chrome, direction: direction,
                                                 isVoiceOverRunning: { true }, skipCardStartsOpen: true),
                    frameId: "skip-card-direction-\(posture)-\(direction)", dynamicTypeSize: .large, eases: true,
                    chrome: chrome).records
            }
            let usual = try records(.leftToRight), mirrored = try records(.rightToLeft)
            for id in ["camera.skipCard", "camera.skipCard.pointer", "camera.tool.nextSet"] {
                let before = try XCTUnwrap(usual[id], posture).frame, after = try XCTUnwrap(mirrored[id], posture).frame
                XCTAssertEqual(after.midX, before.midX, accuracy: 1, "\(posture) \(id)")
                XCTAssertEqual(after.midY, before.midY, accuracy: 1, "\(posture) \(id)")
            }
            let row = try XCTUnwrap(mirrored["camera.skipCard.nextSet"], posture).frame
            let words = try XCTUnwrap(mirrored["camera.skipCard.nextSet.label"], posture).frame
            XCTAssertGreaterThan(words.midX, row.midX, "\(posture): the words start at the right")
        }
    }

    func testOnlyWhatAppliesIsOffered() throws {
        let cases: [(frameID: String, alone: Bool, offered: [String])] = [
            ("camera-ready", false, ["Skip to next exercise", "Switch exercise"]),
            ("camera-rest-coach-muted", false, ["Next set", "Skip to next exercise", "Switch exercise"]),
            ("camera-active", true, ["Next set", "Restart set"])
        ]
        try hosting(animated: false) { inputs, root, change in
            for item in cases {
                change { inputs.frameID = item.frameID; inputs.alone = item.alone }
                let button = try self.button(root)
                XCTAssertFalse(button.accessibilityTraits.contains(.notEnabled), item.frameID)
                change { _ = button.accessibilityActivate() }
                XCTAssertEqual(self.offered(root), item.offered, item.frameID)
                change { _ = button.accessibilityActivate() }
            }
            // One exercise, no plan, no set: nothing applies, so the button is off.
            change { inputs.frameID = "camera-ready"; inputs.alone = true }
            let button = try self.button(root)
            XCTAssertTrue(button.accessibilityTraits.contains(.notEnabled))
            change { _ = button.accessibilityActivate() }
            XCTAssertEqual(self.offered(root), [])
        }
    }

    func testAnOpenCardFollowsTheSetAndAChoiceThatNoLongerAppliesDoesNotFire() throws {
        try hosting { inputs, root, change in
            let button = try self.button(root)
            change { _ = button.accessibilityActivate() }
            let restart = try XCTUnwrap(self.element("Restart set", in: root))
            let next = try XCTUnwrap(self.element("Next set", in: root))
            change { inputs.frameID = "camera-ready" }
            XCTAssertEqual(self.offered(root), ["Skip to next exercise", "Switch exercise"])
            change { _ = restart.accessibilityActivate(); _ = next.accessibilityActivate() }
            XCTAssertEqual(inputs.intents, [])
            // Nothing left to offer closes it.
            change { inputs.alone = true }
            XCTAssertEqual(self.offered(root), [])
            change { inputs.alone = false }
            XCTAssertEqual(self.offered(root), [], "it does not come back by itself")
        }
    }

    func testACardAFoldAndATurnCloseIt() throws {
        try hosting { inputs, root, change in
            @MainActor func open(_ label: String) throws {
                let button = try self.button(root)
                change { _ = button.accessibilityActivate() }
                XCTAssertEqual(self.offered(root), Self.labels, label)
            }
            try open("card")
            change { inputs.card = true }
            XCTAssertEqual(self.offered(root), [], "a question card")
            change { inputs.card = false }
            try open("too hard")
            change { inputs.tooHard = true }
            XCTAssertEqual(self.offered(root), [], "the Too hard offer")
            change { inputs.tooHard = false }
            for (before, after) in TestTier.cases([("closed", "flat"), ("flat", "book"), ("tentLeft", "tentRight")], short: [("flat", "book")]) {
                change { inputs.posture = before }
                try open(before)
                change { inputs.posture = after }
                XCTAssertEqual(self.offered(root), [], "\(before) to \(after)")
            }
        }
    }

    func testItClosesByItselfAfterSixSeconds() throws {
        XCTAssertEqual(WorkoutCameraScreen.skipCardSeconds, 6)
        try hosting(animated: false) { inputs, root, change in
            change { inputs.cardWait = 1.2 }
            let button = try self.button(root)
            change { _ = button.accessibilityActivate() }
            self.run(0.2)
            XCTAssertEqual(self.offered(root), Self.labels, "still open before the wait is over")
            self.wait(for: "the card to close") { self.offered(root).isEmpty }
            XCTAssertEqual(self.offered(root), [])
            XCTAssertEqual(inputs.intents, [])
        }
    }

    func testItStaysOpenForVoiceOverAndSwitchControl() throws {
        try hosting(animated: false) { inputs, root, change in
            change { inputs.cardWait = 0.4 }
            for voiceOver in [true, false] {
                change { inputs.voiceOver = voiceOver; inputs.switchControl = !voiceOver }
                let button = try self.button(root)
                change { _ = button.accessibilityActivate() }
                self.run(0.5)
                XCTAssertEqual(self.offered(root), Self.labels, voiceOver ? "VoiceOver" : "Switch Control")
                // Turned off with the card still open, it closes by itself again.
                change {
                    inputs.voiceOver = false
                    inputs.switchControl = false
                    NotificationCenter.default.post(name: voiceOver ? UIAccessibility.voiceOverStatusDidChangeNotification
                                                        : UIAccessibility.switchControlStatusDidChangeNotification, object: nil)
                }
                self.wait(for: "the card to close") { self.offered(root).isEmpty }
                XCTAssertEqual(self.offered(root), [], voiceOver ? "VoiceOver off" : "Switch Control off")
                if !self.offered(root).isEmpty { change { _ = button.accessibilityActivate() } }
            }
        }
    }

    /// Flat to book replaces the title that the choices open from.
    func testAFoldClosesTheCameraViewChoices() throws {
        try hosting { inputs, root, change in
            let screen = try XCTUnwrap((root as? UIView)?.window?.rootViewController)
            change { inputs.posture = "flat" }
            let title = try XCTUnwrap(self.element(beginning: "Dumbbell Shoulder Press", in: root))
            change { _ = title.accessibilityActivate() }
            XCTAssertNotNil(screen.presentedViewController, "open")
            change { inputs.posture = "book" }
            self.wait(for: "the menu to close") { screen.presentedViewController == nil }
            XCTAssertNil(screen.presentedViewController, "closed by the fold")
            change { inputs.posture = "flat" }
            self.run(0.3)
            XCTAssertNil(screen.presentedViewController, "and stays closed")
            let again = try XCTUnwrap(self.element(beginning: "Dumbbell Shoulder Press", in: root))
            change { _ = again.accessibilityActivate() }
            XCTAssertNotNil(screen.presentedViewController, "and the title opens them again")
        }
    }

    // MARK: The card as drawn

    private static let choiceNames = ["nextSet", "skipExercise", "changeExercise", "restartSet"]

    private func render(_ posture: String, frameID: String = "camera-active", alone: Bool = false,
                        open: Bool = true, size: DynamicTypeSize = .large,
                        name: String? = nil, imageScale: CGFloat? = nil) throws -> SnapshotResult {
        let chrome = try XCTUnwrap(DuoPostureFixtures.named(posture)).chrome
        // VoiceOver keeps it open, however long the render takes.
        return try SnapshotHost.render(
            WorkoutCameraFixtures.screen(frameID: frameID, chrome: chrome, isVoiceOverRunning: { true }, alone: alone,
                                         skipCardStartsOpen: open),
            frameId: name ?? "skip-card-\(posture)-\(frameID)-\(open)", dynamicTypeSize: size, eases: true,
            chrome: chrome, imageScale: imageScale)
    }

    func testOneCardHoldsEveryRowForOneToFourChoices() throws {
        let cases: [(frameID: String, alone: Bool, rows: [String])] = [
            ("camera-rest-coach-muted", true, ["nextSet"]),
            ("camera-ready", false, ["skipExercise", "changeExercise"]),
            ("camera-rest-coach-muted", false, ["nextSet", "skipExercise", "changeExercise"]),
            ("camera-active", false, Self.choiceNames)
        ]
        for posture in TestTier.cases(["pro", "closed", "tentLeft", "laptop"], short: ["closed"]) {
            for item in cases {
                let records = try render(posture, frameID: item.frameID, alone: item.alone).records
                let label = "\(posture) \(item.rows.count) choices"
                let card = try XCTUnwrap(records["camera.skipCard"], label)
                XCTAssertEqual(card.count, 1, label)
                XCTAssertEqual(Self.choiceNames.filter { records["camera.skipCard.\($0)"] != nil }, item.rows, label)
                let inside = card.frame.insetBy(dx: -0.5, dy: -0.5)
                for row in item.rows {
                    let frame = try XCTUnwrap(records["camera.skipCard.\(row)"], label).frame
                    XCTAssertTrue(inside.contains(frame), "\(label) \(row): \(frame) outside \(card.frame)")
                    XCTAssertGreaterThanOrEqual(frame.height, 43.5, label)
                }
            }
        }
    }

    /// `camera.skipCard` is the card without its pointer, whose tip reaches out from one edge.
    func testThePointerAimsAtTheButtonInEveryWindow() throws {
        let inset = WorkoutSkipCardOutline.pointerInset, length = WorkoutSkipCardOutline.pointerLength
        for fixture in DuoPostureFixtures.tiered() {
            let records = try render(fixture.name).records
            let card = try XCTUnwrap(records["camera.skipCard"], fixture.name).frame
            let button = try XCTUnwrap(records["camera.tool.nextSet"], fixture.name).frame
            let dot = try XCTUnwrap(records["camera.skipCard.pointer"], fixture.name).frame
            let tip = CGPoint(x: dot.midX, y: dot.midY)
            let label = "\(fixture.name): tip \(tip), card \(card), button \(button)"
            if fixture.name == "laptop" {
                // Pause stands over the button, so the card ends short of it: the pointer goes as far right as the
                // corner allows and leans on toward the button.
                XCTAssertEqual(tip.y, card.maxY + length, accuracy: 1, label)
                XCTAssertLessThan(tip.y, button.minY, label)
                XCTAssertEqual(tip.x, card.maxX - inset + length, accuracy: 1, label)
                XCTAssertLessThanOrEqual(tip.x, button.midX, label)
                continue
            }
            let opensLeft = fixture.name != "tentLeft"
            if opensLeft {
                XCTAssertEqual(tip.x, card.maxX + length, accuracy: 1, label)
                XCTAssertLessThan(tip.x, button.minX, label)
            } else {
                XCTAssertEqual(tip.x, card.minX - length, accuracy: 1, label)
                XCTAssertGreaterThan(tip.x, button.maxX, label)
            }
            // Level with the button where it can be: a tent's Pause holds the card higher, and there the pointer's base
            // stops short of the corner and the tip leans. Either way the line from its base through its tip runs
            // through the button's centre.
            let middle = min(max(button.midY, card.minY + inset), card.maxY - inset)
            let edge = opensLeft ? card.maxX : card.minX
            XCTAssertLessThanOrEqual(abs(tip.y - middle), length, label)
            XCTAssertEqual(middle + (tip.y - middle) * abs(button.midX - edge) / length, button.midY, accuracy: 1.5,
                           label)
        }
    }

    /// The pointer stops short of its button, in every window.
    func testThePointerNeverTouchesItsButton() throws {
        for fixture in DuoPostureFixtures.all {
            let records = try render(fixture.name).records
            let button = try XCTUnwrap(records["camera.tool.nextSet"], fixture.name).frame
            let dot = try XCTUnwrap(records["camera.skipCard.pointer"], fixture.name).frame
            let gap = fixture.name == "laptop" ? button.minY - dot.midY
                : fixture.name == "tentLeft" ? dot.midX - button.maxX : button.minX - dot.midX
            XCTAssertGreaterThanOrEqual(gap, WorkoutHUDLayout.dockButtonGap - 1, fixture.name)
        }
    }

    /// A card that had to slide from its button: the pointer follows as far as the corners let it, then leans.
    func testThePointerFollowsTheButtonAndKeepsOffTheCorners() {
        let rect = CGRect(x: 0, y: 0, width: 200, height: 180)
        func tip(_ pointer: Edge, _ x: CGFloat, _ y: CGFloat) -> CGPoint {
            WorkoutSkipCardOutline.pointerCorners(in: rect, pointer: pointer, target: CGPoint(x: x, y: y)).tip
        }
        let low = WorkoutSkipCardOutline.pointerInset, lean = WorkoutSkipCardOutline.pointerLength
        XCTAssertEqual(tip(.trailing, 230, 90), CGPoint(x: 200, y: 90))
        XCTAssertEqual(tip(.leading, -30, 90), CGPoint(x: 0, y: 90))
        // Held off the corner, the tip leans by as much as aims it at the button: 18 across, 40 out, 10 long.
        XCTAssertEqual(tip(.trailing, 230, low - 18), CGPoint(x: 200, y: low - 4.5))
        XCTAssertEqual(tip(.trailing, 230, -60), CGPoint(x: 200, y: low - lean))
        XCTAssertEqual(tip(.leading, -30, 400), CGPoint(x: 0, y: 180 - low + lean))
        XCTAssertEqual(tip(.bottom, 90, 260), CGPoint(x: 90, y: 180))
        XCTAssertEqual(tip(.bottom, 320, 260), CGPoint(x: 200 - low + lean, y: 180))
        // One outline: the tip and the body are both inside it, a corner beside the pointer is not.
        let path = WorkoutSkipCardOutline(pointer: .trailing, target: CGPoint(x: 230, y: 90)).path(in: rect).cgPath
        XCTAssertTrue(path.contains(CGPoint(x: 197, y: 90)))
        XCTAssertTrue(path.contains(CGPoint(x: 100, y: 90)))
        XCTAssertFalse(path.contains(CGPoint(x: 197, y: 40)))
    }

    // MARK: The other buttons

    private static let others = ["camera.close", "camera.speaker", "camera.mic", "camera.tool.exerciseGuide"]

    func testTheOtherButtonsFadeOnlyWhileTheCardIsOpen() throws {
        for posture in TestTier.cases(["pro", "closed", "tentLeft", "laptop"], short: ["closed"]) {
            let closed = try render(posture, open: false, imageScale: 2)
            let open = try render(posture, imageScale: 2)
            for id in Self.others + ["camera.tool.nextSet"] {
                let before = try brightness(closed, at: XCTUnwrap(closed.records[id], posture).frame)
                let after = try brightness(open, at: XCTUnwrap(open.records[id], posture).frame)
                if id == "camera.tool.nextSet" {
                    XCTAssertEqual(after, before, accuracy: 20, "\(posture) \(id) stays full")
                } else {
                    XCTAssertLessThan(after, before * 0.65, "\(posture) \(id): \(before) to \(after)")
                }
            }
        }
    }

    func testVoiceOverCannotReachTheFadedButtons() throws {
        let labels = ["End workout", "Coach voice on", "Listening for voice commands", "Exercise guide"]
        try hosting(animated: false) { inputs, root, change in
            for posture in TestTier.cases(["pro", "closed", "laptop"], short: ["closed"]) {
                change { inputs.posture = posture }
                @MainActor func reachable() -> [String] { labels.filter { self.element($0, in: root) != nil } }
                XCTAssertEqual(reachable(), labels, posture)
                let button = try self.button(root)
                change { _ = button.accessibilityActivate() }
                XCTAssertEqual(reachable(), [], posture)
                XCTAssertNotNil(self.element("Next set and more", in: root), posture)
                change { _ = button.accessibilityActivate() }
                XCTAssertEqual(reachable(), labels, "\(posture) after closing")
            }
        }
    }

    /// The mean brightness of the picture inside `frame`, 0 to 255.
    private func brightness(_ result: SnapshotResult, at frame: CGRect) throws -> Double {
        let scale = result.image.scale
        let area = CGRect(x: frame.minX * scale, y: frame.minY * scale,
                          width: frame.width * scale, height: frame.height * scale).integral
        let crop = try XCTUnwrap(result.image.cgImage?.cropping(to: area))
        var bytes = [UInt8](repeating: 0, count: crop.width * crop.height)
        let context = try XCTUnwrap(CGContext(data: &bytes, width: crop.width, height: crop.height, bitsPerComponent: 8,
                                              bytesPerRow: crop.width, space: CGColorSpaceCreateDeviceGray(),
                                              bitmapInfo: CGImageAlphaInfo.none.rawValue))
        context.draw(crop, in: CGRect(x: 0, y: 0, width: crop.width, height: crop.height))
        return Double(bytes.reduce(0) { $0 + Int($1) }) / Double(max(1, bytes.count))
    }

    private func longestWordWidth(_ row: String, size: DynamicTypeSize) throws -> CGFloat {
        let choice: [String: WorkoutCameraControl] = ["nextSet": .nextSet, "skipExercise": .skipExercise,
                                                      "changeExercise": .changeExercise, "restartSet": .restartSet]
        let title = WorkoutSkipCard.title(try XCTUnwrap(choice[row]))
        let category: UIContentSizeCategory = size.isAccessibilitySize ? .accessibilityExtraExtraExtraLarge : .large
        let points = UIFont.preferredFont(forTextStyle: .headline,
                                          compatibleWith: UITraitCollection(preferredContentSizeCategory: category))
            .pointSize
        let heavy = UIFont.systemFont(ofSize: points, weight: .heavy)
        let font = UIFont(descriptor: try XCTUnwrap(heavy.fontDescriptor.withDesign(.rounded)), size: points)
        return title.components(separatedBy: " ")
            .map { ($0 as NSString).size(withAttributes: [.font: font]).width }.max() ?? 0
    }

    /// The open card in each window at both text sizes, and with two choices. When pictures are asked for, written with
    /// the hardware over it to build/design/duo/.
    func testTheOpenCardIsDrawnInEveryWindowAtBothTextSizes() throws {
        let folder = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("build/design/duo", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        func write(_ name: String, _ posture: String, frameID: String, size: DynamicTypeSize,
                   rows: [String]) throws {
            let result = try render(posture, frameID: frameID, size: size, name: name)
            for row in rows {
                XCTAssertNotNil(result.records["camera.skipCard.\(row)"], "\(name) \(row)")
                // No word breaks: the words are at least as wide as the longest of them.
                let words = try XCTUnwrap(result.records["camera.skipCard.\(row).label"], "\(name) \(row)").frame
                XCTAssertGreaterThanOrEqual(words.width, try longestWordWidth(row, size: size) - 1, "\(name) \(row)")
            }
            guard SnapshotHost.wantsPictures else { return }
            let chrome = try XCTUnwrap(DuoPostureFixtures.named(posture)).chrome
            try DuoHardwareOverlay.compose(result.image, chrome: chrome).pngData()?
                .write(to: folder.appendingPathComponent("\(name).png"), options: .atomic)
        }
        for fixture in DuoPostureFixtures.tiered() {
            // The largest text in the short run: on an SE, the one window where a word would break beside its icon.
            for size in [DynamicTypeSize.large, .accessibility5] where TestTier.isDeep || size == .large
                || fixture.name == "se" {
                try write("skip-card-\(fixture.name)-\(size.isAccessibilitySize ? "ax5" : "large")", fixture.name,
                          frameID: "camera-active", size: size, rows: Self.choiceNames)
            }
        }
        try write("skip-card-pro-two", "pro", frameID: "camera-ready", size: .large,
                  rows: ["skipExercise", "changeExercise"])
    }

    /// The layer that takes the taps outside covers everything but the button.
    func testTheLayerOutsideTheCardLeavesOnlyTheButton() {
        let window = CGRect(x: 0, y: 0, width: 400, height: 800)
        let button = CGRect(x: 340, y: 400, width: 44, height: 44)
        let path = WorkoutSkipCardDismissLayer.Outside(hole: button).path(in: window).cgPath
        XCTAssertFalse(path.contains(CGPoint(x: button.midX, y: button.midY), using: .evenOdd))
        for point in [CGPoint(x: 10, y: 10), CGPoint(x: 340, y: 760), CGPoint(x: 362, y: 360)] {
            XCTAssertTrue(path.contains(point, using: .evenOdd), "\(point)")
        }
    }

    // MARK: Hosting

    private typealias Change = (@MainActor () -> Void) -> Void

    /// One screen in a window, which `change` alters and then lets settle.
    /// - Parameter animated: false where a check reads only what is offered and where, not what moves meanwhile.
    private func hosting(animated: Bool = true, _ body: @MainActor (Inputs, NSObject, Change) throws -> Void) throws {
        let animates = UIView.areAnimationsEnabled
        UIView.setAnimationsEnabled(animated)
        defer { UIView.setAnimationsEnabled(animates) }
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        try withAutomation {
            let inputs = Inputs()
            let window = UIWindow(windowScene: scene)
            window.windowLevel = .alert
            func resize() {
                guard let size = DuoPostureFixtures.named(inputs.posture)?.chrome.size else { return }
                window.frame = CGRect(origin: .zero, size: size)
            }
            resize()
            window.rootViewController = UIHostingController(rootView: Screen(inputs: inputs)
                .transaction { if !animated { $0.disablesAnimations = true } })
            window.makeKeyAndVisible()
            defer { window.isHidden = true }
            AtRest.wait(for: window)
            let root = try XCTUnwrap(window.rootViewController?.view)
            try body(inputs, root) { action in
                action()
                resize()
                AtRest.wait(for: window)
            }
        }
    }

    private func run(_ seconds: Double) {
        RunLoop.main.run(until: Date(timeIntervalSinceNow: seconds))
    }

    private func wait(for what: String, line: UInt = #line, _ condition: () -> Bool) {
        AtRest.until(what, line: line) { _ in
            if condition() { return true }
            run(0.02)
            return false
        }
    }

    private func button(_ root: NSObject) throws -> NSObject {
        try XCTUnwrap(element("Next set and more", in: root))
    }

    /// The card's choices that are up, from the one nearest the button.
    private func offered(_ root: NSObject) -> [String] {
        Self.labels.compactMap { label in element(label, in: root).map { (label, $0.accessibilityFrame.maxY) } }
            .sorted { $0.1 > $1.1 }
            .map(\.0)
    }

    /// Whether touch and hold at the element's middle opens a menu: what the system's own interaction is asked.
    private func offersMenu(at element: NSObject, in window: UIWindow) -> Bool {
        let frame = element.accessibilityFrame
        let middle = CGPoint(x: frame.midX, y: frame.midY)
        func interactions(_ view: UIView) -> [(UIView, UIContextMenuInteraction)] {
            view.interactions.compactMap { $0 as? UIContextMenuInteraction }.map { (view, $0) }
                + view.subviews.flatMap(interactions)
        }
        return interactions(window).contains { view, interaction in
            let location = view.convert(window.convert(middle, from: window.screen.coordinateSpace), from: window)
            guard view.bounds.contains(location) else { return false }
            return interaction.delegate?.contextMenuInteraction(interaction, configurationForMenuAtLocation: location) != nil
        }
    }

    private func element(_ label: String, in root: NSObject) -> NSObject? {
        element(in: root) { $0 == label }
    }

    private func element(beginning label: String, in root: NSObject) -> NSObject? {
        element(in: root) { $0.hasPrefix(label) }
    }

    private func element(in root: NSObject, depth: Int = 0, where matches: (String) -> Bool) -> NSObject? {
        if let label = root.accessibilityLabel, matches(label), root.accessibilityTraits.contains(.button) { return root }
        guard depth < 40 else { return nil }
        let children = (root.accessibilityElements ?? []).compactMap { $0 as? NSObject }
            + ((root as? UIView)?.subviews ?? [])
        for child in children { if let found = element(in: child, depth: depth + 1, where: matches) { return found } }
        return nil
    }

    /// SwiftUI builds its accessibility tree only for an assistive technology or automation, and offers no public way to
    /// turn it on. Skips the test, saying so, where the private calls are gone.
    private func withAutomation(_ body: @MainActor () throws -> Void) throws {
        typealias Get = @convention(c) () -> Int32
        typealias Set = @convention(c) (Int32) -> Void
        guard let library = dlopen("/usr/lib/libAccessibility.dylib", RTLD_LAZY),
              let get = dlsym(library, "_AXSAutomationEnabled"), let set = dlsym(library, "_AXSSetAutomationEnabled")
        else { throw XCTSkip("libAccessibility has no automation switch here, so no element can be read") }
        let setEnabled = unsafeBitCast(set, to: Set.self), before = unsafeBitCast(get, to: Get.self)()
        setEnabled(1)
        defer { setEnabled(before) }
        try body()
    }
}
