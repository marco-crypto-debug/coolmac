import Foundation

public enum BatteryTintRole: String, Codable, Sendable, Equatable {
    case primary
    case secondary
    case positive
    case caution
    case critical
}

public enum BatteryChargeTimeState: Codable, Sendable, Equatable {
    case estimated(minutes: Int)
    case calculating
    case charged
    case paused
    case unavailable

    public var formattedDescription: String? {
        switch self {
        case .estimated(let minutes):
            let duration = PowerDurationFormatter.hoursMinutes(minutes: minutes)
            return L("\(duration) until full", "距離充滿 \(duration)")
        case .calculating:
            return L("Calculating time until full…", "正在計算充滿時間…")
        case .charged:
            return L("Fully charged", "已充滿")
        case .paused:
            return L("Charging on hold", "暫停充電")
        case .unavailable:
            return nil
        }
    }
}

public enum BatteryCondition: String, Codable, Sendable, Equatable {
    case normal = "Normal"
    case service = "Service Recommended"

    public var localizedTitle: String {
        switch self {
        case .normal:
            return L("Normal", "正常")
        case .service:
            return L("Service Recommended", "建議維修")
        }
    }
}

public struct BatteryStateSnapshot: Sendable, Equatable {
    public var isPresent: Bool
    public var percentage: Int
    public var isCharging: Bool
    public var isCharged: Bool
    public var isConnectedToPower: Bool
    public var isLowPowerMode: Bool
    public var timeToEmptyMinutes: Int?
    public var chargeTime: BatteryChargeTimeState

    public init(
        isPresent: Bool = true,
        percentage: Int = 100,
        isCharging: Bool = false,
        isCharged: Bool = true,
        isConnectedToPower: Bool = true,
        isLowPowerMode: Bool = false,
        timeToEmptyMinutes: Int? = nil,
        chargeTime: BatteryChargeTimeState = .charged
    ) {
        self.isPresent = isPresent
        self.percentage = max(0, min(100, percentage))
        self.isCharging = isCharging
        self.isCharged = isCharged
        self.isConnectedToPower = isConnectedToPower
        self.isLowPowerMode = isLowPowerMode
        self.timeToEmptyMinutes = timeToEmptyMinutes
        self.chargeTime = chargeTime
    }

    public var tintRole: BatteryTintRole {
        guard isPresent else { return .secondary }
        if isLowPowerMode {
            return .caution
        }
        if isCharging {
            return .positive
        }
        if percentage <= 20 {
            return .critical
        }
        return .primary
    }

    public var symbolName: String {
        guard isPresent else { return "powerplug.fill" }
        if isCharging {
            return "battery.100percent.bolt"
        }
        switch percentage {
        case 88...100: return "battery.100percent"
        case 63..<88: return "battery.75percent"
        case 38..<63: return "battery.50percent"
        case 13..<38: return "battery.25percent"
        default: return "battery.0percent"
        }
    }

    public func summaryTitle(systemWatts: Double?) -> String {
        guard isPresent else {
            if let w = systemWatts, w.isFinite, w > 0 {
                return L("AC Power · \(PowerFormatters.watts(w))", "外接電源 · \(PowerFormatters.watts(w))")
            }
            return L("AC Power", "外接電源")
        }
        return L("Battery · \(percentage)%", "電池 · \(percentage)%")
    }

    public var summarySubtitle: String {
        guard isPresent else {
            return L("Connected to external power", "已連接外部電源")
        }
        var parts: [String] = []
        if isCharging {
            if let desc = chargeTime.formattedDescription {
                parts.append(L("Charging · \(desc)", "充電中 · \(desc)"))
            } else {
                parts.append(L("Charging", "充電中"))
            }
        } else if isConnectedToPower {
            if isCharged || chargeTime == .charged {
                parts.append(L("Connected to power · Fully charged", "已接上電源 · 已充滿"))
            } else if chargeTime == .paused {
                parts.append(L("Connected to power · Charging on hold", "已接上電源 · 暫停充電"))
            } else {
                parts.append(L("Connected to power", "已接上電源"))
            }
        } else {
            if let rem = timeToEmptyMinutes, rem > 0, rem <= 10_080 {
                let duration = PowerDurationFormatter.hoursMinutes(minutes: rem)
                parts.append(L("On battery · \(duration) remaining", "使用電池 · 剩餘 \(duration)"))
            } else {
                parts.append(L("On battery power", "使用電池電源"))
            }
        }

        if isLowPowerMode {
            parts.append(L("Low Power Mode", "低耗電模式"))
        }
        return parts.joined(separator: " · ")
    }
}

public struct USBPortPower: Identifiable, Sendable, Equatable {
    public var id: Int { channel }
    public var channel: Int
    public var watts: Double
    public var deviceName: String?

