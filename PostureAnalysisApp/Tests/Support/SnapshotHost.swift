import SwiftUI
import UIKit
import XCTest
import QuartzCore
@testable import PostureAnalysisApp

struct SnapshotResult {
    /// The picture, only for a render that asked for one.
    let drawn: UIImage?
    let anchors: [String: CGRect]
    let snapshotMeasuredAnchors: [String: CGRect]
    let window: UIWindow
    let hostSafeAreaInsets: UIEdgeInsets
    let hostFrameInWindow: CGRect
    /// Anchors that declared a role, their scroll probes and the layouts views published; only with `chrome`.
    var records: [String: DesignAnchorRecord] = [:]
    var scrolls: [String: DesignScrollProbe] = [:]
    var layouts: [String: Any] = [:]
    /// Where each control can be tapped, anchored or not; only with `chrome`.
    var tapTargets: [CGRect] = []

    /// The picture of a render that asked for one with `imageScale`.
    var image: UIImage {
        guard let drawn else {
            XCTFail("this render drew no picture: give it an imageScale")
            return UIImage()
        }
        return drawn
    }

    var magentaMarkerFrame: CGRect? {
        guard let cgImage = image.cgImage else { return nil }
        let width = cgImage.width
        let height = cgImage.height
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo.byteOrder32Big.union(
            CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
        )
        guard let context = CGContext(
            data: &bytes,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo.rawValue
        ) else { return nil }
        context.interpolationQuality = .none
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        var minX = width
        var minY = height
        var maxX = -1
        var maxY = -1
        // Three million pixels in a debug build: a pointer and plain loops, or this takes a second a picture.
        bytes.withUnsafeBufferPointer { bytes in
            var offset = 0, y = 0
            while y < height {
                var x = 0
                while x < width {
                    if bytes[offset] > 200, bytes[offset + 1] < 60, bytes[offset + 2] > 200, bytes[offset + 3] > 200 {
                        minX = min(minX, x)
                        minY = min(minY, y)
                        maxX = max(maxX, x)
                        maxY = max(maxY, y)
                    }
                    offset += 4
                    x += 1
                }
                y += 1
            }
        }
        guard maxX >= minX, maxY >= minY else { return nil }
        let scale = image.scale
        return CGRect(
            x: CGFloat(minX) / scale,
            y: CGFloat(minY) / scale,
            width: CGFloat(maxX - minX + 1) / scale,
            height: CGFloat(maxY - minY + 1) / scale
        )
    }
}

/// One screen in a window of its own, laid out and settled. Its frames can be read without drawing it; drawing costs
/// more than all the rest, so only a check that looks at pixels asks for it.
@MainActor
final class SnapshotWindow {
    let window: DesignWindow
    /// The frames as the screen settled.
    private(set) var result: SnapshotResult
    private let controller: UIViewController
    private let switches: AuditSwitches
    private let previousKeyWindow: UIWindow?

    fileprivate init(window: DesignWindow, controller: UIViewController, switches: AuditSwitches,
                     previousKeyWindow: UIWindow?, result: SnapshotResult) {
        self.window = window
        self.controller = controller
        self.switches = switches
        self.previousKeyWindow = previousKeyWindow
        self.result = result
    }

    func draw(scale: CGFloat) -> UIImage { SnapshotHost.draw(window, scale: scale) }

    /// The same screen with every picture of her clear from now on, to show what lies behind her.
    func drawWithoutArt(scale: CGFloat) -> UIImage {
        switches.hidesArt = true
        SnapshotHost.pass(window, count: 3)
        return draw(scale: scale)
    }

    /// Nothing is taken out of the window: its screen would lay itself out once more, over what the next one reports.
    func close() {
        // A presented sheet goes with its window.
        controller.presentedViewController?.dismiss(animated: false)
        window.isHidden = true
        previousKeyWindow?.makeKey()
    }
}

@MainActor
enum SnapshotHost {
    private static var lastScope = 0

    /// Pictures for a person to look at: `scripts/orchestrate/pictures.sh`, or a folder in FMP_SNAPSHOT_DIR.
    static var wantsPictures: Bool {
        let environment = ProcessInfo.processInfo.environment
        return (environment["FMP_PICTURES"] ?? environment["TEST_RUNNER_FMP_PICTURES"]) == "1" || snapshotDirectory != nil
    }

