import Foundation

/// Real-time, allocation-free adaptive spatial DSP processor.
/// Automatically routes between:
/// - Headphone Virtual Room (BRIR): STFT Direct-Ambient coherence split + 4-ch True-Stereo
///   partitioned FFT BRIR convolution (built-in Studio/Cinema/Live rooms or custom WAV).
/// - Headphone Apple Spatial: mode-tuned EQ + bass control feeding native AUSpatialMixer.
/// - Speaker RACE XTC: <200 Hz bass bypass + 200 Hz–4.5 kHz recursive fractional-delay RACE XTC
///   + >4.5 kHz gentle air width + 6-tap room envelopment.
public final class CinemaAudioDSP: @unchecked Sendable {
    private struct BiquadCoeffs {
        var b0: Float = 1
        var b1: Float = 0
        var b2: Float = 0
        var a1: Float = 0
        var a2: Float = 0

        static func lowShelf(sampleRate: Double, freq: Double, gainDB: Double, q: Double) -> BiquadCoeffs {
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
            return BiquadCoeffs(
                b0: Float(b0 / a0), b1: Float(b1 / a0), b2: Float(b2 / a0),
                a1: Float(a1 / a0), a2: Float(a2 / a0)
            )
        }

        static func highShelf(sampleRate: Double, freq: Double, gainDB: Double, q: Double) -> BiquadCoeffs {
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
            return BiquadCoeffs(
                b0: Float(b0 / a0), b1: Float(b1 / a0), b2: Float(b2 / a0),
                a1: Float(a1 / a0), a2: Float(a2 / a0)
            )
        }

        static func peaking(sampleRate: Double, freq: Double, gainDB: Double, q: Double) -> BiquadCoeffs {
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
            return BiquadCoeffs(
                b0: Float(b0 / a0), b1: Float(b1 / a0), b2: Float(b2 / a0),
                a1: Float(a1 / a0), a2: Float(a2 / a0)
            )
        }
    }

    private struct BiquadState {
        var coeffs = BiquadCoeffs()
        var z1L: Float = 0
        var z2L: Float = 0
        var z1R: Float = 0
        var z2R: Float = 0

        mutating func resetDelay() {
            z1L = 0; z2L = 0; z1R = 0; z2R = 0
        }

        @inline(__always)
        mutating func process(left: Float, right: Float) -> (Float, Float) {
            let outL = coeffs.b0 * left + z1L
            z1L = coeffs.b1 * left - coeffs.a1 * outL + z2L
            z2L = coeffs.b2 * left - coeffs.a2 * outL

            let outR = coeffs.b0 * right + z1R
            z1R = coeffs.b1 * right - coeffs.a1 * outR + z2R
            z2R = coeffs.b2 * right - coeffs.a2 * outR
            return (outL, outR)
        }
    }

    private struct ModeEQBank {
        var bass = BiquadCoeffs()
        var mud = BiquadCoeffs()
        var presence = BiquadCoeffs()
        var air = BiquadCoeffs()

        static func build(for mode: CinemaSoundMode, sampleRate sr: Double) -> ModeEQBank {
            let t = CinemaModeTuning.tuning(for: mode)
            let nyquistSafe = sr * 0.45
            return ModeEQBank(
                bass: .lowShelf(sampleRate: sr, freq: min(t.bassFreq, nyquistSafe), gainDB: t.bassGainDB, q: 0.75),
                mud: .peaking(sampleRate: sr, freq: min(t.mudFreq, nyquistSafe), gainDB: t.mudGainDB, q: 1.0),
                presence: .peaking(sampleRate: sr, freq: min(t.presenceFreq, nyquistSafe), gainDB: t.presenceGainDB, q: 0.95),
                air: .highShelf(sampleRate: sr, freq: min(t.airFreq, nyquistSafe), gainDB: t.airGainDB, q: 0.70)
            )
        }
    }

    private struct PinkNoiseGenerator {
        private var rngState: UInt32 = 0x2468_ACE1
        private var b0: Float = 0
        private var b1: Float = 0
        private var b2: Float = 0
        private var b3: Float = 0
        private var b4: Float = 0
        private var b5: Float = 0
        private var b6: Float = 0
        private var panPhase: Float = 0

