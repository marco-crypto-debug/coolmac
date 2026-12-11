import Foundation

/// Real-time, allocation-free stereo Dolby-style Cinema Surround DSP processor.
/// Combines sub-bass harmonic warmth, dialogue clarity, acoustic crosstalk-widened
/// Mid-Side spatialization, multi-tap 3D theater reflections, and a peak-safe limiter.
public final class CinemaAudioDSP: @unchecked Sendable {
    private struct BiquadState {
        var b0: Float = 1
        var b1: Float = 0
        var b2: Float = 0
        var a1: Float = 0
        var a2: Float = 0
        var z1L: Float = 0
        var z2L: Float = 0
        var z1R: Float = 0
        var z2R: Float = 0

        mutating func resetDelay() {
            z1L = 0; z2L = 0; z1R = 0; z2R = 0
        }

        @inline(__always)
        mutating func process(left: Float, right: Float) -> (Float, Float) {
            let outL = b0 * left + z1L
            z1L = b1 * left - a1 * outL + z2L
            z2L = b2 * left - a2 * outL

            let outR = b0 * right + z1R
            z1R = b1 * right - a1 * outR + z2R
            z2R = b2 * right - a2 * outR
            return (outL, outR)
        }

        static func lowShelf(sampleRate: Double, freq: Double, gainDB: Double, q: Double) -> BiquadState {
            let a = pow(10.0, gainDB / 40.0)
            let w0 = 2.0 * Double.pi * freq / sampleRate
            let cosW0 = cos(w0)
            let sinW0 = sin(w0)
            let alpha = sinW0 / (2.0 * q)
            let twoSqrtAAlpha = 2.0 * sqrt(a) * alpha

            let b0 = a * ((a + 1.0) - (a - 1.0) * cosW0 + twoSqrtAAlpha)
            let b1 = 2.0 * a * ((a - 1.0) - (a + 1.0) * cosW0)
            let b2 = a * ((a + 1.0) - (a - 1.0) * cosW0 - twoSqrtAAlpha)
            let a0 = (a + 1.0) + (a - 1.0) * cosW0 + twoSqrtAAlpha
            let a1 = -2.0 * ((a - 1.0) + (a + 1.0) * cosW0)
            let a2 = (a + 1.0) + (a - 1.0) * cosW0 - twoSqrtAAlpha
            return BiquadState(
                b0: Float(b0 / a0), b1: Float(b1 / a0), b2: Float(b2 / a0),
                a1: Float(a1 / a0), a2: Float(a2 / a0)
            )
        }

        static func highShelf(sampleRate: Double, freq: Double, gainDB: Double, q: Double) -> BiquadState {
            let a = pow(10.0, gainDB / 40.0)
            let w0 = 2.0 * Double.pi * freq / sampleRate
            let cosW0 = cos(w0)
            let sinW0 = sin(w0)
            let alpha = sinW0 / (2.0 * q)
            let twoSqrtAAlpha = 2.0 * sqrt(a) * alpha

            let b0 = a * ((a + 1.0) + (a - 1.0) * cosW0 + twoSqrtAAlpha)
            let b1 = -2.0 * a * ((a - 1.0) + (a + 1.0) * cosW0)
            let b2 = a * ((a + 1.0) + (a - 1.0) * cosW0 - twoSqrtAAlpha)
            let a0 = (a + 1.0) - (a - 1.0) * cosW0 + twoSqrtAAlpha
            let a1 = 2.0 * ((a - 1.0) - (a + 1.0) * cosW0)
            let a2 = (a + 1.0) - (a - 1.0) * cosW0 - twoSqrtAAlpha
            return BiquadState(
                b0: Float(b0 / a0), b1: Float(b1 / a0), b2: Float(b2 / a0),
                a1: Float(a1 / a0), a2: Float(a2 / a0)
            )
        }

        static func peaking(sampleRate: Double, freq: Double, gainDB: Double, q: Double) -> BiquadState {
            let a = pow(10.0, gainDB / 40.0)
            let w0 = 2.0 * Double.pi * freq / sampleRate
            let cosW0 = cos(w0)
            let sinW0 = sin(w0)
            let alpha = sinW0 / (2.0 * q)

            let b0 = 1.0 + alpha * a
            let b1 = -2.0 * cosW0
            let b2 = 1.0 - alpha * a
            let a0 = 1.0 + alpha / a
            let a1 = -2.0 * cosW0
            let a2 = 1.0 - alpha / a
            return BiquadState(
                b0: Float(b0 / a0), b1: Float(b1 / a0), b2: Float(b2 / a0),
                a1: Float(a1 / a0), a2: Float(a2 / a0)
            )
        }
    }

