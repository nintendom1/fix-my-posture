import SwiftUI
import XCTest
@testable import PostureAnalysisApp

@MainActor
final class TabMotionTests: XCTestCase {
    func testTheMotionStartsHiddenIsPastHalfWayHalfWayAndEndsAtRest() {
        let start = ShellMotion.values(at: 0, offset: 12, blur: 12)
        XCTAssertEqual(start, TabMotionValues(opacity: ShellMotion.waitingOpacity, blur: 12, xOffset: 12))

        let middle = ShellMotion.values(at: 0.5, offset: 12, blur: 12)
        XCTAssertLessThan(middle.xOffset, 5, "A straight line would still be 6 pt away")
        XCTAssertLessThan(middle.blur, 5)
        XCTAssertGreaterThan(middle.opacity, 0.8, "The fade ends early, so it is nearly done half way")
        XCTAssertGreaterThan(middle.xOffset, 0, "Still moving")

        XCTAssertEqual(ShellMotion.values(at: 0.75, offset: 12, blur: 12).opacity, 1, accuracy: 0.001)
        XCTAssertEqual(ShellMotion.values(at: 1, offset: 12, blur: 12), .rest)
        XCTAssertEqual(ShellMotion.values(at: 1, offset: -12, blur: 12), .rest)
    }

    func testReduceMotionOnlyFades() {
        for progress in [0, 0.25, 0.5] {
            let values = ShellMotion.values(
                at: progress,
                offset: ShellMotion.incomingOffset(from: 0, to: 4, reduced: true),
                blur: ShellMotion.incomingBlur(reduced: true)
            )
            XCTAssertEqual(values.xOffset, 0)
            XCTAssertEqual(values.blur, 0)
            XCTAssertLessThan(values.opacity, 1)
        }
    }

    func testReduceMotionTurnedOnWhileATabWaitsStopsItsSlideAndBlur() {
        var arrival = TabArrival()
        arrival.arrive(offset: 12, blur: 12)
        XCTAssertEqual(arrival.following(.full), arrival)
        let reduced = arrival.following(.reduced)
        XCTAssertEqual(reduced.offset, 0)
        XCTAssertEqual(reduced.blur, 0)
        XCTAssertFalse(reduced.isShown, "It still waits, then fades")
        XCTAssertGreaterThanOrEqual(ShellMotion.waitingOpacity, 0.02, "UIKit ignores touches under 0.01")
    }

    func testANewSelectionMidWayStartsAgainAndTheOldWaitStartsNothing() {
        var arrival = TabArrival()
        arrival.arrive(offset: 12, blur: 12)
        let first = arrival.generation
        arrival.screenWasDrawn(first)
        XCTAssertTrue(arrival.isShown)

        arrival.arrive(offset: -12, blur: 12)
        XCTAssertFalse(arrival.isShown)
        XCTAssertEqual(arrival.offset, -12)
        arrival.screenWasDrawn(first)
        XCTAssertFalse(arrival.isShown, "The earlier selection's drawing must not start this one")
        arrival.screenWasDrawn(arrival.generation)
        XCTAssertTrue(arrival.isShown)
    }

    func testTheClockStartsAfterTheFirstDrawingWhenTheFirstLayoutIsSlow() async throws {
        let frames = FrameCounter()
        let model = SelectionModel()
        var framesBeforeStart: Int?
        let window = try show(SlowHarness(model: model, onSlowLayout: { frames.start() }, onStart: {
            framesBeforeStart = framesBeforeStart ?? frames.count
        }))
        defer { window.isHidden = true; frames.stop() }
        try await Task.sleep(for: .milliseconds(200))

        model.selected = .routines
        try await Task.sleep(for: .milliseconds(800))

        XCTAssertGreaterThanOrEqual(try XCTUnwrap(framesBeforeStart, "The motion never started"), 1,
                                    "No frame was drawn between the slow layout and the start")
    }

    /// The Duo's strip is a side safe area. In either direction a moving page must reach under it from its first frame,
    /// and must not be laid out again on the way.
    func testAMovingPageReachesUnderTheSideStripAndKeepsItsLayout() async throws {
        let windows: [(String, WindowChrome.Strip.Side?, UIEdgeInsets)] = [
            ("strip right", .trailing, UIEdgeInsets(top: 0, left: 0, bottom: 34, right: 84)),
            ("strip left", .leading, UIEdgeInsets(top: 0, left: 84, bottom: 34, right: 0)),
            ("no strip", nil, UIEdgeInsets(top: 59, left: 0, bottom: 34, right: 0))
        ]
        for (name, strip, insets) in windows {
            for (from, to) in [(0, 4), (4, 0)] {
                let window = DesignWindow(size: CGSize(width: 466, height: 669), safeArea: insets)
                window.backgroundColor = .white
                var measured = EdgeInsets()
                let offset = ShellMotion.incomingOffset(from: from, to: to, strip: strip, reduced: false)
                window.rootViewController = UIHostingController(rootView: StripPage { measured = $0 }
                    .modifier(TabMotionEffect(progress: 0, offset: offset, blur: 0, waitingOpacity: 1)))
                window.makeKeyAndVisible()
                defer { window.isHidden = true }
                try await Task.sleep(for: .milliseconds(300))
                let what = "\(name), tab \(from) to \(to)"
                XCTAssertEqual(abs(offset), 12, what)
                // The middle of a strip on either side, which no 12 pt slide uncovers.
                for x in [42, 466 - 42] {
                    let pixel = try pixel(of: window, x: x)
                    XCTAssertGreaterThan(pixel[0], 250, what)
                    XCTAssertLessThan(pixel[1], 5, "\(what): the page ends before the strip, \(pixel)")
                }
                XCTAssertEqual(measured.leading, insets.left, accuracy: 0.5, "\(what): laid out again")
                XCTAssertEqual(measured.trailing, insets.right, accuracy: 0.5, "\(what): laid out again")
            }
        }
    }

