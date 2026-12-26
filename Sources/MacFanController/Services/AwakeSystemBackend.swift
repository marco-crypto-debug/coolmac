import AppKit
import AudioToolbox
import CoreAudio
import CoreGraphics
import Darwin
import Foundation
import IOKit
import IOKit.graphics
import IOKit.pwr_mgt
import ObjectiveC.runtime

public protocol AwakeSystemBackend: Sendable {
    func acquireSystemAwakeAssertion(reason: String) -> UInt32?
    func releaseAssertion(_ id: UInt32)
    func acquireDisplayAwakeAssertion(reason: String) -> UInt32?

    func setClosedLidSleepDisabled(_ disabled: Bool) async -> Result<Void, Error>
    func setClosedLidSleepDisabledSynchronously(_ disabled: Bool) -> Bool
    func readClosedLidSleepDisabled() -> Bool?

    func setLowPowerMode(_ enabled: Bool) async -> Result<Void, Error>
    func readLowPowerMode() -> Bool?

    func currentLidState() -> AwakeLidState
    func startObservingLid(onChange: @escaping @Sendable (AwakeLidState) -> Void)
    func stopObservingLid()

    func getBuiltinDisplayBrightness() -> Float?
    func setBuiltinDisplayBrightness(_ value: Float) -> Bool
    func requestDisplaySleep()
    func wakeDisplay()

    func getKeyboardBrightness() -> Float?
    func setKeyboardBrightness(_ value: Float) -> Bool

    func muteDefaultAudioOutput() -> SavedAudioMuteEntry?
    func restoreAudioOutput(_ entry: SavedAudioMuteEntry) -> Bool

    func lockScreenImmediately() -> Bool
    func sleepSystemNow() -> Bool
}

@objc protocol AwakeKeyboardBrightnessClientBridge: NSObjectProtocol {
    @objc(copyKeyboardBacklightIDs) func copyKeyboardBacklightIDs() -> NSArray?
    @objc(isKeyboardBuiltIn:) func isKeyboardBuiltIn(_ id: UInt64) -> Bool
    @objc(brightnessForKeyboard:) func brightness(forKeyboard id: UInt64) -> Float
    @objc(setBrightness:forKeyboard:) func setBrightness(_ value: Float, forKeyboard id: UInt64) -> Bool
}

public final class LiveAwakeSystemBackend: AwakeSystemBackend, @unchecked Sendable {
    public static let shared = LiveAwakeSystemBackend()

    private typealias GetBrightnessFn = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetBrightnessFn = @convention(c) (CGDirectDisplayID, Float) -> Int32
    private typealias CanChangeBrightnessFn = @convention(c) (CGDirectDisplayID) -> Bool
    private typealias LockScreenImmediateFn = @convention(c) () -> Int32

    private struct DisplaySymbols {
        let get: GetBrightnessFn
        let set: SetBrightnessFn
        let canChange: CanChangeBrightnessFn
    }

    private let lock = NSLock()
    private var displaySymbolsLoaded = false
    private var displaySymbols: DisplaySymbols?
    private var keyboardClientLoaded = false
    private var keyboardClient: (any AwakeKeyboardBrightnessClientBridge)?
    private var lockScreenLoaded = false
    private var lockScreenFn: LockScreenImmediateFn?

    private var lidNotificationPort: IONotificationPortRef?
    private var lidService: io_service_t = 0
    private var lidNotification: io_object_t = 0
    private var screensObserver: NSObjectProtocol?
    private var lidOnChange: (@Sendable (AwakeLidState) -> Void)?
    private var lastReportedLidState: AwakeLidState?

    public init() {}

    deinit {
        stopObservingLid()
    }

    // MARK: - Power Assertions

    public func acquireSystemAwakeAssertion(reason: String) -> UInt32? {
        createPowerAssertion(type: kIOPMAssertionTypePreventUserIdleSystemSleep as String, reason: reason)
    }

    public func acquireDisplayAwakeAssertion(reason: String) -> UInt32? {
        createPowerAssertion(type: kIOPMAssertionTypePreventUserIdleDisplaySleep as String, reason: reason)
    }

    public func releaseAssertion(_ id: UInt32) {
        _ = IOPMAssertionRelease(IOPMAssertionID(id))
    }

    private func createPowerAssertion(type: String, reason: String) -> UInt32? {
        let properties: [String: Any] = [
            kIOPMAssertionTypeKey: type,
            kIOPMAssertionLevelKey: kIOPMAssertionLevelOn,
            kIOPMAssertionNameKey: reason
        ]
        var assertionID: IOPMAssertionID = 0
        let kr = IOPMAssertionCreateWithProperties(properties as CFDictionary, &assertionID)
        guard kr == kIOReturnSuccess else { return nil }
        return UInt32(assertionID)
    }

