import Foundation
import Darwin

public enum PrivilegedWriteMode: String, CaseIterable, Sendable {
    case directRoot = "Direct Root (Full Hardware Access)"
    case privilegedHelper = "On-Demand Helper (No Daemon)"
    case unauthorized = "Read-Only (Zero System Permissions)"
    case simulationOnly = "Simulated / Safe Observation"

    public var localizedTitle: String {
        switch self {
        case .directRoot:
            return L("Direct Root (Full Hardware Access)", "直接 Root 權限（完整硬體存取）")
        case .privilegedHelper:
            return L("On-Demand Helper (No Daemon)", "隨需輔助工具（無背景常駐）")
        case .unauthorized:
            return L("Read-Only (Zero System Permissions)", "唯讀模式（無系統權限）")
        case .simulationOnly:
            return L("Simulated / Safe Observation", "模擬／安全觀測模式")
        }
    }
}

public final class PrivilegedSMCWriter: @unchecked Sendable {
    public static let shared = PrivilegedSMCWriter()

    public static let helperInstalledPath = "/Library/PrivilegedHelperTools/com.coolmac.smchelper"
    public static let legacyLocalBinPath = "/usr/local/bin/MacFanHelper"
    public static let legacyLaunchDaemonPlistPath = "/Library/LaunchDaemons/com.coolmac.smchelper.plist"

    private let writerQueue = DispatchQueue(label: "com.coolmac.smcwriter.serial", qos: .userInitiated)

    public init() {}

    public var isRunningAsRoot: Bool {
        return geteuid() == 0
    }

    public func resolveBundledOrBuildHelperPath() -> String? {
        let fm = FileManager.default

        // 1. App bundle Contents/MacOS/MacFanHelper
        let bundleHelper = Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/MacFanHelper").path
        if fm.isExecutableFile(atPath: bundleHelper) {
            return bundleHelper
        }

        // 2. Sibling binary in build/Products directory
        if let execPath = Bundle.main.executablePath {
            let sibling = URL(fileURLWithPath: execPath)
                .deletingLastPathComponent()
                .appendingPathComponent("MacFanHelper")
                .path
            if fm.isExecutableFile(atPath: sibling) {
                return sibling
            }
        }

        // 3. Current working directory debug & release builds (Apple Silicon & Intel)
        let cwd = fm.currentDirectoryPath
        let candidates = [
            "\(cwd)/.build/debug/MacFanHelper",
            "\(cwd)/.build/release/MacFanHelper",
            "\(cwd)/.build/arm64-apple-macos/debug/MacFanHelper",
            "\(cwd)/.build/arm64-apple-macos/release/MacFanHelper",
            "\(cwd)/.build/x86_64-apple-macos/debug/MacFanHelper",
            "\(cwd)/.build/x86_64-apple-macos/release/MacFanHelper",
            "\(cwd)/.build/apple/Products/Release/MacFanHelper",
            "\(cwd)/.build/apple/Products/Debug/MacFanHelper",
            "\(cwd)/.build/out/Products/Debug/MacFanHelper",
            "\(cwd)/CoolMac.app/Contents/MacOS/MacFanHelper",
            "\(cwd)/MacFanController.app/Contents/MacOS/MacFanHelper"
        ]
        for candidate in candidates {
            if fm.isExecutableFile(atPath: candidate) {
                return candidate
            }
        }

        return nil
    }

    public func resolveInstallSourceHelperPath() -> String? {
        return resolveBundledOrBuildHelperPath() ?? resolveHelperBinaryPath()
    }

    public func resolveHelperBinaryPath() -> String? {
        let fm = FileManager.default

        // 1. Prefer system-installed on-demand helper when configured with setuid root
        if fm.isExecutableFile(atPath: Self.helperInstalledPath), isHelperSetuid(path: Self.helperInstalledPath) {
            return Self.helperInstalledPath
        }
        if fm.isExecutableFile(atPath: Self.legacyLocalBinPath), isHelperSetuid(path: Self.legacyLocalBinPath) {
            return Self.legacyLocalBinPath
        }

        // 2. Bundled or local build helper binary
        if let localOrBundled = resolveBundledOrBuildHelperPath() {
            return localOrBundled
        }

        // 3. Non-setuid system path fallback
        if fm.isExecutableFile(atPath: Self.helperInstalledPath) {
            return Self.helperInstalledPath
        }

        return nil
    }

