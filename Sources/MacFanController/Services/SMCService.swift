import Foundation
import IOKit
import CoreFoundation

public struct SMCVersion: Sendable {
    public var major: UInt8 = 0
    public var minor: UInt8 = 0
    public var build: UInt8 = 0
    public var reserved: UInt8 = 0
    public var release: UInt16 = 0

    public init() {}
}

public struct SMCPLimitData: Sendable {
    public var version: UInt16 = 0
    public var length: UInt16 = 0
    public var cpuPLimit: UInt32 = 0
    public var gpuPLimit: UInt32 = 0
    public var memPLimit: UInt32 = 0

    public init() {}
}

public struct SMCKeyInfoData: Sendable {
    public var dataSize: UInt32 = 0
    public var dataType: UInt32 = 0
    public var dataAttributes: UInt8 = 0

    public init() {}
}

public typealias SMCBytes32 = (
    UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
    UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
    UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
    UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8
)

public struct SMCKeyData_t: Sendable {
    public var key: UInt32 = 0
    public var vers: SMCVersion = SMCVersion()
    public var pad0: (UInt8, UInt8) = (0, 0)
    public var pLimitData: SMCPLimitData = SMCPLimitData()
    public var keyInfo: SMCKeyInfoData = SMCKeyInfoData()
    public var pad1: (UInt8, UInt8, UInt8) = (0, 0, 0)
    public var result: UInt8 = 0
    public var status: UInt8 = 0
    public var data8: UInt8 = 0
    public var pad2: UInt8 = 0
    public var data32: UInt32 = 0
    public var bytes: SMCBytes32 = (
        0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0
    )

    public init() {}
}

public enum SMCError: Error, LocalizedError, Sendable {
    case serviceNotFound
    case openFailed(kern_return_t)
    case callFailed(kern_return_t, UInt8)
    case keyNotFound(String)
    case unsupportedType(String)
    case privilegedRequired
    case authorizationCanceled
    case writeFailed(String)

    public var errorDescription: String? {
        switch self {
        case .serviceNotFound:
            return "AppleSMC kernel service not found"
        case .openFailed(let kr):
            return "Failed to open AppleSMC user client (code: \(kr))"
        case .callFailed(let kr, let res):
            return "SMC call failed (kr: \(kr), result: \(res))"
        case .keyNotFound(let key):
            return "SMC key not found: \(key)"
        case .unsupportedType(let type):
            return "Unsupported SMC data type: \(type)"
        case .privilegedRequired:
            return "Root privileges required to modify SMC fan registers"
        case .authorizationCanceled:
            return "Administrator authorization was canceled"
        case .writeFailed(let key):
            return "Failed to write SMC key: \(key)"
        }
    }
}

public struct SMCPortRail: Sendable, Equatable {
    public let channel: Int
    public let watts: Double

    public init(channel: Int, watts: Double) {
        self.channel = channel
        self.watts = watts
    }
}

public enum SMCPortOutputRails: Sendable, Equatable {
    case unavailable
    case measured(rails: [SMCPortRail], readAt: Date)
}

public struct SMCPowerReadings: Sendable, Equatable {
    public var systemWatts: Double?
    public var adapterInputWatts: Double?
    public var batteryVolts: Double?
    public var batteryAmps: Double?
    public var displayWatts: Double?
    public var socPackageWatts: Double?
    public var batteryTemperatureCelsius: Double?
    public var portRails: SMCPortOutputRails
    public var readAt: Date

    public init(
        systemWatts: Double? = nil,
        adapterInputWatts: Double? = nil,
        batteryVolts: Double? = nil,
        batteryAmps: Double? = nil,
        displayWatts: Double? = nil,
        socPackageWatts: Double? = nil,
        batteryTemperatureCelsius: Double? = nil,
        portRails: SMCPortOutputRails = .unavailable,
        readAt: Date = Date()
    ) {
        self.systemWatts = systemWatts
        self.adapterInputWatts = adapterInputWatts
        self.batteryVolts = batteryVolts
        self.batteryAmps = batteryAmps
        self.displayWatts = displayWatts
        self.socPackageWatts = socPackageWatts
        self.batteryTemperatureCelsius = batteryTemperatureCelsius
        self.portRails = portRails
        self.readAt = readAt
    }
}

public final class SMCService: @unchecked Sendable {
    public static let shared = SMCService()

    private let selector: UInt32 = 2
    private let cmdReadKeyInfo: UInt8 = 9
    private let cmdReadIndex: UInt8 = 8
    private let cmdReadBytes: UInt8 = 5
    private let cmdWriteBytes: UInt8 = 6

    private struct CachedHIDChannel {
        let index: Int
        let id: String
        let name: String
        let category: SensorCategory
    }

    private var connection: io_connect_t = 0
    private var isOpen = false
    private let lock = NSLock()
    private let hidLock = NSLock()
    private var cachedKeyInfo: [String: (dataSize: UInt32, dataType: String)] = [:]
    private var missingKeys: Set<String> = []
    private var fanBoundsCache: [Int: (minRPM: Float, maxRPM: Float)] = [:]
    private var cachedHIDServices: CFArray?
    private var cachedHIDChannels: [CachedHIDChannel] = []
    private var discoveredThermalKeys: [(key: String, label: String, category: SensorCategory)]?
    private var didAttemptThermalKeyDiscovery = false