    /// Lays the screen out and reads its frames.
    /// - Parameters:
    ///   - testCase: gets the picture as an attachment when pictures are asked for, or when the test fails.
    ///   - condition: for something the screen starts by itself later: waits for that, for up to `patience` seconds, and
    ///     for the layout to settle again.
    ///   - eases: for a screen that eases into place: waits until nothing on it moves.
    ///   - imageScale: draws it too, at this scale. Without it there is no picture.
    static func render<Content: View>(
        _ content: Content,
        frameId: String,
        testCase: XCTestCase? = nil,
        markerAnchor: String? = nil,
        size: CGSize = DesignWindow.fixedSize,
        dynamicTypeSize: DynamicTypeSize = .large,
        motionPolicy: MotionPolicy = .reduced,
        until condition: (() -> Bool)? = nil,
        patience: TimeInterval? = nil,
        eases: Bool = false,
        colorScheme: ColorScheme = .dark,
        pinsSafeArea: Bool = false,
        chrome: WindowChrome? = nil,
        hidesArt: Bool = false,
        imageScale: CGFloat? = nil,
        scrollsToEnd: Bool = false,
        scrollsTo anchor: String? = nil,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws -> SnapshotResult {
        attachFailure()
        // UIKit autoreleases a window, so without a pool every one a test draws stays in memory until that test ends.
        let host = autoreleasepool {
            open(content, markerAnchor: markerAnchor, size: size, dynamicTypeSize: dynamicTypeSize,
                 motionPolicy: motionPolicy, until: condition, patience: patience, eases: eases,
                 colorScheme: colorScheme, pinsSafeArea: pinsSafeArea, chrome: chrome, hidesArt: hidesArt,
                 imageScale: imageScale ?? (wantsPictures ? 3 : nil), scrollsToEnd: scrollsToEnd, scrollsTo: anchor,
                 file: file, line: line)
        }
        autoreleasepool { host.close() }
        if let image = host.result.drawn, wantsPictures {
            if let directory = snapshotDirectory {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                try image.pngData()?.write(to: directory.appendingPathComponent("\(frameId).png"), options: .atomic)
            }
            if let testCase { attach(image, frameId, to: testCase) }
        } else if let testCase {
            watch(testCase, host.window, frameId)
        }
        return host.result
    }

    /// The same, with the window left open. The caller closes it.
    static func open<Content: View>(
        _ content: Content,
        markerAnchor: String? = nil,
        size: CGSize = DesignWindow.fixedSize,
        dynamicTypeSize: DynamicTypeSize = .large,
        motionPolicy: MotionPolicy = .reduced,
        until condition: (() -> Bool)? = nil,
        patience: TimeInterval? = nil,
        eases: Bool = false,
        colorScheme: ColorScheme = .dark,
        pinsSafeArea: Bool = false,
        chrome: WindowChrome? = nil,
        hidesArt: Bool = false,
        imageScale: CGFloat? = nil,
        scrollsToEnd: Bool = false,
        scrollsTo anchor: String? = nil,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> SnapshotWindow {
        // With a chrome the window is that posture's: its size, its safe area, and its hardware in the environment,
        // and the audit's probes run.
        let size = chrome?.size ?? size
        let pinsSafeArea = pinsSafeArea || chrome != nil
        UIView.setAnimationsEnabled(false)
        CATransaction.setDisableActions(true)
        // Frames from the app's own window, or an earlier render, must not land in this one.
        lastScope += 1
        let scope = lastScope
        DesignAnchorRegistry.shared.activeScope = scope
        defer { DesignAnchorRegistry.shared.activeScope = 0 }
        DesignAnchorRegistry.shared.reset()

        let switches = AuditSwitches(hidesArt: hidesArt)
        let hostedContent = content
            .transaction { $0.disablesAnimations = true }
            .environment(\.dynamicTypeSize, dynamicTypeSize)
            .environment(\.motionPolicy, motionPolicy)
            .environment(\.designAnchorMarkerName, markerAnchor)
            .environment(\.designAnchorScope, scope)
            .preferredColorScheme(colorScheme)
            .modifier(AuditChrome(chrome: chrome, switches: switches))
        let controller = UIHostingController(rootView: hostedContent)
        let safeArea = chrome.map {
            UIEdgeInsets(top: $0.safeInsets.top, left: $0.safeInsets.leading, bottom: $0.safeInsets.bottom,
                         right: $0.safeInsets.trailing)
        }
        let window = DesignWindow(size: size, safeArea: safeArea)
        window.overrideUserInterfaceStyle = colorScheme == .dark ? .dark : .light
        // A presented sheet reads its text size from the window's traits, not from the presenter's environment.
        if chrome != nil { window.traitOverrides.preferredContentSizeCategory = UIContentSizeCategory(dynamicTypeSize) }
        let previousKeyWindow = UIApplication.shared.windows.first(where: \.isKeyWindow)
        window.rootViewController = controller
        controller.view.backgroundColor = .clear
        controller.view.frame = window.bounds
        window.makeKeyAndVisible()

        pass(window, count: 2)
        if pinsSafeArea {
            // The simulator's own status bar can push the content below the window's insets. Cancel the difference,
            // so positions don't depend on which simulator runs the test.
            let wanted = window.safeAreaInsets
            let actual = controller.view.safeAreaInsets
            controller.additionalSafeAreaInsets = UIEdgeInsets(
                top: wanted.top - actual.top, left: wanted.left - actual.left,
                bottom: wanted.bottom - actual.bottom, right: wanted.right - actual.right
            )
        }
        settle(window, scrollsToEnd: scrollsToEnd, scrollsTo: anchor, file: file, line: line)
        if let condition {
            AtRest.until("what the screen starts by itself", atMost: patience, file: file, line: line) { _ in
                if condition() { return true }
                window.layoutIfNeeded()
                _ = RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.02))
                return false
            }
            // What it waited for can bring new content, which has not been laid out yet.
            settle(window, scrollsToEnd: scrollsToEnd, scrollsTo: anchor, file: file, line: line)
        }
        if eases { AtRest.wait(for: window, file: file, line: line) { window.layoutIfNeeded() } }
        let anchorsAtCapture = DesignAnchorRegistry.shared.frames
        let recordsAtCapture = DesignAnchorRegistry.shared.records
        let scrollsAtCapture = DesignAnchorRegistry.shared.scrolls
        let layoutsAtCapture = DesignAnchorRegistry.shared.layouts
        let targetsAtCapture = DesignAnchorRegistry.shared.tapTargets
        let tabsAtCapture = chrome == nil ? [] : tabBarButtons(in: window)
        let switchesAtCapture = chrome == nil ? [] : frames(of: UISwitch.self, in: window)
        let hostSafeAreaInsets = controller.view.safeAreaInsets
        let hostFrameInWindow = controller.view.convert(controller.view.bounds, to: window)
        let image = imageScale.map { draw(window, scale: $0) }
        if image != nil { pass(window, count: 2) }
        var result = SnapshotResult(
            drawn: image,
            anchors: anchorsAtCapture,
            snapshotMeasuredAnchors: DesignAnchorRegistry.shared.frames,
            window: window,
            hostSafeAreaInsets: hostSafeAreaInsets,
            hostFrameInWindow: hostFrameInWindow
        )
        if chrome != nil {
            result.records = recordsAtCapture
            for (index, frame) in tabsAtCapture.enumerated() {
                result.records["tabBar.tab\(index)"] = DesignAnchorRecord(frame: frame, role: .control, planned: nil,
                                                                        count: 1, text: nil, scroll: nil)
            }
            // Each native switch is named after the smallest control it sits in, its row.
            for (index, frame) in switchesAtCapture.enumerated() {
                let row = recordsAtCapture
                    .filter { $0.value.role == .control && $0.value.frame.contains(CGPoint(x: frame.midX, y: frame.midY)) }
                    .min { $0.value.frame.width * $0.value.frame.height < $1.value.frame.width * $1.value.frame.height }
                result.records[row.map { "\($0.key).switch" } ?? "switch.\(index)"] = DesignAnchorRecord(
                    frame: frame, role: .control, planned: nil, count: 1, text: nil, scroll: row?.value.scroll)
            }
            result.scrolls = scrollsAtCapture
            result.layouts = layoutsAtCapture
            result.tapTargets = targetsAtCapture
        }

        return SnapshotWindow(window: window, controller: controller, switches: switches,
                              previousKeyWindow: previousKeyWindow, result: result)
    }

