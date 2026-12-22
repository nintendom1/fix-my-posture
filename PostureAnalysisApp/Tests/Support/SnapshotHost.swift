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
        pinsSafeArea: Bool = false
    ) throws -> SnapshotResult {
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
        let controller = UIHostingController(rootView: hostedContent)
        let window = DesignWindow(size: size)
        window.overrideUserInterfaceStyle = colorScheme == .dark ? .dark : .light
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
        let hostSafeAreaInsets = controller.view.safeAreaInsets
        let hostFrameInWindow = controller.view.convert(controller.view.bounds, to: window)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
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
        let result = SnapshotResult(
            image: image,
            anchors: anchorsAtCapture,
            snapshotMeasuredAnchors: DesignAnchorRegistry.shared.frames,
            window: window,
            hostSafeAreaInsets: hostSafeAreaInsets,
            hostFrameInWindow: hostFrameInWindow
        )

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

        window.isHidden = true
        previousKeyWindow?.makeKey()
        return result
    }

    private static var snapshotDirectory: URL? {
        let environment = ProcessInfo.processInfo.environment
        guard let path = environment["FMP_SNAPSHOT_DIR"] ?? environment["TEST_RUNNER_FMP_SNAPSHOT_DIR"],
              !path.isEmpty else { return nil }
        return URL(fileURLWithPath: path, isDirectory: true)
    }
}