    private typealias HIDClientCreateFunc = @convention(c) (CFAllocator?) -> Unmanaged<AnyObject>?
    private typealias HIDClientSetMatchingFunc = @convention(c) (UnsafeMutableRawPointer, CFDictionary) -> Void
    private typealias HIDClientCopyServicesFunc = @convention(c) (UnsafeMutableRawPointer) -> Unmanaged<CFArray>?
    private typealias HIDServiceCopyPropFunc = @convention(c) (UnsafeMutableRawPointer, CFString) -> Unmanaged<AnyObject>?
    private typealias HIDServiceCopyEventFunc = @convention(c) (UnsafeMutableRawPointer, Int64, Int32, Int64) -> Unmanaged<AnyObject>?
    private typealias HIDEventGetFloatFunc = @convention(c) (UnsafeMutableRawPointer, Int64) -> Double

    private var hidClient: AnyObject?
    private var hidCopyServices: HIDClientCopyServicesFunc?
    private var hidCopyProp: HIDServiceCopyPropFunc?
    private var hidCopyEvent: HIDServiceCopyEventFunc?
    private var hidGetFloat: HIDEventGetFloatFunc?

    public init() {
        setupHIDClient()
        _ = open()
    }

    deinit {
        close()
    }

    private func setupHIDClient() {
        guard let handle = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW) else { return }
        guard let symCreate = dlsym(handle, "IOHIDEventSystemClientCreate"),
              let symServices = dlsym(handle, "IOHIDEventSystemClientCopyServices"),
              let symProp = dlsym(handle, "IOHIDServiceClientCopyProperty"),
              let symCopyEvent = dlsym(handle, "IOHIDServiceClientCopyEvent"),
              let symGetFloat = dlsym(handle, "IOHIDEventGetFloatValue") else { return }