    static func draw(_ window: UIWindow, scale: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = true
        return UIGraphicsImageRenderer(size: window.bounds.size, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
    }

    /// Layouts that depend on a measurement (a safe-area inset, a preference) settle over several passes. Keeps going
    /// until the measured frames stop changing for three passes and two real frames (a measurement that sets state from a
    /// task takes one), so a capture is never mid-settle.
    private static func settle(_ window: UIWindow, scrollsToEnd: Bool, scrollsTo anchor: String?, file: StaticString,
                               line: UInt) {
        var lastFrames = DesignAnchorRegistry.shared.frames
        var stablePasses = 0, changedAt = 0, changed: [String] = []
        AtRest.until(changed.isEmpty ? "the layout to settle: hardly a frame was drawn"
                         : "the layout to settle: \(changed.sorted().joined(separator: ", ")) still changes",
                     file: file, line: line) { clock in
            let isScrolled = (scrollsToEnd || anchor != nil) && scroll(window, to: anchor, isFirst: stablePasses == 0)
            pass(window, count: 1, wait: 0.02)
            let frames = DesignAnchorRegistry.shared.frames
            if frames == lastFrames, !isScrolled {
                stablePasses += 1
            } else {
                changed = Set(frames.keys).union(lastFrames.keys).filter { frames[$0] != lastFrames[$0] }
                (stablePasses, changedAt) = (0, clock.frames)
            }
            lastFrames = frames
            return stablePasses >= 3 && clock.frames >= changedAt + 2
        }
    }

    /// Takes every scroll view a step towards its end, or back from there until the anchor's top stands 100 pt down the
    /// window. A lazy grid grows as it is reached, so the end moves until everything near it is drawn.
    /// - Parameter isFirst: the anchor may not be drawn yet, so start from the end.
    /// - Returns: whether anything moved.
    private static func scroll(_ window: UIWindow, to anchor: String?, isFirst: Bool) -> Bool {
        var hasMoved = false
        for scroll in shown(window).compactMap({ $0 as? UIScrollView }) {
            let end = scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom
            let offset = scroll.contentOffset.y
            var wanted = max(offset, end)
            if let anchor, end > 0 {
                if isFirst && offset <= 0 {
                    wanted = end
                } else if let frame = DesignAnchorRegistry.shared.records[anchor]?.frame {
                    wanted = min(end, max(-scroll.adjustedContentInset.top, offset + frame.minY - 100))
                } else {
                    wanted = max(0, offset - scroll.bounds.height / 4)
                }
            }
            if abs(wanted - offset) > 0.5 {
                scroll.contentOffset.y = wanted
                hasMoved = true
            }
        }
        return hasMoved
    }

    /// Lays the window and its content out, and lets what that set off run.
    fileprivate static func pass(_ window: UIWindow, count: Int, wait: TimeInterval = 0.002) {
        for _ in 0..<count {
            window.setNeedsLayout()
            window.layoutIfNeeded()
            window.rootViewController?.view.setNeedsLayout()
            window.rootViewController?.view.layoutIfNeeded()
            _ = RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: wait))
        }
    }

    // MARK: A failed test's picture

    /// The last screen a test showed, kept so that it can still be drawn if what the test then finds is wrong.
    private struct Watched {
        weak var testCase: XCTestCase?
        let window: UIWindow
        let name: String
        let failures: Int
    }
    private static var watched: Watched?

    private static func watch(_ testCase: XCTestCase, _ window: UIWindow, _ name: String) {
        if watched?.testCase !== testCase {
            testCase.addTeardownBlock { @MainActor in
                attachFailure()
                watched = nil
            }
        }
        watched = Watched(testCase: testCase, window: window, name: name, failures: testCase.testRun?.failureCount ?? 0)
    }

    private static func attachFailure() {
        guard let last = watched, let testCase = last.testCase,
              (testCase.testRun?.failureCount ?? 0) > last.failures else { return }
        last.window.isHidden = false
        attach(draw(last.window, scale: 2), last.name, to: testCase)
        last.window.isHidden = true
        watched = nil
    }

    private static func attach(_ image: UIImage, _ name: String, to testCase: XCTestCase) {
        let attachment = XCTAttachment(image: image)
        attachment.name = "Design snapshot · \(name)"
        attachment.lifetime = .keepAlways
        testCase.add(attachment)
    }

    /// The view and everything shown inside it.
    private static func shown(_ view: UIView) -> [UIView] {
        guard !view.isHidden, view.alpha > 0.01 else { return [] }
        return [view] + view.subviews.flatMap { shown($0) }
    }

    /// Every shown view of a type, as drawn, in window points: for system controls, which no anchor can sit on.
    static func frames<V: UIView>(of type: V.Type, in window: UIWindow) -> [CGRect] {
        shown(window).compactMap { $0 as? V }.map { $0.convert($0.bounds, to: window) }
            .filter { $0.width > 0.5 && $0.height > 0.5 }
    }

    /// The native tab bar's buttons as drawn, left to right, in window points. The system lays them out, so no anchor
    /// can sit on them: they are read from the hosted view hierarchy.
    static func tabBarButtons(in window: UIWindow) -> [CGRect] {
        let frames = shown(window).compactMap { $0 as? UITabBar }
            .flatMap { shown($0) }
            .compactMap { $0 as? UIControl }
            .map { $0.convert($0.bounds, to: window) }
            .filter { $0.width > 0.5 && $0.height > 0.5 }
        // iOS 26 draws a second copy of the buttons for the glass selection: one place counts once.
        var places: [CGRect] = []
        for frame in frames.sorted(by: { ($0.midX, $0.midY) < ($1.midX, $1.midY) })
        where !places.contains(where: { abs($0.midX - frame.midX) < $0.width / 2 && abs($0.midY - frame.midY) < 8 }) {
            places.append(frame)
        }
        return places
    }

    private static var snapshotDirectory: URL? {
        let environment = ProcessInfo.processInfo.environment
        guard let path = environment["FMP_SNAPSHOT_DIR"] ?? environment["TEST_RUNNER_FMP_SNAPSHOT_DIR"],
              !path.isEmpty else { return nil }
        return URL(fileURLWithPath: path, isDirectory: true)
    }
}

