import AppKit
import AudioToolbox
import CoreAudio
import Foundation
import Observation

public enum CinemaSoundPhase: Equatable, Sendable {
    case off
    case active(deviceName: String)
    case failed(String)

    public var isActive: Bool {
        if case .active = self { return true }
        return false
    }
}

public protocol CinemaAudioTapControlling: AnyObject, Sendable {
    func start(dsp: CinemaAudioDSP, onDeviceChanged: @escaping @Sendable () -> Void) throws -> String
    func stop()
    func currentDefaultOutputDeviceName() -> String
}

public enum CinemaAudioTapError: LocalizedError, Equatable {
    case unsupportedOS
    case noOutputDevice
    case cannotReadDeviceUID
    case tapCreationFailed(OSStatus)
    case aggregateCreationFailed(OSStatus)
    case ioProcCreationFailed(OSStatus)
    case deviceStartFailed(OSStatus)

    public var errorDescription: String? {
        switch self {
        case .unsupportedOS:
            return L("Cinema Mode requires macOS 14.2 or later.", "劇院模式需要 macOS 14.2 或以上版本。")
        case .noOutputDevice:
            return L("No active audio output device found.", "找不到使用中的音訊輸出裝置。")
        case .cannotReadDeviceUID:
            return L("Unable to read the audio output device identifier.", "無法讀取音訊輸出裝置識別碼。")
        case .tapCreationFailed(let status):
            if status == kAudioHardwareNotRunningError || status == -66748 {
                return L("Grant System Audio Recording permission in System Settings → Privacy & Security.", "請在「系統設定 → 隱私權與安全性」允許系統音訊錄製權限。")
            }
            return L("Could not create system audio tap (OSStatus \(status)).", "無法建立系統音訊擷取（OSStatus \(status)）。")
        case .aggregateCreationFailed(let status):
            return L("Could not create audio routing device (OSStatus \(status)).", "無法建立音訊路由裝置（OSStatus \(status)）。")
        case .ioProcCreationFailed(let status):
            return L("Could not attach audio processor (OSStatus \(status)).", "無法掛載即時音效處理器（OSStatus \(status)）。")
        case .deviceStartFailed(let status):
            return L("Could not start Cinema Mode audio engine (OSStatus \(status)).", "無法啟動劇院模式音效引擎（OSStatus \(status)）。")
        }
    }
}

public final class CoreAudioCinemaTapEngine: CinemaAudioTapControlling, @unchecked Sendable {
    private let lock = NSLock()
    private let callbackQueue = DispatchQueue(label: "com.coolmac.cinema.coreaudio", qos: .userInteractive)

    private var tapID: AudioObjectID = kAudioObjectUnknown
    private var aggregateDeviceID: AudioObjectID = kAudioObjectUnknown
    private var ioProcID: AudioDeviceIOProcID?
    private var isDeviceListenerInstalled = false
    private var deviceChangeHandler: (@Sendable () -> Void)?
    private var defaultDeviceListenerBlock: AudioObjectPropertyListenerBlock?

    public init() {}

    deinit {
        stop()
    }

    public func currentDefaultOutputDeviceName() -> String {
        guard let deviceID = readDefaultOutputDeviceID() else {
            return L("System Output", "系統輸出")
        }
        return readStringProperty(objectID: deviceID, selector: kAudioObjectPropertyName) ?? L("System Output", "系統輸出")
    }

    public func start(dsp: CinemaAudioDSP, onDeviceChanged: @escaping @Sendable () -> Void) throws -> String {
        guard #available(macOS 14.2, *) else {
            throw CinemaAudioTapError.unsupportedOS
        }

        stop()

        guard let outputDeviceID = readDefaultOutputDeviceID() else {
            throw CinemaAudioTapError.noOutputDevice
        }
        guard let outputUID = readStringProperty(objectID: outputDeviceID, selector: kAudioDevicePropertyDeviceUID) else {
            throw CinemaAudioTapError.cannotReadDeviceUID
        }
        let deviceName = readStringProperty(objectID: outputDeviceID, selector: kAudioObjectPropertyName) ?? L("System Output", "系統輸出")

        var excludedProcesses: [AudioObjectID] = []
        if let selfProcessObject = translatePIDToProcessObject(ProcessInfo.processInfo.processIdentifier) {
            excludedProcesses.append(selfProcessObject)
        }

        let tapDescription = CATapDescription(stereoGlobalTapButExcludeProcesses: excludedProcesses)
        tapDescription.name = "CoolMac Cinema Mode"
        tapDescription.isPrivate = true
        tapDescription.muteBehavior = .mutedWhenTapped

