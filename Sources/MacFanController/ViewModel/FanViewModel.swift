import Foundation
import Observation
import AppKit

public enum DashboardSection: String, CaseIterable, Identifiable, Sendable {
    case cooling
    case batteryPower
    case keepAwake
    case displays
    case trackpad
    case music
    case cinemaSound
    case sensors
    case menuBar

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .cooling:
            return L("Cooling & Fans", "散熱與風扇")
        case .batteryPower:
            return L("Battery & Power", "電池與功耗")
        case .keepAwake:
            return L("Keep Awake", "防休眠")
        case .displays:
            return L("Displays", "顯示器")
        case .trackpad:
            return L("Trackpad Edges", "觸控板邊緣")
        case .music:
            return L("Music Player", "音樂播放器")
        case .cinemaSound:
            return L("Cinema Sound", "劇院音效")
        case .sensors:
            return L("Thermal Matrix", "溫度感測器")
        case .menuBar:
            return L("Menu Bar & Icon", "選單列與圖示")
        }
    }

    public var iconName: String {
        switch self {
        case .cooling:
            return "fanblades.fill"
        case .batteryPower:
            return "bolt.batteryblock.fill"
        case .keepAwake:
            return "eye.fill"
        case .displays:
            return "display.2"
        case .trackpad:
            return "hand.draw.fill"
        case .music:
            return "music.note.list"
        case .cinemaSound:
            return "hifispeaker.2.fill"
        case .sensors:
            return "thermometer.medium"
        case .menuBar:
            return "menubar.rectangle"
        }
    }
}

@Observable
public final class FanViewModel: @unchecked Sendable {
    public static let shared = FanViewModel()


    public var selectedDashboardSection: DashboardSection = .cooling {
        didSet {
            if selectedDashboardSection != oldValue && isDashboardVisible {
                pollTelemetry(forceFull: true)
                rescheduleTimerIfNeeded()
            }
        }
    }

    public var isSimulatedMode: Bool = false
    public var hardwareFanCount: Int = 0
    public var fans: [FanInfo] = []
    public var sensors: [ThermalSensor] = []
    public var cpuTemperature: Double = 45.0
    public var gpuTemperature: Double = 42.0
    public var aneTemperature: Double = 39.0

    public var batteryState: BatteryStateSnapshot = BatteryStateSnapshot()
    public var powerTelemetry: PowerTelemetrySnapshot = PowerTelemetrySnapshot()
    public var batteryHealth: BatteryHealthSnapshot = BatteryHealthSnapshot()
    public var topEnergyApps: [AppEnergyEntry] = []
    public var powerHistory: [PowerHistoryPoint] = []
    public var powerGraphTimeRange: PowerGraphTimeRange = .fifteenMinutes

    public var activeSelection: ActivePresetSelection = .builtin(.auto) {
        didSet {
            if activeSelection != oldValue {
                rescheduleTimerIfNeeded()
            }
        }
    }
    public var customPresets: [CustomCurvePreset] = []

    public var isSafetyTripped: Bool = false
    public var safetyMessage: String? = nil

    public var manualRPM: [Int: Float] = [:]
    public var isLinkedManualControl: Bool = true
    public var menuBarSettings: MenuBarDisplaySettings = MenuBarDisplaySettings()
    public var powerAutomation: PowerSourceAutomationSettings = PowerSourceAutomationSettings()
    public var privilegeStatus: PrivilegedWriteMode = .unauthorized
    public var isAuthorized: Bool = false
    public var isAuthorizing: Bool = false
    public var isTogglingLowPowerMode: Bool = false
    public var lastErrorMessage: String? = nil

    public private(set) var isPopoverVisible: Bool = false
    public private(set) var isPopoverShowingBatteryDetails: Bool = false
    public private(set) var isDashboardVisible: Bool = false
    public private(set) var isScreenSleeping: Bool = false

    private var timer: Timer?
    private var scheduledInterval: TimeInterval = 0
    private var isTelemetryActive: Bool = false
    private var terminationObserver: NSObjectProtocol?
    private var powerStateObserver: NSObjectProtocol?
    private var screenSleepObserver: NSObjectProtocol?
    private var screenWakeObserver: NSObjectProtocol?
    private var systemSleepObserver: NSObjectProtocol?
    private var systemWakeObserver: NSObjectProtocol?
    private var hasHandledTermination: Bool = false
    private var lastTickTime: Date = Date()
    private var latestSnapshot: TelemetrySnapshot?
    private var latestSnapshotIsSimulated: Bool?
    private var lastObservedPowerConnected: Bool?
    private var lastWrittenState: [Int: (rpm: Float, mode: FanMode, writtenAt: Date)] = [:]
    private var inFlightFanWrites: Set<Int> = []
    private var pendingFanWrites: [Int: (rpm: Float, mode: FanMode, minRPM: Float)] = [:]
    private var sudoFallbackConfirmedUnavailable: Bool = false
    private var lastThrottledHardwareWriteTime: Date = .distantPast
    private var throttledHardwareWriteWorkItem: DispatchWorkItem?
    private let enablePowerHistoryPersistence: Bool
    private var lastBackgroundHistorySampleAt: Date = .distantPast
    private var lastHistoryPersistAt: Date = .distantPast
    private static let maxPowerHistoryRetentionSeconds: TimeInterval = 24 * 3600
    private static let maxPowerHistoryPoints: Int = 3600

    private let smc = SMCService.shared
    private let sim = FanSimulationService.shared
    private let powerService = PowerBatteryService.shared
    private let presetManager: FanPresetManager
    private let writer = PrivilegedSMCWriter.shared
    public let displayManager: DisplayControlManager
    public let trackpadManager: TrackpadGestureManager
    public let awakeManager: AwakeSessionManager
    public let cinemaSoundManager: CinemaSoundManager
    public let musicManager: MusicPlayerManager