    public func isHelperOwnedByRoot(path: String) -> Bool {
        var statBuf = stat()
        if stat(path, &statBuf) == 0 {
            return statBuf.st_uid == 0
        }
        return false
    }

    public func isHelperSetuid(path: String) -> Bool {
        var statBuf = stat()
        if stat(path, &statBuf) == 0 {
            let isSetUID = (statBuf.st_mode & S_ISUID) != 0
            let isOwnedByRoot = (statBuf.st_uid == 0)
            return isSetUID && isOwnedByRoot
        }
        return false
    }

    public func checkPrivilegeStatus() -> PrivilegedWriteMode {
        if isRunningAsRoot {
            return .directRoot
        }

        if let helper = resolveHelperBinaryPath(), isHelperSetuid(path: helper) {
            return .privilegedHelper
        }

        return .unauthorized
    }

    public var canControlHardware: Bool {
        return checkPrivilegeStatus() != .unauthorized
    }

    public var daemonStatus: String {
        return canControlHardware
            ? L("On-Demand SetUID Helper Ready (No Background Daemon)", "隨需 SetUID 輔助程式已就緒（無背景常駐）")
            : L("Not Installed (Zero Background Daemons)", "尚未安裝（零背景常駐程式）")
    }

    public var needsHelperUpgrade: Bool {
        guard !isRunningAsRoot,
              let helper = resolveHelperBinaryPath(),
              isHelperSetuid(path: helper) else {
            return false
        }
        return !isHelperBinaryUpToDate(installedPath: helper)
    }

    private static func shellSingleQuoted(_ value: String) -> String {
        return "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private static func appleScriptDoubleQuoted(_ value: String) -> String {
        let escaped = value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "\"" + escaped + "\""
    }

    public func isHelperBinaryUpToDate(installedPath: String) -> Bool {
        let fm = FileManager.default
        guard let sourcePath = resolveBundledOrBuildHelperPath(),
              sourcePath != installedPath,
              let srcData = fm.contents(atPath: sourcePath),
              let dstData = fm.contents(atPath: installedPath) else {
            return true
        }
        return srcData == dstData
    }

    @discardableResult
    public func upgradeHelperSilentlyIfNeeded() -> Bool {
        guard !isRunningAsRoot,
              let installedPath = resolveHelperBinaryPath(),
              isHelperSetuid(path: installedPath),
              !isHelperBinaryUpToDate(installedPath: installedPath),
              let bundledSource = resolveInstallSourceHelperPath(),
              bundledSource != installedPath else {
            return false
        }
        let res = executeHelperProcessSynchronously(
            resolvedPath: installedPath,
            arguments: ["upgrade-helper", bundledSource]
        )
        if case .success = res {
            return isHelperBinaryUpToDate(installedPath: Self.helperInstalledPath)
        }
        return false
    }

    public func upgradeHelperSilentlyInBackground() {
        writerQueue.async { [weak self] in
            _ = self?.upgradeHelperSilentlyIfNeeded()
        }
    }

    public func authorize(forceReinstall: Bool = false, completion: @escaping @Sendable (Result<Void, Error>) -> Void) {
        if isRunningAsRoot {
            completion(.success(()))
            return
        }
        if !forceReinstall && canControlHardware && !needsHelperUpgrade {
            completion(.success(()))
            return
        }

        guard let helperSource = resolveInstallSourceHelperPath() else {
            completion(.failure(SMCError.writeFailed(L("MacFanHelper executable could not be located.", "找不到 MacFanHelper 執行檔。"))))
            return
        }

        let shCommand = "\(Self.shellSingleQuoted(helperSource)) install"
        let script = "do shell script \(Self.appleScriptDoubleQuoted(shCommand)) with administrator privileges"

        writerQueue.async { [weak self] in
            if let self, self.upgradeHelperSilentlyIfNeeded() {
                DispatchQueue.main.async { completion(.success(())) }
                return
            }

            var errorDict: NSDictionary?
            let appleScript = NSAppleScript(source: script)
            let result = appleScript?.executeAndReturnError(&errorDict)
            let errorNumber = errorDict?[NSAppleScript.errorNumber] as? Int
            let errorMsg = errorDict?[NSAppleScript.errorMessage] as? String
            let isCanceled = (errorNumber == -128)
                || (errorMsg?.localizedCaseInsensitiveContains("User canceled") == true)
            let isSuccess = (result != nil && errorDict == nil)

            DispatchQueue.main.async {
                if isCanceled {
                    completion(.failure(SMCError.authorizationCanceled))
                } else if let msg = errorMsg {
                    completion(.failure(SMCError.writeFailed(msg)))
                } else if isSuccess {
                    completion(.success(()))
                } else {
                    completion(.failure(SMCError.privilegedRequired))
                }
            }
        }
    }

