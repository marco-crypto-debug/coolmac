import AppKit
import CoreGraphics
import Foundation
import Observation

@MainActor
public protocol DisplayControlBackend: AnyObject {
    var isVirtualDisplaySupported: Bool { get }
    var isScreenLocked: Bool { get }
    func fetchDisplays(
        savedSettings: [String: DisplayPerScreenSettings],
        activeVirtualIDs: Set<CGDirectDisplayID>,
        queryDDC: Bool,
        onDDCUpdate: @escaping @MainActor (CGDirectDisplayID, Int?, Int?, Int?, Bool?, UInt16?) -> Void
    ) -> [ManagedDisplayInfo]
    func onlineDisplayIDs() -> [CGDirectDisplayID]
    func getNativeBrightness(for displayID: CGDirectDisplayID) -> Double?
    func setNativeBrightness(_ brightness: Double, for displayID: CGDirectDisplayID) -> Bool
    func writeDDC(_ vcp: DDCVCPCode, value: UInt16, for displayID: CGDirectDisplayID)
    func applyMode(_ mode: DisplayModeDescriptor, to displayID: CGDirectDisplayID) -> Bool
    func setMirroring(displayID: CGDirectDisplayID, masterID: CGDirectDisplayID?) -> Bool
    func setMainDisplay(_ displayID: CGDirectDisplayID) -> Bool
    func applyGamma(_ settings: DisplayPerScreenSettings, to displayID: CGDirectDisplayID) -> Bool
    func effectiveGammaSettings(_ settings: DisplayPerScreenSettings, for display: ManagedDisplayInfo) -> DisplayPerScreenSettings
    func restoreAllColorTables()
    func gammaTableTopRed(for displayID: CGDirectDisplayID) -> Float?
    func setXDRBoost(enabled: Bool, intensity: Double, for displayID: CGDirectDisplayID)
    func disableAllXDRBoosts()
    func setXDRSleepPaused(_ paused: Bool)
    func enableVirtualDisplay(_ preset: VirtualDisplayPresetConfig) -> CGDirectDisplayID?
    func disableVirtualDisplay(presetID: UUID)
    func disableAllVirtualDisplays()
    func activeVirtualDisplayID(for presetID: UUID) -> CGDirectDisplayID?
    func allActiveVirtualDisplayIDs() -> Set<CGDirectDisplayID>
    func enableHiDPIBridge(
        for physicalID: CGDirectDisplayID,
        width: Int,
        height: Int,
        maxBackingWidth: Int,
        maxBackingHeight: Int,
        refreshRate: Double,
        name: String
    ) -> CGDirectDisplayID?
    func enforceHiDPIBridgeMode(for physicalID: CGDirectDisplayID, width: Int, height: Int, refreshRate: Double) -> Bool
    func disableHiDPIBridge(for physicalID: CGDirectDisplayID)
    func activeHiDPIBridgeID(for physicalID: CGDirectDisplayID) -> CGDirectDisplayID?
}

public extension DisplayControlBackend {
    func enableHiDPIBridge(
        for physicalID: CGDirectDisplayID,
        width: Int,
        height: Int,
        maxBackingWidth: Int,
        maxBackingHeight: Int,
        refreshRate: Double,
        name: String
    ) -> CGDirectDisplayID? {
        nil
    }

    func enforceHiDPIBridgeMode(for physicalID: CGDirectDisplayID, width: Int, height: Int, refreshRate: Double) -> Bool {
        false
    }
    var isScreenLocked: Bool { false }
    func effectiveGammaSettings(_ settings: DisplayPerScreenSettings, for display: ManagedDisplayInfo) -> DisplayPerScreenSettings {
        settings
    }
    func disableHiDPIBridge(for physicalID: CGDirectDisplayID) {}
    func activeHiDPIBridgeID(for physicalID: CGDirectDisplayID) -> CGDirectDisplayID? { nil }
    func onlineDisplayIDs() -> [CGDirectDisplayID] { [] }
    func getNativeBrightness(for displayID: CGDirectDisplayID) -> Double? { nil }
    func gammaTableTopRed(for displayID: CGDirectDisplayID) -> Float? { nil }
}

@MainActor
public final class LiveDisplayControlBackend: DisplayControlBackend {
    private let ddc = DisplayDDCService.shared
    private let modes = DisplayModeService.shared
    private let virtualSvc = VirtualDisplayService.shared
    private let xdrSvc = XDRBrightnessBoostService.shared

    public init() {}

    public var isVirtualDisplaySupported: Bool {
        virtualSvc.isSupported
    }

    public func fetchDisplays(
        savedSettings: [String: DisplayPerScreenSettings],
        activeVirtualIDs: Set<CGDirectDisplayID>,
        queryDDC: Bool,
        onDDCUpdate: @escaping @MainActor (CGDirectDisplayID, Int?, Int?, Int?, Bool?, UInt16?) -> Void
    ) -> [ManagedDisplayInfo] {
        let onlineIDs = modes.onlineDisplayIDs()
        xdrSvc.syncOnlineDisplays(Set(onlineIDs))
        let activeBridgeMap = virtualSvc.allActiveBridgesByPhysicalID()
        let bridgeVirtualIDs = Set(activeBridgeMap.values)
        let externalIDs = onlineIDs.filter {
            CGDisplayIsBuiltin($0) == 0 && !activeVirtualIDs.contains($0) && !bridgeVirtualIDs.contains($0)
        }
        let ddcSupportedIDs = ddc.refreshExternalDDCEndpoints(for: externalIDs)

        var list: [ManagedDisplayInfo] = []
        for id in onlineIDs {
            if bridgeVirtualIDs.contains(id) { continue }
            let isBuiltIn = CGDisplayIsBuiltin(id) != 0
            let isMain = CGDisplayIsMain(id) != 0
            let isVirtual = activeVirtualIDs.contains(id)
            let mirrorRaw = CGDisplayMirrorsDisplay(id)
            let mirrorMaster: CGDirectDisplayID? = (mirrorRaw != kCGNullDirectDisplay && mirrorRaw != id) ? mirrorRaw : nil

            let screen = modes.screen(for: id)
            let stableName = screen?.localizedName
                ?? (isBuiltIn ? "Built-in Display" : (isVirtual ? "Virtual Display" : "External Display \(id)"))
            let name = screen?.localizedName
                ?? (isBuiltIn ? L("Built-in Display", "內建顯示器") : (isVirtual ? L("Virtual Display", "虛擬顯示器") : L("External Display \(id)", "外接顯示器 \(id)")))
            let vendor = CGDisplayVendorNumber(id)
            let model = CGDisplayModelNumber(id)
            let serial = CGDisplaySerialNumber(id)

            let currentMode = modes.currentModeDescriptor(for: id)
            let lw = currentMode?.logicalWidth ?? Int(CGDisplayPixelsWide(id))
            let lh = currentMode?.logicalHeight ?? Int(CGDisplayPixelsHigh(id))
            let pw = currentMode?.pixelWidth ?? Int(CGDisplayPixelsWide(id))
            let ph = currentMode?.pixelHeight ?? Int(CGDisplayPixelsHigh(id))
            let hz = currentMode?.refreshRate ?? 60.0
            let isHiDPI = currentMode?.isHiDPI ?? ((screen?.backingScaleFactor ?? 1.0) > 1.5)
            let scale = screen?.backingScaleFactor ?? (isHiDPI ? 2.0 : 1.0)
            let rotation = Int(CGDisplayRotation(id))

            var bridgedW: Int? = nil
            var bridgedH: Int? = nil
            var bridgedHz: Double? = nil
            if let bridgeID = activeBridgeMap[id], mirrorMaster == bridgeID {
                let bridgeMode = modes.currentModeDescriptor(for: bridgeID)
                bridgedW = bridgeMode?.logicalWidth
                bridgedH = bridgeMode?.logicalHeight
                bridgedHz = bridgeMode?.refreshRate
            }

            let supportsDDC = !isBuiltIn && !isVirtual && ddcSupportedIDs.contains(id)
            let supportsNative = !isVirtual && (isBuiltIn || !supportsDDC) && ddc.supportsNativeBrightness(displayID: id)
            let nativeVal = supportsNative ? ddc.getNativeBrightness(displayID: id) : nil

            let currentEDR = Double(screen?.maximumExtendedDynamicRangeColorComponentValue ?? 1.0)
            let maxEDR = Double(screen?.maximumPotentialExtendedDynamicRangeColorComponentValue ?? 1.0)
            let supportsXDR = maxEDR > 1.05

            let sig = "\(vendor)-\(model)-\(serial)-\(stableName)"
            let saved = savedSettings[sig] ?? DisplayPerScreenSettings()
            let resOptions = modes.allResolutionOptions(for: id)

            let info = ManagedDisplayInfo(
                id: id,
                name: name,
                vendorID: vendor,
                modelID: model,
                serialNumber: serial,
                isBuiltIn: isBuiltIn,
                isMain: isMain,
                isVirtual: isVirtual,
                mirrorMasterID: mirrorMaster,
                logicalWidth: lw,
                logicalHeight: lh,
                pixelWidth: pw,
                pixelHeight: ph,
                refreshRate: hz,
                isHiDPI: isHiDPI,
                backingScaleFactor: scale,
                rotationDegrees: rotation,
                bridgedHiDPIWidth: bridgedW,
                bridgedHiDPIHeight: bridgedH,
                bridgedHiDPIRefreshRate: bridgedHz,
                supportsNativeBrightness: supportsNative,
                supportsDDC: supportsDDC,
                supportsXDRBoost: supportsXDR,
                currentEDRHeadroom: currentEDR,
                maxPotentialEDRHeadroom: maxEDR,
                nativeBrightness: nativeVal,
                softwareBrightness: saved.softwareBrightness,
                colorWarmth: saved.colorWarmth,
                xdrBoostEnabled: supportsXDR ? saved.xdrBoostEnabled : false,
                xdrBoostIntensity: saved.xdrBoostIntensity,
                resolutionOptions: resOptions
            )
            list.append(info)

            if queryDDC && supportsDDC {
                ddc.readDDCSnapshot(for: id) { b, c, v, m, inp in
                    Task { @MainActor in
                        onDDCUpdate(id, b, c, v, m, inp)
                    }
                }
            }
        }
        return list
    }

