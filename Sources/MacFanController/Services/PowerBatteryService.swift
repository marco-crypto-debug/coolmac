import Foundation
import AppKit
import Darwin
import IOKit
import IOKit.ps

public struct USBPortTopologySnapshot: Sendable, Equatable {
    public struct Port: Sendable, Equatable {
        public let channel: Int
        public let portDescription: String
        public let deviceNames: [String]
    }

    public struct PortNode: Sendable, Equatable {
        public let portDescription: String
        public let portNumber: Int
        public let typeDescription: String

        public init(portDescription: String, portNumber: Int, typeDescription: String) {
            self.portDescription = portDescription
            self.portNumber = portNumber
            self.typeDescription = typeDescription
        }
    }

    public struct DeviceNode: Sendable, Equatable {
        public let portDescription: String
        public let name: String
        public let deviceClass: Int?
        public let locationID: Int

        public init(portDescription: String, name: String, deviceClass: Int?, locationID: Int) {
            self.portDescription = portDescription
            self.name = name
            self.deviceClass = deviceClass
            self.locationID = locationID
        }
    }

    public let ports: [Port]
    public let inputPortType: String?
    public let inputChannel: Int?

    public static let empty = USBPortTopologySnapshot(ports: [], inputPortType: nil, inputChannel: nil)

    public func name(forChannel channel: Int) -> String? {
        guard let names = ports.first(where: { $0.channel == channel })?.deviceNames,
              let first = names.first else { return nil }
        return names.count > 1 ? "\(first) +\(names.count - 1)" : first
    }

    private static let hubClass = 0x09
    private static let billboardClass = 0x11

    public static func make(usbCPorts: [PortNode], devices: [DeviceNode], inputPort: PortNode?) -> USBPortTopologySnapshot {
        let ordered = usbCPorts.sorted { $0.portNumber < $1.portNumber }
        let sortedDevices = devices.sorted { $0.locationID < $1.locationID }
        let ports = ordered.enumerated().map { offset, node -> Port in
            var names: [String] = []
            for device in sortedDevices where device.portDescription == node.portDescription {
                if let cls = device.deviceClass, cls == hubClass || cls == billboardClass {
                    continue
                }
                let trimmed = device.name.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty, !names.contains(trimmed) {
                    names.append(trimmed)
                }
            }
            return Port(channel: offset + 1, portDescription: node.portDescription, deviceNames: names)
        }
        let inputChannel = inputPort.flatMap { input in
            ports.first { $0.portDescription == input.portDescription }?.channel
        }
        let inputType = inputPort.flatMap { $0.typeDescription.isEmpty ? nil : $0.typeDescription }
        return USBPortTopologySnapshot(ports: ports, inputPortType: inputType, inputChannel: inputChannel)
    }
}

public enum BatteryTelemetryParser {
    public static let usbChargingFloorWatts = 0.20

    public struct CapacityResult: Sendable, Equatable {
        public var designMAh: Int?
        public var maximumMAh: Int?
        public var healthPercent: Double?

        public init(designMAh: Int? = nil, maximumMAh: Int? = nil, healthPercent: Double? = nil) {
            self.designMAh = designMAh
            self.maximumMAh = maximumMAh
            self.healthPercent = healthPercent
        }
    }

    public static func parseCapacity(registry: [String: Any]) -> CapacityResult {
        if let batteryData = registry["BatteryData"] as? [String: Any],
           let cap = capacities(in: batteryData) {
            return cap
        }
        return capacities(in: registry) ?? CapacityResult()
    }

    private static func capacities(in dict: [String: Any]) -> CapacityResult? {
        let design = milliampHours(dict["DesignCapacity"])
        let maximum = ["NominalChargeCapacity", "AppleRawMaxCapacity", "FullChargeCapacity"]
            .compactMap { milliampHours(dict[$0]) }
            .first
        guard design != nil || maximum != nil else { return nil }
        return CapacityResult(
            designMAh: design,
            maximumMAh: maximum,
            healthPercent: healthPercent(maximumMAh: maximum, designMAh: design)
        )
    }

    public static func milliampHours(_ value: Any?) -> Int? {
        guard let number = value as? NSNumber,
              CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
        let raw = number.doubleValue
        guard raw.isFinite, raw == raw.rounded(), (1_000...20_000).contains(raw) else { return nil }
        return Int(exactly: raw)
    }

    public static func healthPercent(maximumMAh: Int?, designMAh: Int?) -> Double? {
        guard let maximumMAh, let designMAh, designMAh > 0, maximumMAh > 0 else { return nil }
        let pct = Double(maximumMAh) / Double(designMAh) * 100.0
        guard pct.isFinite, (20.0...150.0).contains(pct) else { return nil }
        return pct
    }