    public private(set) var sampleRate: Double
    public var isBypassed: Bool = false

    private var _intensity: Float = 1.0
    private var smoothedIntensity: Float = 1.0
    private var intensitySmoothCoeff: Float = 0.0014

    /// Spatial surround & Cinema EQ effect intensity in `0.0...1.0` (`0.0` = transparent dry, `1.0` = full Cinema Surround).
    public var intensity: Float {
        get { _intensity }
        set {
            guard newValue.isFinite else { return }
            _intensity = max(0.0, min(1.0, newValue))
        }
    }

    // Strong Dolby-inspired Cinema Surround tuning constants
    private let spatialSideGain: Float = 2.05
    private let crosstalkCancelGain: Float = 0.14
    private let bassHarmonicMix: Float = 0.18
    private let reflectionWet: Float = 0.24
    private let reflectionFeedback: Float = 0.18
    private let makeupGain: Float = 1.28 // ~+2.1 dB cinema presence
    private let limiterCeiling: Float = 0.94 // -0.54 dBFS safety ceiling

    // EQ stages
    private var bassShelf = BiquadState()
    private var mudCut = BiquadState()
    private var dialoguePresence = BiquadState()
    private var airShelf = BiquadState()

    // One-pole 140 Hz crossover so sub-bass stays tight & centered while highs widen dramatically
    private var xoverAlpha: Float = 0.018
    private var lowLPStateL: Float = 0
    private var lowLPStateR: Float = 0

    // Fixed-size pre-allocated delay lines (8192 samples = ~170 ms @ 48 kHz, ~42 ms @ 192 kHz)
    private static let maxDelaySamples = 8192
    private var delayBufL: UnsafeMutablePointer<Float>
    private var delayBufR: UnsafeMutablePointer<Float>
    private var delayWriteIdx: Int = 0

    // Micro-delay for acoustic crosstalk expansion (~0.35 ms) + 4-tap 3D theater room reflections
    private var xtcTap: Int = 17
    private var reflTap1L: Int = 442   // ~9.2 ms
    private var reflTap1R: Int = 739   // ~15.4 ms
    private var reflTap2L: Int = 1094  // ~22.8 ms
    private var reflTap2R: Int = 1512  // ~31.5 ms
    private var reflDampAlpha: Float = 0.50
    private var reflLPStateL: Float = 0
    private var reflLPStateR: Float = 0

    // Smooth envelope limiter state
    private var limiterEnv: Float = 0
    private var limiterAttackCoeff: Float = 0.1
    private var limiterReleaseCoeff: Float = 0.001

    // Click-free fade-in on start/reset
    private var fadeSamplesRemaining: Int = 0
    private var fadeTotalSamples: Int = 1

    public init(sampleRate: Double = 48_000.0) {
        self.sampleRate = max(8_000.0, min(192_000.0, sampleRate))
        self.delayBufL = .allocate(capacity: Self.maxDelaySamples)
        self.delayBufR = .allocate(capacity: Self.maxDelaySamples)
        self.delayBufL.initialize(repeating: 0, count: Self.maxDelaySamples)
        self.delayBufR.initialize(repeating: 0, count: Self.maxDelaySamples)
        configureCoefficients(for: self.sampleRate)
    }

    deinit {
        delayBufL.deallocate()
        delayBufR.deallocate()
    }

    public func reset(sampleRate: Double) {
        let clamped = max(8_000.0, min(192_000.0, sampleRate))
        self.sampleRate = clamped
        configureCoefficients(for: clamped)
        bassShelf.resetDelay()
        mudCut.resetDelay()
        dialoguePresence.resetDelay()
        airShelf.resetDelay()
        lowLPStateL = 0
        lowLPStateR = 0
        reflLPStateL = 0
        reflLPStateR = 0
        limiterEnv = 0
        smoothedIntensity = _intensity
        delayWriteIdx = 0
        delayBufL.update(repeating: 0, count: Self.maxDelaySamples)
        delayBufR.update(repeating: 0, count: Self.maxDelaySamples)
        fadeTotalSamples = max(1, Int(clamped * 0.025)) // 25 ms fade-in
        fadeSamplesRemaining = fadeTotalSamples
    }