    public func onlineDisplayIDs() -> [CGDirectDisplayID] {
        modes.onlineDisplayIDs()
    }

    public func getNativeBrightness(for displayID: CGDirectDisplayID) -> Double? {
        ddc.getNativeBrightness(displayID: displayID)
    }

    public func setNativeBrightness(_ brightness: Double, for displayID: CGDirectDisplayID) -> Bool {
        ddc.setNativeBrightness(brightness, for: displayID)
    }

    public func writeDDC(_ vcp: DDCVCPCode, value: UInt16, for displayID: CGDirectDisplayID) {
        switch vcp {
        case .brightness, .contrast, .audioVolume:
            ddc.writeVCPNormalizedPercent(vcp, percent: Int(value), for: displayID)
        case .audioMute, .inputSource:
            ddc.writeVCP(vcp, value: value, for: displayID)
        }
    }

    public func applyMode(_ mode: DisplayModeDescriptor, to displayID: CGDirectDisplayID) -> Bool {
        modes.applyDisplayMode(mode, to: displayID)
    }

    public func setMirroring(displayID: CGDirectDisplayID, masterID: CGDirectDisplayID?) -> Bool {
        modes.setMirroring(displayID: displayID, masterDisplayID: masterID)
    }

    public func setMainDisplay(_ displayID: CGDirectDisplayID) -> Bool {
        modes.setMainDisplay(displayID)
    }

    public var isScreenLocked: Bool {
        Self.querySystemScreenLocked()
    }

    public static func querySystemScreenLocked() -> Bool {
        guard let dict = CGSessionCopyCurrentDictionary() as? [String: Any] else {
            return false
        }
        if let locked = dict["CGSSessionScreenIsLocked"] as? Bool, locked {
            return true
        }
        if let lockedNum = dict["CGSSessionScreenIsLocked"] as? NSNumber, lockedNum.boolValue {
            return true
        }
        if let onConsole = dict["kCGSSessionOnConsoleKey"] as? Bool, !onConsole {
            return true
        }
        if let onConsole = dict["kCGSSessionOnConsoleKey"] as? NSNumber, !onConsole.boolValue {
            return true
        }
        if let loginDone = dict["kCGSessionLoginDoneKey"] as? Bool, !loginDone {
            return true
        }
        if let loginDone = dict["kCGSessionLoginDoneKey"] as? NSNumber, !loginDone.boolValue {
            return true
        }
        return false
    }

    /// Converts linear `NSScreen` EDR headroom (`currentEDRHeadroom`) into the maximum
    /// non-clipping gamma-encoded `CGSetDisplayTransferByTable` scale factor (`γ ≈ 2.2`),
    /// reserving a 10% linear ABL safety margin so light greys, subtle UI backgrounds, and
    /// thin divider lines never clip into pure white even at 100% hardware brightness.
    public static func highlightSafeEDRHeadroom(_ edrHeadroom: Double) -> Double {
        guard edrHeadroom.isFinite, edrHeadroom > 1.0 else { return 1.0 }
        let safeLinearHeadroom = 1.0 + (edrHeadroom - 1.0) * 0.90
        return pow(safeLinearHeadroom, 1.0 / 2.2)
    }

    /// Clamps `xdrBoostGain` in gamma LUTs so it stays within highlight-safe live EDR headroom and
    /// never applies `> 1.0` while sleeping, on the macOS Lock Screen, or before EDR engages.
    public static func resolvedGammaSettings(
        _ settings: DisplayPerScreenSettings,
        isBuiltIn: Bool,
        currentEDRHeadroom: Double,
        maxPotentialEDRHeadroom: Double,
        isScreenLocked: Bool,
        isScreenSleeping: Bool,
        isXDRTriggerActive: Bool
    ) -> DisplayPerScreenSettings {
        guard settings.xdrBoostEnabled else { return settings }

        var stripped = settings
        stripped.xdrBoostEnabled = false

        guard !isScreenSleeping, !isScreenLocked, isXDRTriggerActive, maxPotentialEDRHeadroom > 1.05 else {
            return stripped
        }

        // Apple XDR panels expose a baseline ~1.20 EDR headroom for cursor/UI even when no EDR boost
        // surface has engaged yet; external HDR monitors expose 1.0 until EDR activates.
        let minActiveThreshold = ((isBuiltIn && maxPotentialEDRHeadroom > 1.35) || maxPotentialEDRHeadroom > 2.0) ? 1.22 : 1.05
        guard currentEDRHeadroom > minActiveThreshold else {
            return stripped
        }

        // Convert the user's requested linear brightness multiplier (1.0...2.0) into gamma-encoded
        // LUT space (1.0...1.37) so the LUT stays constant across 0%–90% hardware brightness and
        // only needs a tiny, imperceptible glide near 100% brightness.
        let requestedGammaGain = pow(max(1.0, settings.xdrBoostGain), 1.0 / 2.2)
        let safeCeiling = Self.highlightSafeEDRHeadroom(currentEDRHeadroom)
        let maxSafeGain = max(1.0, min(requestedGammaGain, safeCeiling))
        guard maxSafeGain > 1.01 else {
            return stripped
        }

        var clamped = settings
        clamped.xdrBoostIntensity = max(0.0, min(1.0, maxSafeGain - 1.0))
        return clamped
    }

    public func effectiveGammaSettings(_ settings: DisplayPerScreenSettings, for display: ManagedDisplayInfo) -> DisplayPerScreenSettings {
        let screen = modes.screen(for: display.id)
        let curEDR = Double(screen?.maximumExtendedDynamicRangeColorComponentValue ?? 1.0)
        let maxEDR = Double(screen?.maximumPotentialExtendedDynamicRangeColorComponentValue ?? 1.0)
        let isBuiltIn = CGDisplayIsBuiltin(display.id) != 0
        return Self.resolvedGammaSettings(
            settings,
            isBuiltIn: isBuiltIn,
            currentEDRHeadroom: curEDR,
            maxPotentialEDRHeadroom: maxEDR,
            isScreenLocked: Self.querySystemScreenLocked(),
            isScreenSleeping: xdrSvc.isPaused,
            isXDRTriggerActive: xdrSvc.isBoostActive(for: display.id)
        )
    }

    public func applyGamma(_ settings: DisplayPerScreenSettings, to displayID: CGDirectDisplayID) -> Bool {
        let safeSettings: DisplayPerScreenSettings
        if settings.xdrBoostEnabled {
            let screen = modes.screen(for: displayID)
            let curEDR = Double(screen?.maximumExtendedDynamicRangeColorComponentValue ?? 1.0)
            let maxEDR = Double(screen?.maximumPotentialExtendedDynamicRangeColorComponentValue ?? 1.0)
            let isBuiltIn = CGDisplayIsBuiltin(displayID) != 0
            let minActiveThreshold = ((isBuiltIn && maxEDR > 1.35) || maxEDR > 2.0) ? 1.22 : 1.05
            // Hard safety barrier: NEVER write a > 1.0 gamma LUT when live `curEDR` has collapsed
            // to SDR baseline (<= 1.22 / 1.0), because applying > 1.0 LUT on a 1.0x SDR panel
            // washes out the entire screen to blinding all-white.
            if Self.querySystemScreenLocked() || xdrSvc.isPaused || !xdrSvc.isBoostActive(for: displayID) || maxEDR <= 1.05 || curEDR <= minActiveThreshold {
                var stripped = settings
                stripped.xdrBoostEnabled = false
                safeSettings = stripped
            } else {
                let safeCeiling = Self.highlightSafeEDRHeadroom(min(curEDR, maxEDR))
                var clamped = settings
                let safeGain = max(1.0, min(settings.xdrBoostGain, safeCeiling))
                clamped.xdrBoostIntensity = max(0.0, min(1.0, safeGain - 1.0))
                safeSettings = clamped
            }
        } else {
            safeSettings = settings
        }
        return modes.applyGammaSettings(safeSettings, to: displayID)
    }

    public func restoreAllColorTables() {
        modes.restoreAllColorSyncTables()
    }

    public func gammaTableTopRed(for displayID: CGDirectDisplayID) -> Float? {
        modes.currentGammaTableTopRed(for: displayID)
    }

    public func setXDRBoost(enabled: Bool, intensity: Double, for displayID: CGDirectDisplayID) {
        xdrSvc.setBoost(enabled: enabled, intensity: intensity, for: displayID)
    }

    public func disableAllXDRBoosts() {
        xdrSvc.disableAll()
    }

    public func setXDRSleepPaused(_ paused: Bool) {
        if !paused {
            ddc.invalidateEndpointCache()
        }
        xdrSvc.setSleepPaused(paused)
    }

    public func enableVirtualDisplay(_ preset: VirtualDisplayPresetConfig) -> CGDirectDisplayID? {
        virtualSvc.createOrUpdateVirtualDisplay(for: preset)
    }

    public func disableVirtualDisplay(presetID: UUID) {
        virtualSvc.removeVirtualDisplay(for: presetID)
    }

    public func disableAllVirtualDisplays() {
        virtualSvc.removeAllVirtualDisplays()
    }

    public func activeVirtualDisplayID(for presetID: UUID) -> CGDirectDisplayID? {
        virtualSvc.activeDisplayID(for: presetID)
    }

    public func allActiveVirtualDisplayIDs() -> Set<CGDirectDisplayID> {
        virtualSvc.allActiveDisplayIDs()
    }

    public func enableHiDPIBridge(
        for physicalID: CGDirectDisplayID,
        width: Int,
        height: Int,
        maxBackingWidth: Int,
        maxBackingHeight: Int,
        refreshRate: Double,
        name: String
    ) -> CGDirectDisplayID? {
        virtualSvc.enableOrUpdateHiDPIBridge(
            for: physicalID,
            logicalWidth: width,
            logicalHeight: height,
            maxBackingWidth: maxBackingWidth,
            maxBackingHeight: maxBackingHeight,
            refreshRate: refreshRate,
            name: name
        )
    }