        mutating func reset() {
            b0 = 0; b1 = 0; b2 = 0; b3 = 0; b4 = 0; b5 = 0; b6 = 0
            panPhase = 0
        }

        @inline(__always)
        private mutating func nextWhite() -> Float {
            var x = rngState
            x ^= x << 13
            x ^= x >> 17
            x ^= x << 5
            rngState = x
            return Float(Int32(bitPattern: x)) * (1.0 / 2_147_483_648.0)
        }

        @inline(__always)
        mutating func nextSample(tone: CinemaCalibrationTone, sampleRate: Float) -> (Float, Float) {
            let white = nextWhite()
            b0 = 0.99886 * b0 + white * 0.0555179
            b1 = 0.99332 * b1 + white * 0.0750759
            b2 = 0.96900 * b2 + white * 0.1538520
            b3 = 0.86650 * b3 + white * 0.3104856
            b4 = 0.55000 * b4 + white * 0.5329522
            b5 = -0.7616 * b5 - white * 0.0168980
            let pink = (b0 + b1 + b2 + b3 + b4 + b5 + b6 + white * 0.5362) * 0.022
            b6 = white * 0.115926

            switch tone {
            case .off:
                return (0, 0)
            case .centerCheck:
                return (pink, pink)
            case .pinkNoise:
                panPhase += (2.0 * Float.pi * 0.35) / max(8_000.0, sampleRate)
                if panPhase > 2.0 * Float.pi { panPhase -= 2.0 * Float.pi }
                let pan = 0.5 * (1.0 + sinf(panPhase))
                let gainL = cosf(pan * Float.pi * 0.5)
                let gainR = sinf(pan * Float.pi * 0.5)
                return (pink * gainL * 1.25, pink * gainR * 1.25)
            }
        }
    }

    public private(set) var sampleRate: Double
    public var isBypassed: Bool = false

    private var _intensity: Float = 1.0
    private var smoothedIntensity: Float = 1.0
    private var paramSmoothCoeff: Float = 0.0014

    public var intensity: Float {
        get { _intensity }
        set {
            guard newValue.isFinite else { return }
            _intensity = max(0.0, min(1.0, newValue))
        }
    }

    private var _mode: CinemaSoundMode = .unified
    private var appliedMode: CinemaSoundMode = .unified

    public var mode: CinemaSoundMode {
        get { _mode }
        set { _mode = newValue }
    }

    /// True when the active output route is headphones (wired or wireless).
    public var isHeadphoneOutput: Bool = false

    private var _virtualRoomPreset: VirtualRoomPreset = .cinemaHall
    public var virtualRoomPreset: VirtualRoomPreset {
        get { _virtualRoomPreset }
        set {
            guard newValue != _virtualRoomPreset else { return }
            _virtualRoomPreset = newValue
            refreshActiveBRIRKernel()
        }
    }

    private var customBRIRKernel: TrueStereoBRIRKernel? = nil

    private var _xtcEnabled: Bool = true
    private var smoothedXTCEnable: Float = 1.0

    public var xtcEnabled: Bool {
        get { _xtcEnabled }
        set { _xtcEnabled = newValue }
    }

    private var _xtcDelaySeconds: Double = CinemaAcousticMath.raceDelaySeconds(
        outputCategory: .builtInSpeakers,
        listeningDistanceCm: CinemaAcousticMath.defaultListeningDistanceCm
    )
    private var smoothedRaceDelaySamples: Float = 8.0

    public var xtcDelaySeconds: Double {
        get { _xtcDelaySeconds }
        set {
            guard newValue.isFinite else { return }
            _xtcDelaySeconds = max(CinemaAcousticMath.minXTCDelaySeconds, min(CinemaAcousticMath.maxXTCDelaySeconds, newValue))
        }
    }

    private var _calibrationTone: CinemaCalibrationTone = .off
    public var calibrationTone: CinemaCalibrationTone {
        get { _calibrationTone }
        set { _calibrationTone = newValue }
    }

