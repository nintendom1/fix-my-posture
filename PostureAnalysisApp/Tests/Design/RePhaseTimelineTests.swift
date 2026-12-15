import XCTest
@testable import PostureAnalysisApp

final class RePhaseTimelineTests: XCTestCase {
    private let acc = 0.0001

    // MARK: Opening

    func testOpeningTitleFadesInAndOut() {
        XCTAssertEqual(OpeningTimeline.frame(at: -1).titleOpacity, 0, accuracy: acc)
        XCTAssertEqual(OpeningTimeline.frame(at: 0.08).titleOpacity, 0, accuracy: acc)
        // Midpoint of 0.08...1.5 eases to 1 - 0.5^3.
        XCTAssertEqual(OpeningTimeline.frame(at: 0.79).titleOpacity, 0.875, accuracy: acc)
        XCTAssertEqual(OpeningTimeline.frame(at: 1.5).titleOpacity, 1, accuracy: acc)
        XCTAssertEqual(OpeningTimeline.frame(at: 3.0).titleOpacity, 1, accuracy: acc)
        XCTAssertEqual(OpeningTimeline.frame(at: 3.3).titleOpacity, 0.125, accuracy: acc)
        XCTAssertEqual(OpeningTimeline.frame(at: 3.6).titleOpacity, 0, accuracy: acc)
        XCTAssertEqual(OpeningTimeline.frame(at: 99).titleOpacity, 0, accuracy: acc)
    }

    func testOpeningVeilClearsLinearly() {
        XCTAssertEqual(OpeningTimeline.frame(at: 0).veilOpacity, 1, accuracy: acc)
        XCTAssertEqual(OpeningTimeline.frame(at: 3.0).veilOpacity, 1, accuracy: acc)
        XCTAssertEqual(OpeningTimeline.frame(at: 3.575).veilOpacity, 0.5, accuracy: acc)
        XCTAssertEqual(OpeningTimeline.frame(at: 4.15).veilOpacity, 0, accuracy: acc)
        XCTAssertEqual(OpeningTimeline.frame(at: 10).veilOpacity, 0, accuracy: acc)
    }

    func testOpeningLayersStaggerAndAlternateSides() {
        let before = OpeningTimeline.frame(at: 0)
        XCTAssertEqual(before.layers.count, 7)
        XCTAssertEqual(before.layers[0].xOffset, -22, accuracy: acc)
        XCTAssertEqual(before.layers[1].xOffset, 19, accuracy: acc)
        XCTAssertEqual(before.layers[0].blur, 5, accuracy: acc)
        XCTAssertEqual(before.layers[0].opacity, 0, accuracy: acc)

        for index in 0..<7 {
            let start = 3.08 + 0.085 * Double(index)
            let from = index % 2 == 0 ? -22.0 : 19.0
            let atStart = OpeningTimeline.frame(at: start).layers[index]
            XCTAssertEqual(atStart.opacity, 0, accuracy: acc)
            XCTAssertEqual(atStart.xOffset, from, accuracy: acc)
            let middle = OpeningTimeline.frame(at: start + 0.435).layers[index]
            XCTAssertEqual(middle.opacity, 0.875, accuracy: acc)
            XCTAssertEqual(middle.xOffset, from * 0.125, accuracy: acc)
            XCTAssertEqual(middle.blur, 5 * 0.125, accuracy: acc)
            let end = OpeningTimeline.frame(at: start + 0.87).layers[index]
            XCTAssertEqual(end.opacity, 1, accuracy: acc)
            XCTAssertEqual(end.xOffset, 0, accuracy: acc)
            XCTAssertEqual(end.blur, 0, accuracy: acc)
        }
    }

    func testOpeningReflectionGlassAndFlarePeaks() {
        XCTAssertEqual(OpeningTimeline.frame(at: 3.26).reflectionOpacity, 0, accuracy: acc)
        XCTAssertEqual(OpeningTimeline.frame(at: 3.82).reflectionOpacity, 1, accuracy: acc)
        XCTAssertEqual(OpeningTimeline.frame(at: 4.52).reflectionOpacity, 0, accuracy: acc)
        XCTAssertEqual(OpeningTimeline.frame(at: 3.1).glassOpacity, 0, accuracy: acc)
        XCTAssertEqual(OpeningTimeline.frame(at: 3.5).glassOpacity, 0.55, accuracy: acc)
        XCTAssertEqual(OpeningTimeline.frame(at: 4.15).glassOpacity, 0, accuracy: acc)
        XCTAssertEqual(OpeningTimeline.frame(at: 3.35).flareOpacity, 0, accuracy: acc)
        XCTAssertEqual(OpeningTimeline.frame(at: 4.02).flareOpacity, 0.8, accuracy: acc)
        XCTAssertEqual(OpeningTimeline.frame(at: 4.95).flareOpacity, 0, accuracy: acc)
    }

