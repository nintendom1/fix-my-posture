import Foundation

/// Which of the two music nodes a playback uses.
enum MusicNode: Int, Equatable, CaseIterable {
    case a
    case b

    var other: MusicNode { self == .a ? .b : .a }
}

/// Fixed timings from #204 section 7.4.
enum MusicTiming {
    /// Crossfade between areas.
    static let crossfade = 0.8
    /// A new area must hold this long before its track takes over.
    static let dwell = 1.5
    /// Music fades out this long before a workout takes the audio session.
    static let workoutFade = 0.4
    /// A streamed track's last seconds are near silent, so its second playback starts this long before the end.
    static let streamTail = 3.2
    /// MP3 encoder delay at the start of every Starlight loop.
    static let encoderSilence = 0.031
    /// Safety net after a fanfare's exact end, counted from the confirmed start of playback: the engine normally
    /// reports completion first, and this only covers a lost report. Kept inside the 0.5 s gap the spec allows.
    static let fanfareGrace = 0.25
    /// How long a fanfare may wait for its decode to report that playback began before it is abandoned.
    static let fanfareStartTimeout = 10.0

    /// Where the second playback of a streamed track begins (178.8 s for the 182 s Sparkling Twilight).
    static func restartPoint(trackSeconds: Double) -> Double {
        max(0, trackSeconds - streamTail)
    }
}

/// Frame math for gapless loops: the leading encoder silence is dropped, nothing else is trimmed.
enum MusicLoopTiming {
    static func firstFrame(sampleRate: Double) -> Int {
        Int((MusicTiming.encoderSilence * sampleRate).rounded())
    }

    /// Frames kept from a decoded file of `totalFrames`.
    static func keptFrames(totalFrames: Int, sampleRate: Double) -> Int {
        max(0, totalFrames - firstFrame(sampleRate: sampleRate))
    }

    /// Maps a position in seconds (as the scheduler counts it) to a frame inside the trimmed loop.
    static func startFrame(offsetSeconds: Double, keptFrames: Int, sampleRate: Double) -> Int {
        guard keptFrames > 0 else { return 0 }
        let frame = Int((max(0, offsetSeconds) * sampleRate).rounded())
        return frame % keptFrames
    }
}

/// Pure decision logic for music: which track plays when, crossfade and dwell rules, loop and second-playback
/// timing. It never touches AVFoundation; the director turns its actions into engine calls. Time is whatever
/// monotonic seconds the caller passes in, so tests use a fake clock.
struct MusicScheduler {
    enum PlayMode: Equatable {
        /// Decoded to a buffer and looped without a gap.
        case loop
        /// Streamed from the unmodified file, volume changes only; a second complete playback overlaps its tail.
        case stream
        /// Played back to back `plays` times.
        case fanfare(plays: Int)
    }

    enum Action: Equatable {
        case start(key: String, node: MusicNode, mode: PlayMode, offset: Double, fadeIn: Double, gainDb: Double)
        case fadeOut(node: MusicNode, duration: Double)
    }

    struct Voice: Equatable {
        let key: String
        let node: MusicNode
        let mode: PlayMode
        let startedAt: Double
        let offset: Double
    }

    struct PendingArea: Equatable {
        let area: MusicArea
        let since: Double
    }

    struct FanfareRun: Equatable {
        /// The node the fanfare plays on.
        let node: MusicNode
        let plays: Int
        /// Exact decoded seconds of one play.
        let playSeconds: Double
        /// When the fanfare was requested; the engine may take a while to decode before it really starts.
        let requestedAt: Double
        /// When the engine confirmed playback began. Nil while the track is still decoding.
        var startedAt: Double?
        let thenArea: MusicArea
        /// The area-request count when the fanfare began; a later request is navigation that overrides `thenArea`.
        let requestVersion: Int
        /// When the exact decoded audio ends, counted from the confirmed start of playback.
        var endsAt: Double? { startedAt.map { $0 + Double(plays) * playSeconds } }
        /// When `tick` gives up waiting for the engine: shortly after the exact end once playback is confirmed, or a
        /// start timeout after the request while it is not.
        var deadline: Double {
            endsAt.map { $0 + MusicTiming.fanfareGrace } ?? requestedAt + MusicTiming.fanfareStartTimeout
        }
    }