    /// Revokes elevated helper privileges, restores fans to Apple Auto mode, and removes the helper binary.
    public func revokeAuthorization(completion: @escaping @Sendable (Result<Void, Error>) -> Void) {
        guard canControlHardware else {
            completion(.success(()))
            return
        }

        writerQueue.async { [weak self] in
            guard let self else { return }

            // 1. Try unprivileged self-removal via existing setuid helper (`MacFanHelper uninstall`)
            if let helperPath = self.resolveHelperBinaryPath(), self.isHelperSetuid(path: helperPath) {
                let res = self.executeHelperProcessSynchronously(
                    resolvedPath: helperPath,
                    arguments: ["uninstall"]
                )
                if case .success = res, !self.isHelperSetuid(path: Self.helperInstalledPath) {
                    DispatchQueue.main.async { completion(.success(())) }
                    return
                }
            }

            // 2. Fallback if running an older helper without `uninstall` subcommand
            let shCommand: String
            if let source = self.resolveInstallSourceHelperPath() {
                shCommand = "\(Self.shellSingleQuoted(source)) uninstall"
            } else {
                shCommand = "/bin/rm -f \(Self.shellSingleQuoted(Self.helperInstalledPath)) \(Self.shellSingleQuoted(Self.legacyLocalBinPath)) \(Self.shellSingleQuoted(Self.legacyLaunchDaemonPlistPath))"
            }
            let script = "do shell script \(Self.appleScriptDoubleQuoted(shCommand)) with administrator privileges"
            var errorDict: NSDictionary?
            let appleScript = NSAppleScript(source: script)
            let result = appleScript?.executeAndReturnError(&errorDict)
            let errorNumber = errorDict?[NSAppleScript.errorNumber] as? Int
            let errorMsg = errorDict?[NSAppleScript.errorMessage] as? String
            let isCanceled = (errorNumber == -128)
                || (errorMsg?.localizedCaseInsensitiveContains("User canceled") == true)
            let isSuccess = (result != nil && errorDict == nil)

            DispatchQueue.main.async {
                if isSuccess {
                    completion(.success(()))
                } else if isCanceled {
                    completion(.failure(SMCError.authorizationCanceled))
                } else if let msg = errorMsg {
                    completion(.failure(SMCError.writeFailed(msg)))
                } else {
                    completion(.failure(SMCError.privilegedRequired))
                }
            }
        }
    }

    public func setFanRPM(index: Int, rpm: Float, completion: @escaping @Sendable (Result<Void, Error>) -> Void) {
        guard index >= 0 && index < 16, rpm.isFinite else {
            completion(.failure(SMCError.writeFailed("Invalid fan index or RPM value")))
            return
        }

        if isRunningAsRoot {
            do {
                try SMCService.shared.writeFanMode(fanIndex: index, mode: .manual)
                try SMCService.shared.writeFanTargetRPM(fanIndex: index, rpm: rpm)
                completion(.success(()))
            } catch {
                completion(.failure(error))
            }
            return
        }

        runDirectHelperCommand(arguments: ["set-rpm", "\(index)", "\(rpm)"]) { [weak self] result in
            guard let self = self else {
                completion(result)
                return
            }
            // If an older helper binary clamped 0 RPM to minRPM, fall back to set-mode 0 (Auto) without prompting for any password.
            if rpm <= 1.0,
               case .success = result,
               let actualTarget = try? SMCService.shared.readNumber(key: "F\(index)Tg"),
               actualTarget > 100.0 {
                self.runDirectHelperCommand(arguments: ["set-mode", "\(index)", "0"], completion: completion)
                return
            }
            completion(result)
        }
    }

    public func setFanMode(index: Int, mode: FanMode, completion: @escaping @Sendable (Result<Void, Error>) -> Void) {
        guard index >= 0 && index < 16 else {
            completion(.failure(SMCError.writeFailed("Invalid fan index")))
            return
        }

        if isRunningAsRoot {
            do {
                try SMCService.shared.writeFanMode(fanIndex: index, mode: mode)
                completion(.success(()))
            } catch {
                completion(.failure(error))
            }
            return
        }

        runDirectHelperCommand(arguments: ["set-mode", "\(index)", "\(mode.rawValue)"], completion: completion)
    }