/// What the audit changes on a screen that is already up.
@Observable
private final class AuditSwitches {
    var hidesArt: Bool
    init(hidesArt: Bool) { self.hidesArt = hidesArt }
}

/// The posture's hardware and the audit's switches, only when a chrome is given.
private struct AuditChrome: ViewModifier {
    let chrome: WindowChrome?
    let switches: AuditSwitches

    func body(content: Content) -> some View {
        if let chrome {
            content
                .windowChrome(chrome)
                .environment(\.designAuditEnabled, true)
                .environment(\.designAuditHidesArt, switches.hidesArt)
        } else {
            content
        }
    }
}

extension XCTestCase {
    /// The snapshot classes that only write pictures for a person to look at (they assert nothing but "it rendered")
    /// call this from `setUpWithError`. They run when `FMP_PICTURES=1`, which `scripts/orchestrate/pictures.sh` sets.
    func skipUnlessPicturesRequested() throws {
        let environment = ProcessInfo.processInfo.environment
        let requested = environment["FMP_PICTURES"] ?? environment["TEST_RUNNER_FMP_PICTURES"]
        try XCTSkipUnless(requested == "1", "Picture-only test; run scripts/orchestrate/pictures.sh to write the pictures.")
    }
}

/// The short run draws a sample of the slow matrices; the deep run (`FMP_DEEP=1`) draws all of them.
enum TestTier {
    static let isDeep = ["FMP_DEEP", "TEST_RUNNER_FMP_DEEP"].contains { ProcessInfo.processInfo.environment[$0] == "1" }

    static func cases<T>(_ all: [T], short: [T], in test: String = #function) -> [T] {
        let drawn = isDeep ? all : short
        print("\(test): \(isDeep ? "deep" : "short"), \(drawn.count) of \(all.count)")
        return drawn
    }
}

extension XCTestCase {
    /// For a test that only repeats what a short-run test already covers.
    func skipUnlessDeep() throws {
        try XCTSkipUnless(TestTier.isDeep, "deep-only")
    }
}