    let map: MusicMap
    /// The playing voice that decides what is current.
    private(set) var foreground: Voice?
    /// Streamed voices still running out after a second playback took over.
    private(set) var tails: [Voice] = []
    private(set) var pending: PendingArea?
    private(set) var fanfare: FanfareRun?
    /// The area whose track is, or should be, playing.
    private(set) var committedArea: MusicArea?
    /// The latest area asked for, even while a fanfare or a suspension holds it back.
    private(set) var requestedArea: MusicArea?
    /// Counts `setArea` calls, so a request made during a fanfare is told apart from one made before it.
    private var requestVersion = 0
    private(set) var isSuspended = false
    private var resumePositions: [String: Double] = [:]
    /// What the story scene asked for while the story area is up. Cleared when the area changes away from `.story`.
    private(set) var storyMood: MusicMap.MoodTarget?

    /// A suspended scheduler remembers the requested area and starts it on `resume`.
    init(map: MusicMap, suspended: Bool = false) {
        self.map = map
        isSuspended = suspended
    }

    var currentTrackKey: String? { foreground?.key }

    // MARK: - Requests

    /// The track an area plays: the story mood's track while the story area has one, else the map's.
    private func trackKey(for area: MusicArea) -> String? {
        if area == .story, let storyMood {
            switch storyMood {
            case .track(let key): return key
            case .silence: return nil
            case .unknown: break
            }
        }
        return map.trackKey(for: area)
    }

    /// `trackKey(for:)`, only when the map really has that track.
    private func playableKey(for area: MusicArea) -> String? {
        trackKey(for: area).flatMap { map.tracks[$0] == nil ? nil : $0 }
    }

    /// A story scene's music node. It takes effect at once, with the normal crossfade and without the dwell used
    /// between screens: `silence` fades the music out, a track crossfades to it, and an unknown mood changes nothing.
    /// It only plays under the story area; if the story is not up yet, the mood waits for it.
    mutating func setStoryMood(_ target: MusicMap.MoodTarget, now: Double) -> [Action] {
        guard target != .unknown else { return [] }
        storyMood = target
        guard requestedArea == .story, !isSuspended, fanfare == nil else { return [] }
        pending = nil
        committedArea = .story
        guard case .track(let key) = target else {
            // Silence: fade out whatever plays and stay quiet until the area changes.
            var actions: [Action] = []
            if let foreground {
                remember(foreground, now: now)
                actions.append(.fadeOut(node: foreground.node, duration: MusicTiming.crossfade))
            }
            for tail in tails { actions.append(.fadeOut(node: tail.node, duration: MusicTiming.crossfade)) }
            foreground = nil
            tails = []
            return actions
        }
        if foreground?.key == key { return [] }
        return startForeground(key: key, now: now, fadeIn: MusicTiming.crossfade, replacing: foreground,
                               recordsResume: true)
    }

    mutating func setArea(_ area: MusicArea, now: Double) -> [Action] {
        requestedArea = area
        requestVersion += 1
        if area != .story { storyMood = nil }
        guard !isSuspended else {
            committedArea = area
            pending = nil
            return []
        }
        guard fanfare == nil else { return [] }
        guard let key = playableKey(for: area) else { return [] }
        guard let foreground else {
            committedArea = area
            pending = nil
            return startForeground(key: key, now: now, fadeIn: MusicTiming.crossfade, replacing: nil)
        }
        if foreground.key == key {
            committedArea = area
            pending = nil
            return []
        }
        if pending?.area != area { pending = PendingArea(area: area, since: now) }
        return []
    }

    /// Starts a fanfare from the map immediately. Ignored while suspended or for an unknown name.
    mutating func playFanfare(_ name: String, now: Double) -> [Action] {
        guard !isSuspended, let fanfareSpec = map.fanfares[name], let track = map.tracks[fanfareSpec.track],
              let thenArea = MusicArea(rawValue: fanfareSpec.then) else { return [] }
        pending = nil
        let plays = max(1, fanfareSpec.plays)
        let actions = startForeground(key: fanfareSpec.track, now: now, fadeIn: MusicTiming.crossfade,
                                      replacing: foreground, mode: .fanfare(plays: plays), recordsResume: true)
        fanfare = FanfareRun(node: foreground?.node ?? .a, plays: plays, playSeconds: track.playbackSeconds,
                             requestedAt: now, startedAt: nil, thenArea: thenArea, requestVersion: requestVersion)
        return actions
    }

