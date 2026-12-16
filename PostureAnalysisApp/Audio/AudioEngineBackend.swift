import AVFoundation
import Foundation

/// What the main actor and the audio queue both read. Guarded by a lock, so neither side waits for the other's work.
private final class AudioQueueState: @unchecked Sendable {
    private let lock = NSLock()
    private var generations: [MusicNode: Int] = [:]
    private var pending = 0
    #if DEBUG
    private var performed = 0
    private var playedEffects = 0
    private var droppedEffects = 0
    #endif

    private func locked<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }

    /// True while a queued block has not finished, so waiting for the queue could mean waiting for the audio system.
    var isBusy: Bool { locked { pending > 0 } }
    func enqueued() { locked { pending += 1 } }

    func finished() {
        locked {
            pending -= 1
            #if DEBUG
            performed += 1
            #endif
        }
    }

    func generation(_ node: MusicNode) -> Int { locked { generations[node] ?? 0 } }

    func bumpGeneration(_ node: MusicNode) -> Int {
        locked {
            let next = (generations[node] ?? 0) + 1
            generations[node] = next
            return next
        }
    }

    func countEffect(played: Bool) {
        #if DEBUG
        locked { if played { playedEffects += 1 } else { droppedEffects += 1 } }
        #endif
    }

    #if DEBUG
    var performedCount: Int { locked { performed } }
    var playedEffectCount: Int { locked { playedEffects } }
    var droppedEffectCount: Int { locked { droppedEffects } }
    #endif
}

/// One engine and its nodes. A rebuild replaces the whole object, so a block queued for an older graph only ever
/// touches that graph. `build`, `start` and `stop` run on the audio queue; the rest is safe from either side.
private final class AudioGraph: @unchecked Sendable {
    let engine = AVAudioEngine()
    let musicNodes = MusicNode.allCases.map { _ in AVAudioPlayerNode() }
    let effectNodes = (0..<AudioEngineBackend.effectVoiceCount).map { _ in AVAudioPlayerNode() }

    private let lock = NSLock()
    private var running = false
    /// The newest start or stop asked for, so a start that finishes late does not undo a newer stop.
    private var request = 0
    private var monoFormat: AVAudioFormat?
    /// Touched only on the audio queue.
    private var isBuilt = false

    private func locked<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }

    /// Whether the engine runs, or is about to.
    var isRunning: Bool { locked { running } }
    /// The effects' format; nil until the graph is built.
    var effectFormat: AVAudioFormat? { locked { monoFormat } }

    func requestRunning(_ value: Bool) -> Int {
        locked {
            request += 1
            running = value
            return request
        }
    }

    func markStopped() { locked { running = false } }

    func start(_ startRequest: Int) throws {
        guard locked({ request == startRequest }) else { return }
        defer {
            let isRunning = engine.isRunning
            locked { if request == startRequest { running = isRunning } }
        }
        build()
        guard !engine.isRunning else { return }
        engine.prepare()
        try engine.start()
    }

    func stop() {
        for node in musicNodes + effectNodes where node.engine != nil { node.stop() }
        engine.stop()
    }

    private func build() {
        guard !isBuilt else { return }
        isBuilt = true
        let mixer = engine.mainMixerNode
        let outputRate = engine.outputNode.outputFormat(forBus: 0).sampleRate
        let sampleRate = outputRate > 0 ? outputRate : 44_100
        let mono = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)
        let stereo = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)
        for node in musicNodes {
            engine.attach(node)
            engine.connect(node, to: mixer, format: stereo)
        }
        for node in effectNodes {
            engine.attach(node)
            engine.connect(node, to: mixer, format: mono)
        }
        locked { monoFormat = mono }
    }
}

/// The real engine: two music nodes, six effect nodes, one mixer. Device behavior (route changes, interruptions,
/// the silent switch) is verified on a phone; the decisions around it are tested through `AudioDirector`.
///
/// AVAudio calls can wait seconds for the audio system, for example right after a workout hands the session back.
/// So every player node and graph call runs on `audioQueue`, in order. The main actor keeps the bookkeeping and
/// only waits for the queue, to start, stop or rebuild the engine, when nothing is pending on it.
@MainActor
final class AudioEngineBackend: AudioBackend {
    nonisolated static let effectVoiceCount = 6
    /// A sound effect that would start later than this after it was asked for is dropped.
    nonisolated static let maxEffectDelay: TimeInterval = 0.3

    var onNeedsRebuild: (() -> Void)?
    var onError: ((String) -> Void)?
    var onPlaybackLost: (() -> Void)?
    var onFanfareFinished: (() -> Void)?
    var onFanfareStarted: (() -> Void)?

