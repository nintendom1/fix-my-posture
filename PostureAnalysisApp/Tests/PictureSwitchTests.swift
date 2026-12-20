import XCTest
@testable import PostureAnalysisApp

/// The decisions of a switch of picture: nothing is published as applied before its first matching buffer.
final class PictureSwitchTests: XCTestCase {
    private func hold(_ begin: PictureSwitch.Begin) -> Int? {
        if case .hold(let ticket) = begin { return ticket }
        return nil
    }

    func testAnAcceptedSwitchPublishesOnlyWhenTheFirstMatchingBufferArrives() {
        var change = PictureSwitch()
        XCTAssertEqual(change.begin(picture: .standard), .publishNow)
        XCTAssertNotNil(hold(change.request(.tall)))
        XCTAssertEqual(change.requested, .tall)
        XCTAssertEqual(change.applied, .standard, "not before a buffer says so")
        XCTAssertEqual(change.frame(width: 1920, height: 1080), .drop)
        XCTAssertEqual(change.applied, .standard)
        XCTAssertEqual(change.frame(width: 960, height: 1280), .arrived(.tall))
        XCTAssertEqual(change.applied, .tall)
        XCTAssertEqual(change.frame(width: 960, height: 1280), .deliver, "later frames pass")
    }

    func testARefusedSwitchKeepsTheOldPictureUntilTheStandardOneArrives() {
        var change = PictureSwitch()
        _ = change.begin(picture: .standard)
        _ = change.request(.tall)
        _ = change.frame(width: 960, height: 1280)
        // The tall picture is asked for again, the camera refuses, and the standard one is asked for instead.
        XCTAssertNotNil(hold(change.request(.standard)))
        XCTAssertEqual(change.applied, .tall, "the stage keeps what it was shown")
        XCTAssertEqual(change.frame(width: 960, height: 1280), .drop, "an old-size frame")
        XCTAssertEqual(change.frame(width: 1080, height: 1920), .arrived(.standard))
        XCTAssertEqual(change.applied, .standard)
    }

    func testNoFramesAtAllGivesUpAtTheTimeLimit() throws {
        var change = PictureSwitch()
        _ = change.begin(picture: .standard)
        let ticket = try XCTUnwrap(hold(change.request(.wide)))
        XCTAssertEqual(change.timeout(ticket: ticket), .giveUp)
        XCTAssertFalse(change.isWaiting)
        XCTAssertEqual(change.applied, .standard)
        XCTAssertEqual(change.timeout(ticket: ticket), .ignore, "only once")
    }

    func testSixtyOldFramesGiveUp() {
        var change = PictureSwitch()
        _ = change.begin(picture: .standard)
        _ = change.request(.wide)
        for _ in 1..<PictureSwitchWait.frameLimit { XCTAssertEqual(change.frame(width: 960, height: 1280), .drop) }
        XCTAssertEqual(change.frame(width: 960, height: 1280), .giveUp)
    }

    func testASecondSwitchCancelsTheFirstLimit() throws {
        var change = PictureSwitch()
        _ = change.begin(picture: .standard)
        let first = try XCTUnwrap(hold(change.request(.tall)))
        let second = try XCTUnwrap(hold(change.request(.wide)))
        XCTAssertNotEqual(first, second)
        XCTAssertEqual(change.timeout(ticket: first), .ignore)
        XCTAssertEqual(change.requested, .wide)
        XCTAssertEqual(change.frame(width: 960, height: 1280), .drop, "the first's picture is not the second's")
        XCTAssertEqual(change.frame(width: 1440, height: 1080), .arrived(.wide))
    }

    func testAStopCancelsTheLimitAndTheWait() throws {
        var change = PictureSwitch()
        _ = change.begin(picture: .standard)
        let ticket = try XCTUnwrap(hold(change.request(.tall)))
        change.cancel()
        XCTAssertEqual(change.timeout(ticket: ticket), .ignore)
        XCTAssertFalse(change.isWaiting)
        XCTAssertEqual(change.requested, .standard)
        XCTAssertEqual(change.frame(width: 1080, height: 1920), .deliver)
    }

    func testAFirstShapedPictureIsPublishedWithItsFirstBuffer() {
        var change = PictureSwitch()
        XCTAssertNotNil(hold(change.begin(picture: .wide)))
        XCTAssertEqual(change.applied, .standard, "the stage shows the standard fit until then")
        XCTAssertEqual(change.frame(width: 1440, height: 1080), .arrived(.wide))
        XCTAssertEqual(change.applied, .wide)
    }

    func testAStandardWaitWithNoFramesFailsAtTheLimitInsteadOfClaimingAPicture() throws {
        var change = PictureSwitch()
        _ = change.begin(picture: .standard)
        _ = change.request(.tall)
        _ = change.frame(width: 960, height: 1280)
        let ticket = try XCTUnwrap(hold(change.request(.standard)))
        XCTAssertEqual(change.timeout(ticket: ticket), .fail)
        XCTAssertEqual(change.applied, .tall, "standard was never shown, so it is not the applied picture")
        XCTAssertFalse(change.isWaiting)
    }

    func testAStandardWaitThatOnlyGetsOldFramesFails() {
        var change = PictureSwitch()
        _ = change.begin(picture: .tall)
        _ = change.frame(width: 960, height: 1280)
        _ = change.request(.standard)
        for _ in 1..<60 { XCTAssertEqual(change.frame(width: 960, height: 1280), .drop) }
        XCTAssertEqual(change.frame(width: 960, height: 1280), .fail)
    }

    func testAFailedFallbackLeavesNothingWaiting() throws {
        var change = PictureSwitch()
        _ = change.begin(picture: .standard)
        let ticket = try XCTUnwrap(hold(change.request(.tall)))
        change.cancel()
        XCTAssertFalse(change.isWaiting)
        XCTAssertEqual(change.timeout(ticket: ticket), .ignore, "no limit may later publish a picture")
        XCTAssertEqual(change.applied, .standard)
    }

    func testAnOrdinaryIPhoneNeverWaitsOrTimesOut() {
        var change = PictureSwitch()
        XCTAssertEqual(change.begin(picture: .standard), .publishNow)
        for _ in 0..<200 {
            XCTAssertEqual(change.request(.standard), .publishNow, "a plain turn keeps today's order")
            XCTAssertFalse(change.isWaiting)
            XCTAssertEqual(change.frame(width: 1080, height: 1920), .deliver)
            XCTAssertEqual(change.frame(width: 1920, height: 1080), .deliver)
        }
        XCTAssertEqual(change.applied, .standard)
        XCTAssertEqual(change.timeout(ticket: change.ticket), .ignore)
    }
}
