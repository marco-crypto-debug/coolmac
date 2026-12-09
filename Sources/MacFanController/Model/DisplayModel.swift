import CoreGraphics
import Foundation

public enum DisplayInputSource: UInt16, Codable, CaseIterable, Identifiable, Sendable {
    case vga1 = 0x01
    case dvi1 = 0x03
    case dvi2 = 0x04
    case displayPort1 = 0x0F
    case displayPort2 = 0x10
    case hdmi1 = 0x11
    case hdmi2 = 0x12
    case hdmi3 = 0x13
    case usbC = 0x1B
    case usbC2 = 0x1C

    public var id: UInt16 { rawValue }

    public var title: String {
        switch self {
        case .vga1: return "VGA"
        case .dvi1: return "DVI 1"
        case .dvi2: return "DVI 2"
        case .displayPort1: return "DisplayPort 1"
        case .displayPort2: return "DisplayPort 2"
        case .hdmi1: return "HDMI 1"
        case .hdmi2: return "HDMI 2"
        case .hdmi3: return "HDMI 3"
        case .usbC: return "USB-C"
        case .usbC2: return "USB-C 2"
        }
    }

    public var symbolName: String {
        switch self {
        case .usbC, .usbC2: return "cable.connector"
        case .hdmi1, .hdmi2, .hdmi3: return "tv"
        case .displayPort1, .displayPort2: return "display"
        case .dvi1, .dvi2, .vga1: return "cable.connector.horizontal"
        }
    }

    public static func displayTitle(for rawValue: UInt16) -> String {
        if let known = DisplayInputSource(rawValue: rawValue) {
            return known.title
        }
        let hex = String(format: "0x%02X", rawValue)
        return L("Input (\(hex))", "輸入源 (\(hex))")
    }
}

public struct DisplayModeDescriptor: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let modeNumber: Int32
    public let logicalWidth: Int
    public let logicalHeight: Int
    public let pixelWidth: Int
    public let pixelHeight: Int
    public let refreshRate: Double
    public let isHiDPI: Bool
    public let isUsableForDesktopGUI: Bool

    public init(
        modeNumber: Int32,
        logicalWidth: Int,
        logicalHeight: Int,
        pixelWidth: Int,
        pixelHeight: Int,
        refreshRate: Double,
        isHiDPI: Bool,
        isUsableForDesktopGUI: Bool = true
    ) {
        self.modeNumber = modeNumber
        self.logicalWidth = max(1, logicalWidth)
        self.logicalHeight = max(1, logicalHeight)
        self.pixelWidth = max(1, pixelWidth)
        self.pixelHeight = max(1, pixelHeight)
        self.refreshRate = refreshRate.isFinite && refreshRate > 0 ? refreshRate : 60.0
        self.isHiDPI = isHiDPI
        self.isUsableForDesktopGUI = isUsableForDesktopGUI
        let hzInt = Int(round(self.refreshRate))
        self.id = "\(self.logicalWidth)x\(self.logicalHeight)_\(self.pixelWidth)x\(self.pixelHeight)_\(hzInt)_\(isHiDPI ? "hi" : "lo")"
    }

    public var scaleFactor: Double {
        Double(pixelWidth) / Double(max(1, logicalWidth))
    }

    public var resolutionLabel: String {
        "\(logicalWidth) × \(logicalHeight)"
    }

    public var refreshRateLabel: String {
        let rounded = Int(round(refreshRate))
        if abs(refreshRate - Double(rounded)) < 0.25 {
            return "\(rounded) Hz"
        }
        return String(format: "%.2f Hz", refreshRate)
    }

    public var aspectRatioLabel: String {
        let g = Self.gcd(logicalWidth, logicalHeight)
        let aw = logicalWidth / max(1, g)
        let ah = logicalHeight / max(1, g)
        if aw == 8 && ah == 5 { return "16:10" }
        if aw == 64 && ah == 27 { return "21:9" }
        if aw == 43 && ah == 18 { return "21:9" }
        return "\(aw):\(ah)"
    }

    private static func gcd(_ a: Int, _ b: Int) -> Int {
        var x = abs(a)
        var y = abs(b)
        while y != 0 {
            let r = x % y
            x = y
            y = r
        }
        return max(1, x)
    }
}

public struct DisplayResolutionOption: Identifiable, Equatable, Sendable {
    public let id: String
    public let logicalWidth: Int
    public let logicalHeight: Int
    public let pixelWidth: Int
    public let pixelHeight: Int
    public let isHiDPI: Bool
    public let modes: [DisplayModeDescriptor]