    private let bundle: Bundle
    private let map: MusicMap?
    private let audioQueue = DispatchQueue(label: "PostureAnalysisApp.AudioEngineBackend", qos: .userInitiated)
    private let state = AudioQueueState()
    private var graph: AudioGraph?
    private var configurationObserver: NSObjectProtocol?

    private var userMusicVolume: Float = 0.6
    private var effectsGain: Float = 0.6
    /// Linear track gain per music node, so a volume change reaches the playing node.
    private var nodeBaseGain: [MusicNode: Float] = [:]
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

    /// Remembered rather than asked of the engine, which could make the main actor wait for the audio system.
    var isRunning: Bool { graph?.isRunning ?? false }

    // MARK: - Audio queue

    /// Queues a blocking AVAudio call. Blocks capture the nodes and values they need, never the backend's state.
    private func perform(_ work: @escaping @Sendable () -> Void) {
        let state = state
        state.enqueued()
        audioQueue.async {
            work()
            state.finished()
        }
    }

    // MARK: - Engine

    // With an idle queue these three wait for it, and `start` and `rebuild` throw to the director. With a busy queue
    // they only enqueue, in order behind the pending calls, and a failed start is reported through `onError` and
    // `onPlaybackLost`. It does not ask for a rebuild, which could repeat forever; the director retries a few times.

    func start() throws {
        let graph = graph ?? makeGraph()
        let request = graph.requestRunning(true)
        guard state.isBusy else {
            try audioQueue.sync { try graph.start(request) }
            renderEffectsIfNeeded()
            return
        }
        perform { [weak self] in
            do {
                try graph.start(request)
                Task { @MainActor in self?.renderEffectsIfNeeded() }
            } catch {
                let message = String(describing: error)
                Task { @MainActor in
                    self?.onError?(message)
                    self?.reportStopped(graph)
                }
            }
        }
    }

    // MARK: - Lost playback

    /// Reports an engine found stopped, unless it was replaced or asked to start again meanwhile.
    private func reportStopped(_ stopped: AudioGraph) {
        guard stopped === graph, !stopped.isRunning else { return }
        onPlaybackLost?()
    }

    /// Reports music dropped on a stopped engine, unless a newer start, fade or stop has replaced it.
    private func reportDropped(_ node: MusicNode, generation: Int) {
        guard state.generation(node) == generation else { return }
        onPlaybackLost?()
    }

    func rebuild() throws {
        tearDown()
        try start()
    }

    func stop() {
        rampTasks.values.forEach { $0.cancel() }
        rampTasks = [:]
        nodeEnvelope = [:]
        waitingForDecode = [:]
        // Anything still decoding or about to report completion belongs to a playback that no longer exists.
        for node in MusicNode.allCases { _ = state.bumpGeneration(node) }
        guard let graph else { return }
        _ = graph.requestRunning(false)
        if state.isBusy {
            perform { graph.stop() }
        } else {
            audioQueue.sync { graph.stop() }
        }
    }

    /// A busy queue still holds the old graph, so it is also released there.
    private func tearDown() {
        stop()
        if let configurationObserver { NotificationCenter.default.removeObserver(configurationObserver) }
        configurationObserver = nil
        graph = nil
        effectBuffers = [:]
    }