        var createdTapID: AudioObjectID = kAudioObjectUnknown
        let tapStatus = AudioHardwareCreateProcessTap(tapDescription, &createdTapID)
        guard tapStatus == noErr, createdTapID != kAudioObjectUnknown else {
            throw CinemaAudioTapError.tapCreationFailed(tapStatus)
        }

        let aggUID = "com.coolmac.cinema.aggregate.\(UUID().uuidString)"
        let aggDescription: [String: Any] = [
            kAudioAggregateDeviceNameKey: "CoolMac Cinema Mode",
            kAudioAggregateDeviceUIDKey: aggUID,
            kAudioAggregateDeviceMainSubDeviceKey: outputUID,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [
                [
                    kAudioSubDeviceUIDKey: outputUID
                ]
            ],
            kAudioAggregateDeviceTapListKey: [
                [
                    kAudioSubTapDriftCompensationKey: true,
                    kAudioSubTapUIDKey: tapDescription.uuid.uuidString
                ]
            ]
        ]

        var createdAggID: AudioObjectID = kAudioObjectUnknown
        let aggStatus = AudioHardwareCreateAggregateDevice(aggDescription as CFDictionary, &createdAggID)
        guard aggStatus == noErr, createdAggID != kAudioObjectUnknown else {
            AudioHardwareDestroyProcessTap(createdTapID)
            throw CinemaAudioTapError.aggregateCreationFailed(aggStatus)
        }

        let sampleRate = readNominalSampleRate(deviceID: createdAggID)
            ?? readNominalSampleRate(deviceID: outputDeviceID)
            ?? 48_000.0
        dsp.reset(sampleRate: sampleRate)

        var createdIOProcID: AudioDeviceIOProcID?
        let ioStatus = AudioDeviceCreateIOProcIDWithBlock(&createdIOProcID, createdAggID, nil) { _, inInputData, _, outOutputData, _ in
            Self.renderCallback(dsp: dsp, inInputData: inInputData, outOutputData: outOutputData)
        }
        guard ioStatus == noErr, let validIOProcID = createdIOProcID else {
            AudioHardwareDestroyAggregateDevice(createdAggID)
            AudioHardwareDestroyProcessTap(createdTapID)
            throw CinemaAudioTapError.ioProcCreationFailed(ioStatus)
        }

        let startStatus = AudioDeviceStart(createdAggID, validIOProcID)
        guard startStatus == noErr else {
            AudioDeviceDestroyIOProcID(createdAggID, validIOProcID)
            AudioHardwareDestroyAggregateDevice(createdAggID)
            AudioHardwareDestroyProcessTap(createdTapID)
            throw CinemaAudioTapError.deviceStartFailed(startStatus)
        }

        lock.lock()
        self.tapID = createdTapID
        self.aggregateDeviceID = createdAggID
        self.ioProcID = validIOProcID
        self.deviceChangeHandler = onDeviceChanged
        lock.unlock()