    public private(set) var recentInputPeak: Float = 0

    // Smoothed gains for click-free transitions
    private var smoothedSideGain: Float = 2.15
    private var smoothedRaceGain: Float = 0.60
    private var smoothedReflWet: Float = 0.24
    private var smoothedReflFb: Float = 0.18
    private var smoothedBassHarm: Float = 0.10
    private var smoothedMakeup: Float = 1.20

    private let limiterCeiling: Float = 0.94

    // Precomputed unified EQ bank
    private var unifiedEQ = ModeEQBank()

    // Active EQ filter state
    private var bassShelf = BiquadState()
    private var mudCut = BiquadState()
    private var dialoguePresence = BiquadState()
    private var airShelf = BiquadState()

    // Headphone Virtual Room BRIR + STFT Direct-Ambient engines
    private let stftSplitter: STFTDirectAmbientSplitter
    private let brirConvolver: PartitionedTrueStereoConvolver
    private var hpBassAlpha: Float = 0.015
    private var hpLowL: Float = 0
    private var hpLowR: Float = 0

    // Speaker 3-band crossover states (<200 Hz bass, 200 Hz–4.5 kHz strict RACE XTC, >4.5 kHz air)
    private var xoverLowAlpha: Float = 0.025
    private var xoverHighAlpha: Float = 0.44
    private var lowLPStateL: Float = 0
    private var lowLPStateR: Float = 0
    private var midLPStateL: Float = 0
    private var midLPStateR: Float = 0

    // Dedicated RACE recursive delay ring buffer
    private static let raceDelayCapacity = 512
    private static let raceDelayMask = raceDelayCapacity - 1
    private var raceBufL: UnsafeMutablePointer<Float>
    private var raceBufR: UnsafeMutablePointer<Float>
    private var raceWriteIdx: Int = 0
    private var raceDampAlpha: Float = 0.48
    private var raceLPStateL: Float = 0
    private var raceLPStateR: Float = 0

    // 6-tap asymmetric 3D room envelopment reflection ring (speakers)
    private static let maxDelaySamples = 8192
    private var delayBufL: UnsafeMutablePointer<Float>
    private var delayBufR: UnsafeMutablePointer<Float>
    private var delayWriteIdx: Int = 0
    private var reflTap1L: Int = 360
    private var reflTap1R: Int = 566
    private var reflTap2L: Int = 888
    private var reflTap2R: Int = 1267
    private var reflTap3L: Int = 1620
    private var reflTap3R: Int = 2040
    private var reflDampAlpha: Float = 0.50
    private var reflLPStateL: Float = 0
    private var reflLPStateR: Float = 0

    // Smooth envelope limiter state
    private var limiterEnv: Float = 0
    private var limiterAttackCoeff: Float = 0.1
    private var limiterReleaseCoeff: Float = 0.001

    // Calibration generator
    private var noiseGen = PinkNoiseGenerator()

    // Click-free fade-in on start/reset
    private var fadeSamplesRemaining: Int = 0
    private var fadeTotalSamples: Int = 1

    public init(sampleRate: Double = 48_000.0) {
        let clamped = max(8_000.0, min(192_000.0, sampleRate))
        self.sampleRate = clamped
        self.stftSplitter = STFTDirectAmbientSplitter()
        let initialKernel = VirtualRoomBRIRSynthesizer.synthesize(preset: .cinemaHall, sampleRate: clamped)
        self.brirConvolver = PartitionedTrueStereoConvolver(kernel: initialKernel)

        self.raceBufL = .allocate(capacity: Self.raceDelayCapacity)
        self.raceBufR = .allocate(capacity: Self.raceDelayCapacity)
        self.raceBufL.initialize(repeating: 0, count: Self.raceDelayCapacity)
        self.raceBufR.initialize(repeating: 0, count: Self.raceDelayCapacity)

        self.delayBufL = .allocate(capacity: Self.maxDelaySamples)
        self.delayBufR = .allocate(capacity: Self.maxDelaySamples)
        self.delayBufL.initialize(repeating: 0, count: Self.maxDelaySamples)
        self.delayBufR.initialize(repeating: 0, count: Self.maxDelaySamples)

        configureCoefficients(for: clamped)
        snapSmoothedTargets()
    }

