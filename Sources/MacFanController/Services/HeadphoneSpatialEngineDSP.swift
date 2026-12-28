import Accelerate
import Foundation
import os

/// Synthesizes permissively licensed 4-channel True-Stereo BRIR room kernels
/// (virtual ±30°–40° speakers with Woodworth fractional ITD, head-shadow LPF,
/// pinna shading, 8-tap asymmetric early reflections, and controlled diffuse tail).
public enum VirtualRoomBRIRSynthesizer {
    private struct DeterministicRNG {
        private var state: UInt64
        init(seed: UInt64) { self.state = seed == 0 ? 0x9E37_79B9_7F4A_7C15 : seed }
        mutating func nextFloat() -> Float {
            state ^= state << 13
            state ^= state >> 7
            state ^= state << 17
            let u = UInt32(truncatingIfNeeded: state >> 32)
            return (Float(u) / Float(UInt32.max)) * 2.0 - 1.0
        }
    }

    private struct ReflectionTap {
        let delayMs: Double
        let azimuthDeg: Double
        let gain: Float
    }

    private struct RoomSpec {
        let speakerAzimuthDeg: Double
        let directGain: Float
        let earlyGain: Float
        let tailGain: Float
        let rt60Seconds: Double
        let totalSeconds: Double
        let wallCutoffHz: Double
        let leftTaps: [ReflectionTap]
        let rightTaps: [ReflectionTap]
    }