    public init(channel: Int, watts: Double, deviceName: String? = nil) {
        self.channel = channel
        self.watts = watts
        self.deviceName = deviceName
    }

    public var displayLabel: String {
        if let name = deviceName, !name.isEmpty {
            return name
        }
        return L("USB-C Port \(channel)", "USB-C 連接埠 \(channel)")
    }
}

public struct PowerTelemetrySnapshot: Sendable, Equatable {
    public var systemWatts: Double?
    public var adapterInputWatts: Double?
    public var batteryVolts: Double?
    public var batteryAmps: Double?
    public var displayWatts: Double?
    public var socPackageWatts: Double?
    public var usbOutputWatts: Double?
    public var usbPorts: [USBPortPower]
    public var adapterRatedWatts: Int?
    public var chargingPortType: String?
    public var readAt: Date

    public init(
        systemWatts: Double? = nil,
        adapterInputWatts: Double? = nil,
        batteryVolts: Double? = nil,
        batteryAmps: Double? = nil,
        displayWatts: Double? = nil,
        socPackageWatts: Double? = nil,
        usbOutputWatts: Double? = nil,
        usbPorts: [USBPortPower] = [],
        adapterRatedWatts: Int? = nil,
        chargingPortType: String? = nil,
        readAt: Date = Date()
    ) {
        self.systemWatts = systemWatts
        self.adapterInputWatts = adapterInputWatts
        self.batteryVolts = batteryVolts
        self.batteryAmps = batteryAmps
        self.displayWatts = displayWatts
        self.socPackageWatts = socPackageWatts
        self.usbOutputWatts = usbOutputWatts
        self.usbPorts = usbPorts
        self.adapterRatedWatts = adapterRatedWatts
        self.chargingPortType = chargingPortType
        self.readAt = readAt
    }

    /// Signed battery rail watts (`> 0` charging into pack, `< 0` discharging from pack).
    public var signedBatteryWatts: Double? {
        guard let v = batteryVolts, let a = batteryAmps, v.isFinite, a.isFinite else { return nil }
        let w = v * a
        return w.isFinite ? w : nil
    }

    public var chargingWatts: Double? {
        guard let w = signedBatteryWatts else { return nil }
        return w > 0.15 ? w : 0.0
    }

    public var dischargingWatts: Double? {
        guard let w = signedBatteryWatts else { return nil }
        return w < -0.15 ? abs(w) : 0.0
    }

    /// Primary wattage for Menu Bar / Trio center slot: system load (`PSTR`), else adapter input or discharge.
    public var primaryMenuBarWatts: Double? {
        if let sys = systemWatts, sys.isFinite, sys > 0 {
            return sys
        }
        if let input = adapterInputWatts, input.isFinite, input >= 1.0 {
            return input
        }
        if let dis = dischargingWatts, dis > 0.2 {
            return dis
        }
        return nil
    }
}

public struct PowerHistoryPoint: Identifiable, Sendable, Equatable, Codable {
    public let id: UUID
    public let timestamp: Date
    public let inputWatts: Double
    public let systemWatts: Double
    public let batteryWatts: Double
    public let displayWatts: Double
    public let batteryPercentage: Double
    public let batteryTemperatureCelsius: Double
    public let maximumCapacityPercent: Double
    public let isCharging: Bool

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        inputWatts: Double,
        systemWatts: Double,
        batteryWatts: Double,
        displayWatts: Double,
        batteryPercentage: Double = 80.0,
        batteryTemperatureCelsius: Double = 32.5,
        maximumCapacityPercent: Double = 94.0,
        isCharging: Bool = false
    ) {
        self.id = id
        self.timestamp = timestamp
        self.inputWatts = max(0, inputWatts.isFinite ? inputWatts : 0)
        self.systemWatts = max(0, systemWatts.isFinite ? systemWatts : 0)
        self.batteryWatts = batteryWatts.isFinite ? batteryWatts : 0
        self.displayWatts = max(0, displayWatts.isFinite ? displayWatts : 0)
        self.batteryPercentage = max(0, min(100, batteryPercentage.isFinite ? batteryPercentage : 80.0))
        self.batteryTemperatureCelsius = max(10, min(95, batteryTemperatureCelsius.isFinite ? batteryTemperatureCelsius : 32.5))
        self.maximumCapacityPercent = max(20, min(115, maximumCapacityPercent.isFinite ? maximumCapacityPercent : 94.0))
        self.isCharging = isCharging
    }
}

public enum PowerGraphTimeRange: String, CaseIterable, Identifiable, Codable, Sendable {
    case fifteenMinutes = "15 m"
    case oneHour = "1 h"
    case sixHours = "6 h"
    case twentyFourHours = "24 h"

