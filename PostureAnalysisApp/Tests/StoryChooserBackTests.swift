import SwiftUI
import XCTest
@testable import PostureAnalysisApp

/// The chooser beside her, as tall as its content, and its two Backs: beside the title, and in the dock strip.
@MainActor
final class StoryChooserBackTests: XCTestCase {
    private let wide = ["flat", "book"]
    private let pages: [(page: StoryWorkoutChooser.Page, count: Int, name: String)] = [
        (.root, 3, "root"), (.routines, 3, "routines"), (.quickStart, 3, "quickStart"), (.quickStart, 24, "quickStartLong")]

    private func render(_ posture: String, _ page: StoryWorkoutChooser.Page, count: Int = 3, type: DynamicTypeSize = .large,
                        state: String = "chooserRoot", name: String? = nil) throws -> SnapshotResult {
        let model = try DuoAuditManifest.storyModel(state: state, long: false)
        let chrome = try XCTUnwrap(DuoPostureFixtures.named(posture)).chrome
        let result = try SnapshotHost.render(
            DuoAuditManifest.storyScreen(model, page: page, count: count), frameId: "chooser-\(posture)",
            dynamicTypeSize: type, settleSeconds: type.isAccessibilitySize ? 0.4 : 0, colorScheme: .light, chrome: chrome)
        if let name { StorySnapshotOutput.write(result.drawn, name: "chooser-\(posture)-\(name)-\(type)") }
        return result
    }

    // MARK: Height

    /// Flat and half open like a book she stands beside the chooser, so it is as tall as its content, up to 8 pt under
    /// the camera, and only a page longer than that scrolls. She stays exactly as while reading.
    func testBesideHerTheChooserIsAsTallAsItsContent() throws {
        for posture in TestTier.cases(wide, short: Array(wide.prefix(1))) {
            let chrome = try XCTUnwrap(DuoPostureFixtures.named(posture)).chrome
            let fold = try XCTUnwrap(chrome.divisions.first).frame, clock = try XCTUnwrap(chrome.clock)
            let strip = try XCTUnwrap(chrome.strip).rect, cutout = try XCTUnwrap(chrome.cutout)
            let her = try XCTUnwrap(render(posture, .root, state: "line").records["story.sprite"]).frame
            for type in [DynamicTypeSize.large, .accessibility5] {
                var heights: [String: CGFloat] = [:]
                for (page, count, name) in pages {
                    let label = "\(posture) \(name) \(type)"
                    let result = try render(posture, page, count: count, type: type, name: name)
                    let sheet = try XCTUnwrap(result.records["story.panel"], label).frame
                    let box = try XCTUnwrap(result.records["story.choices"], label).frame
                    let list = try XCTUnwrap(result.scrolls["story.choices"], label)
                    heights[name] = box.height
                    XCTAssertGreaterThanOrEqual(sheet.minY, cutout.maxY + 8 - 0.5, "\(label): under the camera")
                    XCTAssertGreaterThanOrEqual(sheet.minX, fold.maxX + StoryLayout.margin - 0.5, "\(label): off the fold")
                    XCTAssertLessThanOrEqual(sheet.maxX, strip.minX + 0.5, "\(label): out of the strip")
                    XCTAssertFalse(sheet.insetBy(dx: 0.5, dy: 0.5).intersects(clock), "\(label): off the clock")
                    XCTAssertEqual(sheet.maxY, chrome.size.height, accuracy: 0.5, "\(label): docked")
                    XCTAssertEqual(box.minY, sheet.minY + 12, accuracy: 0.5, label)
                    if list.content.height > list.viewport.height + 1 {
                        // It may stop a little early, so that it is cut part way through a row.
                        let row = type == .large ? StoryWorkoutChooser.choiceHeight : 100
                        XCTAssertLessThan(sheet.minY, cutout.maxY + 8 + row, "\(label): it only scrolls at its tallest")
                    }
                    XCTAssertEqual(try XCTUnwrap(result.records["story.sprite"], label).frame, her, "\(label): she stays")
                    for (id, record) in result.records
                    where id.hasPrefix("story.workout.entry") && !id.hasSuffix(".label") {
                        XCTAssertGreaterThanOrEqual(record.frame.height, StoryWorkoutChooser.choiceHeight - 0.5, "\(label) \(id)")
                    }
                }
                if type == .large {
                    XCTAssertGreaterThan(try XCTUnwrap(heights["quickStartLong"]), 490, "\(posture): up to the camera")
                    XCTAssertLessThan(try XCTUnwrap(heights["quickStart"]), 310, "\(posture): a short page stays short")
                }
            }
            // The failed scene's box is the chooser's.
            let failed = try render(posture, .root, type: .accessibility5, state: "failed", name: "failed")
            let message = try XCTUnwrap(failed.scrolls["story.problem"])
            XCTAssertLessThanOrEqual(message.content.height, message.viewport.height + 1, "\(posture): it fits whole")
        }
    }