    public static func synthesize(preset: VirtualRoomPreset, sampleRate: Double) -> TrueStereoBRIRKernel {
        let sr = max(8_000.0, min(192_000.0, sampleRate))
        let spec = roomSpec(for: preset)
        let length = max(256, min(Int(sr * BRIRWaveParser.maxKernelSeconds), Int(round(sr * spec.totalSeconds))))

        var ll = [Float](repeating: 0, count: length)
        var lr = [Float](repeating: 0, count: length)
        var rl = [Float](repeating: 0, count: length)
        var rr = [Float](repeating: 0, count: length)

        let headRadius = 0.0875
        let speedOfSound = 343.0

        func woodworthITDSamples(azimuthDeg: Double) -> Double {
            let theta = abs(azimuthDeg) * Double.pi / 180.0
            let clamped = min(Double.pi * 0.5, theta)
            let seconds = (headRadius / speedOfSound) * (clamped + sin(clamped))
            return seconds * sr
        }

        func placeLagrange(_ buffer: inout [Float], at fractionalIndex: Double, amplitude: Float) {
            let base = Int(floor(fractionalIndex))
            let frac = Float(fractionalIndex - Double(base))
            // 4-point cubic Lagrange interpolation
            let c0 = -frac * (frac - 1.0) * (frac - 2.0) / 6.0
            let c1 = (frac + 1.0) * (frac - 1.0) * (frac - 2.0) / 2.0
            let c2 = -(frac + 1.0) * frac * (frac - 2.0) / 2.0
            let c3 = (frac + 1.0) * frac * (frac - 1.0) / 6.0
            let coeffs = [c0, c1, c2, c3]
            for k in 0..<4 {
                let idx = base + k - 1
                if idx >= 0 && idx < buffer.count {
                    buffer[idx] += amplitude * coeffs[k]
                }
            }
        }

        // 1. Direct virtual speakers (Left at -az, Right at +az)
        let directStart = 4.0
        let directITD = woodworthITDSamples(azimuthDeg: spec.speakerAzimuthDeg)
        let contraGain = spec.directGain * 0.52

        placeLagrange(&ll, at: directStart, amplitude: spec.directGain)
        placeLagrange(&rr, at: directStart, amplitude: spec.directGain)
        placeLagrange(&lr, at: directStart + directITD, amplitude: contraGain)
        placeLagrange(&rl, at: directStart + directITD, amplitude: contraGain)

        // Apply broadband head-shadow low-pass on contralateral direct paths
        applyOnePoleLowPass(&lr, cutoffHz: 2400.0, sampleRate: sr, mix: 0.72)
        applyOnePoleLowPass(&rl, cutoffHz: 2400.0, sampleRate: sr, mix: 0.72)

        // 2. Asymmetric image-source early reflections with per-tap head shadow + Woodworth ITD
        var earlyLL = [Float](repeating: 0, count: length)
        var earlyLR = [Float](repeating: 0, count: length)
        var earlyRL = [Float](repeating: 0, count: length)
        var earlyRR = [Float](repeating: 0, count: length)

        let tapNormL = sqrt(spec.leftTaps.reduce(0.0) { $0 + Double($1.gain * $1.gain) })
        let tapNormR = sqrt(spec.rightTaps.reduce(0.0) { $0 + Double($1.gain * $1.gain) })
        let scaleL = tapNormL > 0 ? spec.earlyGain / Float(tapNormL) : 0
        let scaleR = tapNormR > 0 ? spec.earlyGain / Float(tapNormR) : 0

        for tap in spec.leftTaps {
            let baseIdx = directStart + tap.delayMs * 0.001 * sr
            let itd = woodworthITDSamples(azimuthDeg: tap.azimuthDeg)
            let facing = Float(sin(tap.azimuthDeg * Double.pi / 180.0))
            let gainL = tap.gain * scaleL * (0.725 - 0.275 * facing)
            let gainR = tap.gain * scaleL * (0.725 + 0.275 * facing)
            if tap.azimuthDeg < 0 {
                placeLagrange(&earlyLL, at: baseIdx, amplitude: gainL)
                placeLagrange(&earlyLR, at: baseIdx + itd, amplitude: gainR)
            } else {
                placeLagrange(&earlyLL, at: baseIdx + itd, amplitude: gainL)
                placeLagrange(&earlyLR, at: baseIdx, amplitude: gainR)
            }
        }

        for tap in spec.rightTaps {
            let baseIdx = directStart + tap.delayMs * 0.001 * sr
            let itd = woodworthITDSamples(azimuthDeg: tap.azimuthDeg)
            let facing = Float(sin(tap.azimuthDeg * Double.pi / 180.0))
            let gainL = tap.gain * scaleR * (0.725 - 0.275 * facing)
            let gainR = tap.gain * scaleR * (0.725 + 0.275 * facing)
            if tap.azimuthDeg < 0 {
                placeLagrange(&earlyRL, at: baseIdx, amplitude: gainL)
                placeLagrange(&earlyRR, at: baseIdx + itd, amplitude: gainR)
            } else {
                placeLagrange(&earlyRL, at: baseIdx + itd, amplitude: gainL)
                placeLagrange(&earlyRR, at: baseIdx, amplitude: gainR)
            }
        }

        applyOnePoleLowPass(&earlyLL, cutoffHz: spec.wallCutoffHz, sampleRate: sr, mix: 1.0)
        applyOnePoleLowPass(&earlyLR, cutoffHz: spec.wallCutoffHz, sampleRate: sr, mix: 1.0)
        applyOnePoleLowPass(&earlyRL, cutoffHz: spec.wallCutoffHz, sampleRate: sr, mix: 1.0)
        applyOnePoleLowPass(&earlyRR, cutoffHz: spec.wallCutoffHz, sampleRate: sr, mix: 1.0)

        // 3. Controlled decorrelated diffuse late tail (starts after early reflections)
        var tailLL = [Float](repeating: 0, count: length)
        var tailLR = [Float](repeating: 0, count: length)
        var tailRL = [Float](repeating: 0, count: length)
        var tailRR = [Float](repeating: 0, count: length)

        let tailStart = min(length - 1, Int(round(sr * 0.022)))
        let decayRate = -6.907755 / max(0.05, spec.rt60Seconds) // ln(10^-3) / RT60
        var rng = DeterministicRNG(seed: 0xC001_BAC0 ^ UInt64(preset.hashValue & 0xFFFF))

        var tailEnergy: Double = 0
        if tailStart < length {
            for i in tailStart..<length {
                let t = Double(i - tailStart) / sr
                let ramp = Float(min(1.0, t / 0.015))
                let env = Float(exp(decayRate * t)) * ramp
                let nLL = rng.nextFloat() * env
                let nLR = rng.nextFloat() * env
                let nRL = rng.nextFloat() * env
                let nRR = rng.nextFloat() * env
                tailLL[i] = nLL
                tailLR[i] = nLR
                tailRL[i] = nRL
                tailRR[i] = nRR
                tailEnergy += Double(nLL * nLL + nLR * nLR + nRL * nRL + nRR * nRR) * 0.25
            }
        }

        applyOnePoleLowPass(&tailLL, cutoffHz: 3800.0, sampleRate: sr, mix: 1.0)
        applyOnePoleLowPass(&tailLR, cutoffHz: 3800.0, sampleRate: sr, mix: 1.0)
        applyOnePoleLowPass(&tailRL, cutoffHz: 3800.0, sampleRate: sr, mix: 1.0)
        applyOnePoleLowPass(&tailRR, cutoffHz: 3800.0, sampleRate: sr, mix: 1.0)

        let tailScale: Float = tailEnergy > 1e-6 ? (spec.tailGain / Float(sqrt(tailEnergy))) : 0

        for i in 0..<length {
            ll[i] += earlyLL[i] + tailLL[i] * tailScale
            lr[i] += earlyLR[i] + tailLR[i] * tailScale
            rl[i] += earlyRL[i] + tailRL[i] * tailScale
            rr[i] += earlyRR[i] + tailRR[i] * tailScale
        }

        // 4. Normalize mono-sum energy to unity so output loudness matches dry playback
        var energyL: Double = 0
        var energyR: Double = 0
        for i in 0..<length {
            let mL = Double(ll[i] + rl[i])
            let mR = Double(lr[i] + rr[i])
            energyL += mL * mL
            energyR += mR * mR
        }
        let avgEnergy = 0.5 * (energyL + energyR)
        if avgEnergy > 1e-6 {
            let norm = Float(1.0 / sqrt(avgEnergy))
            for i in 0..<length {
                ll[i] *= norm
                lr[i] *= norm
                rl[i] *= norm
                rr[i] *= norm
            }
        }

        return TrueStereoBRIRKernel(sampleRate: sr, ll: ll, lr: lr, rl: rl, rr: rr)
    }