    func testFiveQuickChangesLeaveEveryTabAtRest() async throws {
        let model = SelectionModel()
        let window = try show(ColorTabs(model: model).environment(\.motionPolicy, .full))
        defer { window.isHidden = true }
        try await Task.sleep(for: .milliseconds(300))

        for tab in [AppTab.routines, .progress, .posture, .settings, .train, .posture] {
            model.selected = tab
            try await Task.sleep(for: .milliseconds(60))
        }
        try await assertAtRest(window, "after the burst")

        for tab in AppTab.allCases {
            model.selected = tab
            try await assertAtRest(window, "\(tab.rawValue) afterwards")
        }
    }

    /// Red to the very edge: a dimmed tab is paler, and an offset or blurred one shows the white behind it at an edge.
    private func assertAtRest(_ window: UIWindow, _ what: String, line: UInt = #line) async throws {
        try await Task.sleep(for: .milliseconds(600))
        for x in [1, Int(window.bounds.midX), Int(window.bounds.maxX) - 2] {
            let pixel = try pixel(of: window, x: x)
            XCTAssertGreaterThan(pixel[0], 250, "\(what) x \(x)", line: line)
            XCTAssertLessThan(pixel[1], 5, "\(what) x \(x): \(pixel)", line: line)
        }
    }

    /// The colour drawn 200 pt from the top.
    private func pixel(of window: UIWindow, x: Int) throws -> [UInt8] {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.preferredRange = .standard
        let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let cgImage = try XCTUnwrap(image.cgImage)
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = try XCTUnwrap(CGContext(
            data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(cgImage, in: CGRect(x: -x, y: -(cgImage.height - 200), width: cgImage.width,
                                         height: cgImage.height))
        return pixel
    }

    private func show(_ view: some View) throws -> UIWindow {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.backgroundColor = .white
        window.rootViewController = UIHostingController(rootView: view)
        window.makeKeyAndVisible()
        return window
    }
}

@MainActor
@Observable
private final class SelectionModel {
    var selected = AppTab.train
}

@MainActor
private final class FrameCounter: NSObject {
    private(set) var count = 0
    private var link: CADisplayLink?

    func start() {
        guard link == nil else { return }
        link = CADisplayLink(target: self, selector: #selector(tick))
        link?.add(to: .main, forMode: .common)
    }

    func stop() { link?.invalidate() }

    @objc private func tick() { count += 1 }
}

/// A tab whose screen takes 200 ms to lay out the first time it is chosen.
private struct SlowHarness: View {
    let model: SelectionModel
    let onSlowLayout: () -> Void
    let onStart: () -> Void

    var body: some View {
        ZStack {
            if model.selected == .routines { SlowScreen(done: onSlowLayout) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .modifier(TabChangeModifier(tab: .routines, selected: model.selected, onStart: onStart))
    }

    private struct SlowScreen: View {
        let done: () -> Void

        var body: some View {
            Thread.sleep(forTimeInterval: 0.2)
            done()
            return Color(.sRGB, red: 1, green: 0, blue: 0)
        }
    }
}

/// A page as the tabs show one: a navigation stack whose background reaches the screen's edges.
private struct StripPage: View {
    let onMeasure: (EdgeInsets) -> Void

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                Color.clear.onChange(of: proxy.safeAreaInsets, initial: true) { _, insets in onMeasure(insets) }
            }
            .background { Color(.sRGB, red: 1, green: 0, blue: 0).ignoresSafeArea() }
            .toolbar(.hidden, for: .navigationBar)
        }
    }
}

private struct ColorTabs: View {
    @Bindable var model: SelectionModel

    var body: some View {
        TabView(selection: $model.selected) {
            ForEach(AppTab.allCases) { tab in
                Color(.sRGB, red: 1, green: 0, blue: 0).ignoresSafeArea()
                    .modifier(TabChangeModifier(tab: tab, selected: model.selected))
                    .tabItem { Text(tab.title) }
                    .tag(tab)
            }
        }
    }
}
