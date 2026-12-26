import XCTest
import SwiftUI
import UIKit
@testable import PostureAnalysisApp

final class RePhaseDesignTests: XCTestCase {
    func testMotionPolicyResolve() {
        XCTAssertEqual(MotionPolicy.resolve(reduceMotion: true), .reduced)
        XCTAssertEqual(MotionPolicy.resolve(reduceMotion: false), .full)
    }

    func testBrandingStrings() {
        XCTAssertEqual(Branding.appTitle, "Re:Mamoritai")
        XCTAssertEqual(Branding.installedName, "Re:Mamoritai")
        XCTAssertEqual(Branding.tagline, "Fix My Posture")
        XCTAssertFalse(Branding.companionHeading.isEmpty)
    }

    func testPanelRadiiMatchThePrototype() {
        XCTAssertEqual(RePhasePanelShape.topLeadingRadius, 5)
        XCTAssertEqual(RePhasePanelShape.topTrailingRadius, 17)
        XCTAssertEqual(RePhasePanelShape.bottomTrailingRadius, 5)
        XCTAssertEqual(RePhasePanelShape.bottomLeadingRadius, 5)
    }

    func testButtonsAreAtLeast44PointsTall() {
        XCTAssertGreaterThanOrEqual(RePhasePrimaryButtonStyle.minimumHeight, 44)
        XCTAssertGreaterThanOrEqual(RePhaseStartButtonStyle.minimumHeight, 44)
    }

    // MARK: Art lookup

    /// Fails (never skips) when the shipped art is missing from the app bundle.
    private func requireBundledArt() throws {
        _ = try XCTUnwrap(RePhaseArt.spriteBaseURL(.full), "Art/ is missing from the app bundle")
    }

    func testSpriteBottomEdgeNeverRisesAboveTheContainer() {
        for scale in [CGFloat(0.8), 1, 1.5] {
            for y in [CGFloat(-40), -1, 0, 12] {
                let shift = CompanionSpriteView.bottomEdgeShift(scale: scale, offsetY: y)
                XCTAssertGreaterThanOrEqual(shift, 0, "scale \(scale) offset \(y)")
            }
        }
        XCTAssertEqual(CompanionSpriteView.clampedOffset(CGSize(width: 5, height: -9)), CGSize(width: 5, height: 0))
        XCTAssertEqual(CompanionSpriteView.clampedOffset(CGSize(width: 5, height: 9)), CGSize(width: 5, height: 9))
    }

    func testLookupFindsArtInAFakeBundleRoot() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("rephase-art-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        var paths = ["Art/Backdrops/gym.jpg", "Art/Backdrops/gym-blur.jpg"]
        for art in RePhaseArt.SpriteArt.allCases {
            paths.append("Art/Sprites/\(art.rawValue)/base.png")
            for expression in RePhaseArt.expressions {
                paths.append("Art/Sprites/\(art.rawValue)/face-\(expression).png")
            }
        }
        for path in paths {
            let url = root.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data([0]).write(to: url)
        }
        let bundle = try XCTUnwrap(Bundle(url: root))
        for art in RePhaseArt.SpriteArt.allCases {
            XCTAssertNotNil(RePhaseArt.spriteBaseURL(art, bundle: bundle))
            for expression in RePhaseArt.expressions {
                XCTAssertNotNil(RePhaseArt.spriteFaceURL(art, expression: expression, bundle: bundle), "\(art) \(expression)")
            }
        }
        for backdrop in RePhaseArt.Backdrop.allCases {
            XCTAssertNotNil(RePhaseArt.backdropURL(backdrop, bundle: bundle))
        }
        XCTAssertNil(RePhaseArt.spriteFaceURL(.full, expression: "nonexistent", bundle: bundle))
    }

    func testEveryExpressionResolvesForBothSprites() throws {
        try requireBundledArt()
        XCTAssertEqual(RePhaseArt.expressions.count, 11)
        for art in RePhaseArt.SpriteArt.allCases {
            XCTAssertNotNil(RePhaseArt.spriteBaseURL(art), "\(art) base")
            for expression in RePhaseArt.expressions {
                XCTAssertNotNil(RePhaseArt.spriteFaceURL(art, expression: expression), "\(art) \(expression)")
            }
        }
    }

    func testFacesShareTheirBaseCanvas() throws {
        try requireBundledArt()
        for art in RePhaseArt.SpriteArt.allCases {
            let baseURL = try XCTUnwrap(RePhaseArt.spriteBaseURL(art), "\(art) base URL")
            let base = try XCTUnwrap(RePhaseArt.image(at: baseURL), "\(art) base image")
            for expression in RePhaseArt.expressions {
                let faceURL = try XCTUnwrap(RePhaseArt.spriteFaceURL(art, expression: expression), "\(art) \(expression) URL")
                let face = try XCTUnwrap(RePhaseArt.image(at: faceURL), "\(art) \(expression) image")
                XCTAssertEqual(face.size, base.size, "\(art) \(expression)")
            }
        }
    }

    func testBothBackdropsResolve() throws {
        try requireBundledArt()
        for backdrop in RePhaseArt.Backdrop.allCases {
            let url = try XCTUnwrap(RePhaseArt.backdropURL(backdrop), "\(backdrop)")
            XCTAssertNotNil(RePhaseArt.image(at: url), "\(backdrop) image")
        }
    }

    func testMissingAssetsReturnNil() {
        XCTAssertNil(RePhaseArt.spriteFaceURL(.full, expression: "nonexistent"))
        XCTAssertNil(RePhaseArt.image(at: nil))
        let empty = Bundle(for: RePhaseDesignTests.self).bundleURL.appendingPathComponent("Nope")
        XCTAssertNil(RePhaseArt.backdropURL(.gym, bundle: Bundle(url: empty) ?? Bundle()))
    }

    // MARK: Credit

    func testBackdropCreditMatchesThirdPartyNotices() throws {
        let credit = try XCTUnwrap(BackdropCredits.all.first)
        XCTAssertEqual(credit.photographer, "Max Vakhtbovych")
        XCTAssertEqual(credit.source, "Pexels")
        XCTAssertEqual(credit.license, "Pexels License")
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let notices = try String(contentsOf: root.appendingPathComponent("THIRD_PARTY_NOTICES.md"), encoding: .utf8)
        XCTAssertTrue(notices.contains(credit.sourceURL.absoluteString))
        XCTAssertTrue(notices.contains(credit.photographer))
    }

    // MARK: Snapshots at 393x852

    @MainActor
    func testGallerySectionRendersWithNormalMotion() throws {
        try render(RePhaseGallerySection().environment(\.motionPolicy, .full), id: "rephase.normal")
    }

    @MainActor
    func testGallerySectionRendersWithReducedMotion() throws {
        try render(RePhaseGallerySection().environment(\.motionPolicy, .reduced), id: "rephase.reduced")
    }

    @MainActor
    func testBackdropAndSpriteRenderFromTheirViews() throws {
        let view = ZStack(alignment: .bottom) {
            GymBackdrop(focus: 0.5, scale: 1.02, framing: CGSize(width: 4, height: 0))
            CompanionSpriteView(art: .chibi, expression: "smug", scale: 1.1, offset: CGSize(width: 8, height: 0), blur: 1)
        }
        try render(view, id: "rephase.scene")
    }

    @MainActor
    private func render<V: View>(_ view: V, id: String) throws {
        let result = try SnapshotHost.render(view, frameId: id, testCase: self, imageScale: 1)
        XCTAssertEqual(result.image.size.width, 393, accuracy: 0.5)
        XCTAssertEqual(result.image.size.height, 852, accuracy: 0.5)
    }
}