    private static func applyOnePoleLowPass(_ samples: inout [Float], cutoffHz: Double, sampleRate: Double, mix: Float) {
        let alpha = Float(1.0 - exp(-2.0 * Double.pi * cutoffHz / sampleRate))
        var lp: Float = 0
        for i in 0..<samples.count {
            let x = samples[i]
            lp += alpha * (x - lp)
            samples[i] = x + (lp - x) * mix
        }
    }

    private static func roomSpec(for preset: VirtualRoomPreset) -> RoomSpec {
        switch preset {
        case .studioReference, .customWAV:
            return RoomSpec(
                speakerAzimuthDeg: 30.0,
                directGain: 1.0,
                earlyGain: 0.42,
                tailGain: 0.16,
                rt60Seconds: 0.16,
                totalSeconds: 0.20,
                wallCutoffHz: 4800.0,
                leftTaps: [
                    ReflectionTap(delayMs: 3.1, azimuthDeg: -68, gain: 0.55),
                    ReflectionTap(delayMs: 5.3, azimuthDeg: 62, gain: 0.47),
                    ReflectionTap(delayMs: 7.9, azimuthDeg: -118, gain: 0.36),
                    ReflectionTap(delayMs: 11.3, azimuthDeg: 128, gain: 0.30),
                    ReflectionTap(delayMs: 15.8, azimuthDeg: -154, gain: 0.22),
                    ReflectionTap(delayMs: 21.4, azimuthDeg: 166, gain: 0.16)
                ],
                rightTaps: [
                    ReflectionTap(delayMs: 3.4, azimuthDeg: 68, gain: 0.55),
                    ReflectionTap(delayMs: 5.9, azimuthDeg: -62, gain: 0.47),
                    ReflectionTap(delayMs: 8.6, azimuthDeg: 118, gain: 0.36),
                    ReflectionTap(delayMs: 12.2, azimuthDeg: -128, gain: 0.30),
                    ReflectionTap(delayMs: 17.1, azimuthDeg: 154, gain: 0.22),
                    ReflectionTap(delayMs: 22.9, azimuthDeg: -166, gain: 0.16)
                ]
            )
        case .cinemaHall:
            return RoomSpec(
                speakerAzimuthDeg: 36.0,
                directGain: 1.0,
                earlyGain: 0.56,
                tailGain: 0.26,
                rt60Seconds: 0.28,
                totalSeconds: 0.34,
                wallCutoffHz: 4300.0,
                leftTaps: [
                    ReflectionTap(delayMs: 5.8, azimuthDeg: -72, gain: 0.58),
                    ReflectionTap(delayMs: 9.4, azimuthDeg: 68, gain: 0.50),
                    ReflectionTap(delayMs: 14.2, azimuthDeg: -115, gain: 0.42),
                    ReflectionTap(delayMs: 19.6, azimuthDeg: 122, gain: 0.35),
                    ReflectionTap(delayMs: 26.5, azimuthDeg: -148, gain: 0.28),
                    ReflectionTap(delayMs: 34.1, azimuthDeg: 158, gain: 0.22)
                ],
                rightTaps: [
                    ReflectionTap(delayMs: 6.3, azimuthDeg: 72, gain: 0.58),
                    ReflectionTap(delayMs: 10.1, azimuthDeg: -68, gain: 0.50),
                    ReflectionTap(delayMs: 15.1, azimuthDeg: 115, gain: 0.42),
                    ReflectionTap(delayMs: 20.8, azimuthDeg: -122, gain: 0.35),
                    ReflectionTap(delayMs: 28.0, azimuthDeg: 148, gain: 0.28),
                    ReflectionTap(delayMs: 36.2, azimuthDeg: -158, gain: 0.22)
                ]
            )
        case .concertLive:
            return RoomSpec(
                speakerAzimuthDeg: 40.0,
                directGain: 1.0,
                earlyGain: 0.64,
                tailGain: 0.34,
                rt60Seconds: 0.40,
                totalSeconds: 0.46,
                wallCutoffHz: 3900.0,
                leftTaps: [
                    ReflectionTap(delayMs: 8.2, azimuthDeg: -78, gain: 0.60),
                    ReflectionTap(delayMs: 13.5, azimuthDeg: 74, gain: 0.52),
                    ReflectionTap(delayMs: 19.8, azimuthDeg: -112, gain: 0.46),
                    ReflectionTap(delayMs: 27.4, azimuthDeg: 124, gain: 0.38),
                    ReflectionTap(delayMs: 36.8, azimuthDeg: -150, gain: 0.31),
                    ReflectionTap(delayMs: 46.2, azimuthDeg: 162, gain: 0.24)
                ],
                rightTaps: [
                    ReflectionTap(delayMs: 8.9, azimuthDeg: 78, gain: 0.60),
                    ReflectionTap(delayMs: 14.4, azimuthDeg: -74, gain: 0.52),
                    ReflectionTap(delayMs: 21.1, azimuthDeg: 112, gain: 0.46),
                    ReflectionTap(delayMs: 29.0, azimuthDeg: -124, gain: 0.38),
                    ReflectionTap(delayMs: 38.9, azimuthDeg: 150, gain: 0.31),
                    ReflectionTap(delayMs: 48.5, azimuthDeg: -162, gain: 0.24)
                ]
            )
        }
    }
}