        let createClient = unsafeBitCast(symCreate, to: HIDClientCreateFunc.self)
        self.hidCopyServices = unsafeBitCast(symServices, to: HIDClientCopyServicesFunc.self)
        self.hidCopyProp = unsafeBitCast(symProp, to: HIDServiceCopyPropFunc.self)
        self.hidCopyEvent = unsafeBitCast(symCopyEvent, to: HIDServiceCopyEventFunc.self)
        self.hidGetFloat = unsafeBitCast(symGetFloat, to: HIDEventGetFloatFunc.self)
        let client = createClient(kCFAllocatorDefault)?.takeRetainedValue()
        if let client, let symSetMatching = dlsym(handle, "IOHIDEventSystemClientSetMatching") {
            let setMatching = unsafeBitCast(symSetMatching, to: HIDClientSetMatchingFunc.self)
            let matching: NSDictionary = [
                "PrimaryUsagePage": 0xff00,
                "PrimaryUsage": 5
            ]
            withExtendedLifetime(client) {
                let clientPtr = Unmanaged.passUnretained(client).toOpaque()
                setMatching(clientPtr, matching as CFDictionary)
            }
        }
        self.hidClient = client
    }

    public func open() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return openUnlocked()
    }

    private func openUnlocked() -> Bool {
        if isOpen && connection != 0 {
            return true
        }

        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return false }
        defer { IOObjectRelease(service) }

        var conn: io_connect_t = 0
        let kr = IOServiceOpen(service, mach_task_self_, 0, &conn)
        guard kr == kIOReturnSuccess else { return false }

        self.connection = conn
        self.isOpen = true
        return true
    }

    public func close() {
        lock.lock()
        defer { lock.unlock() }

        cachedFanCount = nil

        if isOpen && connection != 0 {
            IOServiceClose(connection)
            connection = 0
            isOpen = false
        }
    }

    public func fourCharCode(_ string: String) -> UInt32 {
        var result: UInt32 = 0
        for char in string.utf8.prefix(4) {
            result = (result << 8) | UInt32(char)
        }
        return result
    }

    public func stringFromFourCharCode(_ code: UInt32) -> String {
        let b0 = Character(UnicodeScalar((code >> 24) & 0xFF) ?? UnicodeScalar(32))
        let b1 = Character(UnicodeScalar((code >> 16) & 0xFF) ?? UnicodeScalar(32))
        let b2 = Character(UnicodeScalar((code >> 8) & 0xFF) ?? UnicodeScalar(32))
        let b3 = Character(UnicodeScalar(code & 0xFF) ?? UnicodeScalar(32))
        return String([b0, b1, b2, b3])
    }

    private func callSMC(input: inout SMCKeyData_t, output: inout SMCKeyData_t) -> kern_return_t {
        if !isOpen || connection == 0 {
            guard openUnlocked() else {
                return kIOReturnNotOpen
            }
        }
        let inSize = MemoryLayout<SMCKeyData_t>.stride
        var outSize = MemoryLayout<SMCKeyData_t>.stride
        var kr = IOConnectCallStructMethod(
            connection,
            selector,
            &input,
            inSize,
            &output,
            &outSize
        )
        if kr == kIOReturnNotOpen || kr == kIOReturnIPCError || kr == kIOReturnNoDevice {
            if connection != 0 {
                IOServiceClose(connection)
                connection = 0
            }
            isOpen = false
            if openUnlocked() {
                output = SMCKeyData_t()
                outSize = MemoryLayout<SMCKeyData_t>.stride
                kr = IOConnectCallStructMethod(
                    connection,
                    selector,
                    &input,
                    inSize,
                    &output,
                    &outSize
                )
            }
        }
        return kr
    }

    public func readKeyInfo(key: String) throws -> (dataSize: UInt32, dataType: String) {
        lock.lock()
        defer { lock.unlock() }
        return try readKeyInfoUnlocked(key: key)
    }

    private func readKeyInfoUnlocked(key: String) throws -> (dataSize: UInt32, dataType: String) {
        if missingKeys.contains(key) {
            throw SMCError.keyNotFound(key)
        }
        if let existing = cachedKeyInfo[key] {
            return existing
        }

        var inStruct = SMCKeyData_t()
        var outStruct = SMCKeyData_t()
        inStruct.key = fourCharCode(key)
        inStruct.data8 = cmdReadKeyInfo

        let kr = callSMC(input: &inStruct, output: &outStruct)
        guard kr == kIOReturnSuccess else {
            throw SMCError.callFailed(kr, outStruct.result)
        }
        guard outStruct.result == 0 else {
            missingKeys.insert(key)
            throw SMCError.keyNotFound(key)
        }

        let info = (outStruct.keyInfo.dataSize, stringFromFourCharCode(outStruct.keyInfo.dataType))
        cachedKeyInfo[key] = info
        return info
    }

    public func readKeyRaw(key: String) throws -> (bytes: [UInt8], dataType: String) {
        lock.lock()
        defer { lock.unlock() }

        let info = try readKeyInfoUnlocked(key: key)

        var inStruct = SMCKeyData_t()
        var outStruct = SMCKeyData_t()
        inStruct.key = fourCharCode(key)
        inStruct.keyInfo.dataSize = info.dataSize
        inStruct.data8 = cmdReadBytes

        let kr = callSMC(input: &inStruct, output: &outStruct)
        guard kr == kIOReturnSuccess else {
            throw SMCError.callFailed(kr, outStruct.result)
        }
        guard outStruct.result == 0 else {
            throw SMCError.keyNotFound(key)
        }

        var byteArray: [UInt8] = []
        withUnsafeBytes(of: outStruct.bytes) { rawBuffer in
            let count = min(Int(info.dataSize), rawBuffer.count)
            byteArray.reserveCapacity(count)
            for i in 0..<count {
                byteArray.append(rawBuffer[i])
            }
        }

        return (byteArray, info.dataType)
    }

    private func decodeFloat32(_ bytes: [UInt8]) -> Double? {
        guard bytes.count >= 4 else { return nil }
        let rawBits = bytes.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }
        let val = Float(bitPattern: UInt32(littleEndian: rawBits))
        guard val.isFinite else { return nil }
        return Double(val)
    }

    private func decodeFixedPoint(_ bytes: [UInt8], type: String) -> Double? {
        guard bytes.count >= 2, type.count == 4 else { return nil }
        let chars = Array(type)
        let isSigned = (chars[0] == "s" && chars[1] == "p")
        let isUnsigned = (chars[0] == "f" && chars[1] == "p")
        guard isSigned || isUnsigned, let fracBits = Int(String(chars[3]), radix: 16) else {
            return nil
        }
        let rawU16 = (UInt16(bytes[0]) << 8) | UInt16(bytes[1])
        let divisor = Double(1 << fracBits)
        if isSigned {
            return Double(Int16(bitPattern: rawU16)) / divisor
        }
        return Double(rawU16) / divisor
    }

    private func decodeIOFT(_ bytes: [UInt8]) -> Double? {
        guard bytes.count >= 8 else { return nil }
        let rawU64 = bytes.withUnsafeBytes { $0.loadUnaligned(as: UInt64.self) }
        let le = UInt64(littleEndian: rawU64)
        let val = Double(Int64(bitPattern: le)) / 65536.0
        return val.isFinite ? val : nil
    }

    public func readNumber(key: String) throws -> Double {
        let raw = try readKeyRaw(key: key)
        let bytes = raw.bytes
        let type = raw.dataType

        switch type {
        case "flt ":
            guard let val = decodeFloat32(bytes) else { throw SMCError.unsupportedType(type) }
            return val

        case "ioft":
            guard let val = decodeIOFT(bytes) else { throw SMCError.unsupportedType(type) }
            return val

        case "fpe2":
            guard bytes.count >= 2 else { throw SMCError.unsupportedType(type) }
            let rawVal = (UInt16(bytes[0]) << 8) | UInt16(bytes[1])
            return Double(rawVal) / 4.0

        case "sp78":
            guard bytes.count >= 2 else { throw SMCError.unsupportedType(type) }
            let rawVal = Int16(bitPattern: (UInt16(bytes[0]) << 8) | UInt16(bytes[1]))
            return Double(rawVal) / 256.0

        case "ui8 ", "flag":
            guard let b0 = bytes.first else { throw SMCError.unsupportedType(type) }
            return Double(b0)

        case "si8 ":
            guard let b0 = bytes.first else { throw SMCError.unsupportedType(type) }
            return Double(Int8(bitPattern: b0))

        case "ui16":
            guard bytes.count >= 2 else { throw SMCError.unsupportedType(type) }
            let val = (UInt16(bytes[0]) << 8) | UInt16(bytes[1])
            return Double(val)

        case "si16":
            guard bytes.count >= 2 else { throw SMCError.unsupportedType(type) }
            let val = Int16(bitPattern: (UInt16(bytes[0]) << 8) | UInt16(bytes[1]))
            return Double(val)

        case "ui32":
            guard bytes.count >= 4 else { throw SMCError.unsupportedType(type) }
            let val = (UInt32(bytes[0]) << 24) | (UInt32(bytes[1]) << 16) | (UInt32(bytes[2]) << 8) | UInt32(bytes[3])
            return Double(val)

        case "si32":
            guard bytes.count >= 4 else { throw SMCError.unsupportedType(type) }
            let rawVal = (UInt32(bytes[0]) << 24) | (UInt32(bytes[1]) << 16) | (UInt32(bytes[2]) << 8) | UInt32(bytes[3])
            return Double(Int32(bitPattern: rawVal))

        default:
            if let fixed = decodeFixedPoint(bytes, type: type) {
                return fixed
            }
            if bytes.count == 1 {
                return Double(bytes[0])
            } else if bytes.count == 2 {
                return Double((UInt16(bytes[0]) << 8) | UInt16(bytes[1]))
            } else if bytes.count == 4, let val = decodeFloat32(bytes) {
                return val
            }
            throw SMCError.unsupportedType(type)
        }
    }

    public func writeKeyRaw(key: String, bytes: [UInt8], dataType: String? = nil) throws {
        let keyInfo = try readKeyInfo(key: key)

        lock.lock()
        defer { lock.unlock() }

        var inStruct = SMCKeyData_t()
        var outStruct = SMCKeyData_t()
        inStruct.key = fourCharCode(key)
        inStruct.keyInfo.dataSize = keyInfo.dataSize
        let typeToUse = dataType ?? keyInfo.dataType
        inStruct.keyInfo.dataType = fourCharCode(typeToUse)
        inStruct.data8 = cmdWriteBytes

        var tupleBytes = SMCBytes32(
            0, 0, 0, 0, 0, 0, 0, 0,
            0, 0, 0, 0, 0, 0, 0, 0,
            0, 0, 0, 0, 0, 0, 0, 0,
            0, 0, 0, 0, 0, 0, 0, 0
        )

        withUnsafeMutableBytes(of: &tupleBytes) { buffer in
            for i in 0..<min(bytes.count, buffer.count) {
                buffer[i] = bytes[i]
            }
        }
        inStruct.bytes = tupleBytes

        let kr = callSMC(input: &inStruct, output: &outStruct)
        if kr == kIOReturnNotPrivileged || kr == -536870174 {
            throw SMCError.privilegedRequired
        }
        guard kr == kIOReturnSuccess, outStruct.result == 0 else {
            throw SMCError.callFailed(kr, outStruct.result)
        }
    }

    public func writeFanTargetRPM(fanIndex: Int, rpm: Float) throws {
        let key = "F\(fanIndex)Tg"
        guard fanIndex >= 0 && fanIndex < 16 else {
            throw SMCError.keyNotFound(key)
        }
        guard rpm.isFinite else {
            throw SMCError.writeFailed(key)
        }

        let rawMin = (try? Float(readNumber(key: "F\(fanIndex)Mn"))) ?? 1200.0
        let rawMax = (try? Float(readNumber(key: "F\(fanIndex)Mx"))) ?? 6800.0
        let minR = rawMin.isFinite ? max(0.0, rawMin) : 1200.0
        let maxR = rawMax.isFinite ? max(minR + 100.0, rawMax) : max(minR + 100.0, 6800.0)
        let safeRPM: Float = (rpm <= 1.0) ? 0.0 : max(minR, min(rpm, maxR))

        let info = try readKeyInfo(key: key)

        var bytes: [UInt8] = []
        if info.dataType == "flt " {
            var bits = safeRPM.bitPattern.littleEndian
            withUnsafeBytes(of: &bits) { buffer in
                bytes = Array(buffer)
            }
        } else if info.dataType == "fpe2" {
            let scaled = max(0.0, min(Double(safeRPM) * 4.0, Double(UInt16.max)))
            let encoded = UInt16(scaled.rounded())
            bytes = [UInt8((encoded >> 8) & 0xFF), UInt8(encoded & 0xFF)]
        } else {
            let clamped = max(0.0, min(Double(safeRPM), Double(UInt16.max)))
            let encoded = UInt16(clamped.rounded())
            bytes = [UInt8((encoded >> 8) & 0xFF), UInt8(encoded & 0xFF)]
        }

        try writeKeyRaw(key: key, bytes: bytes, dataType: info.dataType)
    }

    public func writeFanMode(fanIndex: Int, mode: FanMode) throws {
        let key = "F\(fanIndex)Md"
        guard fanIndex >= 0 && fanIndex < 16 else {
            throw SMCError.keyNotFound(key)
        }

        var success = false
        var lastErr: Error?

        if (try? readKeyInfo(key: key)) != nil {
            let byteVal: UInt8 = (mode == .manual) ? 1 : 0
            do {
                try writeKeyRaw(key: key, bytes: [byteVal], dataType: "ui8 ")
                success = true
            } catch {
                if mode == .manual,
                   (try? readKeyInfo(key: "Ftst")) != nil,
                   (try? writeKeyRaw(key: "Ftst", bytes: [1], dataType: "ui8 ")) != nil {
                    for _ in 0..<18 {
                        usleep(400_000)
                        if (try? writeKeyRaw(key: key, bytes: [1], dataType: "ui8 ")) != nil {
                            success = true
                            break
                        }
                    }
                }
                if !success {
                    lastErr = error
                }
            }
        }

        let fsKey = "FS! "
        if let fsNum = try? readNumber(key: fsKey), fsNum.isFinite {
            let clampedFS = max(0.0, min(fsNum, Double(UInt16.max)))
            var mask = UInt16(clampedFS)
            if mode == .manual {
                mask |= UInt16(1 << fanIndex)
            } else {
                mask &= ~UInt16(1 << fanIndex)
            }
            let bytes = [UInt8((mask >> 8) & 0xFF), UInt8(mask & 0xFF)]
            do {
                try writeKeyRaw(key: fsKey, bytes: bytes, dataType: "ui16")
                success = true
            } catch {
                lastErr = error
            }
        }

        if !success {
            throw lastErr ?? SMCError.keyNotFound(key)
        }
    }

    private var cachedFanCount: Int?

    public func readFanCount() -> Int {
        lock.lock()
        let cached = cachedFanCount
        lock.unlock()
        if let cached { return cached }

        if let count = try? readNumber(key: "FNum"), count.isFinite {
            let res = max(0, min(16, Int(count)))
            if res > 0 {
                lock.lock()
                cachedFanCount = res
                lock.unlock()
            }
            return res
        }
        return 0
    }

    public func readFans() -> [FanInfo] {
        let count = readFanCount()
        guard count > 0 else { return [] }

        let fsMask: Int = {
            if let fsVal = try? readNumber(key: "FS! "), fsVal.isFinite {
                return Int(max(0.0, min(fsVal, Double(UInt16.max))))
            }
            return 0
        }()

        var list: [FanInfo] = []
        for i in 0..<count {
            let rawCurrent = (try? Float(readNumber(key: "F\(i)Ac"))) ?? 0.0
            let current = rawCurrent.isFinite ? max(0.0, rawCurrent) : 0.0

            let bounds: (minRPM: Float, maxRPM: Float) = {
                lock.lock()
                let existing = fanBoundsCache[i]
                lock.unlock()
                if let existing { return existing }

                let rawMin = (try? Float(readNumber(key: "F\(i)Mn"))) ?? 1200.0
                let rawMax = (try? Float(readNumber(key: "F\(i)Mx"))) ?? 6500.0
                let minR = rawMin.isFinite ? max(0.0, rawMin) : 1200.0
                let maxR = rawMax.isFinite ? max(minR + 100.0, rawMax) : max(minR + 100.0, 6500.0)
                let computed = (minR, maxR)
                lock.lock()
                fanBoundsCache[i] = computed
                lock.unlock()
                return computed
            }()

            let minR = bounds.minRPM
            let maxR = bounds.maxRPM
            let rawTarget = (try? Float(readNumber(key: "F\(i)Tg"))) ?? minR
            let target = rawTarget.isFinite ? max(0.0, rawTarget) : minR

            let isManual: Bool
            if let modeNum = try? readNumber(key: "F\(i)Md"), modeNum.isFinite {
                isManual = (Int(modeNum) != 0)
            } else {
                isManual = (i < 16) && ((fsMask & (1 << i)) != 0)
            }
            let mode: FanMode = isManual ? .manual : .auto

            let name: String
            if count == 1 {
                name = "Main Fan"
            } else if i == 0 {
                name = "Left Fan (CPU)"
            } else if i == 1 {
                name = "Right Fan (GPU)"
            } else {
                name = "Fan \(i + 1)"
            }

            list.append(FanInfo(
                id: i,
                name: name,
                currentRPM: current,
                minRPM: minR,
                maxRPM: maxR,
                targetRPM: target,
                mode: mode,
                isForced: isManual
            ))
        }
        return list
    }

    public func readThermalSensors(onlyPrimaryCategories: Bool = false) -> [ThermalSensor] {
        var results: [ThermalSensor] = []

        hidLock.lock()
        if let client = self.hidClient,
           let copyServices = self.hidCopyServices,
           let copyProp = self.hidCopyProp,
           let copyEvent = self.hidCopyEvent,
           let getFloat = self.hidGetFloat {
            withExtendedLifetime(client) {
                if self.cachedHIDServices == nil {
                    let clientPtr = Unmanaged.passUnretained(client).toOpaque()
                    if let services = copyServices(clientPtr)?.takeRetainedValue() {
                        self.cachedHIDServices = services
                        let serviceCount = CFArrayGetCount(services)
                        var channels: [CachedHIDChannel] = []
                        channels.reserveCapacity(serviceCount)
                        for i in 0..<serviceCount {
                            guard let service = CFArrayGetValueAtIndex(services, i) else { continue }
                            let rawService = UnsafeMutableRawPointer(mutating: service)
                            let product = (copyProp(rawService, "Product" as CFString)?.takeRetainedValue() as? String) ?? "Sensor \(i)"
                            let lower = product.lowercased()
                            let category: SensorCategory
                            if lower.contains("die") || lower.contains("cpu") || lower.contains("core") || lower.contains("pacc") || lower.contains("eacc") || lower.contains("soc mtr") {
                                category = .cpu
                            } else if lower.contains("gpu") {
                                category = .gpu
                            } else if lower.contains("ane") || lower.contains("npu") || lower.contains("neural") {
                                category = .ane
                            } else if lower.contains("batt") || lower.contains("gas gauge") {
                                category = .battery
                            } else if lower.contains("nand") || lower.contains("storage") || lower.contains("ssd") {
                                category = .storage
                            } else {
                                category = .system
                            }
                            channels.append(CachedHIDChannel(index: i, id: "hid_\(i)", name: product, category: category))
                        }
                        self.cachedHIDChannels = channels
                    }
                }

                if let services = self.cachedHIDServices {
                    let serviceCount = CFArrayGetCount(services)
                    for ch in self.cachedHIDChannels where ch.index < serviceCount {
                        if onlyPrimaryCategories && ch.category != .cpu && ch.category != .gpu && ch.category != .ane {
                            continue
                        }
                        guard let service = CFArrayGetValueAtIndex(services, ch.index) else { continue }
                        let rawService = UnsafeMutableRawPointer(mutating: service)
                        if let event = copyEvent(rawService, 15, 0, 0)?.takeRetainedValue() {
                            let temp = withExtendedLifetime(event) {
                                let eventPtr = Unmanaged.passUnretained(event).toOpaque()
                                return getFloat(eventPtr, 15 << 16)
                            }
                            if temp.isFinite && temp > 15.0 && temp < 135.0 {
                                results.append(ThermalSensor(
                                    id: ch.id,
                                    name: ch.name,
                                    temperature: temp,
                                    category: ch.category
                                ))
                            }
                        }
                    }
                }
            }
        }
        hidLock.unlock()

        // Fall back to cross-generation Apple Silicon (M1–M4) & Intel SMC thermal keys when HID yields no CPU sensors
        if results.isEmpty || !results.contains(where: { $0.category == .cpu }) {
            let smcKeys: [(String, String, SensorCategory)] = [
                // M1 / M2 / M4 Performance & Efficiency Cores
                ("Tp01", "CPU P-Core 1", .cpu),
                ("Tp05", "CPU P-Core 2", .cpu),
                ("Tp09", "CPU P-Core 3", .cpu),
                ("Tp0D", "CPU P-Core 4", .cpu),
                ("Tp0H", "CPU P-Core 5", .cpu),
                ("Tp0L", "CPU P-Core 6", .cpu),
                ("Tp0P", "CPU P-Core 7", .cpu),
                ("Tp0V", "CPU P-Core 8", .cpu),
                ("Tp0X", "CPU P-Core 9", .cpu),
                ("Tp0Y", "CPU P-Core 10", .cpu),
                ("Tp0b", "CPU P-Core 11", .cpu),
                ("Tp0e", "CPU P-Core 12", .cpu),
                ("Tp1h", "CPU E-Core 1", .cpu),
                ("Tp1t", "CPU E-Core 2", .cpu),
                ("Tp1p", "CPU E-Core 3", .cpu),
                ("Tp1l", "CPU E-Core 4", .cpu),
                ("Tp0T", "CPU E-Core", .cpu),
                // M3 / M4 Efficiency & Performance Cores
                ("Te05", "CPU E-Core 1", .cpu),
                ("Te09", "CPU E-Core 2", .cpu),
                ("Te0H", "CPU E-Core 3", .cpu),
                ("Te0L", "CPU E-Core 4", .cpu),
                ("Te0P", "CPU E-Core 5", .cpu),
                ("Te0S", "CPU E-Core 6", .cpu),
                ("Tf04", "CPU P-Core 1", .cpu),
                ("Tf09", "CPU P-Core 2", .cpu),
                ("Tf0A", "CPU P-Core 3", .cpu),
                ("Tf0B", "CPU P-Core 4", .cpu),
                ("Tf0D", "CPU P-Core 5", .cpu),
                ("Tf0E", "CPU P-Core 6", .cpu),
                ("Tf44", "CPU P-Core 7", .cpu),
                ("Tf49", "CPU P-Core 8", .cpu),
                // M1 / M2 / M3 / M4 GPU Cores
                ("Tg05", "GPU Core 1", .gpu),
                ("Tg0D", "GPU Core 2", .gpu),
                ("Tg0G", "GPU Core 1", .gpu),
                ("Tg0H", "GPU Core 2", .gpu),
                ("Tg0K", "GPU Core 3", .gpu),
                ("Tg0L", "GPU Core 4", .gpu),
                ("Tg0T", "GPU Core 5", .gpu),
                ("Tg0d", "GPU Core 6", .gpu),
                ("Tg0e", "GPU Core 7", .gpu),
                ("Tg0f", "GPU Core 1", .gpu),
                ("Tg0j", "GPU Core 8", .gpu),
                ("Tg0k", "GPU Core 9", .gpu),
                ("Tg1U", "GPU Core 10", .gpu),
                ("Tg1k", "GPU Core 11", .gpu),
                ("Tf14", "GPU Core 1", .gpu),
                ("Tf18", "GPU Core 2", .gpu),
                ("Tf19", "GPU Core 3", .gpu),
                ("Tf1A", "GPU Core 4", .gpu),
                // Intel CPU / GPU / System
                ("Tc0c", "CPU Core Cluster", .cpu),
                ("TC0D", "CPU Die", .cpu),
                ("TC0P", "CPU Proximity", .cpu),
                ("TG0D", "GPU Die", .gpu),
                ("TG0P", "GPU Proximity", .gpu),
                ("Tm0P", "Memory Proximity", .system),
                ("TB0T", "Battery Temp", .battery),
                ("TH0a", "SSD Temp", .storage)
            ]

            for (key, label, cat) in smcKeys {
                if onlyPrimaryCategories && cat != .cpu && cat != .gpu && cat != .ane {
                    continue
                }
                if let temp = try? readNumber(key: key), temp.isFinite && temp > 10.0 && temp < 130.0 {
                    results.append(ThermalSensor(
                        id: "smc_\(key)",
                        name: label,
                        temperature: temp,
                        category: cat
                    ))
                }
            }

            if !results.contains(where: { $0.category == .cpu }) {
                let dynamicKeys = discoverSMCThermalKeysIfNeeded()
                for item in dynamicKeys {
                    if onlyPrimaryCategories && item.category != .cpu && item.category != .gpu && item.category != .ane {
                        continue
                    }
                    if let temp = try? readNumber(key: item.key), temp.isFinite && temp > 10.0 && temp < 130.0 {
                        results.append(ThermalSensor(
                            id: "smc_\(item.key)",
                            name: item.label,
                            temperature: temp,
                            category: item.category
                        ))
                    }
                }
            }
        }

        return results
    }

    private func discoverSMCThermalKeysIfNeeded() -> [(key: String, label: String, category: SensorCategory)] {
        lock.lock()
        if didAttemptThermalKeyDiscovery {
            let cached = discoveredThermalKeys ?? []
            lock.unlock()
            return cached
        }
        didAttemptThermalKeyDiscovery = true
        lock.unlock()

        guard let rawCount = try? readNumber(key: "#KEY"), rawCount.isFinite else {
            return []
        }
        let totalKeys = min(Int(rawCount), 4096)
        guard totalKeys > 0 else { return [] }

        var found: [(key: String, label: String, category: SensorCategory)] = []
        for idx in 0..<totalKeys {
            lock.lock()
            var inStruct = SMCKeyData_t()
            var outStruct = SMCKeyData_t()
            inStruct.data8 = cmdReadIndex
            inStruct.data32 = UInt32(idx)
            let kr = callSMC(input: &inStruct, output: &outStruct)
            lock.unlock()
            guard kr == kIOReturnSuccess, outStruct.result == 0 else { continue }

            let keyStr = stringFromFourCharCode(outStruct.key)
            guard keyStr.hasPrefix("T") else { continue }
            let cat: SensorCategory
            let label: String
            if keyStr.hasPrefix("Tp") || keyStr.hasPrefix("Te") || keyStr.hasPrefix("Tf") || keyStr.hasPrefix("TC") || keyStr.hasPrefix("Tc") {
                cat = .cpu
                label = "CPU (\(keyStr))"
            } else if keyStr.hasPrefix("Tg") || keyStr.hasPrefix("TG") {
                cat = .gpu
                label = "GPU (\(keyStr))"
            } else if keyStr.hasPrefix("TB") {
                cat = .battery
                label = "Battery (\(keyStr))"
            } else if keyStr.hasPrefix("TH") {
                cat = .storage
                label = "Storage (\(keyStr))"
            } else {
                continue
            }
            guard let info = try? readKeyInfo(key: keyStr),
                  info.dataType == "flt " || info.dataType == "sp78" else { continue }
            if let temp = try? readNumber(key: keyStr), temp.isFinite && temp > 10.0 && temp < 130.0 {
                found.append((key: keyStr, label: label, category: cat))
            }
        }

        lock.lock()
        discoveredThermalKeys = found
        lock.unlock()
        return found
    }

    private func readCachedKeyRawUnlocked(key: String) -> (acknowledged: Bool, bytes: [UInt8], dataType: String) {
        if missingKeys.contains(key) {
            return (false, [], "")
        }

        let info: (dataSize: UInt32, dataType: String)
        if let existing = cachedKeyInfo[key] {
            info = existing
        } else {
            var inInfo = SMCKeyData_t()
            var outInfo = SMCKeyData_t()
            inInfo.key = fourCharCode(key)
            inInfo.data8 = cmdReadKeyInfo

            let krInfo = callSMC(input: &inInfo, output: &outInfo)
            guard krInfo == kIOReturnSuccess else {
                return (false, [], "")
            }
            guard outInfo.result == 0 else {
                missingKeys.insert(key)
                return (false, [], "")
            }
            let fetched = (outInfo.keyInfo.dataSize, stringFromFourCharCode(outInfo.keyInfo.dataType))
            cachedKeyInfo[key] = fetched
            info = fetched
        }

        var inRead = SMCKeyData_t()
        var outRead = SMCKeyData_t()
        inRead.key = fourCharCode(key)
        inRead.keyInfo.dataSize = info.dataSize
        inRead.data8 = cmdReadBytes

        let krRead = callSMC(input: &inRead, output: &outRead)
        guard krRead == kIOReturnSuccess, outRead.result == 0 else {
            return (true, [], info.dataType)
        }

        var byteArray: [UInt8] = []
        withUnsafeBytes(of: outRead.bytes) { rawBuffer in
            let count = min(Int(info.dataSize), rawBuffer.count)
            byteArray.reserveCapacity(count)
            for i in 0..<count {
                byteArray.append(rawBuffer[i])
            }
        }
        return (true, byteArray, info.dataType)
    }

    private func decodePowerScalarUnlocked(key: String) -> (acknowledged: Bool, value: Double?) {
        let raw = readCachedKeyRawUnlocked(key: key)
        guard raw.acknowledged else { return (false, nil) }
        let bytes = raw.bytes
        let val: Double?
        switch raw.dataType {
        case "flt ":
            val = decodeFloat32(bytes)
        case "fpe2":
            if bytes.count >= 2 {
                let raw16 = (UInt16(bytes[0]) << 8) | UInt16(bytes[1])
                val = Double(raw16) / 4.0
            } else {
                val = nil
            }
        case "sp78":
            if bytes.count >= 2 {
                let raw16 = Int16(bitPattern: (UInt16(bytes[0]) << 8) | UInt16(bytes[1]))
                val = Double(raw16) / 256.0
            } else {
                val = nil
            }
        default:
            val = nil
        }
        if let v = val, v.isFinite {
            return (true, v)
        }
        return (true, nil)
    }

    /// Read-only AppleSMC power & battery telemetry (`PSTR`, `PDTR`, `PDBR`/`PBLR`, `PHPC`, `B0AC`, `B0AV`, `TB0T`, `D1`–`D4`).
    /// Never writes any key and requires zero privileges.
    public func readPowerAndBatterySensors() -> SMCPowerReadings {
        let readAt = Date()
        lock.lock()
        defer { lock.unlock() }

        var readings = SMCPowerReadings(readAt: readAt)

        if let pstr = decodePowerScalarUnlocked(key: "PSTR").value, pstr > 0, pstr <= 1_000 {
            readings.systemWatts = pstr
        }
        if let pdtr = decodePowerScalarUnlocked(key: "PDTR").value, (0...1_000).contains(pdtr) {
            readings.adapterInputWatts = pdtr
        }

        let pdbr = decodePowerScalarUnlocked(key: "PDBR")
        if pdbr.acknowledged {
            if let w = pdbr.value, (0...150).contains(w) {
                readings.displayWatts = w
            }
        } else if let pblr = decodePowerScalarUnlocked(key: "PBLR").value, (0...150).contains(pblr) {
            readings.displayWatts = pblr
        }

        if let phpc = decodePowerScalarUnlocked(key: "PHPC").value, (0...500).contains(phpc) {
            readings.socPackageWatts = phpc
        }

        #if arch(arm64)
        let b0avRaw = readCachedKeyRawUnlocked(key: "B0AV")
        let b0acRaw = readCachedKeyRawUnlocked(key: "B0AC")
        var decodedVolts: Double? = nil
        var decodedAmps: Double? = nil

        if b0avRaw.acknowledged {
            if b0avRaw.dataType == "ui16", b0avRaw.bytes.count >= 2 {
                let raw16 = UInt16(b0avRaw.bytes[0]) | (UInt16(b0avRaw.bytes[1]) << 8)
                let v = Double(raw16) / 1_000.0
                if v.isFinite, (1.0...30.0).contains(v) { decodedVolts = v }
            } else if b0avRaw.dataType == "flt ", let v = decodeFloat32(b0avRaw.bytes), (1.0...30.0).contains(v) {
                decodedVolts = v
            }
        }
        if b0acRaw.acknowledged {
            if b0acRaw.dataType == "si16", b0acRaw.bytes.count >= 2 {
                let raw16 = UInt16(b0acRaw.bytes[0]) | (UInt16(b0acRaw.bytes[1]) << 8)
                let a = Double(Int16(bitPattern: raw16)) / 1_000.0
                if a.isFinite, abs(a) <= 30.0 { decodedAmps = a }
            } else if b0acRaw.dataType == "flt ", let a = decodeFloat32(b0acRaw.bytes), abs(a) <= 30.0 {
                decodedAmps = a
            }
        }
        if let v = decodedVolts, let a = decodedAmps {
            readings.batteryVolts = v
            readings.batteryAmps = a
        }
        #endif

        let tb0t = decodePowerScalarUnlocked(key: "TB0T")
        if let temp = tb0t.value, (-20.0...80.0).contains(temp) {
            readings.batteryTemperatureCelsius = temp
        }

        var rails: [SMCPortRail] = []
        var anyPortAnswered = false
        for channel in 1...4 {
            let vRes = decodePowerScalarUnlocked(key: "D\(channel)JV")
            let iRes = decodePowerScalarUnlocked(key: "D\(channel)JI")
            if vRes.acknowledged || iRes.acknowledged {
                anyPortAnswered = true
            }
            if let v = vRes.value, let i = iRes.value {
                let w = v * i
                if w.isFinite, (0...150).contains(w) {
                    rails.append(SMCPortRail(channel: channel, watts: w))
                }
            }
        }
        readings.portRails = anyPortAnswered ? .measured(rails: rails, readAt: readAt) : .unavailable

        return readings
    }

    public func readSystemWattsOnly() -> Double? {
        lock.lock()
        defer { lock.unlock() }
        if let pstr = decodePowerScalarUnlocked(key: "PSTR").value, pstr > 0, pstr <= 1_000 {
            return pstr
        }
        return nil
    }

    public func readLightweightPowerSample() -> (systemWatts: Double?, adapterInputWatts: Double?, batteryTemperatureCelsius: Double?) {
        lock.lock()
        defer { lock.unlock() }
        let sysW: Double? = {
            if let pstr = decodePowerScalarUnlocked(key: "PSTR").value, pstr > 0, pstr <= 1_000 {
                return pstr
            }
            return nil
        }()
        let inW: Double? = {
            if let pdtr = decodePowerScalarUnlocked(key: "PDTR").value, (0...1_000).contains(pdtr) {
                return pdtr
            }
            return nil
        }()
        let batTemp: Double? = {
            if let temp = decodePowerScalarUnlocked(key: "TB0T").value, (-20.0...80.0).contains(temp) {
                return temp
            }
            return nil
        }()
        return (sysW, inW, batTemp)
    }

    public func readSnapshot(includeThermalSensors: Bool = true, onlyPrimaryThermalCategories: Bool = false) -> TelemetrySnapshot {
        let fans = readFans()
        let sensors = includeThermalSensors ? readThermalSensors(onlyPrimaryCategories: onlyPrimaryThermalCategories) : []
        return TelemetrySnapshot(fans: fans, sensors: sensors, timestamp: Date())
    }
}