        installDefaultOutputDeviceListener()
        return deviceName
    }

    public func stop() {
        removeDefaultOutputDeviceListener()

        lock.lock()
        let activeAgg = aggregateDeviceID
        let activeProc = ioProcID
        let activeTap = tapID
        aggregateDeviceID = kAudioObjectUnknown
        ioProcID = nil
        tapID = kAudioObjectUnknown
        deviceChangeHandler = nil
        lock.unlock()

        if activeAgg != kAudioObjectUnknown, let activeProc {
            AudioDeviceStop(activeAgg, activeProc)
            AudioDeviceDestroyIOProcID(activeAgg, activeProc)
        }
        if activeAgg != kAudioObjectUnknown {
            AudioHardwareDestroyAggregateDevice(activeAgg)
        }
        if activeTap != kAudioObjectUnknown {
            if #available(macOS 14.2, *) {
                AudioHardwareDestroyProcessTap(activeTap)
            }
        }
    }

    private static func renderCallback(
        dsp: CinemaAudioDSP,
        inInputData: UnsafePointer<AudioBufferList>,
        outOutputData: UnsafeMutablePointer<AudioBufferList>
    ) {
        let inBuffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: inInputData))
        let outBuffers = UnsafeMutableAudioBufferListPointer(outOutputData)
        guard !inBuffers.isEmpty, !outBuffers.isEmpty else { return }

        let bytesPerFloat = MemoryLayout<Float>.size

        // Case 1: Non-interleaved (planar) stereo
        if inBuffers.count >= 2, outBuffers.count >= 2,
           inBuffers[0].mNumberChannels == 1, outBuffers[0].mNumberChannels == 1,
           let inLPtr = inBuffers[0].mData?.assumingMemoryBound(to: Float.self),
           let inRPtr = inBuffers[1].mData?.assumingMemoryBound(to: Float.self),
           let outLPtr = outBuffers[0].mData?.assumingMemoryBound(to: Float.self),
           let outRPtr = outBuffers[1].mData?.assumingMemoryBound(to: Float.self) {
            let inFrames = Int(min(inBuffers[0].mDataByteSize, inBuffers[1].mDataByteSize)) / bytesPerFloat
            let outFrames = Int(min(outBuffers[0].mDataByteSize, outBuffers[1].mDataByteSize)) / bytesPerFloat
            let frames = min(inFrames, outFrames)
            dsp.processPlanar(inLeft: inLPtr, inRight: inRPtr, outLeft: outLPtr, outRight: outRPtr, frameCount: frames)
            return
        }

        // Case 2: Interleaved stereo (or multi-channel where first 2 channels are L/R)
        let inChannels = Int(inBuffers[0].mNumberChannels)
        let outChannels = Int(outBuffers[0].mNumberChannels)
        if inChannels == 2, outChannels == 2,
           let inPtr = inBuffers[0].mData?.assumingMemoryBound(to: Float.self),
           let outPtr = outBuffers[0].mData?.assumingMemoryBound(to: Float.self) {
            let inFrames = Int(inBuffers[0].mDataByteSize) / (bytesPerFloat * 2)
            let outFrames = Int(outBuffers[0].mDataByteSize) / (bytesPerFloat * 2)
            let frames = min(inFrames, outFrames)
            dsp.processInterleaved(input: inPtr, output: outPtr, frameCount: frames)
            return
        }

        // Case 3: Fallback copy so audio never drops silent on exotic buffer layouts
        let count = min(inBuffers.count, outBuffers.count)
        for idx in 0..<count {
            guard let src = inBuffers[idx].mData, let dst = outBuffers[idx].mData else { continue }
            let copyBytes = Int(min(inBuffers[idx].mDataByteSize, outBuffers[idx].mDataByteSize))
            if copyBytes > 0 {
                memcpy(dst, src, copyBytes)
            }
        }
    }

    private func installDefaultOutputDeviceListener() {
        lock.lock()
        if isDeviceListenerInstalled {
            lock.unlock()
            return
        }
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            guard let self else { return }
            self.lock.lock()
            let handler = self.deviceChangeHandler
            self.lock.unlock()
            handler?()
        }
        let status = AudioObjectAddPropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            callbackQueue,
            block
        )
        if status == noErr {
            defaultDeviceListenerBlock = block
            isDeviceListenerInstalled = true
        }
        lock.unlock()
    }

    private func removeDefaultOutputDeviceListener() {
        lock.lock()
        guard isDeviceListenerInstalled, let block = defaultDeviceListenerBlock else {
            lock.unlock()
            return
        }
        isDeviceListenerInstalled = false
        defaultDeviceListenerBlock = nil
        lock.unlock()

        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectRemovePropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            callbackQueue,
            block
        )
    }

    private func readDefaultOutputDeviceID() -> AudioObjectID? {
        var deviceID = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &size,
            &deviceID
        )
        guard status == noErr, deviceID != kAudioObjectUnknown else { return nil }
        return deviceID
    }

    private func translatePIDToProcessObject(_ pid: pid_t) -> AudioObjectID? {
        var inputPID = pid
        var processObject = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyTranslatePIDToProcessObject,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            UInt32(MemoryLayout<pid_t>.size),
            &inputPID,
            &size,
            &processObject
        )
        guard status == noErr, processObject != kAudioObjectUnknown else { return nil }
        return processObject
    }

    private func readStringProperty(objectID: AudioObjectID, selector: AudioObjectPropertySelector) -> String? {
        var cfString: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(objectID, &address, 0, nil, &size, &cfString)
        guard status == noErr, let value = cfString?.takeRetainedValue() else { return nil }
        return value as String
    }

    private func readNominalSampleRate(deviceID: AudioObjectID) -> Double? {
        var rate: Float64 = 0
        var size = UInt32(MemoryLayout<Float64>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyNominalSampleRate,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &rate)
        guard status == noErr, rate.isFinite, rate >= 8_000 else { return nil }
        return rate
    }
}