    func testOpeningSettlesAt4Point9AndStaysClamped() {
        XCTAssertFalse(OpeningTimeline.frame(at: 4.89).isSettled)
        XCTAssertTrue(OpeningTimeline.frame(at: 4.9).isSettled)
        let late = OpeningTimeline.frame(at: 1000)
        XCTAssertEqual(late.layers.map(\.opacity), Array(repeating: 1, count: 7))
        XCTAssertEqual(late.flareOpacity, 0, accuracy: acc)
        XCTAssertEqual(OpeningTimeline.frame(at: -50), OpeningTimeline.frame(at: 0))
    }

    func testOpeningLayerOpacityNeverDecreases() {
        var previous = Array(repeating: 0.0, count: 7)
        for step in 0...600 {
            let frame = OpeningTimeline.frame(at: Double(step) / 100)
            for index in 0..<7 {
                XCTAssertGreaterThanOrEqual(frame.layers[index].opacity, previous[index])
                XCTAssertTrue((0...1).contains(frame.layers[index].opacity))
                previous[index] = frame.layers[index].opacity
            }
        }
    }

    func testOpeningReducedIsASingleShortFade() {
        let start = OpeningTimeline.frame(at: 0, reduced: true)
        XCTAssertEqual(start.layers.map(\.opacity), Array(repeating: 0, count: 7))
        let middle = OpeningTimeline.frame(at: 0.1, reduced: true)
        XCTAssertEqual(middle.layers[0].opacity, 0.5, accuracy: acc)
        XCTAssertEqual(middle.layers[0].xOffset, 0)
        XCTAssertEqual(middle.layers[0].blur, 0)
        let end = OpeningTimeline.frame(at: 0.2, reduced: true)
        XCTAssertEqual(end.layers[3].opacity, 1, accuracy: acc)
        XCTAssertTrue(end.isSettled)
        for t in [0.0, 0.1, 0.2, 3.8, 5] {
            let frame = OpeningTimeline.frame(at: t, reduced: true)
            XCTAssertEqual(frame.flareOpacity, 0)
            XCTAssertEqual(frame.veilOpacity, 0)
            XCTAssertEqual(frame.glassOpacity, 0)
            XCTAssertEqual(frame.reflectionOpacity, 0)
            XCTAssertEqual(frame.titleOpacity, 0)
        }
    }

    // MARK: Story transition

    func testStoryHomeDissolve() {
        XCTAssertEqual(StoryTransitionTimeline.frame(at: -1).homeOpacity, 1, accuracy: acc)
        let start = StoryTransitionTimeline.frame(at: 0.08)
        XCTAssertEqual(start.homeOpacity, 1, accuracy: acc)
        XCTAssertEqual(start.homeBlur, 0, accuracy: acc)
        let middle = StoryTransitionTimeline.frame(at: 0.455)
        XCTAssertEqual(middle.homeOpacity, 0.125, accuracy: acc)
        XCTAssertEqual(middle.homeBlur, 8.75, accuracy: acc)
        XCTAssertEqual(middle.homeXOffset, -14, accuracy: acc)
        let end = StoryTransitionTimeline.frame(at: 0.83)
        XCTAssertEqual(end.homeOpacity, 0, accuracy: acc)
        XCTAssertEqual(end.homeBlur, 10, accuracy: acc)
        XCTAssertEqual(end.homeXOffset, -16, accuracy: acc)
    }