    private func makeGraph() -> AudioGraph {
        let graph = AudioGraph()
        self.graph = graph
        configurationObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: graph.engine, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                // The system stops the engine on a configuration change.
                self?.graph?.markStopped()
                self?.onNeedsRebuild?()
            }
        }
        return graph
    }

    // MARK: - Music

    func setMusicVolume(_ volume: Float) {
        userMusicVolume = max(0, min(1, volume))
        for node in MusicNode.allCases { applyVolume(node) }
    }

    /// Sets the node's volume from its base gain, the user's volume and its current fade envelope.
    private func applyVolume(_ node: MusicNode) {
        guard let base = nodeBaseGain[node], let player = musicPlayer(node) else { return }
        let volume = base * userMusicVolume * (nodeEnvelope[node] ?? 1)
        perform { player.volume = volume }
    }

    private func musicPlayer(_ node: MusicNode) -> AVAudioPlayerNode? {
        guard let graph, graph.musicNodes.indices.contains(node.rawValue) else { return nil }
        return graph.musicNodes[node.rawValue]
    }

    func startMusic(_ action: MusicScheduler.Action, userVolume: Float) {
        guard case let .start(key, node, mode, offset, fadeIn, gainDb) = action,
              let track = map?.tracks[key], let player = musicPlayer(node) else { return }
        userMusicVolume = max(0, min(1, userVolume))
        let generation = state.bumpGeneration(node)
        rampTasks[node]?.cancel()
        waitingForDecode[node] = nil
        perform { player.stop() }
        nodeBaseGain[node] = Float(pow(10, gainDb / 20))
        nodeEnvelope[node] = fadeIn > 0 ? 0 : 1
        applyVolume(node)

        guard let url = MusicLibrary.url(for: track, bundle: bundle) else {
            onError?("Missing music file: \(track.file)")
            return
        }
        switch mode {
        case .stream:
            startStream(url: url, node: node, generation: generation, offset: offset)
        case .loop:
            startBuffered(key: key, url: url, node: node, generation: generation, offset: offset, plays: nil)
        case .fanfare(let plays):
            startBuffered(key: key, url: url, node: node, generation: generation, offset: 0, plays: plays)
        }
        if fadeIn > 0 { ramp(node, to: 1, duration: fadeIn, stopsAtEnd: false) }
    }

    func fadeOutMusic(node: MusicNode, duration: Double) {
        guard musicPlayer(node) != nil else { return }
        ramp(node, to: 0, duration: duration, stopsAtEnd: true)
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
        let generation = stopsAtEnd ? state.bumpGeneration(node) : state.generation(node)
        rampTasks[node]?.cancel()
        guard let player = musicPlayer(node) else { return }
        guard duration > 0 else {
            nodeEnvelope[node] = target
            applyVolume(node)
            if stopsAtEnd { perform { player.stop() } }
            return
        }
        let startEnvelope = nodeEnvelope[node] ?? 1
        let steps = max(1, Int(duration * 30))
        rampTasks[node] = Task { @MainActor [weak self] in
            for step in 1...steps {
                try? await Task.sleep(nanoseconds: UInt64(duration / Double(steps) * 1_000_000_000))
                guard !Task.isCancelled, let self, self.state.generation(node) == generation else { return }
                self.nodeEnvelope[node] = Self.fadeEnvelope(from: startEnvelope, to: target,
                                                            progress: Float(step) / Float(steps))
                self.applyVolume(node)
            }
            guard let self, self.state.generation(node) == generation else { return }
            if stopsAtEnd { self.perform { player.stop() } }
        }
    }

    #if DEBUG
    /// Test hooks for the envelope rules, which need no running engine.
    func debugEnvelope(_ node: MusicNode) -> Float? { nodeEnvelope[node] }
    func debugNodeVolume(_ node: MusicNode) -> Float? {
        let player = musicPlayer(node)
        return audioQueue.sync { player?.volume }
    }

    /// Keeps the audio queue busy, as a waiting audio system does, until the returned closure is called. It gives up
    /// after `timeout`, so a caller that wrongly waits for the queue fails its test instead of hanging it.
    func debugHoldQueue(timeout: TimeInterval) -> () -> Void {
        let release = DispatchSemaphore(value: 0)
        perform { _ = release.wait(timeout: .now() + timeout) }
        return { release.signal() }
    }

    /// Stops the engine underneath the backend, as the system can without telling anyone.
    func debugStopEngine() {
        let engine = graph?.engine
        audioQueue.sync { engine?.stop() }
    }

    /// Waits until everything queued so far has run.
    func debugDrain() { audioQueue.sync {} }
    /// Asks the engine itself, after everything queued has run.
    var debugEngineIsRunning: Bool {
        let engine = graph?.engine
        return audioQueue.sync { engine?.isRunning ?? false }
    }
    var debugPerformedCount: Int { state.performedCount }
    var debugPlayedEffectCount: Int { state.playedEffectCount }
    var debugDroppedEffectCount: Int { state.droppedEffectCount }
    func debugHasEffect(_ cue: SynthCue) -> Bool { effectBuffers[cue] != nil }
    #endif

    private func startStream(url: URL, node: MusicNode, generation: Int, offset: Double) {
        guard let graph, let player = musicPlayer(node) else { return }
        let engine = graph.engine
        let state = state
        perform { [weak self] in
            guard state.generation(node) == generation else { return }
            let dropped = {
                graph.markStopped()
                Task { @MainActor in self?.reportDropped(node, generation: generation) }
            }
            guard engine.isRunning else { return dropped() }
            do {
                // The file is streamed unmodified; only the node's volume changes.
                let file = try AVAudioFile(forReading: url)
                let format = file.processingFormat
                Self.reconnect(player, in: engine, format: format)
                let startFrame = AVAudioFramePosition(max(0, offset) * format.sampleRate)
                let remaining = file.length - startFrame
                guard remaining > 0 else { return }
                player.scheduleSegment(file, startingFrame: startFrame, frameCount: AVAudioFrameCount(remaining), at: nil)
                // Both can change while the calls above wait. Playing on a stopped engine raises an exception.
                guard state.generation(node) == generation else { return }
                guard engine.isRunning else { return dropped() }
                player.play()
            } catch {
                let message = "Could not stream \(url.lastPathComponent): \(error)"
                Task { @MainActor in
                    self?.onError?(message)
                    self?.reportDropped(node, generation: generation)
                }
            }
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
            guard state.generation(node) == waiter.generation else { continue }
            guard isRunning else {
                onPlaybackLost?()
                continue
            }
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
    func debugCurrentGeneration(_ node: MusicNode) -> Int { state.generation(node) }
    func debugMarkDecoding(_ key: String) { decoding.insert(key) }
    func debugHasDecoded(_ key: String) -> Bool { loopBuffers[key] != nil }
    func debugIsPlaying(_ node: MusicNode) -> Bool {
        let player = musicPlayer(node)
        return audioQueue.sync { player?.isPlaying ?? false }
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
        guard let graph, let player = musicPlayer(node) else { return }
        let engine = graph.engine
        let state = state
        perform { [weak self] in
            guard state.generation(node) == generation else { return }
            let dropped = {
                graph.markStopped()
                Task { @MainActor in self?.reportDropped(node, generation: generation) }
            }
            guard engine.isRunning else { return dropped() }
            Self.reconnect(player, in: engine, format: buffer.format)
            if let plays {
                let count = max(1, plays)
                for index in 0..<count {
                    if index == count - 1 {
                        // The last buffer reports when it has really played out, so the follow-up never cuts it short.
                        player.scheduleBuffer(buffer, at: nil, options: [], completionCallbackType: .dataPlayedBack) { _ in
                            Task { @MainActor in
                                guard let self, self.state.generation(node) == generation else { return }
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
            // Both can change while the calls above wait. Playing on a stopped engine raises an exception.
            guard state.generation(node) == generation else { return }
            guard engine.isRunning else { return dropped() }
            player.play()
            // Decoding may have taken a while: the fanfare's clock starts only now that its audio really plays.
            if plays != nil {
                Task { @MainActor in
                    guard let self, self.state.generation(node) == generation else { return }
                    self.onFanfareStarted?()
                }
            }
        }
    }

    /// A player node's connection format must match the audio scheduled on it. Runs on the audio queue.
    nonisolated private static func reconnect(_ player: AVAudioPlayerNode, in engine: AVAudioEngine,
                                              format: AVAudioFormat) {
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
        guard effectBuffers.isEmpty, !isRenderingEffects, let format = graph?.effectFormat else { return }
        isRenderingEffects = true
        let sampleRate = format.sampleRate
        Task.detached(priority: .utility) { [weak self] in
            var rendered: [SynthCue: [Float]] = [:]
            for cue in SynthCue.allCases { rendered[cue] = SynthEffects.render(cue: cue, sampleRate: sampleRate) }
            let samples = rendered
            await MainActor.run {
                guard let self else { return }
                self.isRenderingEffects = false
                guard let format = self.graph?.effectFormat, format.sampleRate == sampleRate else { return }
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

    nonisolated static func isStaleEffect(requestedAt: TimeInterval, startingAt: TimeInterval) -> Bool {
        startingAt - requestedAt > maxEffectDelay
    }

    func play(_ cue: SynthCue, gain: Float) {
        guard let graph, graph.isRunning else { return }
        renderEffectsIfNeeded()
        guard let buffer = effectBuffers[cue] else { return }
        let now = Date()
        // A free voice if there is one; otherwise drop the oldest.
        let index = effectEndsAt.firstIndex { $0 <= now }
            ?? effectStartedAt.indices.min { effectStartedAt[$0] < effectStartedAt[$1] } ?? 0
        let player = graph.effectNodes[index]
        let volume = max(0, min(1, gain))
        let engine = graph.engine
        let state = state
        let requestedAt = ProcessInfo.processInfo.systemUptime
        perform { [weak self] in
            let dropped = {
                graph.markStopped()
                Task { @MainActor in self?.reportStopped(graph) }
            }
            let isStale = { Self.isStaleEffect(requestedAt: requestedAt, startingAt: ProcessInfo.processInfo.systemUptime) }
            guard !isStale() else { return state.countEffect(played: false) }
            player.stop()
            // Stopping can itself wait for the audio system.
            guard !isStale() else { return state.countEffect(played: false) }
            guard engine.isRunning else { return dropped() }
            player.volume = volume
            player.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
            // The calls above can wait too. The next effect on this voice stops it, which clears the buffer.
            guard !isStale() else { return state.countEffect(played: false) }
            guard engine.isRunning else { return dropped() }
            player.play()
            state.countEffect(played: true)
        }
        effectStartedAt[index] = now
        effectEndsAt[index] = now.addingTimeInterval(Double(buffer.frameLength) / buffer.format.sampleRate)
    }
}
