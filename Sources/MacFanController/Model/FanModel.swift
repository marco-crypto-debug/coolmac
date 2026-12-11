import Foundation

public enum FanMode: Int, Codable, CaseIterable, Sendable {
    case auto = 0
    case manual = 1

    public var title: String {
        switch self {
        case .auto:
            return L("System Auto", "系統自動")
        case .manual:
            return L("Manual Forced", "手動強制")
        }
    }
}

public struct FanInfo: Identifiable, Codable, Sendable, Equatable {
    public let id: Int
    public var name: String
    public var currentRPM: Float
    public var minRPM: Float
    public var maxRPM: Float
    public var targetRPM: Float
    public var mode: FanMode
    public var isForced: Bool

    public init(
        id: Int,
        name: String,
        currentRPM: Float,
        minRPM: Float,
        maxRPM: Float,
        targetRPM: Float,
        mode: FanMode,
        isForced: Bool = false
    ) {
        self.id = id
        self.name = name
        self.currentRPM = currentRPM
        self.minRPM = minRPM
        self.maxRPM = maxRPM
        self.targetRPM = targetRPM
        self.mode = mode
        self.isForced = isForced
    }

    public var percentage: Double {
        guard maxRPM > minRPM, currentRPM.isFinite, minRPM.isFinite, maxRPM.isFinite else { return 0.0 }
        if currentRPM <= 50.0 { return 0.0 }
        let clamped = max(minRPM, min(currentRPM, maxRPM))
        return Double((clamped - minRPM) / (maxRPM - minRPM))
    }

    public var targetPercentage: Double {
        guard maxRPM > minRPM, targetRPM.isFinite, minRPM.isFinite, maxRPM.isFinite else { return 0.0 }
        if targetRPM <= 50.0 { return 0.0 }
        let clamped = max(minRPM, min(targetRPM, maxRPM))
        return Double((clamped - minRPM) / (maxRPM - minRPM))
    }
}

/// Implements the 2,000 RPM -> 0 RPM magnetic damping physics for manual fan speed sliders.
/// Above 2,000 RPM (or hardware minRPM), the slider moves continuously.
/// Between 2,000 RPM and 0 RPM, a magnetic detent resists accidental stall speeds and snaps cleanly
/// to 0 RPM (completely off) once pulled past the damping threshold.
public enum FanSpeedDamping {
    public static let standardDetentRPM: Float = 2000.0
    public static let snapToZeroRatio: Float = 0.36
    public static let snapFromZeroRatio: Float = 0.55
    public static let elasticResistanceFactor: Double = 0.24

    public static func detentRPM(minRPM: Float, maxRPM: Float) -> Float {
        let safeMin = minRPM.isFinite ? max(0.0, minRPM) : 1200.0
        let safeMax = maxRPM.isFinite ? max(safeMin + 100.0, maxRPM) : 6500.0
        return min(safeMax, max(safeMin, standardDetentRPM))
    }

    public static func resolveTargetRPM(
        rawRPM: Float,
        minRPM: Float,
        maxRPM: Float,
        previousRPM: Float? = nil
    ) -> Float {
        guard rawRPM.isFinite else {
            return detentRPM(minRPM: minRPM, maxRPM: maxRPM)
        }
        let detent = detentRPM(minRPM: minRPM, maxRPM: maxRPM)
        let safeMax = max(detent + 100.0, maxRPM.isFinite ? maxRPM : 6500.0)

        if rawRPM >= detent {
            return min(rawRPM, safeMax)
        }
        if rawRPM <= 1.0 {
            return 0.0
        }

        let wasOff = (previousRPM ?? detent) <= 1.0
        let threshold = detent * (wasOff ? snapFromZeroRatio : snapToZeroRatio)
        return (rawRPM <= threshold) ? 0.0 : detent
    }