    public init(
        logicalWidth: Int,
        logicalHeight: Int,
        pixelWidth: Int,
        pixelHeight: Int,
        isHiDPI: Bool,
        modes: [DisplayModeDescriptor]
    ) {
        self.logicalWidth = logicalWidth
        self.logicalHeight = logicalHeight
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.isHiDPI = isHiDPI
        self.modes = modes.sorted { $0.refreshRate > $1.refreshRate }
        self.id = "\(logicalWidth)x\(logicalHeight)_\(isHiDPI ? "hi" : "lo")"
    }

    public var resolutionLabel: String {
        "\(logicalWidth) × \(logicalHeight)"
    }

    public var aspectRatioLabel: String {
        modes.first?.aspectRatioLabel ?? ""
    }
}

public struct VirtualDisplayPresetConfig: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var width: Int
    public var height: Int
    public var refreshRate: Double
    public var hiDPI: Bool
    public var isEnabled: Bool
    public var isBuiltin: Bool
    public var mirrorSourceDisplayID: UInt32?

    public init(
        id: UUID = UUID(),
        name: String,
        width: Int,
        height: Int,
        refreshRate: Double = 60.0,
        hiDPI: Bool = true,
        isEnabled: Bool = false,
        isBuiltin: Bool = false,
        mirrorSourceDisplayID: UInt32? = nil
    ) {
        self.id = id
        self.name = name
        self.width = max(640, min(7680, width))
        self.height = max(480, min(4320, height))
        self.refreshRate = max(24.0, min(240.0, refreshRate.isFinite ? refreshRate : 60.0))
        self.hiDPI = hiDPI
        self.isEnabled = isEnabled
        self.isBuiltin = isBuiltin
        self.mirrorSourceDisplayID = mirrorSourceDisplayID
    }

    public var resolutionLabel: String {
        "\(width) × \(height)\(hiDPI ? " HiDPI" : "")"
    }

    public static func defaultPresets() -> [VirtualDisplayPresetConfig] {
        [
            VirtualDisplayPresetConfig(
                id: UUID(uuidString: "11111111-1111-1111-1111-111111111101")!,
                name: "4K Studio Dummy",
                width: 3840,
                height: 2160,
                refreshRate: 60.0,
                hiDPI: true,
                isEnabled: false,
                isBuiltin: true
            ),
            VirtualDisplayPresetConfig(
                id: UUID(uuidString: "11111111-1111-1111-1111-111111111102")!,
                name: "QHD Retina Virtual",
                width: 2560,
                height: 1440,
                refreshRate: 60.0,
                hiDPI: true,
                isEnabled: false,
                isBuiltin: true
            ),
            VirtualDisplayPresetConfig(
                id: UUID(uuidString: "11111111-1111-1111-1111-111111111103")!,
                name: "MacBook 16:10 Virtual",
                width: 2560,
                height: 1600,
                refreshRate: 60.0,
                hiDPI: true,
                isEnabled: false,
                isBuiltin: true
            ),
            VirtualDisplayPresetConfig(
                id: UUID(uuidString: "11111111-1111-1111-1111-111111111104")!,
                name: "Ultrawide 21:9",
                width: 3440,
                height: 1440,
                refreshRate: 60.0,
                hiDPI: true,
                isEnabled: false,
                isBuiltin: true
            ),
            VirtualDisplayPresetConfig(
                id: UUID(uuidString: "11111111-1111-1111-1111-111111111105")!,
                name: "1080p Stream / PiP",
                width: 1920,
                height: 1080,
                refreshRate: 60.0,
                hiDPI: true,
                isEnabled: false,
                isBuiltin: true
            ),
            VirtualDisplayPresetConfig(
                id: UUID(uuidString: "11111111-1111-1111-1111-111111111106")!,
                name: "Portrait Sidecar",
                width: 1080,
                height: 1920,
                refreshRate: 60.0,
                hiDPI: true,
                isEnabled: false,
                isBuiltin: true
            )
        ]
    }
}

public struct DisplayPerScreenSettings: Codable, Equatable, Sendable {
    public var softwareBrightness: Double
    public var colorWarmth: Double
    public var xdrBoostEnabled: Bool
    public var xdrBoostIntensity: Double