    deinit {
        raceBufL.deallocate()
        raceBufR.deallocate()
        delayBufL.deallocate()
        delayBufR.deallocate()
    }

    public func loadCustomBRIRKernel(_ kernel: TrueStereoBRIRKernel?) {
        customBRIRKernel = kernel
        if _virtualRoomPreset == .customWAV || kernel != nil {
            refreshActiveBRIRKernel()
        }
    }

    private func refreshActiveBRIRKernel() {
        if _virtualRoomPreset == .customWAV, let custom = customBRIRKernel {
            brirConvolver.updateKernel(custom)
        } else {
            let synth = VirtualRoomBRIRSynthesizer.synthesize(preset: _virtualRoomPreset, sampleRate: sampleRate)
            brirConvolver.updateKernel(synth)
        }
    }

    public func reset(sampleRate: Double) {
        let clamped = max(8_000.0, min(192_000.0, sampleRate))
        let rateChanged = abs(clamped - self.sampleRate) > 1.0
        self.sampleRate = clamped
        configureCoefficients(for: clamped)
        bassShelf.resetDelay()
        mudCut.resetDelay()
        dialoguePresence.resetDelay()
        airShelf.resetDelay()
        hpLowL = 0
        hpLowR = 0
        lowLPStateL = 0
        lowLPStateR = 0
        midLPStateL = 0
        midLPStateR = 0
        raceLPStateL = 0
        raceLPStateR = 0
        reflLPStateL = 0
        reflLPStateR = 0
        limiterEnv = 0
        recentInputPeak = 0
        noiseGen.reset()
        stftSplitter.reset()
        if rateChanged {
            refreshActiveBRIRKernel()
        }
        brirConvolver.reset()
        snapSmoothedTargets()

        raceWriteIdx = 0
        raceBufL.update(repeating: 0, count: Self.raceDelayCapacity)
        raceBufR.update(repeating: 0, count: Self.raceDelayCapacity)

        delayWriteIdx = 0
        delayBufL.update(repeating: 0, count: Self.maxDelaySamples)
        delayBufR.update(repeating: 0, count: Self.maxDelaySamples)

        fadeTotalSamples = max(1, Int(clamped * 0.025))
        fadeSamplesRemaining = fadeTotalSamples
    }

    private func snapSmoothedTargets() {
        let t = CinemaModeTuning.tuning(for: _mode)
        appliedMode = _mode
        applyEQBank(for: _mode)
        smoothedIntensity = _intensity
        smoothedXTCEnable = _xtcEnabled ? 1.0 : 0.0
        smoothedRaceDelaySamples = clampedRaceDelaySamples(for: _xtcDelaySeconds)
        smoothedSideGain = t.spatialSideGain
        smoothedRaceGain = t.raceFeedbackGain
        smoothedReflWet = t.reflectionWet
        smoothedReflFb = t.reflectionFeedback
        smoothedBassHarm = t.bassHarmonicMix
        smoothedMakeup = t.makeupGain
    }

