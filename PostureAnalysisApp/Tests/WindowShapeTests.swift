import SwiftUI
import XCTest
@testable import PostureAnalysisApp

final class WindowShapeTests: XCTestCase {
    private func shape(_ width: CGFloat, _ height: CGFloat, fold: CGRect? = nil) -> WindowShape {
        WindowShape.resolve(size: CGSize(width: width, height: height), fold: fold)
    }

    func testOrdinaryIPhonesAreAlwaysPhone() {
        for (width, height) in [(375, 667), (393, 852), (402, 874), (430, 932), (440, 956)] as [(CGFloat, CGFloat)] {
            XCTAssertEqual(shape(width, height), .phone, "\(width)x\(height)")
        }
    }

    func testTheInnerScreenHeldUprightIsTall() {
        XCTAssertEqual(shape(669, 951), .tall)
    }

    func testEachShapeAsksForThePictureThatSuitsIt() {
        XCTAssertEqual(WindowShape.phone.cameraPicture, .standard)
        XCTAssertEqual(WindowShape.short.cameraPicture, .standard)
        XCTAssertEqual(WindowShape.tall.cameraPicture, .tall)
        XCTAssertEqual(WindowShape.wide(gutter: nil).cameraPicture, .wide)
        XCTAssertEqual(WindowShape.wide(gutter: CGRect(x: 455.5, y: 0, width: 40, height: 669)).cameraPicture, .tall)
        XCTAssertEqual(WindowShape.laptop(fold: CGRect(x: 0, y: 455.5, width: 669, height: 40)).cameraPicture, .wide)
    }

    func testTheOuterScreenIsShort() {
        XCTAssertEqual(shape(466, 678), .short)
    }

    func testLandscapeIsWideWithTheGutterOnlyForAVerticalFold() {
        XCTAssertEqual(shape(951, 669), .wide(gutter: nil))
        let gutter = CGRect(x: 455.5, y: 0, width: 40, height: 669)
        XCTAssertEqual(shape(951, 669, fold: gutter), .wide(gutter: gutter))
    }

    func testAHorizontalFoldAcrossTheUprightInnerScreenIsLaptop() {
        let fold = CGRect(x: 0, y: 455.5, width: 669, height: 40)
        XCTAssertEqual(shape(669, 951, fold: fold), .laptop(fold: fold))
    }

    func testAFoldTooNearAnEdgeIsIgnored() {
        XCTAssertEqual(shape(669, 951, fold: CGRect(x: 0, y: 100, width: 669, height: 40)), .tall)
        XCTAssertEqual(shape(669, 951, fold: CGRect(x: 0, y: 850, width: 669, height: 40)), .tall)
        XCTAssertEqual(shape(951, 669, fold: CGRect(x: 100, y: 0, width: 40, height: 669)), .wide(gutter: nil))
        XCTAssertEqual(shape(951, 669, fold: CGRect(x: 820, y: 0, width: 40, height: 669)), .wide(gutter: nil))
    }

    func testAZeroSizeIsPhone() {
        XCTAssertEqual(shape(0, 0), .phone)
        XCTAssertEqual(shape(0, 800, fold: CGRect(x: 0, y: 400, width: 100, height: 40)), .phone)
        XCTAssertEqual(shape(400, 0), .phone)
    }

    func testTheChromeResolvesItsShapeFromTheActiveReportedDivision() {
        let fold = CGRect(x: 0, y: 455.5, width: 669, height: 40)
        func chrome(_ size: CGSize, _ divisions: [WindowChrome.Division]) -> WindowChrome {
            WindowChrome(size: size, safeInsets: EdgeInsets(), divisions: divisions, occlusions: [], source: .system)
        }
        let active = WindowChrome.Division(region: .init(frame: fold), isActive: true, isFallback: false)
        XCTAssertEqual(chrome(CGSize(width: 669, height: 951), [active]).shape, .laptop(fold: fold))
        XCTAssertEqual(chrome(.zero, []).shape, .phone)
        // An inactive or filled-in division is no fold.
        var inactive = active
        inactive.isActive = false
        XCTAssertEqual(chrome(CGSize(width: 669, height: 951), [inactive]).shape, .tall)
        var filled = active
        filled.isFallback = true
        XCTAssertEqual(chrome(CGSize(width: 669, height: 951), [filled]).shape, .tall)
        XCTAssertEqual(WindowChrome.unknown.shape, .phone)
    }
}