    public init(
        softwareBrightness: Double = 1.0,
        colorWarmth: Double = 0.0,
        xdrBoostEnabled: Bool = false,
        xdrBoostIntensity: Double = 0.85
    ) {
        self.softwareBrightness = max(0.25, min(1.0, softwareBrightness.isFinite ? softwareBrightness : 1.0))
        self.colorWarmth = max(0.0, min(1.0, colorWarmth.isFinite ? colorWarmth : 0.0))
        self.xdrBoostEnabled = xdrBoostEnabled
        self.xdrBoostIntensity = max(0.0, min(1.0, xdrBoostIntensity.isFinite ? xdrBoostIntensity : 0.85))
    }

    public var isColorTableNeutral: Bool {
        softwareBrightness >= 0.999 && colorWarmth <= 0.001 && !xdrBoostEnabled
    }

    public var xdrBoostGain: Double {
        guard xdrBoostEnabled else { return 1.0 }
        let clampedIntensity = max(0.0, min(1.0, xdrBoostIntensity.isFinite ? xdrBoostIntensity : 0.85))
        return 1.0 + clampedIntensity * 1.0
    }
}

public struct HiDPIBridgeOption: Identifiable, Equatable, Hashable, Sendable {
    public let width: Int
    public let height: Int
    public let backingWidth: Int
    public let backingHeight: Int

    public init(width: Int, height: Int) {
        self.width = max(640, min(3840, width))
        self.height = max(480, min(2160, height))
        self.backingWidth = self.width * 2
        self.backingHeight = self.height * 2
    }

    public var id: String { "\(width)x\(height)" }
    public var resolutionLabel: String { "\(width) × \(height)" }
}

public struct ManagedDisplayInfo: Identifiable, Equatable, Sendable {
    public let id: CGDirectDisplayID
    public var name: String
    public var vendorID: UInt32
    public var modelID: UInt32
    public var serialNumber: UInt32
    public var isBuiltIn: Bool
    public var isMain: Bool
    public var isVirtual: Bool
    public var mirrorMasterID: CGDirectDisplayID?

    public var logicalWidth: Int
    public var logicalHeight: Int
    public var pixelWidth: Int
    public var pixelHeight: Int
    public var refreshRate: Double
    public var isHiDPI: Bool
    public var backingScaleFactor: CGFloat
    public var rotationDegrees: Int

    public var bridgedHiDPIWidth: Int?
    public var bridgedHiDPIHeight: Int?
    public var bridgedHiDPIRefreshRate: Double?

    public var supportsNativeBrightness: Bool
    public var supportsDDC: Bool
    public var supportsXDRBoost: Bool
    public var currentEDRHeadroom: Double
    public var maxPotentialEDRHeadroom: Double

    public var nativeBrightness: Double?
    public var ddcBrightness: Int?
    public var ddcContrast: Int?
    public var ddcVolume: Int?
    public var ddcMuted: Bool
    public var ddcInputSource: UInt16?

    public var softwareBrightness: Double
    public var colorWarmth: Double
    public var xdrBoostEnabled: Bool
    public var xdrBoostIntensity: Double

    public var resolutionOptions: [DisplayResolutionOption]

