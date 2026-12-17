import AVFoundation
import SwiftUI
import XCTest
@testable import PostureAnalysisApp

@MainActor
final class TapFeedbackTests: XCTestCase {
    private func look(_ size: TapSize, pressed: Bool = true, enabled: Bool = true,
                      reduceMotion: Bool = false) -> PressAppearance {
        PressAppearance.resolve(size: size, isPressed: pressed, isEnabled: enabled, reduceMotion: reduceMotion)
    }

    func testSmallerControlsShrinkMore() {
        XCTAssertEqual(look(.card).scale, 0.985)
        XCTAssertEqual(look(.control).scale, 0.97)
        XCTAssertEqual(look(.icon).scale, 0.94)
        XCTAssertEqual(look(.control).dim, Motion.pressDim)
    }

    func testReduceMotionDimsInsteadOfScaling() {
        for size in [TapSize.card, .control, .icon] {
            XCTAssertEqual(look(size, reduceMotion: true), PressAppearance(scale: 1, dim: Motion.reducedPressDim))
        }
    }

    func testDisabledAndReleasedStayAtRest() {
        XCTAssertEqual(look(.icon, enabled: false), .rest)
        XCTAssertEqual(look(.icon, enabled: false, reduceMotion: true), .rest)
        XCTAssertEqual(look(.icon, pressed: false), .rest)
    }

    func testTapPlaysTheCueBeforeTheAction() {
        var events: [String] = []
        TapButton<Text>.fire(cue: .menuBack, play: { events.append($0.rawValue) }, action: { events.append("action") })
        XCTAssertEqual(events, [SynthCue.menuBack.rawValue, "action"])
    }

    func testTapWithoutACueOnlyRunsTheAction() {
        var events: [String] = []
        TapButton<Text>.fire(cue: nil, play: { events.append($0.rawValue) }, action: { events.append("action") })
        XCTAssertEqual(events, ["action"])
    }

    /// `TapButton` already plays the menu cues, so a manual one beside it would sound twice.
    func testNoScreenPlaysAMenuCueByHand() throws {
        let app = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        var scanned = 0
        var offenders: [String] = []
        for folder in ["Features", "DesignSystem", "Views", "LandmarkEditing"] {
            let files = try XCTUnwrap(FileManager.default.enumerator(at: app.appendingPathComponent(folder),
                                                                    includingPropertiesForKeys: nil))
            for case let file as URL in files where file.pathExtension == "swift" {
                scanned += 1
                let source = try String(contentsOf: file, encoding: .utf8)
                if source.contains("playCue(.menuSelect") || source.contains("playCue(.menuBack") {
                    offenders.append(file.lastPathComponent)
                }
            }
        }
        XCTAssertGreaterThan(scanned, 50)
        XCTAssertEqual(offenders, [])
    }

    func testWorkoutTapsFollowEffectsSettingsAndStayQuietOverSpeech() {
        func gain(speaking: Bool = false, enabled: Bool = true, otherAudio: Bool = false) -> Float {
            WorkoutTapCuePlayer.gain(isCoachSpeaking: speaking, effectsEnabled: enabled, effectsVolume: 0.8,
                                     otherAudioPlaying: otherAudio)
        }
        XCTAssertEqual(gain(), 0.8)
        XCTAssertEqual(gain(speaking: true), 0)
        XCTAssertEqual(gain(enabled: false), 0)
        XCTAssertEqual(gain(otherAudio: true), 0.8 * AudioGate.otherAudioEffectsFactor)
    }

    func testWorkoutCueDataIsPlayableAudio() throws {
        let samples = SynthEffects.render(cue: .menuSelect, sampleRate: 44_100)
        let player = try AVAudioPlayer(data: WorkoutTapCuePlayer.wav(samples, sampleRate: 44_100))
        XCTAssertEqual(player.duration, Double(samples.count) / 44_100, accuracy: 0.001)
    }
}
