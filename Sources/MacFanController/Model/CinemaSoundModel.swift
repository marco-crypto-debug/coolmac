import CoreAudio
import Foundation

public enum CinemaSoundMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case unified

    public var id: String { rawValue }

    public var title: String {
        L("Cinema Sound", "劇院音效")
    }

    public var compactTitle: String {
        L("Cinema", "劇院")
    }

    public var subtitle: String {
        L("Unified 3D spatial soundstage tuned for music, movies & voice", "統一 3D 空間聲場，兼顧音樂平衡、電影低音震撼與清晰人聲")
    }

    public var symbolName: String {
        "hifispeaker.2.fill"
    }
}

public enum AudioOutputCategory: String, Equatable, Codable, Sendable {
    case builtInSpeakers
    case headphones
    case externalSpeakers

    public var title: String {
        switch self {
        case .builtInSpeakers:
            return L("Built-in Speakers", "內置揚聲器")
        case .headphones:
            return L("Headphones", "耳機")
        case .externalSpeakers:
            return L("External Speakers", "外接揚聲器")
        }
    }

    public var supportsSpeakerXTC: Bool {
        self != .headphones
    }
}

public enum OutputRoutingOverride: String, CaseIterable, Identifiable, Codable, Sendable {
    case auto
    case forceHeadphones
    case forceSpeakers

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .auto:
            return L("Auto", "自動")
        case .forceHeadphones:
            return L("Headphones", "耳機")
        case .forceSpeakers:
            return L("Speakers", "喇叭")
        }
    }

    public func resolvedCategory(detected: AudioOutputCategory) -> AudioOutputCategory {
        switch self {
        case .auto:
            return detected
        case .forceHeadphones:
            return .headphones
        case .forceSpeakers:
            return detected == .builtInSpeakers ? .builtInSpeakers : .externalSpeakers
        }
    }
}

/// Best-in-class default room profile used automatically by the headphone BRIR engine.
public enum VirtualRoomPreset: String, CaseIterable, Identifiable, Codable, Sendable {
    case studioReference
    case cinemaHall
    case concertLive
    case customWAV

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .studioReference:
            return L("Studio", "錄音室")
        case .cinemaHall:
            return L("Cinema Hall", "杜比影廳")
        case .concertLive:
            return L("Live Stage", "Live 現場")
        case .customWAV:
            return L("Custom WAV", "自訂 WAV")
        }
    }

    public var subtitle: String {
        switch self {
        case .studioReference:
            return L("Tight nearfield control room with crisp out-of-head imaging", "精準近場混音室，清晰頭外結像")
        case .cinemaHall:
            return L("Wide theater early reflections with deep surround envelopment", "寬闊影廳早期反射與深層環繞包圍")
        case .concertLive:
            return L("Expansive live venue acoustics with lush lateral space", "開闊現場音樂廳與自然側向空間感")
        case .customWAV:
            return L("User-imported 4-ch True-Stereo BRIR or 14-ch HeSuVi WAV", "用戶匯入嘅 4 聲道 True-Stereo BRIR 或 14 聲道 HeSuVi WAV")
        }
    }
}

/// 4-channel True-Stereo BRIR kernel (`L->L`, `L->R`, `R->L`, `R->R`) at a specific sample rate.
public struct TrueStereoBRIRKernel: Sendable, Equatable {
    public let sampleRate: Double
    public let ll: [Float]
    public let lr: [Float]
    public let rl: [Float]
    public let rr: [Float]

    public var length: Int { ll.count }

    public init(sampleRate: Double, ll: [Float], lr: [Float], rl: [Float], rr: [Float]) {
        let n = min(ll.count, min(lr.count, min(rl.count, rr.count)))
        self.sampleRate = sampleRate
        self.ll = Array(ll.prefix(n))
        self.lr = Array(lr.prefix(n))
        self.rl = Array(rl.prefix(n))
        self.rr = Array(rr.prefix(n))
    }
}

public enum BRIRWaveParserError: Error, Equatable, Sendable {
    case invalidHeader
    case unsupportedFormat
    case unsupportedChannelCount(Int)
    case emptyData
}