    public init(
        autoStartTelemetry: Bool = true,
        presetManager: FanPresetManager = .shared,
        displayManager: DisplayControlManager? = nil,
        trackpadManager: TrackpadGestureManager? = nil,
        awakeManager: AwakeSessionManager? = nil,
        cinemaSoundManager: CinemaSoundManager? = nil,
        musicManager: MusicPlayerManager? = nil
    ) {
        self.presetManager = presetManager
        if let dm = displayManager {
            self.displayManager = dm
        } else if Thread.isMainThread {
            self.displayManager = MainActor.assumeIsolated { DisplayControlManager.shared }
        } else {
            self.displayManager = DispatchQueue.main.sync { DisplayControlManager.shared }
        }
        if let tm = trackpadManager {
            self.trackpadManager = tm
        } else if Thread.isMainThread {
            self.trackpadManager = MainActor.assumeIsolated { TrackpadGestureManager.shared }
        } else {
            self.trackpadManager = DispatchQueue.main.sync { TrackpadGestureManager.shared }
        }
        if let am = awakeManager {
            self.awakeManager = am
        } else if Thread.isMainThread {
            self.awakeManager = MainActor.assumeIsolated { AwakeSessionManager.shared }
        } else {
            self.awakeManager = DispatchQueue.main.sync { AwakeSessionManager.shared }
        }
        if let cm = cinemaSoundManager {
            self.cinemaSoundManager = cm
        } else if Thread.isMainThread {
            self.cinemaSoundManager = MainActor.assumeIsolated { CinemaSoundManager.shared }
        } else {
            self.cinemaSoundManager = DispatchQueue.main.sync { CinemaSoundManager.shared }
        }
        if let mm = musicManager {
            self.musicManager = mm
        } else if Thread.isMainThread {
            self.musicManager = MainActor.assumeIsolated { MusicPlayerManager.shared }
        } else {
            self.musicManager = DispatchQueue.main.sync { MusicPlayerManager.shared }
        }
        self.enablePowerHistoryPersistence = autoStartTelemetry
        checkHardware()
        loadPresets()
        if autoStartTelemetry {
            loadPersistedPowerHistory()
        }
        setupTerminationObserver()
        if autoStartTelemetry {
            startTelemetry()
            let tm = self.trackpadManager
            let cm = self.cinemaSoundManager
            if Thread.isMainThread {
                MainActor.assumeIsolated {
                    tm.startIfNeeded()
                    cm.startIfNeeded()
                }
            } else {
                DispatchQueue.main.async {
                    tm.startIfNeeded()
                    cm.startIfNeeded()
                }
            }
            let am = self.awakeManager
            Task { @MainActor in
                await am.reconcileOnLaunch()
            }
        } else {
            pollTelemetry()
        }
    }

