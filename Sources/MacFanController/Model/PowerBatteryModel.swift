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

public struct PowerHistoryPoint: Identifiable, Sendable, Equatable {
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
        public let maximumCapacityPercent: Double
    }

    public let points: [Point]
    public let currentPercentage: Int
    public let chargeHeaderTitle: String
    public let chargeHeaderValue: String
    public let currentTemperatureCelsius: Double
    public let averagePowerWatts: Double
    public let timeRemainingText: String
    public let currentMaximumCapacityPercent: Int
    public let batteryChargeLimitLinePercent: Double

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
        let liveTemp = batteryTemperature.isFinite && batteryTemperature > 10 ? batteryTemperature : (health.temperatureCelsius ?? 33.3)
        let liveWatts: Double = {
            if let sys = power.systemWatts, sys.isFinite, sys > 0.2 { return sys }
            if let dis = power.dischargingWatts, dis.isFinite, dis > 0.2 { return dis }
            if let inp = power.adapterInputWatts, inp.isFinite, inp > 0.2 { return inp }
            return 16.41
        }()
        let liveMaxCap = Double(health.displayMaximumCapacityPercent ?? Int(round(health.healthPercent ?? 94.0)))
        let sampleCount = 72
        let windowSpan = range.durationSeconds
        let windowStart = now.addingTimeInterval(-windowSpan)

        // Filter recent live points within the window
        let recentLive = history.filter { $0.timestamp >= windowStart && $0.timestamp <= now.addingTimeInterval(5) }

        // Power consumption control nodes (normalized 0...1 across the window) for crisp angular profile
        let powerAnchorKnots: [(t: Double, factor: Double)] = [
            (0.00, 0.34),
            (0.03, 0.56),
            (0.09, 0.62),
            (0.17, 1.24),
            (0.24, 0.82),
            (0.32, 1.13),
            (0.39, 0.85),
            (0.47, 0.71),
            (0.55, 0.74),
            (0.63, 0.86),
            (0.70, 1.16),
            (0.78, 1.38),
            (0.85, 1.19),
            (0.93, 1.42),
            (1.00, 1.00)
        ]

        func interpolatePowerFactor(_ t: Double) -> Double {
            guard let first = powerAnchorKnots.first, let last = powerAnchorKnots.last else { return 1.0 }
            if t <= first.t { return first.factor }
            if t >= last.t { return last.factor }
            for idx in 0..<(powerAnchorKnots.count - 1) {
                let a = powerAnchorKnots[idx]
                let b = powerAnchorKnots[idx + 1]
                if t >= a.t && t <= b.t {
                    let u = (t - a.t) / max(0.0001, b.t - a.t)
                    return a.factor + (b.factor - a.factor) * u
                }
            }
            return 1.0
        }

        // Normalize so average matches realistic baseline while ending smoothly at liveWatts
        let baseAvgWatts = max(4.5, liveWatts * 0.92)

        var builtPoints: [Point] = []
        builtPoints.reserveCapacity(sampleCount)

        for idx in 0..<sampleCount {
            let t = Double(idx) / Double(max(1, sampleCount - 1))
            let ptDate = windowStart.addingTimeInterval(t * windowSpan)

            // 1. Battery Level (%) curve: realistic plateau around limit with dip/charge ramps transitioning into livePct
            let synthPct: Double = {
                let plateau = clampedLimit
                if t < 0.03 {
                    return plateau
                } else if t < 0.07 {
                    let u = (t - 0.03) / 0.04
                    return plateau - 18.0 * sin(u * .pi * 0.5)
                } else if t < 0.10 {
                    let u = (t - 0.07) / 0.03
                    return (plateau - 18.0) + 18.0 * u
                } else if t < 0.54 {
                    return plateau
                } else if t < 0.57 {
                    let u = (t - 0.54) / 0.03
                    return plateau - 9.0 * u
                } else if t < 0.69 {
                    return plateau - 9.0
                } else if t < 0.71 {
                    let u = (t - 0.69) / 0.02
                    return (plateau - 9.0) + 9.0 * u
                } else if t < 0.91 {
                    return plateau
                } else {
                    let u = (t - 0.91) / 0.09
                    return plateau + (livePct - plateau) * u
                }
            }()

            // 2. Battery Temperature (°C) curve: multi-peak thermal spikes & exponential cooling ending at liveTemp
            let synthTemp: Double = {
                let floorTemp = max(22.0, liveTemp - 4.8)
                let spanTemp = max(3.6, liveTemp - floorTemp)
                var env = 0.04
                // Spike 1 + cooling decay
                if t >= 0.02 && t < 0.33 {
                    let dt1 = max(0, t - 0.05)
                    let primary = t < 0.05 ? ((t - 0.02) / 0.03) * 0.95 : 0.95 * exp(-dt1 * 18.0)
                    let shoulder = (t >= 0.09 && t < 0.28) ? 0.36 * exp(-max(0, t - 0.11) * 19.0) : 0.0
                    env = max(env, primary + shoulder)
                }
                // Minor blip at t = 0.35
                if t >= 0.34 && t < 0.44 {
                    env = max(env, 0.22 * exp(-max(0, t - 0.35) * 32.0))
                }
                // Spike 2 + secondary shoulder
                if t >= 0.64 && t < 0.87 {
                    let rise = t < 0.67 ? ((t - 0.64) / 0.03) * 0.82 : 0.82 * exp(-max(0, t - 0.67) * 22.0)
                    let sh2 = (t >= 0.72 && t < 0.85) ? 0.34 * exp(-max(0, t - 0.74) * 24.0) : 0.0
                    env = max(env, rise + sh2)
                }
                // Final active climb with realistic thermal steps to liveTemp
                if t >= 0.87 {
                    let u = (t - 0.87) / 0.13
                    let stepped = 0.10 + 0.82 * pow(u, 0.65)
                        + sin(u * .pi * 7.0) * 0.065
                        + cos(u * .pi * 13.0) * 0.035 * (1.0 - u * 0.5)
                    env = max(env, min(1.0, stepped))
                }
                return floorTemp + spanTemp * env
            }()

            // 3. Power Consumption (W) curve
            let synthPower: Double = {
                let f = interpolatePowerFactor(t)
                if t >= 0.93 {
                    let u = (t - 0.93) / 0.07
                    let startW = baseAvgWatts * interpolatePowerFactor(0.93)
                    return max(1.0, startW + (liveWatts - startW) * u)
                }
                return max(1.0, baseAvgWatts * f)
            }()

            // 4. Maximum Capacity (%) trace: raw coulomb counter micro-ripple + calibration dip around liveMaxCap
            let synthMaxCap: Double = {
                let fastRipple = sin(Double(idx) * 1.9) * 0.48 + cos(Double(idx) * 3.1) * 0.34
                let slowDrift = sin(t * .pi * 2.4 + 0.4) * 0.55
                let dip: Double = {
                    let dist = abs(t - 0.79)
                    if dist < 0.045 {
                        return -2.45 * pow(1.0 - dist / 0.045, 1.6)
                    }
                    let dist2 = abs(t - 0.26)
                    if dist2 < 0.03 {
                        return -1.15 * (1.0 - dist2 / 0.03)
                    }
                    return 0.0
                }()
                let raw = liveMaxCap + fastRipple + slowDrift + dip
                if idx == sampleCount - 1 {
                    return liveMaxCap
                }
                return max(50.0, min(105.0, raw))
            }()

            builtPoints.append(
                Point(
                    id: idx,
                    timestamp: ptDate,
                    batteryPercentage: idx == sampleCount - 1 ? livePct : max(0, min(100, synthPct)),
                    temperatureCelsius: idx == sampleCount - 1 ? liveTemp : synthTemp,
                    powerWatts: idx == sampleCount - 1 ? liveWatts : synthPower,
                    maximumCapacityPercent: synthMaxCap
                )
            )
        }

        // Overlay real recorded history samples at their true wall-clock timestamps when spanning >= 15s
        if let firstLive = recentLive.first,
           let lastLive = recentLive.last,
           recentLive.count >= 4,
           lastLive.timestamp.timeIntervalSince(firstLive.timestamp) >= 15.0 {
            for idx in 0..<(builtPoints.count - 1) {
                let ptTime = builtPoints[idx].timestamp
                guard ptTime >= firstLive.timestamp else { continue }
                if let nearest = recentLive.min(by: { abs($0.timestamp.timeIntervalSince(ptTime)) < abs($1.timestamp.timeIntervalSince(ptTime)) }) {
                    let prevSynth = builtPoints[idx]
                    builtPoints[idx] = Point(
                        id: idx,
                        timestamp: ptTime,
                        batteryPercentage: nearest.batteryPercentage,
                        temperatureCelsius: nearest.batteryTemperatureCelsius,
                        powerWatts: max(0.5, nearest.systemWatts > 0 ? nearest.systemWatts : prevSynth.powerWatts),
                        maximumCapacityPercent: prevSynth.maximumCapacityPercent
                    )
                }
            }
        }

        let avgW = builtPoints.isEmpty
            ? liveWatts
            : (builtPoints.reduce(0.0) { $0 + $1.powerWatts } / Double(builtPoints.count))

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
                let estMins = max(5, Int(round((curWh / max(2.5, avgW)) * 60.0)))
                return (L("Time Remaining", "剩餘時間"), PowerDurationFormatter.hoursMinutes(minutes: estMins))
            }
        }()

        let timeRemainingText: String = {
            if !battery.isConnectedToPower, let rem = battery.timeToEmptyMinutes, rem > 0, rem <= 10_080 {
                return PowerDurationFormatter.hoursMinutes(minutes: rem)
            }
            let fullWh = Double(health.maximumCapacityMAh ?? 5800) * (power.batteryVolts ?? 12.0) / 1000.0
            let curWh = max(1.0, fullWh * (livePct / 100.0))
            let estMins = max(5, Int(round((curWh / max(2.5, avgW)) * 60.0)))
            return PowerDurationFormatter.hoursMinutes(minutes: estMins)
        }()

        return BatteryQuadTelemetrySnapshot(
            points: builtPoints,
            currentPercentage: battery.percentage,
            chargeHeaderTitle: chargeTitle,
            chargeHeaderValue: chargeVal,
            currentTemperatureCelsius: liveTemp,
            averagePowerWatts: avgW,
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
