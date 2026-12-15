import Foundation

/// The Home to story-scene transition from the Re:Phase prototype. Times are seconds from the tap
/// (the prototype's `DEMO_TRANSITION_START`, 5.54 s on its own clock).
struct StoryTransitionTimeline {
    static let homeDissolve = (start: 0.08, end: 0.83)
    static let veilIn = (start: 0.20, end: 0.78)
    static let veilOut = (start: 0.88, end: 1.46)
    static let gymFocus = (start: 0.88, end: 1.88)
    static let companion = (start: 0.96, end: 1.72)
    static let dialogue = (start: 1.28, end: 2.04)
    static let flare = (start: 0.18, peak: 0.74, end: 1.61, maxOpacity: 0.95)
    /// The prototype adds a softer second flare pulse as the scene settles.
    static let settleFlare = (start: 0.96, peak: 1.61, end: 2.76, maxOpacity: 0.45)
    static let readyAt = 2.76

    struct Frame: Equatable {
        var homeOpacity: Double
        var homeBlur: Double
        var homeXOffset: Double
        var veilOpacity: Double
        var gymOpacity: Double
        /// Blur of the gym backdrop, 7 to 0.
        var gymBlur: Double
        /// Scale of the gym backdrop, 1.025 to 1.
        var gymScale: Double
        var companionOpacity: Double
        var companionXOffset: Double
        var dialogueOpacity: Double
        var dialogueYOffset: Double
        var flareOpacity: Double
        var isReady: Bool
    }

    static func frame(at t: Double, reduced: Bool = false) -> Frame {
        reduced ? reducedFrame(at: t) : fullFrame(at: t)
    }

    private static func fullFrame(at t: Double) -> Frame {
        typealias M = TimelineMath
        let dissolve = M.easeOut(M.ramp(t, homeDissolve.start, homeDissolve.end))
        let veil = max(
            M.ramp(t, veilIn.start, veilIn.end) * (1 - M.ramp(t, veilOut.start, veilOut.end)),
            0
        )
        let gym = M.easeOut(M.ramp(t, gymFocus.start, gymFocus.end))
        let companionProgress = M.easeOut(M.ramp(t, companion.start, companion.end))
        let dialogueProgress = M.easeOut(M.ramp(t, dialogue.start, dialogue.end))
        let flareValue = max(
            M.pulse(t, flare.start, flare.peak, flare.end) * flare.maxOpacity,
            M.pulse(t, settleFlare.start, settleFlare.peak, settleFlare.end) * settleFlare.maxOpacity
        )
        return Frame(
            homeOpacity: 1 - dissolve,
            homeBlur: 10 * dissolve,
            homeXOffset: -16 * dissolve,
            veilOpacity: veil,
            gymOpacity: gym,
            gymBlur: 7 * (1 - gym),
            gymScale: 1 + 0.025 * (1 - gym),
            companionOpacity: companionProgress,
            companionXOffset: 15 * (1 - companionProgress),
            dialogueOpacity: dialogueProgress,
            dialogueYOffset: 17 * (1 - dialogueProgress),
            flareOpacity: flareValue,
            isReady: t >= readyAt
        )
    }

    /// Reduced motion: Home gives way to the scene in a single 0.2 s fade. No blur, offsets, veil,
    /// scale, or flare.
    private static func reducedFrame(at t: Double) -> Frame {
        let fade = TimelineMath.ramp(t, 0, TimelineMath.reducedFadeDuration)
        return Frame(
            homeOpacity: 1 - fade,
            homeBlur: 0,
            homeXOffset: 0,
            veilOpacity: 0,
            gymOpacity: fade,
            gymBlur: 0,
            gymScale: 1,
            companionOpacity: fade,
            companionXOffset: 0,
            dialogueOpacity: fade,
            dialogueYOffset: 0,
            flareOpacity: 0,
            isReady: fade >= 1
        )
    }
}
