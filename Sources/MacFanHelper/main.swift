import Foundation
import IOKit
import Darwin

public struct SMCVersion {
    public var major: UInt8 = 0
    public var minor: UInt8 = 0
    public var build: UInt8 = 0
    public var reserved: UInt8 = 0
    public var release: UInt16 = 0
    public init() {}
}

public struct SMCPLimitData {
    public var version: UInt16 = 0
    public var length: UInt16 = 0
    public var cpuPLimit: UInt32 = 0
    public var gpuPLimit: UInt32 = 0
    public var memPLimit: UInt32 = 0
    public init() {}
}

public struct SMCKeyInfoData {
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

public struct SMCKeyData_t {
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

final class DirectSMCOperator {
    private var connection: io_connect_t = 0
    private let lock = NSLock()

    init() {
        _ = openConnection()
    }

    deinit {
        closeConnection()
    }

    private func openConnection() -> Bool {
        if connection != 0 { return true }
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return false }
        defer { IOObjectRelease(service) }

        var conn: io_connect_t = 0
        let kr = IOServiceOpen(service, mach_task_self_, 0, &conn)
        guard kr == kIOReturnSuccess else { return false }
        self.connection = conn
        return true
    }

    private func closeConnection() {
        if connection != 0 {
            IOServiceClose(connection)
            connection = 0
        }
    }

    private func fourCharCode(_ s: String) -> UInt32 {
        var res: UInt32 = 0
        for b in s.utf8.prefix(4) {
            res = (res << 8) | UInt32(b)
        }
        return res
    }

    private func stringFromFourCharCode(_ code: UInt32) -> String {
        let b0 = Character(UnicodeScalar((code >> 24) & 0xFF) ?? UnicodeScalar(32))
        let b1 = Character(UnicodeScalar((code >> 16) & 0xFF) ?? UnicodeScalar(32))
        let b2 = Character(UnicodeScalar((code >> 8) & 0xFF) ?? UnicodeScalar(32))
        let b3 = Character(UnicodeScalar(code & 0xFF) ?? UnicodeScalar(32))
        return String([b0, b1, b2, b3])
    }

    func readKeyInfo(key: String) -> (dataSize: UInt32, dataType: String)? {
        lock.lock()
        defer { lock.unlock() }

        guard openConnection() else { return nil }
        var inStruct = SMCKeyData_t()
        var outStruct = SMCKeyData_t()
        inStruct.key = fourCharCode(key)
        inStruct.data8 = 9 // SMC_CMD_READ_KEYINFO

        let inSize = MemoryLayout<SMCKeyData_t>.stride
        var outSize = MemoryLayout<SMCKeyData_t>.stride
        let kr = IOConnectCallStructMethod(connection, 2, &inStruct, inSize, &outStruct, &outSize)
        guard kr == kIOReturnSuccess, outStruct.result == 0 else { return nil }

        let typeStr = stringFromFourCharCode(outStruct.keyInfo.dataType)
        return (outStruct.keyInfo.dataSize, typeStr)
    }

    func readNumber(key: String) -> Double? {
        guard let info = readKeyInfo(key: key) else { return nil }

        lock.lock()
        defer { lock.unlock() }

        guard openConnection() else { return nil }
        var inStruct = SMCKeyData_t()
        var outStruct = SMCKeyData_t()
        inStruct.key = fourCharCode(key)
        inStruct.keyInfo.dataSize = info.dataSize
        inStruct.data8 = 5 // SMC_CMD_READ_BYTES

        let inSize = MemoryLayout<SMCKeyData_t>.stride
        var outSize = MemoryLayout<SMCKeyData_t>.stride
        let kr = IOConnectCallStructMethod(connection, 2, &inStruct, inSize, &outStruct, &outSize)
        guard kr == kIOReturnSuccess, outStruct.result == 0 else { return nil }

        var byteArray: [UInt8] = []
        withUnsafeBytes(of: outStruct.bytes) { rawBuffer in
            let count = min(Int(info.dataSize), rawBuffer.count)
            for i in 0..<count {
                byteArray.append(rawBuffer[i])
            }
        }

        func decodeFloat32(_ buf: [UInt8]) -> Double? {
            guard buf.count >= 4 else { return nil }
            let rawBits = buf.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }
            let val = Float(bitPattern: UInt32(littleEndian: rawBits))
            guard val.isFinite else { return nil }
            return Double(val)
        }