    public static func parseCondition(registry: [String: Any], iops: [String: Any]? = nil) -> BatteryCondition? {
        var sources = [registry]
        if let batteryData = registry["BatteryData"] as? [String: Any] {
            sources.append(batteryData)
        }
        if let iops {
            sources.append(iops)
        }
        let rawConditions = sources.flatMap { source in
            [source["BatteryHealth"] as? String, source["BatteryHealthCondition"] as? String]
                .compactMap { $0 }
        }
        if sources.contains(where: { (integerValue($0["PermanentFailureStatus"]) ?? 0) > 0 })
            || rawConditions.contains(where: { condition(named: $0) == .service }) {
            return .service
        }
        if rawConditions.contains(where: { condition(named: $0) == .normal }) {
            return .normal
        }
        let cap = parseCapacity(registry: registry)
        if let health = cap.healthPercent {
            return health < 80.0 ? .service : .normal
        }
        return nil
    }

    public static func condition(named raw: String) -> BatteryCondition? {
        if ["Fair", "Poor", "Check Battery", "Service Battery"].contains(raw) {
            return .service
        }
        return (raw == "Good" || raw == "Normal") ? .normal : nil
    }

    public static func parseSystemProfiler(jsonData: Data) -> (condition: BatteryCondition?, maximumCapacityPercent: Double?, cycleCount: Int?) {
        guard let root = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any],
              let items = root["SPPowerDataType"] as? [[String: Any]] else {
            return (nil, nil, nil)
        }
        var foundCondition: BatteryCondition?
        var foundMaxPct: Double?
        var foundCycles: Int?

        for item in items {
            if let healthInfo = item["sppower_battery_health_info"] as? [String: Any] {
                if foundCondition == nil,
                   let healthStr = healthInfo["sppower_battery_health"] as? String {
                    foundCondition = condition(named: healthStr)
                }
                if foundMaxPct == nil,
                   let maxStr = healthInfo["sppower_battery_health_maximum_capacity"] as? String {
                    foundMaxPct = percent(fromReported: maxStr)
                }
                if foundCycles == nil,
                   let cycles = integerValue(healthInfo["sppower_battery_cycle_count"]) {
                    foundCycles = cycles
                }
            }
        }
        return (foundCondition, foundMaxPct, foundCycles)
    }

    public static func percent(fromReported raw: String) -> Double? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasSuffix("%") else { return nil }
        let digits = trimmed.dropLast().trimmingCharacters(in: .whitespaces)
        guard let value = Double(digits), value.isFinite, (1.0...100.0).contains(value) else { return nil }
        return value
    }

    public static func parseChargeTime(
        description: [String: Any],
        isConnectedToPower: Bool
    ) -> BatteryChargeTimeState {
        guard boolValue(description[kIOPSIsPresentKey]) == true,
              isConnectedToPower,
              description[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue,
              let charging = boolValue(description[kIOPSIsChargingKey]),
              let charged = boolValue(description[kIOPSIsChargedKey]) else {
            return .unavailable
        }
        if charged {
            return charging ? .unavailable : .charged
        }
        guard charging else {
            return .paused
        }
        guard let minutes = integerValue(description[kIOPSTimeToFullChargeKey]) else {
            return .unavailable
        }
        if minutes == -1 || minutes == 0 {
            return .calculating
        }
        guard (1...10_080).contains(minutes) else { return .unavailable }
        return .estimated(minutes: minutes)
    }

    /// Reconciles `IOPowerSources` charging flags (which can lag 10–30s on macOS) with real-time AppleSMC pack power (`B0AV × B0AC`).
    public static func reconcileBatteryState(
        snapshot: BatteryStateSnapshot,
        signedBatteryWatts: Double?
    ) -> BatteryStateSnapshot {
        guard snapshot.isPresent,
              let signed = signedBatteryWatts,
              signed.isFinite else {
            return snapshot
        }

        var updated = snapshot
        if !snapshot.isConnectedToPower {
            updated.isCharging = false
            updated.chargeTime = .unavailable
            return updated
        }

        if signed >= 0.80 && snapshot.percentage < 100 {
            updated.isCharging = true
            updated.isCharged = false
            if updated.chargeTime == .paused || updated.chargeTime == .charged {
                updated.chargeTime = .calculating
            }
        } else if signed <= -0.80 {
            updated.isCharging = false
            updated.isCharged = false
            if case .estimated = updated.chargeTime {
                updated.chargeTime = .paused
            } else if updated.chargeTime == .calculating {
                updated.chargeTime = .paused
            }
        }
        return updated
    }

    public static func resolveUSBPorts(
        portRails: SMCPortOutputRails,
        registry: [String: Any],
        topology: USBPortTopologySnapshot = .empty
    ) -> (totalWatts: Double, ports: [USBPortPower])? {
        let rawPorts: [USBPortPower]
        switch portRails {
        case .measured(let rails, _):
            rawPorts = rails
                .filter { $0.watts >= usbChargingFloorWatts }
                .map { USBPortPower(channel: $0.channel, watts: $0.watts) }
        case .unavailable:
            guard let details = registry["PowerOutDetails"] as? [[String: Any]], !details.isEmpty else {
                return nil
            }
            var parsed: [USBPortPower] = []
            for (idx, item) in details.enumerated() {
                guard let mW = doubleValue(item["Watts"]) else { continue }
                let w = mW / 1_000.0
                guard w.isFinite, (0.0...150.0).contains(w), w >= usbChargingFloorWatts else { continue }
                let ch = integerValue(item["PortIndex"]) ?? (idx + 1)
                parsed.append(USBPortPower(channel: ch, watts: w))
            }
            rawPorts = parsed
        }

        let filtered = rawPorts
            .filter { $0.channel != topology.inputChannel }
            .map { port -> USBPortPower in
                var copy = port
                copy.deviceName = topology.name(forChannel: port.channel)
                return copy
            }

        guard !filtered.isEmpty else { return nil }
        let sum = filtered.reduce(0.0) { $0 + $1.watts }
        guard sum.isFinite, sum <= 300.0 else { return nil }
        return (sum, filtered)
    }

    public static func boolValue(_ value: Any?) -> Bool? {
        guard let number = value as? NSNumber else { return nil }
        switch number.doubleValue {
        case 0: return false
        case 1: return true
        default: return nil
        }
    }

    public static func integerValue(_ value: Any?) -> Int? {
        guard let number = value as? NSNumber,
              CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
        let d = number.doubleValue
        guard d.isFinite, d >= Double(Int.min), d <= Double(Int.max) else { return nil }
        return Int(exactly: d.rounded())
    }

    public static func doubleValue(_ value: Any?) -> Double? {
        if let d = value as? Double { return d.isFinite ? d : nil }
        if let i = value as? Int { return Double(i) }
        if let n = value as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() {
            let d = n.doubleValue
            return d.isFinite ? d : nil
        }
        return nil
    }
}