/// Pure-Swift parser for 4-channel True-Stereo BRIR and 14-channel HeSuVi 7.1 HRIR WAV files.
public enum BRIRWaveParser {
    public static let maxKernelSeconds: Double = 0.65

    public static func parse(data: Data, targetSampleRate: Double? = nil) throws -> TrueStereoBRIRKernel {
        guard data.count >= 44 else { throw BRIRWaveParserError.invalidHeader }
        guard readFourCC(data, at: 0) == "RIFF", readFourCC(data, at: 8) == "WAVE" else {
            throw BRIRWaveParserError.invalidHeader
        }

        var audioFormat: UInt16 = 0
        var numChannels: Int = 0
        var sampleRate: Double = 0
        var bitsPerSample: UInt16 = 0
        var pcmDataOffset: Int? = nil
        var pcmDataSize: Int = 0

        var offset = 12
        while offset + 8 <= data.count {
            let chunkID = readFourCC(data, at: offset)
            let chunkSize = Int(readUInt32LE(data, at: offset + 4))
            let bodyStart = offset + 8
            let bodyEnd = min(data.count, bodyStart + chunkSize)

            if chunkID == "fmt " && bodyStart + 16 <= bodyEnd {
                audioFormat = readUInt16LE(data, at: bodyStart)
                numChannels = Int(readUInt16LE(data, at: bodyStart + 2))
                sampleRate = Double(readUInt32LE(data, at: bodyStart + 4))
                bitsPerSample = readUInt16LE(data, at: bodyStart + 14)
                if audioFormat == 0xFFFE && bodyStart + 26 <= bodyEnd {
                    audioFormat = readUInt16LE(data, at: bodyStart + 24)
                }
            } else if chunkID == "data" {
                pcmDataOffset = bodyStart
                pcmDataSize = max(0, bodyEnd - bodyStart)
                break
            }

            offset = bodyStart + chunkSize + (chunkSize & 1)
        }

        guard let dataStart = pcmDataOffset, pcmDataSize > 0, sampleRate >= 8_000 else {
            throw BRIRWaveParserError.emptyData
        }
        guard numChannels == 4 || numChannels == 14 else {
            throw BRIRWaveParserError.unsupportedChannelCount(numChannels)
        }

        let bytesPerSample = Int(bitsPerSample) / 8
        guard (audioFormat == 1 && (bitsPerSample == 16 || bitsPerSample == 24 || bitsPerSample == 32))
            || (audioFormat == 3 && bitsPerSample == 32) else {
            throw BRIRWaveParserError.unsupportedFormat
        }

        let frameStride = numChannels * bytesPerSample
        guard frameStride > 0 else { throw BRIRWaveParserError.unsupportedFormat }
        let rawFrameCount = pcmDataSize / frameStride
        let maxFrames = Int(sampleRate * maxKernelSeconds)
        let frameCount = min(rawFrameCount, maxFrames)
        guard frameCount > 0 else { throw BRIRWaveParserError.emptyData }

        // 4-ch True-Stereo: [0: LL, 1: LR, 2: RL, 3: RR]
        // 14-ch HeSuVi 7.1: [0: FL->L, 1: FL->R, 7: FR->R, 8: FR->L] (note reversed right-side ear order)
        let chLL = 0
        let chLR = 1
        let chRL = (numChannels == 14) ? 8 : 2
        let chRR = (numChannels == 14) ? 7 : 3

        var ll = [Float](repeating: 0, count: frameCount)
        var lr = [Float](repeating: 0, count: frameCount)
        var rl = [Float](repeating: 0, count: frameCount)
        var rr = [Float](repeating: 0, count: frameCount)

        data.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            let ptr = base.assumingMemoryBound(to: UInt8.self)
            for f in 0..<frameCount {
                let frameOffset = dataStart + f * frameStride
                ll[f] = decodeSample(ptr, offset: frameOffset + chLL * bytesPerSample, format: audioFormat, bits: bitsPerSample)
                lr[f] = decodeSample(ptr, offset: frameOffset + chLR * bytesPerSample, format: audioFormat, bits: bitsPerSample)
                rl[f] = decodeSample(ptr, offset: frameOffset + chRL * bytesPerSample, format: audioFormat, bits: bitsPerSample)
                rr[f] = decodeSample(ptr, offset: frameOffset + chRR * bytesPerSample, format: audioFormat, bits: bitsPerSample)
            }
        }

