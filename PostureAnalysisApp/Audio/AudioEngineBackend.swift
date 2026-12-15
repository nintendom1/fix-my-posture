import AVFoundation
import Foundation

/// The real engine: two music nodes, six effect nodes, one mixer. Device behavior (route changes, interruptions,
/// the silent switch) is verified on a phone; the decisions around it are tested through `AudioDirector`.
@MainActor
final class AudioEngineBackend: AudioBackend {
    static let effectVoiceCount = 6

    var onNeedsRebuild: (() -> Void)?
    var onError: ((String) -> Void)?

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
    private var nodeIsFading: Set<MusicNode> = []

    private var loopBuffers: [String: AVAudioPCMBuffer] = [:]
    private var decoding: Set<String> = []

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
        nodeIsFading = []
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
        for node in MusicNode.allCases where !nodeIsFading.contains(node) {
            guard let base = nodeBaseGain[node], musicNodes.indices.contains(node.rawValue) else { continue }
            musicNodes[node.rawValue].volume = base * userMusicVolume
        }
    }

    func startMusic(_ action: MusicScheduler.Action, userVolume: Float) {
        guard case let .start(key, node, mode, offset, fadeIn, gainDb) = action,
              let track = map?.tracks[key], musicNodes.indices.contains(node.rawValue) else { return }
        userMusicVolume = max(0, min(1, userVolume))
        let player = musicNodes[node.rawValue]
        let generation = bumpGeneration(node)
        rampTasks[node]?.cancel()
        nodeIsFading.remove(node)
        player.stop()
        let base = Float(pow(10, gainDb / 20))
        nodeBaseGain[node] = base
        let target = base * userMusicVolume
        player.volume = fadeIn > 0 ? 0 : target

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
        if fadeIn > 0 { ramp(node, to: target, duration: fadeIn, stopsAtEnd: false) }
    }

    func fadeOutMusic(node: MusicNode, duration: Double) {
        guard musicNodes.indices.contains(node.rawValue) else { return }
        nodeIsFading.insert(node)
        ramp(node, to: 0, duration: duration, stopsAtEnd: true)
    }

    private func bumpGeneration(_ node: MusicNode) -> Int {
        let next = (nodeGeneration[node] ?? 0) + 1
        nodeGeneration[node] = next
        return next
    }

    /// Linear ramp in 30 Hz steps. A newer start or fade on the node cancels this one.
    private func ramp(_ node: MusicNode, to target: Float, duration: Double, stopsAtEnd: Bool) {
        let generation = stopsAtEnd ? bumpGeneration(node) : (nodeGeneration[node] ?? 0)
        rampTasks[node]?.cancel()
        guard musicNodes.indices.contains(node.rawValue) else { return }
        let player = musicNodes[node.rawValue]
        guard duration > 0 else {
            player.volume = target
            if stopsAtEnd { player.stop(); nodeIsFading.remove(node) }
            return
        }
        let startVolume = player.volume
        let steps = max(1, Int(duration * 30))
        rampTasks[node] = Task { @MainActor [weak self] in
            for step in 1...steps {
                try? await Task.sleep(nanoseconds: UInt64(duration / Double(steps) * 1_000_000_000))
                guard !Task.isCancelled, let self, self.nodeGeneration[node] == generation else { return }
                player.volume = startVolume + (target - startVolume) * Float(step) / Float(steps)
            }
            guard let self, self.nodeGeneration[node] == generation else { return }
            if stopsAtEnd {
                player.stop()
                self.nodeIsFading.remove(node)
            }
        }
    }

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
            scheduleBuffered(buffer, node: node, offset: offset, plays: plays)
            return
        }
        guard !decoding.contains(key) else { return }
        decoding.insert(key)
        Task.detached(priority: .userInitiated) { [weak self] in
            let decoded = Self.decodeTrimmed(url: url)
            await MainActor.run {
                guard let self else { return }
                self.decoding.remove(key)
                guard let decoded else {
                    self.onError?("Could not decode \(url.lastPathComponent)")
                    return
                }
                self.loopBuffers[key] = decoded
                // Start only if nothing newer took the node while decoding.
                guard self.nodeGeneration[node] == generation, self.engine.isRunning else { return }
                self.scheduleBuffered(decoded, node: node, offset: offset, plays: plays)
            }
        }
    }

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

    private func scheduleBuffered(_ buffer: AVAudioPCMBuffer, node: MusicNode, offset: Double, plays: Int?) {
        let player = musicNodes[node.rawValue]
        reconnect(node, format: buffer.format)
        if let plays {
            for _ in 0..<max(1, plays) { player.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil) }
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
