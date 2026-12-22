import SwiftUI
import UIKit
import XCTest
@testable import PostureAnalysisApp

/// A switch row is one target: a touch on its label, on the strips above and below the switch, or on the switch itself
/// flips it, and each touch reaches only one of the two things that can.
@MainActor
final class SettingsRowTapTests: XCTestCase {
    /// Observable, as the app's settings are, so the switch redraws after each flip.
    @Observable
    final class Flips {
        var isOn = false
        var count = 0
    }

    /// Makes the binding in a body, as the settings screen does, so a flip redraws the row.
    private struct Page: View {
        let flips: Flips

        var body: some View {
            let binding = Binding(get: { flips.isOn }, set: { flips.isOn = $0; flips.count += 1 })
            SettingsRow(icon: "music_note", title: "Music", iconColor: .purple, toggle: binding)
        }
    }

    private let flips = Flips()
    private var window: UIWindow!

    override func setUpWithError() throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        // In the app's scene, so the switch redraws after a flip.
        window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 360, height: 53)
        let host = UIHostingController(rootView: Page(flips: flips))
        host.safeAreaRegions = []
        window.rootViewController = host
        window.makeKeyAndVisible()
        for _ in 0..<5 {
            window.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        }
    }

    override func tearDown() {
        window.isHidden = true
        window = nil
        super.tearDown()
    }

    private func views(_ root: UIView) -> [UIView] { [root] + root.subviews.flatMap { views($0) } }

    private func nativeSwitch() throws -> UISwitch {
        try XCTUnwrap(views(window).compactMap { $0 as? UISwitch }.first)
    }

    /// What a finger at `point` does: the row's target acts on a tap, the switch on its own value change.
    private func touch(_ point: CGPoint) throws {
        let hit = try XCTUnwrap(window.hitTest(point, with: nil), "nothing at \(point)")
        if let row = hit as? RowTapView {
            row.tap()
        } else {
            let control = try nativeSwitch()
            XCTAssertTrue(hit.isDescendant(of: control), "\(point) reaches \(type(of: hit))")
            control.setOn(!control.isOn, animated: false)
            control.sendActions(for: .valueChanged)
        }
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
    }

    func testTheLabelTheSwitchAndTheStripsBesideItEachFlipTheSwitchOnce() throws {
        let control = try nativeSwitch()
        let frame = control.convert(control.bounds, to: window)
        XCTAssertLessThan(frame.height, 44, "the switch alone is not a full target")
        let layer = try XCTUnwrap(views(window).compactMap { $0 as? RowTapView }.first)
        let row = layer.convert(layer.bounds, to: window)
        XCTAssertEqual(row.height, 52, accuracy: 0.5)
        XCTAssertLessThan(frame.maxX, row.maxX)
        let points: KeyValuePairs = [
            "label": CGPoint(x: 90, y: frame.midY),
            "switch": CGPoint(x: frame.midX, y: frame.midY),
            "above the switch": CGPoint(x: frame.midX, y: row.minY + 3),
            "below the switch": CGPoint(x: frame.midX, y: row.maxY - 3)
        ]
        for (name, point) in points {
            let before = flips.count
            let wasOn = flips.isOn
            try touch(point)
            XCTAssertEqual(flips.count, before + 1, name)
            XCTAssertEqual(flips.isOn, !wasOn, name)
            XCTAssertEqual(try nativeSwitch().isOn, flips.isOn, name)
            XCTAssertEqual(window.hitTest(point, with: nil) is RowTapView, name != "switch", name)
        }
    }

    /// VoiceOver activation itself needs a device: a hosted test has no accessibility tree to walk.
    func testTheNativeSwitchStaysAndTheTapLayerIsHiddenFromVoiceOver() throws {
        XCTAssertEqual(views(window).filter { $0 is UISwitch }.count, 1)
        let layer = try XCTUnwrap(views(window).compactMap { $0 as? RowTapView }.first)
        XCTAssertFalse(layer.isAccessibilityElement)
        XCTAssertTrue(layer.accessibilityElementsHidden)
    }
}