        switch info.dataType {
        case "flt ":
            return decodeFloat32(byteArray)
        case "fpe2":
            guard byteArray.count >= 2 else { return nil }
            let rawVal = (UInt16(byteArray[0]) << 8) | UInt16(byteArray[1])
            return Double(rawVal) / 4.0
        case "sp78":
            guard byteArray.count >= 2 else { return nil }
            let rawVal = Int16(bitPattern: (UInt16(byteArray[0]) << 8) | UInt16(byteArray[1]))
            return Double(rawVal) / 256.0
        case "ui8 ", "flag":
            guard let b0 = byteArray.first else { return nil }
            return Double(b0)
        case "si8 ":
            guard let b0 = byteArray.first else { return nil }
            return Double(Int8(bitPattern: b0))
        case "ui16":
            guard byteArray.count >= 2 else { return nil }
            return Double((UInt16(byteArray[0]) << 8) | UInt16(byteArray[1]))
        case "si16":
            guard byteArray.count >= 2 else { return nil }
            return Double(Int16(bitPattern: (UInt16(byteArray[0]) << 8) | UInt16(byteArray[1])))
        case "ui32":
            guard byteArray.count >= 4 else { return nil }
            let val = (UInt32(byteArray[0]) << 24) | (UInt32(byteArray[1]) << 16) | (UInt32(byteArray[2]) << 8) | UInt32(byteArray[3])
            return Double(val)
        case "si32":
            guard byteArray.count >= 4 else { return nil }
            let rawVal = (UInt32(byteArray[0]) << 24) | (UInt32(byteArray[1]) << 16) | (UInt32(byteArray[2]) << 8) | UInt32(byteArray[3])
            return Double(Int32(bitPattern: rawVal))
        default:
            if byteArray.count == 1 { return Double(byteArray[0]) }
            if byteArray.count == 2 { return Double((UInt16(byteArray[0]) << 8) | UInt16(byteArray[1])) }
            if byteArray.count == 4 { return decodeFloat32(byteArray) }
            return nil
        }
    }

    func readFanCount() -> Int {
        if let count = readNumber(key: "FNum"), count.isFinite {
            return max(0, min(16, Int(count)))
        }
        return 0
    }

    func writeRaw(key: String, bytes: [UInt8], dataType: String? = nil) -> Bool {
        lock.lock()
        defer { lock.unlock() }

        guard openConnection() else { return false }

        // Step 1: Read key info
        var inStruct = SMCKeyData_t()
        var outStruct = SMCKeyData_t()
        inStruct.key = fourCharCode(key)
        inStruct.data8 = 9 // SMC_CMD_READ_KEYINFO

        var inSize = MemoryLayout<SMCKeyData_t>.stride
        var outSize = MemoryLayout<SMCKeyData_t>.stride
        let kr1 = IOConnectCallStructMethod(connection, 2, &inStruct, inSize, &outStruct, &outSize)
        guard kr1 == kIOReturnSuccess, outStruct.result == 0 else { return false }

        // Step 2: Prepare write command
        let preservedKeyInfo = outStruct.keyInfo
        inStruct = SMCKeyData_t()
        outStruct = SMCKeyData_t()
        inStruct.key = fourCharCode(key)
        inStruct.keyInfo = preservedKeyInfo
        if let explicitType = dataType {
            inStruct.keyInfo.dataType = fourCharCode(explicitType)
        }
        inStruct.data8 = 6 // SMC_CMD_WRITE_BYTES

        var b32 = SMCBytes32(
            0,0,0,0, 0,0,0,0, 0,0,0,0, 0,0,0,0,
            0,0,0,0, 0,0,0,0, 0,0,0,0, 0,0,0,0
        )
        withUnsafeMutableBytes(of: &b32) { buf in
            for i in 0..<min(bytes.count, buf.count) {
                buf[i] = bytes[i]
            }
        }
        inStruct.bytes = b32

        // Reset buffer size parameters before second call
        inSize = MemoryLayout<SMCKeyData_t>.stride
        outSize = MemoryLayout<SMCKeyData_t>.stride
        let kr2 = IOConnectCallStructMethod(connection, 2, &inStruct, inSize, &outStruct, &outSize)
        return kr2 == kIOReturnSuccess && outStruct.result == 0
    }

