import CoreAudio
import Foundation

public enum CinemaSoundMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case naturalWide
    case cinema
    case vocal

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .naturalWide:
            return L("Music", "音樂")
        case .cinema:
            return L("Movie", "電影")
        case .vocal:
            return L("Podcast", "Podcast")
        }
    }

    public var compactTitle: String {
        switch self {
        case .naturalWide:
            return L("Music", "音樂")
        case .cinema:
            return L("Movie", "電影")
        case .vocal:
            return L("Podcast", "Podcast")
        }
    }

    public var subtitle: String {
        switch self {
        case .naturalWide:
            return L("True-to-source balance for songs & albums with full 3D soundstage", "忠實平衡音色，適合聽歌與專輯，搭配滿格 3D 空間感")
        case .cinema:
            return L("Deep sub-bass rumble & crisp detail for films & games with full 3D soundstage", "厚實低音震撼與通透細節，適合睇戲打機，搭配滿格 3D 空間感")
        case .vocal:
            return L("Clear voice focus with reduced muddiness for podcasts, YouTube & calls", "削弱渾濁並突出人聲對白，適合 Podcast、YouTube 與會議")
        }
    }

    public var symbolName: String {
        switch self {
        case .naturalWide:
            return "music.quarternote.3"
        case .cinema:
            return "film.stack"
        case .vocal:
            return "waveform.and.mic"
        }
    }
}

public enum MacBookSpeakerProfile: String, CaseIterable, Identifiable, Codable, Sendable {
    case mbp14
    case mbp16
    case macBookAir13
    case macBookAir15
    case desktopNearfield

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .mbp14:
            return L("14\" MacBook Pro", "14 吋 MacBook Pro")
        case .mbp16:
            return L("16\" MacBook Pro", "16 吋 MacBook Pro")
        case .macBookAir13:
            return L("13\" MacBook Air", "13 吋 MacBook Air")
        case .macBookAir15:
            return L("15\" MacBook Air", "15 吋 MacBook Air")
        case .desktopNearfield:
            return L("Desktop Speakers", "桌面外接喇叭")
        }
    }

    /// Physical center-to-center tweeter/speaker spacing in meters.
    public var speakerSpacingMeters: Double {
        switch self {
        case .mbp14:
            return 0.28
        case .mbp16:
            return 0.32
        case .macBookAir13:
            return 0.26
        case .macBookAir15:
            return 0.30
        case .desktopNearfield:
            return 0.60
        }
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
        // Unified maximum 3D spatial soundstage across all 3 tonal profiles;
        // the user's 0%–100% Spatial Intensity slider directly scales this stage.
        let unifiedSideGain: Float = 2.15
        let unifiedRaceGain: Float = 0.60
        let unifiedReflWet: Float = 0.24
        let unifiedReflFeedback: Float = 0.18

        switch mode {
        case .naturalWide:
            return CinemaModeTuning(
                bassFreq: 80.0, bassGainDB: 1.8,
                mudFreq: 250.0, mudGainDB: -1.0,
                presenceFreq: 2800.0, presenceGainDB: 0.8,
                airFreq: 11000.0, airGainDB: 1.4,
                bassHarmonicMix: 0.04,
                spatialSideGain: unifiedSideGain,
                raceFeedbackGain: unifiedRaceGain,
                reflectionWet: unifiedReflWet,
                reflectionFeedback: unifiedReflFeedback,
                makeupGain: 1.14
            )
        case .cinema:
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
        case .vocal:
            return CinemaModeTuning(
                bassFreq: 90.0, bassGainDB: 0.8,
                mudFreq: 280.0, mudGainDB: -3.2,
                presenceFreq: 2400.0, presenceGainDB: 4.2,
                airFreq: 9500.0, airGainDB: 1.8,
                bassHarmonicMix: 0.02,
                spatialSideGain: unifiedSideGain,
                raceFeedbackGain: unifiedRaceGain,
                reflectionWet: unifiedReflWet,
                reflectionFeedback: unifiedReflFeedback,
                makeupGain: 1.16
            )
        }
    }
}

public enum CinemaAcousticMath {
    public static let speedOfSoundMetersPerSecond: Double = 343.0
    public static let averageHeadWidthMeters: Double = 0.175
    public static let minListeningDistanceCm: Double = 35.0
    public static let maxListeningDistanceCm: Double = 100.0
    public static let defaultListeningDistanceCm: Double = 55.0
    public static let minXTCDelaySeconds: Double = 0.000060
    public static let maxXTCDelaySeconds: Double = 0.000320

    public static func clampDistanceCm(_ cm: Double) -> Double {
        guard cm.isFinite else { return defaultListeningDistanceCm }
        return max(minListeningDistanceCm, min(maxListeningDistanceCm, cm))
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
        profile: MacBookSpeakerProfile,
        listeningDistanceCm: Double
    ) -> Double {
        raceDelaySeconds(
            speakerSpacingMeters: profile.speakerSpacingMeters,
            listeningDistanceCm: listeningDistanceCm
        )
    }

    public static func classifyOutputDevice(
        name: String,
        transportType: UInt32?,
        dataSource: UInt32?
    ) -> AudioOutputCategory {
        let lower = name.lowercased()
        let headphoneTokens = [
            "airpods", "headphone", "headset", "earpods", "earbud", "buds",
            "beats", "wh-1000", "wf-1000", "qc35", "qc45", "quietcomfort",
            "momentum", "sennheiser", "bose nc", "耳機", "頭戴"
        ]
        let externalSpeakerTokens = [
            "homepod", "soundbar", "monitor", "display", "studio display",
            "pro display", "hdmi", "speaker", "揚聲器", "喇叭"
        ]

        let internalSpeakerFourCC: UInt32 = 0x6973706B
        let headphoneJackFourCC: UInt32 = 0x6864706E

        if let transport = transportType {
            if transport == kAudioDeviceTransportTypeBuiltIn {
                if dataSource == headphoneJackFourCC {
                    return .headphones
                }
                if dataSource == internalSpeakerFourCC {
                    return .builtInSpeakers
                }
                if headphoneTokens.contains(where: { lower.contains($0) }) {
                    return .headphones
                }
                return .builtInSpeakers
            }

            if transport == kAudioDeviceTransportTypeBluetooth || transport == kAudioDeviceTransportTypeBluetoothLE {
                if headphoneTokens.contains(where: { lower.contains($0) }) {
                    return .headphones
                }
                if externalSpeakerTokens.contains(where: { lower.contains($0) }) {
                    return .externalSpeakers
                }
                return .headphones
            }
        }

        if headphoneTokens.contains(where: { lower.contains($0) }) {
            return .headphones
        }

        if transportType == nil && (lower.contains("macbook") || lower.contains("built-in") || lower.contains("內置")) {
            return .builtInSpeakers
        }

        return .externalSpeakers
    }

    public static func defaultSpeakerProfile(screenWidthPoints: Double) -> MacBookSpeakerProfile {
        if screenWidthPoints >= 1700 {
            return .mbp16
        }
        if screenWidthPoints >= 1510 {
            return .mbp14
        }
        return .macBookAir13
    }
}