    func testStoryVeilInThenOut() {
        XCTAssertEqual(StoryTransitionTimeline.frame(at: 0.20).veilOpacity, 0, accuracy: acc)
        XCTAssertEqual(StoryTransitionTimeline.frame(at: 0.49).veilOpacity, 0.5, accuracy: acc)
        XCTAssertEqual(StoryTransitionTimeline.frame(at: 0.78).veilOpacity, 1, accuracy: acc)
        XCTAssertEqual(StoryTransitionTimeline.frame(at: 0.88).veilOpacity, 1, accuracy: acc)
        XCTAssertEqual(StoryTransitionTimeline.frame(at: 1.17).veilOpacity, 0.5, accuracy: acc)
        XCTAssertEqual(StoryTransitionTimeline.frame(at: 1.46).veilOpacity, 0, accuracy: acc)
    }

    func testStoryGymFocus() {
        let start = StoryTransitionTimeline.frame(at: 0.88)
        XCTAssertEqual(start.gymOpacity, 0, accuracy: acc)
        XCTAssertEqual(start.gymBlur, 7, accuracy: acc)
        XCTAssertEqual(start.gymScale, 1.025, accuracy: acc)
        let middle = StoryTransitionTimeline.frame(at: 1.38)
        XCTAssertEqual(middle.gymOpacity, 0.875, accuracy: acc)
        XCTAssertEqual(middle.gymBlur, 0.875, accuracy: acc)
        let end = StoryTransitionTimeline.frame(at: 1.88)
        XCTAssertEqual(end.gymOpacity, 1, accuracy: acc)
        XCTAssertEqual(end.gymBlur, 0, accuracy: acc)
        XCTAssertEqual(end.gymScale, 1, accuracy: acc)
    }

    func testStoryCompanionAndDialogue() {
        let companionStart = StoryTransitionTimeline.frame(at: 0.96)
        XCTAssertEqual(companionStart.companionOpacity, 0, accuracy: acc)
        XCTAssertEqual(companionStart.companionXOffset, 15, accuracy: acc)
        let companionMiddle = StoryTransitionTimeline.frame(at: 1.34)
        XCTAssertEqual(companionMiddle.companionOpacity, 0.875, accuracy: acc)
        XCTAssertEqual(companionMiddle.companionXOffset, 15 * 0.125, accuracy: acc)
        XCTAssertEqual(StoryTransitionTimeline.frame(at: 1.72).companionXOffset, 0, accuracy: acc)

        let dialogueStart = StoryTransitionTimeline.frame(at: 1.28)
        XCTAssertEqual(dialogueStart.dialogueOpacity, 0, accuracy: acc)
        XCTAssertEqual(dialogueStart.dialogueYOffset, 17, accuracy: acc)
        let dialogueMiddle = StoryTransitionTimeline.frame(at: 1.66)
        XCTAssertEqual(dialogueMiddle.dialogueOpacity, 0.875, accuracy: acc)
        XCTAssertEqual(dialogueMiddle.dialogueYOffset, 17 * 0.125, accuracy: acc)
        XCTAssertEqual(StoryTransitionTimeline.frame(at: 2.04).dialogueOpacity, 1, accuracy: acc)
    }

    func testStoryFlareAndReady() {
        XCTAssertEqual(StoryTransitionTimeline.frame(at: 0.18).flareOpacity, 0, accuracy: acc)
        XCTAssertEqual(StoryTransitionTimeline.frame(at: 0.74).flareOpacity, 0.95, accuracy: acc)
        XCTAssertEqual(StoryTransitionTimeline.frame(at: 1.61).flareOpacity, 0.45, accuracy: acc)
        XCTAssertEqual(StoryTransitionTimeline.frame(at: 2.76).flareOpacity, 0, accuracy: acc)
        XCTAssertFalse(StoryTransitionTimeline.frame(at: 2.75).isReady)
        XCTAssertTrue(StoryTransitionTimeline.frame(at: 2.76).isReady)
    }

