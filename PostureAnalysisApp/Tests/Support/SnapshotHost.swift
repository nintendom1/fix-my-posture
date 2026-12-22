import SwiftUI
import UIKit
import XCTest
import QuartzCore
@testable import PostureAnalysisApp

struct SnapshotResult {
    let image: UIImage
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
        for y in 0..<height {
            for x in 0..<width {
                let offset = (y * width + x) * 4
                if bytes[offset] > 200, bytes[offset + 1] < 60,
                   bytes[offset + 2] > 200, bytes[offset + 3] > 200 {
                    minX = min(minX, x)
                    minY = min(minY, y)
                    maxX = max(maxX, x)
                    maxY = max(maxY, y)
                }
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

enum SnapshotHost {
    @MainActor private static var lastScope = 0

    @MainActor
    static func render<Content: View>(
        _ content: Content,
        frameId: String,
        testCase: XCTestCase? = nil,
        markerAnchor: String? = nil,
        size: CGSize = DesignWindow.fixedSize,
        dynamicTypeSize: DynamicTypeSize = .large,
        motionPolicy: MotionPolicy = .reduced,
        settleSeconds: TimeInterval = 0,
        colorScheme: ColorScheme = .dark,
        pinsSafeArea: Bool = false,
        chrome: WindowChrome? = nil,
        hidesArt: Bool = false,
        imageScale: CGFloat = 3
    ) throws -> SnapshotResult {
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

        let hostedContent = content
            .transaction { $0.disablesAnimations = true }
            .environment(\.dynamicTypeSize, dynamicTypeSize)
            .environment(\.motionPolicy, motionPolicy)
            .environment(\.designAnchorMarkerName, markerAnchor)
            .environment(\.designAnchorScope, scope)
            .preferredColorScheme(colorScheme)
            .modifier(AuditChrome(chrome: chrome, hidesArt: hidesArt))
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

        for _ in 0..<5 {
            window.setNeedsLayout()
            window.layoutIfNeeded()
            controller.view.setNeedsLayout()
            controller.view.layoutIfNeeded()
            _ = RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.002))
        }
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
        // Layouts that depend on a measurement (a safe-area inset, a preference) settle over several passes. Keep
        // going until the measured frames stop changing for three passes, so a capture is never mid-settle.
        var lastFrames = DesignAnchorRegistry.shared.frames
        var stablePasses = 0
        for _ in 0..<80 where stablePasses < 8 {
            window.setNeedsLayout()
            window.layoutIfNeeded()
            controller.view.setNeedsLayout()
            controller.view.layoutIfNeeded()
            _ = RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.02))
            let frames = DesignAnchorRegistry.shared.frames
            stablePasses = frames == lastFrames ? stablePasses + 1 : 0
            lastFrames = frames
        }

        if settleSeconds > 0 {
            // Wall-clock time for a layout that is still easing into place (Home at the largest text size).
            let end = Date(timeIntervalSinceNow: settleSeconds)
            while Date() < end {
                window.layoutIfNeeded()
                _ = RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.02))
            }
        }
        let anchorsAtCapture = DesignAnchorRegistry.shared.frames
        let recordsAtCapture = DesignAnchorRegistry.shared.records
        let scrollsAtCapture = DesignAnchorRegistry.shared.scrolls
        let layoutsAtCapture = DesignAnchorRegistry.shared.layouts
        let targetsAtCapture = DesignAnchorRegistry.shared.tapTargets
        let tabsAtCapture = chrome == nil ? [] : tabBarButtons(in: window)
        let switchesAtCapture = chrome == nil ? [] : frames(of: UISwitch.self, in: window)
        let hostSafeAreaInsets = controller.view.safeAreaInsets
        let hostFrameInWindow = controller.view.convert(controller.view.bounds, to: window)
        let format = UIGraphicsImageRendererFormat()
        format.scale = imageScale
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image = renderer.image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        for _ in 0..<2 {
            window.setNeedsLayout()
            window.layoutIfNeeded()
            controller.view.setNeedsLayout()
            controller.view.layoutIfNeeded()
            _ = RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.002))
        }
        var result = SnapshotResult(
            image: image,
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

        if let directory = snapshotDirectory {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let url = directory.appendingPathComponent("\(frameId).png")
            if let data = image.pngData() { try data.write(to: url, options: .atomic) }
        }
        if let testCase {
            let attachment = XCTAttachment(image: image)
            attachment.name = "Design snapshot · \(frameId)"
            attachment.lifetime = .keepAlways
            testCase.add(attachment)
        }

        // A presented sheet goes with its window.
        controller.presentedViewController?.dismiss(animated: false)
        window.isHidden = true
        previousKeyWindow?.makeKey()
        return result
    }

    /// The view and everything shown inside it.
    @MainActor
    private static func shown(_ view: UIView) -> [UIView] {
        guard !view.isHidden, view.alpha > 0.01 else { return [] }
        return [view] + view.subviews.flatMap { shown($0) }
    }

    /// Every shown view of a type, as drawn, in window points: for system controls, which no anchor can sit on.
    @MainActor
    static func frames<V: UIView>(of type: V.Type, in window: UIWindow) -> [CGRect] {
        shown(window).compactMap { $0 as? V }.map { $0.convert($0.bounds, to: window) }
            .filter { $0.width > 0.5 && $0.height > 0.5 }
    }

    /// The native tab bar's buttons as drawn, left to right, in window points. The system lays them out, so no anchor
    /// can sit on them: they are read from the hosted view hierarchy.
    @MainActor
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

/// The posture's hardware and the audit's switches, only when a chrome is given.
private struct AuditChrome: ViewModifier {
    let chrome: WindowChrome?
    let hidesArt: Bool

    func body(content: Content) -> some View {
        if let chrome {
            content
                .windowChrome(chrome)
                .environment(\.designAuditEnabled, true)
                .environment(\.designAuditHidesArt, hidesArt)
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
