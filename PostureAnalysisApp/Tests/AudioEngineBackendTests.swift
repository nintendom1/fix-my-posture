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

    /// Until `condition` holds, for up to 3 s.
    private func wait(until condition: () -> Bool) async throws {
        let end = ContinuousClock.now + .seconds(3)
        while !condition(), ContinuousClock.now < end { try await Task.sleep(nanoseconds: 10_000_000) }
    }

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
        try await wait { (backend.debugEnvelope(.a) ?? 0) > 1 - 1e-6 }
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
        try await wait { (backend.debugEnvelope(.a) ?? 0) > 1 - 1e-6 }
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
        try await wait { (backend.debugEnvelope(.a) ?? 1) < 1e-6 }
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
        for _ in 0..<600 where !backend.debugHasDecoded("rom-hack") {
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

    // MARK: - #231: the caller never waits for the audio system

    /// Up to two minutes: decoding is slow while a CI Mac is busy, and the wait ends as soon as it is done.
    private func waitForEffects(_ backend: AudioEngineBackend) async throws {
        for _ in 0..<2_400 where !backend.debugHasEffect(.menuSelect) {
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        XCTAssertTrue(backend.debugHasEffect(.menuSelect))
    }

    func testPlayingAndStoppingReturnWhileTheAudioQueueIsHeld() async throws {
        let backend = try makeBackend()
        try XCTSkipUnless(backend.isRunning, "no output device")
        try await waitForEffects(backend)
        backend.debugFinishDecode(key: "loading", buffer: try silentBuffer())
        backend.startMusic(.start(key: "loading", node: .b, mode: .loop, offset: 0, fadeIn: 0, gainDb: -6),
                           userVolume: 0.6)
        XCTAssertTrue(backend.debugIsPlaying(.b))
        let performed = backend.debugPerformedCount

        let release = backend.debugHoldQueue(timeout: 2)
        let began = ProcessInfo.processInfo.systemUptime
        backend.play(.menuSelect, gain: 0.5)
        backend.startMusic(loopStart(fadeIn: 0), userVolume: 0.6)
        backend.fadeOutMusic(node: .b, duration: 0)
        let elapsed = ProcessInfo.processInfo.systemUptime - began
        let performedWhileHeld = backend.debugPerformedCount
        release()

        XCTAssertLessThan(elapsed, 0.2, "the caller waited for the audio queue")
        XCTAssertEqual(performedWhileHeld, performed, "nothing may run on the caller's thread")
        backend.debugDrain()
        XCTAssertEqual(backend.debugPlayedEffectCount, 1)
        XCTAssertTrue(backend.debugIsPlaying(.a))
        XCTAssertFalse(backend.debugIsPlaying(.b))
    }

    func testAMusicStartSupersededWhileQueuedDoesNotPlay() throws {
        let backend = try makeBackend()
        try XCTSkipUnless(backend.isRunning, "no output device")
        backend.debugFinishDecode(key: "loading", buffer: try silentBuffer())
        let release = backend.debugHoldQueue(timeout: 2)
        backend.startMusic(loopStart(fadeIn: 0), userVolume: 0.6)
        backend.fadeOutMusic(node: .a, duration: 0.5)
        release()
        XCTAssertFalse(backend.debugIsPlaying(.a))
    }

    func testAnEffectHeldTooLongIsDropped() async throws {
        let backend = try makeBackend()
        try XCTSkipUnless(backend.isRunning, "no output device")
        try await waitForEffects(backend)
        let release = backend.debugHoldQueue(timeout: 2)
        backend.play(.menuSelect, gain: 0.5)
        try await Task.sleep(nanoseconds: 400_000_000)
        release()
        backend.debugDrain()
        XCTAssertEqual(backend.debugPlayedEffectCount, 0)
        XCTAssertEqual(backend.debugDroppedEffectCount, 1)
    }

    func testAnEffectIsStaleOnlyAfterTheAllowedDelay() {
        XCTAssertFalse(AudioEngineBackend.isStaleEffect(requestedAt: 10, startingAt: 10.29))
        XCTAssertTrue(AudioEngineBackend.isStaleEffect(requestedAt: 10, startingAt: 10.31))
    }

    private func assertReturnsPromptly(_ name: String, _ call: () throws -> Void) rethrows {
        let began = ProcessInfo.processInfo.systemUptime
        try call()
        XCTAssertLessThan(ProcessInfo.processInfo.systemUptime - began, 0.2, "\(name) waited for the audio queue")
    }

    func testRebuildingWhileTheAudioQueueIsHeldReturnsAndEndsRunning() async throws {
        let backend = try makeBackend()
        try XCTSkipUnless(backend.isRunning, "no output device")
        try await waitForEffects(backend)

        let release = backend.debugHoldQueue(timeout: 2)
        assertReturnsPromptly("play") { backend.play(.menuSelect, gain: 0.5) }
        assertReturnsPromptly("stop") { backend.stop() }
        XCTAssertFalse(backend.isRunning)
        try assertReturnsPromptly("rebuild") { try backend.rebuild() }
        try assertReturnsPromptly("start") { try backend.start() }
        XCTAssertTrue(backend.isRunning, "a pending start reads as running")
        release()
        backend.debugDrain()

        XCTAssertTrue(backend.isRunning)
        XCTAssertTrue(backend.debugEngineIsRunning)
        backend.debugFinishDecode(key: "loading", buffer: try silentBuffer())
        backend.startMusic(loopStart(fadeIn: 0), userVolume: 0.6)
        XCTAssertTrue(backend.debugIsPlaying(.a), "the new graph plays")
        // The new graph's effects are rendered once it has started.
        try await waitForEffects(backend)
    }

    func testAStopQueuedBehindAPendingStartLeavesTheEngineStopped() throws {
        let backend = try makeBackend()
        try XCTSkipUnless(backend.isRunning, "no output device")

        let release = backend.debugHoldQueue(timeout: 2)
        try assertReturnsPromptly("start") { try backend.start() }
        assertReturnsPromptly("stop") { backend.stop() }
        release()
        backend.debugDrain()

        XCTAssertFalse(backend.isRunning)
        XCTAssertFalse(backend.debugEngineIsRunning)
    }

    // MARK: - Dropped playback is reported

    private func expectLoss(_ backend: AudioEngineBackend) -> XCTestExpectation {
        let lost = expectation(description: "playback reported lost")
        lost.assertForOverFulfill = false
        backend.onPlaybackLost = { lost.fulfill() }
        return lost
    }

    func testALoopDroppedOnAStoppedEngineIsReported() async throws {
        let backend = try makeBackend()
        try XCTSkipUnless(backend.isRunning, "no output device")
        backend.debugFinishDecode(key: "loading", buffer: try silentBuffer())
        let lost = expectLoss(backend)
        backend.debugStopEngine()
        backend.startMusic(loopStart(fadeIn: 0), userVolume: 0.6)
        await fulfillment(of: [lost], timeout: 2)
        XCTAssertFalse(backend.isRunning)
    }

    func testAStreamDroppedOnAStoppedEngineIsReported() async throws {
        let backend = try makeBackend()
        try XCTSkipUnless(backend.isRunning, "no output device")
        let lost = expectLoss(backend)
        backend.debugStopEngine()
        backend.startMusic(.start(key: "sparkling-twilight", node: .a, mode: .stream, offset: 0, fadeIn: 0,
                                  gainDb: -6), userVolume: 0.6)
        await fulfillment(of: [lost], timeout: 2)
    }

    func testAStreamThatCannotBeOpenedIsReported() async throws {
        let map = try AudioTestMap.load()
        let track = try XCTUnwrap(map.tracks["sparkling-twilight"])
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let music = root.appendingPathComponent("Music")
        try FileManager.default.createDirectory(at: music, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data("not audio".utf8).write(to: music.appendingPathComponent(track.file))
        let backend = AudioEngineBackend(map: map, bundle: try XCTUnwrap(Bundle(url: root)))
        try? backend.start()
        try XCTSkipUnless(backend.isRunning, "no output device")
        let lost = expectLoss(backend)
        backend.startMusic(.start(key: "sparkling-twilight", node: .a, mode: .stream, offset: 0, fadeIn: 0,
                                  gainDb: -6), userVolume: 0.6)
        await fulfillment(of: [lost], timeout: 2)
    }

    func testAnEffectDroppedOnAStoppedEngineIsReported() async throws {
        let backend = try makeBackend()
        try XCTSkipUnless(backend.isRunning, "no output device")
        try await waitForEffects(backend)
        let lost = expectLoss(backend)
        backend.debugStopEngine()
        backend.play(.menuSelect, gain: 0.5)
        await fulfillment(of: [lost], timeout: 2)
    }

    func testAnIntentionalStopReportsNothing() async throws {
        let backend = try makeBackend()
        try XCTSkipUnless(backend.isRunning, "no output device")
        backend.debugFinishDecode(key: "loading", buffer: try silentBuffer())
        var reports = 0
        backend.onPlaybackLost = { reports += 1 }
        let release = backend.debugHoldQueue(timeout: 2)
        backend.startMusic(loopStart(fadeIn: 0), userVolume: 0.6)
        backend.stop()
        release()
        backend.debugDrain()
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(reports, 0)
    }
}