    public func enforceHiDPIBridgeMode(for physicalID: CGDirectDisplayID, width: Int, height: Int, refreshRate: Double) -> Bool {
        virtualSvc.ensureHiDPIBridgeMode(for: physicalID, width: width, height: height, refreshRate: refreshRate)
    }

    public func disableHiDPIBridge(for physicalID: CGDirectDisplayID) {
        virtualSvc.removeHiDPIBridge(for: physicalID)
    }

    public func activeHiDPIBridgeID(for physicalID: CGDirectDisplayID) -> CGDirectDisplayID? {
        virtualSvc.activeBridgeDisplayID(for: physicalID)
    }
}

@MainActor
@Observable
public final class DisplayControlManager {
    public static let shared = DisplayControlManager()

    public var displays: [ManagedDisplayInfo] = []
    public var selectedDisplayID: CGDirectDisplayID? = nil
    public var virtualPresets: [VirtualDisplayPresetConfig] = []
    public var isRefreshing: Bool = false
    public var lastStatusMessage: String? = nil

    private var perScreenSettings: [String: DisplayPerScreenSettings] = [:]
    private var ddcWriteGeneration: [String: Int] = [:]
    private var appliedColorOnDiscoveryKeys: Set<String> = []
    private var latchedXDRGainCap: [CGDirectDisplayID: Double] = [:]
    private var engagedXDRGain: [CGDirectDisplayID: Double] = [:]
    private var lastAppliedLUTGain: [CGDirectDisplayID: Double] = [:]
    private var gammaReadbackClampedToUnity: Set<CGDirectDisplayID> = []
    private var preLockNativeBrightness: [CGDirectDisplayID: (original: Double, appliedGain: Double, didBoost: Bool)] = [:]
    private var lutRampTimer: Timer?
    private var colorWatchdogTimer: Timer?
    private var isScreenSleeping = false
    public private(set) var isScreenLocked = false
    private var xdrWakeGeneration: Int = 0
    private var pendingXDRWorkItems: [DispatchWorkItem] = []
    private var screenParamsDebounceItem: DispatchWorkItem?
    private var lastScreenParamsChangeTime: CFAbsoluteTime = 0
    public var screenParametersDebounceInterval: TimeInterval = 0.25
    private let userDefaults: UserDefaults
    private let settingsKey = "com.coolmac.displaySettings.v1"
    private let virtualPresetsKey = "com.coolmac.virtualDisplayPresets.v1"
    private let backend: DisplayControlBackend
    private var screenParamsObserver: NSObjectProtocol?
    private var screenLockedObserver: NSObjectProtocol?
    private var screenUnlockedObserver: NSObjectProtocol?
    private var sessionResignObserver: NSObjectProtocol?
    private var sessionBecomeActiveObserver: NSObjectProtocol?
    private var screenSleepObserver: NSObjectProtocol?
    private var screenWakeObserver: NSObjectProtocol?
    private var systemSleepObserver: NSObjectProtocol?
    private var systemWakeObserver: NSObjectProtocol?
    private var hasCleanedUp = false

    public var isVirtualDisplaySupported: Bool {
        backend.isVirtualDisplaySupported
    }

    public var selectedDisplay: ManagedDisplayInfo? {
        if let id = selectedDisplayID, let found = displays.first(where: { $0.id == id }) {
            return found
        }
        return displays.first
    }

    public init(
        backend: DisplayControlBackend? = nil,
        userDefaults: UserDefaults = .standard,
        observeSystemNotifications: Bool = true,
        autoLoadDisplays: Bool = true
    ) {
        self.backend = backend ?? LiveDisplayControlBackend()
        self.userDefaults = userDefaults
        self.isScreenLocked = self.backend.isScreenLocked
        loadPersistedState()
        if observeSystemNotifications {
            screenParamsObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.handleScreenParametersChanged()
                }
            }