/// Allocation-free real-time 4-channel True-Stereo Uniformly Partitioned Overlap-Save (UPOLS)
/// BRIR convolver powered by Apple Accelerate `vDSP_DFT_zrop`.
public final class PartitionedTrueStereoConvolver: @unchecked Sendable {
    public static let blockSize = 512
    public static let fftSize = 1024
    public static let halfFFT = 512
    private static let maxPartitions = 64

    private let forwardDFT: vDSP_DFT_Setup
    private let inverseDFT: vDSP_DFT_Setup
    private let swapLock = OSAllocatedUnfairLock()

    private struct PreparedKernel {
        let numPartitions: Int
        let llReal: [Float]
        let llImag: [Float]
        let lrReal: [Float]
        let lrImag: [Float]
        let rlReal: [Float]
        let rlImag: [Float]
        let rrReal: [Float]
        let rrImag: [Float]
    }

    private var activeKernel: PreparedKernel
    private var pendingKernel: PreparedKernel?

    // Input overlap-save buffers (fftSize = 2 * blockSize)
    private var inBufL: [Float]
    private var inBufR: [Float]
    private var inWritePos: Int = 0

    // Output block buffers (blockSize)
    private var outBufL: [Float]
    private var outBufR: [Float]
    private var outReadPos: Int = 0

    // Frequency-domain delay line (FDL): maxPartitions * halfFFT
    private var fdlLReal: [Float]
    private var fdlLImag: [Float]
    private var fdlRReal: [Float]
    private var fdlRImag: [Float]
    private var fdlHead: Int = 0

    // Pre-allocated RT scratch buffers
    private var scratchInReal: [Float]
    private var scratchInImag: [Float]
    private var scratchOutLReal: [Float]
    private var scratchOutLImag: [Float]
    private var scratchOutRReal: [Float]
    private var scratchOutRImag: [Float]
    private var scratchTimeL: [Float]
    private var scratchTimeR: [Float]

    public init(kernel: TrueStereoBRIRKernel) {
        guard let fwd = vDSP_DFT_zrop_CreateSetup(nil, vDSP_Length(Self.fftSize), .FORWARD),
              let inv = vDSP_DFT_zrop_CreateSetup(nil, vDSP_Length(Self.fftSize), .INVERSE) else {
            fatalError("Failed to initialize vDSP_DFT_zrop setup")
        }
        self.forwardDFT = fwd
        self.inverseDFT = inv

        self.inBufL = [Float](repeating: 0, count: Self.fftSize)
        self.inBufR = [Float](repeating: 0, count: Self.fftSize)
        self.outBufL = [Float](repeating: 0, count: Self.blockSize)
        self.outBufR = [Float](repeating: 0, count: Self.blockSize)

        let fdlCount = Self.maxPartitions * Self.halfFFT
        self.fdlLReal = [Float](repeating: 0, count: fdlCount)
        self.fdlLImag = [Float](repeating: 0, count: fdlCount)
        self.fdlRReal = [Float](repeating: 0, count: fdlCount)
        self.fdlRImag = [Float](repeating: 0, count: fdlCount)

        self.scratchInReal = [Float](repeating: 0, count: Self.halfFFT)
        self.scratchInImag = [Float](repeating: 0, count: Self.halfFFT)
        self.scratchOutLReal = [Float](repeating: 0, count: Self.halfFFT)
        self.scratchOutLImag = [Float](repeating: 0, count: Self.halfFFT)
        self.scratchOutRReal = [Float](repeating: 0, count: Self.halfFFT)
        self.scratchOutRImag = [Float](repeating: 0, count: Self.halfFFT)
        self.scratchTimeL = [Float](repeating: 0, count: Self.fftSize)
        self.scratchTimeR = [Float](repeating: 0, count: Self.fftSize)

        self.activeKernel = Self.prepare(kernel: kernel, forwardDFT: fwd)
    }

