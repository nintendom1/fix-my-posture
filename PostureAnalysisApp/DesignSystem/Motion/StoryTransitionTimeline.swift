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
    /// Prototype line 76: two reflection pulses, tap-relative (start, peak, end).
    static let reflectionFirst = (start: 0.04, peak: 0.52, end: 1.18)
    static let reflectionSecond = (start: 1.24, peak: 1.61, end: 2.31)
    /// The reflection sweeps -95% to 95% in two legs, split at 1.21 s and ending at 2.41 s.
    static let reflectionTravelSplit = 1.21
    static let reflectionTravelEnd = 2.41
    /// Prototype line 77: the glass sweep pulse and its peak opacity.
    static let glass = (start: 0.08, peak: 0.51, end: 1.18, maxOpacity: 0.9)
    /// The glass travels 100% to -100% from the tap until 1.16 s.
    static let glassTravelEnd = 1.16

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
        var reflectionOpacity: Double
        /// Horizontal travel of the reflection in percent of its width, -95 to 95.
        var reflectionTravel: Double
        var glassOpacity: Double
        /// Horizontal travel of the glass sweep in percent of its width, 100 to -100.
        var glassTravel: Double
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
        let reflectionValue = max(
            M.pulse(t, reflectionFirst.start, reflectionFirst.peak, reflectionFirst.end),
            M.pulse(t, reflectionSecond.start, reflectionSecond.peak, reflectionSecond.end)
        )
        let reflectionLeg = t < reflectionTravelSplit
            ? M.ramp(t, 0, reflectionTravelSplit)
            : M.ramp(t, reflectionTravelSplit, reflectionTravelEnd)
        let glassValue = M.pulse(t, glass.start, glass.peak, glass.end) * glass.maxOpacity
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
            reflectionOpacity: reflectionValue,
            reflectionTravel: -95 + 190 * reflectionLeg,
            glassOpacity: glassValue,
            glassTravel: 100 - 200 * M.ramp(t, 0, glassTravelEnd),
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
            reflectionOpacity: 0,
            reflectionTravel: 0,
            glassOpacity: 0,
            glassTravel: 0,
            isReady: fade >= 1
        )
    }
}