    private func restoreFansDirectlyAsRoot() -> Result<Void, Error> {
        let fanCount = SMCService.shared.readFanCount()
        var lastError: Error?
        for i in 0..<fanCount {
            do {
                try SMCService.shared.writeFanMode(fanIndex: i, mode: .auto)
            } catch {
                lastError = error
            }
        }
        if (try? SMCService.shared.readKeyInfo(key: "FS! ")) != nil {
            try? SMCService.shared.writeKeyRaw(key: "FS! ", bytes: [0, 0], dataType: "ui16")
        }
        if let err = lastError {
            return .failure(err)
        }
        return .success(())
    }

    public func restoreAllFansToAuto(completion: @escaping @Sendable (Result<Void, Error>) -> Void) {
        if isRunningAsRoot {
            completion(restoreFansDirectlyAsRoot())
            return
        }

        runDirectHelperCommand(arguments: ["reset-auto"], completion: completion)
    }

    public func setLowPowerMode(enabled: Bool, completion: @escaping @Sendable (Result<Void, Error>) -> Void) {
        let argVal = enabled ? "1" : "0"

        if isRunningAsRoot {
            writerQueue.async {
                let p = Process()
                p.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
                p.arguments = ["-a", "lowpowermode", argVal]
                do {
                    try p.run()
                    p.waitUntilExit()
                    let ok = (p.terminationStatus == 0)
                    DispatchQueue.main.async {
                        if ok {
                            completion(.success(()))
                        } else {
                            completion(.failure(SMCError.writeFailed("pmset exited with status \(p.terminationStatus)")))
                        }
                    }
                } catch {
                    DispatchQueue.main.async { completion(.failure(error)) }
                }
            }
            return
        }

        runHelperOrUpgradeOnce(arguments: ["set-lpm", argVal], completion: completion)
    }

    public func setDisableSleep(enabled: Bool, completion: @escaping @Sendable (Result<Void, Error>) -> Void) {
        let argVal = enabled ? "1" : "0"

        if isRunningAsRoot {
            writerQueue.async {
                let p = Process()
                p.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
                p.arguments = ["-a", "disablesleep", argVal]
                do {
                    try p.run()
                    p.waitUntilExit()
                    let ok = (p.terminationStatus == 0)
                    DispatchQueue.main.async {
                        if ok {
                            completion(.success(()))
                        } else {
                            completion(.failure(SMCError.writeFailed("pmset exited with status \(p.terminationStatus)")))
                        }
                    }
                } catch {
                    DispatchQueue.main.async { completion(.failure(error)) }
                }
            }
            return
        }

        runHelperOrUpgradeOnce(arguments: ["set-disablesleep", argVal], completion: completion)
    }

    private func runHelperOrUpgradeOnce(arguments: [String], completion: @escaping @Sendable (Result<Void, Error>) -> Void) {
        writerQueue.async { [weak self] in
            guard let self = self else { return }
            if let helperPath = self.resolveHelperBinaryPath(), self.isHelperSetuid(path: helperPath) {
                let initial = self.executeHelperProcessSynchronously(resolvedPath: helperPath, arguments: arguments)
                if case .success = initial {
                    DispatchQueue.main.async { completion(.success(())) }
                    return
                }
                if self.upgradeHelperSilentlyIfNeeded(),
                   let upgraded = self.resolveHelperBinaryPath(),
                   self.isHelperSetuid(path: upgraded) {
                    let retried = self.executeHelperProcessSynchronously(resolvedPath: upgraded, arguments: arguments)
                    if case .success = retried {
                        DispatchQueue.main.async { completion(.success(())) }
                        return
                    }
                }
            }

            // One-time helper install/upgrade so future calls never prompt for a password again.
            self.authorize(forceReinstall: true) { [weak self] authResult in
                guard let self = self else { return }
                switch authResult {
                case .success:
                    self.runDirectHelperCommand(arguments: arguments, completion: completion)
                case .failure(let error):
                    completion(.failure(error))
                }
            }
        }
    }