    func setFanRPM(index: Int, rpm: Float) -> Bool {
        guard index >= 0 && index < 16, rpm.isFinite else { return false }

        // Ensure manual mode is active
        guard setFanMode(index: index, mode: 1) else { return false }

        let targetKey = "F\(index)Tg"
        guard let info = readKeyInfo(key: targetKey) else { return false }

        // Read and clamp to hardware limits (0 RPM allowed for complete fan stop)
        let rawMin = Float(readNumber(key: "F\(index)Mn") ?? 1200.0)
        let rawMax = Float(readNumber(key: "F\(index)Mx") ?? 6800.0)
        let minRPM = rawMin.isFinite ? max(0.0, rawMin) : 1200.0
        let maxRPM = rawMax.isFinite ? max(minRPM + 100.0, rawMax) : max(minRPM + 100.0, 6800.0)
        let safeRPM: Float = (rpm <= 1.0) ? 0.0 : max(minRPM, min(rpm, maxRPM))

        if info.dataType == "flt " {
            var bits = safeRPM.bitPattern.littleEndian
            var bytes: [UInt8] = []
            withUnsafeBytes(of: &bits) { bytes = Array($0) }
            return writeRaw(key: targetKey, bytes: bytes, dataType: "flt ")
        } else if info.dataType == "fpe2" {
            let scaled = max(0.0, min(Double(safeRPM) * 4.0, Double(UInt16.max)))
            let encoded = UInt16(scaled.rounded())
            let bytes = [UInt8((encoded >> 8) & 0xFF), UInt8(encoded & 0xFF)]
            return writeRaw(key: targetKey, bytes: bytes, dataType: "fpe2")
        } else {
            let clamped = max(0.0, min(Double(safeRPM), Double(UInt16.max)))
            let encoded = UInt16(clamped.rounded())
            let bytes = [UInt8((encoded >> 8) & 0xFF), UInt8(encoded & 0xFF)]
            return writeRaw(key: targetKey, bytes: bytes, dataType: info.dataType)
        }
    }

    private func setThermalMonitorUnlock(_ unlocked: Bool) -> Bool {
        guard readKeyInfo(key: "Ftst") != nil else { return false }
        return writeRaw(key: "Ftst", bytes: [unlocked ? 1 : 0], dataType: "ui8 ")
    }

    func setFanMode(index: Int, mode: Int) -> Bool {
        guard index >= 0 && index < 16 else { return false }
        var modeSuccess = false

        // Apple Silicon & modern Intel: F{index}Md (ui8)
        let modeKey = "F\(index)Md"
        if readKeyInfo(key: modeKey) != nil {
            let byteVal: UInt8 = (mode == 1) ? 1 : 0
            if writeRaw(key: modeKey, bytes: [byteVal], dataType: "ui8 ") {
                modeSuccess = true
            } else if mode == 1, setThermalMonitorUnlock(true) {
                // M3/M4 Macs require Ftst=1 for thermalmonitord to release fan control.
                for _ in 0..<12 {
                    usleep(400_000)
                    if writeRaw(key: modeKey, bytes: [1], dataType: "ui8 ") {
                        modeSuccess = true
                        break
                    }
                }
            }
        }

        // Intel fallback / bitmask: FS! (ui16 bitmask)
        if let fsVal = readNumber(key: "FS! "), fsVal.isFinite {
            let clampedFS = max(0.0, min(fsVal, Double(UInt16.max)))
            var mask = UInt16(clampedFS)
            if mode == 1 {
                mask |= UInt16(1 << index)
            } else {
                mask &= ~UInt16(1 << index)
            }
            let bytes = [UInt8((mask >> 8) & 0xFF), UInt8(mask & 0xFF)]
            if writeRaw(key: "FS! ", bytes: bytes, dataType: "ui16") {
                modeSuccess = true
            }
        }

        if mode == 0 && modeSuccess {
            let count = readFanCount()
            var anyManual = false
            for i in 0..<count {
                if let m = readNumber(key: "F\(i)Md"), Int(m) != 0 {
                    anyManual = true
                    break
                }
            }
            if !anyManual {
                _ = setThermalMonitorUnlock(false)
            }
        }

        return modeSuccess
    }