        var outSR = sampleRate
        if let targetSR = targetSampleRate, targetSR >= 8_000, abs(targetSR - sampleRate) > 1.0 {
            ll = resampleLinear(ll, from: sampleRate, to: targetSR)
            lr = resampleLinear(lr, from: sampleRate, to: targetSR)
            rl = resampleLinear(rl, from: sampleRate, to: targetSR)
            rr = resampleLinear(rr, from: sampleRate, to: targetSR)
            outSR = targetSR
        }

        // Energy-normalize so mono playback stays near unity without clipping
        let energyL = zip(ll, rl).reduce(0.0) { $0 + Double($1.0 + $1.1) * Double($1.0 + $1.1) }
        let energyR = zip(lr, rr).reduce(0.0) { $0 + Double($1.0 + $1.1) * Double($1.0 + $1.1) }
        let avgEnergy = 0.5 * (energyL + energyR)
        if avgEnergy > 1e-6 {
            let scale = Float(min(4.0, 1.0 / sqrt(avgEnergy)))
            for i in 0..<ll.count {
                ll[i] *= scale
                lr[i] *= scale
                rl[i] *= scale
                rr[i] *= scale
            }
        }

        return TrueStereoBRIRKernel(sampleRate: outSR, ll: ll, lr: lr, rl: rl, rr: rr)
    }

    private static func readFourCC(_ data: Data, at offset: Int) -> String {
        guard offset + 4 <= data.count else { return "" }
        return String(decoding: data[offset..<(offset + 4)], as: UTF8.self)
    }

    private static func readUInt16LE(_ data: Data, at offset: Int) -> UInt16 {
        UInt16(data[offset]) | (UInt16(data[offset + 1]) << 8)
    }

    private static func readUInt32LE(_ data: Data, at offset: Int) -> UInt32 {
        UInt32(data[offset])
            | (UInt32(data[offset + 1]) << 8)
            | (UInt32(data[offset + 2]) << 16)
            | (UInt32(data[offset + 3]) << 24)
    }

    @inline(__always)
    private static func decodeSample(_ ptr: UnsafePointer<UInt8>, offset: Int, format: UInt16, bits: UInt16) -> Float {
        if format == 3 && bits == 32 {
            let raw = UInt32(ptr[offset])
                | (UInt32(ptr[offset + 1]) << 8)
                | (UInt32(ptr[offset + 2]) << 16)
                | (UInt32(ptr[offset + 3]) << 24)
            let value = Float(bitPattern: raw)
            return value.isFinite ? value : 0
        }
        switch bits {
        case 16:
            let u = UInt16(ptr[offset]) | (UInt16(ptr[offset + 1]) << 8)
            return Float(Int16(bitPattern: u)) * (1.0 / 32768.0)
        case 24:
            var v = Int32(ptr[offset]) | (Int32(ptr[offset + 1]) << 8) | (Int32(ptr[offset + 2]) << 16)
            if (v & 0x0080_0000) != 0 { v |= Int32(bitPattern: 0xFF00_0000) }
            return Float(v) * (1.0 / 8_388_608.0)
        case 32:
            let u = UInt32(ptr[offset])
                | (UInt32(ptr[offset + 1]) << 8)
                | (UInt32(ptr[offset + 2]) << 16)
                | (UInt32(ptr[offset + 3]) << 24)
            return Float(Int32(bitPattern: u)) * (1.0 / 2_147_483_648.0)
        default:
            return 0
        }
    }

    private static func resampleLinear(_ input: [Float], from srcSR: Double, to dstSR: Double) -> [Float] {
        guard !input.isEmpty else { return [] }
        let ratio = srcSR / dstSR
        let outCount = max(1, Int(round(Double(input.count) * dstSR / srcSR)))
        var out = [Float](repeating: 0, count: outCount)
        let maxIdx = input.count - 1
        for i in 0..<outCount {
            let pos = Double(i) * ratio
            let idx0 = min(maxIdx, Int(pos))
            let idx1 = min(maxIdx, idx0 + 1)
            let frac = Float(pos - Double(idx0))
            out[i] = input[idx0] + (input[idx1] - input[idx0]) * frac
        }
        return out
    }
}