@MainActor
@Observable
public final class CinemaSoundManager {
    public static let shared = CinemaSoundManager(restoreSavedState: false)
    private static let enabledKey = "com.coolmac.cinemaModeEnabled.v1"
    private static let intensityKey = "com.coolmac.cinemaModeIntensity.v1"

    public private(set) var isEnabled: Bool = false
    public private(set) var intensity: Double = 1.0
    public private(set) var phase: CinemaSoundPhase = .off
    public private(set) var activeDeviceName: String = ""
    public private(set) var lastErrorMessage: String? = nil

    public var intensityPercent: Int {
        Int((intensity * 100.0).rounded())
    }

    private final class LifecycleTokens: @unchecked Sendable {
        var deviceSwitchWorkItem: DispatchWorkItem?
        var sleepObserver: NSObjectProtocol?
        var wakeObserver: NSObjectProtocol?
    }

    private let engine: any CinemaAudioTapControlling
    private let dsp: CinemaAudioDSP
    private let defaults: UserDefaults
    private let tokens = LifecycleTokens()
    private var wasEnabledBeforeSleep = false

    public init(
        engine: any CinemaAudioTapControlling = CoreAudioCinemaTapEngine(),
        dsp: CinemaAudioDSP = CinemaAudioDSP(),
        userDefaults: UserDefaults = .standard,
        restoreSavedState: Bool = false
    ) {
        self.engine = engine
        self.dsp = dsp
        self.defaults = userDefaults
        self.activeDeviceName = engine.currentDefaultOutputDeviceName()

        if let stored = defaults.object(forKey: Self.intensityKey) as? NSNumber,
           stored.doubleValue.isFinite {
            self.intensity = max(0.0, min(1.0, stored.doubleValue))
        } else {
            self.intensity = 1.0
        }
        self.dsp.intensity = Float(self.intensity)

        setupSleepWakeObservers()

        if restoreSavedState, defaults.bool(forKey: Self.enabledKey) {
            setEnabled(true)
        }
    }

    public func startIfNeeded() {
        guard !isEnabled, defaults.bool(forKey: Self.enabledKey) else { return }
        setEnabled(true)
    }

    deinit {
        tokens.deviceSwitchWorkItem?.cancel()
        if let obs = tokens.sleepObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(obs)
        }
        if let obs = tokens.wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(obs)
        }
        engine.stop()
    }

    public func toggle() {
        setEnabled(!isEnabled)
    }

    public func setIntensity(_ newValue: Double) {
        guard newValue.isFinite else { return }
        let clamped = max(0.0, min(1.0, newValue))
        intensity = clamped
        dsp.intensity = Float(clamped)
        defaults.set(clamped, forKey: Self.intensityKey)
    }

    public func setEnabled(_ enabled: Bool) {
        tokens.deviceSwitchWorkItem?.cancel()
        tokens.deviceSwitchWorkItem = nil

        if !enabled {
            engine.stop()
            isEnabled = false
            phase = .off
            lastErrorMessage = nil
            defaults.set(false, forKey: Self.enabledKey)
            activeDeviceName = engine.currentDefaultOutputDeviceName()
            return
        }

        do {
            let deviceName = try engine.start(dsp: dsp) { [weak self] in
                DispatchQueue.main.async { [weak self] in
                    self?.scheduleDeviceSwitchRestart()
                }
            }
            isEnabled = true
            activeDeviceName = deviceName
            phase = .active(deviceName: deviceName)
            lastErrorMessage = nil
            defaults.set(true, forKey: Self.enabledKey)
        } catch {
            engine.stop()
            isEnabled = false
            let message = error.localizedDescription
            phase = .failed(message)
            lastErrorMessage = message
            defaults.set(false, forKey: Self.enabledKey)
        }
    }

    public func cleanupOnTermination() {
        tokens.deviceSwitchWorkItem?.cancel()
        tokens.deviceSwitchWorkItem = nil
        engine.stop()
    }

    private func scheduleDeviceSwitchRestart() {
        guard isEnabled else { return }
        tokens.deviceSwitchWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.isEnabled else { return }
            self.setEnabled(true)
        }
        tokens.deviceSwitchWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
    }

    private func setupSleepWakeObservers() {
        tokens.sleepObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.wasEnabledBeforeSleep = self.isEnabled
                if self.isEnabled {
                    self.engine.stop()
                }
            }
        }

        tokens.wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.wasEnabledBeforeSleep else { return }
                self.wasEnabledBeforeSleep = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                    guard let self, self.isEnabled else { return }
                    self.setEnabled(true)
                }
            }
        }
    }
}