    func resetAllFansToAuto() -> Bool {
        let detectedCount = readFanCount()
        let count = max(1, detectedCount)
        var anyReset = false
        for i in 0..<count {
            if setFanMode(index: i, mode: 0) {
                anyReset = true
            }
        }

        // Clear legacy FS! bitmask if present
        if readKeyInfo(key: "FS! ") != nil {
            let zeroBytes: [UInt8] = [0, 0]
            if writeRaw(key: "FS! ", bytes: zeroBytes, dataType: "ui16") {
                anyReset = true
            }
        }

        if setThermalMonitorUnlock(false) {
            anyReset = true
        }

        if !anyReset && detectedCount == 0 && readKeyInfo(key: "F0Md") == nil && readKeyInfo(key: "FS! ") == nil {
            return true
        }
        return anyReset
    }
}

private let adminGroupGID: gid_t = 80
private let helperDestPath = "/Library/PrivilegedHelperTools/com.coolmac.smchelper"
private let legacyLocalBinPath = "/usr/local/bin/MacFanHelper"
private let legacyDaemonPlistPath = "/Library/LaunchDaemons/com.coolmac.smchelper.plist"

/// Verifies the calling user is root or a member of the local macOS `admin` group (gid 80).
func isCallerAuthorizedAdmin() -> Bool {
    let ruid = getuid()
    let rgid = getgid()
    if ruid == 0 || rgid == adminGroupGID {
        return true
    }
    var groups = [gid_t](repeating: 0, count: Int(NGROUPS_MAX))
    let count = getgroups(Int32(groups.count), &groups)
    if count > 0 {
        for i in 0..<Int(count) where groups[i] == adminGroupGID {
            return true
        }
    }
    return false
}

func executePmsetLowPowerMode(enabled: Bool) -> Bool {
    guard isCallerAuthorizedAdmin(), geteuid() == 0 else {
        return false
    }
    _ = setgid(0)
    _ = setuid(0)

    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
    p.arguments = ["-a", "lowpowermode", enabled ? "1" : "0"]
    p.environment = [
        "PATH": "/usr/bin:/bin:/usr/sbin:/sbin",
        "LANG": "C"
    ]
    p.standardOutput = FileHandle.nullDevice
    p.standardError = FileHandle.nullDevice
    do {
        try p.run()
        p.waitUntilExit()
        return p.terminationStatus == 0
    } catch {
        return false
    }
}

func executePmsetDisableSleep(enabled: Bool) -> Bool {
    guard isCallerAuthorizedAdmin(), geteuid() == 0 else {
        return false
    }
    _ = setgid(0)
    _ = setuid(0)

    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
    p.arguments = ["-a", "disablesleep", enabled ? "1" : "0"]
    p.environment = [
        "PATH": "/usr/bin:/bin:/usr/sbin:/sbin",
        "LANG": "C"
    ]
    p.standardOutput = FileHandle.nullDevice
    p.standardError = FileHandle.nullDevice
    do {
        try p.run()
        p.waitUntilExit()
        return p.terminationStatus == 0
    } catch {
        return false
    }
}

func cleanupLegacyBackgroundItems() {
    let fm = FileManager.default
    if fm.fileExists(atPath: legacyDaemonPlistPath) {
        let bootout = Process()
        bootout.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        bootout.arguments = ["bootout", "system", legacyDaemonPlistPath]
        bootout.standardError = FileHandle.nullDevice
        bootout.standardOutput = FileHandle.nullDevice
        try? bootout.run()
        bootout.waitUntilExit()
        try? fm.removeItem(atPath: legacyDaemonPlistPath)
    }
    if fm.fileExists(atPath: legacyLocalBinPath) {
        try? fm.removeItem(atPath: legacyLocalBinPath)
    }
}