    public init(
        id: CGDirectDisplayID,
        name: String,
        vendorID: UInt32 = 0,
        modelID: UInt32 = 0,
        serialNumber: UInt32 = 0,
        isBuiltIn: Bool = false,
        isMain: Bool = false,
        isVirtual: Bool = false,
        mirrorMasterID: CGDirectDisplayID? = nil,
        logicalWidth: Int = 1920,
        logicalHeight: Int = 1080,
        pixelWidth: Int = 1920,
        pixelHeight: Int = 1080,
        refreshRate: Double = 60.0,
        isHiDPI: Bool = false,
        backingScaleFactor: CGFloat = 1.0,
        rotationDegrees: Int = 0,
        bridgedHiDPIWidth: Int? = nil,
        bridgedHiDPIHeight: Int? = nil,
        bridgedHiDPIRefreshRate: Double? = nil,
        supportsNativeBrightness: Bool = false,
        supportsDDC: Bool = false,
        supportsXDRBoost: Bool = false,
        currentEDRHeadroom: Double = 1.0,
        maxPotentialEDRHeadroom: Double = 1.0,
        nativeBrightness: Double? = nil,
        ddcBrightness: Int? = nil,
        ddcContrast: Int? = nil,
        ddcVolume: Int? = nil,
        ddcMuted: Bool = false,
        ddcInputSource: UInt16? = nil,
        softwareBrightness: Double = 1.0,
        colorWarmth: Double = 0.0,
        xdrBoostEnabled: Bool = false,
        xdrBoostIntensity: Double = 0.85,
        resolutionOptions: [DisplayResolutionOption] = []
    ) {
        self.id = id
        self.name = name
        self.vendorID = vendorID
        self.modelID = modelID
        self.serialNumber = serialNumber
        self.isBuiltIn = isBuiltIn
        self.isMain = isMain
        self.isVirtual = isVirtual
        self.mirrorMasterID = mirrorMasterID
        self.logicalWidth = logicalWidth
        self.logicalHeight = logicalHeight
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.refreshRate = refreshRate
        self.isHiDPI = isHiDPI
        self.backingScaleFactor = backingScaleFactor
        self.rotationDegrees = rotationDegrees
        self.bridgedHiDPIWidth = bridgedHiDPIWidth
        self.bridgedHiDPIHeight = bridgedHiDPIHeight
        self.bridgedHiDPIRefreshRate = bridgedHiDPIRefreshRate
        self.supportsNativeBrightness = supportsNativeBrightness
        self.supportsDDC = supportsDDC
        self.supportsXDRBoost = supportsXDRBoost
        self.currentEDRHeadroom = currentEDRHeadroom
        self.maxPotentialEDRHeadroom = maxPotentialEDRHeadroom
        self.nativeBrightness = nativeBrightness
        self.ddcBrightness = ddcBrightness
        self.ddcContrast = ddcContrast
        self.ddcVolume = ddcVolume
        self.ddcMuted = ddcMuted
        self.ddcInputSource = ddcInputSource
        self.softwareBrightness = softwareBrightness
        self.colorWarmth = colorWarmth
        self.xdrBoostEnabled = xdrBoostEnabled
        self.xdrBoostIntensity = xdrBoostIntensity
        self.resolutionOptions = resolutionOptions
    }

    public var isUsingHiDPIBridge: Bool {
        bridgedHiDPIWidth != nil && bridgedHiDPIHeight != nil
    }

    public var effectiveLogicalWidth: Int {
        bridgedHiDPIWidth ?? logicalWidth
    }

    public var effectiveLogicalHeight: Int {
        bridgedHiDPIHeight ?? logicalHeight
    }

    public var effectiveRefreshRate: Double {
        bridgedHiDPIRefreshRate ?? refreshRate
    }

    public var effectiveIsHiDPI: Bool {
        isUsingHiDPIBridge || isHiDPI
    }

    public var persistenceKey: String {
        "\(vendorID)-\(modelID)-\(serialNumber)-\(name)"
    }

    public var kindBadgeText: String {
        if isVirtual { return L("Virtual", "虛擬") }
        if isBuiltIn { return L("Built-in", "內建") }
        return supportsDDC ? L("External · DDC", "外接 · DDC") : L("External", "外接")
    }

    public var activeResolutionSummary: String {
        let hz = Int(round(effectiveRefreshRate))
        return "\(effectiveLogicalWidth) × \(effectiveLogicalHeight) @ \(hz)Hz"
    }

    /// High-resolution 2× HiDPI bridge presets matched to this external monitor's aspect ratio.
    public var recommendedHiDPIBridgeOptions: [HiDPIBridgeOption] {
        guard !isBuiltIn && !isVirtual else { return [] }
        let maxW = max(logicalWidth, resolutionOptions.map(\.pixelWidth).max() ?? logicalWidth)
        let maxH = max(logicalHeight, resolutionOptions.map(\.pixelHeight).max() ?? logicalHeight)
        guard maxW >= 1280, maxH >= 720 else { return [] }

        let aspect = Double(maxW) / Double(max(1, maxH))
        var candidates: [(Int, Int)] = []
        if abs(aspect - (16.0 / 9.0)) < 0.08 {
            candidates = [
                (2560, 1440),
                (2048, 1152),
                (1920, 1080),
                (1600, 900)
            ]
        } else if abs(aspect - (16.0 / 10.0)) < 0.08 {
            candidates = [
                (2560, 1600),
                (2048, 1280),
                (1920, 1200),
                (1680, 1050)
            ]
        } else if abs(aspect - (21.0 / 9.0)) < 0.12 {
            candidates = [
                (3440, 1440),
                (2560, 1080)
            ]
        } else {
            let cappedW = min(3840, maxW) & ~1
            let cappedH = min(2160, maxH) & ~1
            candidates = [
                (cappedW, cappedH),
                ((cappedW * 4 / 5) & ~1, (cappedH * 4 / 5) & ~1),
                ((cappedW * 3 / 4) & ~1, (cappedH * 3 / 4) & ~1)
            ]
        }

        // Only expose bridge targets up to native panel width (or 3840x2160) that aren't already native HiDPI
        let limitW = max(2560, min(3840, maxW))
        let limitH = max(1440, min(2160, maxH))
        var seen = Set<String>()
        var result: [HiDPIBridgeOption] = []
        for (w, h) in candidates where w >= 1280 && h >= 720 && w <= limitW && h <= limitH {
            let alreadyNativeHiDPI = resolutionOptions.contains {
                $0.logicalWidth == w && $0.logicalHeight == h && $0.isHiDPI
            }
            if !alreadyNativeHiDPI && seen.insert("\(w)x\(h)").inserted {
                result.append(HiDPIBridgeOption(width: w, height: h))
            }
        }
        return result
    }