    func testStoryReflectionAndGlassSweeps() {
        let f = StoryTransitionTimeline.self
        XCTAssertEqual(f.frame(at: 0.04).reflectionOpacity, 0, accuracy: acc)
        XCTAssertEqual(f.frame(at: 0.52).reflectionOpacity, 1, accuracy: acc)
        XCTAssertEqual(f.frame(at: 1.18).reflectionOpacity, 0, accuracy: acc)
        XCTAssertEqual(f.frame(at: 1.24).reflectionOpacity, 0, accuracy: acc)
        XCTAssertEqual(f.frame(at: 1.61).reflectionOpacity, 1, accuracy: acc)
        XCTAssertEqual(f.frame(at: 2.31).reflectionOpacity, 0, accuracy: acc)
        XCTAssertEqual(f.frame(at: 0).reflectionTravel, -95, accuracy: acc)
        XCTAssertEqual(f.frame(at: 1.21).reflectionTravel, -95, accuracy: acc)
        XCTAssertEqual(f.frame(at: 2.41).reflectionTravel, 95, accuracy: acc)
        XCTAssertEqual(f.frame(at: 0.605).reflectionTravel, 0, accuracy: acc)
        XCTAssertEqual(f.frame(at: 0.08).glassOpacity, 0, accuracy: acc)
        XCTAssertEqual(f.frame(at: 0.51).glassOpacity, 0.9, accuracy: acc)
        XCTAssertEqual(f.frame(at: 1.18).glassOpacity, 0, accuracy: acc)
        XCTAssertEqual(f.frame(at: 0).glassTravel, 100, accuracy: acc)
        XCTAssertEqual(f.frame(at: 0.58).glassTravel, 0, accuracy: acc)
        XCTAssertEqual(f.frame(at: 1.16).glassTravel, -100, accuracy: acc)
        for t in [0.0, 0.52, 0.51, 1.61, 3.0] {
            let reduced = f.frame(at: t, reduced: true)
            XCTAssertEqual(reduced.reflectionOpacity, 0)
            XCTAssertEqual(reduced.reflectionTravel, 0)
            XCTAssertEqual(reduced.glassOpacity, 0)
            XCTAssertEqual(reduced.glassTravel, 0)
        }
    }

    func testStoryClampsOutsideTheTimeline() {
        XCTAssertEqual(StoryTransitionTimeline.frame(at: -5), StoryTransitionTimeline.frame(at: 0))
        XCTAssertEqual(StoryTransitionTimeline.frame(at: 500), StoryTransitionTimeline.frame(at: 50))
        let late = StoryTransitionTimeline.frame(at: 500)
        XCTAssertEqual(late.homeOpacity, 0)
        XCTAssertEqual(late.gymOpacity, 1)
        XCTAssertEqual(late.dialogueOpacity, 1)
    }

    func testStoryProgressIsMonotonic() {
        var previousHome = 1.0, previousGym = 0.0, previousDialogue = 0.0, previousCompanion = 0.0
        for step in 0...400 {
            let frame = StoryTransitionTimeline.frame(at: Double(step) / 100)
            XCTAssertLessThanOrEqual(frame.homeOpacity, previousHome)
            XCTAssertGreaterThanOrEqual(frame.gymOpacity, previousGym)
            XCTAssertGreaterThanOrEqual(frame.dialogueOpacity, previousDialogue)
            XCTAssertGreaterThanOrEqual(frame.companionOpacity, previousCompanion)
            previousHome = frame.homeOpacity
            previousGym = frame.gymOpacity
            previousDialogue = frame.dialogueOpacity
            previousCompanion = frame.companionOpacity
        }
    }

    func testStoryReducedIsASingleShortFade() {
        let middle = StoryTransitionTimeline.frame(at: 0.1, reduced: true)
        XCTAssertEqual(middle.homeOpacity, 0.5, accuracy: acc)
        XCTAssertEqual(middle.gymOpacity, 0.5, accuracy: acc)
        XCTAssertEqual(middle.homeBlur, 0)
        XCTAssertEqual(middle.gymBlur, 0)
        XCTAssertEqual(middle.gymScale, 1)
        XCTAssertEqual(middle.companionXOffset, 0)
        XCTAssertEqual(middle.dialogueYOffset, 0)
        XCTAssertEqual(middle.homeXOffset, 0)
        for t in [0.0, 0.1, 0.18, 0.74, 1.61] {
            let frame = StoryTransitionTimeline.frame(at: t, reduced: true)
            XCTAssertEqual(frame.flareOpacity, 0)
            XCTAssertEqual(frame.veilOpacity, 0)
        }
        let end = StoryTransitionTimeline.frame(at: 0.2, reduced: true)
        XCTAssertEqual(end.homeOpacity, 0, accuracy: acc)
        XCTAssertEqual(end.dialogueOpacity, 1, accuracy: acc)
        XCTAssertTrue(end.isReady)
    }
}