    public var id: String { rawValue }

    public var durationSeconds: TimeInterval {
        switch self {
        case .fifteenMinutes: return 15 * 60
        case .oneHour: return 60 * 60
        case .sixHours: return 6 * 3600
        case .twentyFourHours: return 24 * 3600
        }
    }
}

public struct BatteryQuadTelemetrySnapshot: Sendable, Equatable {
    public struct Point: Identifiable, Sendable, Equatable {
        public let id: Int
        public let timestamp: Date
        public let batteryPercentage: Double
        public let temperatureCelsius: Double
        public let powerWatts: Double
        public let inputWatts: Double
        public let maximumCapacityPercent: Double
    }

    public let points: [Point]
    public let windowStart: Date
    public let windowEnd: Date
    public let rawSampleCount: Int
    public let currentPercentage: Int
    public let chargeHeaderTitle: String
    public let chargeHeaderValue: String
    public let currentTemperatureCelsius: Double
    public let averagePowerWatts: Double
    public let currentInputWatts: Double
    public let peakInputWatts: Double
    public let totalInputWh: Double
    public let timeRemainingText: String
    public let currentMaximumCapacityPercent: Int
    public let batteryChargeLimitLinePercent: Double

    public var hasSufficientHistory: Bool {
        points.count >= 2
    }