    public var primaryHardwareBrightnessPercent: Int? {
        if supportsNativeBrightness, let b = nativeBrightness {
            return max(0, min(100, Int(round(b * 100.0))))
        }
        if supportsDDC, let ddc = ddcBrightness {
            return max(0, min(100, ddc))
        }
        return nil
    }
}

// MARK: - EDID Parser (128-byte VESA EDID 1.3/1.4)

public struct ParsedEDIDInfo: Equatable, Sendable {
    public let vendorID: UInt32
    public let modelID: UInt32
    public let serialNumber: UInt32
    public let monitorName: String?

    public init(vendorID: UInt32, modelID: UInt32, serialNumber: UInt32, monitorName: String?) {
        self.vendorID = vendorID
        self.modelID = modelID
        self.serialNumber = serialNumber
        self.monitorName = monitorName
    }
}

public enum EDIDParser {
    private static let expectedHeader: [UInt8] = [0x00, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x00]

    public static func parse(_ bytes: [UInt8]) -> ParsedEDIDInfo? {
        guard bytes.count >= 128 else { return nil }
        guard Array(bytes[0..<8]) == expectedHeader else { return nil }

        // Verify EDID 128-byte checksum (sum of all 128 bytes mod 256 == 0)
        var sum: Int = 0
        for i in 0..<128 {
            sum += Int(bytes[i])
        }
        guard (sum & 0xFF) == 0 else { return nil }

        // CoreGraphics CGDisplayVendorNumber uses the big-endian 16-bit compressed PNP ID (bytes 8..9)
        let vendorID = (UInt32(bytes[8]) << 8) | UInt32(bytes[9])
        // CoreGraphics CGDisplayModelNumber uses the little-endian 16-bit product code (bytes 10..11)
        let modelID = UInt32(bytes[10]) | (UInt32(bytes[11]) << 8)
        // Serial number at bytes 12..15 little-endian
        let serial = UInt32(bytes[12])
            | (UInt32(bytes[13]) << 8)
            | (UInt32(bytes[14]) << 16)
            | (UInt32(bytes[15]) << 24)

        var monitorName: String? = nil
        // Four 18-byte descriptor blocks starting at offset 54
        for idx in 0..<4 {
            let base = 54 + idx * 18
            if bytes[base] == 0x00 && bytes[base + 1] == 0x00 && bytes[base + 2] == 0x00 && bytes[base + 3] == 0xFC {
                let nameSlice = bytes[(base + 5)..<(base + 18)]
                let cleaned = nameSlice.prefix(while: { $0 != 0x0A && $0 != 0x00 })
                if let str = String(bytes: cleaned, encoding: .ascii)?
                    .trimmingCharacters(in: .whitespacesAndNewlines),
                   !str.isEmpty {
                    monitorName = str
                }
            }
        }

        return ParsedEDIDInfo(
            vendorID: vendorID,
            modelID: modelID,
            serialNumber: serial,
            monitorName: monitorName
        )
    }
}

// MARK: - VESA DDC/CI Packet Codec (Arm64 IOAVService / I2C)

public enum DDCVCPCode: UInt8, Sendable {
    case brightness = 0x10
    case contrast = 0x12
    case inputSource = 0x60
    case audioVolume = 0x62
    case audioMute = 0x8D
}

public struct DDCReadResult: Equatable, Sendable {
    public let currentValue: Int
    public let maxValue: Int