    // MARK: - pmset (PrivilegedSMCWriter)

    public func setClosedLidSleepDisabled(_ disabled: Bool) async -> Result<Void, Error> {
        await withCheckedContinuation { continuation in
            PrivilegedSMCWriter.shared.setDisableSleep(enabled: disabled) { result in
                continuation.resume(returning: result)
            }
        }
    }

    public func setClosedLidSleepDisabledSynchronously(_ disabled: Bool) -> Bool {
        PrivilegedSMCWriter.shared.setDisableSleepSynchronously(enabled: disabled)
    }

    public func readClosedLidSleepDisabled() -> Bool? {
        PrivilegedSMCWriter.shared.readSleepDisabledState()
    }

    public func setLowPowerMode(_ enabled: Bool) async -> Result<Void, Error> {
        await withCheckedContinuation { continuation in
            PrivilegedSMCWriter.shared.setLowPowerMode(enabled: enabled) { result in
                continuation.resume(returning: result)
            }
        }
    }

    public func readLowPowerMode() -> Bool? {
        PrivilegedSMCWriter.shared.readLowPowerModeState()
    }

    // MARK: - Lid State & Observation

    public func currentLidState() -> AwakeLidState {
        guard let closed = Self.readClamshellClosed(), closed else {
            return .open
        }
        if Self.hasOnlineExternalDisplay() {
            return .closedWithExternalDisplay
        }
        return .closed
    }

    public func startObservingLid(onChange: @escaping @Sendable (AwakeLidState) -> Void) {
        stopObservingLid()
        lock.lock()
        lidOnChange = onChange
        lastReportedLidState = currentLidState()
        lock.unlock()

        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard service != 0 else { return }
        guard let port = IONotificationPortCreate(kIOMainPortDefault) else {
            IOObjectRelease(service)
            return
        }

        let source = IONotificationPortGetRunLoopSource(port).takeUnretainedValue()
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)

        var notification: io_object_t = 0
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        let kr = IOServiceAddInterestNotification(
            port,
            service,
            kIOGeneralInterest,
            Self.lidInterestCallback,
            refcon,
            &notification
        )
        guard kr == KERN_SUCCESS else {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            IONotificationPortDestroy(port)
            IOObjectRelease(service)
            return
        }