public final class PowerBatteryService: @unchecked Sendable {
    public static let shared = PowerBatteryService()

    private struct ProcessSampleKey: Hashable {
        let pid: pid_t
        let startAbstime: UInt64
    }

    private struct ProcessCounterSample {
        let appId: String
        let appName: String
        let cpuNanoseconds: UInt64
        let energyNanojoules: UInt64?
    }

    private let lock = NSLock()
    private let backgroundQueue = DispatchQueue(label: "com.coolmac.powerbattery.bg", qos: .utility)

    private var cachedTopology: USBPortTopologySnapshot = .empty
    private var topologyExpiresAt: Date = .distantPast
    private var lastExternalConnected: Bool?

    private var lastEnergySampleTime: TimeInterval = 0
    private var lastProcessSamples: [ProcessSampleKey: ProcessCounterSample] = [:]
    private var pidOwnerCache: [ProcessSampleKey: (id: String, name: String)?] = [:]
    private var cachedTopApps: [AppEnergyEntry] = []
    private var isSamplingApps = false

    private var powerSourceRunLoopSource: CFRunLoopSource?
    private var batteryNotificationPort: IONotificationPortRef?
    private var batteryInterestNotification: io_object_t = 0
    private var lastInterestNotifyUptime: TimeInterval = 0
    private var lastObservedExternalConnected: Bool?
    private var lastObservedIsCharging: Bool?
    private var powerSourceChangeHandler: (@Sendable () -> Void)?

    public init() {}

    public func startPowerSourceMonitoring(onChange: @escaping @Sendable () -> Void) {
        lock.lock()
        self.powerSourceChangeHandler = onChange
        let alreadyStarted = (self.powerSourceRunLoopSource != nil || self.batteryNotificationPort != nil)
        lock.unlock()
        guard !alreadyStarted else { return }

        let context = Unmanaged.passUnretained(self).toOpaque()
        let callback: IOPowerSourceCallbackType = { ctx in
            guard let ctx else { return }
            let svc = Unmanaged<PowerBatteryService>.fromOpaque(ctx).takeUnretainedValue()
            svc.notifyPowerSourceChanged(forceImmediate: true)
        }
        if let source = IOPSNotificationCreateRunLoopSource(callback, context)?.takeRetainedValue() {
            lock.lock()
            self.powerSourceRunLoopSource = source
            lock.unlock()
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        }

        // Subscribe directly to AppleSmartBattery kernel interest notifications so unplug/plug
        // flips the menu bar icon immediately without waiting for powerd/IOPowerSources lag.
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        if service != 0 {
            defer { IOObjectRelease(service) }
            if let port = IONotificationPortCreate(kIOMainPortDefault) {
                let interestCallback: IOServiceInterestCallback = { refcon, _, _, _ in
                    guard let refcon else { return }
                    let svc = Unmanaged<PowerBatteryService>.fromOpaque(refcon).takeUnretainedValue()
                    svc.handleSmartBatteryInterestNotification()
                }
                var notification: io_object_t = 0
                let kr = IOServiceAddInterestNotification(
                    port,
                    service,
                    kIOGeneralInterest,
                    interestCallback,
                    context,
                    &notification
                )
                if kr == KERN_SUCCESS {
                    let rlSource = IONotificationPortGetRunLoopSource(port).takeUnretainedValue()
                    CFRunLoopAddSource(CFRunLoopGetMain(), rlSource, .commonModes)
                    lock.lock()
                    self.batteryNotificationPort = port
                    self.batteryInterestNotification = notification
                    lock.unlock()
                } else {
                    IONotificationPortDestroy(port)
                }
            }
        }
    }