    private func configureCoefficients(for sr: Double) {
        let nyquistSafe = sr * 0.45
        bassShelf = BiquadState.lowShelf(sampleRate: sr, freq: min(85.0, nyquistSafe), gainDB: 6.5, q: 0.75)
        mudCut = BiquadState.peaking(sampleRate: sr, freq: min(260.0, nyquistSafe), gainDB: -2.4, q: 1.0)
        dialoguePresence = BiquadState.peaking(sampleRate: sr, freq: min(2600.0, nyquistSafe), gainDB: 3.4, q: 0.95)
        airShelf = BiquadState.highShelf(sampleRate: sr, freq: min(10000.0, nyquistSafe), gainDB: 4.2, q: 0.70)

        xoverAlpha = Float(1.0 - exp(-2.0 * Double.pi * 140.0 / sr))
        reflDampAlpha = Float(1.0 - exp(-2.0 * Double.pi * 5500.0 / sr))

        // Acoustic crosstalk cancellation micro-delay (~0.35 ms) + 4-tap asymmetric theater reflections
        let maxTap = Self.maxDelaySamples - 2
        xtcTap = max(1, min(maxTap, Int(round(sr * 0.00035))))
        reflTap1L = max(1, min(maxTap, Int(round(sr * 0.0092))))
        reflTap1R = max(1, min(maxTap, Int(round(sr * 0.0154))))
        reflTap2L = max(1, min(maxTap, Int(round(sr * 0.0228))))
        reflTap2R = max(1, min(maxTap, Int(round(sr * 0.0315))))

        limiterAttackCoeff = Float(1.0 - exp(-1.0 / max(1.0, sr * 0.0005)))  // 0.5 ms attack
        limiterReleaseCoeff = Float(1.0 - exp(-1.0 / max(1.0, sr * 0.065)))  // 65 ms release
        intensitySmoothCoeff = Float(1.0 - exp(-1.0 / max(1.0, sr * 0.015))) // 15 ms zipper-free ramp

        fadeTotalSamples = max(1, Int(sr * 0.025))
        fadeSamplesRemaining = fadeTotalSamples
    }

    /// Processes non-interleaved (planar) stereo Float32 buffers in-place or out-of-place.
    public func processPlanar(
        inLeft: UnsafePointer<Float>,
        inRight: UnsafePointer<Float>,
        outLeft: UnsafeMutablePointer<Float>,
        outRight: UnsafeMutablePointer<Float>,
        frameCount: Int
    ) {
        guard frameCount > 0 else { return }
        if isBypassed {
            if outLeft != inLeft { outLeft.update(from: inLeft, count: frameCount) }
            if outRight != inRight { outRight.update(from: inRight, count: frameCount) }
            return
        }

        for i in 0..<frameCount {
            let (l, r) = processSample(left: inLeft[i], right: inRight[i])
            outLeft[i] = l
            outRight[i] = r
        }
    }

    /// Processes interleaved stereo Float32 buffers (L, R, L, R, ...).
    public func processInterleaved(
        input: UnsafePointer<Float>,
        output: UnsafeMutablePointer<Float>,
        frameCount: Int
    ) {
        guard frameCount > 0 else { return }
        if isBypassed {
            if output != input { output.update(from: input, count: frameCount * 2) }
            return
        }

        for i in 0..<frameCount {
            let idx = i &* 2
            let (l, r) = processSample(left: input[idx], right: input[idx &+ 1])
            output[idx] = l
            output[idx &+ 1] = r
        }
    }

