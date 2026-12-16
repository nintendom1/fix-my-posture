import Foundation

/// Pure math shared by the Re:Phase timelines. No SwiftUI and no clock.
enum TimelineMath {
    /// Linear 0...1 progress of `t` between `start` and `end`, clamped.
    static func ramp(_ t: Double, _ start: Double, _ end: Double) -> Double {
        guard end > start else { return t >= end ? 1 : 0 }
        return min(1, max(0, (t - start) / (end - start)))
    }

    /// Cubic ease-out, `1 - (1 - x)^3`, with `x` clamped to 0...1.
    static func easeOut(_ x: Double) -> Double {
        let clamped = min(1, max(0, x))
        let inverse = 1 - clamped
        return 1 - inverse * inverse * inverse
    }

    /// Rises from 0 at `start` to 1 at `peak`, then falls back to 0 at `end`.
    static func pulse(_ t: Double, _ start: Double, _ peak: Double, _ end: Double) -> Double {
        ramp(t, start, peak) * (1 - ramp(t, peak, end))
    }

    static func lerp(_ from: Double, _ to: Double, _ amount: Double) -> Double {
        from + (to - from) * amount
    }

    /// Duration of the reduced-motion fade.
    static let reducedFadeDuration = 0.2
}

/// The Home opening sequence from the Re:Phase prototype: title, veil clearing, seven staggered
/// layers, then a reflection sweep, glass sheen, and flare. Times are seconds from the start.
struct OpeningTimeline {
    static let layerCount = 7
    static let titleInStart = 0.08
    static let titleInEnd = 1.5
    static let titleOutStart = 3.0
    static let titleOutEnd = 3.6
    static let veilClearStart = 3.0
    static let veilClearEnd = 4.15
    static let layerStart = 3.08
    static let layerStagger = 0.085
    static let layerDuration = 0.87
    static let reflection = (start: 3.26, peak: 3.82, end: 4.52)
    static let glass = (start: 3.1, peak: 3.5, end: 4.15, maxOpacity: 0.55)
    static let flare = (start: 3.35, peak: 4.02, end: 4.95, maxOpacity: 0.8)
    static let settledAt = 4.9

    struct Layer: Equatable {
        var opacity: Double
        var xOffset: Double
        var blur: Double
    }

    struct Frame: Equatable {
        var titleOpacity: Double
        var veilOpacity: Double
        var layers: [Layer]
        var reflectionOpacity: Double
        /// Horizontal travel of the reflection, in percent of its width (-95 to 95).
        var reflectionOffsetPercent: Double
        var glassOpacity: Double
        /// Horizontal travel of the glass sheen, in percent of its width (100 to -100).
        var glassOffsetPercent: Double
        var flareOpacity: Double
        var isSettled: Bool
    }

    static func layerStart(index: Int) -> Double {
        layerStart + layerStagger * Double(index)
    }

    static func frame(at t: Double, reduced: Bool = false) -> Frame {
        reduced ? reducedFrame(at: t) : fullFrame(at: t)
    }

    private static func fullFrame(at t: Double) -> Frame {
        let titleIn = TimelineMath.easeOut(TimelineMath.ramp(t, titleInStart, titleInEnd))
        let titleOut = 1 - TimelineMath.easeOut(TimelineMath.ramp(t, titleOutStart, titleOutEnd))
        let layers = (0..<layerCount).map { index -> Layer in
            let start = layerStart(index: index)
            let progress = TimelineMath.easeOut(TimelineMath.ramp(t, start, start + layerDuration))
            let from = index % 2 == 0 ? -22.0 : 19.0
            return Layer(opacity: progress, xOffset: from * (1 - progress), blur: 5 * (1 - progress))
        }
        return Frame(
            titleOpacity: max(0, titleIn * titleOut),
            veilOpacity: 1 - TimelineMath.ramp(t, veilClearStart, veilClearEnd),
            layers: layers,
            reflectionOpacity: TimelineMath.pulse(t, reflection.start, reflection.peak, reflection.end),
            reflectionOffsetPercent: -95 + 190 * TimelineMath.ramp(t, 3.2, 4.5),
            glassOpacity: TimelineMath.pulse(t, glass.start, glass.peak, glass.end) * glass.maxOpacity,
            glassOffsetPercent: 100 - 200 * TimelineMath.ramp(t, 3.0, 4.2),
            flareOpacity: TimelineMath.pulse(t, flare.start, flare.peak, flare.end) * flare.maxOpacity,
            isSettled: t >= settledAt
        )
    }

    /// Reduced motion: layers fade in over 0.2 s. No blur, offsets, veil, title, or flare.
    private static func reducedFrame(at t: Double) -> Frame {
        let fade = TimelineMath.ramp(t, 0, TimelineMath.reducedFadeDuration)
        return Frame(
            titleOpacity: 0,
            veilOpacity: 0,
            layers: Array(repeating: Layer(opacity: fade, xOffset: 0, blur: 0), count: layerCount),
            reflectionOpacity: 0,
            reflectionOffsetPercent: 0,
            glassOpacity: 0,
            glassOffsetPercent: 0,
            flareOpacity: 0,
            isSettled: fade >= 1
        )
    }
}
