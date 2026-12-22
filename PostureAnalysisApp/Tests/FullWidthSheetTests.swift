import SwiftUI
import UIKit
import XCTest
@testable import PostureAnalysisApp

/// A pane's content runs under a foldable's side strip: the strip is a horizontal safe inset, and `fullWidthSheet`
/// ignores it.
@MainActor
final class FullWidthSheetTests: XCTestCase {
    private final class Frame { var rect = CGRect.zero }

    /// The frame, in window coordinates, of a content view hosted in a 466x678 window whose trailing safe inset is `trailing`.
    private func frame(trailing: CGFloat, fullWidth: Bool) throws -> CGRect {
        let probe = Frame()
        // The probe sits on the content itself, inside the modifier, so it reads the frame the content is given.
        let content = Color.clear
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { probe.rect = $0 }
            .modifier(MaybeFullWidth(enabled: fullWidth))
        let host = UIHostingController(rootView: content)
        let container = UIViewController()
        container.additionalSafeAreaInsets = UIEdgeInsets(top: 0, left: 0, bottom: 0, right: trailing)
        container.addChild(host)
        container.view.addSubview(host.view)
        host.view.frame = CGRect(origin: .zero, size: DuoPostures.closed.size)
        host.didMove(toParent: container)
        let window = UIWindow(frame: CGRect(origin: .zero, size: DuoPostures.closed.size))
        window.rootViewController = container
        window.isHidden = false
        for _ in 0..<5 {
            container.view.setNeedsLayout()
            container.view.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        }
        window.isHidden = true
        return probe.rect
    }

    private struct MaybeFullWidth: ViewModifier {
        let enabled: Bool
        @ViewBuilder func body(content: Content) -> some View {
            if enabled { content.fullWidthSheet(background: Color.clear) } else { content }
        }
    }

    func testContentRunsUnderTheClosedDuosStrip() throws {
        let rect = try frame(trailing: 84, fullWidth: true)
        XCTAssertEqual(rect.minX, 0, accuracy: 0.5)
        XCTAssertEqual(rect.maxX, 466, accuracy: 0.5)
    }

    func testWithoutTheModifierTheStripIsKept() throws {
        // The control: the plain content stops at the strip, so the modifier is what widens it.
        XCTAssertEqual(try frame(trailing: 84, fullWidth: false).maxX, 382, accuracy: 0.5)
    }

    func testWithNoInsetItEqualsThePlainContentFrame() throws {
        let plain = try frame(trailing: 0, fullWidth: false)
        let wrapped = try frame(trailing: 0, fullWidth: true)
        XCTAssertEqual(plain.minX, 0, accuracy: 0.5)
        XCTAssertEqual(plain.maxX, 466, accuracy: 0.5)
        XCTAssertEqual(wrapped, plain)
    }

    /// A tent's content steps in from the hardware; what is drawn behind it must not, or the pane shows beside it.
    func testABackgroundReachesThePanesEdgesWhereTheContentStepsIn() throws {
        let fixture = try XCTUnwrap(DuoPostureFixtures.named("tentLeft"))
        let content = Frame(), ground = Frame()
        let view = Color.clear
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { content.rect = $0 }
            .background {
                Color.red
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { ground.rect = $0 }
                    .reachesSheetEdges()
            }
            .fullWidthSheet(background: Color.clear)
            .environment(\.windowChrome, fixture.chrome)
        let window = UIWindow(frame: CGRect(origin: .zero, size: DuoPostures.tentLeft.size))
        window.rootViewController = UIHostingController(rootView: view)
        window.isHidden = false
        for _ in 0..<8 {
            window.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        }
        window.isHidden = true
        XCTAssertLessThan(content.rect.width, DuoPostures.tentLeft.size.width - 20, "the content has stepped in")
        XCTAssertEqual(ground.rect.minX, 0, accuracy: 0.5)
        XCTAssertEqual(ground.rect.maxX, DuoPostures.tentLeft.size.width, accuracy: 0.5)
    }

    func testTheGrabberValuesKeepTheOldMeaning() {
        XCTAssertEqual(FullWidthSheet.indicator(true), .visible)
        XCTAssertEqual(FullWidthSheet.indicator(false), .hidden)
        XCTAssertEqual(FullWidthSheet.indicator(nil), .automatic)
    }
}