    @inline(__always)
    private func processSample(left rawL: Float, right rawR: Float) -> (Float, Float) {
        let inL = rawL.isFinite ? rawL : 0
        let inR = rawR.isFinite ? rawR : 0

        let targetIntensity = _intensity
        smoothedIntensity += intensitySmoothCoeff * (targetIntensity - smoothedIntensity)
        let amt = smoothedIntensity

        // 1. 4-stage Dolby-style Cinema EQ (deep sub-bass, clean low-mid scoop, dialogue focus, Atmos air)
        var (eqL, eqR) = bassShelf.process(left: inL, right: inR)
        (eqL, eqR) = mudCut.process(left: eqL, right: eqR)
        (eqL, eqR) = dialoguePresence.process(left: eqL, right: eqR)
        (eqL, eqR) = airShelf.process(left: eqL, right: eqR)
        let l = inL + (eqL - inL) * amt
        let r = inR + (eqR - inR) * amt

        // 2. Split < 140 Hz sub-bass (centered + harmonic warmth) vs > 140 Hz spatial field
        lowLPStateL += xoverAlpha * (l - lowLPStateL)
        lowLPStateR += xoverAlpha * (r - lowLPStateR)
        let monoLow = 0.5 * (lowLPStateL + lowLPStateR)
        let bassHarm = bassHarmonicMix * amt
        let centeredLowL = lowLPStateL + (monoLow - lowLPStateL) * amt
        let centeredLowR = lowLPStateR + (monoLow - lowLPStateR) * amt
        let harmonicWarmth = bassHarm * tanhf(monoLow * 1.8)
        let warmLowL = centeredLowL + harmonicWarmth
        let warmLowR = centeredLowR + harmonicWarmth
        let highL = l - lowLPStateL
        let highR = r - lowLPStateR

        // 3. Strong Mid-Side stereo expansion on highs scaled by intensity
        let sideGain = 1.0 + (spatialSideGain - 1.0) * amt
        let midHigh = 0.5 * (highL + highR)
        let sideHigh = 0.5 * (highL - highR) * sideGain
        let expandedHighL = midHigh + sideHigh
        let expandedHighR = midHigh - sideHigh

        // 4. Acoustic crosstalk expansion (0.35 ms out-of-phase cross-feed) + 4-tap 3D theater reflections
        let mask = Self.maxDelaySamples - 1
        let xtcIdx = (delayWriteIdx &- xtcTap) & mask
        let xtcGain = crosstalkCancelGain * amt
        let xtcL = expandedHighL - xtcGain * delayBufR[xtcIdx]
        let xtcR = expandedHighR - xtcGain * delayBufL[xtcIdx]

        let tap1L = delayBufR[(delayWriteIdx &- reflTap1L) & mask]
        let tap1R = delayBufL[(delayWriteIdx &- reflTap1R) & mask]
        let tap2L = delayBufL[(delayWriteIdx &- reflTap2L) & mask]
        let tap2R = delayBufR[(delayWriteIdx &- reflTap2R) & mask]

        let earlyL = 0.62 * tap1L - 0.38 * tap2L
        let earlyR = 0.62 * tap1R - 0.38 * tap2R
        reflLPStateL += reflDampAlpha * (earlyL - reflLPStateL)
        reflLPStateR += reflDampAlpha * (earlyR - reflLPStateR)

        // Write spatial highs + subtle damped feedback into delay ring
        let reflFb = reflectionFeedback * amt
        delayBufL[delayWriteIdx] = expandedHighL + reflFb * reflLPStateR
        delayBufR[delayWriteIdx] = expandedHighR + reflFb * reflLPStateL
        delayWriteIdx = (delayWriteIdx &+ 1) & mask

        let reflMix = reflectionWet * amt
        let makeup = 1.0 + (makeupGain - 1.0) * amt
        var outL = (warmLowL + xtcL + reflMix * reflLPStateL) * makeup
        var outR = (warmLowR + xtcR + reflMix * reflLPStateR) * makeup

        // 5. Peak-safe envelope limiter + C1-continuous soft-knee saturation (never clips or crackles)
        let peak = max(abs(outL), abs(outR))
        let coeff = peak > limiterEnv ? limiterAttackCoeff : limiterReleaseCoeff
        limiterEnv += coeff * (peak - limiterEnv)
        let kneeCeiling = limiterCeiling * 0.85
        if limiterEnv > kneeCeiling {
            let gain = kneeCeiling / limiterEnv
            outL *= gain
            outR *= gain
        }
        outL = softLimitSample(outL)
        outR = softLimitSample(outR)

        // 6. Click-free fade-in blend from dry signal on start/device switch
        if fadeSamplesRemaining > 0 {
            let progress = 1.0 - Float(fadeSamplesRemaining) / Float(fadeTotalSamples)
            fadeSamplesRemaining -= 1
            outL = inL + (outL - inL) * progress
            outR = inR + (outR - inR) * progress
        }

        return (outL, outR)
    }

    @inline(__always)
    private func softLimitSample(_ x: Float) -> Float {
        let knee = limiterCeiling * 0.75
        let ax = abs(x)
        guard ax > knee else { return x }
        let headroom = limiterCeiling - knee
        let compressed = knee + headroom * tanhf((ax - knee) / headroom)
        return x >= 0 ? compressed : -compressed
    }
}