    public static func dampedVisualValue(
        rawDragValue: Double,
        resolvedValue: Double,
        detentValue: Double,
        maxValue: Double
    ) -> Double {
        guard rawDragValue.isFinite, detentValue > 0 else { return resolvedValue }
        if rawDragValue >= detentValue {
            return min(rawDragValue, maxValue)
        }
        if resolvedValue <= 1.0 {
            // Resisting departure from 0 RPM until threshold is crossed
            return max(0.0, rawDragValue * elasticResistanceFactor)
        } else {
            // Resisting pull below 2,000 RPM detent before snapping to 0 RPM
            let pullBelowDetent = max(0.0, detentValue - rawDragValue)
            return max(0.0, detentValue - pullBelowDetent * elasticResistanceFactor)
        }
    }
}

public enum SensorCategory: String, Codable, CaseIterable, Sendable {
    case cpu = "CPU"
    case gpu = "GPU"
    case ane = "Neural Engine"
    case system = "System / Ambient"
    case battery = "Battery"
    case storage = "Storage"

    public var localizedTitle: String {
        switch self {
        case .cpu:
            return L("CPU", "CPU")
        case .gpu:
            return L("GPU", "GPU")
        case .ane:
            return L("Neural Engine", "神經網路引擎")
        case .system:
            return L("System / Ambient", "系統／環境")
        case .battery:
            return L("Battery", "電池")
        case .storage:
            return L("Storage", "儲存空間")
        }
    }

    public var iconName: String {
        switch self {
        case .cpu:
            return "cpu"
        case .gpu:
            return "display"
        case .ane:
            return "brain"
        case .system:
            return "macbook.gen2"
        case .battery:
            return "battery.100"
        case .storage:
            return "internaldrive"
        }
    }
}

public struct ThermalSensor: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public var name: String
    public var temperature: Double
    public var category: SensorCategory

    public init(id: String, name: String, temperature: Double, category: SensorCategory) {
        self.id = id
        self.name = name
        self.temperature = temperature
        self.category = category
    }
}

public struct TelemetrySnapshot: Sendable {
    public var fans: [FanInfo]
    public var sensors: [ThermalSensor]
    public var timestamp: Date

    public init(fans: [FanInfo], sensors: [ThermalSensor], timestamp: Date = Date()) {
        self.fans = fans
        self.sensors = sensors
        self.timestamp = timestamp
    }

    public var cpuTemperature: Double {
        let cpuSensors = sensors.filter { $0.category == .cpu && $0.temperature.isFinite && $0.temperature > 10.0 && $0.temperature < 125.0 }
        if cpuSensors.isEmpty {
            let anyValid = sensors.filter { $0.temperature.isFinite && $0.temperature > 10.0 && $0.temperature < 125.0 }
            if let maxTemp = anyValid.map(\.temperature).max() {
                return maxTemp
            }
            return 45.0
        }
        let sum = cpuSensors.reduce(0.0) { $0 + $1.temperature }
        return sum / Double(cpuSensors.count)
    }

    public var gpuTemperature: Double {
        let gpuSensors = sensors.filter { $0.category == .gpu && $0.temperature.isFinite && $0.temperature > 10.0 && $0.temperature < 125.0 }
        if let maxVal = gpuSensors.map(\.temperature).max() {
            return maxVal
        }
        return cpuTemperature * 0.95
    }

    public var aneTemperature: Double {
        let aneSensors = sensors.filter { $0.category == .ane && $0.temperature.isFinite && $0.temperature > 10.0 && $0.temperature < 125.0 }
        if let maxVal = aneSensors.map(\.temperature).max() {
            return maxVal
        }
        return cpuTemperature * 0.90
    }
}

public enum MenuBarIconStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case trioRing = "trioRing"
    case fanBlades = "fanBlades"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .trioRing:
            return L("Trio Ring", "三合一圓環")
        case .fanBlades:
            return L("Classic Fan", "經典風扇")
        }
    }
}

public enum TrioTopBatteryStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case smart = "smart"
    case percentage = "percentage"
    case ringOnly = "ringOnly"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .smart:
            return L("Bolt / Plug", "充電／插頭")
        case .percentage:
            return L("Battery %", "電量 %")
        case .ringOnly:
            return L("Ring Only", "僅顯示圓環")
        }
    }
}

