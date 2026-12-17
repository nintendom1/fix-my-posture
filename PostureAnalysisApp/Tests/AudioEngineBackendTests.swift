import AVFoundation
import XCTest
@testable import PostureAnalysisApp

/// The real backend's bookkeeping: fade envelopes and decode waiters. These need no audio hardware; where a running
/// engine would add a check, the test makes it only when the engine did start.
@MainActor
final class AudioEngineBackendTests: XCTestCase {
    private func makeBackend() throws -> AudioEngineBackend {
        let backend = AudioEngineBackend(map: try AudioTestMap.load())
        try? backend.start()   // builds the graph even if the simulator has no output device
        return backend
    }

    private func loopStart(fadeIn: Double) -> MusicScheduler.Action {
        .start(key: "loading", node: .a, mode: .loop, offset: 0, fadeIn: fadeIn, gainDb: -6)
    }

    private let base = Float(pow(10, -6.0 / 20))

    // MARK: - F7: fade envelopes

    func testStartingMusicDoesNotLetAVolumeUpdateOverwriteTheFadeIn() throws {
        let backend = try makeBackend()
        backend.debugMarkDecoding("loading")
        backend.startMusic(loopStart(fadeIn: 0.8), userVolume: 0.5)
        XCTAssertEqual(try XCTUnwrap(backend.debugEnvelope(.a)), 0)
        // The director pushes the volume right after a start; the fade-in must stay at its start, not jump to full.
        backend.setMusicVolume(0.5)
        XCTAssertEqual(try XCTUnwrap(backend.debugNodeVolume(.a)), 0, accuracy: 1e-6)
    }

    func testTheFadeInRunsToTheUserVolume() async throws {
        let backend = try makeBackend()
        backend.debugMarkDecoding("loading")
        backend.startMusic(loopStart(fadeIn: 0.3), userVolume: 0.5)
        try await Task.sleep(nanoseconds: 700_000_000)
        XCTAssertEqual(try XCTUnwrap(backend.debugEnvelope(.a)), 1, accuracy: 1e-6)
        XCTAssertEqual(try XCTUnwrap(backend.debugNodeVolume(.a)), base * 0.5, accuracy: 1e-5)
    }

    func testASliderChangeDuringAFadeIsKeptAndTheFadeFinishesAtTheNewVolume() async throws {
        let backend = try makeBackend()
        backend.debugMarkDecoding("loading")
        backend.startMusic(loopStart(fadeIn: 0.6), userVolume: 0.8)
        try await Task.sleep(nanoseconds: 300_000_000)
        backend.setMusicVolume(0.25)
        let envelope = try XCTUnwrap(backend.debugEnvelope(.a))
        XCTAssertGreaterThan(envelope, 0)
        XCTAssertLessThan(envelope, 1)
        XCTAssertEqual(try XCTUnwrap(backend.debugNodeVolume(.a)), base * 0.25 * envelope, accuracy: 1e-5)
        try await Task.sleep(nanoseconds: 800_000_000)
        XCTAssertEqual(try XCTUnwrap(backend.debugNodeVolume(.a)), base * 0.25, accuracy: 1e-5,
                       "the ramp must not restore the old 0.8 target")
    }

    func testASliderChangeDuringAFadeOutKeepsFadingFromTheEnvelope() async throws {
        let backend = try makeBackend()
        backend.debugMarkDecoding("loading")
        backend.startMusic(loopStart(fadeIn: 0), userVolume: 0.8)
        XCTAssertEqual(try XCTUnwrap(backend.debugEnvelope(.a)), 1)
        backend.fadeOutMusic(node: .a, duration: 0.6)
        try await Task.sleep(nanoseconds: 300_000_000)
        backend.setMusicVolume(0.4)
        let envelope = try XCTUnwrap(backend.debugEnvelope(.a))
        XCTAssertLessThan(envelope, 1)
        XCTAssertEqual(try XCTUnwrap(backend.debugNodeVolume(.a)), base * 0.4 * envelope, accuracy: 1e-5)
        try await Task.sleep(nanoseconds: 800_000_000)
        XCTAssertEqual(try XCTUnwrap(backend.debugEnvelope(.a)), 0, accuracy: 1e-6)
        XCTAssertEqual(try XCTUnwrap(backend.debugNodeVolume(.a)), 0, accuracy: 1e-6)
    }

