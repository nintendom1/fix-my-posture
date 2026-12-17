import AVFoundation
import Foundation

/// The real engine: two music nodes, six effect nodes, one mixer. Device behavior (route changes, interruptions,
/// the silent switch) is verified on a phone; the decisions around it are tested through `AudioDirector`.
@MainActor
final class AudioEngineBackend: AudioBackend {
    static let effectVoiceCount = 6

    var onNeedsRebuild: (() -> Void)?
    var onError: ((String) -> Void)?
    var onFanfareFinished: (() -> Void)?
    var onFanfareStarted: (() -> Void)?

    private let bundle: Bundle
    private let map: MusicMap?
    private var engine = AVAudioEngine()
    private var musicNodes: [AVAudioPlayerNode] = []
    private var effectNodes: [AVAudioPlayerNode] = []
    private var configurationObserver: NSObjectProtocol?

    private var userMusicVolume: Float = 0.6
    private var effectsGain: Float = 0.6
    /// Linear track gain per music node, so a volume change reaches the playing node.
    private var nodeBaseGain: [MusicNode: Float] = [:]
    /// Bumped on every start or fade, so a late fade or decode finishing for an older playback does nothing.
    private var nodeGeneration: [MusicNode: Int] = [:]
    private var rampTasks: [MusicNode: Task<Void, Never>] = [:]
    /// Each node's fade envelope, 0...1. The node's volume is always base gain times user volume times envelope, so a
    /// slider change during a fade keeps the fade and a fade never overwrites the slider.
    private var nodeEnvelope: [MusicNode: Float] = [:]

    private var loopBuffers: [String: AVAudioPCMBuffer] = [:]
    private var decoding: Set<String> = []
    /// The newest request per node that is waiting for its track to decode. Only the latest generation plays.
    private var waitingForDecode: [MusicNode: DecodeWaiter] = [:]

    private struct DecodeWaiter {
        let key: String
        let generation: Int
        let offset: Double
        let plays: Int?
    }

    private var effectBuffers: [SynthCue: AVAudioPCMBuffer] = [:]
    private var effectFormat: AVAudioFormat?
    private var isRenderingEffects = false
    private var effectStartedAt: [Date] = Array(repeating: .distantPast, count: AudioEngineBackend.effectVoiceCount)
    private var effectEndsAt: [Date] = Array(repeating: .distantPast, count: AudioEngineBackend.effectVoiceCount)

    init(map: MusicMap?, bundle: Bundle = .main) {
        self.map = map
        self.bundle = bundle
    }

    deinit {
        if let configurationObserver { NotificationCenter.default.removeObserver(configurationObserver) }
    }

    var isRunning: Bool { engine.isRunning }

    // MARK: - Engine

    func start() throws {
        if musicNodes.isEmpty { buildGraph() }
        if !engine.isRunning {
            engine.prepare()
            try engine.start()
        }
        renderEffectsIfNeeded()
    }

    func rebuild() throws {
        tearDown()
        buildGraph()
        engine.prepare()
        try engine.start()
        renderEffectsIfNeeded()
    }

    func stop() {
        rampTasks.values.forEach { $0.cancel() }
        rampTasks = [:]
        nodeEnvelope = [:]
        waitingForDecode = [:]
        // Anything still decoding or about to report completion belongs to a playback that no longer exists.
        for node in MusicNode.allCases { _ = bumpGeneration(node) }
        for node in musicNodes + effectNodes { node.stop() }
        engine.stop()
    }

    private func tearDown() {
        stop()
        if let configurationObserver { NotificationCenter.default.removeObserver(configurationObserver) }
        configurationObserver = nil
        musicNodes = []
        effectNodes = []
        effectBuffers = [:]
        effectFormat = nil
        engine = AVAudioEngine()
    }

