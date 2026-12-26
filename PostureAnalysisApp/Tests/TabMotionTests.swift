import SwiftUI
import XCTest
@testable import PostureAnalysisApp

@MainActor
final class TabMotionTests: XCTestCase {
    func testTheMotionStartsHiddenIsPastHalfWayHalfWayAndEndsAtRest() {
        let start = ShellMotion.values(at: 0, blur: 12)
        XCTAssertEqual(start, TabMotionValues(opacity: ShellMotion.waitingOpacity, blur: 12))
        XCTAssertEqual(ShellMotion.slide(at: 0, offset: -12), -12)

        let middle = ShellMotion.values(at: 0.5, blur: 12), slide = ShellMotion.slide(at: 0.5, offset: 12)
        XCTAssertLessThan(slide, 5, "A straight line would still be 6 pt away")
        XCTAssertGreaterThan(slide, 0, "Still moving")
        XCTAssertLessThan(middle.blur, 5)
        XCTAssertGreaterThan(middle.opacity, 0.8, "The fade ends early, so it is nearly done half way")

        XCTAssertEqual(ShellMotion.values(at: 0.75, blur: 12).opacity, 1, accuracy: 0.001)
        XCTAssertEqual(ShellMotion.values(at: 1, blur: 12), .rest)
        XCTAssertEqual(ShellMotion.slide(at: 1, offset: 12), 0)
    }