    public static func resolve(
        history: [PowerHistoryPoint],
        battery: BatteryStateSnapshot,
        power: PowerTelemetrySnapshot,
        health: BatteryHealthSnapshot,
        batteryTemperature: Double,
        range: PowerGraphTimeRange,
        chargeLimitPercent: Int = 80,
        now: Date = Date()
    ) -> BatteryQuadTelemetrySnapshot {
        let clampedLimit = Double(max(50, min(100, chargeLimitPercent)))
        let livePct = Double(max(0, min(100, battery.percentage)))
        let windowSpan = range.durationSeconds
        let windowStart = now.addingTimeInterval(-windowSpan)
        let windowEnd = now

        // Strictly filter and sort real recorded samples within [windowStart, now + 5s]
        let recentLive = history
            .filter { $0.timestamp >= windowStart && $0.timestamp <= now.addingTimeInterval(5.0) }
            .sorted { $0.timestamp < $1.timestamp }

        let liveTemp: Double = {
            if batteryTemperature.isFinite && batteryTemperature > 5.0 {
                return batteryTemperature
            }
            if let hTemp = health.temperatureCelsius, hTemp.isFinite, hTemp > 5.0 {
                return hTemp
            }
            return recentLive.last?.batteryTemperatureCelsius ?? 30.0
        }()

        let liveWatts: Double = {
            if let sys = power.systemWatts, sys.isFinite, sys >= 0 { return sys }
            if let dis = power.dischargingWatts, dis.isFinite, dis >= 0 { return dis }
            if let inp = power.adapterInputWatts, inp.isFinite, inp >= 0 { return inp }
            return 0.0
        }()

        let liveInputWatts: Double = {
            if let inp = power.adapterInputWatts, inp.isFinite, inp >= 0 { return inp }
            return 0.0
        }()

        let liveMaxCap: Double = {
            if let pct = health.healthPercent, pct.isFinite, pct > 0 { return pct }
            if let pct = health.maximumCapacityPercent, pct.isFinite, pct > 0 { return pct }
            if let pct = health.displayMaximumCapacityPercent, pct > 0 { return Double(pct) }
            return recentLive.last?.maximumCapacityPercent ?? 100.0
        }()

        var rawPoints: [Point] = []
        rawPoints.reserveCapacity(recentLive.count + 1)

        for (idx, sample) in recentLive.enumerated() {
            let watts: Double = {
                if sample.systemWatts > 0 { return sample.systemWatts }
                if abs(sample.batteryWatts) > 0 { return abs(sample.batteryWatts) }
                return max(0, sample.inputWatts)
            }()
            rawPoints.append(
                Point(
                    id: idx,
                    timestamp: sample.timestamp,
                    batteryPercentage: max(0, min(100, sample.batteryPercentage)),
                    temperatureCelsius: sample.batteryTemperatureCelsius,
                    powerWatts: max(0, watts),
                    inputWatts: max(0, sample.inputWatts),
                    maximumCapacityPercent: sample.maximumCapacityPercent
                )
            )
        }

        // Append the live sensor reading as the latest anchor if history is empty or >1.5s behind now
        if rawPoints.isEmpty || now.timeIntervalSince(rawPoints.last!.timestamp) >= 1.5 {
            rawPoints.append(
                Point(
                    id: rawPoints.count,
                    timestamp: now,
                    batteryPercentage: livePct,
                    temperatureCelsius: liveTemp,
                    powerWatts: max(0, liveWatts),
                    inputWatts: max(0, liveInputWatts),
                    maximumCapacityPercent: liveMaxCap
                )
            )
        }

        // Downsample cleanly into at most 120 chronological buckets if history is dense, never fabricating data
        let maxRenderedPoints = 120
        let builtPoints: [Point]
        if rawPoints.count <= maxRenderedPoints {
            builtPoints = rawPoints.enumerated().map { idx, pt in
                Point(
                    id: idx,
                    timestamp: pt.timestamp,
                    batteryPercentage: pt.batteryPercentage,
                    temperatureCelsius: pt.temperatureCelsius,
                    powerWatts: pt.powerWatts,
                    inputWatts: pt.inputWatts,
                    maximumCapacityPercent: pt.maximumCapacityPercent
                )
            }
        } else {
            let interior = rawPoints.dropFirst().dropLast()
            let targetInteriorBuckets = maxRenderedPoints - 2
            let firstPt = rawPoints.first!
            let lastPt = rawPoints.last!
            let span = max(1.0, lastPt.timestamp.timeIntervalSince(firstPt.timestamp))
            var buckets = Array(repeating: [Point](), count: targetInteriorBuckets)
            for pt in interior {
                let u = max(0.0, min(0.999999, pt.timestamp.timeIntervalSince(firstPt.timestamp) / span))
                let bucketIdx = Int(u * Double(targetInteriorBuckets))
                buckets[bucketIdx].append(pt)
            }
            var reduced: [Point] = [firstPt]
            reduced.reserveCapacity(maxRenderedPoints)
            for group in buckets where !group.isEmpty {
                let count = Double(group.count)
                let avgTime = group.reduce(0.0) { $0 + $1.timestamp.timeIntervalSinceReferenceDate } / count
                let avgPct = group.reduce(0.0) { $0 + $1.batteryPercentage } / count
                let avgTemp = group.reduce(0.0) { $0 + $1.temperatureCelsius } / count
                let avgPower = group.reduce(0.0) { $0 + $1.powerWatts } / count
                let avgInput = group.reduce(0.0) { $0 + $1.inputWatts } / count
                let avgCap = group.reduce(0.0) { $0 + $1.maximumCapacityPercent } / count
                reduced.append(
                    Point(
                        id: reduced.count,
                        timestamp: Date(timeIntervalSinceReferenceDate: avgTime),
                        batteryPercentage: avgPct,
                        temperatureCelsius: avgTemp,
                        powerWatts: avgPower,
                        inputWatts: avgInput,
                        maximumCapacityPercent: avgCap
                    )
                )
            }
            reduced.append(lastPt)
            builtPoints = reduced.enumerated().map { idx, pt in
                Point(
                    id: idx,
                    timestamp: pt.timestamp,
                    batteryPercentage: pt.batteryPercentage,
                    temperatureCelsius: pt.temperatureCelsius,
                    powerWatts: pt.powerWatts,
                    inputWatts: pt.inputWatts,
                    maximumCapacityPercent: pt.maximumCapacityPercent
                )
            }
        }

        let avgW: Double = {
            guard !rawPoints.isEmpty else { return liveWatts }
            return rawPoints.reduce(0.0) { $0 + $1.powerWatts } / Double(rawPoints.count)
        }()
        let peakInW: Double = rawPoints.map(\.inputWatts).max() ?? liveInputWatts
        let totalInWh: Double = {
            guard rawPoints.count >= 2 else { return 0.0 }
            var wh = 0.0
            for idx in 1..<rawPoints.count {
                let prev = rawPoints[idx - 1]
                let curr = rawPoints[idx]
                let dt = curr.timestamp.timeIntervalSince(prev.timestamp)
                if dt > 0, dt <= 600.0 {
                    wh += 0.5 * (prev.inputWatts + curr.inputWatts) * (dt / 3600.0)
                }
            }
            return wh
        }()
        let estimateWatts = max(2.5, avgW > 0.5 ? avgW : liveWatts)

        // Resolve header strings
        let (chargeTitle, chargeVal): (String, String) = {
            if battery.isCharging {
                if case .estimated(let mins) = battery.chargeTime, mins > 0 {
                    return (L("Time to full", "充滿時間"), PowerDurationFormatter.hoursMinutes(minutes: mins))
                }
                let fullWh = Double(health.maximumCapacityMAh ?? 5800) * (power.batteryVolts ?? 12.2) / 1000.0
                let missingWh = max(1.0, fullWh * (1.0 - livePct / 100.0))
                let chgW = max(6.0, power.chargingWatts ?? 18.0)
                let estMins = max(5, Int(round((missingWh / chgW) * 60.0)))
                return (L("Time to full", "充滿時間"), PowerDurationFormatter.hoursMinutes(minutes: estMins))
            } else if battery.isConnectedToPower {
                if battery.chargeTime == .paused {
                    return (L("Charging Status", "充電狀態"), L("On Hold", "暫停中"))
                }
                return (L("Time to full", "充滿時間"), battery.percentage >= 99 ? L("Full", "已滿") : L("Charged", "已充滿"))
            } else {
                if let rem = battery.timeToEmptyMinutes, rem > 0, rem <= 10_080 {
                    return (L("Time Remaining", "剩餘時間"), PowerDurationFormatter.hoursMinutes(minutes: rem))
                }
                let fullWh = Double(health.maximumCapacityMAh ?? 5800) * (power.batteryVolts ?? 11.8) / 1000.0
                let curWh = max(1.0, fullWh * (livePct / 100.0))
                let estMins = max(5, Int(round((curWh / estimateWatts) * 60.0)))
                return (L("Time Remaining", "剩餘時間"), PowerDurationFormatter.hoursMinutes(minutes: estMins))
            }
        }()

        let timeRemainingText: String = {
            if !battery.isConnectedToPower, let rem = battery.timeToEmptyMinutes, rem > 0, rem <= 10_080 {
                return PowerDurationFormatter.hoursMinutes(minutes: rem)
            }
            let fullWh = Double(health.maximumCapacityMAh ?? 5800) * (power.batteryVolts ?? 12.0) / 1000.0
            let curWh = max(1.0, fullWh * (livePct / 100.0))
            let estMins = max(5, Int(round((curWh / estimateWatts) * 60.0)))
            return PowerDurationFormatter.hoursMinutes(minutes: estMins)
        }()

        return BatteryQuadTelemetrySnapshot(
            points: builtPoints,
            windowStart: windowStart,
            windowEnd: windowEnd,
            rawSampleCount: recentLive.count,
            currentPercentage: battery.percentage,
            chargeHeaderTitle: chargeTitle,
            chargeHeaderValue: chargeVal,
            currentTemperatureCelsius: liveTemp,
            averagePowerWatts: avgW,
            currentInputWatts: liveInputWatts,
            peakInputWatts: peakInW,
            totalInputWh: totalInWh,
            timeRemainingText: timeRemainingText,
            currentMaximumCapacityPercent: Int(round(liveMaxCap)),
            batteryChargeLimitLinePercent: clampedLimit
        )
    }
}