    deinit {
        vDSP_DFT_DestroySetup(forwardDFT)
        vDSP_DFT_DestroySetup(inverseDFT)
    }

    public func updateKernel(_ kernel: TrueStereoBRIRKernel) {
        let prepared = Self.prepare(kernel: kernel, forwardDFT: forwardDFT)
        swapLock.withLock {
            pendingKernel = prepared
        }
    }

    public func reset() {
        inBufL.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
        inBufR.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
        outBufL.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
        outBufR.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
        fdlLReal.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
        fdlLImag.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
        fdlRReal.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
        fdlRImag.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
        inWritePos = 0
        outReadPos = 0
        fdlHead = 0
        swapLock.withLock {
            if let next = pendingKernel {
                activeKernel = next
                pendingKernel = nil
            }
        }
    }

    @inline(__always)
    public func processSample(left: Float, right: Float) -> (Float, Float) {
        let yL = outBufL[outReadPos]
        let yR = outBufR[outReadPos]

        inBufL[Self.blockSize + inWritePos] = left
        inBufR[Self.blockSize + inWritePos] = right
        inWritePos += 1
        outReadPos += 1

        if inWritePos >= Self.blockSize {
            processBlock()
            inWritePos = 0
            outReadPos = 0
        }
        return (yL, yR)
    }

    private func processBlock() {
        if let next = swapLock.withLock({ () -> PreparedKernel? in
            guard let p = pendingKernel else { return nil }
            pendingKernel = nil
            return p
        }) {
            activeKernel = next
        }

        let nParts = activeKernel.numPartitions
        let half = Self.halfFFT
        let headOffset = fdlHead * half

        // Transform current 1024-sample overlap-save windows (L and R) into FDL slot
        forwardRealFFT(time: inBufL, outReal: &fdlLReal, outImag: &fdlLImag, offset: headOffset)
        forwardRealFFT(time: inBufR, outReal: &fdlRReal, outImag: &fdlRImag, offset: headOffset)

        // Zero spectral accumulators
        for k in 0..<half {
            scratchOutLReal[k] = 0
            scratchOutLImag[k] = 0
            scratchOutRReal[k] = 0
            scratchOutRImag[k] = 0
        }

        // Multiply-accumulate across partitions: outL = L*LL + R*RL, outR = L*LR + R*RR
        for p in 0..<nParts {
            let slot = (fdlHead - p + Self.maxPartitions) % Self.maxPartitions
            let fdlOff = slot * half
            let kerOff = p * half

            // DC & Nyquist packed in bin 0 (real=DC, imag=Nyquist) by vDSP_DFT_zrop
            let lDC = fdlLReal[fdlOff]
            let lNy = fdlLImag[fdlOff]
            let rDC = fdlRReal[fdlOff]
            let rNy = fdlRImag[fdlOff]
            scratchOutLReal[0] += lDC * activeKernel.llReal[kerOff] + rDC * activeKernel.rlReal[kerOff]
            scratchOutLImag[0] += lNy * activeKernel.llImag[kerOff] + rNy * activeKernel.rlImag[kerOff]
            scratchOutRReal[0] += lDC * activeKernel.lrReal[kerOff] + rDC * activeKernel.rrReal[kerOff]
            scratchOutRImag[0] += lNy * activeKernel.lrImag[kerOff] + rNy * activeKernel.rrImag[kerOff]

            for k in 1..<half {
                let lr = fdlLReal[fdlOff + k]
                let li = fdlLImag[fdlOff + k]
                let rr = fdlRReal[fdlOff + k]
                let ri = fdlRImag[fdlOff + k]

                let hLLr = activeKernel.llReal[kerOff + k]
                let hLLi = activeKernel.llImag[kerOff + k]
                let hRLr = activeKernel.rlReal[kerOff + k]
                let hRLi = activeKernel.rlImag[kerOff + k]
                let hLRr = activeKernel.lrReal[kerOff + k]
                let hLRi = activeKernel.lrImag[kerOff + k]
                let hRRr = activeKernel.rrReal[kerOff + k]
                let hRRi = activeKernel.rrImag[kerOff + k]

                scratchOutLReal[k] += (lr * hLLr - li * hLLi) + (rr * hRLr - ri * hRLi)
                scratchOutLImag[k] += (lr * hLLi + li * hLLr) + (rr * hRLi + ri * hRLr)
                scratchOutRReal[k] += (lr * hLRr - li * hLRi) + (rr * hRRr - ri * hRRi)
                scratchOutRImag[k] += (lr * hLRi + li * hLRr) + (rr * hRRi + ri * hRRr)
            }
        }

        inverseRealFFT(inReal: scratchOutLReal, inImag: scratchOutLImag, outTime: &scratchTimeL)
        inverseRealFFT(inReal: scratchOutRReal, inImag: scratchOutRImag, outTime: &scratchTimeR)

        // Keep second half (valid linear convolution samples under overlap-save)
        for i in 0..<Self.blockSize {
            outBufL[i] = scratchTimeL[Self.blockSize + i]
            outBufR[i] = scratchTimeR[Self.blockSize + i]
        }

        // Shift overlap-save input window left by blockSize
        for i in 0..<Self.blockSize {
            inBufL[i] = inBufL[Self.blockSize + i]
            inBufR[i] = inBufR[Self.blockSize + i]
        }
        fdlHead = (fdlHead + 1) % Self.maxPartitions
    }