    private func buildGraph() {
        let mixer = engine.mainMixerNode
        musicNodes = (0..<MusicNode.allCases.count).map { _ in AVAudioPlayerNode() }
        effectNodes = (0..<Self.effectVoiceCount).map { _ in AVAudioPlayerNode() }
        let sampleRate = Self.outputSampleRate(engine)
        let mono = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)
        let stereo = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)
        effectFormat = mono
        for node in musicNodes {
            engine.attach(node)
            engine.connect(node, to: mixer, format: stereo)
        }
        for node in effectNodes {
            engine.attach(node)
            engine.connect(node, to: mixer, format: mono)
        }
        configurationObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.onNeedsRebuild?() }
        }
    }

    private static func outputSampleRate(_ engine: AVAudioEngine) -> Double {
        let rate = engine.outputNode.outputFormat(forBus: 0).sampleRate
        return rate > 0 ? rate : 44_100
    }

    // MARK: - Music

    func setMusicVolume(_ volume: Float) {
        userMusicVolume = max(0, min(1, volume))
        for node in MusicNode.allCases { applyVolume(node) }
    }

    /// Sets the node's volume from its base gain, the user's volume and its current fade envelope.
    private func applyVolume(_ node: MusicNode) {
        guard let base = nodeBaseGain[node], musicNodes.indices.contains(node.rawValue) else { return }
        musicNodes[node.rawValue].volume = base * userMusicVolume * (nodeEnvelope[node] ?? 1)
    }

    func startMusic(_ action: MusicScheduler.Action, userVolume: Float) {
        guard case let .start(key, node, mode, offset, fadeIn, gainDb) = action,
              let track = map?.tracks[key], musicNodes.indices.contains(node.rawValue) else { return }
        userMusicVolume = max(0, min(1, userVolume))
        let player = musicNodes[node.rawValue]
        let generation = bumpGeneration(node)
        rampTasks[node]?.cancel()
        waitingForDecode[node] = nil
        player.stop()
        nodeBaseGain[node] = Float(pow(10, gainDb / 20))
        nodeEnvelope[node] = fadeIn > 0 ? 0 : 1
        applyVolume(node)

        guard let url = MusicLibrary.url(for: track, bundle: bundle) else {
            onError?("Missing music file: \(track.file)")
            return
        }
        switch mode {
        case .stream:
            startStream(url: url, node: node, offset: offset)
        case .loop:
            startBuffered(key: key, url: url, node: node, generation: generation, offset: offset, plays: nil)
        case .fanfare(let plays):
            startBuffered(key: key, url: url, node: node, generation: generation, offset: 0, plays: plays)
        }
        if fadeIn > 0 { ramp(node, to: 1, duration: fadeIn, stopsAtEnd: false) }
    }

    func fadeOutMusic(node: MusicNode, duration: Double) {
        guard musicNodes.indices.contains(node.rawValue) else { return }
        ramp(node, to: 0, duration: duration, stopsAtEnd: true)
    }

    private func bumpGeneration(_ node: MusicNode) -> Int {
        let next = (nodeGeneration[node] ?? 0) + 1
        nodeGeneration[node] = next
        return next
    }

    /// The envelope at `progress` (0...1) of a fade. Equal power, so a crossfade keeps its loudness: rising follows
    /// a quarter sine, falling a quarter cosine.
    nonisolated static func fadeEnvelope(from start: Float, to target: Float, progress: Float) -> Float {
        let angle = max(0, min(1, progress)) * .pi / 2
        let shaped = target > start ? sin(angle) : 1 - cos(angle)
        return start + (target - start) * shaped
    }

    /// Equal-power ramp of the node's envelope in 30 Hz steps. A newer start or fade on the node cancels this one.
    private func ramp(_ node: MusicNode, to target: Float, duration: Double, stopsAtEnd: Bool) {
        let generation = stopsAtEnd ? bumpGeneration(node) : (nodeGeneration[node] ?? 0)
        rampTasks[node]?.cancel()
        guard musicNodes.indices.contains(node.rawValue) else { return }
        let player = musicNodes[node.rawValue]
        guard duration > 0 else {
            nodeEnvelope[node] = target
            applyVolume(node)
            if stopsAtEnd { player.stop() }
            return
        }
        let startEnvelope = nodeEnvelope[node] ?? 1
        let steps = max(1, Int(duration * 30))
        rampTasks[node] = Task { @MainActor [weak self] in
            for step in 1...steps {
                try? await Task.sleep(nanoseconds: UInt64(duration / Double(steps) * 1_000_000_000))
                guard !Task.isCancelled, let self, self.nodeGeneration[node] == generation else { return }
                self.nodeEnvelope[node] = Self.fadeEnvelope(from: startEnvelope, to: target,
                                                            progress: Float(step) / Float(steps))
                self.applyVolume(node)
            }
            guard let self, self.nodeGeneration[node] == generation else { return }
            if stopsAtEnd { player.stop() }
        }
    }

    #if DEBUG
    /// Test hooks for the envelope rules, which need no running engine.
    func debugEnvelope(_ node: MusicNode) -> Float? { nodeEnvelope[node] }
    func debugNodeVolume(_ node: MusicNode) -> Float? {
        musicNodes.indices.contains(node.rawValue) ? musicNodes[node.rawValue].volume : nil
    }
    #endif

    private func startStream(url: URL, node: MusicNode, offset: Double) {
        let player = musicNodes[node.rawValue]
        do {
            // The file is streamed unmodified; only the node's volume changes.
            let file = try AVAudioFile(forReading: url)
            let format = file.processingFormat
            reconnect(node, format: format)
            let startFrame = AVAudioFramePosition(max(0, offset) * format.sampleRate)
            let remaining = file.length - startFrame
            guard remaining > 0 else { return }
            player.scheduleSegment(file, startingFrame: startFrame, frameCount: AVAudioFrameCount(remaining), at: nil)
            player.play()
        } catch {
            onError?("Could not stream \(url.lastPathComponent): \(error)")
        }
    }

    private func startBuffered(key: String, url: URL, node: MusicNode, generation: Int, offset: Double, plays: Int?) {
        if let buffer = loopBuffers[key] {
            scheduleBuffered(buffer, node: node, generation: generation, offset: offset, plays: plays)
            return
        }
        // Remember the newest request for the node. If this track is already decoding for an earlier request, that
        // decode's completion plays whichever request is current instead of the one that started it.
        waitingForDecode[node] = DecodeWaiter(key: key, generation: generation, offset: offset, plays: plays)
        guard !decoding.contains(key) else { return }
        decoding.insert(key)
        Task.detached(priority: .userInitiated) { [weak self] in
            let decoded = Self.decodeTrimmed(url: url)
            await self?.finishDecode(key: key, url: url, buffer: decoded)
        }
    }

    /// Decodes the tracks one after another into `loopBuffers`, playing nothing. A play request for the track being
    /// decoded waits for it like for any other decode; one already decoded or decoding is skipped.
    func preload(keys: [String]) {
        let pending: [(key: String, url: URL)] = keys.compactMap { key in
            guard let track = map?.tracks[key],
                  let url = MusicLibrary.url(for: track, bundle: bundle) else { return nil }
            return (key, url)
        }
        Task { @MainActor [weak self] in
            for (key, url) in pending {
                guard let self else { return }
                guard self.loopBuffers[key] == nil, !self.decoding.contains(key) else { continue }
                self.decoding.insert(key)
                // Below a play request's priority, so a workout started meanwhile keeps the processor.
                let decoded = await Task.detached(priority: .utility) { Self.decodeTrimmed(url: url) }.value
                self.finishDecode(key: key, url: url, buffer: decoded)
            }
        }
    }

    /// Keeps the decoded track and plays whatever waits for it; a failed decode drops the waiters.
    private func finishDecode(key: String, url: URL, buffer: AVAudioPCMBuffer?) {
        decoding.remove(key)
        guard let buffer else {
            waitingForDecode = waitingForDecode.filter { $0.value.key != key }
            onError?("Could not decode \(url.lastPathComponent)")
            return
        }
        loopBuffers[key] = buffer
        playDecoded(key: key, buffer: buffer)
    }

    /// Schedules every waiting request for `key` that is still the newest on its node.
    private func playDecoded(key: String, buffer: AVAudioPCMBuffer) {
        for (node, waiter) in waitingForDecode where waiter.key == key {
            waitingForDecode[node] = nil
            guard nodeGeneration[node] == waiter.generation, engine.isRunning,
                  musicNodes.indices.contains(node.rawValue) else { continue }
            scheduleBuffered(buffer, node: node, generation: waiter.generation, offset: waiter.offset,
                             plays: waiter.plays)
        }
    }

    #if DEBUG
    /// Test hook: finishes a decode without reading a file.
    func debugFinishDecode(key: String, buffer: AVAudioPCMBuffer) {
        decoding.remove(key)
        loopBuffers[key] = buffer
        playDecoded(key: key, buffer: buffer)
    }

    func debugWaitingGeneration(_ node: MusicNode) -> Int? { waitingForDecode[node]?.generation }
    func debugCurrentGeneration(_ node: MusicNode) -> Int { nodeGeneration[node] ?? 0 }
    func debugMarkDecoding(_ key: String) { decoding.insert(key) }
    func debugHasDecoded(_ key: String) -> Bool { loopBuffers[key] != nil }
    func debugIsPlaying(_ node: MusicNode) -> Bool {
        musicNodes.indices.contains(node.rawValue) && musicNodes[node.rawValue].isPlaying
    }
    #endif

    /// Reads the whole file and drops the encoder delay at the start, so the loop point has no gap.
    nonisolated private static func decodeTrimmed(url: URL) -> AVAudioPCMBuffer? {
        guard let file = try? AVAudioFile(forReading: url) else { return nil }
        let format = file.processingFormat
        let drop = MusicLoopTiming.firstFrame(sampleRate: format.sampleRate)
        let kept = MusicLoopTiming.keptFrames(totalFrames: Int(file.length), sampleRate: format.sampleRate)
        guard kept > 0,
              let full = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: full)) != nil,
              let trimmed = copy(full, from: drop, count: min(kept, Int(full.frameLength) - drop)) else { return nil }
        return trimmed
    }

    nonisolated private static func copy(_ buffer: AVAudioPCMBuffer, from start: Int, count: Int) -> AVAudioPCMBuffer? {
        guard count > 0, start >= 0, start + count <= Int(buffer.frameLength),
              let result = AVAudioPCMBuffer(pcmFormat: buffer.format, frameCapacity: AVAudioFrameCount(count)),
              let source = buffer.floatChannelData, let destination = result.floatChannelData else { return nil }
        for channel in 0..<Int(buffer.format.channelCount) {
            memcpy(destination[channel], source[channel].advanced(by: start), count * MemoryLayout<Float>.size)
        }
        result.frameLength = AVAudioFrameCount(count)
        return result
    }

    private func scheduleBuffered(_ buffer: AVAudioPCMBuffer, node: MusicNode, generation: Int, offset: Double,
                                  plays: Int?) {
        let player = musicNodes[node.rawValue]
        reconnect(node, format: buffer.format)
        if let plays {
            let count = max(1, plays)
            for index in 0..<count {
                if index == count - 1 {
                    // The last buffer reports when it has really played out, so the follow-up never cuts it short.
                    player.scheduleBuffer(buffer, at: nil, options: [], completionCallbackType: .dataPlayedBack) { [weak self] _ in
                        Task { @MainActor in
                            guard let self, self.nodeGeneration[node] == generation else { return }
                            self.onFanfareFinished?()
                        }
                    }
                } else {
                    player.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
                }
            }
        } else {
            let sampleRate = buffer.format.sampleRate
            let start = MusicLoopTiming.startFrame(offsetSeconds: offset, keptFrames: Int(buffer.frameLength),
                                                   sampleRate: sampleRate)
            if start > 0, let tail = Self.copy(buffer, from: start, count: Int(buffer.frameLength) - start) {
                player.scheduleBuffer(tail, at: nil, options: [], completionHandler: nil)
            }
            player.scheduleBuffer(buffer, at: nil, options: .loops, completionHandler: nil)
        }
        player.play()
        // Decoding may have taken a while: the fanfare's clock starts only now that its audio really plays.
        if plays != nil { onFanfareStarted?() }
    }

    /// A player node's connection format must match the audio scheduled on it.
    private func reconnect(_ node: MusicNode, format: AVAudioFormat) {
        let player = musicNodes[node.rawValue]
        let current = player.outputFormat(forBus: 0)
        guard current.sampleRate != format.sampleRate || current.channelCount != format.channelCount else { return }
        engine.disconnectNodeOutput(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
    }

    // MARK: - Effects

    func setEffectsGain(_ gain: Float) {
        effectsGain = max(0, min(1, gain))
    }

    /// Renders every cue off the main thread on first use, then turns each into a buffer.
    private func renderEffectsIfNeeded() {
        guard effectBuffers.isEmpty, !isRenderingEffects, let format = effectFormat else { return }
        isRenderingEffects = true
        let sampleRate = format.sampleRate
        Task.detached(priority: .utility) { [weak self] in
            var rendered: [SynthCue: [Float]] = [:]
            for cue in SynthCue.allCases { rendered[cue] = SynthEffects.render(cue: cue, sampleRate: sampleRate) }
            let samples = rendered
            await MainActor.run {
                guard let self else { return }
                self.isRenderingEffects = false
                guard let format = self.effectFormat, format.sampleRate == sampleRate else { return }
                for (cue, data) in samples {
                    guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(data.count)),
                          let channel = buffer.floatChannelData?[0] else { continue }
                    data.withUnsafeBufferPointer { channel.update(from: $0.baseAddress!, count: data.count) }
                    buffer.frameLength = AVAudioFrameCount(data.count)
                    self.effectBuffers[cue] = buffer
                }
            }
        }
    }

    func play(_ cue: SynthCue, gain: Float) {
        guard engine.isRunning, !effectNodes.isEmpty else { return }
        renderEffectsIfNeeded()
        guard let buffer = effectBuffers[cue] else { return }
        let now = Date()
        // A free voice if there is one; otherwise drop the oldest.
        let index = effectEndsAt.firstIndex { $0 <= now }
            ?? effectStartedAt.indices.min { effectStartedAt[$0] < effectStartedAt[$1] } ?? 0
        let player = effectNodes[index]
        player.stop()
        player.volume = max(0, min(1, gain))
        player.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
        player.play()
        effectStartedAt[index] = now
        effectEndsAt[index] = now.addingTimeInterval(Double(buffer.frameLength) / buffer.format.sampleRate)
    }
}
