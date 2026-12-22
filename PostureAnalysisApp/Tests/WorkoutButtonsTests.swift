import SwiftUI
import XCTest
@testable import PostureAnalysisApp

/// The workout's five buttons: which are drawn, where a dock puts them, and what touch and hold on Next set offers.
@MainActor
final class WorkoutButtonsTests: XCTestCase {
    private let five = ["camera.close", "camera.mic", "camera.speaker", "camera.tool.exerciseGuide",
                        "camera.tool.nextSet"]

    /// Also writes the screen, with the hardware drawn over it, to build/design/duo/.
    private func buttons(_ fixture: PostureFixture) throws -> [String: CGRect] {
        let result = try SnapshotHost.render(
            WorkoutCameraFixtures.screen(frameID: "camera-active", chrome: fixture.chrome),
            frameId: "workout-buttons-\(fixture.name)", chrome: fixture.chrome, imageScale: 2)
        let folder = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("build/design/duo", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try DuoHardwareOverlay.compose(result.image, chrome: fixture.chrome).pngData()?
            .write(to: folder.appendingPathComponent("buttons-\(fixture.name).png"), options: .atomic)
        return result.records
            .filter { $0.key.hasPrefix("camera.tool.") || ["camera.close", "camera.speaker", "camera.mic"].contains($0.key) }
            .mapValues(\.frame)
    }

    func testEveryPostureDrawsTheSameFiveButtons() throws {
        for fixture in DuoPostureFixtures.all {
            XCTAssertEqual(try buttons(fixture).keys.sorted(), five, fixture.name)
        }
    }

    /// The buttons stand in one column in every strip: 44 pt, 10 pt apart, 20 pt or more from the window's edges and
    /// above the bottom safe area, and clear of the clock and the camera. A tent's used to start 2.7 pt from the top.
    func testEveryStripHoldsTheColumnClearOfTheEdges() throws {
        for fixture in DuoPostureFixtures.all {
            guard let strip = fixture.chrome.strip else { continue }
            let chrome = fixture.chrome
            let frames = try buttons(fixture).values.sorted { $0.minY < $1.minY }
            XCTAssertEqual(frames.count, 5, fixture.name)
            let bottom = chrome.size.height - max(20, chrome.safeInsets.bottom)
            for (index, frame) in frames.enumerated() {
                let label = "\(fixture.name) button \(index): \(frame)"
                XCTAssertEqual(frame.width, 44, accuracy: 0.5, label)
                XCTAssertEqual(frame.height, 44, accuracy: 0.5, label)
                XCTAssertEqual(frame.midX, strip.rect.midX, accuracy: 0.5, label)
                XCTAssertGreaterThanOrEqual(frame.minX, 19.5, label)
                XCTAssertLessThanOrEqual(frame.maxX, chrome.size.width - 19.5, label)
                XCTAssertGreaterThanOrEqual(frame.minY, 19.5, label)
                XCTAssertLessThanOrEqual(frame.maxY, bottom + 0.5, label)
                XCTAssertTrue(chrome.clear(frame), label)
                if index > 0 { XCTAssertEqual(frame.minY - frames[index - 1].maxY, 10, accuracy: 0.5, label) }
            }
        }
    }

    // MARK: Next set's menu

    private final class Sent { var intents: [WorkoutIntent] = [] }

    /// Next set is disabled before a set starts, where the menu still offers the other exercises.
    func testTouchAndHoldOnNextSetOffersItsMenuWhenNextSetIsDisabled() throws {
        try assertMenu(frameID: "camera-ready", disabled: true,
                       actions: ["Skip to Next Exercise", "Switch exercise"], intents: [.nextExercise, .changeExercise])
    }

    func testTouchAndHoldOnNextSetAlsoRestartsASetInProgress() throws {
        try assertMenu(frameID: "camera-active", disabled: false,
                       actions: ["Skip to Next Exercise", "Switch exercise", "Restart set"],
                       intents: [.nextExercise, .changeExercise, .restartSet])
    }

    /// An ordinary iPhone's side toolbar, a dock's column and a laptop's row each draw the button.
    private func assertMenu(frameID: String, disabled: Bool, actions: [String], intents: [WorkoutIntent],
                            file: StaticString = #filePath, line: UInt = #line) throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        try withAutomation {
            for posture in ["pro", "closed", "tentLeft", "laptop"] {
                let chrome = try XCTUnwrap(DuoPostureFixtures.named(posture)).chrome
                let sent = Sent()
                let window = UIWindow(windowScene: scene)
                window.frame = CGRect(origin: .zero, size: chrome.size)
                window.windowLevel = .alert
                window.rootViewController = UIHostingController(rootView: WorkoutCameraFixtures.screen(
                    frameID: frameID, chrome: chrome, onIntent: { sent.intents.append($0) })
                    .environment(\.windowChrome, chrome))
                window.makeKeyAndVisible()
                defer { window.isHidden = true }
                RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.6))
                let root = try XCTUnwrap(window.rootViewController?.view)

                let next = try XCTUnwrap(element("Next set", in: root), posture, file: file, line: line)
                XCTAssertEqual(next.accessibilityValue == "Dimmed", disabled, posture, file: file, line: line)
                // A double tap finishes the set, and does nothing where the tap is off.
                _ = next.accessibilityActivate()
                XCTAssertEqual(sent.intents, disabled ? [] : [.nextSet], posture, file: file, line: line)
                sent.intents = []
                XCTAssertTrue(next.accessibilityHint?.contains("Touch and hold") == true,
                              "\(posture): \(next.accessibilityHint ?? "no hint")", file: file, line: line)
                let custom = next.accessibilityCustomActions ?? []
                XCTAssertEqual(custom.map(\.name), actions, posture, file: file, line: line)
                for action in custom {
                    if let handler = action.actionHandler {
                        _ = handler(action)
                    } else {
                        _ = (action.target as? NSObject)?.perform(action.selector, with: action)
                    }
                }
                XCTAssertEqual(sent.intents, intents, posture, file: file, line: line)

                // The probe finds the mic's menu and none on Close, so it tells a menu from none.
                let mic = try XCTUnwrap(element("Listening for voice commands", in: root), posture)
                let close = try XCTUnwrap(element("End workout", in: root), posture)
                XCTAssertTrue(offersMenu(at: mic, in: window), "\(posture) mic", file: file, line: line)
                XCTAssertFalse(offersMenu(at: close, in: window), "\(posture) close", file: file, line: line)
                XCTAssertTrue(offersMenu(at: next, in: window), "\(posture) Next set", file: file, line: line)
            }
        }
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

    private func element(_ label: String, in root: NSObject, depth: Int = 0) -> NSObject? {
        if root.accessibilityLabel == label, root.accessibilityTraits.contains(.button) { return root }
        guard depth < 40 else { return nil }
        let children = (root.accessibilityElements ?? []).compactMap { $0 as? NSObject }
            + ((root as? UIView)?.subviews ?? [])
        for child in children { if let found = element(label, in: child, depth: depth + 1) { return found } }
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