    private func forwardRealFFT(time: [Float], outReal: inout [Float], outImag: inout [Float], offset: Int) {
        let half = Self.halfFFT
        for i in 0..<half {
            scratchInReal[i] = time[2 * i]
            scratchInImag[i] = time[2 * i + 1]
        }
        outReal.withUnsafeMutableBufferPointer { rBuf in
            outImag.withUnsafeMutableBufferPointer { iBuf in
                vDSP_DFT_Execute(forwardDFT, scratchInReal, scratchInImag, rBuf.baseAddress! + offset, iBuf.baseAddress! + offset)
            }
        }
    }

    private func inverseRealFFT(inReal: [Float], inImag: [Float], outTime: inout [Float]) {
        let half = Self.halfFFT
        vDSP_DFT_Execute(inverseDFT, inReal, inImag, &scratchInReal, &scratchInImag)
        // vDSP_DFT_zrop forward scales by 2 and inverse by N; X(k)*H(k) carries 2*2*N = 4*N
        let scale = Float(1.0 / Double(4 * Self.fftSize))
        for i in 0..<half {
            outTime[2 * i] = scratchInReal[i] * scale
            outTime[2 * i + 1] = scratchInImag[i] * scale
        }
    }

    private static func prepare(kernel: TrueStereoBRIRKernel, forwardDFT: vDSP_DFT_Setup) -> PreparedKernel {
        let block = Self.blockSize
        let half = Self.halfFFT
        let rawParts = max(1, (kernel.length + block - 1) / block)
        let nParts = min(Self.maxPartitions, rawParts)
        let totalBins = nParts * half

        var llR = [Float](repeating: 0, count: totalBins)
        var llI = [Float](repeating: 0, count: totalBins)
        var lrR = [Float](repeating: 0, count: totalBins)
        var lrI = [Float](repeating: 0, count: totalBins)
        var rlR = [Float](repeating: 0, count: totalBins)
        var rlI = [Float](repeating: 0, count: totalBins)
        var rrR = [Float](repeating: 0, count: totalBins)
        var rrI = [Float](repeating: 0, count: totalBins)

        var timePad = [Float](repeating: 0, count: Self.fftSize)
        var even = [Float](repeating: 0, count: half)
        var odd = [Float](repeating: 0, count: half)

        func transformChannel(_ src: [Float], dstR: inout [Float], dstI: inout [Float]) {
            for p in 0..<nParts {
                let start = p * block
                let count = min(block, max(0, src.count - start))
                for i in 0..<Self.fftSize { timePad[i] = 0 }
                for i in 0..<count { timePad[i] = src[start + i] }
                for i in 0..<half {
                    even[i] = timePad[2 * i]
                    odd[i] = timePad[2 * i + 1]
                }
                let off = p * half
                dstR.withUnsafeMutableBufferPointer { rBuf in
                    dstI.withUnsafeMutableBufferPointer { iBuf in
                        vDSP_DFT_Execute(forwardDFT, even, odd, rBuf.baseAddress! + off, iBuf.baseAddress! + off)
                    }
                }
            }
        }

        transformChannel(kernel.ll, dstR: &llR, dstI: &llI)
        transformChannel(kernel.lr, dstR: &lrR, dstI: &lrI)
        transformChannel(kernel.rl, dstR: &rlR, dstI: &rlI)
        transformChannel(kernel.rr, dstR: &rrR, dstI: &rrI)

        return PreparedKernel(
            numPartitions: nParts,
            llReal: llR, llImag: llI,
            lrReal: lrR, lrImag: lrI,
            rlReal: rlR, rlImag: rlI,
            rrReal: rrR, rrImag: rrI
        )
    }
}

/// Clean-room 512-hop STFT Direct-Ambient coherence splitter (~10.7 ms latency at 48 kHz).
/// Separates coherent center/direct energy from diffuse stereo ambient energy so headphones
/// and speakers can spatialize ambient envelopment without hollowing out vocals.
public final class STFTDirectAmbientSplitter: @unchecked Sendable {
    public static let hopSize = 512
    public static let fftSize = 1024
    public static let halfFFT = 512