    public func stopPowerSourceMonitoring() {
        lock.lock()
        let source = powerSourceRunLoopSource
        powerSourceRunLoopSource = nil
        let notif = batteryInterestNotification
        batteryInterestNotification = 0
        let port = batteryNotificationPort
        batteryNotificationPort = nil
        powerSourceChangeHandler = nil
        lastObservedExternalConnected = nil
        lastObservedIsCharging = nil
        lock.unlock()

        if let source {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        if notif != 0 {
            IOObjectRelease(notif)
        }
        if let port {
            IONotificationPortDestroy(port)
        }
    }

    private func handleSmartBatteryInterestNotification() {
        let flags = readSmartBatteryFastFlags()
        let now = ProcessInfo.processInfo.systemUptime
        lock.lock()
        let stateFlipped = (flags.externalConnected != nil && flags.externalConnected != lastObservedExternalConnected)
            || (flags.isCharging != nil && flags.isCharging != lastObservedIsCharging)
        if let ext = flags.externalConnected { lastObservedExternalConnected = ext }
        if let chg = flags.isCharging { lastObservedIsCharging = chg }
        let shouldFire = stateFlipped || (now - lastInterestNotifyUptime >= 0.25)
        if shouldFire {
            lastInterestNotifyUptime = now
        }
        let handler = shouldFire ? powerSourceChangeHandler : nil
        lock.unlock()
        handler?()
    }

    private func notifyPowerSourceChanged(forceImmediate: Bool = false) {
        lock.lock()
        if forceImmediate {
            lastInterestNotifyUptime = ProcessInfo.processInfo.systemUptime
        }
        let handler = powerSourceChangeHandler
        lock.unlock()
        handler?()
    }

    /// Ultra-lightweight menu bar poll used when both the Popover and Dashboard windows are closed.
    /// Reads kernel-live `ExternalConnected`/`IsCharging` via single-property IORegistry lookups
    /// so unplugging AC never lags behind `IOPowerSources`, while avoiding 150-key dictionary copies.
    public func readLightweightMenuBarState(
        needsSystemWatts: Bool,
        needsHistoryTelemetry: Bool = false
    ) -> (battery: BatteryStateSnapshot, systemWatts: Double?, adapterInputWatts: Double?, batteryTemperatureCelsius: Double?) {
        let iops = readIOPowerSourceDescription()
        let fastFlags = readSmartBatteryFastFlags()
        let isPresent = BatteryTelemetryParser.boolValue(iops?[kIOPSIsPresentKey]) ?? (fastFlags.externalConnected != nil)
        let iopsConnected = (iops?[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
        let isConnected = fastFlags.externalConnected ?? iopsConnected
        let rawCharging = fastFlags.isCharging ?? (BatteryTelemetryParser.boolValue(iops?[kIOPSIsChargingKey]) ?? false)
        let isCharging = isConnected && rawCharging
        let isCharged = isConnected && (fastFlags.fullyCharged ?? BatteryTelemetryParser.boolValue(iops?[kIOPSIsChargedKey]) ?? !isCharging)

        let percentage: Int = {
            if let cur = BatteryTelemetryParser.integerValue(iops?[kIOPSCurrentCapacityKey]),
               let maxCap = BatteryTelemetryParser.integerValue(iops?[kIOPSMaxCapacityKey]),
               maxCap > 0 {
                return max(0, min(100, Int(round((Double(cur) / Double(maxCap)) * 100.0))))
            }
            return 100
        }()

        let timeToEmpty: Int? = {
            guard !isConnected else { return nil }
            if let mins = BatteryTelemetryParser.integerValue(iops?[kIOPSTimeToEmptyKey]),
               mins > 0, mins <= 10_080 {
                return mins
            }
            return nil
        }()

        let chargeTime: BatteryChargeTimeState = {
            if let iops {
                return BatteryTelemetryParser.parseChargeTime(description: iops, isConnectedToPower: isConnected)
            }
            return .unavailable
        }()

        let battery = BatteryStateSnapshot(
            isPresent: isPresent,
            percentage: percentage,
            isCharging: isCharging,
            isCharged: isCharged,
            isConnectedToPower: isConnected,
            isLowPowerMode: ProcessInfo.processInfo.isLowPowerModeEnabled,
            timeToEmptyMinutes: timeToEmpty,
            chargeTime: chargeTime
        )

        if needsHistoryTelemetry {
            let sample = SMCService.shared.readLightweightPowerSample()
            let inputW: Double? = {
                if let pdtr = sample.adapterInputWatts {
                    return isConnected || pdtr >= 1.0 ? pdtr : 0.0
                }
                return isConnected ? nil : 0.0
            }()
            return (battery, sample.systemWatts, inputW, sample.batteryTemperatureCelsius)
        }

        let sysWatts = needsSystemWatts ? SMCService.shared.readSystemWattsOnly() : nil
        return (battery, sysWatts, nil, nil)
    }

    public func readAll(
        includeSystemProfilerSync: Bool = false,
        includeTopApps: Bool = false,
        onAsyncUpdate: (@Sendable () -> Void)? = nil
    ) -> (battery: BatteryStateSnapshot, power: PowerTelemetrySnapshot, health: BatteryHealthSnapshot, topApps: [AppEnergyEntry]) {
        let smcReadings = SMCService.shared.readPowerAndBatterySensors()
        let smartBatteryDict = readSmartBatteryRegistry()
        let iops = readIOPowerSourceDescription()
        let adapterWattsFromIOPS = readExternalAdapterRatedWatts()

        let isPresent: Bool = {
            if let p = BatteryTelemetryParser.boolValue(iops?[kIOPSIsPresentKey]) {
                return p
            }
            return !smartBatteryDict.isEmpty
        }()

        let isConnected: Bool = {
            if let ext = BatteryTelemetryParser.boolValue(smartBatteryDict["ExternalConnected"]) {
                return ext
            }
            if let state = iops?[kIOPSPowerSourceStateKey] as? String {
                return state == kIOPSACPowerValue
            }
            return false
        }()

        let isCharging: Bool = {
            guard isConnected else { return false }
            if let chg = BatteryTelemetryParser.boolValue(smartBatteryDict["IsCharging"]) {
                return chg
            }
            return BatteryTelemetryParser.boolValue(iops?[kIOPSIsChargingKey]) ?? false
        }()

        let isCharged: Bool = {
            guard isConnected else { return false }
            if let chd = BatteryTelemetryParser.boolValue(smartBatteryDict["FullyCharged"]) {
                return chd
            }
            if let chd = BatteryTelemetryParser.boolValue(iops?[kIOPSIsChargedKey]) {
                return chd
            }
            return !isCharging
        }()

        let percentage: Int = {
            if let cur = BatteryTelemetryParser.integerValue(iops?[kIOPSCurrentCapacityKey]),
               let maxCap = BatteryTelemetryParser.integerValue(iops?[kIOPSMaxCapacityKey]),
               maxCap > 0 {
                let pct = Int(round((Double(cur) / Double(maxCap)) * 100.0))
                return max(0, min(100, pct))
            }
            if let cur = BatteryTelemetryParser.integerValue(smartBatteryDict["CurrentCapacity"]) {
                return max(0, min(100, cur))
            }
            return 100
        }()

        let timeToEmpty: Int? = {
            guard !isConnected else { return nil }
            if let mins = BatteryTelemetryParser.integerValue(iops?[kIOPSTimeToEmptyKey]),
               mins > 0, mins <= 10_080 {
                return mins
            }
            return nil
        }()

        let chargeTime: BatteryChargeTimeState = {
            if let iops {
                return BatteryTelemetryParser.parseChargeTime(description: iops, isConnectedToPower: isConnected)
            }
            if !isConnected || !isPresent { return .unavailable }
            return isCharging ? .calculating : (isCharged ? .charged : .paused)
        }()

        let batterySnapshot = BatteryStateSnapshot(
            isPresent: isPresent,
            percentage: percentage,
            isCharging: isCharging,
            isCharged: isCharged,
            isConnectedToPower: isConnected,
            isLowPowerMode: ProcessInfo.processInfo.isLowPowerModeEnabled,
            timeToEmptyMinutes: timeToEmpty,
            chargeTime: chargeTime
        )

        // Resolve USB port topology (cached 6s unless AC connection changed)
        let topology = resolveTopology(isConnectedToPower: isConnected)

        // Resolve battery Volts & Amps (prefer Apple Silicon SMC B0AV/B0AC, fallback to AppleSmartBattery)
        let volts: Double? = {
            if let v = smcReadings.batteryVolts { return v }
            if let mV = BatteryTelemetryParser.doubleValue(smartBatteryDict["Voltage"]) {
                let v = mV / 1_000.0
                return (1.0...30.0).contains(v) ? v : nil
            }
            return nil
        }()

        let amps: Double? = {
            if let a = smcReadings.batteryAmps { return a }
            let rawMA = BatteryTelemetryParser.doubleValue(smartBatteryDict["InstantAmperage"])
                ?? BatteryTelemetryParser.doubleValue(smartBatteryDict["Amperage"])
            if let mA = rawMA {
                let a = mA / 1_000.0
                return abs(a) <= 30.0 ? a : nil
            }
            return nil
        }()

        // Adapter input watts: prefer SMC PDTR, fallback to PowerTelemetryData.SystemPowerIn (mW)
        let adapterInputWatts: Double? = {
            if let pdtr = smcReadings.adapterInputWatts {
                return isConnected || pdtr >= 1.0 ? pdtr : 0.0
            }
            if isConnected,
               let telemetry = smartBatteryDict["PowerTelemetryData"] as? [String: Any],
               let sysPowerInMW = BatteryTelemetryParser.doubleValue(telemetry["SystemPowerIn"]) {
                let w = sysPowerInMW / 1_000.0
                if w.isFinite, (0.0...1_000.0).contains(w) {
                    return w
                }
            }
            return isConnected ? nil : 0.0
        }()

        let ratedWatts: Int? = {
            if let w = adapterWattsFromIOPS, w > 0, w <= 500 { return w }
            if let details = smartBatteryDict["AdapterDetails"] as? [String: Any],
               let w = BatteryTelemetryParser.integerValue(details["Watts"]),
               w > 0, w <= 500 {
                return w
            }
            return nil
        }()

        let usbResolved = BatteryTelemetryParser.resolveUSBPorts(
            portRails: smcReadings.portRails,
            registry: smartBatteryDict,
            topology: topology
        )

        let powerSnapshot = PowerTelemetrySnapshot(
            systemWatts: smcReadings.systemWatts,
            adapterInputWatts: adapterInputWatts,
            batteryVolts: volts,
            batteryAmps: amps,
            displayWatts: smcReadings.displayWatts,
            socPackageWatts: smcReadings.socPackageWatts,
            usbOutputWatts: usbResolved?.totalWatts,
            usbPorts: usbResolved?.ports ?? [],
            adapterRatedWatts: ratedWatts,
            chargingPortType: isConnected ? topology.inputPortType : nil,
            readAt: smcReadings.readAt
        )

        let reconciledBatterySnapshot = BatteryTelemetryParser.reconcileBatteryState(
            snapshot: batterySnapshot,
            signedBatteryWatts: powerSnapshot.signedBatteryWatts
        )

        // Health & Capacity resolved 100% in-process from AppleSmartBattery & IOPowerSources (zero subprocess spawning)
        let cap = BatteryTelemetryParser.parseCapacity(registry: smartBatteryDict)
        let regCondition = BatteryTelemetryParser.parseCondition(registry: smartBatteryDict, iops: iops)
        let regCycles = BatteryTelemetryParser.integerValue(smartBatteryDict["CycleCount"])
            .flatMap { (0...20_000).contains($0) ? $0 : nil }
        let maxCapPct = cap.healthPercent.map { min(100.0, max(1.0, $0.rounded())) }

        let healthSnapshot = BatteryHealthSnapshot(
            designCapacityMAh: cap.designMAh,
            maximumCapacityMAh: cap.maximumMAh,
            maximumCapacityPercent: maxCapPct,
            healthPercent: cap.healthPercent,
            cycleCount: regCycles,
            temperatureCelsius: smcReadings.batteryTemperatureCelsius,
            condition: regCondition ?? (isPresent ? .normal : nil),
            uptimeSeconds: ProcessInfo.processInfo.systemUptime
        )

        if includeTopApps {
            triggerAppEnergySampleIfNeeded(onComplete: onAsyncUpdate)
        }
        let apps: [AppEnergyEntry] = {
            lock.lock()
            defer { lock.unlock() }
            return cachedTopApps
        }()

        return (reconciledBatterySnapshot, powerSnapshot, healthSnapshot, apps)
    }

    // MARK: - Low-Level Readers

    private func readSmartBatteryFastFlags() -> (externalConnected: Bool?, isCharging: Bool?, fullyCharged: Bool?) {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return (nil, nil, nil) }
        defer { IOObjectRelease(service) }

        func readBool(_ key: CFString) -> Bool? {
            guard let val = IORegistryEntryCreateCFProperty(service, key, kCFAllocatorDefault, 0)?.takeRetainedValue() else {
                return nil
            }
            return BatteryTelemetryParser.boolValue(val)
        }

        return (
            readBool("ExternalConnected" as CFString),
            readBool("IsCharging" as CFString),
            readBool("FullyCharged" as CFString)
        )
    }

    private func readSmartBatteryRegistry() -> [String: Any] {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return [:] }
        defer { IOObjectRelease(service) }

        var props: Unmanaged<CFMutableDictionary>?
        let kr = IORegistryEntryCreateCFProperties(service, &props, kCFAllocatorDefault, 0)
        guard kr == KERN_SUCCESS, let dict = props?.takeRetainedValue() as? [String: Any] else {
            return [:]
        }
        return dict
    }

    private func readIOPowerSourceDescription() -> [String: Any]? {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else {
            return nil
        }
        for source in list {
            guard let desc = IOPSGetPowerSourceDescription(blob, source)?.takeUnretainedValue() as? [String: Any] else {
                continue
            }
            if let type = desc[kIOPSTypeKey] as? String, type == kIOPSInternalBatteryType {
                return desc
            }
        }
        return list.first.flatMap { IOPSGetPowerSourceDescription(blob, $0)?.takeUnretainedValue() as? [String: Any] }
    }

    private func readExternalAdapterRatedWatts() -> Int? {
        guard let details = IOPSCopyExternalPowerAdapterDetails()?.takeRetainedValue() as? [String: Any] else {
            return nil
        }
        return BatteryTelemetryParser.integerValue(details[kIOPSPowerAdapterWattsKey])
    }

    // MARK: - USB Port Topology

    private func resolveTopology(isConnectedToPower: Bool) -> USBPortTopologySnapshot {
        let now = Date()
        lock.lock()
        let connectionChanged = (lastExternalConnected != isConnectedToPower)
        if !connectionChanged && now < topologyExpiresAt {
            let cached = cachedTopology
            lock.unlock()
            return cached
        }
        lock.unlock()

        let fresh = Self.readUSBTopologyFromIORegistry()
        lock.lock()
        cachedTopology = fresh
        lastExternalConnected = isConnectedToPower
        topologyExpiresAt = now.addingTimeInterval(6.0)
        lock.unlock()
        return fresh
    }

    private static func readUSBTopologyFromIORegistry() -> USBPortTopologySnapshot {
        let usbCPorts = matchingServices(IOServiceNameMatching("Port-USB-C"), transform: parsePortNode)
        let devices = matchingServices(IOServiceMatching("IOUSBHostDevice"), transform: parseDeviceNode)
        let inputPort = matchingServices(IOServiceMatching("IOPortFeaturePowerSource")) { entry in
            regProperty(entry, "WinningPowerSourceOption") == nil
                ? nil
                : ancestor(of: entry, maxDepth: 3, where: parsePortNode)
        }.first
        return USBPortTopologySnapshot.make(usbCPorts: usbCPorts, devices: devices, inputPort: inputPort)
    }

    private static func parsePortNode(_ entry: io_registry_entry_t) -> USBPortTopologySnapshot.PortNode? {
        guard let desc = regProperty(entry, "PortDescription") as? String,
              let num = (regProperty(entry, "PortNumber") as? NSNumber)?.intValue else { return nil }
        let type = regProperty(entry, "PortTypeDescription") as? String ?? ""
        return USBPortTopologySnapshot.PortNode(portDescription: desc, portNumber: num, typeDescription: type)
    }

    private static func parseDeviceNode(_ entry: io_registry_entry_t) -> USBPortTopologySnapshot.DeviceNode? {
        guard let name = regProperty(entry, "USB Product Name") as? String,
              let path = ancestor(of: entry, maxDepth: 8, where: { regProperty($0, "UsbIOPort") as? String }),
              let portDesc = path.split(separator: "/").last.map(String.init) else { return nil }
        return USBPortTopologySnapshot.DeviceNode(
            portDescription: portDesc,
            name: name,
            deviceClass: (regProperty(entry, "bDeviceClass") as? NSNumber)?.intValue,
            locationID: (regProperty(entry, "locationID") as? NSNumber)?.intValue ?? 0
        )
    }

    private static func matchingServices<T>(_ matching: CFMutableDictionary?, transform: (io_registry_entry_t) -> T?) -> [T] {
        guard let matching else { return [] }
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(iterator) }
        var list: [T] = []
        while true {
            let entry = IOIteratorNext(iterator)
            guard entry != 0 else { break }
            if let val = transform(entry) {
                list.append(val)
            }
            IOObjectRelease(entry)
        }
        return list
    }

