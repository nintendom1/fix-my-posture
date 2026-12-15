import Foundation

/// Short interface sounds the app synthesizes itself, so no sample files ship for them.
enum SynthCue: String, CaseIterable {
    case menuSelect
    case menuBack
    case tabSwitch
    case storyContinue
    case transitionSweep
    case titleShimmer
    case dialogueAdvance
    case focusBlur
    case toggle
    case error
    case scorePoint
    case gradeReveal
    case setCompleted
    case restStarted
    case workoutCompleted
}

/// Pure, deterministic renderer for `SynthCue`. Every cue is mono, peaks at `peakAmplitude` (about -13 dBFS), or at
/// `menuPeakAmplitude` (about -22 dBFS) for the menu cues that play on nearly every tap, and fades in and out over
/// 1 ms so it never clicks. Noise comes from a seeded LCG, never from `random()`.
enum SynthEffects {
    static let peakAmplitude: Float = 0.22
    static let menuPeakAmplitude: Float = 0.08
    static let fadeSeconds = 0.001
    /// The menu cues swell in over this long, so they have no click-like onset.
    static let menuAttackSeconds = 0.015

    static func peak(of cue: SynthCue) -> Float {
        switch cue {
        case .menuSelect, .menuBack, .tabSwitch: return menuPeakAmplitude
        default: return peakAmplitude
        }
    }

    /// Length of each cue in seconds.
    static func duration(of cue: SynthCue) -> Double {
        switch cue {
        case .menuSelect, .menuBack, .tabSwitch: return 0.070
        case .storyContinue: return 1.2
        case .transitionSweep: return 0.9
        case .titleShimmer: return 2.0
        case .dialogueAdvance: return 0.035
        case .focusBlur: return 0.5
        case .toggle: return 0.025
        case .error: return 0.240
        case .scorePoint: return 0.180
        case .gradeReveal: return 0.740
        case .setCompleted: return 0.35
        case .restStarted: return 0.35
        case .workoutCompleted: return 0.8
        }
    }

    static func render(cue: SynthCue, sampleRate: Double) -> [Float] {
        let count = max(1, Int((duration(of: cue) * sampleRate).rounded()))
        var buffer = [Double](repeating: 0, count: count)
        var context = Context(sampleRate: sampleRate, count: count)

        switch cue {
        case .menuSelect:
            context.soft(&buffer, from: 440, to: 554.37, length: 0.070, attack: menuAttackSeconds)
        case .menuBack:
            context.soft(&buffer, from: 554.37, to: 440, length: 0.070, attack: menuAttackSeconds)
        case .tabSwitch:
            context.soft(&buffer, from: 392, to: 392, length: 0.070, attack: menuAttackSeconds)
        case .storyContinue:
            for frequency in [659.26, 987.77, 1318.51] {
                context.note(&buffer, frequency: frequency, start: 0, length: 1.2, decayTau: 0.3, gain: 1)
            }
        case .transitionSweep:
            context.sweep(&buffer, from: 400, to: 4000, length: 0.9)
        case .titleShimmer:
            context.shimmer(&buffer, partials: [2093, 2637, 3136, 3951, 4186], length: 2.0)
        case .dialogueAdvance:
            context.note(&buffer, frequency: 1040, start: 0, length: 0.035, decayTau: 0.012)
        case .focusBlur:
            context.swell(&buffer, frequency: 110, length: 0.5)
        case .toggle:
            context.note(&buffer, frequency: 1800, start: 0, length: 0.025, decayTau: 0.006)
        case .error:
            context.note(&buffer, frequency: 220, start: 0, length: 0.120, decayTau: 0.05)
            context.note(&buffer, frequency: 165, start: 0.120, length: 0.120, decayTau: 0.05)
        case .scorePoint:
            context.note(&buffer, frequency: 523.25, start: 0, length: 0.090, decayTau: 0.04)
            context.note(&buffer, frequency: 659.26, start: 0.090, length: 0.090, decayTau: 0.04)
        case .gradeReveal:
            let notes = [523.25, 659.26, 783.99, 1046.50]
            for (index, frequency) in notes.enumerated() {
                let start = Double(index) * 0.110
                // Each note rings on until the end, so the last one supplies the decay tail.
                context.note(&buffer, frequency: frequency, start: start, length: 0.74 - start, decayTau: 0.12)
            }
        case .setCompleted:
            context.note(&buffer, frequency: 784, start: 0, length: 0.35, decayTau: 0.09)
            context.note(&buffer, frequency: 1568, start: 0, length: 0.35, decayTau: 0.06, gain: 0.3)
        case .restStarted:
            context.note(&buffer, frequency: 523.25, start: 0, length: 0.35, decayTau: 0.09)
            context.note(&buffer, frequency: 1046.5, start: 0, length: 0.35, decayTau: 0.06, gain: 0.3)
        case .workoutCompleted:
            context.note(&buffer, frequency: 659.26, start: 0, length: 0.8, decayTau: 0.2)
            context.note(&buffer, frequency: 987.77, start: 0.08, length: 0.72, decayTau: 0.2, gain: 0.7)
            context.note(&buffer, frequency: 1318.51, start: 0.16, length: 0.64, decayTau: 0.2, gain: 0.5)
        }

        return finish(buffer, sampleRate: sampleRate, peakAmplitude: peak(of: cue))
    }