    // MARK: The Back in the strip

    /// Right under Close in every posture with a strip, on the list pages only, at one place whatever the page's height;
    /// nothing new without a strip.
    func testTheStripHasABackOnTheListPages() throws {
        var strips = 0
        for fixture in DuoPostureFixtures.tiered() {
            XCTAssertNil(try render(fixture.name, .root).records["story.back"], "\(fixture.name): not on the first page")
            guard fixture.chrome.strip != nil else {
                XCTAssertNil(try render(fixture.name, .routines).records["story.back"], "\(fixture.name): no strip")
                continue
            }
            strips += 1
            let isPictured = ["closed", "tentRight", "tentLeft"].contains(fixture.name)
            let reading = try render(fixture.name, .root, state: "line")
            let auto = try XCTUnwrap(reading.records["story.auto"], fixture.name).frame
            let history = try XCTUnwrap(reading.records["story.history"], fixture.name).frame
            XCTAssertTrue(fixture.chrome.clear(auto), "\(fixture.name): off the clock and the lens")
            for type in TestTier.cases([DynamicTypeSize.large, .accessibility5], short: [.large]) {
                for (page, count, name) in [(StoryWorkoutChooser.Page.routines, 3, "routines"), (.quickStart, 24, "quickStartLong")] {
                    let label = "\(fixture.name) \(type) \(name)"
                    let result = try render(fixture.name, page, count: count, type: type, name: isPictured ? name : nil)
                    XCTAssertEqual(try XCTUnwrap(result.records["story.back"], label).frame, auto, "\(label): where Auto was")
                    XCTAssertEqual(try XCTUnwrap(result.records["story.history"], label).frame, history, "\(label): History stays")
                    XCTAssertNotNil(result.records["story.workout.back"], "\(label): the one beside the title")
                }
            }
        }
        XCTAssertEqual(strips, TestTier.isDeep ? 7 : 3, "closed, both tents, flat, book and both right splits")
    }

    // MARK: Pressing them

    private struct Host: View {
        let box: ChromeBox
        let model: StoryPlayerModel
        let onLaunch: () -> Void
        let onCue: (SynthCue) -> Void
        let defaults: UserDefaults

        var body: some View {
            StoryPlayerView(model: model, safeInsets: box.chrome.safeInsets, onClose: {}) {
                StoryWorkoutChooser(
                    today: StoryWorkoutEntry(title: "Today's Session", option: .todaySession),
                    exercises: (1...24).map { StoryWorkoutEntry(title: "Exercise \($0)", option: .routine(UUID())) },
                    onLaunch: { _ in onLaunch() }, onNotToday: onLaunch, onNeverMind: onLaunch)
            }
            .frame(width: box.chrome.size.width, height: box.chrome.size.height)
            .windowChrome(box.chrome)
            .environment(\.playCue, PlayCueAction(play: onCue))
            .environment(\.reduceMotionRequest, false)
            .environment(\.designAuditEnabled, true)
            .environment(\.designAnchorScope, DesignAnchorRegistry.shared.activeScope)
            .defaultAppStorage(defaults)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .ignoresSafeArea()
        }
    }

    private final class Running {
        var launches = 0
        var cues: [SynthCue] = []
    }

    private func run(_ seconds: Double) { RunLoop.main.run(until: Date(timeIntervalSinceNow: seconds)) }

