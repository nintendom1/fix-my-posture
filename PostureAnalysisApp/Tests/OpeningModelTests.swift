import AdaptiveTraining
import Foundation
import XCTest
@testable import PostureAnalysisApp

@MainActor
final class OpeningModelTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_000)

    // MARK: skip rules

    func testAColdLaunchPlaysTheOpeningFromTheFirstFrame() {
        let model = OpeningModel()

        XCTAssertEqual(model.phase, .pending)
        XCTAssertTrue(model.isActive)
        XCTAssertNil(model.settleReason)

        model.begin(now: start)
        XCTAssertEqual(model.phase, .playing(start: start))
        XCTAssertEqual(model.elapsed(at: start.addingTimeInterval(1.25)), 1.25, accuracy: 0.0001)
    }

    func testTheBridgeSkipOpeningOptionStartsSettled() {
        let model = OpeningModel(playsOnLaunch: false)

        XCTAssertFalse(model.isActive)
        XCTAssertEqual(model.settleReason, .notPlayed)

        let environment = AppEnvironment(
            inMemory: true,
            configuration: AppEnvironmentConfiguration(skipOpening: true)
        )
        XCTAssertFalse(environment.opening.isActive)
        XCTAssertTrue(AppEnvironment(inMemory: true).opening.isActive)
    }

    func testATapSkipsItAndRunsTheSettledCallbackOnce() {
        let model = OpeningModel()
        var settledCount = 0
        model.onSettled = { settledCount += 1 }
        model.begin(now: start)

        model.skip()
        model.skip()
        model.finish()

        XCTAssertFalse(model.isActive)
        XCTAssertEqual(model.settleReason, .tap)
        XCTAssertEqual(settledCount, 1)
    }

    func testALaunchFromANotificationSkipsItBeforeOrDuringPlayback() {
        let beforeShown = OpeningModel()
        beforeShown.skipForNotification()
        XCTAssertFalse(beforeShown.isActive)
        XCTAssertEqual(beforeShown.settleReason, .notification)

        let duringPlayback = OpeningModel()
        duringPlayback.begin(now: start)
        duringPlayback.skipForNotification()
        XCTAssertFalse(duringPlayback.isActive)
        XCTAssertEqual(duringPlayback.settleReason, .notification)
    }

    func testItSettlesOnItsOwnAfterTheTimeline() {
        let model = OpeningModel()
        model.begin(now: start)

        XCTAssertFalse(model.frame(at: start.addingTimeInterval(4.8), reduced: false).isSettled)
        XCTAssertTrue(model.frame(at: start.addingTimeInterval(4.95), reduced: false).isSettled)
        model.finish()
        XCTAssertEqual(model.settleReason, .finished)
    }

    func testSettledLayersAreTheIdentity() {
        let model = OpeningModel(playsOnLaunch: false)

        for index in 0..<OpeningTimeline.layerCount {
            XCTAssertEqual(model.layer(index, at: start, reduced: false), OpeningTimeline.Layer(opacity: 1, xOffset: 0, blur: 0))
        }
    }

    func testBeforeItBeginsHomesLayersWaitAtTheirStart() {
        let model = OpeningModel()

        XCTAssertEqual(model.layer(0, at: start, reduced: false).opacity, 0)
        XCTAssertEqual(model.layer(0, at: start, reduced: false).xOffset, -22, accuracy: 0.0001)
        XCTAssertEqual(model.layer(1, at: start, reduced: false).xOffset, 19, accuracy: 0.0001)
    }

    func testHoldingFreezesTheOpeningAtATime() {
        let model = OpeningModel()
        model.hold(at: 3.5)

        let first = model.frame(at: start, reduced: false)
        let later = model.frame(at: start.addingTimeInterval(10), reduced: false)
        XCTAssertEqual(first, later)
        XCTAssertEqual(first, OpeningTimeline.frame(at: 3.5))
    }

    // MARK: Reduce Motion

    func testReduceMotionIsOnlyAShortFadeWithNoOpeningEffects() {
        XCTAssertEqual(OpeningModel.duration(reduced: true), 0.2)
        XCTAssertEqual(OpeningModel.duration(reduced: false), OpeningTimeline.settledAt)

        let model = OpeningModel()
        model.begin(now: start)
        let midFade = model.frame(at: start.addingTimeInterval(0.1), reduced: true)

        XCTAssertEqual(midFade.titleOpacity, 0)
        XCTAssertEqual(midFade.veilOpacity, 0)
        XCTAssertEqual(midFade.flareOpacity, 0)
        XCTAssertEqual(midFade.glassOpacity, 0)
        XCTAssertEqual(midFade.reflectionOpacity, 0)
        XCTAssertFalse(midFade.isSettled)
        for layer in midFade.layers {
            XCTAssertEqual(layer.opacity, 0.5, accuracy: 0.0001)
            XCTAssertEqual(layer.xOffset, 0)
            XCTAssertEqual(layer.blur, 0)
        }
        XCTAssertTrue(model.frame(at: start.addingTimeInterval(0.2), reduced: true).isSettled)
    }

    // MARK: the invitation waits

    func testTheInvitationSheetWaitsUntilTheOpeningSettles() {
        let opening = OpeningModel()
        opening.begin(now: start)
        let invitation = makeInvitation(opening: opening)

        invitation.evaluate(now: start)
        XCTAssertFalse(invitation.isPresented, "The sheet stays down while the opening plays")

        invitation.evaluate(now: start)
        XCTAssertFalse(invitation.isPresented)

        opening.finish()
        XCTAssertTrue(invitation.isPresented, "The held evaluation runs once the opening settles")
    }

    func testTheInvitationAppearsAfterATapSkipAndAfterANotificationSkip() {
        for skip in [{ (model: OpeningModel) in model.skip() }, { (model: OpeningModel) in model.skipForNotification() }] {
            let opening = OpeningModel()
            opening.begin(now: start)
            let invitation = makeInvitation(opening: opening)
            invitation.evaluate(now: start)
            XCTAssertFalse(invitation.isPresented)

            skip(opening)

            XCTAssertTrue(invitation.isPresented)
        }
    }

    func testTheInvitationIsUnaffectedWhenThereIsNoOpening() {
        let opening = OpeningModel(playsOnLaunch: false)
        let invitation = makeInvitation(opening: opening)

        invitation.evaluate(now: start)

        XCTAssertTrue(invitation.isPresented)
    }

    func testNothingIsHeldWhenNoInvitationWasWanted() {
        let opening = OpeningModel()
        opening.begin(now: start)
        let invitation = makeInvitation(opening: opening, status: .nothingOffered)

        invitation.evaluate(now: start)
        opening.skip()

        XCTAssertFalse(invitation.isPresented)
    }

    private func makeInvitation(opening: OpeningModel, status: TodaySessionStatus = .needsCalibration) -> AdaptiveInvitationModel {
        let invitation = AdaptiveInvitationModel(
            preferences: InMemoryPreferences(),
            provider: OpeningFakeProvider(status: status),
            router: AppRouter(),
            now: { [start] in start }
        )
        invitation.isOpeningActive = { [weak opening] in opening?.isActive ?? false }
        opening.onSettled = { [weak invitation] in invitation?.openingDidSettle() }
        return invitation
    }
}

@MainActor
private final class OpeningFakeProvider: TodaySessionHeroProviding {
    let statusValue: TodaySessionStatus
    var lastStartProblem: String?

    init(status: TodaySessionStatus) { statusValue = status }

    func status(asOf now: Date) -> TodaySessionStatus { statusValue }
    func displayName(of variant: VariantID) -> String { variant.rawValue }
    func start(asOf now: Date) -> TodaySessionLaunch? { nil }
}