public enum PowerInfoBarKind: String, Sendable, Equatable, Identifiable {
    case input
    case inputDisconnected
    case batteryCharging
    case batteryDischarging
    case batteryIdle
    case system

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .input, .inputDisconnected:
            return L("Input", "輸入")
        case .batteryCharging:
            return L("Charging", "充電")
        case .batteryDischarging:
            return L("Battery", "電池")
        case .batteryIdle:
            return L("Battery", "電池")
        case .system:
            return L("System", "系統")
        }
    }
}

public struct PowerInfoBarItem: Identifiable, Sendable, Equatable {
    public var id: String { kind.rawValue }
    public let kind: PowerInfoBarKind
    public let value: String?
    public let helpText: String

    public init(kind: PowerInfoBarKind, value: String?, helpText: String) {
        self.kind = kind
        self.value = value
        self.helpText = helpText
    }
}

public struct PowerInfoBarState: Sendable, Equatable {
    public var items: [PowerInfoBarItem]

    public init(items: [PowerInfoBarItem] = []) {
        self.items = items
    }

    public static func make(battery: BatteryStateSnapshot, power: PowerTelemetrySnapshot) -> PowerInfoBarState {
        var list: [PowerInfoBarItem] = []

        // 1. Charger / DC Input card
        if battery.isConnectedToPower || (power.adapterInputWatts ?? 0) >= 1.0 {
            let inputVal = power.adapterInputWatts.map { PowerFormatters.watts($0) } ?? "—"
            let detail = power.adapterRatedWatts.map { L(" (\($0) W adapter)", "（\($0) W 充電器）") } ?? ""
            list.append(PowerInfoBarItem(
                kind: .input,
                value: inputVal,
                helpText: L("DC Adapter Input Power\(detail)", "DC 充電器輸入功耗\(detail)")
            ))
        } else {
            list.append(PowerInfoBarItem(
                kind: .inputDisconnected,
                value: "0.0 W",
                helpText: L("Power adapter disconnected", "電源轉換器未連接")
            ))
        }

        // 2. Battery pack card (only if battery present)
        if battery.isPresent {
            if let signed = power.signedBatteryWatts {
                if signed > 0.25 || (battery.isCharging && signed > 0.05) {
                    list.append(PowerInfoBarItem(
                        kind: .batteryCharging,
                        value: PowerFormatters.watts(abs(signed)),
                        helpText: L("Power charging into battery pack", "充入電池組的功耗")
                    ))
                } else if signed < -0.25 || (!battery.isConnectedToPower && abs(signed) > 0.05) {
                    list.append(PowerInfoBarItem(
                        kind: .batteryDischarging,
                        value: PowerFormatters.watts(abs(signed)),
                        helpText: L("Power drawn from battery pack", "從電池組輸出的功耗")
                    ))
                } else {
                    list.append(PowerInfoBarItem(
                        kind: .batteryIdle,
                        value: "0.0 W",
                        helpText: L("Battery pack idle (held / full)", "電池組待機（暫停／已滿）")
                    ))
                }
            } else {
                list.append(PowerInfoBarItem(
                    kind: battery.isCharging ? .batteryCharging : (battery.isConnectedToPower ? .batteryIdle : .batteryDischarging),
                    value: nil,
                    helpText: L("Battery power telemetry", "電池功耗遙測")
                ))
            }
        }

        // 3. System total load card
        let sysText = power.systemWatts.map { PowerFormatters.watts($0) }
        list.append(PowerInfoBarItem(
            kind: .system,
            value: sysText,
            helpText: L("Total Mac system load (AppleSMC PSTR)", "Mac 系統總功耗 (AppleSMC PSTR)")
        ))

        return PowerInfoBarState(items: list)
    }
}