    deinit {
        stopTelemetry()
        powerService.stopPowerSourceMonitoring()
        if let observer = terminationObserver {
            NotificationCenter.default.removeObserver(observer)
            terminationObserver = nil
        }
        if let observer = powerStateObserver {
            NotificationCenter.default.removeObserver(observer)
            powerStateObserver = nil
        }
        if let observer = screenSleepObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            screenSleepObserver = nil
        }
        if let observer = screenWakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            screenWakeObserver = nil
        }
        if let observer = systemSleepObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            systemSleepObserver = nil
        }
        if let observer = systemWakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            systemWakeObserver = nil
        }
    }

    public func checkHardware() {
        let count = smc.readFanCount()
        self.hardwareFanCount = count
        if count == 0 {
            self.isSimulatedMode = true
            self.privilegeStatus = .simulationOnly
            self.isAuthorized = true
        } else {
            self.isSimulatedMode = false
            self.privilegeStatus = writer.checkPrivilegeStatus()
            self.isAuthorized = writer.canControlHardware
        }
    }

    public func requestAuthorization() {
        guard !isAuthorizing else { return }
        self.isAuthorizing = true
        self.lastErrorMessage = nil

        writer.authorize { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.isAuthorizing = false
                switch result {
                case .success:
                    self.sudoFallbackConfirmedUnavailable = false
                    self.privilegeStatus = self.writer.checkPrivilegeStatus()
                    self.isAuthorized = self.writer.canControlHardware
                    self.lastErrorMessage = nil
                    self.lastWrittenState.removeAll()
                    self.evaluatePresetRules(userInitiated: true)
                case .failure(let error):
                    self.privilegeStatus = self.writer.checkPrivilegeStatus()
                    self.isAuthorized = self.writer.canControlHardware
                    if case SMCError.authorizationCanceled = error {
                        self.lastErrorMessage = nil
                    } else {
                        self.lastErrorMessage = error.localizedDescription
                    }
                }
            }
        }
    }

    public func revokeAuthorization() {
        guard !isAuthorizing else { return }
        self.isAuthorizing = true
        self.lastErrorMessage = nil

        writer.revokeAuthorization { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.isAuthorizing = false
                switch result {
                case .success:
                    self.activeSelection = .builtin(.auto)
                    self.presetManager.setActiveSelection(.builtin(.auto))
                    self.lastWrittenState.removeAll()
                    self.inFlightFanWrites.removeAll()
                    self.pendingFanWrites.removeAll()
                    self.privilegeStatus = self.writer.checkPrivilegeStatus()
                    self.isAuthorized = self.writer.canControlHardware
                    self.lastErrorMessage = nil
                    self.pollTelemetry(forceFull: self.isAnyUIVisible)
                case .failure(let error):
                    self.privilegeStatus = self.writer.checkPrivilegeStatus()
                    self.isAuthorized = self.writer.canControlHardware
                    if case SMCError.authorizationCanceled = error {
                        self.lastErrorMessage = nil
                    } else {
                        self.lastErrorMessage = error.localizedDescription
                    }
                }
            }
        }
    }

    public func clearError() {
        self.lastErrorMessage = nil
    }

    public func toggleLowPowerMode() {
        setLowPowerMode(!batteryState.isLowPowerMode)
    }

    public func setLowPowerMode(_ enabled: Bool) {
        guard !isTogglingLowPowerMode else { return }
        let previous = batteryState.isLowPowerMode
        batteryState.isLowPowerMode = enabled
        lastErrorMessage = nil

        if isSimulatedMode {
            sim.setLowPowerMode(enabled)
            return
        }

        isTogglingLowPowerMode = true
        writer.setLowPowerMode(enabled: enabled) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.isTogglingLowPowerMode = false
                switch result {
                case .success:
                    self.privilegeStatus = self.writer.checkPrivilegeStatus()
                    self.isAuthorized = self.writer.canControlHardware
                    self.batteryState.isLowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
                    self.pollTelemetry(forceFull: self.isAnyUIVisible)
                case .failure(let error):
                    self.batteryState.isLowPowerMode = previous
                    if case SMCError.authorizationCanceled = error {
                        self.lastErrorMessage = nil
                    } else {
                        self.lastErrorMessage = error.localizedDescription
                    }
                }
            }
        }
    }

    public func loadPresets() {
        presetManager.loadPresets()
        UserDefaults.standard.removeObject(forKey: "com.coolmac.batteryChargeSettings.v1")
        self.customPresets = presetManager.customPresets
        self.activeSelection = presetManager.activeSelection
        self.menuBarSettings = presetManager.menuBarSettings
        self.powerAutomation = presetManager.powerAutomation
        for (fanId, savedRPM) in presetManager.savedManualRPM where savedRPM.isFinite {
            self.manualRPM[fanId] = savedRPM
        }
    }

    public func displayTitle(for selection: ActivePresetSelection) -> String {
        switch selection {
        case .builtin(let preset):
            return preset.localizedTitle
        case .custom(let id):
            return customPresets.first(where: { $0.id == id })?.name ?? L("Custom Curve", "自訂曲線")
        case .manualFixed:
            return L("Manual RPM", "手動轉速")
        }
    }

    public func updatePowerAutomation(_ settings: PowerSourceAutomationSettings) {
        let wasEnabled = self.powerAutomation.isEnabled
        self.powerAutomation = settings
        presetManager.savePowerAutomation(settings)
        if settings.isEnabled {
            applyPowerSourceAutomationIfNeeded(
                isConnectedToPower: batteryState.isConnectedToPower,
                forceApply: !wasEnabled || true
            )
        }
    }

    public func togglePowerAutomation() {
        var next = powerAutomation
        next.isEnabled.toggle()
        updatePowerAutomation(next)
    }

    public func toggleSimulatedPowerSource() {
        guard isSimulatedMode else { return }
        let nextConnected = !sim.isConnectedToPower()
        sim.setConnectedToPower(nextConnected)
        pollTelemetry(forceFull: true)
        evaluatePresetRules(userInitiated: true)
    }

    private func applyPowerSourceAutomationIfNeeded(isConnectedToPower: Bool, forceApply: Bool = false) {
        let powerChanged = (lastObservedPowerConnected != nil && lastObservedPowerConnected != isConnectedToPower)
        lastObservedPowerConnected = isConnectedToPower

        guard powerAutomation.isEnabled, !isSafetyTripped, (powerChanged || forceApply) else {
            return
        }
        let targetSelection = isConnectedToPower
            ? powerAutomation.pluggedInSelection
            : powerAutomation.batterySelection
        if activeSelection != targetSelection {
            selectPreset(targetSelection, triggeredByAutomation: true)
        }
    }

    public func updateMenuBarSettings(_ settings: MenuBarDisplaySettings) {
        let sanitized = settings.sanitized()
        self.menuBarSettings = sanitized
        presetManager.saveMenuBarSettings(sanitized)
        if isTelemetryActive {
            if sanitized.showPowerWatts || sanitized.trioCenterSlot == .powerWatts || sanitized.showCPUTemp || sanitized.showGPUTemp {
                pollTelemetry(forceFull: false)
            }
            rescheduleTimerIfNeeded()
        }
    }

    public var isAnyUIVisible: Bool {
        isPopoverVisible || isDashboardVisible
    }

    private var lastTelemetryPollUptime: TimeInterval = 0

    public func prewarmTelemetryForPopover() {
        guard isTelemetryActive || isSimulatedMode else { return }
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastTelemetryPollUptime > 0.35 else { return }
        lastTelemetryPollUptime = now
        pollTelemetry(forceFull: true)
    }

    public func setPopoverVisible(_ visible: Bool) {
        guard isPopoverVisible != visible else { return }
        isPopoverVisible = visible
        if !visible {
            isPopoverShowingBatteryDetails = false
        } else if isTelemetryActive || isSimulatedMode {
            let now = ProcessInfo.processInfo.systemUptime
            if now - lastTelemetryPollUptime > 0.35 {
                lastTelemetryPollUptime = now
                pollTelemetry(forceFull: true)
            }
        }
        rescheduleTimerIfNeeded()
    }

    public func setPopoverBatteryDetailsVisible(_ visible: Bool) {
        guard isPopoverShowingBatteryDetails != visible else { return }
        isPopoverShowingBatteryDetails = visible
        if visible && isTelemetryActive {
            pollTelemetry(forceFull: true)
        }
    }

    public func setDashboardVisible(_ visible: Bool) {
        guard isDashboardVisible != visible else { return }
        isDashboardVisible = visible
        if visible && isTelemetryActive {
            pollTelemetry(forceFull: true)
        }
        rescheduleTimerIfNeeded()
    }

    public var averageRPM: Float {
        guard !fans.isEmpty else { return 0.0 }
        let sum = fans.reduce(Float(0.0)) { $0 + $1.currentRPM }
        return sum / Float(fans.count)
    }

    public var averageMinRPM: Float {
        guard !fans.isEmpty else { return 1200.0 }
        let sum = fans.reduce(Float(0.0)) { $0 + $1.minRPM }
        return sum / Float(fans.count)
    }

    public var averageMaxRPM: Float {
        guard !fans.isEmpty else { return 6500.0 }
        let sum = fans.reduce(Float(0.0)) { $0 + $1.maxRPM }
        return max(averageMinRPM + 100.0, sum / Float(fans.count))
    }

    public var averageFanPercentage: Int {
        guard !fans.isEmpty else { return 0 }
        let sum = fans.reduce(0.0) { acc, fan in
            if activeSelection == .manualFixed, let manual = manualRPM[fan.id] {
                if manual <= 1.0 { return acc + 0.0 }
                let span = max(1.0, fan.maxRPM - fan.minRPM)
                let pct = Double(max(0.0, min(1.0, (manual - fan.minRPM) / span)))
                return acc + pct
            }
            if activeSelection != .builtin(.auto) && fan.mode == .manual {
                return acc + fan.targetPercentage
            }
            return acc + fan.percentage
        }
        let avg = (sum / Double(fans.count)) * 100.0
        guard avg.isFinite else { return 0 }
        return max(0, min(100, Int(round(avg))))
    }

    public var isManualZeroStopActive: Bool {
        guard activeSelection == .manualFixed, !fans.isEmpty else { return false }
        return fans.allSatisfy { (manualRPM[$0.id] ?? $0.targetRPM) <= 1.0 }
    }

    public var menuBarLabelText: String {
        var parts: [String] = []
        if menuBarSettings.showPercentage {
            parts.append("\(averageFanPercentage)%")
        }
        if menuBarSettings.showRPM {
            parts.append("\(Int(round(averageRPM)).formatted()) RPM")
        }
        if menuBarSettings.showCPUTemp {
            parts.append("\(Int(round(cpuTemperature)))°C")
        }
        if menuBarSettings.showGPUTemp {
            parts.append("GPU \(Int(round(gpuTemperature)))°C")
        }
        if menuBarSettings.showPowerWatts, let watts = powerTelemetry.primaryMenuBarWatts {
            parts.append(PowerFormatters.compactMenuBarWatts(watts))
        }
        if menuBarSettings.showBatteryPercent, batteryState.isPresent {
            parts.append("\(batteryState.percentage)%")
        }
        return parts.joined(separator: " • ")
    }

    public var isManualOrCurveOverride: Bool {
        activeSelection != .builtin(.auto)
    }

    public var batteryTemperature: Double {
        if let temp = batteryHealth.temperatureCelsius, temp.isFinite, temp > 0 {
            return temp
        }
        if let sensorTemp = sensors.first(where: { $0.category == .battery && $0.temperature.isFinite })?.temperature {
            return sensorTemp
        }
        return 32.0
    }

    public var powerInfoBarState: PowerInfoBarState {
        PowerInfoBarState.make(battery: batteryState, power: powerTelemetry)
    }

    public var powerFlowState: PowerFlowDiagramState? {
        PowerFlowDiagramState.resolve(battery: batteryState, power: powerTelemetry)
    }

    public var batteryQuadTelemetry: BatteryQuadTelemetrySnapshot {
        BatteryQuadTelemetrySnapshot.resolve(
            history: powerHistory,
            battery: batteryState,
            power: powerTelemetry,
            health: batteryHealth,
            batteryTemperature: batteryTemperature,
            range: powerGraphTimeRange,
            now: powerTelemetry.readAt
        )
    }

    public func menuBarTrioImage(pointSize: CGFloat = 22.0, isDarkAppearance: Bool? = nil) -> NSImage? {
        let key = TrioMenuBarIconRenderer.makeKey(
            pointSize: pointSize,
            isDarkAppearance: isDarkAppearance,
            settings: menuBarSettings,
            battery: batteryState,
            power: powerTelemetry,
            fanPercentage: averageFanPercentage,
            isManualOverride: isManualOrCurveOverride,
            isChargeHeldByLimiter: false
        )
        let scale = NSScreen.main?.backingScaleFactor ?? 2.0
        if isDarkAppearance != nil {
            return TrioMenuBarIconRenderer.render(key: key, scaleFactor: scale)
        }
        return TrioMenuBarIconRenderer.renderDynamicMenuBarImage(baseKey: key, scaleFactor: scale)
    }

    public func detentRPM(for fan: FanInfo) -> Double {
        return Double(FanSpeedDamping.detentRPM(minRPM: fan.minRPM, maxRPM: fan.maxRPM))
    }

    public func sliderRPM(for fan: FanInfo) -> Double {
        let minBound = Double(fan.minRPM)
        let maxBound = Double(max(fan.minRPM + 1.0, fan.maxRPM))
        let fallback = (activeSelection == .builtin(.auto)) ? fan.currentRPM : fan.targetRPM
        let rawVal = manualRPM[fan.id] ?? ((activeSelection != .builtin(.auto) && fallback <= 1.0) ? 0.0 : max(fan.minRPM, fallback))
        let raw = Double(rawVal)
        guard raw.isFinite else { return minBound }
        if raw <= 1.0 && activeSelection != .builtin(.auto) {
            return 0.0
        }
        return max(minBound, min(raw, maxBound))
    }

    public func toggleLinkedManualControl() {
        isLinkedManualControl.toggle()
        if isLinkedManualControl, let first = fans.first {
            let rpm = manualRPM[first.id] ?? max(first.minRPM, first.currentRPM)
            if rpm <= 1.0 {
                manualRPM[first.id] = 0.0
                for other in fans where other.id != first.id {
                    manualRPM[other.id] = 0.0
                }
            } else {
                let clamped = max(first.minRPM, min(rpm, first.maxRPM))
                manualRPM[first.id] = clamped
                let span = first.maxRPM - first.minRPM
                let pct: Float = (span > 0.0) ? ((clamped - first.minRPM) / span) : 0.0
                for other in fans where other.id != first.id {
                    let otherSpan = max(0.0, other.maxRPM - other.minRPM)
                    manualRPM[other.id] = max(other.minRPM, min(other.minRPM + pct * otherSpan, other.maxRPM))
                }
            }
            if activeSelection == .manualFixed {
                presetManager.saveManualRPM(manualRPM)
                evaluatePresetRules(userInitiated: true)
            }
        }
    }

    private var needsTopEnergyApps: Bool {
        (isPopoverVisible && isPopoverShowingBatteryDetails)
            || (isDashboardVisible && selectedDashboardSection == .batteryPower)
    }

    private var needsAllThermalSensors: Bool {
        (isDashboardVisible && selectedDashboardSection == .sensors) || !isTelemetryActive
    }

    internal var desiredPollInterval: TimeInterval {
        if isAnyUIVisible {
            return 1.5
        }
        if activeSelection != .builtin(.auto) || isSafetyTripped {
            return 3.0
        }
        return 5.0
    }

    private func rescheduleTimerIfNeeded() {
        guard isTelemetryActive, !isScreenSleeping else { return }
        let targetInterval = desiredPollInterval
        guard abs(targetInterval - scheduledInterval) > 0.05 || timer == nil else { return }
        scheduledInterval = targetInterval
        timer?.invalidate()
        let newTimer = Timer(timeInterval: targetInterval, repeats: true) { [weak self] _ in
            self?.telemetryTick()
        }
        if isAnyUIVisible {
            newTimer.tolerance = 0.25
        } else if targetInterval >= 5.0 {
            newTimer.tolerance = 1.0
        } else {
            newTimer.tolerance = 0.5
        }
        RunLoop.main.add(newTimer, forMode: .common)
        timer = newTimer
    }

    public func startTelemetry() {
        stopTelemetry()
        self.isTelemetryActive = true
        self.lastTickTime = Date()
        self.pollTelemetry(forceFull: isAnyUIVisible)

        powerService.startPowerSourceMonitoring { [weak self] in
            DispatchQueue.main.async {
                guard let self, self.isTelemetryActive else { return }
                self.pollTelemetry(forceFull: self.isAnyUIVisible)
            }
        }

        let scheduleBlock: @Sendable () -> Void = { [weak self] in
            guard let self = self, self.isTelemetryActive else { return }
            self.rescheduleTimerIfNeeded()
        }

        if Thread.isMainThread {
            scheduleBlock()
            evaluatePresetRules(userInitiated: false)
        } else {
            DispatchQueue.main.async { [weak self] in
                scheduleBlock()
                self?.evaluatePresetRules(userInitiated: false)
            }
        }
    }

    public func stopTelemetry() {
        if isTelemetryActive {
            persistPowerHistoryIfNeeded(force: true)
        }
        isTelemetryActive = false
        scheduledInterval = 0
        timer?.invalidate()
        timer = nil
    }

    private func setupTerminationObserver() {
        terminationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.handleTermination()
        }

        powerStateObserver = NotificationCenter.default.addObserver(
            forName: .NSProcessInfoPowerStateDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self = self, !self.isSimulatedMode else { return }
            self.batteryState.isLowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
        }

        screenSleepObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.screensDidSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self = self else { return }
            self.isScreenSleeping = true
            self.pauseTelemetryForSleep()
        }

        screenWakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.screensDidWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self = self else { return }
            self.isScreenSleeping = false
            self.resumeTelemetryAfterWake()
        }

        systemSleepObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self = self else { return }
            self.isScreenSleeping = true
            self.pauseTelemetryForSleep()
        }

        systemWakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self = self else { return }
            self.isScreenSleeping = false
            self.resumeTelemetryAfterWake()
        }
    }

    private func pauseTelemetryForSleep() {
        timer?.invalidate()
        timer = nil
        scheduledInterval = 0
        if Thread.isMainThread {
            MainActor.assumeIsolated { displayManager.handleScreenSleep(true) }
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.displayManager.handleScreenSleep(true)
            }
        }
    }

    private func resumeTelemetryAfterWake() {
        if Thread.isMainThread {
            MainActor.assumeIsolated { displayManager.handleScreenSleep(false) }
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.displayManager.handleScreenSleep(false)
            }
        }
        guard isTelemetryActive else { return }
        pollTelemetry(forceFull: isAnyUIVisible)
        rescheduleTimerIfNeeded()
    }

    public func handleTermination() {
        guard !hasHandledTermination else { return }
        hasHandledTermination = true
        stopTelemetry()
        powerService.stopPowerSourceMonitoring()
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                displayManager.cleanupOnTermination()
                trackpadManager.stop()
                awakeManager.cleanupOnTermination()
                cinemaSoundManager.cleanupOnTermination()
                musicManager.shutdown()
            }
        }

        let didOverrideHardwareFans = lastWrittenState.values.contains(where: { $0.mode == .manual })
            || fans.contains(where: { $0.mode == .manual || $0.isForced })

        if isSimulatedMode {
            sim.resetAllToAuto()
            if hardwareFanCount > 0 && didOverrideHardwareFans && writer.canControlHardware {
                writer.restoreAllFansToAutoSynchronously()
            }
        } else {
            if hardwareFanCount > 0 && didOverrideHardwareFans && writer.canControlHardware {
                writer.restoreAllFansToAutoSynchronously()
            }
        }
    }

    private func telemetryTick() {
        let now = Date()
        let dt = now.timeIntervalSince(lastTickTime)
        lastTickTime = now

        if !isSimulatedMode && !isAuthorized && writer.canControlHardware {
            // Pick up external helper installation (e.g. CLI --install-helper) automatically
            self.privilegeStatus = writer.checkPrivilegeStatus()
            self.isAuthorized = true
            self.sudoFallbackConfirmedUnavailable = false
            self.lastErrorMessage = nil
        }

        if isSimulatedMode {
            sim.updatePhysics(deltaTime: dt)
        }

        pollTelemetry()
        evaluatePresetRules(userInitiated: false)
    }

    public func pollTelemetry(forceFull: Bool = false) {
        lastTelemetryPollUptime = ProcessInfo.processInfo.systemUptime
        if isTelemetryActive && !isAnyUIVisible && !forceFull && !isSimulatedMode {
            let now = Date()
            let shouldRecordBackgroundHistory = now.timeIntervalSince(lastBackgroundHistorySampleAt) >= 30.0
            let needsBackgroundThermals = menuBarSettings.showCPUTemp
                || menuBarSettings.showGPUTemp
                || activeSelection != .builtin(.auto)
                || isSafetyTripped
            let needsMenuWatts = menuBarSettings.showPowerWatts
                || (menuBarSettings.showIcon && menuBarSettings.iconStyle == .trioRing && menuBarSettings.trioCenterSlot == .powerWatts)
                || shouldRecordBackgroundHistory

            let snapshot = smc.readSnapshot(
                includeThermalSensors: needsBackgroundThermals,
                onlyPrimaryThermalCategories: true
            )
            let light = powerService.readLightweightMenuBarState(
                needsSystemWatts: needsMenuWatts,
                needsHistoryTelemetry: shouldRecordBackgroundHistory
            )

            self.latestSnapshot = snapshot
            self.latestSnapshotIsSimulated = false

            // Update fans when RPM or displayed percentage shifts so the menu bar ring reacts immediately
            let fansChanged: Bool = {
                guard self.fans.count == snapshot.fans.count else { return true }
                let rpmThreshold: Float = self.menuBarSettings.showRPM ? 15.0 : 25.0
                for (f1, f2) in zip(self.fans, snapshot.fans) {
                    if f1.id != f2.id || f1.mode != f2.mode || f1.isForced != f2.isForced { return true }
                    if abs(f1.targetRPM - f2.targetRPM) >= 1.0 { return true }
                    if abs(f1.currentRPM - f2.currentRPM) >= rpmThreshold { return true }
                    if f1.percentage != f2.percentage { return true }
                }
                return false
            }()
            if fansChanged {
                self.fans = snapshot.fans
            }

            if needsBackgroundThermals {
                let cpuDiff = abs(self.cpuTemperature - snapshot.cpuTemperature)
                let gpuDiff = abs(self.gpuTemperature - snapshot.gpuTemperature)
                let aneDiff = abs(self.aneTemperature - snapshot.aneTemperature)
                if cpuDiff >= 0.5 {
                    self.cpuTemperature = snapshot.cpuTemperature
                }
                if gpuDiff >= 0.5 {
                    self.gpuTemperature = snapshot.gpuTemperature
                }
                if aneDiff >= 0.5 {
                    self.aneTemperature = snapshot.aneTemperature
                }
            }

            if self.batteryState != light.battery {
                self.batteryState = light.battery
            }
            if needsMenuWatts, let newWatts = light.systemWatts {
                let prevWatts = self.powerTelemetry.systemWatts
                let roundedChanged = prevWatts.map { Int(round(max(0, $0))) != Int(round(max(0, newWatts))) } ?? true
                if roundedChanged || abs((prevWatts ?? 0.0) - newWatts) >= 0.3 {
                    self.powerTelemetry.systemWatts = newWatts
                }
            }

            applyPowerSourceAutomationIfNeeded(isConnectedToPower: light.battery.isConnectedToPower)
            evaluateAwakeFloorRulesIfNeeded(battery: light.battery)
            if isAnyUIVisible || activeSelection == .manualFixed {
                syncManualRPM(from: snapshot)
            }
            if shouldRecordBackgroundHistory {
                lastBackgroundHistorySampleAt = now
                if let bgTemp = light.batteryTemperatureCelsius, bgTemp.isFinite, bgTemp > 0 {
                    self.batteryHealth.temperatureCelsius = bgTemp
                }
                if let bgInput = light.adapterInputWatts, bgInput.isFinite {
                    self.powerTelemetry.adapterInputWatts = bgInput
                }
                let bgWatts = light.systemWatts ?? self.powerTelemetry.systemWatts ?? self.powerTelemetry.dischargingWatts ?? 0.0
                let bgInputW = light.adapterInputWatts ?? (light.battery.isConnectedToPower ? (self.powerTelemetry.adapterInputWatts ?? 0.0) : 0.0)
                let bgTempC = light.batteryTemperatureCelsius ?? self.batteryTemperature
                let bgMaxCap = self.batteryHealth.healthPercent
                    ?? self.batteryHealth.maximumCapacityPercent
                    ?? Double(self.batteryHealth.displayMaximumCapacityPercent ?? 100)
                appendPowerHistoryPoint(
                    PowerHistoryPoint(
                        timestamp: now,
                        inputWatts: bgInputW,
                        systemWatts: bgWatts,
                        batteryWatts: self.powerTelemetry.signedBatteryWatts ?? 0.0,
                        displayWatts: self.powerTelemetry.displayWatts ?? 0.0,
                        batteryPercentage: Double(light.battery.percentage),
                        batteryTemperatureCelsius: bgTempC,
                        maximumCapacityPercent: bgMaxCap,
                        isCharging: light.battery.isCharging
                    )
                )
            }

            if needsBackgroundThermals {
                checkSafetyWatchdog()
            }
            return
        }

        let snapshot: TelemetrySnapshot
        let powerBundle: (
            battery: BatteryStateSnapshot,
            power: PowerTelemetrySnapshot,
            health: BatteryHealthSnapshot,
            topApps: [AppEnergyEntry]
        )

        if isSimulatedMode {
            snapshot = sim.readSnapshot()
            powerBundle = sim.readPowerAndBattery()
        } else {
            snapshot = smc.readSnapshot(
                includeThermalSensors: true,
                onlyPrimaryThermalCategories: !needsAllThermalSensors
            )
            powerBundle = powerService.readAll(
                includeSystemProfilerSync: false,
                includeTopApps: needsTopEnergyApps,
                onAsyncUpdate: { [weak self] in
                    self?.refreshAsyncBatteryCache()
                }
            )
        }

        self.latestSnapshot = snapshot
        self.latestSnapshotIsSimulated = isSimulatedMode
        self.fans = snapshot.fans
        if needsAllThermalSensors || self.sensors.isEmpty || isSimulatedMode {
            self.sensors = snapshot.sensors
        }
        self.cpuTemperature = snapshot.cpuTemperature
        self.gpuTemperature = snapshot.gpuTemperature
        self.aneTemperature = snapshot.aneTemperature

        self.batteryState = powerBundle.battery
        self.powerTelemetry = powerBundle.power
        self.batteryHealth = powerBundle.health
        self.topEnergyApps = powerBundle.topApps

        let sysW = powerBundle.power.systemWatts ?? powerBundle.power.dischargingWatts ?? 0.0
        let inW = powerBundle.power.adapterInputWatts ?? 0.0
        let batW = powerBundle.power.signedBatteryWatts ?? 0.0
        let dispW = powerBundle.power.displayWatts ?? 0.0
        let maxCapVal = powerBundle.health.healthPercent
            ?? powerBundle.health.maximumCapacityPercent
            ?? Double(powerBundle.health.displayMaximumCapacityPercent ?? 94)
        if powerBundle.power.systemWatts != nil || powerBundle.power.adapterInputWatts != nil || powerBundle.power.signedBatteryWatts != nil {
            lastBackgroundHistorySampleAt = powerBundle.power.readAt
            appendPowerHistoryPoint(
                PowerHistoryPoint(
                    timestamp: powerBundle.power.readAt,
                    inputWatts: inW,
                    systemWatts: sysW,
                    batteryWatts: batW,
                    displayWatts: dispW,
                    batteryPercentage: Double(powerBundle.battery.percentage),
                    batteryTemperatureCelsius: self.batteryTemperature,
                    maximumCapacityPercent: maxCapVal,
                    isCharging: powerBundle.battery.isCharging
                )
            )
        }

        syncManualRPM(from: snapshot)
        applyPowerSourceAutomationIfNeeded(isConnectedToPower: powerBundle.battery.isConnectedToPower)
        evaluateAwakeFloorRulesIfNeeded(battery: powerBundle.battery)
        checkSafetyWatchdog()
    }

    private func evaluateAwakeFloorRulesIfNeeded(battery: BatteryStateSnapshot) {
        let am = self.awakeManager
        let onBattery = !battery.isConnectedToPower
        let pct = battery.isPresent ? battery.percentage : nil
        let thermal = ProcessInfo.processInfo.thermalState
        Task { @MainActor in
            guard am.isSessionActive else { return }
            await am.evaluateFloorRules(onBattery: onBattery, batteryPercent: pct, thermalState: thermal)
        }
    }

    private func syncManualRPM(from snapshot: TelemetrySnapshot) {
        for fan in snapshot.fans {
            if activeSelection == .manualFixed {
                if let existing = manualRPM[fan.id], existing.isFinite {
                    if existing <= 1.0 {
                        if manualRPM[fan.id] != 0.0 { manualRPM[fan.id] = 0.0 }
                    } else {
                        let clamped = max(fan.minRPM, min(existing, fan.maxRPM))
                        if manualRPM[fan.id] != clamped { manualRPM[fan.id] = clamped }
                    }
                } else {
                    manualRPM[fan.id] = max(fan.minRPM, min(fan.currentRPM, fan.maxRPM))
                }
            } else {
                let eval = presetManager.evaluateTargetRPM(
                    for: fan,
                    snapshot: snapshot,
                    selection: activeSelection
                )
                if eval.mode == .manual && eval.targetRPM <= 1.0 {
                    if manualRPM[fan.id] != 0.0 { manualRPM[fan.id] = 0.0 }
                } else {
                    let syncedVal = (eval.mode == .auto) ? fan.currentRPM : eval.targetRPM
                    let clamped = max(fan.minRPM, min(syncedVal, fan.maxRPM))
                    let existing = manualRPM[fan.id] ?? -1
                    let threshold: Float = isAnyUIVisible ? 1.0 : 25.0
                    if abs(existing - clamped) >= threshold {
                        manualRPM[fan.id] = clamped
                    }
                }
            }
        }
    }

    private func refreshAsyncBatteryCache() {
        guard !isSimulatedMode, isTelemetryActive, isAnyUIVisible else { return }
        let refreshed = powerService.readAll(
            includeSystemProfilerSync: false,
            includeTopApps: false,
            onAsyncUpdate: nil
        )
        self.batteryState = refreshed.battery
        self.powerTelemetry = refreshed.power
        self.batteryHealth = refreshed.health
        self.topEnergyApps = refreshed.topApps
    }

    public func checkSafetyWatchdog() {
        let criticalThreshold = 95.0
        if cpuTemperature >= criticalThreshold {
            let isAuto = (activeSelection == .builtin(.auto))
            let isMaxActive = (activeSelection == .builtin(.max)) && isAuthorized
            let isAllHighSpeed = !fans.isEmpty && fans.allSatisfy { $0.percentage >= 0.85 }
            if !isAuto && !isMaxActive && !isAllHighSpeed {
                self.isSafetyTripped = true
                self.safetyMessage = L("Thermal Watchdog: CPU hit \(String(format: "%.1f", cpuTemperature))°C! Restoring Auto cooling.", "過熱保護觸發：CPU 溫度達 \(String(format: "%.1f", cpuTemperature))°C！已恢復系統自動散熱。")
                selectPreset(.builtin(.auto))
            }
        } else if cpuTemperature < 88.0 && isSafetyTripped {
            self.isSafetyTripped = false
            self.safetyMessage = nil
        }
    }

    public func selectPreset(_ selection: ActivePresetSelection) {
        selectPreset(selection, triggeredByAutomation: false)
    }

    public func selectPreset(_ selection: ActivePresetSelection, triggeredByAutomation: Bool) {
        self.activeSelection = selection
        presetManager.setActiveSelection(selection)
        if selection == .builtin(.auto) {
            self.lastErrorMessage = nil
        }

        // Avoid conflict with Plug-In Auto Mode: if the user explicitly picks a preset or drags the manual slider
        // while Plug-In Auto Mode is enabled, sync the active power source rule (or pause automation on Manual RPM)
        // so the UI never contradicts itself.
        if !triggeredByAutomation && powerAutomation.isEnabled && !isSafetyTripped {
            if selection == .manualFixed {
                var updated = powerAutomation
                updated.isEnabled = false
                self.powerAutomation = updated
                presetManager.savePowerAutomation(updated)
            } else {
                var updated = powerAutomation
                if batteryState.isConnectedToPower {
                    updated.pluggedInSelection = selection
                } else {
                    updated.batterySelection = selection
                }
                self.powerAutomation = updated
                presetManager.savePowerAutomation(updated)
            }
        }

        if selection != .builtin(.auto) && latestSnapshot?.sensors.isEmpty == true && !isSimulatedMode {
            let snap = smc.readSnapshot(includeThermalSensors: true, onlyPrimaryThermalCategories: true)
            self.latestSnapshot = snap
            self.cpuTemperature = snap.cpuTemperature
            self.gpuTemperature = snap.gpuTemperature
            self.aneTemperature = snap.aneTemperature
        }
        evaluatePresetRules(userInitiated: true)
        rescheduleTimerIfNeeded()
    }

    public func setManualRPM(fanIndex: Int, rpm: Float, persist: Bool = true) {
        guard rpm.isFinite else { return }

        if let targetFan = fans.first(where: { $0.id == fanIndex }) {
            let resolved: Float
            if rpm <= 1.0 {
                resolved = 0.0
            } else if rpm < FanSpeedDamping.detentRPM(minRPM: targetFan.minRPM, maxRPM: targetFan.maxRPM) {
                resolved = FanSpeedDamping.resolveTargetRPM(
                    rawRPM: rpm,
                    minRPM: targetFan.minRPM,
                    maxRPM: targetFan.maxRPM,
                    previousRPM: manualRPM[fanIndex]
                )
            } else {
                resolved = max(targetFan.minRPM, min(rpm, targetFan.maxRPM))
            }
            manualRPM[fanIndex] = resolved

            if isLinkedManualControl {
                if resolved <= 1.0 {
                    for other in fans where other.id != fanIndex {
                        manualRPM[other.id] = 0.0
                    }
                } else {
                    let span = targetFan.maxRPM - targetFan.minRPM
                    let normalizedPct: Float = (span > 0.0) ? ((resolved - targetFan.minRPM) / span) : 0.0
                    for other in fans where other.id != fanIndex {
                        let otherSpan = max(0.0, other.maxRPM - other.minRPM)
                        let mapped = other.minRPM + normalizedPct * otherSpan
                        manualRPM[other.id] = max(other.minRPM, min(mapped, other.maxRPM))
                    }
                }
            }
        } else {
            let resolved: Float = (rpm <= 1.0) ? 0.0 : rpm
            manualRPM[fanIndex] = resolved
            if isLinkedManualControl {
                for fan in fans {
                    manualRPM[fan.id] = (resolved <= 1.0) ? 0.0 : max(fan.minRPM, min(resolved, fan.maxRPM))
                }
            }
        }

        if persist {
            throttledHardwareWriteWorkItem?.cancel()
            throttledHardwareWriteWorkItem = nil
            presetManager.saveManualRPM(manualRPM)
            selectPreset(.manualFixed)
        } else {
            if activeSelection != .manualFixed {
                activeSelection = .manualFixed
            }
            scheduleThrottledHardwareUpdate()
        }
    }

    public func persistManualRPM() {
        throttledHardwareWriteWorkItem?.cancel()
        throttledHardwareWriteWorkItem = nil
        presetManager.saveManualRPM(manualRPM)
        selectPreset(.manualFixed)
    }

    private func scheduleThrottledHardwareUpdate() {
        let throttleInterval: TimeInterval = 0.20 // 200ms throttle interval
        let now = Date()
        let elapsed = now.timeIntervalSince(lastThrottledHardwareWriteTime)

        if elapsed >= throttleInterval {
            lastThrottledHardwareWriteTime = now
            throttledHardwareWriteWorkItem?.cancel()
            throttledHardwareWriteWorkItem = nil
            evaluatePresetRules(userInitiated: true)
        } else if throttledHardwareWriteWorkItem == nil {
            let delay = throttleInterval - elapsed
            let item = DispatchWorkItem { [weak self] in
                guard let self = self else { return }
                self.lastThrottledHardwareWriteTime = Date()
                self.throttledHardwareWriteWorkItem = nil
                self.evaluatePresetRules(userInitiated: true)
            }
            throttledHardwareWriteWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
        }
    }

    public func saveCustomPreset(_ preset: CustomCurvePreset) {
        presetManager.savePreset(preset)
        self.customPresets = presetManager.customPresets
        if activeSelection == .custom(preset.id) {
            evaluatePresetRules(userInitiated: true)
        }
    }

    public func deleteCustomPreset(id: UUID) {
        let wasActive = (activeSelection == .custom(id))
        presetManager.deletePreset(id: id)
        self.customPresets = presetManager.customPresets
        self.activeSelection = presetManager.activeSelection
        if wasActive {
            evaluatePresetRules(userInitiated: true)
        }
    }

    public func evaluatePresetRules() {
        evaluatePresetRules(userInitiated: false)
    }

    private func evaluatePresetRules(userInitiated: Bool) {
        let snapshot: TelemetrySnapshot
        if let cached = latestSnapshot, latestSnapshotIsSimulated == isSimulatedMode {
            snapshot = cached
        } else {
            snapshot = isSimulatedMode ? sim.readSnapshot() : smc.readSnapshot()
            latestSnapshot = snapshot
            latestSnapshotIsSimulated = isSimulatedMode
        }

        for fan in fans {
            let fixedTarget = manualRPM[fan.id]
            let evaluation = presetManager.evaluateTargetRPM(
                for: fan,
                snapshot: snapshot,
                fixedManualTarget: fixedTarget,
                selection: activeSelection
            )
            let clampedTarget: Float
            if evaluation.mode == .manual && evaluation.targetRPM <= 1.0 {
                clampedTarget = 0.0
            } else {
                clampedTarget = max(fan.minRPM, min(evaluation.targetRPM, fan.maxRPM))
            }
            if isAnyUIVisible || userInitiated || isSimulatedMode || activeSelection == .manualFixed {
                if activeSelection != .manualFixed {
                    if evaluation.mode == .manual && clampedTarget <= 1.0 {
                        if manualRPM[fan.id] != 0.0 { manualRPM[fan.id] = 0.0 }
                    } else {
                        let syncedVal = (evaluation.mode == .auto) ? fan.currentRPM : clampedTarget
                        let clamped = max(fan.minRPM, min(syncedVal, fan.maxRPM))
                        let existing = manualRPM[fan.id] ?? -1
                        let threshold: Float = (isAnyUIVisible || userInitiated || isSimulatedMode) ? 1.0 : 25.0
                        if abs(existing - clamped) >= threshold {
                            manualRPM[fan.id] = clamped
                        }
                    }
                }
            }

            if isSimulatedMode {
                sim.setFanMode(fanIndex: fan.id, mode: evaluation.mode)
                if evaluation.mode == .manual {
                    sim.setTargetRPM(fanIndex: fan.id, rpm: clampedTarget)
                }
            } else {
                // Zero-permission fast path: when target is Auto and hardware is already Auto, never touch SMC writes
                if evaluation.mode == .auto && fan.mode == .auto && lastWrittenState[fan.id] == nil {
                    pendingFanWrites.removeValue(forKey: fan.id)
                    continue
                }

                // Never spawn helper subprocesses when running in unprivileged read-only mode
                if !isAuthorized {
                    if userInitiated && evaluation.mode == .manual {
                        self.lastErrorMessage = nil
                    }
                    continue
                }

                if inFlightFanWrites.contains(fan.id) {
                    pendingFanWrites[fan.id] = (rpm: clampedTarget, mode: evaluation.mode, minRPM: fan.minRPM)
                    continue
                }

                if let last = lastWrittenState[fan.id], last.mode == evaluation.mode {
                    let settled = Date().timeIntervalSince(last.writtenAt) > 3.0
                    let hardwareMatchesMode = !settled || (fan.mode == evaluation.mode)
                    if evaluation.mode == .auto && hardwareMatchesMode {
                        pendingFanWrites.removeValue(forKey: fan.id)
                        continue
                    } else if evaluation.mode == .manual {
                        let hardwareMatchesTarget = !settled || (fan.mode == .manual && abs(fan.targetRPM - clampedTarget) < 50.0)
                        if abs(last.rpm - clampedTarget) < 15.0 && hardwareMatchesTarget {
                            pendingFanWrites.removeValue(forKey: fan.id)
                            continue
                        }
                    }
                }

                dispatchHardwareWrite(
                    fanId: fan.id,
                    rpm: clampedTarget,
                    mode: evaluation.mode,
                    minRPM: fan.minRPM
                )
            }
        }

        if isSimulatedMode {
            self.fans = sim.readFans()
        }
    }

    private func dispatchHardwareWrite(fanId: Int, rpm: Float, mode: FanMode, minRPM: Float) {
        inFlightFanWrites.insert(fanId)

        let completion: @Sendable (Result<Void, Error>) -> Void = { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.inFlightFanWrites.remove(fanId)

                switch result {
                case .success:
                    self.sudoFallbackConfirmedUnavailable = false
                    if !self.isAuthorized {
                        self.privilegeStatus = self.writer.checkPrivilegeStatus()
                        self.isAuthorized = true
                    }
                    self.lastWrittenState[fanId] = (rpm: mode == .auto ? minRPM : rpm, mode: mode, writtenAt: Date())
                    self.lastErrorMessage = nil
                case .failure(let error):
                    self.pendingFanWrites.removeValue(forKey: fanId)
                    self.handleWriteError(error)
                    return
                }

                guard !self.isSimulatedMode,
                      let pending = self.pendingFanWrites.removeValue(forKey: fanId) else {
                    return
                }

                if let last = self.lastWrittenState[fanId], last.mode == pending.mode {
                    if pending.mode == .auto { return }
                    if abs(last.rpm - pending.rpm) < 5.0 { return }
                }

                self.dispatchHardwareWrite(
                    fanId: fanId,
                    rpm: pending.rpm,
                    mode: pending.mode,
                    minRPM: pending.minRPM
                )
            }
        }

        if mode == .auto {
            writer.setFanMode(index: fanId, mode: .auto, completion: completion)
        } else {
            writer.setFanRPM(index: fanId, rpm: rpm, completion: completion)
        }
    }

    internal func handleWriteError(_ error: Error) {
        if let smcErr = error as? SMCError {
            switch smcErr {
            case .privilegedRequired:
                self.isAuthorized = false
                self.privilegeStatus = .unauthorized
                self.sudoFallbackConfirmedUnavailable = true
                self.lastErrorMessage = nil
            case .authorizationCanceled:
                self.lastErrorMessage = nil
            default:
                self.lastErrorMessage = smcErr.localizedDescription
            }
        } else {
            let str = error.localizedDescription
            if str.contains("password") || str.contains("privilege") {
                self.isAuthorized = false
                self.privilegeStatus = .unauthorized
                self.sudoFallbackConfirmedUnavailable = true
                self.lastErrorMessage = nil
            } else {
                self.lastErrorMessage = str
            }
        }
    }

    public func toggleSimulationMode() {
        let wasRealHardware = !isSimulatedMode
        if wasRealHardware && isAuthorized {
            if hardwareFanCount > 0 && lastWrittenState.values.contains(where: { $0.mode == .manual }) {
                writer.restoreAllFansToAuto { _ in }
            }
        }

        self.isSimulatedMode.toggle()
        if isSimulatedMode {
            self.privilegeStatus = .simulationOnly
            self.isAuthorized = true
            self.lastErrorMessage = nil
        } else {
            self.privilegeStatus = writer.checkPrivilegeStatus()
            self.isAuthorized = writer.canControlHardware
        }

        self.inFlightFanWrites.removeAll()
        self.pendingFanWrites.removeAll()
        self.lastWrittenState.removeAll()
        self.manualRPM.removeAll()
        self.powerHistory.removeAll()
        pollTelemetry()
        evaluatePresetRules(userInitiated: false)
    }

    // MARK: - Power History Recording & Persistence

    private func appendPowerHistoryPoint(_ point: PowerHistoryPoint) {
        powerHistory.append(point)
        let cutoff = point.timestamp.addingTimeInterval(-Self.maxPowerHistoryRetentionSeconds)
        if let firstValidIdx = powerHistory.firstIndex(where: { $0.timestamp >= cutoff }), firstValidIdx > 0 {
            powerHistory.removeFirst(firstValidIdx)
        }
        if powerHistory.count > Self.maxPowerHistoryPoints {
            powerHistory.removeFirst(powerHistory.count - Self.maxPowerHistoryPoints)
        }
        persistPowerHistoryIfNeeded(force: false)
    }

    private static func powerHistoryStorageURL() -> URL? {
        guard let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        return appSupport
            .appendingPathComponent("CoolMac", isDirectory: true)
            .appendingPathComponent("power_history.json")
    }

    private func loadPersistedPowerHistory() {
        guard enablePowerHistoryPersistence, let url = Self.powerHistoryStorageURL() else { return }
        guard let data = try? Data(contentsOf: url) else { return }
        guard let decoded = try? JSONDecoder().decode([PowerHistoryPoint].self, from: data) else { return }
        let cutoff = Date().addingTimeInterval(-Self.maxPowerHistoryRetentionSeconds)
        let valid = decoded
            .filter { $0.timestamp >= cutoff && $0.timestamp <= Date().addingTimeInterval(60) }
            .sorted { $0.timestamp < $1.timestamp }
        if valid.count > Self.maxPowerHistoryPoints {
            self.powerHistory = Array(valid.suffix(Self.maxPowerHistoryPoints))
        } else {
            self.powerHistory = valid
        }
        if let last = self.powerHistory.last {
            self.lastBackgroundHistorySampleAt = last.timestamp
        }
    }

    private func persistPowerHistoryIfNeeded(force: Bool) {
        guard enablePowerHistoryPersistence, !isSimulatedMode, !powerHistory.isEmpty else { return }
        let now = Date()
        if !force && now.timeIntervalSince(lastHistoryPersistAt) < 300.0 { return }
        lastHistoryPersistAt = now
        guard let url = Self.powerHistoryStorageURL() else { return }
        let snapshotToSave = powerHistory
        DispatchQueue.global(qos: .utility).async {
            do {
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                let data = try JSONEncoder().encode(snapshotToSave)
                try data.write(to: url, options: .atomic)
            } catch {
                // Best-effort local cache
            }
        }
    }
}