    public func setDisableSleepSynchronously(enabled: Bool) -> Bool {
        let argVal = enabled ? "1" : "0"

        if isRunningAsRoot {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
            p.arguments = ["-a", "disablesleep", argVal]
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

        guard let helperPath = resolveHelperBinaryPath(), isHelperSetuid(path: helperPath) else {
            return false
        }

        final class ResultBox: @unchecked Sendable {
            private let lock = NSLock()
            private var value = false
            func set(_ newValue: Bool) {
                lock.lock()
                value = newValue
                lock.unlock()
            }
            func get() -> Bool {
                lock.lock()
                defer { lock.unlock() }
                return value
            }
        }

        let box = ResultBox()
        let sema = DispatchSemaphore(value: 0)
        writerQueue.async {
            if case .success = self.executeHelperProcessSynchronously(resolvedPath: helperPath, arguments: ["set-disablesleep", argVal]) {
                box.set(true)
            }
            sema.signal()
        }
        _ = sema.wait(timeout: .now() + 2.0)
        return box.get()
    }

    public func readSleepDisabledState() -> Bool? {
        guard let output = runUnprivilegedPmsetRead(arguments: ["-g"]) else { return nil }
        for rawLine in output.components(separatedBy: .newlines) {
            let parts = rawLine.trimmingCharacters(in: .whitespaces).split(whereSeparator: { $0.isWhitespace })
            if parts.count >= 2 && parts[0].lowercased() == "sleepdisabled" {
                if let val = Int(parts[1]) {
                    return val != 0
                }
            }
        }
        return nil
    }

    public func readLowPowerModeState() -> Bool? {
        guard let output = runUnprivilegedPmsetRead(arguments: ["-g"]) else { return nil }
        var fallbackPowerMode: Bool?
        for rawLine in output.components(separatedBy: .newlines) {
            let parts = rawLine.trimmingCharacters(in: .whitespaces).split(whereSeparator: { $0.isWhitespace })
            guard parts.count >= 2, let val = Int(parts[1]) else { continue }
            let key = parts[0].lowercased()
            if key == "lowpowermode" {
                return val != 0
            } else if key == "powermode" {
                fallbackPowerMode = (val == 1)
            }
        }
        return fallbackPowerMode
    }

    private func runUnprivilegedPmsetRead(arguments: [String]) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { return nil }
            return String(data: data, encoding: .utf8)
        } catch {
            return nil
        }
    }

    /// Synchronously restores Apple native Auto fan control before process termination without main-queue deadlock.
    public func restoreAllFansToAutoSynchronously(timeout: TimeInterval = 1.5) {
        if isRunningAsRoot {
            _ = restoreFansDirectlyAsRoot()
            return
        }

        guard let helperPath = resolveHelperBinaryPath(), isHelperSetuid(path: helperPath) else {
            return
        }

        let sema = DispatchSemaphore(value: 0)
        writerQueue.async {
            _ = self.executeHelperProcessSynchronously(resolvedPath: helperPath, arguments: ["reset-auto"])
            sema.signal()
        }
        _ = sema.wait(timeout: .now() + timeout)
    }

    internal static func classifyHelperFailure(terminationStatus: Int32, output: String?) -> SMCError {
        let trimmed = output?.trimmingCharacters(in: .whitespacesAndNewlines)
        let errText = (trimmed != nil && !trimmed!.isEmpty) ? trimmed! : "Helper exit code: \(terminationStatus)"
        if terminationStatus == 2 || errText.localizedCaseInsensitiveContains("privileges required") {
            return .privilegedRequired
        }
        return .writeFailed(errText)
    }

    private func executeHelperProcessSynchronously(
        resolvedPath: String,
        arguments: [String]
    ) -> Result<Void, Error> {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: resolvedPath)
        process.arguments = arguments

        let pipe = Pipe()
        process.standardError = pipe
        process.standardOutput = pipe

        do {
            try process.run()
            // Read pipe output BEFORE waitUntilExit to prevent pipe buffer fill deadlock
            let outputData = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()

            if process.terminationStatus == 0 {
                return .success(())
            } else {
                let msg = String(data: outputData, encoding: .utf8)
                return .failure(Self.classifyHelperFailure(terminationStatus: process.terminationStatus, output: msg))
            }
        } catch {
            return .failure(error)
        }
    }

    private func runDirectHelperCommand(arguments: [String], completion: @escaping @Sendable (Result<Void, Error>) -> Void) {
        guard let resolvedPath = resolveHelperBinaryPath(), isHelperSetuid(path: resolvedPath) else {
            DispatchQueue.main.async {
                completion(.failure(SMCError.privilegedRequired))
            }
            return
        }

        writerQueue.async { [weak self] in
            guard let self = self else { return }
            let result = self.executeHelperProcessSynchronously(
                resolvedPath: resolvedPath,
                arguments: arguments
            )
            DispatchQueue.main.async {
                completion(result)
            }
        }
    }
}