public struct CinemaAudioOutputDeviceInfo: Equatable, Sendable {
    public let name: String
    public let category: AudioOutputCategory

    public init(name: String, category: AudioOutputCategory) {
        self.name = name
        self.category = category
    }
}

public enum CinemaCalibrationTone: String, CaseIterable, Identifiable, Equatable, Sendable {
    case off
    case pinkNoise
    case centerCheck

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .off:
            return L("Off", "關閉")
        case .pinkNoise:
            return L("Stage Pink Noise", "寬聲場粉紅噪音")
        case .centerCheck:
            return L("Ear-Cover Center", "單耳遮蔽校準音")
        }
    }
}

public struct CinemaModeTuning: Equatable, Sendable {
    public let bassFreq: Double
    public let bassGainDB: Double
    public let mudFreq: Double
    public let mudGainDB: Double
    public let presenceFreq: Double
    public let presenceGainDB: Double
    public let airFreq: Double
    public let airGainDB: Double
    public let bassHarmonicMix: Float
    public let spatialSideGain: Float
    public let raceFeedbackGain: Float
    public let reflectionWet: Float
    public let reflectionFeedback: Float
    public let makeupGain: Float

    public static func tuning(for mode: CinemaSoundMode) -> CinemaModeTuning {
        // Cinema (Movie) tuning with the full 3D spatial soundstage.
        let unifiedSideGain: Float = 2.15
        let unifiedRaceGain: Float = 0.60
        let unifiedReflWet: Float = 0.24
        let unifiedReflFeedback: Float = 0.18

        switch mode {
        case .unified:
            return CinemaModeTuning(
                bassFreq: 85.0, bassGainDB: 6.0,
                mudFreq: 260.0, mudGainDB: -2.2,
                presenceFreq: 2600.0, presenceGainDB: 3.1,
                airFreq: 10000.0, airGainDB: 3.6,
                bassHarmonicMix: 0.16,
                spatialSideGain: unifiedSideGain,
                raceFeedbackGain: unifiedRaceGain,
                reflectionWet: unifiedReflWet,
                reflectionFeedback: unifiedReflFeedback,
                makeupGain: 1.24
            )
        }
    }
}

public enum CinemaAcousticMath {
    public static let speedOfSoundMetersPerSecond: Double = 343.0
    public static let averageHeadWidthMeters: Double = 0.175
    public static let minListeningDistanceCm: Double = 35.0
    public static let maxListeningDistanceCm: Double = 100.0
    public static let defaultListeningDistanceCm: Double = 100.0
    public static let minXTCDelaySeconds: Double = 0.000060
    public static let maxXTCDelaySeconds: Double = 0.000320
    public static let defaultBuiltInSpeakerSpacingMeters: Double = 0.29
    public static let minBuiltInSpeakerSpacingMeters: Double = 0.26
    public static let maxBuiltInSpeakerSpacingMeters: Double = 0.32
    public static let externalSpeakerSpacingMeters: Double = 0.60

    public static func clampDistanceCm(_ cm: Double) -> Double {
        guard cm.isFinite else { return defaultListeningDistanceCm }
        return max(minListeningDistanceCm, min(maxListeningDistanceCm, cm))
    }

    public static func speakerSpacingMeters(
        for category: AudioOutputCategory,
        builtInDisplayWidthMeters: Double? = nil
    ) -> Double {
        switch category {
        case .externalSpeakers:
            return externalSpeakerSpacingMeters
        case .builtInSpeakers, .headphones:
            if let width = builtInDisplayWidthMeters, width.isFinite, width > 0.15, width < 0.60 {
                return max(minBuiltInSpeakerSpacingMeters, min(maxBuiltInSpeakerSpacingMeters, width * 0.92))
            }
            return defaultBuiltInSpeakerSpacingMeters
        }
    }