    private func configureCoefficients(for sr: Double) {
        unifiedEQ = ModeEQBank.build(for: .unified, sampleRate: sr)
        applyEQBank(for: _mode)

        hpBassAlpha = Float(1.0 - exp(-2.0 * Double.pi * 120.0 / sr))
        xoverLowAlpha = Float(1.0 - exp(-2.0 * Double.pi * 200.0 / sr))
        // Band-split XTC: strict cancellation up to 4.5 kHz, smooth air width above
        xoverHighAlpha = Float(1.0 - exp(-2.0 * Double.pi * 4500.0 / sr))
        raceDampAlpha = Float(1.0 - exp(-2.0 * Double.pi * 4200.0 / sr))
        reflDampAlpha = Float(1.0 - exp(-2.0 * Double.pi * 5200.0 / sr))

        let maxTap = Self.maxDelaySamples - 2
        reflTap1L = max(1, min(maxTap, Int(round(sr * 0.0075))))
        reflTap1R = max(1, min(maxTap, Int(round(sr * 0.0118))))
        reflTap2L = max(1, min(maxTap, Int(round(sr * 0.0185))))
        reflTap2R = max(1, min(maxTap, Int(round(sr * 0.0264))))
        reflTap3L = max(1, min(maxTap, Int(round(sr * 0.0338))))
        reflTap3R = max(1, min(maxTap, Int(round(sr * 0.0425))))

        limiterAttackCoeff = Float(1.0 - exp(-1.0 / max(1.0, sr * 0.0004)))
        limiterReleaseCoeff = Float(1.0 - exp(-1.0 / max(1.0, sr * 0.065)))
        paramSmoothCoeff = Float(1.0 - exp(-1.0 / max(1.0, sr * 0.015)))

        fadeTotalSamples = max(1, Int(sr * 0.025))
        fadeSamplesRemaining = fadeTotalSamples
    }

    @inline(__always)
    private func applyEQBank(for mode: CinemaSoundMode) {
        let bank: ModeEQBank
        switch mode {
        case .unified: bank = unifiedEQ
        }
        bassShelf.coeffs = bank.bass
        mudCut.coeffs = bank.mud
        dialoguePresence.coeffs = bank.presence
        airShelf.coeffs = bank.air
    }

    @inline(__always)
    private func clampedRaceDelaySamples(for seconds: Double) -> Float {
        let raw = Float(seconds * sampleRate)
        return max(1.0, min(Float(Self.raceDelayCapacity - 4), raw))
    }

    @inline(__always)
    private func readRaceFractional(buffer: UnsafeMutablePointer<Float>, delaySamples: Float) -> Float {
        let intDelay = Int(delaySamples)
        let frac = delaySamples - Float(intDelay)
        let idx0 = (raceWriteIdx &- intDelay) & Self.raceDelayMask
        let idx1 = (idx0 &- 1) & Self.raceDelayMask
        let s0 = buffer[idx0]
        let s1 = buffer[idx1]
        return s0 + (s1 - s0) * frac
    }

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

