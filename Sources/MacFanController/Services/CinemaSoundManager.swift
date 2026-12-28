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
    func currentDefaultOutputDeviceInfo() -> CinemaAudioOutputDeviceInfo
}

public extension CinemaAudioTapControlling {
    func currentDefaultOutputDeviceInfo() -> CinemaAudioOutputDeviceInfo {
        let name = currentDefaultOutputDeviceName()
        return CinemaAudioOutputDeviceInfo(
            name: name,
            category: CinemaAcousticMath.classifyOutputDevice(name: name, transportType: nil, dataSource: nil)
        )
    }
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
    private var observedOutputDeviceID: AudioObjectID = kAudioObjectUnknown
    private var ioProcID: AudioDeviceIOProcID?
    private var isDeviceListenerInstalled = false
    private var deviceChangeHandler: (@Sendable () -> Void)?
    private var defaultDeviceListenerBlock: AudioObjectPropertyListenerBlock?
    private var dataSourceListenerBlock: AudioObjectPropertyListenerBlock?
    private var sampleRateListenerBlock: AudioObjectPropertyListenerBlock?
    private var bufferSizeListenerBlock: AudioObjectPropertyListenerBlock?

    public init() {}

    deinit {
        stop()
    }

    public func currentDefaultOutputDeviceName() -> String {
        currentDefaultOutputDeviceInfo().name
    }

    public func currentDefaultOutputDeviceInfo() -> CinemaAudioOutputDeviceInfo {
        guard let deviceID = readDefaultOutputDeviceID() else {
            return CinemaAudioOutputDeviceInfo(name: L("System Output", "系統輸出"), category: .builtInSpeakers)
        }
        let name = readStringProperty(objectID: deviceID, selector: kAudioObjectPropertyName) ?? L("System Output", "系統輸出")
        let transport = readUInt32Property(objectID: deviceID, selector: kAudioDevicePropertyTransportType, scope: kAudioObjectPropertyScopeGlobal)
        let dataSource = readUInt32Property(objectID: deviceID, selector: kAudioDevicePropertyDataSource, scope: kAudioDevicePropertyScopeOutput)
        let terminalType = readOutputStreamTerminalType(deviceID: deviceID)
        let category = CinemaAcousticMath.classifyOutputDevice(
            name: name,
            transportType: transport,
            dataSource: dataSource,
            streamTerminalType: terminalType
        )
        return CinemaAudioOutputDeviceInfo(name: name, category: category)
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

        // Disable physical mic input streams so Bluetooth headsets/AirPods stay in A2DP instead of HFP
        configureInputStreamUsage(aggregateDeviceID: createdAggID, ioProcID: validIOProcID)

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
        self.observedOutputDeviceID = outputDeviceID
        self.ioProcID = validIOProcID
        self.deviceChangeHandler = onDeviceChanged
        lock.unlock()

        installDefaultOutputDeviceListener(outputDeviceID: outputDeviceID)
        return deviceName
    }

    public func stop() {
        removeDefaultOutputDeviceListener()

        lock.lock()
        let activeAgg = aggregateDeviceID
        let activeProc = ioProcID
        let activeTap = tapID
        aggregateDeviceID = kAudioObjectUnknown
        observedOutputDeviceID = kAudioObjectUnknown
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

        // Case 2: Interleaved stereo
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

    private func installDefaultOutputDeviceListener(outputDeviceID: AudioObjectID) {
        lock.lock()
        if isDeviceListenerInstalled {
            lock.unlock()
            return
        }
        var defaultAddr = AudioObjectPropertyAddress(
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
            &defaultAddr,
            callbackQueue,
            block
        )
        if status == noErr {
            defaultDeviceListenerBlock = block
            isDeviceListenerInstalled = true
        }

        // Also observe output data source, sample rate, and buffer size changes
        if outputDeviceID != kAudioObjectUnknown {
            var dsAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyDataSource,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: kAudioObjectPropertyElementMain
            )
            let dsBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                guard let self else { return }
                self.lock.lock()
                let handler = self.deviceChangeHandler
                self.lock.unlock()
                handler?()
            }
            if AudioObjectAddPropertyListenerBlock(outputDeviceID, &dsAddr, callbackQueue, dsBlock) == noErr {
                dataSourceListenerBlock = dsBlock
            }

            var srAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyNominalSampleRate,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            let srBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                guard let self else { return }
                self.lock.lock()
                let handler = self.deviceChangeHandler
                self.lock.unlock()
                handler?()
            }
            if AudioObjectAddPropertyListenerBlock(outputDeviceID, &srAddr, callbackQueue, srBlock) == noErr {
                sampleRateListenerBlock = srBlock
            }