    /// A chooser on its first page, running with animations unless a check reads only what is there.
    private func open(_ posture: String, animated: Bool = true, _ body: (UIWindow, ChromeBox, Running) throws -> Void) throws {
        let registry = DesignAnchorRegistry.shared
        registry.reset()
        registry.activeScope = 72_000
        let animates = UIView.areAnimationsEnabled
        UIView.setAnimationsEnabled(animated)
        let suite = "story.chooserBack.tests"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer {
            UIView.setAnimationsEnabled(animates)
            registry.activeScope = 0
            registry.reset()
            defaults.removePersistentDomain(forName: suite)
        }
        let running = Running(), box = ChromeBox(chrome: try XCTUnwrap(DuoPostureFixtures.named(posture)).chrome)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 951, height: 951)
        window.windowLevel = .alert
        window.rootViewController = UIHostingController(rootView: Host(
            box: box, model: try DuoAuditManifest.storyModel(state: "chooserRoot", long: false),
            onLaunch: { running.launches += 1 }, onCue: { running.cues.append($0) }, defaults: defaults)
            .transaction { if !animated { $0.disablesAnimations = true } })
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        AtRest.wait(for: window)
        try body(window, box, running)
    }

    private func centre(_ id: String) throws -> CGPoint {
        let frame = try XCTUnwrap(DesignAnchorRegistry.shared.records[id], "\(id) is not there").frame
        return CGPoint(x: frame.midX, y: frame.midY)
    }

    private var isOnTheList: Bool { DesignAnchorRegistry.shared.records["story.workout.entry1"] != nil }
    private var isOnTheFirstPage: Bool { DesignAnchorRegistry.shared.records["story.workout.today"] != nil }

    /// Either Back goes back once. A second quick tap, a tap while the list still opens, and a tap on the picture beside
    /// the tall chooser start nothing else.
    func testEitherBackGoesBackOnce() throws {
        let finger = try FingerTap()
        for posture in TestTier.cases(["flat", "closed", "tentLeft"], short: ["tentLeft"]) {
            for id in ["story.back", "story.workout.back"] {
                try open(posture) { window, _, running in
                    let label = "\(posture) \(id)"
                    try finger.tap(centre("story.workout.quickStart"), in: window)
                    AtRest.wait(for: window)
                    XCTAssertTrue(isOnTheList, "\(label): the list")
                    if posture == "flat" {
                        try finger.tap(CGPoint(x: 230, y: 300), in: window)
                        AtRest.wait(for: window)
                        XCTAssertTrue(isOnTheList, "\(label): a tap on the picture does nothing")
                        XCTAssertEqual(running.cues, [.menuSelect], label)
                    }
                    let back = try centre(id)
                    try finger.tap(back, in: window)
                    try finger.tap(back, in: window)
                    AtRest.wait(for: window)
                    XCTAssertTrue(isOnTheFirstPage && !isOnTheList, "\(label): back, once")
                    XCTAssertEqual(running.launches, 0, "\(label): the second tap starts nothing")
                    XCTAssertEqual(running.cues, [.menuSelect, .menuBack], "\(label): one sound")
                    // While the list is still opening. The one beside the title is still on its way to its place then.
                    guard id == "story.back" else { return }
                    try finger.tap(centre("story.workout.quickStart"), in: window)
                    run(0.08)
                    XCTAssertNotNil(DesignAnchorRegistry.shared.records[id], "\(label): there as the page opens")
                    try finger.tap(centre(id), in: window)
                    AtRest.wait(for: window)
                    XCTAssertTrue(isOnTheFirstPage && !isOnTheList, "\(label): back from a page on its way")
                    XCTAssertEqual(running.launches, 0, label)
                }
            }
        }
    }

    /// VoiceOver finds one Back, right before the page's name, and still Close and History.
    func testVoiceOverFindsOneBack() throws {
        try DuoAuditTests.withAutomation {
            for posture in TestTier.cases(["flat", "closed", "laptop"], short: ["closed"]) {
                try open(posture, animated: false) { window, _, _ in
                    let root = try XCTUnwrap(window.rootViewController?.view)
                    let quickStart = try XCTUnwrap(elements(in: root).first { $0.accessibilityLabel == "Quick Start" })
                    XCTAssertTrue(quickStart.accessibilityActivate())
                    AtRest.wait(for: window)
                    let read = elements(in: root).compactMap(\.accessibilityLabel)
                    XCTAssertEqual(read.filter { $0 == "Back" }.count, 1, "\(posture): \(read)")
                    let back = try XCTUnwrap(read.firstIndex(of: "Back"))
                    XCTAssertEqual(read[back + 1], "Quick Start", "\(posture): \(read)")
                    XCTAssertTrue(read.contains(StoryAccessibility.close) && read.contains(StoryAccessibility.history), posture)
                }
            }
        }
    }

    private func elements(in root: NSObject, depth: Int = 0) -> [NSObject] {
        guard depth < 40 else { return [] }
        if root.isAccessibilityElement { return [root] }
        let children = root.accessibilityElements?.compactMap { $0 as? NSObject } ?? (root as? UIView)?.subviews ?? []
        return children.flatMap { elements(in: $0, depth: depth + 1) }
    }

    /// Folding with a list open keeps the page; the Back in the strip comes and goes with the strip.
    func testTheStripsBackFollowsTheStripThroughAFold() throws {
        let finger = try FingerTap()
        try open("closed", animated: false) { window, box, _ in
            try finger.tap(centre("story.workout.quickStart"), in: window)
            AtRest.wait(for: window)
            for name in ["flat", "laptop", "book", "tall", "tentRight", "splitLeft", "splitBook", "closed"] {
                let chrome = try XCTUnwrap(DuoPostureFixtures.named(name)).chrome
                box.chrome = chrome
                AtRest.wait(for: window)
                XCTAssertTrue(isOnTheList && !isOnTheFirstPage, "\(name): the page is kept")
                XCTAssertEqual(DesignAnchorRegistry.shared.records["story.back"] != nil, chrome.strip != nil, name)
            }
            try finger.tap(centre("story.back"), in: window)
            AtRest.wait(for: window)
            XCTAssertTrue(isOnTheFirstPage, "it still works after the folds")
        }
    }
}