            let dnc = DistributedNotificationCenter.default()
            screenLockedObserver = dnc.addObserver(
                forName: NSNotification.Name("com.apple.screenIsLocked"),
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.handleScreenLock(true)
                }
            }
            screenUnlockedObserver = dnc.addObserver(
                forName: NSNotification.Name("com.apple.screenIsUnlocked"),
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.handleScreenLock(false)
                }
            }

            let wsCenter = NSWorkspace.shared.notificationCenter
            sessionResignObserver = wsCenter.addObserver(
                forName: NSWorkspace.sessionDidResignActiveNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.handleScreenLock(true)
                }
            }
            sessionBecomeActiveObserver = wsCenter.addObserver(
                forName: NSWorkspace.sessionDidBecomeActiveNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    guard let self else { return }
                    self.handleScreenLock(self.backend.isScreenLocked)
                }
            }
            screenSleepObserver = wsCenter.addObserver(
                forName: NSWorkspace.screensDidSleepNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.handleScreenSleep(true)
                }
            }
            systemSleepObserver = wsCenter.addObserver(
                forName: NSWorkspace.willSleepNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.handleScreenSleep(true)
                }
            }
            screenWakeObserver = wsCenter.addObserver(
                forName: NSWorkspace.screensDidWakeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.handleScreenSleep(false)
                }
            }
            systemWakeObserver = wsCenter.addObserver(
                forName: NSWorkspace.didWakeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.handleScreenSleep(false)
                }
            }
        }
        if isScreenLocked {
            self.backend.setXDRSleepPaused(true)
        }
        if autoLoadDisplays {
            refreshDisplays(queryDDC: false)
        }
    }

    private func loadPersistedState() {
        if let data = userDefaults.data(forKey: settingsKey),
           let decoded = try? JSONDecoder().decode([String: DisplayPerScreenSettings].self, from: data) {
            perScreenSettings = decoded
        }
        if let vData = userDefaults.data(forKey: virtualPresetsKey),
           let decodedPresets = try? JSONDecoder().decode([VirtualDisplayPresetConfig].self, from: vData),
           !decodedPresets.isEmpty {
            // Reset runtime enabled flags on cold start so stale phantom displays aren't claimed active
            virtualPresets = decodedPresets.map { preset in
                var copy = preset
                copy.isEnabled = false
                return copy
            }
        } else {
            virtualPresets = VirtualDisplayPresetConfig.defaultPresets()
        }
    }

    private func persistPerScreenSettings() {
        if let data = try? JSONEncoder().encode(perScreenSettings) {
            userDefaults.set(data, forKey: settingsKey)
        }
    }

    private func persistVirtualPresets() {
        if let data = try? JSONEncoder().encode(virtualPresets) {
            userDefaults.set(data, forKey: virtualPresetsKey)
        }
    }

    @MainActor
    private final class SyncDDCBuffer {
        var didFinishFetch = false
        var updates: [(CGDirectDisplayID, Int?, Int?, Int?, Bool?, UInt16?)] = []
    }

    private func generationKey(displayID: CGDirectDisplayID, vcp: DDCVCPCode) -> String {
        "\(displayID)-\(vcp.rawValue)"
    }

    private func bumpDDCGeneration(displayID: CGDirectDisplayID, vcp: DDCVCPCode) {
        let key = generationKey(displayID: displayID, vcp: vcp)
        ddcWriteGeneration[key, default: 0] &+= 1
    }

    /// Handles `didChangeScreenParametersNotification`: restores immediately only if macOS wiped
    /// an engaged XDR LUT back to 1.0, while debouncing full display refresh and headroom checks
    /// until the brightness-key burst settles (preventing mid-ramp gamma chasing and flashing).
    public func handleScreenParametersChanged() {
        guard !hasCleanedUp else { return }
        lastScreenParamsChangeTime = CFAbsoluteTimeGetCurrent()
        XDRBrightnessBoostService.shared.noteScreenParametersActivity()

        if !isScreenSleeping && !isScreenLocked && !backend.isScreenLocked {
            let lutWasWiped = displays.contains { d in
                guard d.xdrBoostEnabled, d.supportsXDRBoost,
                      !gammaReadbackClampedToUnity.contains(d.id),
                      let engaged = engagedXDRGain[d.id], engaged > 1.05,
                      let actualTopRed = backend.gammaTableTopRed(for: d.id) else {
                    return false
                }
                return actualTopRed <= 1.02
            }
            if lutWasWiped {
                reapplyActiveColorAndXDR(onlyIfDrifted: true)
            }
        }

        screenParamsDebounceItem?.cancel()
        let performDebouncedUpdate: @MainActor () -> Void = { [weak self] in
            guard let self, !self.hasCleanedUp else { return }
            self.screenParamsDebounceItem = nil
            let liveIDs = self.backend.onlineDisplayIDs()
            let topologyChanged = !liveIDs.isEmpty && Set(liveIDs) != Set(self.displays.map(\.id))
            if topologyChanged || self.displays.isEmpty {
                self.refreshDisplays(queryDDC: false, onlyReapplyIfDrifted: true)
            } else {
                // Fast path for brightness keys: skip heavy IOKit DDC & CGDisplayCopyAllDisplayModes
                // enumeration on the main thread so brightness keys feel as smooth as native macOS.
                self.reapplyActiveColorAndXDR(onlyIfDrifted: true, animateTransition: true, allowBurstHold: false)
            }
        }
        let delay = max(0.0, screenParametersDebounceInterval)
        if delay <= 0.001 {
            performDebouncedUpdate()
            return
        }

        let item = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                guard self != nil else { return }
                performDebouncedUpdate()
            }
        }
        screenParamsDebounceItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    private var isScreenParametersBurstActive: Bool {
        let quietWindow = max(0.35, screenParametersDebounceInterval + 0.15)
        return lastScreenParamsChangeTime > 0
            && (CFAbsoluteTimeGetCurrent() - lastScreenParamsChangeTime) < quietWindow
    }

    public func refreshDisplays(queryDDC: Bool = true, onlyReapplyIfDrifted: Bool = false) {
        isRefreshing = true
        let previousByID = Dictionary(uniqueKeysWithValues: displays.map { ($0.id, $0) })
        let activeVirtualIDs = backend.allActiveVirtualDisplayIDs()
        let snapshotGenerations = ddcWriteGeneration

        let buffer = SyncDDCBuffer()

        var updated = backend.fetchDisplays(
            savedSettings: perScreenSettings,
            activeVirtualIDs: activeVirtualIDs,
            queryDDC: queryDDC
        ) { [weak self] id, b, c, v, m, inp in
            if !buffer.didFinishFetch {
                buffer.updates.append((id, b, c, v, m, inp))
                return
            }
            guard let self else { return }
            self.applyDDCUpdate(
                id: id,
                brightness: b,
                contrast: c,
                volume: v,
                muted: m,
                input: inp,
                snapshotGenerations: snapshotGenerations
            )
        }

        // Preserve previously fetched DDC metrics and human-readable names (NSScreen omits mirror slaves)
        for i in updated.indices {
            if let prev = previousByID[updated[i].id] {
                if updated[i].mirrorMasterID != nil,
                   updated[i].name.hasPrefix("External Display "),
                   !prev.name.hasPrefix("External Display ") {
                    updated[i].name = prev.name
                }
                if updated[i].ddcBrightness == nil { updated[i].ddcBrightness = prev.ddcBrightness }
                if updated[i].ddcContrast == nil { updated[i].ddcContrast = prev.ddcContrast }
                if updated[i].ddcVolume == nil { updated[i].ddcVolume = prev.ddcVolume }
                if !queryDDC { updated[i].ddcMuted = prev.ddcMuted }
                if updated[i].ddcInputSource == nil { updated[i].ddcInputSource = prev.ddcInputSource }
            }
        }

        displays = updated
        buffer.didFinishFetch = true
        for item in buffer.updates {
            applyDDCUpdate(
                id: item.0,
                brightness: item.1,
                contrast: item.2,
                volume: item.3,
                muted: item.4,
                input: item.5,
                snapshotGenerations: snapshotGenerations
            )
        }

        // Prune disconnected screens and re-assert active XDR/gamma adjustments across screen parameter changes
        // (macOS ColorSync frequently resets CGSetDisplayTransferByTable on display reconfiguration or launch)
        let currentKeys = Set(displays.map(\.persistenceKey))
        appliedColorOnDiscoveryKeys = appliedColorOnDiscoveryKeys.intersection(currentKeys)

        if !hasCleanedUp {
            reapplyActiveColorAndXDR(onlyIfDrifted: onlyReapplyIfDrifted)
        }
        updateColorWatchdog()

        // Reconcile virtual mirror source metadata with live CoreGraphics mirror state
        var presetsChanged = false
        for i in virtualPresets.indices {
            if let sourceID = virtualPresets[i].mirrorSourceDisplayID {
                let virtID = backend.activeVirtualDisplayID(for: virtualPresets[i].id)
                let stillMirrored = virtID != nil && displays.contains(where: { $0.id == sourceID && $0.mirrorMasterID == virtID })
                if !virtualPresets[i].isEnabled || !stillMirrored {
                    virtualPresets[i].mirrorSourceDisplayID = nil
                    presetsChanged = true
                }
            }
        }
        if presetsChanged {
            persistVirtualPresets()
        }

        if let sel = selectedDisplayID, displays.contains(where: { $0.id == sel }) {
            // Keep existing selection
        } else {
            selectedDisplayID = displays.first?.id
        }
        isRefreshing = false
    }

    private func applyDDCUpdate(
        id: CGDirectDisplayID,
        brightness: Int?,
        contrast: Int?,
        volume: Int?,
        muted: Bool?,
        input: UInt16?,
        snapshotGenerations: [String: Int]
    ) {
        guard let idx = displays.firstIndex(where: { $0.id == id }) else { return }
        if let brightness,
           ddcWriteGeneration[generationKey(displayID: id, vcp: .brightness)] == snapshotGenerations[generationKey(displayID: id, vcp: .brightness)] {
            displays[idx].ddcBrightness = max(0, min(100, brightness))
        }
        if let contrast,
           ddcWriteGeneration[generationKey(displayID: id, vcp: .contrast)] == snapshotGenerations[generationKey(displayID: id, vcp: .contrast)] {
            displays[idx].ddcContrast = max(0, min(100, contrast))
        }
        if let volume,
           ddcWriteGeneration[generationKey(displayID: id, vcp: .audioVolume)] == snapshotGenerations[generationKey(displayID: id, vcp: .audioVolume)] {
            displays[idx].ddcVolume = max(0, min(100, volume))
        }
        if let muted,
           ddcWriteGeneration[generationKey(displayID: id, vcp: .audioMute)] == snapshotGenerations[generationKey(displayID: id, vcp: .audioMute)] {
            displays[idx].ddcMuted = muted
        }
        if let input,
           ddcWriteGeneration[generationKey(displayID: id, vcp: .inputSource)] == snapshotGenerations[generationKey(displayID: id, vcp: .inputSource)] {
            displays[idx].ddcInputSource = input
        }
    }

    public func setNativeBrightness(_ value: Double, for displayID: CGDirectDisplayID) {
        let clamped = max(0.0, min(1.0, value.isFinite ? value : 0.5))
        preLockNativeBrightness.removeValue(forKey: displayID)
        if let idx = displays.firstIndex(where: { $0.id == displayID }) {
            displays[idx].nativeBrightness = clamped
        }
        _ = backend.setNativeBrightness(clamped, for: displayID)
    }

    public func setDDCBrightness(_ value: Int, for displayID: CGDirectDisplayID) {
        let clamped = max(0, min(100, value))
        bumpDDCGeneration(displayID: displayID, vcp: .brightness)
        if let idx = displays.firstIndex(where: { $0.id == displayID }) {
            displays[idx].ddcBrightness = clamped
        }
        backend.writeDDC(.brightness, value: UInt16(clamped), for: displayID)
    }

    public func setDDCContrast(_ value: Int, for displayID: CGDirectDisplayID) {
        let clamped = max(0, min(100, value))
        bumpDDCGeneration(displayID: displayID, vcp: .contrast)
        if let idx = displays.firstIndex(where: { $0.id == displayID }) {
            displays[idx].ddcContrast = clamped
        }
        backend.writeDDC(.contrast, value: UInt16(clamped), for: displayID)
    }

    public func setDDCVolume(_ value: Int, for displayID: CGDirectDisplayID) {
        let clamped = max(0, min(100, value))
        bumpDDCGeneration(displayID: displayID, vcp: .audioVolume)
        if let idx = displays.firstIndex(where: { $0.id == displayID }) {
            displays[idx].ddcVolume = clamped
            if clamped > 0 { displays[idx].ddcMuted = false }
        }
        backend.writeDDC(.audioVolume, value: UInt16(clamped), for: displayID)
    }

    public func toggleDDCMute(for displayID: CGDirectDisplayID) {
        guard let idx = displays.firstIndex(where: { $0.id == displayID }) else { return }
        let nextMuted = !displays[idx].ddcMuted
        bumpDDCGeneration(displayID: displayID, vcp: .audioMute)
        displays[idx].ddcMuted = nextMuted
        backend.writeDDC(.audioMute, value: nextMuted ? 1 : 2, for: displayID)
    }

    public func setDDCInputSource(_ source: DisplayInputSource, for displayID: CGDirectDisplayID) {
        bumpDDCGeneration(displayID: displayID, vcp: .inputSource)
        if let idx = displays.firstIndex(where: { $0.id == displayID }) {
            displays[idx].ddcInputSource = source.rawValue
        }
        backend.writeDDC(.inputSource, value: source.rawValue, for: displayID)
    }

    public func setSoftwareBrightness(_ value: Double, for displayID: CGDirectDisplayID) {
        let clamped = max(0.25, min(1.0, value.isFinite ? value : 1.0))
        guard let idx = displays.firstIndex(where: { $0.id == displayID }) else { return }
        displays[idx].softwareBrightness = clamped
        applyAndSaveColorState(at: idx)
    }

    public func setColorWarmth(_ value: Double, for displayID: CGDirectDisplayID) {
        let clamped = max(0.0, min(1.0, value.isFinite ? value : 0.0))
        guard let idx = displays.firstIndex(where: { $0.id == displayID }) else { return }
        displays[idx].colorWarmth = clamped
        applyAndSaveColorState(at: idx)
    }

    public func setXDRBoost(enabled: Bool, intensity: Double? = nil, for displayID: CGDirectDisplayID) {
        guard let idx = displays.firstIndex(where: { $0.id == displayID }) else { return }
        guard displays[idx].supportsXDRBoost else { return }
        latchedXDRGainCap.removeValue(forKey: displayID)
        engagedXDRGain.removeValue(forKey: displayID)
        displays[idx].xdrBoostEnabled = enabled
        if let intensity {
            displays[idx].xdrBoostIntensity = max(0.0, min(1.0, intensity.isFinite ? intensity : 0.85))
        }
        let targetIntensity = displays[idx].xdrBoostIntensity
        if enabled {
            if !isScreenSleeping && !isScreenLocked && !backend.isScreenLocked {
                backend.setXDRBoost(enabled: true, intensity: targetIntensity, for: displayID)
                scheduleXDRFollowUpReapply()
            }
        } else {
            restorePreLockNativeBrightness(for: displayID)
            backend.setXDRBoost(enabled: false, intensity: targetIntensity, for: displayID)
        }
        applyAndSaveColorState(at: idx)
    }

    public func resetColorAdjustments(for displayID: CGDirectDisplayID) {
        guard let idx = displays.firstIndex(where: { $0.id == displayID }) else { return }
        latchedXDRGainCap.removeValue(forKey: displayID)
        engagedXDRGain.removeValue(forKey: displayID)
        restorePreLockNativeBrightness(for: displayID)
        displays[idx].softwareBrightness = 1.0
        displays[idx].colorWarmth = 0.0
        displays[idx].xdrBoostEnabled = false
        backend.setXDRBoost(enabled: false, intensity: displays[idx].xdrBoostIntensity, for: displayID)
        applyAndSaveColorState(at: idx)
        if displays.allSatisfy({ $0.softwareBrightness >= 0.999 && $0.colorWarmth <= 0.001 && !$0.xdrBoostEnabled }) {
            cancelPendingXDRFollowUps()
            backend.restoreAllColorTables()
        }
    }

    private func applyLatchedXDRCap(
        _ effective: DisplayPerScreenSettings,
        rawSettings: DisplayPerScreenSettings,
        for displayID: CGDirectDisplayID,
        allowBurstHold: Bool = true
    ) -> DisplayPerScreenSettings {
        guard rawSettings.xdrBoostEnabled else {
            engagedXDRGain.removeValue(forKey: displayID)
            return effective
        }

        // Hold engaged gamma gain ONLY during an active brightness-key burst (< 0.4s).
        // If live EDR headroom has genuinely collapsed (<= 1.22) outside a brightness-key burst
        // (e.g., Auto-Brightness, thermal ABL, fullscreen app, or Space switch), immediately release
        // engagedXDRGain and drop LUT to 1.0 so the screen NEVER washes out to all-white.
        if !effective.xdrBoostEnabled {
            if allowBurstHold && isScreenParametersBurstActive, let steadyGain = engagedXDRGain[displayID], steadyGain > 1.01 {
                var held = effective
                held.xdrBoostEnabled = true
                held.xdrBoostIntensity = max(0.0, min(1.0, steadyGain - 1.0))
                return held
            }
            engagedXDRGain.removeValue(forKey: displayID)
            return effective
        }

        // When live EDR headroom clamps the boost below what was requested (e.g., at max hardware
        // SDR brightness where maxEDR shrinks to ~1.6x), latch that lower ceiling so pressing
        // Brightness Down does not raise the gamma LUT back up and flash back to brightest.
        if effective.xdrBoostGain + 0.01 < rawSettings.xdrBoostGain {
            let existingCap = latchedXDRGainCap[displayID] ?? effective.xdrBoostGain
            latchedXDRGainCap[displayID] = min(existingCap, effective.xdrBoostGain)
        }

        var result = effective
        if let cap = latchedXDRGainCap[displayID], result.xdrBoostGain > cap + 0.001 {
            result.xdrBoostIntensity = max(0.0, min(1.0, cap - 1.0))
        }
        engagedXDRGain[displayID] = result.xdrBoostGain
        return result
    }

    private func resolvedEffectiveSettings(for display: ManagedDisplayInfo, rawSettings: DisplayPerScreenSettings, allowBurstHold: Bool = true) -> DisplayPerScreenSettings {
        if isScreenSleeping || isScreenLocked || backend.isScreenLocked {
            engagedXDRGain.removeValue(forKey: display.id)
            var nonXDR = rawSettings
            nonXDR.xdrBoostEnabled = false
            return nonXDR
        }
        let live = backend.effectiveGammaSettings(rawSettings, for: display)
        return applyLatchedXDRCap(live, rawSettings: rawSettings, for: display.id, allowBurstHold: allowBurstHold)
    }

    private func allDisplaysEffectivelyNeutral() -> Bool {
        displays.allSatisfy { d in
            let raw = DisplayPerScreenSettings(
                softwareBrightness: d.softwareBrightness,
                colorWarmth: d.colorWarmth,
                xdrBoostEnabled: d.xdrBoostEnabled,
                xdrBoostIntensity: d.xdrBoostIntensity
            )
            return resolvedEffectiveSettings(for: d, rawSettings: raw).isColorTableNeutral
        }
    }

    private func allDisplaysRawNeutral() -> Bool {
        displays.allSatisfy { d in
            DisplayPerScreenSettings(
                softwareBrightness: d.softwareBrightness,
                colorWarmth: d.colorWarmth,
                xdrBoostEnabled: d.xdrBoostEnabled,
                xdrBoostIntensity: d.xdrBoostIntensity
            ).isColorTableNeutral
        }
    }

    private func applyAndSaveColorState(at idx: Int) {
        let display = displays[idx]
        let settings = DisplayPerScreenSettings(
            softwareBrightness: display.softwareBrightness,
            colorWarmth: display.colorWarmth,
            xdrBoostEnabled: display.xdrBoostEnabled,
            xdrBoostIntensity: display.xdrBoostIntensity
        )
        perScreenSettings[display.persistenceKey] = settings
        persistPerScreenSettings()

        if allDisplaysRawNeutral() {
            appliedColorOnDiscoveryKeys.remove(display.persistenceKey)
            lastAppliedLUTGain.removeAll()
            backend.restoreAllColorTables()
        } else {
            let effective = resolvedEffectiveSettings(for: display, rawSettings: settings)
            if applyGammaAndTrackReadback(effective, to: display.id) {
                appliedColorOnDiscoveryKeys.insert(display.persistenceKey)
            }
        }
        updateColorWatchdog()
    }

    @discardableResult
    public func applyResolutionMode(_ mode: DisplayModeDescriptor, to displayID: CGDirectDisplayID) -> Bool {
        if let display = displays.first(where: { $0.id == displayID }), display.isUsingHiDPIBridge {
            _ = backend.setMirroring(displayID: displayID, masterID: nil)
            backend.disableHiDPIBridge(for: displayID)
        }
        let ok = backend.applyMode(mode, to: displayID)
        if ok {
            let hidpiTag = mode.isHiDPI ? " (HiDPI)" : ""
            lastStatusMessage = L("Switched display to \(mode.resolutionLabel) @ \(mode.refreshRateLabel)\(hidpiTag)", "已將顯示器切換至 \(mode.resolutionLabel) @ \(mode.refreshRateLabel)\(hidpiTag)")
            refreshDisplays(queryDDC: false)
        } else {
            lastStatusMessage = L("Could not switch display mode to \(mode.resolutionLabel)", "無法將顯示模式切換至 \(mode.resolutionLabel)")
        }
        return ok
    }

    @discardableResult
    public func setHiDPIBridgeResolution(
        width: Int,
        height: Int,
        refreshRate: Double? = nil,
        for physicalID: CGDirectDisplayID
    ) -> Bool {
        guard let display = displays.first(where: { $0.id == physicalID }),
              !display.isBuiltIn,
              !display.isVirtual else {
            return false
        }

        let maxNativeHz = display.resolutionOptions.flatMap(\.modes).map(\.refreshRate).max() ?? 0.0
        let targetHz: Double = {
            if let refreshRate, refreshRate.isFinite, refreshRate > 24.0 {
                return refreshRate
            }
            if display.isUsingHiDPIBridge {
                return display.effectiveRefreshRate
            }
            if display.mirrorMasterID != nil {
                return max(display.refreshRate, maxNativeHz)
            }
            return display.refreshRate > 24.0 ? display.refreshRate : maxNativeHz
        }()
        let safeHz = max(24.0, min(240.0, targetHz > 24.0 ? targetHz : 60.0))

        let bridgeOpts = display.recommendedHiDPIBridgeOptions
        let maxBackingW = max(width * 2, bridgeOpts.map(\.backingWidth).max() ?? (width * 2))
        let maxBackingH = max(height * 2, bridgeOpts.map(\.backingHeight).max() ?? (height * 2))

        let previousBridgeID = backend.activeHiDPIBridgeID(for: physicalID)
        guard let bridgeID = backend.enableHiDPIBridge(
            for: physicalID,
            width: width,
            height: height,
            maxBackingWidth: maxBackingW,
            maxBackingHeight: maxBackingH,
            refreshRate: safeHz,
            name: display.name
        ) else {
            lastStatusMessage = L("Could not enable HiDPI mode on \(display.name)", "無法在 \(display.name) 上啟用 HiDPI 模式")
            return false
        }

        let alreadyMirroredToBridge = (previousBridgeID == bridgeID && display.mirrorMasterID == bridgeID)
        let mirrorOK = alreadyMirroredToBridge || backend.setMirroring(displayID: physicalID, masterID: bridgeID)
        if mirrorOK {
            _ = backend.enforceHiDPIBridgeMode(for: physicalID, width: width, height: height, refreshRate: safeHz)
            lastStatusMessage = L("Switched \(display.name) to \(width) × \(height) @ \(Int(round(safeHz))) Hz (HiDPI)", "已將 \(display.name) 切換至 \(width) × \(height) @ \(Int(round(safeHz))) Hz (HiDPI)")
            refreshDisplays(queryDDC: false)
        } else {
            backend.disableHiDPIBridge(for: physicalID)
            lastStatusMessage = L("Could not mirror \(display.name) onto HiDPI bridge", "無法將 \(display.name) 鏡像至 HiDPI 橋接顯示器")
            refreshDisplays(queryDDC: false)
        }
        return mirrorOK
    }

    @discardableResult
    public func restoreNativeResolution(for displayID: CGDirectDisplayID) -> Bool {
        guard let display = displays.first(where: { $0.id == displayID }) else { return false }
        if display.isUsingHiDPIBridge || display.mirrorMasterID != nil {
            _ = backend.setMirroring(displayID: displayID, masterID: nil)
            backend.disableHiDPIBridge(for: displayID)
        }
        guard let topOption = display.resolutionOptions.first else {
            refreshDisplays(queryDDC: false)
            return true
        }
        return setResolutionOption(topOption, for: displayID)
    }

    @discardableResult
    public func setResolutionOption(_ option: DisplayResolutionOption, for displayID: CGDirectDisplayID) -> Bool {
        guard !option.modes.isEmpty else { return false }
        let currentHz = displays.first(where: { $0.id == displayID })?.effectiveRefreshRate ?? 60.0
        let chosenMode = option.modes.first(where: { abs($0.refreshRate - currentHz) < 0.6 })
            ?? option.modes.min(by: { abs($0.refreshRate - currentHz) < abs($1.refreshRate - currentHz) })
            ?? option.modes[0]
        return applyResolutionMode(chosenMode, to: displayID)
    }

    @discardableResult
    public func setRefreshRate(_ hz: Double, for displayID: CGDirectDisplayID) -> Bool {
        guard let display = displays.first(where: { $0.id == displayID }) else { return false }
        if display.isUsingHiDPIBridge,
           let w = display.bridgedHiDPIWidth,
           let h = display.bridgedHiDPIHeight {
            return setHiDPIBridgeResolution(width: w, height: h, refreshRate: hz, for: displayID)
        }
        let matchingOption = display.resolutionOptions.first(where: {
            $0.logicalWidth == display.logicalWidth
                && $0.logicalHeight == display.logicalHeight
                && $0.isHiDPI == display.isHiDPI
        }) ?? display.resolutionOptions.first(where: {
            $0.logicalWidth == display.logicalWidth && $0.logicalHeight == display.logicalHeight
        })
        guard let option = matchingOption, !option.modes.isEmpty else { return false }
        let chosenMode = option.modes.first(where: { abs($0.refreshRate - hz) < 0.6 })
            ?? option.modes.min(by: { abs($0.refreshRate - hz) < abs($1.refreshRate - hz) })
            ?? option.modes[0]
        return applyResolutionMode(chosenMode, to: displayID)
    }

    public func availableRefreshModes(for display: ManagedDisplayInfo) -> [DisplayModeDescriptor] {
        let matchingOption: DisplayResolutionOption?
        if display.isUsingHiDPIBridge {
            matchingOption = display.resolutionOptions.first
        } else {
            matchingOption = display.resolutionOptions.first(where: {
                $0.logicalWidth == display.logicalWidth
                    && $0.logicalHeight == display.logicalHeight
                    && $0.isHiDPI == display.isHiDPI
            }) ?? display.resolutionOptions.first(where: {
                $0.logicalWidth == display.logicalWidth && $0.logicalHeight == display.logicalHeight
            })
        }
        guard let option = matchingOption else { return [] }
        var seenHz = Set<Int>()
        return option.modes.filter { mode in
            let rounded = Int(round(mode.refreshRate))
            return seenHz.insert(rounded).inserted
        }
    }

    @discardableResult
    public func setMainDisplay(_ displayID: CGDirectDisplayID) -> Bool {
        let ok = backend.setMainDisplay(displayID)
        if ok {
            lastStatusMessage = L("Updated primary main display", "已更新主顯示器")
            refreshDisplays(queryDDC: false)
        } else {
            lastStatusMessage = L("Could not set primary main display", "無法設定主顯示器")
        }
        return ok
    }

    @discardableResult
    public func setMirroring(displayID: CGDirectDisplayID, masterID: CGDirectDisplayID?) -> Bool {
        let ok = backend.setMirroring(displayID: displayID, masterID: masterID)
        if ok {
            if masterID == nil {
                backend.disableHiDPIBridge(for: displayID)
                var changed = false
                for i in virtualPresets.indices where virtualPresets[i].mirrorSourceDisplayID == displayID {
                    virtualPresets[i].mirrorSourceDisplayID = nil
                    changed = true
                }
                if changed { persistVirtualPresets() }
            }
            lastStatusMessage = masterID == nil ? L("Extended display desktop", "已切換為延伸顯示器桌面") : L("Enabled display mirroring", "已啟用顯示器鏡像")
            refreshDisplays(queryDDC: false)
        } else {
            lastStatusMessage = L("Could not update display mirroring configuration", "無法更新顯示器鏡像設定")
        }
        return ok
    }

    // MARK: - Virtual & Dummy Displays (BetterDisplay / BetterDummy)

    public func activeVirtualDisplayID(for presetID: UUID) -> CGDirectDisplayID? {
        backend.activeVirtualDisplayID(for: presetID)
    }

    @discardableResult
    public func toggleVirtualDisplay(_ presetID: UUID) -> Bool {
        guard let idx = virtualPresets.firstIndex(where: { $0.id == presetID }) else { return false }
        let nextEnabled = !virtualPresets[idx].isEnabled
        if nextEnabled {
            guard let createdID = backend.enableVirtualDisplay(virtualPresets[idx]) else {
                lastStatusMessage = L("Virtual display creation is unavailable on this system", "此系統不支援建立虛擬顯示器")
                return false
            }
            virtualPresets[idx].isEnabled = true
            persistVirtualPresets()
            refreshDisplays(queryDDC: false)
            selectedDisplayID = createdID
            lastStatusMessage = L("Connected virtual display “\(virtualPresets[idx].name)”", "已連接虛擬顯示器「\(virtualPresets[idx].name)」")
            return true
        } else {
            backend.disableVirtualDisplay(presetID: presetID)
            virtualPresets[idx].isEnabled = false
            virtualPresets[idx].mirrorSourceDisplayID = nil
            persistVirtualPresets()
            refreshDisplays(queryDDC: false)
            lastStatusMessage = L("Disconnected virtual display “\(virtualPresets[idx].name)”", "已中斷虛擬顯示器「\(virtualPresets[idx].name)」")
            return true
        }
    }

    @discardableResult
    public func mirrorPhysicalDisplayToVirtual(physicalID: CGDirectDisplayID, virtualPresetID: UUID) -> Bool {
        guard let idx = virtualPresets.firstIndex(where: { $0.id == virtualPresetID }) else { return false }

        // Match the physical display's active refresh rate (or max supported rate if currently throttled by a mirror)
        let physicalDisplay = displays.first(where: { $0.id == physicalID })
        let maxPhysicalHz = physicalDisplay?.resolutionOptions
            .flatMap(\.modes)
            .map(\.refreshRate)
            .max() ?? 0.0
        let activePhysicalHz = physicalDisplay?.refreshRate ?? 0.0
        let matchedHz: Double = {
            if let physicalDisplay, physicalDisplay.mirrorMasterID != nil {
                return max(activePhysicalHz, maxPhysicalHz)
            }
            return activePhysicalHz > 24.0 ? activePhysicalHz : maxPhysicalHz
        }()
        let needsRefreshRateUpdate = matchedHz > 24.0 && abs(virtualPresets[idx].refreshRate - matchedHz) > 0.5
        if needsRefreshRateUpdate {
            virtualPresets[idx].refreshRate = matchedHz
        }

        var didCreateVirtual = false
        let virtualDisplayID: CGDirectDisplayID
        if let existingID = backend.activeVirtualDisplayID(for: virtualPresetID) {
            let existingHz = displays.first(where: { $0.id == existingID })?.refreshRate ?? virtualPresets[idx].refreshRate
            if matchedHz > 24.0 && abs(existingHz - matchedHz) > 0.5 {
                if let recreatedID = backend.enableVirtualDisplay(virtualPresets[idx]) {
                    virtualDisplayID = recreatedID
                    virtualPresets[idx].isEnabled = true
                    didCreateVirtual = true
                } else {
                    virtualDisplayID = existingID
                }
            } else {
                virtualDisplayID = existingID
                if !virtualPresets[idx].isEnabled {
                    virtualPresets[idx].isEnabled = true
                    didCreateVirtual = true
                }
            }
        } else if let createdID = backend.enableVirtualDisplay(virtualPresets[idx]) {
            virtualPresets[idx].isEnabled = true
            virtualDisplayID = createdID
            didCreateVirtual = true
        } else {
            lastStatusMessage = L("Virtual display creation is unavailable on this system", "此系統不支援建立虛擬顯示器")
            return false
        }

        // Mirror the physical display onto the virtual HiDPI display so macOS renders crisp HiDPI scaling on the physical monitor
        let ok = backend.setMirroring(displayID: physicalID, masterID: virtualDisplayID)
        if ok {
            virtualPresets[idx].mirrorSourceDisplayID = physicalID
            persistVirtualPresets()
            refreshDisplays(queryDDC: false)
            if matchedHz > 24.0,
               let virtualInfo = displays.first(where: { $0.id == virtualDisplayID }),
               abs(virtualInfo.refreshRate - matchedHz) > 0.5 {
                let targetW = virtualPresets[idx].width
                let targetH = virtualPresets[idx].height
                let bestMode = virtualInfo.resolutionOptions
                    .first(where: { $0.logicalWidth == targetW && $0.logicalHeight == targetH && $0.isHiDPI == virtualPresets[idx].hiDPI })?
                    .modes
                    .first(where: { abs($0.refreshRate - matchedHz) < 0.6 })
                    ?? virtualInfo.resolutionOptions
                    .filter { $0.isHiDPI == virtualPresets[idx].hiDPI }
                    .flatMap(\.modes)
                    .first(where: { abs($0.refreshRate - matchedHz) < 0.6 })
                    ?? virtualInfo.resolutionOptions
                    .flatMap(\.modes)
                    .first(where: { abs($0.refreshRate - matchedHz) < 0.6 })
                if let bestMode {
                    _ = backend.applyMode(bestMode, to: virtualDisplayID)
                    refreshDisplays(queryDDC: false)
                }
            }
            let activeHzText = matchedHz > 24.0 ? " @ \(Int(round(matchedHz))) Hz" : ""
            lastStatusMessage = L("Mirrored physical monitor onto virtual HiDPI screen\(activeHzText)", "已將實體顯示器鏡像至虛擬 HiDPI 螢幕\(activeHzText)")
        } else {
            if didCreateVirtual {
                persistVirtualPresets()
                refreshDisplays(queryDDC: false)
                lastStatusMessage = L("Connected virtual display “\(virtualPresets[idx].name)”, but mirroring failed", "已連接虛擬顯示器「\(virtualPresets[idx].name)」，但鏡像失敗")
            } else {
                lastStatusMessage = L("Could not update display mirroring configuration", "無法更新顯示器鏡像設定")
            }
        }
        return ok
    }

    public func addCustomVirtualDisplay(name: String, width: Int, height: Int, hiDPI: Bool, refreshRate: Double = 60.0) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let config = VirtualDisplayPresetConfig(
            name: trimmed.isEmpty ? L("Virtual \(width)×\(height)", "虛擬 \(width)×\(height)") : trimmed,
            width: width,
            height: height,
            refreshRate: refreshRate,
            hiDPI: hiDPI,
            isEnabled: false,
            isBuiltin: false
        )
        virtualPresets.append(config)
        persistVirtualPresets()
    }

    public func setVirtualDisplayRefreshRate(_ refreshRate: Double, for presetID: UUID) {
        guard let idx = virtualPresets.firstIndex(where: { $0.id == presetID }) else { return }
        let clampedHz = max(24.0, min(240.0, refreshRate.isFinite ? refreshRate : 60.0))
        guard abs(virtualPresets[idx].refreshRate - clampedHz) > 0.5 else { return }
        virtualPresets[idx].refreshRate = clampedHz
        persistVirtualPresets()
        if virtualPresets[idx].isEnabled {
            let previousID = backend.activeVirtualDisplayID(for: presetID)
            let previousMirrorSource = virtualPresets[idx].mirrorSourceDisplayID
            if let activeID = backend.enableVirtualDisplay(virtualPresets[idx]) {
                if let sourceID = previousMirrorSource {
                    let alreadyMirrored = (activeID == previousID)
                        && (displays.first(where: { $0.id == sourceID })?.mirrorMasterID == activeID)
                    if !alreadyMirrored {
                        _ = backend.setMirroring(displayID: sourceID, masterID: activeID)
                    }
                }
                refreshDisplays(queryDDC: false)
                lastStatusMessage = L("Updated “\(virtualPresets[idx].name)” to \(Int(round(clampedHz))) Hz", "已將「\(virtualPresets[idx].name)」更新為 \(Int(round(clampedHz))) Hz")
            }
        }
    }

    public func deleteCustomVirtualDisplay(_ presetID: UUID) {
        guard let idx = virtualPresets.firstIndex(where: { $0.id == presetID }),
              !virtualPresets[idx].isBuiltin else { return }
        if virtualPresets[idx].isEnabled {
            backend.disableVirtualDisplay(presetID: presetID)
        }
        virtualPresets.remove(at: idx)
        persistVirtualPresets()
        refreshDisplays(queryDDC: false)
    }

    // MARK: - Lifecycle & Sleep Handling

    private func cancelPendingXDRFollowUps() {
        xdrWakeGeneration &+= 1
        for item in pendingXDRWorkItems {
            item.cancel()
        }
        pendingXDRWorkItems.removeAll()
    }

    private func scheduleXDRFollowUpReapply() {
        guard !hasCleanedUp, !isScreenSleeping, !isScreenLocked else { return }
        guard displays.contains(where: { $0.xdrBoostEnabled && $0.supportsXDRBoost }) else { return }
        cancelPendingXDRFollowUps()
        let gen = xdrWakeGeneration
        for delay in [0.15, 0.40, 0.90, 1.60, 2.40] {
            let item = DispatchWorkItem { [weak self] in
                Task { @MainActor [weak self] in
                    guard let self,
                          self.xdrWakeGeneration == gen,
                          !self.hasCleanedUp,
                          !self.isScreenSleeping,
                          !self.isScreenLocked,
                          !self.isScreenParametersBurstActive else { return }
                    self.reapplyActiveColorAndXDR(onlyIfDrifted: true)
                }
            }
            pendingXDRWorkItems.append(item)
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
        }
    }

    private func ensureSuspendedGammaClean(forceIfConfiguredXDR: Bool = false) {
        let needsCleanup = displays.contains { d in
            if let actualTopRed = backend.gammaTableTopRed(for: d.id), actualTopRed > 1.02 {
                return true
            }
            return forceIfConfiguredXDR && d.xdrBoostEnabled
        }
        guard needsCleanup else { return }

        let allNeutralWithoutXDR = displays.allSatisfy { d in
            DisplayPerScreenSettings(
                softwareBrightness: d.softwareBrightness,
                colorWarmth: d.colorWarmth,
                xdrBoostEnabled: false,
                xdrBoostIntensity: d.xdrBoostIntensity
            ).isColorTableNeutral
        }
        if allNeutralWithoutXDR {
            backend.restoreAllColorTables()
        } else {
            for display in displays {
                let nonXDR = DisplayPerScreenSettings(
                    softwareBrightness: display.softwareBrightness,
                    colorWarmth: display.colorWarmth,
                    xdrBoostEnabled: false,
                    xdrBoostIntensity: display.xdrBoostIntensity
                )
                let topRed = backend.gammaTableTopRed(for: display.id)
                let hasBoostedLUT = (topRed ?? 1.0) > 1.02
                if display.xdrBoostEnabled || hasBoostedLUT {
                    _ = backend.applyGamma(nonXDR, to: display.id)
                }
            }
        }
    }

    /// Computes the native SDR backlight level (`0.0...1.0`) that best matches the perceived
    /// luminance of `(unlockedNativeBrightness, xdrBoostGain)` on the macOS Lock Screen (where
    /// `loginwindow` suspends user-space EDR surfaces and caps headroom at 1.0x).
    public static func lockScreenMatchedNativeBrightness(
        unlockedNativeBrightness: Double,
        xdrBoostGain: Double
    ) -> Double {
        let clampedNative = max(0.0, min(1.0, unlockedNativeBrightness.isFinite ? unlockedNativeBrightness : 0.5))
        let clampedGain = max(1.0, min(2.0, xdrBoostGain.isFinite ? xdrBoostGain : 1.0))
        guard clampedGain > 1.01, clampedNative > 0.001 else { return clampedNative }
        return min(1.0, clampedNative * pow(clampedGain, 1.0 / 2.2))
    }

    private func capturePreLockNativeBrightnessIfNeeded() {
        for display in displays where display.xdrBoostEnabled && display.supportsXDRBoost && display.supportsNativeBrightness {
            if preLockNativeBrightness[display.id] != nil { continue }
            guard let currentNative = backend.getNativeBrightness(for: display.id) ?? display.nativeBrightness else {
                continue
            }
            let gain = engagedXDRGain[display.id] ?? (1.0 + display.xdrBoostIntensity)
            guard gain > 1.01 else { continue }
            preLockNativeBrightness[display.id] = (original: currentNative, appliedGain: gain, didBoost: false)
        }
    }

    private func applyLockScreenBrightnessCompensation() {
        capturePreLockNativeBrightnessIfNeeded()
        for (displayID, entry) in preLockNativeBrightness where !entry.didBoost {
            let target = Self.lockScreenMatchedNativeBrightness(
                unlockedNativeBrightness: entry.original,
                xdrBoostGain: entry.appliedGain
            )
            if target > entry.original + 0.005 {
                if backend.setNativeBrightness(target, for: displayID) {
                    if let idx = displays.firstIndex(where: { $0.id == displayID }) {
                        displays[idx].nativeBrightness = target
                    }
                    preLockNativeBrightness[displayID] = (original: entry.original, appliedGain: entry.appliedGain, didBoost: true)
                }
            }
        }
    }

    private func restorePreLockNativeBrightness(for displayID: CGDirectDisplayID) {
        guard let saved = preLockNativeBrightness.removeValue(forKey: displayID), saved.didBoost else {
            return
        }
        _ = backend.setNativeBrightness(saved.original, for: displayID)
        if let idx = displays.firstIndex(where: { $0.id == displayID }) {
            displays[idx].nativeBrightness = saved.original
        }
    }

    private func restoreAllPreLockNativeBrightness() {
        for displayID in Array(preLockNativeBrightness.keys) {
            restorePreLockNativeBrightness(for: displayID)
        }
    }

    private func cancelLUTRamp() {
        lutRampTimer?.invalidate()
        lutRampTimer = nil
    }

    @discardableResult
    private func applyGammaAndTrackReadback(
        _ effective: DisplayPerScreenSettings,
        to displayID: CGDirectDisplayID,
        animateTransition: Bool = false
    ) -> Bool {
        let targetGain = effective.softwareBrightness * effective.xdrBoostGain
        if animateTransition,
           effective.xdrBoostEnabled,
           let startGain = lastAppliedLUTGain[displayID],
           startGain > 1.02,
           abs(startGain - targetGain) > 0.03 {
            cancelLUTRamp()
            let steps = 6
            var currentStep = 0
            let baseBrightness = max(0.25, effective.softwareBrightness)
            let startXDR = startGain / baseBrightness
            let endXDR = effective.xdrBoostGain
            let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, !self.hasCleanedUp, !self.isScreenSleeping, !self.isScreenLocked else {
                        self?.cancelLUTRamp()
                        return
                    }
                    currentStep += 1
                    let frac = min(1.0, Double(currentStep) / Double(steps))
                    let eased = frac * (2.0 - frac)
                    let interpXDR = startXDR + (endXDR - startXDR) * eased
                    var stepSettings = effective
                    stepSettings.xdrBoostIntensity = max(0.0, min(1.0, interpXDR - 1.0))
                    if self.backend.applyGamma(stepSettings, to: displayID) {
                        self.lastAppliedLUTGain[displayID] = stepSettings.softwareBrightness * stepSettings.xdrBoostGain
                    }
                    if currentStep >= steps {
                        self.cancelLUTRamp()
                    }
                }
            }
            RunLoop.main.add(timer, forMode: .common)
            lutRampTimer = timer
            return true
        }

        cancelLUTRamp()
        let ok = backend.applyGamma(effective, to: displayID)
        guard ok else { return false }
        lastAppliedLUTGain[displayID] = targetGain
        if effective.xdrBoostEnabled && effective.xdrBoostGain > 1.05,
           let readback = backend.gammaTableTopRed(for: displayID) {
            if readback <= 1.02 {
                // macOS clamped CGGetDisplayTransferByTable read-back to 1.0; do not treat
                // subsequent 1.0 read-backs as LUT drift or rewrite the table every 2 seconds.
                gammaReadbackClampedToUnity.insert(displayID)
            } else if readback > 1.05 {
                gammaReadbackClampedToUnity.remove(displayID)
            }
        }
        return true
    }

    private func suspendXDRForSleepOrLock() {
        cancelLUTRamp()
        cancelPendingXDRFollowUps()
        latchedXDRGainCap.removeAll()
        engagedXDRGain.removeAll()
        lastAppliedLUTGain.removeAll()
        backend.setXDRSleepPaused(true)
        ensureSuspendedGammaClean(forceIfConfiguredXDR: true)
    }

    private func resumeXDRFromSleepOrLock() {
        guard !hasCleanedUp, !isScreenSleeping, !isScreenLocked else { return }
        backend.setXDRSleepPaused(false)
        updateColorWatchdog()
        reapplyActiveColorAndXDR()
        scheduleXDRFollowUpReapply()
    }

    private func reapplyActiveColorAndXDR(onlyIfDrifted: Bool = false, animateTransition: Bool = false, allowBurstHold: Bool = true) {
        guard !hasCleanedUp else { return }
        let liveLocked = backend.isScreenLocked
        if liveLocked != isScreenLocked {
            isScreenLocked = liveLocked
            if liveLocked {
                if !isScreenSleeping {
                    applyLockScreenBrightnessCompensation()
                } else {
                    capturePreLockNativeBrightnessIfNeeded()
                }
                suspendXDRForSleepOrLock()
            } else if !isScreenSleeping {
                backend.setXDRSleepPaused(false)
                scheduleXDRFollowUpReapply()
            }
        }
        guard !isScreenSleeping else { return }

        if isScreenLocked {
            // While on the Lock Screen, never apply XDR > 1.0 gain, clear any residual > 1.0 LUTs,
            // and keep non-XDR dimming/warmth if active.
            let allNonXDRNeutral = displays.allSatisfy { d in
                DisplayPerScreenSettings(
                    softwareBrightness: d.softwareBrightness,
                    colorWarmth: d.colorWarmth,
                    xdrBoostEnabled: false,
                    xdrBoostIntensity: d.xdrBoostIntensity
                ).isColorTableNeutral
            }
            if allNonXDRNeutral {
                let needsRestore = displays.contains { d in
                    if let actualTopRed = backend.gammaTableTopRed(for: d.id) {
                        return actualTopRed > 1.02
                    }
                    return !onlyIfDrifted && d.xdrBoostEnabled
                }
                if needsRestore {
                    backend.restoreAllColorTables()
                }
                return
            }

            for display in displays {
                let nonXDR = DisplayPerScreenSettings(
                    softwareBrightness: display.softwareBrightness,
                    colorWarmth: display.colorWarmth,
                    xdrBoostEnabled: false,
                    xdrBoostIntensity: display.xdrBoostIntensity
                )
                let actualTopRed = backend.gammaTableTopRed(for: display.id)
                if nonXDR.isColorTableNeutral {
                    let fallbackBoost = (!onlyIfDrifted && display.xdrBoostEnabled) ? Float(1.5) : Float(1.0)
                    if (actualTopRed ?? fallbackBoost) > 1.02 {
                        _ = backend.applyGamma(nonXDR, to: display.id)
                    }
                    continue
                }
                if onlyIfDrifted, let actualTopRed {
                    if abs(actualTopRed - Float(nonXDR.softwareBrightness)) <= 0.04 {
                        continue
                    }
                }
                _ = backend.applyGamma(nonXDR, to: display.id)
            }
            return
        }

        for display in displays {
            let settings = DisplayPerScreenSettings(
                softwareBrightness: display.softwareBrightness,
                colorWarmth: display.colorWarmth,
                xdrBoostEnabled: display.xdrBoostEnabled,
                xdrBoostIntensity: display.xdrBoostIntensity
            )
            if !display.xdrBoostEnabled {
                restorePreLockNativeBrightness(for: display.id)
            }
            guard !settings.isColorTableNeutral else { continue }

            if display.xdrBoostEnabled && display.supportsXDRBoost {
                backend.setXDRBoost(enabled: true, intensity: display.xdrBoostIntensity, for: display.id)
            }

            let effective = resolvedEffectiveSettings(for: display, rawSettings: settings, allowBurstHold: allowBurstHold)
            let firstApply = appliedColorOnDiscoveryKeys.insert(display.persistenceKey).inserted
            if onlyIfDrifted && !firstApply {
                let expectedTopRed = Float(effective.softwareBrightness * effective.xdrBoostGain)
                if gammaReadbackClampedToUnity.contains(display.id) {
                    if let lastGain = lastAppliedLUTGain[display.id],
                       abs(Float(lastGain) - expectedTopRed) <= 0.04 {
                        if effective.xdrBoostEnabled {
                            restorePreLockNativeBrightness(for: display.id)
                        }
                        continue
                    }
                } else if let actualTopRed = backend.gammaTableTopRed(for: display.id) {
                    if abs(actualTopRed - expectedTopRed) <= 0.04 {
                        if effective.xdrBoostEnabled {
                            restorePreLockNativeBrightness(for: display.id)
                        }
                        continue
                    }
                } else {
                    continue
                }
            }

            // Avoid global CGDisplayRestoreColorSyncSettings() while XDR Boost is actively enabled,
            // since a global ColorSync reset flashes the screen dim during transient EDR dips.
            if effective.isColorTableNeutral && allDisplaysRawNeutral() {
                lastAppliedLUTGain.removeAll()
                backend.restoreAllColorTables()
            } else {
                let applied = applyGammaAndTrackReadback(effective, to: display.id, animateTransition: animateTransition)
                if applied && effective.xdrBoostEnabled {
                    restorePreLockNativeBrightness(for: display.id)
                }
            }
        }
    }

    private func updateColorWatchdog() {
        let hasActiveAdjustments = !hasCleanedUp && !isScreenSleeping && displays.contains {
            !DisplayPerScreenSettings(
                softwareBrightness: $0.softwareBrightness,
                colorWarmth: $0.colorWarmth,
                xdrBoostEnabled: $0.xdrBoostEnabled,
                xdrBoostIntensity: $0.xdrBoostIntensity
            ).isColorTableNeutral
        }
        guard hasActiveAdjustments else {
            colorWatchdogTimer?.invalidate()
            colorWatchdogTimer = nil
            return
        }
        if colorWatchdogTimer != nil {
            return
        }
        let timer = Timer(timeInterval: 2.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let liveLocked = self.backend.isScreenLocked
                if self.isScreenLocked != liveLocked {
                    self.handleScreenLock(liveLocked)
                } else if !self.isScreenParametersBurstActive {
                    self.reapplyActiveColorAndXDR(onlyIfDrifted: true)
                }
            }
        }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        colorWatchdogTimer = timer
    }

    public func handleScreenLock(_ locked: Bool) {
        guard isScreenLocked != locked else { return }
        isScreenLocked = locked
        if locked {
            if !isScreenSleeping {
                applyLockScreenBrightnessCompensation()
            } else {
                capturePreLockNativeBrightnessIfNeeded()
            }
            suspendXDRForSleepOrLock()
            updateColorWatchdog()
        } else if !isScreenSleeping {
            resumeXDRFromSleepOrLock()
        }
    }

    public func handleScreenSleep(_ sleeping: Bool) {
        let wasSleeping = isScreenSleeping
        isScreenSleeping = sleeping
        if sleeping {
            if !wasSleeping {
                capturePreLockNativeBrightnessIfNeeded()
                suspendXDRForSleepOrLock()
                updateColorWatchdog()
            } else {
                ensureSuspendedGammaClean()
            }
        } else {
            let lockedNow = backend.isScreenLocked
            if lockedNow {
                let lockChanged = !isScreenLocked
                isScreenLocked = true
                applyLockScreenBrightnessCompensation()
                if wasSleeping || lockChanged {
                    suspendXDRForSleepOrLock()
                } else {
                    ensureSuspendedGammaClean()
                }
                updateColorWatchdog()
            } else if wasSleeping || isScreenLocked {
                isScreenLocked = false
                resumeXDRFromSleepOrLock()
            } else {
                reapplyActiveColorAndXDR(onlyIfDrifted: true)
            }
        }
    }

    public func cleanupOnTermination() {
        guard !hasCleanedUp else { return }
        hasCleanedUp = true
        screenParamsDebounceItem?.cancel()
        screenParamsDebounceItem = nil
        cancelLUTRamp()
        restoreAllPreLockNativeBrightness()
        latchedXDRGainCap.removeAll()
        engagedXDRGain.removeAll()
        lastAppliedLUTGain.removeAll()
        gammaReadbackClampedToUnity.removeAll()
        cancelPendingXDRFollowUps()
        colorWatchdogTimer?.invalidate()
        colorWatchdogTimer = nil
        if let obs = screenParamsObserver {
            NotificationCenter.default.removeObserver(obs)
            screenParamsObserver = nil
        }
        let dnc = DistributedNotificationCenter.default()
        if let obs = screenLockedObserver {
            dnc.removeObserver(obs)
            screenLockedObserver = nil
        }
        if let obs = screenUnlockedObserver {
            dnc.removeObserver(obs)
            screenUnlockedObserver = nil
        }
        let wsCenter = NSWorkspace.shared.notificationCenter
        if let obs = sessionResignObserver {
            wsCenter.removeObserver(obs)
            sessionResignObserver = nil
        }
        if let obs = sessionBecomeActiveObserver {
            wsCenter.removeObserver(obs)
            sessionBecomeActiveObserver = nil
        }
        if let obs = screenSleepObserver {
            wsCenter.removeObserver(obs)
            screenSleepObserver = nil
        }
        if let obs = screenWakeObserver {
            wsCenter.removeObserver(obs)
            screenWakeObserver = nil
        }
        if let obs = systemSleepObserver {
            wsCenter.removeObserver(obs)
            systemSleepObserver = nil
        }
        if let obs = systemWakeObserver {
            wsCenter.removeObserver(obs)
            systemWakeObserver = nil
        }
        backend.disableAllXDRBoosts()
        backend.restoreAllColorTables()
        backend.disableAllVirtualDisplays()
    }
}
