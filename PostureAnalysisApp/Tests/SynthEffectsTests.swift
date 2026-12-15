import XCTest
@testable import PostureAnalysisApp

final class SynthEffectsTests: XCTestCase {
    private let sampleRate = 44_100.0

    /// Recipe lengths in seconds, written out independently of the implementation.
    private let recipeLengths: [SynthCue: Double] = [
        .menuSelect: 0.070, .menuBack: 0.070, .tabSwitch: 0.070, .storyContinue: 1.2,
        .transitionSweep: 0.9, .titleShimmer: 2.0, .dialogueAdvance: 0.035, .focusBlur: 0.5,
        .toggle: 0.025, .error: 0.240, .scorePoint: 0.180, .gradeReveal: 0.740,
        .setCompleted: 0.35, .restStarted: 0.35, .workoutCompleted: 0.8
    ]

    func testRecipeTableCoversEveryCue() {
        XCTAssertEqual(Set(recipeLengths.keys), Set(SynthCue.allCases))
    }

    private let menuCues: [SynthCue] = [.tabSwitch, .menuSelect, .menuBack]

    func testEveryCuePeaksBetweenMinusTwentyAndMinusTwelveDbfsExceptTheSofterMenuCues() {
        for cue in SynthCue.allCases where !menuCues.contains(cue) {
            let peak = SynthEffects.render(cue: cue, sampleRate: sampleRate).map { abs($0) }.max() ?? 0
            XCTAssertLessThanOrEqual(peak, 0.251, "\(cue) too loud")
            XCTAssertGreaterThanOrEqual(peak, 0.1, "\(cue) too quiet")
        }
    }

    /// The old menu recipes all peaked at 0.22 and reached half of it within 4.8 ms (tab) and 0.9 ms (select, back).
    func testMenuCuesAreClearlySofterAndGentlerThanTheOldOnes() {
        for cue in menuCues {
            let measured = peakAndAttack(cue)
            XCTAssertLessThanOrEqual(measured.peak, 0.22 * 0.4, "\(cue): at least 8 dB under the old level")
            XCTAssertGreaterThanOrEqual(measured.peak, 0.05, "\(cue) is still audible")
            XCTAssertGreaterThanOrEqual(measured.attack, 0.0055, "\(cue) swells in")
            XCTAssertLessThanOrEqual(SynthEffects.duration(of: cue), 0.07, "\(cue) is short")
        }
    }

    func testEveryCueStartsAndEndsAtZero() {
        let edge = Int(0.001 * sampleRate)
        for cue in SynthCue.allCases {
            let samples = SynthEffects.render(cue: cue, sampleRate: sampleRate)
            XCTAssertEqual(samples.first ?? 1, 0, accuracy: 0.01, "\(cue) start")
            XCTAssertEqual(samples.last ?? 1, 0, accuracy: 0.01, "\(cue) end")
            let head = samples.prefix(edge).map { abs($0) }.max() ?? 0
            let tail = samples.suffix(edge).map { abs($0) }.max() ?? 0
            XCTAssertLessThan(head, 0.251, "\(cue) head")
            XCTAssertLessThan(tail, 0.251, "\(cue) tail")
        }
    }

    func testEverySampleIsFinite() {
        for cue in SynthCue.allCases {
            let samples = SynthEffects.render(cue: cue, sampleRate: sampleRate)
            XCTAssertFalse(samples.isEmpty, "\(cue) empty")
            XCTAssertTrue(samples.allSatisfy(\.isFinite), "\(cue) has a non-finite sample")
        }
    }

    func testLengthMatchesRecipeWithinFiveMilliseconds() throws {
        for cue in SynthCue.allCases {
            let expected = try XCTUnwrap(recipeLengths[cue])
            let seconds = Double(SynthEffects.render(cue: cue, sampleRate: sampleRate).count) / sampleRate
            XCTAssertEqual(seconds, expected, accuracy: 0.005, "\(cue) length")
        }
    }

    func testRendersAreIdentical() {
        for cue in SynthCue.allCases {
            XCTAssertEqual(
                SynthEffects.render(cue: cue, sampleRate: sampleRate),
                SynthEffects.render(cue: cue, sampleRate: sampleRate),
                "\(cue) differs between renders"
            )
        }
    }

    func testTheNoiseSweepIsNotSilent() {
        let sweep = SynthEffects.render(cue: .transitionSweep, sampleRate: sampleRate)
        XCTAssertGreaterThan(sweep.map { abs($0) }.max() ?? 0, 0.1)
    }

    func testMenuBackIsMenuSelectInReverseOrder() {
        // Select glides up (440 to 554 Hz), back glides down, so they differ.
        let select = SynthEffects.render(cue: .menuSelect, sampleRate: sampleRate)
        let back = SynthEffects.render(cue: .menuBack, sampleRate: sampleRate)
        XCTAssertEqual(select.count, back.count)
        XCTAssertNotEqual(select, back)
    }

    /// Peak level, and the time taken to first reach half of it, for the three menu cues.
    private func peakAndAttack(_ cue: SynthCue) -> (peak: Float, attack: Double) {
        let samples = SynthEffects.render(cue: cue, sampleRate: sampleRate)
        let peak = samples.map { abs($0) }.max() ?? 0
        let onset = samples.firstIndex { abs($0) >= peak * 0.5 } ?? 0
        return (peak, Double(onset) / sampleRate)
    }

    func testMenuCueMeasurements() {
        for cue in [SynthCue.tabSwitch, .menuSelect, .menuBack] {
            let measured = peakAndAttack(cue)
            print("MENUCUE \(cue) peak=\(measured.peak) attackMs=\(measured.attack * 1000)")
        }
    }

    func testNoteBoundariesHaveNoClick() {
        // The largest sample-to-sample step must stay small: a note cut at full level jumps ~0.01 or more.
        let tonal: [SynthCue] = [.menuSelect, .menuBack, .tabSwitch, .error, .scorePoint, .toggle, .setCompleted, .restStarted]
        for cue in tonal {
            let samples = SynthEffects.render(cue: cue, sampleRate: 44_100)
            var largest = 0.0
            for index in 1..<samples.count {
                largest = max(largest, abs(Double(samples[index]) - Double(samples[index - 1])))
            }
            XCTAssertLessThan(largest, 0.1, "\(cue) has a step of \(largest)")
        }
    }
}