    private let forwardDFT: vDSP_DFT_Setup
    private let inverseDFT: vDSP_DFT_Setup
    private let window: [Float]

    private var inRingL: [Float]
    private var inRingR: [Float]
    private var inCount: Int = 0

    private var olaDirectL: [Float]
    private var olaDirectR: [Float]
    private var olaAmbientL: [Float]
    private var olaAmbientR: [Float]
    private var outDirectL: [Float]
    private var outDirectR: [Float]
    private var outAmbientL: [Float]
    private var outAmbientR: [Float]
    private var outReadPos: Int = 0

    // Smoothed per-bin statistics
    private var powerL: [Float]
    private var powerR: [Float]
    private var crossReal: [Float]
    private var crossImag: [Float]

    // RT scratch
    private var winL: [Float]
    private var winR: [Float]
    private var even: [Float]
    private var odd: [Float]
    private var specLR: [Float]
    private var specLI: [Float]
    private var specRR: [Float]
    private var specRI: [Float]
    private var dirLR: [Float]
    private var dirLI: [Float]
    private var dirRR: [Float]
    private var dirRI: [Float]
    private var ambLR: [Float]
    private var ambLI: [Float]
    private var ambRR: [Float]
    private var ambRI: [Float]
    private var timeTmp: [Float]

    public init() {
        guard let fwd = vDSP_DFT_zrop_CreateSetup(nil, vDSP_Length(Self.fftSize), .FORWARD),
              let inv = vDSP_DFT_zrop_CreateSetup(nil, vDSP_Length(Self.fftSize), .INVERSE) else {
            fatalError("Failed to initialize STFT vDSP_DFT_zrop setup")
        }
        self.forwardDFT = fwd
        self.inverseDFT = inv

        var w = [Float](repeating: 0, count: Self.fftSize)
        for i in 0..<Self.fftSize {
            // sqrt-Hann window for unity 50% overlap-add
            w[i] = sinf(Float.pi * Float(i) / Float(Self.fftSize))
        }
        self.window = w

        self.inRingL = [Float](repeating: 0, count: Self.fftSize)
        self.inRingR = [Float](repeating: 0, count: Self.fftSize)
        self.olaDirectL = [Float](repeating: 0, count: Self.fftSize)
        self.olaDirectR = [Float](repeating: 0, count: Self.fftSize)
        self.olaAmbientL = [Float](repeating: 0, count: Self.fftSize)
        self.olaAmbientR = [Float](repeating: 0, count: Self.fftSize)
        self.outDirectL = [Float](repeating: 0, count: Self.hopSize)
        self.outDirectR = [Float](repeating: 0, count: Self.hopSize)
        self.outAmbientL = [Float](repeating: 0, count: Self.hopSize)
        self.outAmbientR = [Float](repeating: 0, count: Self.hopSize)

        self.powerL = [Float](repeating: 0, count: Self.halfFFT)
        self.powerR = [Float](repeating: 0, count: Self.halfFFT)
        self.crossReal = [Float](repeating: 0, count: Self.halfFFT)
        self.crossImag = [Float](repeating: 0, count: Self.halfFFT)

        self.winL = [Float](repeating: 0, count: Self.fftSize)
        self.winR = [Float](repeating: 0, count: Self.fftSize)
        self.even = [Float](repeating: 0, count: Self.halfFFT)
        self.odd = [Float](repeating: 0, count: Self.halfFFT)
        self.specLR = [Float](repeating: 0, count: Self.halfFFT)
        self.specLI = [Float](repeating: 0, count: Self.halfFFT)
        self.specRR = [Float](repeating: 0, count: Self.halfFFT)
        self.specRI = [Float](repeating: 0, count: Self.halfFFT)
        self.dirLR = [Float](repeating: 0, count: Self.halfFFT)
        self.dirLI = [Float](repeating: 0, count: Self.halfFFT)
        self.dirRR = [Float](repeating: 0, count: Self.halfFFT)
        self.dirRI = [Float](repeating: 0, count: Self.halfFFT)
        self.ambLR = [Float](repeating: 0, count: Self.halfFFT)
        self.ambLI = [Float](repeating: 0, count: Self.halfFFT)
        self.ambRR = [Float](repeating: 0, count: Self.halfFFT)
        self.ambRI = [Float](repeating: 0, count: Self.halfFFT)
        self.timeTmp = [Float](repeating: 0, count: Self.fftSize)
    }

    deinit {
        vDSP_DFT_DestroySetup(forwardDFT)
        vDSP_DFT_DestroySetup(inverseDFT)
    }

    public func reset() {
        inRingL.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
        inRingR.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
        olaDirectL.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
        olaDirectR.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
        olaAmbientL.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
        olaAmbientR.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
        outDirectL.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
        outDirectR.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
        outAmbientL.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
        outAmbientR.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
        powerL.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
        powerR.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
        crossReal.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
        crossImag.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
        inCount = 0
        outReadPos = 0
    }