    private static func regProperty(_ entry: io_registry_entry_t, _ key: String) -> Any? {
        IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }

    private static func ancestor<T>(of entry: io_registry_entry_t, maxDepth: Int, where match: (io_registry_entry_t) -> T?) -> T? {
        IOObjectRetain(entry)
        var current = entry
        defer { IOObjectRelease(current) }
        for _ in 0...maxDepth {
            if let found = match(current) { return found }
            var parent: io_registry_entry_t = 0
            guard IORegistryEntryGetParentEntry(current, kIOServicePlane, &parent) == KERN_SUCCESS else { return nil }
            IOObjectRelease(current)
            current = parent
        }
        return nil
    }

    // MARK: - Top CPU Energy Impact Apps (`proc_pid_rusage`)

    private func triggerAppEnergySampleIfNeeded(onComplete: (@Sendable () -> Void)?) {
        let uptimeNow = ProcessInfo.processInfo.systemUptime
        lock.lock()
        if isSamplingApps || (uptimeNow - lastEnergySampleTime < 3.5 && !lastProcessSamples.isEmpty) {
            lock.unlock()
            return
        }
        isSamplingApps = true
        lock.unlock()

        // Capture running user applications on current thread safely via NSWorkspace
        let runningApps: [(id: String, name: String)] = NSWorkspace.shared.runningApplications.compactMap { app in
            guard app.activationPolicy == .regular || app.activationPolicy == .accessory,
                  let url = app.bundleURL,
                  url.pathExtension == "app" else { return nil }
            let path = url.path
            let name = app.localizedName ?? url.deletingPathExtension().lastPathComponent
            return (id: path, name: name)
        }

        backgroundQueue.async { [weak self] in
            guard let self else { return }
            let didChange = self.sampleProcessEnergy(runningApps: runningApps)
            self.lock.lock()
            self.isSamplingApps = false
            self.lock.unlock()
            if didChange, let onComplete {
                DispatchQueue.main.async {
                    onComplete()
                }
            }
        }
    }