    func testTheFadeCurveKeepsEqualPower() {
        let fadeIn = AudioEngineBackend.fadeEnvelope(from: 0, to: 1, progress: 0.5)
        let fadeOut = AudioEngineBackend.fadeEnvelope(from: 1, to: 0, progress: 0.5)
        XCTAssertEqual(fadeIn, 0.707, accuracy: 0.001)
        XCTAssertEqual(1 - fadeOut, 0.293, accuracy: 0.001, "halfway out it has only fallen this far")
        XCTAssertEqual(fadeIn * fadeIn + fadeOut * fadeOut, 1, accuracy: 0.001, "equal power")
        XCTAssertEqual(AudioEngineBackend.fadeEnvelope(from: 0.4, to: 1, progress: 0), 0.4, accuracy: 1e-6)
        XCTAssertEqual(AudioEngineBackend.fadeEnvelope(from: 0.4, to: 1, progress: 1), 1, accuracy: 1e-6)
        XCTAssertEqual(AudioEngineBackend.fadeEnvelope(from: 0.4, to: 0, progress: 1), 0, accuracy: 1e-6)
    }

    // MARK: - Preload

    func testPreloadDecodesWithoutPlaying() async throws {
        let backend = try makeBackend()
        backend.preload(keys: ["try-to-rebuild", "rom-hack"])
        for _ in 0..<100 where !backend.debugHasDecoded("rom-hack") {
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        XCTAssertTrue(backend.debugHasDecoded("try-to-rebuild"))
        XCTAssertTrue(backend.debugHasDecoded("rom-hack"))
        XCTAssertFalse(backend.debugIsPlaying(.a))
        XCTAssertFalse(backend.debugIsPlaying(.b))
    }

    // MARK: - F3: a second request during a decode

    private func silentBuffer() throws -> AVAudioPCMBuffer {
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2))
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4_410))
        buffer.frameLength = 4_410
        return buffer
    }

    func testARequestMadeWhileTheTrackIsDecodingPlaysWhenTheDecodeFinishes() throws {
        let backend = try makeBackend()
        backend.debugMarkDecoding("loading")                       // the first request's decode is in flight
        backend.startMusic(loopStart(fadeIn: 0.8), userVolume: 0.6)
        let first = backend.debugCurrentGeneration(.a)
        // Music is muted and unmuted (or the engine rebuilt): a new request for the same track on the same node.
        backend.startMusic(loopStart(fadeIn: 0.8), userVolume: 0.6)
        let second = backend.debugCurrentGeneration(.a)
        XCTAssertGreaterThan(second, first)
        XCTAssertEqual(backend.debugWaitingGeneration(.a), second, "the newest request is the one kept")

        backend.debugFinishDecode(key: "loading", buffer: try silentBuffer())
        XCTAssertNil(backend.debugWaitingGeneration(.a), "the waiting request was consumed")
        if backend.isRunning {
            XCTAssertTrue(backend.debugIsPlaying(.a), "the current generation must start, not stay silent")
        }
    }

    func testARequestSupersededByAFadeDoesNotPlayWhenTheDecodeFinishes() throws {
        let backend = try makeBackend()
        backend.debugMarkDecoding("loading")
        backend.startMusic(loopStart(fadeIn: 0.8), userVolume: 0.6)
        backend.fadeOutMusic(node: .a, duration: 0)
        backend.debugFinishDecode(key: "loading", buffer: try silentBuffer())
        XCTAssertFalse(backend.debugIsPlaying(.a))
    }

    func testStoppingTheEngineForgetsWaitingRequests() throws {
        let backend = try makeBackend()
        backend.debugMarkDecoding("loading")
        backend.startMusic(loopStart(fadeIn: 0.8), userVolume: 0.6)
        backend.stop()
        XCTAssertNil(backend.debugWaitingGeneration(.a))
    }
}