    /// The engine confirms the fanfare's audio began (after any decode): its exact end counts from now.
    mutating func fanfareDidStart(now: Double) {
        guard !isSuspended, var run = fanfare, run.startedAt == nil else { return }
        run.startedAt = now
        fanfare = run
    }

    /// The engine reports the fanfare's last buffer has played out: move on at once.
    mutating func fanfareDidFinish(now: Double) -> [Action] {
        guard !isSuspended, let run = fanfare else { return [] }
        return endFanfare(run, now: now, stopsPlayback: false)
    }

    /// The area to return to: `thenArea`, unless the user navigated after the fanfare began.
    private func areaAfter(_ run: FanfareRun) -> MusicArea {
        requestVersion == run.requestVersion ? run.thenArea : (requestedArea ?? run.thenArea)
    }

    /// Ends the fanfare. `stopsPlayback` is true when the engine never said it finished: the fanfare's node is then
    /// stopped explicitly, which also invalidates a decode or completion still pending for it, so it can neither be
    /// cut short by the follow-up nor overlap it.
    private mutating func endFanfare(_ run: FanfareRun, now: Double, stopsPlayback: Bool) -> [Action] {
        fanfare = nil
        foreground = nil
        tails = []
        let area = areaAfter(run)
        requestedArea = area
        committedArea = area
        pending = nil
        var actions: [Action] = []
        if stopsPlayback { actions.append(.fadeOut(node: run.node, duration: 0)) }
        guard let key = playableKey(for: area) else { return actions }
        return actions + startForeground(key: key, now: now, fadeIn: MusicTiming.crossfade, replacing: nil)
    }

    /// Fades everything out and remembers where the track was.
    mutating func suspend(now: Double, fade: Double) -> [Action] {
        guard !isSuspended else { return [] }
        isSuspended = true
        pending = nil
        var actions: [Action] = []
        if let foreground {
            remember(foreground, now: now)
            actions.append(.fadeOut(node: foreground.node, duration: fade))
        }
        for tail in tails { actions.append(.fadeOut(node: tail.node, duration: fade)) }
        self.foreground = nil
        tails = []
        if let fanfare {
            // The fanfare is abandoned; its follow-up area is the one to come back to.
            requestedArea = areaAfter(fanfare)
            committedArea = requestedArea
            self.fanfare = nil
        }
        return actions
    }

    mutating func resume(now: Double) -> [Action] {
        guard isSuspended else { return [] }
        isSuspended = false
        guard let area = requestedArea ?? committedArea, let key = playableKey(for: area) else { return [] }
        committedArea = area
        return startForeground(key: key, now: now, fadeIn: MusicTiming.crossfade, replacing: nil)
    }

    // MARK: - Time

    mutating func tick(now: Double) -> [Action] {
        guard !isSuspended else { return [] }
        var actions: [Action] = []

        tails = tails.filter { naturalEnd(of: $0) > now }

        if let fanfareRun = fanfare, now >= fanfareRun.deadline {
            return endFanfare(fanfareRun, now: now, stopsPlayback: true)
        }

        if let pendingArea = pending, now - pendingArea.since >= MusicTiming.dwell {
            pending = nil
            if let key = playableKey(for: pendingArea.area) {
                committedArea = pendingArea.area
                if foreground?.key != key {
                    actions += startForeground(key: key, now: now, fadeIn: MusicTiming.crossfade,
                                               replacing: foreground, recordsResume: true)
                }
            }
        }

        if fanfare == nil, let current = foreground, current.mode == .stream,
           let track = map.tracks[current.key], now >= restartTime(of: current, trackSeconds: track.seconds),
           now < naturalEnd(of: current) {
            // Start a second complete playback while the first runs out its near-silent tail.
            let next = Voice(key: current.key, node: current.node.other, mode: .stream,
                             startedAt: now, offset: 0)
            tails.append(current)
            foreground = next
            actions.append(.start(key: next.key, node: next.node, mode: .stream, offset: 0, fadeIn: 0,
                                  gainDb: track.gainDb))
        } else if fanfare == nil, let current = foreground, current.mode == .stream, now >= naturalEnd(of: current) {
            // The first playback ended with no second one running (it was started too late): begin again.
            foreground = nil
        }

        if foreground == nil, fanfare == nil, let area = committedArea, let key = playableKey(for: area) {
            actions += startForeground(key: key, now: now, fadeIn: 0, replacing: nil)
        }
        return actions
    }

