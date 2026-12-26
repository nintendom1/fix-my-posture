import SwiftUI
import XCTest
@testable import PostureAnalysisApp

@MainActor
final class VolumeSliderTests: XCTestCase {
    func testTheVolumeSliderTakesTouchesAcross44PointsAndKeepsTheRowsHeight() async throws {
        var value = 0.25
        let binding = Binding(get: { value }, set: { value = $0 })
        let row = SettingsVolumeRow(title: "Music", value: binding, identifier: "volume")
        let host = UIHostingController(rootView: row.frame(width: 340).fixedSize())
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIViewController()
        window.rootViewController?.view.addSubview(host.view)
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        let size = host.sizeThatFits(in: CGSize(width: 340, height: 1000))
        host.view.frame = CGRect(origin: CGPoint(x: 0, y: 200), size: size)

        var found: UISlider?
        for _ in 0..<200 where found == nil || found?.bounds.height == 0 {
            window.layoutIfNeeded()
            found = Self.slider(in: window)
            try await Task.sleep(for: .milliseconds(10))
        }
        let slider = try XCTUnwrap(found)
        XCTAssertEqual(slider.value, 0.25, accuracy: 0.001)
        let middle = slider.convert(CGPoint(x: slider.bounds.midX, y: slider.bounds.midY), to: window)
        for offset: CGFloat in [-21, 0, 21] {
            XCTAssertTrue(window.hitTest(CGPoint(x: middle.x, y: middle.y + offset), with: nil) === slider,
                          "\(offset) pt from the slider's middle")
        }
        // Title line, 4 pt, the system slider's own height and 10 pt above and below, as with `Slider`.
        let title = UIFont.preferredFont(forTextStyle: .body).lineHeight
        XCTAssertEqual(size.height, max(52, title + 4 + UISlider().intrinsicContentSize.height + 20), accuracy: 2)

        // A real drag, started on the thumb but 18 pt off the line, on either side of it.
        let finger = try FingerTap()
        for (offset, distance): (CGFloat, CGFloat) in [(-18, 80), (18, -60)] {
            window.layoutIfNeeded()
            let track = slider.trackRect(forBounds: slider.bounds)
            let thumb = slider.thumbRect(forBounds: slider.bounds, trackRect: track, value: slider.value)
            let start = slider.convert(CGPoint(x: thumb.midX, y: slider.bounds.midY + offset), to: window)
            let before = value
            try finger.drag(from: start, to: CGPoint(x: start.x + distance, y: start.y), in: window)
            XCTAssertGreaterThan((value - before) * (distance > 0 ? 1 : -1), 0.05,
                                 "dragged from \(offset) pt off the line: \(before) to \(value)")
            XCTAssertEqual(value, Double(slider.value), accuracy: 0.001)
        }
    }

    private static func slider(in view: UIView) -> UISlider? {
        (view as? UISlider) ?? view.subviews.lazy.compactMap(slider).first
    }
}