public struct PowerFlowDiagramState: Sendable, Equatable {
    public enum Kind: String, Sendable, Equatable {
        case input
        case batterySource
        case charging
        case display
        case usb
        case system
    }

    public struct Metric: Identifiable, Sendable, Equatable {
        public let id: String
        public let kind: Kind
        public let value: String
        public let label: String
        public let detail: String?
        public let help: String?
        public let watts: Double
        public let fraction: Double

        public init(
            id: String,
            kind: Kind,
            value: String,
            label: String,
            detail: String? = nil,
            help: String? = nil,
            watts: Double,
            fraction: Double
        ) {
            self.id = id
            self.kind = kind
            self.value = value
            self.label = label
            self.detail = detail
            self.help = help
            self.watts = watts
            self.fraction = max(0, min(1, fraction.isFinite ? fraction : 0))
        }
    }

    public static let adapterFloor: Double = 5.0
    public static let batteryFloor: Double = 1.0
    public static let residualTolerance: Double = 0.75

    public let input: Metric?
    public let destinations: [Metric]

    public init(input: Metric?, destinations: [Metric]) {
        self.input = input
        self.destinations = destinations
    }

    public func flowFraction(for metric: Metric) -> Double? {
        metric.fraction
    }

    public static func resolve(
        battery: BatteryStateSnapshot,
        power: PowerTelemetrySnapshot
    ) -> PowerFlowDiagramState? {
        let chargingW = max(0, power.chargingWatts ?? 0)
        let dischargingW = max(0, power.dischargingWatts ?? 0)
        let displayW = power.displayWatts.flatMap { ($0.isFinite && $0 >= 0.05) ? $0 : nil }
        let usbW = power.usbOutputWatts.flatMap { ($0.isFinite && $0 >= 0.20) ? $0 : nil }

        // Case 1: Adapter is actively supplying power (>= 5.0 W)
        if let adapterW = power.adapterInputWatts, adapterW.isFinite, adapterW >= adapterFloor {
            let disp = displayW ?? 0
            let usb = usbW ?? 0
            let rawResidual = adapterW - chargingW - disp - usb

            let resolvedSystemW: Double
            if rawResidual >= -residualTolerance {
                resolvedSystemW = max(0, rawResidual)
            } else if let pstr = power.systemWatts, pstr.isFinite, pstr > 0 {
                resolvedSystemW = max(0, pstr - disp - usb)
            } else {
                return nil
            }

            var branches: [(id: String, kind: Kind, label: String, help: String, watts: Double)] = []
            if chargingW >= 0.25 {
                branches.append(("charging", .charging, L("Charging", "充電中"), L("Battery pack charging power", "電池組充電功耗"), chargingW))
            }
            if let d = displayW, d >= 0.10 {
                branches.append(("display", .display, L("Display", "顯示器"), L("Built-in display backlight (PDBR / PBLR)", "內建顯示器背光 (PDBR / PBLR)"), d))
            }
            if let u = usbW, u >= 0.20 {
                if power.usbPorts.count == 1, let single = power.usbPorts.first {
                    branches.append(("usb_\(single.channel)", .usb, single.displayLabel, L("Accessory USB-C output", "配件 USB-C 輸出"), single.watts))
                } else if power.usbPorts.count > 1 {
                    for port in power.usbPorts {
                        branches.append(("usb_\(port.channel)", .usb, port.displayLabel, L("Accessory USB-C output (Port \(port.channel))", "配件 USB-C 輸出（連接埠 \(port.channel)）"), port.watts))
                    }
                } else {
                    branches.append(("usb", .usb, L("USB Output", "USB 輸出"), L("USB / Thunderbolt accessory power", "USB／Thunderbolt 配件功耗"), u))
                }
            }
            branches.append(("system", .system, L("System", "系統"), L("SoC, memory, fans, storage & board residual", "晶片、記憶體、風扇、儲存與主機板耗電"), max(0.1, resolvedSystemW)))

            let totalOut = max(0.1, branches.reduce(0) { $0 + $1.watts })
            let portDetail = power.chargingPortType ?? (power.adapterRatedWatts.map { "\($0) W" })
            let inputMetric = Metric(
                id: "input",
                kind: .input,
                value: PowerFormatters.watts(adapterW),
                label: L("Input", "輸入"),
                detail: portDetail,
                help: L("External DC adapter input (PDTR)", "外部 DC 充電器輸入 (PDTR)"),
                watts: adapterW,
                fraction: 1.0
            )
            let destMetrics = branches.map { item in
                Metric(
                    id: item.id,
                    kind: item.kind,
                    value: PowerFormatters.watts(item.watts),
                    label: item.label,
                    help: item.help,
                    watts: item.watts,
                    fraction: item.watts / totalOut
                )
            }
            return PowerFlowDiagramState(input: inputMetric, destinations: destMetrics)
        }

        // Case 2: Running on Battery pack (or adapter idle < 5 W)
        let packSourceW: Double? = {
            if dischargingW >= batteryFloor { return dischargingW }
            if !battery.isConnectedToPower, let sys = power.systemWatts, sys >= batteryFloor { return sys }
            if let sys = power.systemWatts, sys >= batteryFloor { return sys }
            return nil
        }()

        guard let sourceW = packSourceW, sourceW.isFinite, sourceW > 0 else { return nil }
        let disp = displayW ?? 0
        let usb = usbW ?? 0
        let rawResidual = sourceW - disp - usb
        let resolvedSystemW = rawResidual >= -residualTolerance ? max(0.1, rawResidual) : max(0.1, sourceW)
        let includeSubBranches = rawResidual >= -residualTolerance

        var branches: [(id: String, kind: Kind, label: String, help: String, watts: Double)] = []
        if includeSubBranches {
            if let d = displayW, d >= 0.10 {
                branches.append(("display", .display, L("Display", "顯示器"), L("Built-in display backlight (PDBR / PBLR)", "內建顯示器背光 (PDBR / PBLR)"), d))
            }
            if let u = usbW, u >= 0.20 {
                for port in power.usbPorts {
                    branches.append(("usb_\(port.channel)", .usb, port.displayLabel, L("Accessory USB-C output", "配件 USB-C 輸出"), port.watts))
                }
                if power.usbPorts.isEmpty {
                    branches.append(("usb", .usb, L("USB Output", "USB 輸出"), L("USB / Thunderbolt accessory power", "USB／Thunderbolt 配件功耗"), u))
                }
            }
        }
        branches.append(("system", .system, L("System", "系統"), L("SoC, memory, fans, storage & board load", "晶片、記憶體、風扇、儲存與主機板耗電"), resolvedSystemW))

        let totalOut = max(0.1, branches.reduce(0) { $0 + $1.watts })
        let sourceIsPack = !battery.isConnectedToPower || dischargingW >= batteryFloor
        let inputMetric = Metric(
            id: sourceIsPack ? "battery_source" : "input",
            kind: sourceIsPack ? .batterySource : .input,
            value: PowerFormatters.watts(sourceW),
            label: sourceIsPack ? L("Battery", "電池") : L("Input", "輸入"),
            detail: sourceIsPack ? "\(battery.percentage)%" : power.chargingPortType,
            help: sourceIsPack ? L("Battery discharge supplying Mac load", "由電池放電供應 Mac 系統負載") : L("External power source", "外部電源輸入"),
            watts: sourceW,
            fraction: 1.0
        )
        let destMetrics = branches.map { item in
            Metric(
                id: item.id,
                kind: item.kind,
                value: PowerFormatters.watts(item.watts),
                label: item.label,
                help: item.help,
                watts: item.watts,
                fraction: item.watts / totalOut
            )
        }
        return PowerFlowDiagramState(input: inputMetric, destinations: destMetrics)
    }
}