public enum TrioCenterSlot: String, Codable, CaseIterable, Identifiable, Sendable {
    case fanGlyph = "fanGlyph"
    case powerWatts = "powerWatts"
    case batteryPercent = "batteryPercent"
    case fanPercent = "fanPercent"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .fanGlyph:
            return L("Fan Icon", "風扇圖示")
        case .powerWatts:
            return L("Power (W)", "功耗 (W)")
        case .batteryPercent:
            return L("Battery %", "電量 %")
        case .fanPercent:
            return L("Fan %", "風扇 %")
        }
    }
}

public enum TrioBottomStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case dots = "dots"
    case arc = "arc"
    case hidden = "hidden"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .dots:
            return L("4 Dots", "4 點指示")
        case .arc:
            return L("Fan Arc", "風扇弧線")
        case .hidden:
            return L("Hidden", "隱藏")
        }
    }
}

public struct TrioRGBAColor: Codable, Hashable, Sendable, Equatable {
    public var red: Double
    public var green: Double
    public var blue: Double
    public var alpha: Double

    public init(red: Double, green: Double, blue: Double, alpha: Double = 1.0) {
        self.red = min(1.0, max(0.0, red))
        self.green = min(1.0, max(0.0, green))
        self.blue = min(1.0, max(0.0, blue))
        self.alpha = min(1.0, max(0.0, alpha))
    }
}

public struct MenuBarDisplaySettings: Codable, Sendable, Equatable {
    public static let minTrioIconPointSize: Double = 18.0
    public static let maxTrioIconPointSize: Double = 34.0
    public static let defaultTrioIconPointSize: Double = 26.0

    public static let minTrioTopNumberFontSize: Double = 22.0
    public static let maxTrioTopNumberFontSize: Double = 38.0
    public static let defaultTrioTopNumberFontSize: Double = 38.0

    public var showIcon: Bool
    public var iconStyle: MenuBarIconStyle
    public var trioTopStyle: TrioTopBatteryStyle
    public var trioCenterSlot: TrioCenterSlot
    public var trioBottomStyle: TrioBottomStyle
    public var showPercentage: Bool
    public var showRPM: Bool
    public var showCPUTemp: Bool
    public var showGPUTemp: Bool
    public var showPowerWatts: Bool
    public var showBatteryPercent: Bool
    public var trioIconPointSize: Double
    public var trioTopNumberFontSize: Double
    public var trioTopNumberColor: TrioRGBAColor?
    public var trioOuterRingColor: TrioRGBAColor?
    public var trioBottomArcColor: TrioRGBAColor?

    public init(
        showIcon: Bool = true,
        iconStyle: MenuBarIconStyle = .trioRing,
        trioTopStyle: TrioTopBatteryStyle = .percentage,
        trioCenterSlot: TrioCenterSlot = .powerWatts,
        trioBottomStyle: TrioBottomStyle = .arc,
        showPercentage: Bool = true,
        showRPM: Bool = false,
        showCPUTemp: Bool = true,
        showGPUTemp: Bool = false,
        showPowerWatts: Bool = false,
        showBatteryPercent: Bool = false,
        trioIconPointSize: Double = MenuBarDisplaySettings.defaultTrioIconPointSize,
        trioTopNumberFontSize: Double = MenuBarDisplaySettings.defaultTrioTopNumberFontSize,
        trioTopNumberColor: TrioRGBAColor? = nil,
        trioOuterRingColor: TrioRGBAColor? = nil,
        trioBottomArcColor: TrioRGBAColor? = nil
    ) {
        self.showIcon = showIcon
        self.iconStyle = iconStyle
        self.trioTopStyle = trioTopStyle
        self.trioCenterSlot = trioCenterSlot
        self.trioBottomStyle = trioBottomStyle
        self.showPercentage = showPercentage
        self.showRPM = showRPM
        self.showCPUTemp = showCPUTemp
        self.showGPUTemp = showGPUTemp
        self.showPowerWatts = showPowerWatts
        self.showBatteryPercent = showBatteryPercent
        self.trioIconPointSize = trioIconPointSize
        self.trioTopNumberFontSize = trioTopNumberFontSize
        self.trioTopNumberColor = trioTopNumberColor
        self.trioOuterRingColor = trioOuterRingColor
        self.trioBottomArcColor = trioBottomArcColor
    }