    private func sampleProcessEnergy(runningApps: [(id: String, name: String)]) -> Bool {
        let nowUptime = ProcessInfo.processInfo.systemUptime
        guard !runningApps.isEmpty else { return false }

        let byteEstimate = proc_listpids(UInt32(PROC_UID_ONLY), getuid(), nil, 0)
        guard byteEstimate > 0 else { return false }
        let capacity = min(Int(byteEstimate) / MemoryLayout<pid_t>.stride + 64, 8_192)
        var pids = [pid_t](repeating: 0, count: capacity)
        let returnedBytes = pids.withUnsafeMutableBytes { buf in
            proc_listpids(UInt32(PROC_UID_ONLY), getuid(), buf.baseAddress, Int32(buf.count))
        }
        let pidCount = max(0, min(Int(returnedBytes) / MemoryLayout<pid_t>.stride, capacity))

        lock.lock()
        let prevTime = lastEnergySampleTime
        let prevSamples = lastProcessSamples
        var ownerCache = pidOwnerCache
        lock.unlock()

        var currentSamples: [ProcessSampleKey: ProcessCounterSample] = [:]
        var activeKeys = Set<ProcessSampleKey>()

        for pid in pids.prefix(pidCount) where pid > 0 {
            var usage = rusage_info_v6()
            let rc = withUnsafeMutablePointer(to: &usage) { ptr in
                ptr.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                    proc_pid_rusage(pid, RUSAGE_INFO_V6, $0)
                }
            }
            guard rc == 0 else { continue }

            let key = ProcessSampleKey(pid: pid, startAbstime: usage.ri_proc_start_abstime)
            activeKeys.insert(key)

            let cpuNS = usage.ri_user_time &+ usage.ri_system_time
            let energyNJ: UInt64? = usage.ri_energy_nj > 0 ? usage.ri_energy_nj : nil

            // Fast path: if we already sampled this PID and it did 0 CPU work since last check, reuse without proc_pidpath
            if let prev = prevSamples[key], cpuNS == prev.cpuNanoseconds && energyNJ == prev.energyNanojoules {
                currentSamples[key] = prev
                continue
            }

            let resolvedOwner: (id: String, name: String)?
            if let cachedEntry = ownerCache[key] {
                resolvedOwner = cachedEntry
            } else {
                var pathBuf = [CChar](repeating: 0, count: 4_096)
                if proc_pidpath(pid, &pathBuf, UInt32(pathBuf.count)) > 0 {
                    let execPath = String(decoding: pathBuf.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
                    resolvedOwner = runningApps
                        .filter({ execPath.hasPrefix($0.id + "/") })
                        .min(by: { $0.id.count < $1.id.count })
                } else {
                    resolvedOwner = nil
                }
                ownerCache[key] = resolvedOwner
            }

            guard let matchedApp = resolvedOwner else { continue }

            currentSamples[key] = ProcessCounterSample(
                appId: matchedApp.id,
                appName: matchedApp.name,
                cpuNanoseconds: cpuNS,
                energyNanojoules: energyNJ
            )
        }

        // Prune exited processes from ownerCache
        if ownerCache.count > activeKeys.count + 64 {
            ownerCache = ownerCache.filter { activeKeys.contains($0.key) }
        }

        lock.lock()
        lastEnergySampleTime = nowUptime
        lastProcessSamples = currentSamples
        pidOwnerCache = ownerCache
        let previousTop = cachedTopApps
        lock.unlock()

        let dt = nowUptime - prevTime
        guard prevTime > 0, dt >= 0.5, dt <= 30.0, !prevSamples.isEmpty else {
            return false
        }

        var energyWattsByApp: [String: (name: String, watts: Double)] = [:]
        var cpuPctByApp: [String: (name: String, pct: Double)] = [:]
        var hasEnergyCounters = false

        for (key, cur) in currentSamples {
            guard let prev = prevSamples[key] else { continue }
            if let curNJ = cur.energyNanojoules, let prevNJ = prev.energyNanojoules, curNJ >= prevNJ {
                hasEnergyCounters = true
                let deltaJoules = Double(curNJ - prevNJ) / 1_000_000_000.0
                let watts = deltaJoules / dt
                if watts.isFinite, watts >= 0 {
                    let existing = energyWattsByApp[cur.appId]?.watts ?? 0
                    energyWattsByApp[cur.appId] = (cur.appName, existing + watts)
                }
            }
            if cur.cpuNanoseconds >= prev.cpuNanoseconds {
                let deltaSec = Double(cur.cpuNanoseconds - prev.cpuNanoseconds) / 1_000_000_000.0
                let pct = (deltaSec / dt) * 100.0
                if pct.isFinite, pct >= 0 {
                    let existing = cpuPctByApp[cur.appId]?.pct ?? 0
                    cpuPctByApp[cur.appId] = (cur.appName, existing + pct)
                }
            }
        }

        let ranked: [AppEnergyEntry]
        if hasEnergyCounters {
            ranked = energyWattsByApp
                .filter { $0.value.watts >= 0.05 }
                .sorted { $0.value.watts > $1.value.watts }
                .prefix(5)
                .map { appId, data in
                    let text = data.watts >= 1.0
                        ? String(format: "%.1f W", data.watts)
                        : String(format: "%.0f mW", data.watts * 1_000.0)
                    return AppEnergyEntry(
                        id: appId,
                        name: data.name,
                        bundlePath: appId,
                        valueText: text,
                        rawScore: data.watts,
                        basis: .cpuEnergy
                    )
                }
        } else {
            ranked = cpuPctByApp
                .filter { $0.value.pct >= 0.5 }
                .sorted { $0.value.pct > $1.value.pct }
                .prefix(5)
                .map { appId, data in
                    AppEnergyEntry(
                        id: appId,
                        name: data.name,
                        bundlePath: appId,
                        valueText: String(format: "%.1f%%", data.pct),
                        rawScore: data.pct,
                        basis: .cpuActivity
                    )
                }
        }

        lock.lock()
        cachedTopApps = ranked
        lock.unlock()
        return ranked != previousTop
    }
}