public struct BatteryHealthSnapshot: Sendable, Equatable {
    public var designCapacityMAh: Int?
    public var maximumCapacityMAh: Int?
    public var maximumCapacityPercent: Double?
    public var healthPercent: Double?
    public var cycleCount: Int?
    public var temperatureCelsius: Double?
    public var condition: BatteryCondition?
    public var uptimeSeconds: TimeInterval

    public init(
        designCapacityMAh: Int? = nil,
        maximumCapacityMAh: Int? = nil,
        maximumCapacityPercent: Double? = nil,
        healthPercent: Double? = nil,
        cycleCount: Int? = nil,
        temperatureCelsius: Double? = nil,
        condition: BatteryCondition? = nil,
        uptimeSeconds: TimeInterval = ProcessInfo.processInfo.systemUptime
    ) {
        self.designCapacityMAh = designCapacityMAh
        self.maximumCapacityMAh = maximumCapacityMAh
        self.maximumCapacityPercent = maximumCapacityPercent
        self.healthPercent = healthPercent
        self.cycleCount = cycleCount
        self.temperatureCelsius = temperatureCelsius
        self.condition = condition
        self.uptimeSeconds = uptimeSeconds
    }

    /// Best display percentage for Maximum Capacity: prefers macOS `system_profiler` value, else derived ratio.
    public var displayMaximumCapacityPercent: Int? {
        if let reported = maximumCapacityPercent, reported.isFinite, (1...100).contains(reported) {
            return Int(round(reported))
        }
        if let derived = healthPercent, derived.isFinite, (20...120).contains(derived) {
            return min(100, Int(round(derived)))
        }
        return nil
    }
}