        let observer = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.evaluateAndDeliverLidState()
        }

        lock.lock()
        lidService = service
        lidNotificationPort = port
        lidNotification = notification
        screensObserver = observer
        lock.unlock()
    }

    public func stopObservingLid() {
        lock.lock()
        let observer = screensObserver
        let notification = lidNotification
        let port = lidNotificationPort
        let service = lidService
        screensObserver = nil
        lidNotification = 0
        lidNotificationPort = nil
        lidService = 0
        lidOnChange = nil
        lastReportedLidState = nil
        lock.unlock()

        if let observer {
            NotificationCenter.default.removeObserver(observer)
        }
        if notification != 0 {
            IOObjectRelease(notification)
        }
        if let port {
            let source = IONotificationPortGetRunLoopSource(port).takeUnretainedValue()
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            IONotificationPortDestroy(port)
        }
        if service != 0 {
            IOObjectRelease(service)
        }
    }

    private static let lidInterestCallback: IOServiceInterestCallback = { refcon, _, _, _ in
        guard let refcon else { return }
        let backend = Unmanaged<LiveAwakeSystemBackend>.fromOpaque(refcon).takeUnretainedValue()
        backend.evaluateAndDeliverLidState()
    }

    private func evaluateAndDeliverLidState() {
        let state = currentLidState()
        lock.lock()
        let previous = lastReportedLidState
        let callback = lidOnChange
        if state != previous {
            lastReportedLidState = state
        }
        lock.unlock()

        if state != previous, let callback {
            callback(state)
        }
    }

    private static func readClamshellClosed() -> Bool? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        guard let value = IORegistryEntryCreateCFProperty(service, "AppleClamshellState" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() else {
            return nil
        }
        return (value as? Bool) ?? (value as? NSNumber)?.boolValue
    }

    private static func hasOnlineExternalDisplay() -> Bool {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(UInt32(ids.count), &ids, &count) == .success else {
            return false
        }
        // macOS keeps a placeholder display with kDisplayVendorIDUnknown online when the lid closes with no monitor.
        return ids.prefix(Int(count)).contains {
            CGDisplayIsBuiltin($0) == 0 && CGDisplayVendorNumber($0) != UInt32(kDisplayVendorIDUnknown)
        }
    }

    private static func builtInDisplayID() -> CGDirectDisplayID {
        let main = CGMainDisplayID()
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(UInt32(ids.count), &ids, &count) == .success else {
            return main
        }
        return ids.prefix(Int(count)).first(where: { CGDisplayIsBuiltin($0) != 0 }) ?? main
    }

    // MARK: - Display Brightness & Sleep/Wake

    public func getBuiltinDisplayBrightness() -> Float? {
        guard let symbols = resolveDisplaySymbols() else { return nil }
        let display = Self.builtInDisplayID()
        guard symbols.canChange(display) else { return nil }
        var value: Float = 0
        guard symbols.get(display, &value) == 0, value.isFinite else { return nil }
        return min(1.0, max(0.0, value))
    }

    public func setBuiltinDisplayBrightness(_ value: Float) -> Bool {
        guard value.isFinite, let symbols = resolveDisplaySymbols() else { return false }
        let display = Self.builtInDisplayID()
        guard symbols.canChange(display) else { return false }
        let clamped = min(1.0, max(0.0, value))
        return symbols.set(display, clamped) == 0
    }

    public func requestDisplaySleep() {
        let wrangler = IORegistryEntryFromPath(kIOMainPortDefault, "IOService:/IOResources/IODisplayWrangler")
        guard wrangler != 0 else { return }
        defer { IOObjectRelease(wrangler) }
        _ = IORegistryEntrySetCFProperty(wrangler, "IORequestIdle" as CFString, kCFBooleanTrue)
    }

    public func wakeDisplay() {
        var assertionID: IOPMAssertionID = 0
        _ = IOPMAssertionDeclareUserActivity("CoolMac awake lid open" as CFString, kIOPMUserActiveLocal, &assertionID)
    }

    private func resolveDisplaySymbols() -> DisplaySymbols? {
        lock.lock()
        defer { lock.unlock() }
        if displaySymbolsLoaded { return displaySymbols }
        displaySymbolsLoaded = true

        let path = "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices"
        guard let handle = dlopen(path, RTLD_LAZY),
              let getPtr = dlsym(handle, "DisplayServicesGetBrightness"),
              let setPtr = dlsym(handle, "DisplayServicesSetBrightness"),
              let canPtr = dlsym(handle, "DisplayServicesCanChangeBrightness") else {
            return nil
        }
        displaySymbols = DisplaySymbols(
            get: unsafeBitCast(getPtr, to: GetBrightnessFn.self),
            set: unsafeBitCast(setPtr, to: SetBrightnessFn.self),
            canChange: unsafeBitCast(canPtr, to: CanChangeBrightnessFn.self)
        )
        return displaySymbols
    }

    // MARK: - Keyboard Backlight

    public func getKeyboardBrightness() -> Float? {
        guard let client = resolveKeyboardClient(),
              let firstID = builtInKeyboardIDs(client).first else {
            return nil
        }
        let value = client.brightness(forKeyboard: firstID)
        guard value.isFinite else { return nil }
        return min(1.0, max(0.0, value))
    }

    public func setKeyboardBrightness(_ value: Float) -> Bool {
        guard value.isFinite, let client = resolveKeyboardClient() else { return false }
        let ids = builtInKeyboardIDs(client)
        guard !ids.isEmpty else { return false }
        let clamped = min(1.0, max(0.0, value))
        var allOK = true
        for id in ids {
            if !client.setBrightness(clamped, forKeyboard: id) {
                allOK = false
            }
        }
        return allOK
    }

    private func builtInKeyboardIDs(_ client: any AwakeKeyboardBrightnessClientBridge) -> [UInt64] {
        let ids = (client.copyKeyboardBacklightIDs() as? [NSNumber])?.map(\.uint64Value) ?? []
        return ids.filter { client.isKeyboardBuiltIn($0) }
    }

    private func resolveKeyboardClient() -> (any AwakeKeyboardBrightnessClientBridge)? {
        lock.lock()
        defer { lock.unlock() }
        if keyboardClientLoaded { return keyboardClient }
        keyboardClientLoaded = true

        let path = "/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness"
        guard dlopen(path, RTLD_LAZY) != nil,
              let cls = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type else {
            return nil
        }
        let requiredEncodings: [String: String] = [
            "copyKeyboardBacklightIDs": "@@:",
            "isKeyboardBuiltIn:": "B@:Q",
            "brightnessForKeyboard:": "f@:Q",
            "setBrightness:forKeyboard:": "B@:fQ"
        ]
        for (selectorName, expected) in requiredEncodings {
            guard let method = class_getInstanceMethod(cls, NSSelectorFromString(selectorName)),
                  let rawEncoding = method_getTypeEncoding(method) else {
                return nil
            }
            let normalized = String(cString: rawEncoding).filter { !$0.isNumber }
            guard normalized == expected else { return nil }
        }
        keyboardClient = unsafeBitCast(cls.init(), to: (any AwakeKeyboardBrightnessClientBridge).self)
        return keyboardClient
    }

    // MARK: - CoreAudio Mute / Restore

    private static let audioMuteAddress = AudioObjectPropertyAddress(
        mSelector: kAudioDevicePropertyMute,
        mScope: kAudioDevicePropertyScopeOutput,
        mElement: kAudioObjectPropertyElementMain
    )

    public func muteDefaultAudioOutput() -> SavedAudioMuteEntry? {
        guard let device = defaultAudioOutputDevice(),
              audioPropertyIsSettable(device, address: Self.audioMuteAddress),
              let uid = audioStringProperty(kAudioDevicePropertyDeviceUID, of: device) else {
            return nil
        }
        let name = audioStringProperty(kAudioObjectPropertyName, of: device) ?? uid
        var currentMute: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        var addr = Self.audioMuteAddress
        let readStatus = AudioObjectGetPropertyData(device, &addr, 0, nil, &size, &currentMute)
        guard readStatus == noErr else { return nil }

        var muteValue: UInt32 = 1
        let writeStatus = AudioObjectSetPropertyData(device, &addr, 0, nil, size, &muteValue)
        guard writeStatus == noErr else { return nil }

        return SavedAudioMuteEntry(deviceUID: uid, name: name, wasMuted: currentMute != 0)
    }

    public func restoreAudioOutput(_ entry: SavedAudioMuteEntry) -> Bool {
        // Disconnected Bluetooth/USB devices (e.g. earbuds) are no longer in CoreAudio and reset on disconnect.
        guard let device = audioDevice(withUID: entry.deviceUID) else {
            return true
        }
        guard audioPropertyIsSettable(device, address: Self.audioMuteAddress) else {
            return true
        }
        var muteValue: UInt32 = entry.wasMuted ? 1 : 0
        let size = UInt32(MemoryLayout<UInt32>.size)
        var addr = Self.audioMuteAddress
        return AudioObjectSetPropertyData(device, &addr, 0, nil, size, &muteValue) == noErr
    }

    private func defaultAudioOutputDevice() -> AudioObjectID? {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var device = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &device)
        guard status == noErr, device != kAudioObjectUnknown else { return nil }
        return device
    }

    private func audioDevice(withUID uid: String) -> AudioObjectID? {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyTranslateUIDToDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var qualifier = uid as CFString
        var device = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = withUnsafePointer(to: &qualifier) { q in
            AudioObjectGetPropertyData(
                AudioObjectID(kAudioObjectSystemObject),
                &addr,
                UInt32(MemoryLayout<CFString>.size),
                q,
                &size,
                &device
            )
        }
        guard status == noErr, device != kAudioObjectUnknown else { return nil }
        return device
    }

    private func audioPropertyIsSettable(_ device: AudioObjectID, address: AudioObjectPropertyAddress) -> Bool {
        var addr = address
        guard AudioObjectHasProperty(device, &addr) else { return false }
        var settable: DarwinBoolean = false
        return AudioObjectIsPropertySettable(device, &addr, &settable) == noErr && settable.boolValue
    }

    private func audioStringProperty(_ selector: AudioObjectPropertySelector, of device: AudioObjectID) -> String? {
        var addr = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let status = withUnsafeMutablePointer(to: &value) { ptr in
            AudioObjectGetPropertyData(device, &addr, 0, nil, &size, UnsafeMutableRawPointer(ptr))
        }
        guard status == noErr, let cfStr = value?.takeRetainedValue() else { return nil }
        return cfStr as String
    }

    // MARK: - Screen Lock & System Sleep

    public func lockScreenImmediately() -> Bool {
        guard let fn = resolveLockScreenFn() else { return false }
        return fn() == 0
    }

    private func resolveLockScreenFn() -> LockScreenImmediateFn? {
        lock.lock()
        defer { lock.unlock() }
        if lockScreenLoaded { return lockScreenFn }
        lockScreenLoaded = true

        let path = "/System/Library/PrivateFrameworks/login.framework/Versions/Current/login"
        guard let handle = dlopen(path, RTLD_NOW),
              let ptr = dlsym(handle, "SACLockScreenImmediate") else {
            return nil
        }
        lockScreenFn = unsafeBitCast(ptr, to: LockScreenImmediateFn.self)
        return lockScreenFn
    }

    public func sleepSystemNow() -> Bool {
        let port = IOPMFindPowerManagement(kIOMainPortDefault)
        guard port != 0 else { return false }
        defer { IOServiceClose(port) }
        return IOPMSleepSystem(port) == kIOReturnSuccess
    }
}