func verifyCandidateHelperBinary(at path: String) -> String? {
    let resolved = URL(fileURLWithPath: path).resolvingSymlinksInPath().path
    guard resolved.hasSuffix("/Contents/MacOS/MacFanHelper") else {
        fputs("Error: Helper upgrade source must be a CoolMac bundle MacFanHelper binary.\n", stderr)
        return nil
    }
    var st = stat()
    guard lstat(resolved, &st) == 0, (st.st_mode & S_IFMT) == S_IFREG else {
        fputs("Error: Helper upgrade source is not a regular file.\n", stderr)
        return nil
    }
    let callerUID = getuid()
    guard st.st_uid == 0 || st.st_uid == callerUID else {
        fputs("Error: Helper upgrade source has unexpected owner.\n", stderr)
        return nil
    }
    let verify = Process()
    verify.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
    verify.arguments = ["--verify", "--strict", resolved]
    verify.standardOutput = FileHandle.nullDevice
    verify.standardError = FileHandle.nullDevice
    do {
        try verify.run()
        verify.waitUntilExit()
        guard verify.terminationStatus == 0 else {
            fputs("Error: Helper upgrade source failed code signature verification.\n", stderr)
            return nil
        }
    } catch {
        fputs("Error: Unable to run codesign verification.\n", stderr)
        return nil
    }
    return resolved
}

func installHelperBinary(from sourcePathOverride: String? = nil) -> Bool {
    guard geteuid() == 0 && isCallerAuthorizedAdmin() else {
        fputs("Error: Helper installation requires administrator privileges.\n", stderr)
        return false
    }
    let resolvedSource: String
    if let override = sourcePathOverride {
        guard let verified = verifyCandidateHelperBinary(at: override) else {
            return false
        }
        resolvedSource = verified
    } else {
        let currentExecutable = Bundle.main.executablePath ?? CommandLine.arguments[0]
        resolvedSource = URL(fileURLWithPath: currentExecutable).resolvingSymlinksInPath().path
    }
    _ = setgid(0)
    _ = setuid(0)

    let fm = FileManager.default

    do {
        // Remove any legacy background LaunchDaemon and /usr/local/bin binary
        cleanupLegacyBackgroundItems()

        try fm.createDirectory(atPath: "/Library/PrivilegedHelperTools", withIntermediateDirectories: true)

        let resolvedDest = URL(fileURLWithPath: helperDestPath).resolvingSymlinksInPath().path
        if resolvedSource != resolvedDest {
            let stagingPath = "\(helperDestPath).tmp.\(getpid())"
            if fm.fileExists(atPath: stagingPath) { try? fm.removeItem(atPath: stagingPath) }
            try fm.copyItem(atPath: resolvedSource, toPath: stagingPath)
            if fm.fileExists(atPath: helperDestPath) { try fm.removeItem(atPath: helperDestPath) }
            try fm.moveItem(atPath: stagingPath, toPath: helperDestPath)
        }

        // Restrict ownership to root:admin (0:80) and mode to 04750 (-rwsr-x---)
        // chown MUST run BEFORE chmod so the kernel does not strip S_ISUID (04000)
        guard chown(helperDestPath, 0, adminGroupGID) == 0 else {
            fputs("Failed to chown root:admin \(helperDestPath)\n", stderr)
            return false
        }
        guard chmod(helperDestPath, mode_t(0o4750)) == 0 else {
            fputs("Failed to chmod 4750 \(helperDestPath)\n", stderr)
            return false
        }

        print("MacFanHelper installed to \(helperDestPath) (root:admin 04750, no background daemon).")
        return true
    } catch {
        fputs("Installation failed: \(error.localizedDescription)\n", stderr)
        return false
    }
}

func uninstallHelperBinary(smc: DirectSMCOperator) -> Bool {
    guard geteuid() == 0 && isCallerAuthorizedAdmin() else {
        fputs("Error: Uninstalling helper requires administrator privileges.\n", stderr)
        return false
    }
    _ = setgid(0)
    _ = setuid(0)

    _ = smc.resetAllFansToAuto()
    cleanupLegacyBackgroundItems()

    let fm = FileManager.default
    if fm.fileExists(atPath: helperDestPath) {
        do {
            try fm.removeItem(atPath: helperDestPath)
        } catch {
            fputs("Failed to remove \(helperDestPath): \(error.localizedDescription)\n", stderr)
            return false
        }
    }
    print("MacFanHelper removed and fans restored to Apple Auto mode.")
    return true
}

let args = ProcessInfo.processInfo.arguments
guard args.count > 1 else {
    fputs("Usage: MacFanHelper <ping|status|install|uninstall|set-rpm|set-mode|reset-auto|set-lpm|set-disablesleep>\n", stderr)
    exit(1)
}

