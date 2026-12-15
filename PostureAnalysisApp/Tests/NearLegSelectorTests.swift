import XCTest
@testable import PostureAnalysisApp

final class NearLegSelectorTests: XCTestCase {
    func testPicksTheMoreConfidentCompleteLegAndReportsItsJoints() throws {
        var selector = NearLegSelector()
        let selected = try XCTUnwrap(selector.select(in: frame(left: 0.6, right: 0.9), minimumConfidence: 0.4))
        XCTAssertEqual(selected.side, .right)
        XCTAssertTrue(selected.switched)
        XCTAssertEqual(selected.leg, LegPoints(hip: CGPoint(x: 300, y: 100), knee: CGPoint(x: 300, y: 200),
                                               ankle: CGPoint(x: 300, y: 290)))
        XCTAssertEqual(selected.leg.thighLength, 100, accuracy: 0.001)
        XCTAssertEqual(selector.side, .right)
    }

    func testStaysWithTheCurrentLegUntilTheOtherIsClearlyMoreConfident() {
        var selector = NearLegSelector()
        XCTAssertEqual(selector.select(in: frame(left: 0.7, right: 0.5), minimumConfidence: 0.4)?.side, .left)

        let slightly = selector.select(in: frame(left: 0.7, right: 0.89), minimumConfidence: 0.4)
        XCTAssertEqual(slightly?.side, .left)
        XCTAssertEqual(slightly?.switched, false)

        for index in 1...2 {
            let clearly = selector.select(in: frame(left: 0.7, right: 0.91), minimumConfidence: 0.4)
            XCTAssertEqual(clearly?.side, .left, "frame \(index)")
            XCTAssertEqual(clearly?.switched, false, "frame \(index)")
        }
        let third = selector.select(in: frame(left: 0.7, right: 0.91), minimumConfidence: 0.4)
        XCTAssertEqual(third?.side, .right)
        XCTAssertEqual(third?.switched, true)
        XCTAssertEqual(selector.side, .right)
    }

    func testAnInterruptedRunOfClearerFramesStartsOver() {
        var selector = NearLegSelector()
        _ = selector.select(in: frame(left: 0.7, right: 0.5), minimumConfidence: 0.4)
        let clearer = frame(left: 0.5, right: 0.9)
        for interruption in [frame(left: 0.7, right: 0.5), frame(left: 0.3, right: 0.3)] {
            _ = selector.select(in: clearer, minimumConfidence: 0.4)
            _ = selector.select(in: clearer, minimumConfidence: 0.4)
            _ = selector.select(in: interruption, minimumConfidence: 0.4)
            _ = selector.select(in: clearer, minimumConfidence: 0.4)
            _ = selector.select(in: clearer, minimumConfidence: 0.4)
            XCTAssertEqual(selector.side, .left)
            _ = selector.select(in: frame(left: 0.7, right: 0.5), minimumConfidence: 0.4)
        }
    }

    func testAHiddenLegBorrowsTheOtherAndSwitchesOnlyOnTheThirdFrame() {
        var selector = NearLegSelector()
        _ = selector.select(in: frame(left: 0.9, right: 0.5), minimumConfidence: 0.4)
        let hidden = frame(left: 0.9, right: 0.5, hidden: [.leftAnkle])
        for index in 1...2 {
            let lent = selector.select(in: hidden, minimumConfidence: 0.4)
            XCTAssertEqual(lent?.side, .right, "frame \(index)")
            XCTAssertEqual(lent?.switched, false, "frame \(index)")
            XCTAssertEqual(selector.side, .left, "frame \(index)")
        }
        XCTAssertEqual(selector.select(in: hidden, minimumConfidence: 0.4)?.switched, true)
        XCTAssertEqual(selector.side, .right)
    }

    func testALegIsAsConfidentAsItsWeakestJoint() {
        var selector = NearLegSelector()
        let selected = selector.select(in: frame(left: 0.7, right: 0.95, rightAnkle: 0.5), minimumConfidence: 0.4)
        XCTAssertEqual(selected?.side, .left)
    }

    func testALegMissingAJointIsIgnored() {
        for joint in [LandmarkType.rightHip, .rightKnee, .rightAnkle] {
            var selector = NearLegSelector()
            let selected = selector.select(in: frame(left: 0.5, right: 0.9, hidden: [joint]), minimumConfidence: 0.4)
            XCTAssertEqual(selected?.side, .left, "\(joint)")
        }
    }

    func testNoCompleteLegSelectsNothingAndKeepsTheChosenSide() {
        var selector = NearLegSelector()
        _ = selector.select(in: frame(left: 0.9, right: 0.5), minimumConfidence: 0.4)
        XCTAssertNil(selector.select(in: frame(left: 0.3, right: 0.3), minimumConfidence: 0.4))
        XCTAssertEqual(selector.side, .left, "A brief occlusion keeps the leg.")
    }

    func testReleaseTakesTheMostConfidentLegAfresh() {
        var selector = NearLegSelector()
        _ = selector.select(in: frame(left: 0.9, right: 0.5), minimumConfidence: 0.4)
        selector.release()
        XCTAssertNil(selector.side)
        // Inside the switch margin, so only the release lets the right leg win.
        XCTAssertEqual(selector.select(in: frame(left: 0.8, right: 0.9), minimumConfidence: 0.4)?.side, .right)
    }

    /// Two upright legs, the left at x 100 and the right at x 300, each with one confidence.
    private func frame(left: Double, right: Double, rightAnkle: Double? = nil,
                       hidden: Set<LandmarkType> = []) -> PoseFrame {
        var landmarks: [LandmarkType: Landmark] = [:]
        for (side, x, confidence) in [(BodySide.left, CGFloat(100), left), (BodySide.right, CGFloat(300), right)] {
            for (joint, y) in [(side.hip, CGFloat(100)), (side.knee, CGFloat(200)), (side.ankle, CGFloat(290))]
            where !hidden.contains(joint) {
                let own = joint == .rightAnkle ? rightAnkle ?? confidence : confidence
                landmarks[joint] = Landmark(type: joint, normalizedLocation: .zero,
                                            imageLocation: CGPoint(x: x, y: y), confidence: own)
            }
        }
        return PoseFrame(pose: BodyPose(landmarks: landmarks, imageWidth: 1080, imageHeight: 1920), timestamp: 0)
    }
}