public enum AppEnergyBasis: String, Sendable, Equatable {
    case cpuEnergy = "CPU Energy"
    case cpuActivity = "CPU Activity"

    public var localizedTitle: String {
        switch self {
        case .cpuEnergy:
            return L("CPU Energy", "CPU 能耗")
        case .cpuActivity:
            return L("CPU Activity", "CPU 活動")
        }
    }
}

public struct AppEnergyEntry: Identifiable, Sendable, Equatable {
    public let id: String
    public let name: String
    public let bundlePath: String
    public let valueText: String
    public let rawScore: Double
    public let basis: AppEnergyBasis

    public init(
        id: String,
        name: String,
        bundlePath: String,
        valueText: String,
        rawScore: Double,
        basis: AppEnergyBasis
    ) {
        self.id = id
        self.name = name
        self.bundlePath = bundlePath
        self.valueText = valueText
        self.rawScore = rawScore
        self.basis = basis
    }
}

public enum PowerFormatters {
    public static func watts(_ value: Double) -> String {
        guard value.isFinite else { return "—" }
        let clamped = max(0, value)
        if clamped >= 100.0 {
            return String(format: "%.0f W", clamped)
        }
        return String(format: "%.1f W", clamped)
    }

    public static func compactMenuBarWatts(_ value: Double) -> String {
        guard value.isFinite else { return "—W" }
        let clamped = max(0, value)
        if clamped < 10.0 {
            return String(format: "%.1fW", clamped)
        }
        return "\(Int(round(clamped)))W"
    }

    public static func volts(_ value: Double) -> String {
        guard value.isFinite else { return "—" }
        return String(format: "%.2f V", value)
    }

    public static func amps(_ value: Double) -> String {
        guard value.isFinite else { return "—" }
        let sign = value > 0.005 ? "+" : (value < -0.005 ? "−" : "")
        return "\(sign)\(String(format: "%.2f A", abs(value)))"
    }

    public static func temperature(_ celsius: Double) -> String {
        guard celsius.isFinite else { return "—" }
        return String(format: "%.1f °C", celsius)
    }

    public static func compactTemperature(_ celsius: Double) -> String {
        guard celsius.isFinite else { return "—" }
        return String(format: "%.1f°C", celsius)
    }

    public static func wattsTwoDecimals(_ value: Double) -> String {
        guard value.isFinite else { return "—" }
        return String(format: "%.2f W", max(0, value))
    }
}

public enum PowerDurationFormatter {
    public static func hoursMinutes(minutes: Int) -> String {
        let safe = max(0, minutes)
        let h = safe / 60
        let m = safe % 60
        if h > 0 && m > 0 {
            return "\(h)h \(m)m"
        } else if h > 0 {
            return "\(h)h"
        } else {
            return "\(m)m"
        }
    }

    public static func uptime(seconds: TimeInterval) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "—" }
        let totalMinutes = Int(seconds / 60)
        let days = totalMinutes / (60 * 24)
        let hours = (totalMinutes % (60 * 24)) / 60
        let minutes = totalMinutes % 60
        if days > 0 {
            return "\(days)d \(hours)h \(minutes)m"
        } else if hours > 0 {
            return "\(hours)h \(minutes)m"
        } else {
            return "\(minutes)m"
        }
    }
}