        var peak: Float = 0
        for i in 0..<frameCount {
            let rawL = inLeft[i]
            let rawR = inRight[i]
            let absL = rawL.isFinite ? abs(rawL) : 0
            let absR = rawR.isFinite ? abs(rawR) : 0
            if absL > peak { peak = absL }
            if absR > peak { peak = absR }
            let (l, r) = processSample(left: rawL, right: rawR)
            outLeft[i] = l
            outRight[i] = r
        }
        recentInputPeak = peak
    }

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

        var peak: Float = 0
        for i in 0..<frameCount {
            let idx = i &* 2
            let rawL = input[idx]
            let rawR = input[idx &+ 1]
            let absL = rawL.isFinite ? abs(rawL) : 0
            let absR = rawR.isFinite ? abs(rawR) : 0
            if absL > peak { peak = absL }
            if absR > peak { peak = absR }
            let (l, r) = processSample(left: rawL, right: rawR)
            output[idx] = l
            output[idx &+ 1] = r
        }
        recentInputPeak = peak
    }

    @inline(__always)
    private func processSample(left rawL: Float, right rawR: Float) -> (Float, Float) {
        let tone = _calibrationTone
        let inL: Float
        let inR: Float
        if tone != .off {
            let (calL, calR) = noiseGen.nextSample(tone: tone, sampleRate: Float(sampleRate))
            inL = calL
            inR = calR
        } else {
            inL = rawL.isFinite ? rawL : 0
            inR = rawR.isFinite ? rawR : 0
        }

        let targetMode = _mode
        if targetMode != appliedMode {
            appliedMode = targetMode
            applyEQBank(for: targetMode)
        }

        let tuning = CinemaModeTuning.tuning(for: targetMode)
        let sc = paramSmoothCoeff
        smoothedIntensity += sc * (_intensity - smoothedIntensity)
        smoothedXTCEnable += sc * ((_xtcEnabled ? 1.0 : 0.0) - smoothedXTCEnable)
        smoothedRaceDelaySamples += sc * (clampedRaceDelaySamples(for: _xtcDelaySeconds) - smoothedRaceDelaySamples)
        smoothedSideGain += sc * (tuning.spatialSideGain - smoothedSideGain)
        smoothedRaceGain += sc * (tuning.raceFeedbackGain - smoothedRaceGain)
        smoothedReflWet += sc * (tuning.reflectionWet - smoothedReflWet)
        smoothedReflFb += sc * (tuning.reflectionFeedback - smoothedReflFb)
        smoothedBassHarm += sc * (tuning.bassHarmonicMix - smoothedBassHarm)
        smoothedMakeup += sc * (tuning.makeupGain - smoothedMakeup)

        let amt = smoothedIntensity

        // 1. Mode-tuned 4-stage EQ (Music, Movie, Podcast)
        var (eqL, eqR) = bassShelf.process(left: inL, right: inR)
        (eqL, eqR) = mudCut.process(left: eqL, right: eqR)
        (eqL, eqR) = dialoguePresence.process(left: eqL, right: eqR)
        (eqL, eqR) = airShelf.process(left: eqL, right: eqR)
        let l = inL + (eqL - inL) * amt
        let r = inR + (eqR - inR) * amt

        var outL: Float
        var outR: Float

        if isHeadphoneOutput {
            // Headphone path: tight <120 Hz bass mono + chosen binaural engine
            hpLowL += hpBassAlpha * (l - hpLowL)
            hpLowR += hpBassAlpha * (r - hpLowR)
            let monoSub = 0.5 * (hpLowL + hpLowR)
            let bassL = hpLowL + (monoSub - hpLowL) * (0.85 * amt)
            let bassR = hpLowR + (monoSub - hpLowR) * (0.85 * amt)
            let harmonicWarmth = (smoothedBassHarm * 0.65 * amt) * tanhf(monoSub * 1.6)
            let warmSubL = bassL + harmonicWarmth
            let warmSubR = bassR + harmonicWarmth

            let highL = l - hpLowL
            let highR = r - hpLowR

            // STFT Direct-Ambient coherence split expands ambient space without hollowing vocals
            let (dirL, dirR, ambL, ambR) = stftSplitter.processSample(left: highL, right: highR)
            let ambMid = 0.5 * (ambL + ambR)
            let ambSide = 0.5 * (ambL - ambR) * (1.0 + 0.75 * amt)
            let feedL = dirL + (ambMid + ambSide) * (1.0 + 0.35 * amt)
            let feedR = dirR + (ambMid - ambSide) * (1.0 + 0.35 * amt)

            let (brirL, brirR) = brirConvolver.processSample(left: feedL, right: feedR)
            let spatialL = highL + (brirL - highL) * amt
            let spatialR = highR + (brirR - highR) * amt
            let makeup = 1.0 + (smoothedMakeup - 1.0) * 0.65 * amt
            outL = (warmSubL + spatialL) * makeup
            outR = (warmSubR + spatialR) * makeup
        } else {
            // Speaker path: <200 Hz punchy bass bypass + 200 Hz–4.5 kHz strict RACE XTC + >4.5 kHz air
            lowLPStateL += xoverLowAlpha * (l - lowLPStateL)
            lowLPStateR += xoverLowAlpha * (r - lowLPStateR)
            let monoLow = 0.5 * (lowLPStateL + lowLPStateR)
            let centeredLowL = lowLPStateL + (monoLow - lowLPStateL) * amt
            let centeredLowR = lowLPStateR + (monoLow - lowLPStateR) * amt
            let harmonicWarmth = (smoothedBassHarm * amt) * tanhf(monoLow * 1.8)
            let warmLowL = centeredLowL + harmonicWarmth
            let warmLowR = centeredLowR + harmonicWarmth

            let aboveLowL = l - lowLPStateL
            let aboveLowR = r - lowLPStateR
            midLPStateL += xoverHighAlpha * (aboveLowL - midLPStateL)
            midLPStateR += xoverHighAlpha * (aboveLowR - midLPStateR)
            let raceBandL = midLPStateL
            let raceBandR = midLPStateR
            let airBandL = aboveLowL - midLPStateL
            let airBandR = aboveLowR - midLPStateR

            let sideGain = 1.0 + (smoothedSideGain - 1.0) * amt
            let midRace = 0.5 * (raceBandL + raceBandR)
            let sideRace = 0.5 * (raceBandL - raceBandR) * sideGain
            let widenedRaceL = midRace + sideRace
            let widenedRaceR = midRace - sideRace

            let airSideGain = 1.0 + (smoothedSideGain - 1.0) * 0.50 * amt
            let midAir = 0.5 * (airBandL + airBandR)
            let sideAir = 0.5 * (airBandL - airBandR) * airSideGain
            let widenedAirL = midAir + sideAir
            let widenedAirR = midAir - sideAir

            // True Recursive Band-Limited RACE Crosstalk Cancellation (200 Hz–4.5 kHz)
            let delayedR = readRaceFractional(buffer: raceBufR, delaySamples: smoothedRaceDelaySamples)
            let delayedL = readRaceFractional(buffer: raceBufL, delaySamples: smoothedRaceDelaySamples)
            raceLPStateL += raceDampAlpha * (delayedR - raceLPStateL)
            raceLPStateR += raceDampAlpha * (delayedL - raceLPStateR)

            let effRaceGain = min(0.62, max(0.0, smoothedRaceGain * amt * smoothedXTCEnable))
            let headroomComp = 1.0 / (1.0 + 0.35 * effRaceGain)
            let raceOutL = (widenedRaceL - effRaceGain * raceLPStateL) * headroomComp
            let raceOutR = (widenedRaceR - effRaceGain * raceLPStateR) * headroomComp

            raceBufL[raceWriteIdx] = raceOutL
            raceBufR[raceWriteIdx] = raceOutR
            raceWriteIdx = (raceWriteIdx &+ 1) & Self.raceDelayMask

            let spatialHighL = raceOutL + widenedAirL
            let spatialHighR = raceOutR + widenedAirR

            // 6-tap asymmetric 3D room envelopment reflections
            let mask = Self.maxDelaySamples - 1
            let tap1L = delayBufR[(delayWriteIdx &- reflTap1L) & mask]
            let tap1R = delayBufL[(delayWriteIdx &- reflTap1R) & mask]
            let tap2L = delayBufL[(delayWriteIdx &- reflTap2L) & mask]
            let tap2R = delayBufR[(delayWriteIdx &- reflTap2R) & mask]
            let tap3L = delayBufR[(delayWriteIdx &- reflTap3L) & mask]
            let tap3R = delayBufL[(delayWriteIdx &- reflTap3R) & mask]

            let earlyL = 0.48 * tap1L - 0.32 * tap2L + 0.20 * tap3L
            let earlyR = 0.48 * tap1R - 0.32 * tap2R + 0.20 * tap3R
            reflLPStateL += reflDampAlpha * (earlyL - reflLPStateL)
            reflLPStateR += reflDampAlpha * (earlyR - reflLPStateR)

            let reflFb = smoothedReflFb * amt
            delayBufL[delayWriteIdx] = spatialHighL + reflFb * reflLPStateR
            delayBufR[delayWriteIdx] = spatialHighR + reflFb * reflLPStateL
            delayWriteIdx = (delayWriteIdx &+ 1) & mask

            let reflMix = smoothedReflWet * amt
            let makeup = 1.0 + (smoothedMakeup - 1.0) * amt
            outL = (warmLowL + spatialHighL + reflMix * reflLPStateL) * makeup
            outR = (warmLowR + spatialHighR + reflMix * reflLPStateR) * makeup
        }

        // Peak-safe envelope limiter + C1-continuous soft-knee saturation (ceiling <= 0.94)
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

        // Click-free fade-in blend from dry signal on start/device switch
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