    public static func raceDelaySeconds(
        speakerSpacingMeters: Double,
        listeningDistanceCm: Double
    ) -> Double {
        let clampedDistMeters = clampDistanceCm(listeningDistanceCm) / 100.0
        let spacing = max(0.18, min(1.50, speakerSpacingMeters))
        let halfSpanDiff = 0.5 * (spacing - averageHeadWidthMeters)
        let halfSpanSum = 0.5 * (spacing + averageHeadWidthMeters)

        let ipsilateral = hypot(clampedDistMeters, halfSpanDiff)
        let contralateral = hypot(clampedDistMeters, halfSpanSum)
        let pathDiff = max(0.0, contralateral - ipsilateral)
        let diffractionCorrected = (pathDiff / speedOfSoundMetersPerSecond) * 1.22
        return max(minXTCDelaySeconds, min(maxXTCDelaySeconds, diffractionCorrected))
    }

    public static func raceDelaySeconds(
        outputCategory: AudioOutputCategory,
        builtInDisplayWidthMeters: Double? = nil,
        listeningDistanceCm: Double
    ) -> Double {
        raceDelaySeconds(
            speakerSpacingMeters: speakerSpacingMeters(
                for: outputCategory,
                builtInDisplayWidthMeters: builtInDisplayWidthMeters
            ),
            listeningDistanceCm: listeningDistanceCm
        )
    }

    public static func classifyOutputDevice(
        name: String,
        transportType: UInt32?,
        dataSource: UInt32?,
        streamTerminalType: UInt32? = nil
    ) -> AudioOutputCategory {
        let lower = name.lowercased()
        let headphoneTokens = [
            "airpods", "headphone", "headset", "earpods", "earbud", "buds",
            "beats", "wh-1000", "wf-1000", "qc35", "qc45", "quietcomfort",
            "momentum", "sennheiser", "bose nc", "iem", "earphone",
            "耳機", "頭戴", "耳机", "外置耳机", "ヘッドフォン", "イヤホン"
        ]
        let externalSpeakerTokens = [
            "homepod", "soundbar", "monitor", "display", "studio display",
            "pro display", "hdmi", "speaker", "揚聲器", "喇叭", "扬声器",
            "jbl", "marshall", "soundlink", "sonos", "ue boom", "megaboom",
            "wonderboom", "beosound", "tribit", "soundcore", "harman", "kardon"
        ]

        let internalSpeakerFourCC: UInt32 = 0x6973706B
        let headphoneJackFourCC: UInt32 = 0x6864706E
        // UAC2 / CoreAudio stream terminal types
        let terminalSpeaker: UInt32 = 0x0301
        let terminalHeadphones: UInt32 = 0x0302
        let terminalHeadset: UInt32 = 0x0402

        if let transport = transportType {
            if transport == kAudioDeviceTransportTypeBuiltIn {
                if dataSource == headphoneJackFourCC {
                    return .headphones
                }
                if dataSource == internalSpeakerFourCC {
                    return .builtInSpeakers
                }
                if streamTerminalType == terminalHeadphones || streamTerminalType == terminalHeadset {
                    return .headphones
                }
                if headphoneTokens.contains(where: { lower.contains($0) }) {
                    return .headphones
                }
                return .builtInSpeakers
            }

            if transport == kAudioDeviceTransportTypeBluetooth || transport == kAudioDeviceTransportTypeBluetoothLE {
                if externalSpeakerTokens.contains(where: { lower.contains($0) }) {
                    return .externalSpeakers
                }
                if headphoneTokens.contains(where: { lower.contains($0) }) {
                    return .headphones
                }
                if streamTerminalType == terminalSpeaker {
                    return .externalSpeakers
                }
                return .headphones
            }

            if transport == kAudioDeviceTransportTypeUSB {
                if streamTerminalType == terminalHeadphones || streamTerminalType == terminalHeadset {
                    return .headphones
                }
                if headphoneTokens.contains(where: { lower.contains($0) }) {
                    return .headphones
                }
                if streamTerminalType == terminalSpeaker || externalSpeakerTokens.contains(where: { lower.contains($0) }) {
                    return .externalSpeakers
                }
                return .externalSpeakers
            }
        }

        if streamTerminalType == terminalHeadphones || streamTerminalType == terminalHeadset {
            return .headphones
        }

        if headphoneTokens.contains(where: { lower.contains($0) }) {
            return .headphones
        }

        if transportType == nil && (lower.contains("macbook") || lower.contains("built-in") || lower.contains("內置")) {
            return .builtInSpeakers
        }

        return .externalSpeakers
    }
}