let cmd = args[1]
let smc = DirectSMCOperator()

switch cmd {
case "ping":
    print("PONG")
    exit(0)

case "status":
    let isRoot = (geteuid() == 0)
    let fanCount = smc.readFanCount()
    print("EUID: \(geteuid()) | Root: \(isRoot) | Fans: \(fanCount)")
    exit(isRoot ? 0 : 1)

case "capabilities":
    print("set-rpm,set-mode,reset-auto,set-lpm,set-disablesleep,upgrade-helper")
    exit(0)

case "install":
    let ok = installHelperBinary()
    exit(ok ? 0 : 1)

case "upgrade-helper":
    guard args.count >= 3 else {
        fputs("Usage: MacFanHelper upgrade-helper <bundled_helper_path>\n", stderr)
        exit(1)
    }
    let ok = installHelperBinary(from: args[2])
    exit(ok ? 0 : 1)

case "uninstall":
    let ok = uninstallHelperBinary(smc: smc)
    exit(ok ? 0 : 1)

case "set-rpm":
    guard isCallerAuthorizedAdmin(), geteuid() == 0 else {
        fputs("Error: Administrator privileges required.\n", stderr)
        exit(2)
    }
    guard args.count >= 4,
          let idx = Int(args[2]),
          let rpm = Float(args[3]) else {
        fputs("Usage: MacFanHelper set-rpm <index> <rpm>\n", stderr)
        exit(1)
    }
    let ok = smc.setFanRPM(index: idx, rpm: rpm)
    if !ok {
        fputs("Error: AppleSMC rejected fan RPM write (fan \(idx), \(Int(rpm.rounded())) RPM).\n", stderr)
    }
    exit(ok ? 0 : 3)

case "set-mode":
    guard isCallerAuthorizedAdmin(), geteuid() == 0 else {
        fputs("Error: Administrator privileges required.\n", stderr)
        exit(2)
    }
    guard args.count >= 4,
          let idx = Int(args[2]),
          let mode = Int(args[3]) else {
        fputs("Usage: MacFanHelper set-mode <index> <mode>\n", stderr)
        exit(1)
    }
    let ok = smc.setFanMode(index: idx, mode: mode)
    if !ok {
        fputs("Error: AppleSMC rejected fan mode write (fan \(idx), mode \(mode)).\n", stderr)
    }
    exit(ok ? 0 : 3)

case "reset-auto":
    guard isCallerAuthorizedAdmin(), geteuid() == 0 else {
        fputs("Error: Administrator privileges required.\n", stderr)
        exit(2)
    }
    let ok = smc.resetAllFansToAuto()
    if !ok {
        fputs("Error: AppleSMC rejected resetting fans to Auto mode.\n", stderr)
    }
    exit(ok ? 0 : 3)

case "set-lpm":
    guard isCallerAuthorizedAdmin(), geteuid() == 0 else {
        fputs("Error: Administrator privileges required.\n", stderr)
        exit(2)
    }
    guard args.count >= 3 else {
        fputs("Usage: MacFanHelper set-lpm <0|1>\n", stderr)
        exit(1)
    }
    let enabled = (args[2] == "1" || args[2].lowercased() == "true" || args[2].lowercased() == "on")
    let ok = executePmsetLowPowerMode(enabled: enabled)
    if !ok {
        fputs("Error: pmset failed to update Low Power Mode.\n", stderr)
    }
    exit(ok ? 0 : 3)

case "set-disablesleep":
    guard isCallerAuthorizedAdmin(), geteuid() == 0 else {
        fputs("Error: Administrator privileges required.\n", stderr)
        exit(2)
    }
    guard args.count >= 3 else {
        fputs("Usage: MacFanHelper set-disablesleep <0|1>\n", stderr)
        exit(1)
    }
    let enabled = (args[2] == "1" || args[2].lowercased() == "true" || args[2].lowercased() == "on")
    let ok = executePmsetDisableSleep(enabled: enabled)
    if !ok {
        fputs("Error: pmset failed to update sleep disabled state.\n", stderr)
    }
    exit(ok ? 0 : 3)

default:
    fputs("Unknown command: \(cmd)\n", stderr)
    exit(1)
}