    func testReduceMotionOnlyFades() {
        for progress in [0, 0.25, 0.5] {
            let values = ShellMotion.values(at: progress, blur: ShellMotion.incomingBlur(reduced: true))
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
        // Waits for the motion, not for a fixed time: a busy Mac took longer than 800 ms to start it.
        for _ in 0..<200 where framesBeforeStart == nil { try await Task.sleep(for: .milliseconds(50)) }

        XCTAssertGreaterThanOrEqual(try XCTUnwrap(framesBeforeStart, "The motion never started"), 1,
                                    "No frame was drawn between the slow layout and the start")
    }

    /// Beside the Duo's strip a page that really moves is fitted to the strip again in every frame, and looks squeezed.
    /// The insets are the controller's own, so the system works them out as on a phone.
    func testOnlyThePictureSlidesAndThePageIsNeverLaidOutAgain() async throws {
        for (left, right) in TestTier.cases([(0.0, 84.0), (84, 0), (0, 0)], short: [(0.0, 84.0)]) {
            let model = SelectionModel(), record = PageRecord()
            let window = try show(PageTabs(model: model, record: record))
            window.rootViewController?.additionalSafeAreaInsets = UIEdgeInsets(top: 0, left: left, bottom: 0, right: right)
            defer { window.isHidden = true }
            for tab in AppTab.allCases + [.train] {
                model.selected = tab
                try await Task.sleep(for: .milliseconds(400))
            }

            for (tab, start) in [(AppTab.settings, 12.0), (.progress, -12), (.posture, 12), (.train, -12)] {
                record.places = []
                record.started = false
                model.selected = tab
                for _ in 0..<2000 where !record.started { try await Task.sleep(for: .milliseconds(5)) }
                let sliding = views(in: window) { $0.layer.animation(forKey: PageSlide.key) != nil }
                XCTAssertEqual(sliding.count, 1, "\(tab.rawValue)")
                let slide = try XCTUnwrap(sliding.first?.layer.animation(forKey: PageSlide.key) as? CAKeyframeAnimation)
                XCTAssertEqual(slide.values?.first as? Double, start, "\(tab.rawValue) comes from the chosen tab's side")
                XCTAssertEqual(slide.values?.last as? Double, 0)
                XCTAssertTrue(views(in: try XCTUnwrap(sliding.first)) { $0 is UITabBar }.isEmpty, "The bar must stay put")

                try await Task.sleep(for: .seconds(ShellMotion.tabChangeDuration + 0.1))
                XCTAssertEqual(record.places, [], "\(tab.rawValue) was laid out again, insets \(left), \(right)")
                XCTAssertNil(sliding.first?.layer.animation(forKey: PageSlide.key))
            }
        }
    }

    /// The slide is stopped in time as it starts, so only the change of the setting can take it away.
    func testReduceMotionTurnedOnDuringASlideStopsIt() async throws {
        let model = SelectionModel(), record = PageRecord()
        let window = try show(PageTabs(model: model, record: record))
        defer { window.isHidden = true }
        try await Task.sleep(for: .milliseconds(300))
        var page: UIView?
        record.onStart = { [self] in
            page = views(in: window) { $0.layer.animation(forKey: PageSlide.key) != nil }.first
            page?.layer.speed = 0
        }
        model.selected = .routines
        for _ in 0..<2000 where page == nil { try await Task.sleep(for: .milliseconds(5)) }
        let sliding = try XCTUnwrap(page)
        try await Task.sleep(for: .seconds(ShellMotion.tabChangeDuration + 0.1))
        XCTAssertNotNil(sliding.layer.animation(forKey: PageSlide.key), "The slide ended by itself")

        model.policy = .reduced
        for _ in 0..<200 where sliding.layer.animation(forKey: PageSlide.key) != nil {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertNil(sliding.layer.animation(forKey: PageSlide.key))
    }

    /// A tab view gives every tab an opaque white page, so a ground behind the tab view is never seen.
    func testATabArrivesOnThePagesGroundNotOnWhite() async throws {
        let plain = try show(HomeBackground())
        let ground = try pixel(of: plain, x: 1)
        plain.isHidden = true
        XCTAssertLessThan(ground[1], 245, "The ground is too pale to tell from white here")

        let model = SelectionModel()
        let window = try show(ColorTabs(model: model).environment(\.motionPolicy, .full))
        defer { window.isHidden = true }
        try await Task.sleep(for: .milliseconds(300))
        var greens: [UInt8] = []
        model.selected = .routines
        for _ in 0..<12 {
            greens.append(try pixel(of: window, x: 1)[1])
            try await Task.sleep(for: .milliseconds(5))
        }
        XCTAssertGreaterThan(greens.max() ?? 0, 150, "Never seen while the red page was still faint: \(greens)")
        XCTAssertLessThanOrEqual(Int(greens.max() ?? 255), Int(ground[1]) + 3, "White shows through: \(greens)")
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

    /// Red to the very edge: a dimmed tab is paler, and a blurred one shows the ground behind it at an edge. Waits for
    /// frames, so a busy Mac gets longer, and draws the window only once: drawing it again and again holds up the motion.
    private func assertAtRest(_ window: UIWindow, _ what: String, line: UInt = #line) async throws {
        let frames = FrameCounter()
        frames.start()
        defer { frames.stop() }
        try await Task.sleep(for: .milliseconds(600))
        for _ in 0..<200 where frames.count < 36 { try await Task.sleep(for: .milliseconds(50)) }
        for x in [1, Int(window.bounds.midX), Int(window.bounds.maxX) - 2] {
            let pixel = try pixel(of: window, x: x)
            XCTAssertGreaterThan(pixel[0], 250, "\(what) x \(x)", line: line)
            XCTAssertLessThan(pixel[1], 5, "\(what) x \(x): \(pixel)", line: line)
        }
    }

    private func views(in view: UIView, where matches: (UIView) -> Bool) -> [UIView] {
        (matches(view) ? [view] : []) + view.subviews.flatMap { views(in: $0, where: matches) }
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
    var policy = MotionPolicy.full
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

@MainActor
private final class PageRecord {
    /// Every new place, size or inset of a page's content.
    var places: [String] = []
    var started = false
    var onStart: () -> Void = {}
}

/// The shell's motion on pages as the tabs show them: a navigation stack whose background reaches the screen's edges.
private struct PageTabs: View {
    @Bindable var model: SelectionModel
    let record: PageRecord

    var body: some View {
        TabView(selection: $model.selected) {
            ForEach(AppTab.allCases) { tab in
                NavigationStack {
                    GeometryReader { proxy in
                        Color.clear.onChange(of: "\(proxy.frame(in: .global)) \(proxy.safeAreaInsets)") { _, place in
                            record.places.append(place)
                        }
                    }
                    .background { Color.red.ignoresSafeArea() }
                    .toolbar(.hidden, for: .navigationBar)
                }
                .modifier(TabChangeModifier(tab: tab, selected: model.selected, onStart: {
                    record.started = true
                    record.onStart()
                }))
                .environment(\.motionPolicy, model.policy)
                .tabItem { Text(tab.title) }
                .tag(tab)
            }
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