            var bufAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyBufferFrameSize,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            let bufBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                guard let self else { return }
                self.lock.lock()
                let handler = self.deviceChangeHandler
                self.lock.unlock()
                handler?()
            }
            if AudioObjectAddPropertyListenerBlock(outputDeviceID, &bufAddr, callbackQueue, bufBlock) == noErr {
                bufferSizeListenerBlock = bufBlock
            }
        }
        lock.unlock()
    }

    private func removeDefaultOutputDeviceListener() {
        lock.lock()
        let hadDefault = isDeviceListenerInstalled
        let defaultBlock = defaultDeviceListenerBlock
        let dsBlock = dataSourceListenerBlock
        let srBlock = sampleRateListenerBlock
        let bufBlock = bufferSizeListenerBlock
        let observedID = observedOutputDeviceID
        isDeviceListenerInstalled = false
        defaultDeviceListenerBlock = nil
        dataSourceListenerBlock = nil
        sampleRateListenerBlock = nil
        bufferSizeListenerBlock = nil
        lock.unlock()

        if hadDefault, let defaultBlock {
            var address = AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectRemovePropertyListenerBlock(
                AudioObjectID(kAudioObjectSystemObject),
                &address,
                callbackQueue,
                defaultBlock
            )
        }

        if observedID != kAudioObjectUnknown {
            if let dsBlock {
                var dsAddr = AudioObjectPropertyAddress(
                    mSelector: kAudioDevicePropertyDataSource,
                    mScope: kAudioDevicePropertyScopeOutput,
                    mElement: kAudioObjectPropertyElementMain
                )
                AudioObjectRemovePropertyListenerBlock(observedID, &dsAddr, callbackQueue, dsBlock)
            }
            if let srBlock {
                var srAddr = AudioObjectPropertyAddress(
                    mSelector: kAudioDevicePropertyNominalSampleRate,
                    mScope: kAudioObjectPropertyScopeGlobal,
                    mElement: kAudioObjectPropertyElementMain
                )
                AudioObjectRemovePropertyListenerBlock(observedID, &srAddr, callbackQueue, srBlock)
            }
            if let bufBlock {
                var bufAddr = AudioObjectPropertyAddress(
                    mSelector: kAudioDevicePropertyBufferFrameSize,
                    mScope: kAudioObjectPropertyScopeGlobal,
                    mElement: kAudioObjectPropertyElementMain
                )
                AudioObjectRemovePropertyListenerBlock(observedID, &bufAddr, callbackQueue, bufBlock)
            }
        }
    }

    private func configureInputStreamUsage(aggregateDeviceID: AudioObjectID, ioProcID: AudioDeviceIOProcID) {
        var streamsAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreams,
            mScope: kAudioDevicePropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(aggregateDeviceID, &streamsAddr, 0, nil, &dataSize) == noErr,
              dataSize >= UInt32(MemoryLayout<AudioObjectID>.size) else { return }
        let streamCount = Int(dataSize) / MemoryLayout<AudioObjectID>.size
        guard streamCount > 1 else { return }

        // Aggregate device lists physical sub-device input streams before the process tap input stream;
        // disable physical mic streams (0..streamCount-2) and enable only the tap stream (last).
        let totalBytes = MemoryLayout<AudioHardwareIOProcStreamUsage>.size + (streamCount - 1) * MemoryLayout<UInt32>.size
        let raw = UnsafeMutableRawPointer.allocate(byteCount: totalBytes, alignment: MemoryLayout<AudioHardwareIOProcStreamUsage>.alignment)
        defer { raw.deallocate() }
        let usage = raw.bindMemory(to: AudioHardwareIOProcStreamUsage.self, capacity: 1)
        usage.pointee.mIOProc = unsafeBitCast(ioProcID, to: UnsafeMutableRawPointer.self)
        usage.pointee.mNumberStreams = UInt32(streamCount)
        let flagsPtr = raw.advanced(by: MemoryLayout<AudioHardwareIOProcStreamUsage>.offset(of: \.mStreamIsOn)!).bindMemory(to: UInt32.self, capacity: streamCount)
        for i in 0..<streamCount {
            flagsPtr[i] = (i == streamCount - 1) ? 1 : 0
        }
        var usageAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyIOProcStreamUsage,
            mScope: kAudioDevicePropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        _ = AudioObjectSetPropertyData(aggregateDeviceID, &usageAddr, 0, nil, UInt32(totalBytes), raw)
    }

    private func readOutputStreamTerminalType(deviceID: AudioObjectID) -> UInt32? {
        var streamsAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreams,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(deviceID, &streamsAddr, 0, nil, &dataSize) == noErr,
              dataSize >= UInt32(MemoryLayout<AudioObjectID>.size) else { return nil }
        let count = Int(dataSize) / MemoryLayout<AudioObjectID>.size
        var streams = [AudioObjectID](repeating: kAudioObjectUnknown, count: count)
        guard AudioObjectGetPropertyData(deviceID, &streamsAddr, 0, nil, &dataSize, &streams) == noErr,
              let firstStream = streams.first, firstStream != kAudioObjectUnknown else { return nil }
        return readUInt32Property(objectID: firstStream, selector: kAudioStreamPropertyTerminalType, scope: kAudioObjectPropertyScopeGlobal)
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

    private func readUInt32Property(
        objectID: AudioObjectID,
        selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope
    ) -> UInt32? {
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(objectID, &address) else { return nil }
        let status = AudioObjectGetPropertyData(objectID, &address, 0, nil, &size, &value)
        guard status == noErr else { return nil }
        return value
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
    private static let modeKey = "com.coolmac.cinemaModePreset.v1"
    private static let listeningDistanceKey = "com.coolmac.cinemaListeningDistanceCm.v1"
    private static let autoBypassHeadphonesKey = "com.coolmac.cinemaAutoBypassHeadphones.v1"
    private static let outputRoutingOverrideKey = "com.coolmac.cinemaOutputRoutingOverride.v1"

    public private(set) var isEnabled: Bool = false
    public private(set) var intensity: Double = 1.0
    public private(set) var mode: CinemaSoundMode = .unified
    public let builtInDisplayWidthMeters: Double?
    public private(set) var listeningDistanceCm: Double = CinemaAcousticMath.defaultListeningDistanceCm
    public private(set) var autoBypassXTCOnHeadphones: Bool = true
    public private(set) var outputRoutingOverride: OutputRoutingOverride = .auto
    public private(set) var outputCategory: AudioOutputCategory = .builtInSpeakers
    public private(set) var calibrationTone: CinemaCalibrationTone = .off
    public private(set) var phase: CinemaSoundPhase = .off
    public private(set) var activeDeviceName: String = ""
    public private(set) var lastErrorMessage: String? = nil

    public var effectiveOutputCategory: AudioOutputCategory {
        outputRoutingOverride.resolvedCategory(detected: outputCategory)
    }

    public var isUsingHeadphoneEngine: Bool {
        effectiveOutputCategory == .headphones
    }

    public var intensityPercent: Int {
        Int((intensity * 100.0).rounded())
    }

    public var isXTCAutoBypassed: Bool {
        autoBypassXTCOnHeadphones && !effectiveOutputCategory.supportsSpeakerXTC
    }

    public var isXTCActive: Bool {
        isEnabled && !isXTCAutoBypassed && !isUsingHeadphoneEngine
    }

    public var effectiveSpeakerSpacingMeters: Double {
        CinemaAcousticMath.speakerSpacingMeters(
            for: outputCategory,
            builtInDisplayWidthMeters: builtInDisplayWidthMeters
        )
    }

    public var effectiveSpeakerSpacingCm: Int {
        Int((effectiveSpeakerSpacingMeters * 100.0).rounded())
    }

    public var computedXTCDelayMicroseconds: Int {
        let seconds = CinemaAcousticMath.raceDelaySeconds(
            outputCategory: outputCategory,
            builtInDisplayWidthMeters: builtInDisplayWidthMeters,
            listeningDistanceCm: listeningDistanceCm
        )
        return Int((seconds * 1_000_000.0).rounded())
    }

    public var statusSummaryLabel: String {
        if let lastErrorMessage {
            return lastErrorMessage
        }
        if isEnabled {
            let device = activeDeviceName.isEmpty ? L("System Output", "系統輸出") : activeDeviceName
            if isUsingHeadphoneEngine {
                return L("Headphone Spatial · \(device)", "耳機空間音效 · \(device)")
            }
            return L("\(mode.compactTitle) · RACE \(computedXTCDelayMicroseconds)µs · \(device)", "\(mode.compactTitle) · RACE \(computedXTCDelayMicroseconds)µs · \(device)")
        }
        return L("Adaptive headphone & speaker 3D spatial audio", "自動適配耳機與喇叭嘅 3D 空間音效")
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
        restoreSavedState: Bool = false,
        builtInDisplayWidthMeters: Double? = CinemaSoundManager.detectBuiltInDisplayWidthMeters()
    ) {
        self.engine = engine
        self.dsp = dsp
        self.defaults = userDefaults
        self.builtInDisplayWidthMeters = builtInDisplayWidthMeters

        let deviceInfo = engine.currentDefaultOutputDeviceInfo()
        self.activeDeviceName = deviceInfo.name
        self.outputCategory = deviceInfo.category

        self.intensity = 1.0
        self.mode = .unified
        self.listeningDistanceCm = CinemaAcousticMath.defaultListeningDistanceCm

        if defaults.object(forKey: Self.autoBypassHeadphonesKey) != nil {
            self.autoBypassXTCOnHeadphones = defaults.bool(forKey: Self.autoBypassHeadphonesKey)
        } else {
            self.autoBypassXTCOnHeadphones = true
        }

        self.outputRoutingOverride = .auto
        defaults.removeObject(forKey: Self.outputRoutingOverrideKey)
        syncDSPParameters()
        setupSleepWakeObservers()

        if restoreSavedState, defaults.bool(forKey: Self.enabledKey) {
            setEnabled(true)
        }
    }

    public static func detectBuiltInDisplayWidthMeters() -> Double? {
        var displayCount: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &displayCount) == .success, displayCount > 0 else {
            return nil
        }
        var displays = [CGDirectDisplayID](repeating: 0, count: Int(displayCount))
        guard CGGetActiveDisplayList(displayCount, &displays, &displayCount) == .success else {
            return nil
        }
        for displayID in displays.prefix(Int(displayCount)) where CGDisplayIsBuiltin(displayID) != 0 {
            let widthMeters = Double(CGDisplayScreenSize(displayID).width) / 1000.0
            if widthMeters.isFinite, widthMeters > 0.15, widthMeters < 0.60 {
                return widthMeters
            }
        }
        return nil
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

    public func setMode(_ newMode: CinemaSoundMode) {
        mode = newMode
        dsp.mode = newMode
        defaults.set(newMode.rawValue, forKey: Self.modeKey)
    }

    public func setListeningDistanceCm(_ newDistanceCm: Double) {
        guard newDistanceCm.isFinite else { return }
        let clamped = CinemaAcousticMath.clampDistanceCm(newDistanceCm)
        listeningDistanceCm = clamped
        defaults.set(clamped, forKey: Self.listeningDistanceKey)
        syncRACEGeometryToDSP()
    }

    public func setAutoBypassXTCOnHeadphones(_ enabled: Bool) {
        autoBypassXTCOnHeadphones = enabled
        defaults.set(enabled, forKey: Self.autoBypassHeadphonesKey)
        dsp.xtcEnabled = !isXTCAutoBypassed
    }

    public func setOutputRoutingOverride(_ override: OutputRoutingOverride) {
        outputRoutingOverride = override
        defaults.set(override.rawValue, forKey: Self.outputRoutingOverrideKey)
        syncDSPParameters()
    }

    public func setCalibrationTone(_ tone: CinemaCalibrationTone) {
        if tone != .off && !isEnabled {
            setEnabled(true)
            guard isEnabled else {
                calibrationTone = .off
                dsp.calibrationTone = .off
                return
            }
        }
        calibrationTone = tone
        dsp.calibrationTone = tone
    }

    public func stopCalibrationTone() {
        calibrationTone = .off
        dsp.calibrationTone = .off
    }

    public func setEnabled(_ enabled: Bool) {
        tokens.deviceSwitchWorkItem?.cancel()
        tokens.deviceSwitchWorkItem = nil

        if !enabled {
            stopCalibrationTone()
            engine.stop()
            isEnabled = false
            phase = .off
            lastErrorMessage = nil
            defaults.set(false, forKey: Self.enabledKey)
            refreshOutputDeviceInfo()
            return
        }

        refreshOutputDeviceInfo()
        syncDSPParameters()

        do {
            let deviceName = try engine.start(dsp: dsp) { [weak self] in
                DispatchQueue.main.async { [weak self] in
                    self?.scheduleDeviceSwitchRestart()
                }
            }
            let latestInfo = engine.currentDefaultOutputDeviceInfo()
            isEnabled = true
            activeDeviceName = deviceName
            outputCategory = latestInfo.category
            syncDSPParameters()
            phase = .active(deviceName: deviceName)
            lastErrorMessage = nil
            defaults.set(true, forKey: Self.enabledKey)
        } catch {
            stopCalibrationTone()
            engine.stop()
            isEnabled = false
            let message = error.localizedDescription
            phase = .failed(message)
            lastErrorMessage = message
            defaults.set(false, forKey: Self.enabledKey)
        }
    }

    public func cleanupOnTermination() {
        stopCalibrationTone()
        tokens.deviceSwitchWorkItem?.cancel()
        tokens.deviceSwitchWorkItem = nil
        engine.stop()
    }

    public func refreshOutputDeviceInfo() {
        let info = engine.currentDefaultOutputDeviceInfo()
        activeDeviceName = info.name
        outputCategory = info.category
        dsp.isHeadphoneOutput = isUsingHeadphoneEngine
        dsp.xtcEnabled = !isXTCAutoBypassed
        syncRACEGeometryToDSP()
    }

    private func syncDSPParameters() {
        dsp.intensity = Float(intensity)
        dsp.mode = mode
        dsp.isHeadphoneOutput = isUsingHeadphoneEngine
        dsp.xtcEnabled = !isXTCAutoBypassed
        dsp.calibrationTone = calibrationTone
        syncRACEGeometryToDSP()
    }

    private func syncRACEGeometryToDSP() {
        dsp.xtcDelaySeconds = CinemaAcousticMath.raceDelaySeconds(
            outputCategory: outputCategory,
            builtInDisplayWidthMeters: builtInDisplayWidthMeters,
            listeningDistanceCm: listeningDistanceCm
        )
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
                    self.stopCalibrationTone()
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