    /// Applies the 1 ms edge fades, then scales so the peak is exactly `peakAmplitude`.
    private static func finish(_ samples: [Double], sampleRate: Double, peakAmplitude: Float) -> [Float] {
        var result = samples
        let fadeCount = max(2, Int((fadeSeconds * sampleRate).rounded()))
        for index in 0..<min(fadeCount, result.count) {
            let gain = Double(index) / Double(fadeCount)
            result[index] *= gain
            result[result.count - 1 - index] *= gain
        }
        let peak = result.reduce(0) { max($0, abs($1)) }
        guard peak > 0, peak.isFinite else { return [Float](repeating: 0, count: result.count) }
        let scale = Double(peakAmplitude) / peak
        return result.map { Float($0 * scale) }
    }

    /// Fixed-seed linear congruential generator.
    private struct LCG {
        var state: UInt64
        mutating func nextUnit() -> Double {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Double(state >> 11) / Double(1 << 53)
        }
        mutating func nextSigned() -> Double { nextUnit() * 2 - 1 }
    }

    private struct Context {
        let sampleRate: Double
        let count: Int
        var rng = LCG(state: 0x5EED_CAFE_F00D)

        init(sampleRate: Double, count: Int) {
            self.sampleRate = sampleRate
            self.count = count
        }

        /// A sine with a 1 ms attack and an exponential decay, mixed into `buffer`.
        mutating func note(
            _ buffer: inout [Double], frequency: Double, start: Double, length: Double,
            decayTau: Double, gain: Double = 1, phase: Double = 0
        ) {
            let first = Int(start * sampleRate)
            let last = min(count, first + Int(length * sampleRate))
            guard first < last else { return }
            let attack = max(1, Int(0.001 * sampleRate))
            // A short release so a note that stops at the next note's start never clicks.
            let release = max(1, min(last - first, Int(0.003 * sampleRate)))
            for index in first..<last {
                let time = Double(index - first) / sampleRate
                let tail = min(1, Double(last - index) / Double(release))
                let envelope = exp(-time / decayTau) * min(1, Double(index - first) / Double(attack)) * tail
                buffer[index] += gain * envelope * sin(2 * .pi * frequency * time + phase)
            }
        }

        /// A rounded sine that swells in and out on raised cosines, gliding evenly from one pitch to the other.
        mutating func soft(_ buffer: inout [Double], from: Double, to: Double, length: Double, attack: Double) {
            let last = min(count, Int(length * sampleRate))
            var phase = 0.0
            for index in 0..<last {
                let time = Double(index) / sampleRate
                let envelope = time < attack
                    ? 0.5 - 0.5 * cos(.pi * time / attack)
                    : 0.5 + 0.5 * cos(.pi * (time - attack) / (length - attack))
                buffer[index] += envelope * sin(phase)
                phase += 2 * .pi * (from + (to - from) * time / length) / sampleRate
            }
        }

        /// Noise through a state-variable band-pass whose center glides exponentially.
        mutating func sweep(_ buffer: inout [Double], from: Double, to: Double, length: Double) {
            let last = min(count, Int(length * sampleRate))
            var low = 0.0
            var band = 0.0
            let damping = 0.35
            for index in 0..<last {
                let progress = Double(index) / Double(last)
                let center = from * pow(to / from, progress)
                let coefficient = 2 * sin(.pi * center / sampleRate)
                let input = rng.nextSigned()
                low += coefficient * band
                let high = input - low - damping * band
                band += coefficient * high
                let attack = min(1, progress / 0.25)
                let release = min(1, (1 - progress) / 0.25)
                buffer[index] += band * attack * release
            }
        }

        /// Sustained high partials with seeded phases and a slow swell then decay.
        mutating func shimmer(_ buffer: inout [Double], partials: [Double], length: Double) {
            let last = min(count, Int(length * sampleRate))
            let phases = partials.map { _ in rng.nextUnit() * 2 * .pi }
            for index in 0..<last {
                let time = Double(index) / sampleRate
                let progress = time / length
                let swell = pow(sin(.pi * min(1, progress * 1.0)), 2) * exp(-progress * 1.5)
                var sum = 0.0
                for (partial, phase) in zip(partials, phases) {
                    sum += sin(2 * .pi * partial * time + phase)
                }
                buffer[index] += sum * swell
            }
        }

        /// A low sine with a soft raised-cosine attack and release.
        mutating func swell(_ buffer: inout [Double], frequency: Double, length: Double) {
            let last = min(count, Int(length * sampleRate))
            for index in 0..<last {
                let time = Double(index) / sampleRate
                let envelope = pow(sin(.pi * time / length), 2)
                buffer[index] += envelope * sin(2 * .pi * frequency * time)
            }
        }
    }
}