    private enum CodingKeys: String, CodingKey {
        case showIcon
        case iconStyle
        case trioTopStyle
        case trioCenterSlot
        case trioBottomStyle
        case showPercentage
        case showRPM
        case showCPUTemp
        case showGPUTemp
        case showPowerWatts
        case showBatteryPercent
        case trioIconPointSize
        case trioTopNumberFontSize
        case trioTopNumberColor
        case trioOuterRingColor
        case trioBottomArcColor
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let isMigratingFromLegacy = !c.contains(.iconStyle)
        let decodedShowIcon = try c.decodeIfPresent(Bool.self, forKey: .showIcon) ?? true
        self.showIcon = isMigratingFromLegacy ? true : decodedShowIcon
        self.iconStyle = try c.decodeIfPresent(MenuBarIconStyle.self, forKey: .iconStyle) ?? .trioRing
        self.trioTopStyle = try c.decodeIfPresent(TrioTopBatteryStyle.self, forKey: .trioTopStyle) ?? .percentage
        self.trioCenterSlot = try c.decodeIfPresent(TrioCenterSlot.self, forKey: .trioCenterSlot) ?? .powerWatts
        self.trioBottomStyle = try c.decodeIfPresent(TrioBottomStyle.self, forKey: .trioBottomStyle) ?? .arc
        self.showPercentage = try c.decodeIfPresent(Bool.self, forKey: .showPercentage) ?? true
        self.showRPM = try c.decodeIfPresent(Bool.self, forKey: .showRPM) ?? false
        self.showCPUTemp = try c.decodeIfPresent(Bool.self, forKey: .showCPUTemp) ?? true
        self.showGPUTemp = try c.decodeIfPresent(Bool.self, forKey: .showGPUTemp) ?? false
        self.showPowerWatts = try c.decodeIfPresent(Bool.self, forKey: .showPowerWatts) ?? false
        self.showBatteryPercent = try c.decodeIfPresent(Bool.self, forKey: .showBatteryPercent) ?? false
        self.trioIconPointSize = try c.decodeIfPresent(Double.self, forKey: .trioIconPointSize) ?? Self.defaultTrioIconPointSize
        self.trioTopNumberFontSize = try c.decodeIfPresent(Double.self, forKey: .trioTopNumberFontSize) ?? Self.defaultTrioTopNumberFontSize
        self.trioTopNumberColor = try c.decodeIfPresent(TrioRGBAColor.self, forKey: .trioTopNumberColor)
        self.trioOuterRingColor = try c.decodeIfPresent(TrioRGBAColor.self, forKey: .trioOuterRingColor)
        self.trioBottomArcColor = try c.decodeIfPresent(TrioRGBAColor.self, forKey: .trioBottomArcColor)
    }

    public var hasAnyTextMetric: Bool {
        showPercentage || showRPM || showCPUTemp || showGPUTemp || showPowerWatts || showBatteryPercent
    }

    public func sanitized() -> MenuBarDisplaySettings {
        var copy = self
        if !copy.showIcon && !copy.hasAnyTextMetric {
            copy.showIcon = true
        }
        copy.trioIconPointSize = min(Self.maxTrioIconPointSize, max(Self.minTrioIconPointSize, copy.trioIconPointSize))
        copy.trioTopNumberFontSize = min(Self.maxTrioTopNumberFontSize, max(Self.minTrioTopNumberFontSize, copy.trioTopNumberFontSize))
        return copy
    }
}