    @inline(__always)
    public func processSample(left: Float, right: Float) -> (directL: Float, directR: Float, ambientL: Float, ambientR: Float) {
        let dL = outDirectL[outReadPos]
        let dR = outDirectR[outReadPos]
        let aL = outAmbientL[outReadPos]
        let aR = outAmbientR[outReadPos]

        inRingL[Self.hopSize + inCount] = left
        inRingR[Self.hopSize + inCount] = right
        inCount += 1
        outReadPos += 1

        if inCount >= Self.hopSize {
            processHop()
            inCount = 0
            outReadPos = 0
        }
        return (dL, dR, aL, aR)
    }

    private func processHop() {
        let half = Self.halfFFT
        let n = Self.fftSize

        for i in 0..<n {
            winL[i] = inRingL[i] * window[i]
            winR[i] = inRingR[i] * window[i]
        }

        forwardFFT(winL, outR: &specLR, outI: &specLI)
        forwardFFT(winR, outR: &specRR, outI: &specRI)

        // Bin 0 (DC/Nyquist) stays direct
        dirLR[0] = specLR[0]; dirLI[0] = specLI[0]
        dirRR[0] = specRR[0]; dirRI[0] = specRI[0]
        ambLR[0] = 0; ambLI[0] = 0
        ambRR[0] = 0; ambRI[0] = 0

        let smooth: Float = 0.78
        let oneMinusSmooth: Float = 1.0 - smooth
        let eps: Float = 1e-9

        for k in 1..<half {
            let lr = specLR[k], li = specLI[k]
            let rr = specRR[k], ri = specRI[k]
            let pL = lr * lr + li * li
            let pR = rr * rr + ri * ri
            let xR = lr * rr + li * ri
            let xI = li * rr - lr * ri

            powerL[k] = smooth * powerL[k] + oneMinusSmooth * pL
            powerR[k] = smooth * powerR[k] + oneMinusSmooth * pR
            crossReal[k] = smooth * crossReal[k] + oneMinusSmooth * xR
            crossImag[k] = smooth * crossImag[k] + oneMinusSmooth * xI

            let denom = powerL[k] + powerR[k] + eps
            let balance = min(1.0, (2.0 * sqrtf(max(0.0, powerL[k] * powerR[k]))) / denom)
            let crossMag = hypotf(crossReal[k], crossImag[k])
            let similarity = min(balance, (2.0 * crossMag) / denom)

            let ambientGain = sqrtf(max(0.0, balance - similarity))
            let directGain = sqrtf(max(0.0, 1.0 - ambientGain * ambientGain))

            dirLR[k] = lr * directGain
            dirLI[k] = li * directGain
            dirRR[k] = rr * directGain
            dirRI[k] = ri * directGain

            ambLR[k] = lr * ambientGain
            ambLI[k] = li * ambientGain
            ambRR[k] = rr * ambientGain
            ambRI[k] = ri * ambientGain
        }

        inverseOverlapAdd(specR: dirLR, specI: dirLI, ola: &olaDirectL, out: &outDirectL)
        inverseOverlapAdd(specR: dirRR, specI: dirRI, ola: &olaDirectR, out: &outDirectR)
        inverseOverlapAdd(specR: ambLR, specI: ambLI, ola: &olaAmbientL, out: &outAmbientL)
        inverseOverlapAdd(specR: ambRR, specI: ambRI, ola: &olaAmbientR, out: &outAmbientR)

        for i in 0..<Self.hopSize {
            inRingL[i] = inRingL[Self.hopSize + i]
            inRingR[i] = inRingR[Self.hopSize + i]
        }
    }

    private func forwardFFT(_ time: [Float], outR: inout [Float], outI: inout [Float]) {
        let half = Self.halfFFT
        for i in 0..<half {
            even[i] = time[2 * i]
            odd[i] = time[2 * i + 1]
        }
        vDSP_DFT_Execute(forwardDFT, even, odd, &outR, &outI)
    }

    private func inverseOverlapAdd(specR: [Float], specI: [Float], ola: inout [Float], out: inout [Float]) {
        let half = Self.halfFFT
        vDSP_DFT_Execute(inverseDFT, specR, specI, &even, &odd)
        let scale = Float(1.0 / Double(2 * Self.fftSize))
        for i in 0..<half {
            timeTmp[2 * i] = even[i] * scale
            timeTmp[2 * i + 1] = odd[i] * scale
        }
        for i in 0..<Self.fftSize {
            ola[i] += timeTmp[i] * window[i]
        }
        for i in 0..<Self.hopSize {
            out[i] = ola[i]
            ola[i] = ola[Self.hopSize + i]
            ola[Self.hopSize + i] = 0
        }
    }
}