    /// The next time `tick` has something to do, or nil when nothing is scheduled.
    func nextWakeup(now: Double) -> Double? {
        guard !isSuspended else { return nil }
        var times: [Double] = []
        if let pending { times.append(pending.since + MusicTiming.dwell) }
        if let fanfare { times.append(fanfare.deadline) }
        for tail in tails { times.append(naturalEnd(of: tail)) }
        if fanfare == nil, let foreground, foreground.mode == .stream, let track = map.tracks[foreground.key] {
            times.append(restartTime(of: foreground, trackSeconds: track.seconds))
        }
        return times.min()
    }

    // MARK: - Positions

    /// Seconds into the track at `now`. Loops wrap, everything else stops at its end.
    func position(of voice: Voice, now: Double) -> Double {
        let seconds = map.tracks[voice.key]?.seconds ?? 0
        let raw = voice.offset + max(0, now - voice.startedAt)
        guard seconds > 0 else { return 0 }
        switch voice.mode {
        case .loop: return raw.truncatingRemainder(dividingBy: seconds)
        case .stream, .fanfare: return min(raw, seconds)
        }
    }

    // MARK: - Private

    private func naturalEnd(of voice: Voice) -> Double {
        let seconds = map.tracks[voice.key]?.seconds ?? 0
        switch voice.mode {
        case .loop: return .infinity
        case .stream: return voice.startedAt + max(0, seconds - voice.offset)
        case .fanfare(let plays):
            return voice.startedAt + Double(plays) * (map.tracks[voice.key]?.playbackSeconds ?? seconds)
        }
    }

    private func restartTime(of voice: Voice, trackSeconds: Double) -> Double {
        let restartPoint = MusicTiming.restartPoint(trackSeconds: trackSeconds)
        return voice.startedAt + max(0, restartPoint - voice.offset)
    }

    private mutating func remember(_ voice: Voice, now: Double) {
        if case .fanfare = voice.mode { return }
        let seconds = map.tracks[voice.key]?.seconds ?? 0
        var position = self.position(of: voice, now: now)
        if voice.mode == .stream, position >= MusicTiming.restartPoint(trackSeconds: seconds) { position = 0 }
        resumePositions[voice.key] = position
    }

    /// Starts `key` on the free node and fades out whatever played, so the two overlap for the crossfade.
    private mutating func startForeground(key: String, now: Double, fadeIn: Double, replacing: Voice?,
                                          mode: PlayMode? = nil, recordsResume: Bool = false) -> [Action] {
        guard let track = map.tracks[key] else { return [] }
        let node = (replacing ?? foreground)?.node.other ?? .a
        var actions: [Action] = []
        if let old = replacing {
            if recordsResume { remember(old, now: now) }
            actions.append(.fadeOut(node: old.node, duration: MusicTiming.crossfade))
        }
        for tail in tails where tail.node != node {
            actions.append(.fadeOut(node: tail.node, duration: MusicTiming.crossfade))
        }
        let resolved = mode ?? (track.loops ? .loop : .stream)
        var offset = 0.0
        if case .fanfare = resolved {
            offset = 0
        } else {
            offset = resumePositions[key] ?? 0
            if resolved == .stream, offset >= MusicTiming.restartPoint(trackSeconds: track.seconds) { offset = 0 }
        }
        tails = []
        foreground = Voice(key: key, node: node, mode: resolved, startedAt: now, offset: offset)
        actions.append(.start(key: key, node: node, mode: resolved, offset: offset, fadeIn: fadeIn,
                              gainDb: track.gainDb))
        return actions
    }
}