    public init(currentValue: Int, maxValue: Int) {
        self.currentValue = currentValue
        self.maxValue = maxValue
    }
}

public enum DDCPacketCodec {
    public static let chipAddress: UInt32 = 0x37
    public static let dataAddress: UInt32 = 0x51
    public static let edidAddress: UInt32 = 0x50
    public static let hostChecksumSeed: UInt8 = 0x6E ^ 0x51

    public static func buildGetVCPPacket(vcp: UInt8) -> [UInt8] {
        var packet: [UInt8] = [0x82, 0x01, vcp, 0x00]
        packet[3] = hostChecksumSeed ^ packet[0] ^ packet[1] ^ packet[2]
        return packet
    }

    public static func buildSetVCPPacket(vcp: UInt8, value: UInt16) -> [UInt8] {
        let hi = UInt8((value >> 8) & 0xFF)
        let lo = UInt8(value & 0xFF)
        var packet: [UInt8] = [0x84, 0x03, vcp, hi, lo, 0x00]
        packet[5] = hostChecksumSeed ^ packet[0] ^ packet[1] ^ packet[2] ^ packet[3] ^ packet[4]
        return packet
    }

    public static func parseGetVCPReply(_ reply: [UInt8], expectedVCP: UInt8) -> DDCReadResult? {
        guard reply.count >= 11 else { return nil }
        // Standard DDC/CI Get VCP Feature Reply:
        // [0]=0x6E (source), [1]=0x88 (len=8), [2]=0x02 (VCP Reply), [3]=result (0x00=no error),
        // [4]=VCP code, [5]=type, [6..7]=max, [8..9]=current, [10]=checksum
        guard reply[0] == 0x6E,
              reply[2] == 0x02,
              reply[3] == 0x00,
              reply[4] == expectedVCP else {
            return nil
        }

        var expectedChecksum: UInt8 = 0x50
        for i in 0..<10 {
            expectedChecksum ^= reply[i]
        }
        guard reply[10] == expectedChecksum else {
            return nil
        }

        let maxVal = (Int(reply[6]) << 8) | Int(reply[7])
        let curVal = (Int(reply[8]) << 8) | Int(reply[9])
        return DDCReadResult(currentValue: curVal, maxValue: max(1, maxVal))
    }
}

// MARK: - Software Gamma Dimming & Night-Warmth Math

public enum DisplayGammaMath {
    public struct RGBGammaTables: Equatable, Sendable {
        public let red: [CGGammaValue]
        public let green: [CGGammaValue]
        public let blue: [CGGammaValue]
    }

    /// Computes a 256-entry RGB gamma ramp combining:
    /// - `softwareBrightness` in `0.25...1.0` (PWM-free software dimming)
    /// - `colorWarmth` in `0.0...1.0` (shifts white point from 6500K neutral toward ~2700K amber)
    /// - `xdrCompensation` in `0.40...3.0` (optional XDR EDR headroom gain `> 1.0` or attenuation)
    public static func makeTables(
        sampleCount: Int = 256,
        softwareBrightness: Double,
        colorWarmth: Double,
        xdrCompensation: Double = 1.0
    ) -> RGBGammaTables {
        let count = max(16, sampleCount)
        let bright = max(0.20, min(1.0, softwareBrightness.isFinite ? softwareBrightness : 1.0))
        let warm = max(0.0, min(1.0, colorWarmth.isFinite ? colorWarmth : 0.0))
        let comp = max(0.40, min(3.0, xdrCompensation.isFinite ? xdrCompensation : 1.0))

        let rScale = Float(bright * comp)
        let gScale = Float(bright * comp * (1.0 - warm * 0.22))
        let bScale = Float(bright * comp * (1.0 - warm * 0.54))
        let upperBound = max(1.0, max(rScale, max(gScale, bScale)))

        var r = [CGGammaValue](repeating: 0, count: count)
        var g = [CGGammaValue](repeating: 0, count: count)
        var b = [CGGammaValue](repeating: 0, count: count)

        let denom = Float(count - 1)
        for i in 0..<count {
            let linear = Float(i) / denom
            r[i] = min(upperBound, max(0.0, linear * rScale))
            g[i] = min(upperBound, max(0.0, linear * gScale))
            b[i] = min(upperBound, max(0.0, linear * bScale))
        }

        return RGBGammaTables(red: r, green: g, blue: b)
    }
}
