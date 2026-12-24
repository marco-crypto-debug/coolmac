import AppKit
import CryptoKit
import Foundation
import Observation

public struct EditionManifest: Codable, Equatable, Sendable {
    public let name: String?
    public let downloadURL: String
    public let sha256: String
    public let pollingInterval: String?
    public let github: String?
    public let description: String?

    public init(
        name: String? = nil,
        downloadURL: String,
        sha256: String,
        pollingInterval: String? = nil,
        github: String? = nil,
        description: String? = nil
    ) {
        self.name = name
        self.downloadURL = downloadURL
        self.sha256 = sha256
        self.pollingInterval = pollingInterval
        self.github = github
        self.description = description
    }
}

public struct AppUpdateManifest: Codable, Equatable, Sendable {
    public let version: String
    public let build: Int
    public let downloadURL: String
    public let sha256: String
    public let publishedAt: String?
    public let releaseNotes: String?
    public let editions: [String: EditionManifest]?

    public init(
        version: String,
        build: Int,
        downloadURL: String,
        sha256: String,
        publishedAt: String? = nil,
        releaseNotes: String? = nil,
        editions: [String: EditionManifest]? = nil
    ) {
        self.version = version
        self.build = build
        self.downloadURL = downloadURL
        self.sha256 = sha256
        self.publishedAt = publishedAt
        self.releaseNotes = releaseNotes
        self.editions = editions
    }

    public func manifestForCurrentEdition() -> AppUpdateManifest {
        let editionKey = "lowPower"
        if let edition = editions?[editionKey] {
            return AppUpdateManifest(
                version: self.version,
                build: self.build,
                downloadURL: edition.downloadURL,
                sha256: edition.sha256,
                publishedAt: self.publishedAt,
                releaseNotes: self.releaseNotes,
                editions: self.editions
            )
        }
        return self
    }
}

public struct SemanticVersion: Comparable, Equatable, Sendable {
    public let components: [Int]

    public init(_ raw: String) {
        let cleaned = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "^[vV]", with: "", options: .regularExpression)
        let parts = cleaned
            .split(separator: "-")
            .first?
            .split(separator: ".")
            .map { Int($0) ?? 0 } ?? [0]
        self.components = parts.isEmpty ? [0] : parts
    }

    public static func == (lhs: SemanticVersion, rhs: SemanticVersion) -> Bool {
        !(lhs < rhs) && !(rhs < lhs)
    }

    public static func < (lhs: SemanticVersion, rhs: SemanticVersion) -> Bool {
        let count = max(lhs.components.count, rhs.components.count)
        for idx in 0..<count {
            let l = idx < lhs.components.count ? lhs.components[idx] : 0
            let r = idx < rhs.components.count ? rhs.components[idx] : 0
            if l != r { return l < r }
        }
        return false
    }
}

@MainActor
@Observable
public final class AutoUpdateService {
    public static let shared = AutoUpdateService()

    public static let defaultFeedURL = URL(string: "https://coolmac.pages.dev/version.json")!

    public enum InstallStage: Equatable, Sendable {
        case verifying
        case extracting
        case launching
    }

    public enum UpdateState: Equatable, Sendable {
        case idle
        case checking
        case upToDate(version: String, checkedAt: Date)
        case updateAvailable(AppUpdateManifest)
        case downloading(manifest: AppUpdateManifest, progress: Double, receivedBytes: Int64, totalBytes: Int64)
        case installing(manifest: AppUpdateManifest, progress: Double, stage: InstallStage)
        case failed(String)
    }

    private enum DefaultsKeys {
        static let autoCheckEnabled = "coolmac.autoUpdate.enabled"
        static let lastCheckTimestamp = "coolmac.autoUpdate.lastCheckTimestamp"
        static let customFeedURL = "coolmac.autoUpdate.feedURL"
    }

    public private(set) var state: UpdateState = .idle

    public var automaticallyChecksForUpdates: Bool {
        didSet {
            UserDefaults.standard.set(automaticallyChecksForUpdates, forKey: DefaultsKeys.autoCheckEnabled)
            configurePeriodicTimer()
        }
    }

    public private(set) var lastCheckDate: Date? {
        didSet {
            if let date = lastCheckDate {
                UserDefaults.standard.set(date.timeIntervalSince1970, forKey: DefaultsKeys.lastCheckTimestamp)
            }
        }
    }

    private var periodicTimer: Timer?
    private var activeTask: Task<Void, Never>?

    public init() {
        if UserDefaults.standard.object(forKey: DefaultsKeys.autoCheckEnabled) == nil {
            self.automaticallyChecksForUpdates = true
        } else {
            self.automaticallyChecksForUpdates = UserDefaults.standard.bool(forKey: DefaultsKeys.autoCheckEnabled)
        }

        let ts = UserDefaults.standard.double(forKey: DefaultsKeys.lastCheckTimestamp)
        if ts > 0 {
            self.lastCheckDate = Date(timeIntervalSince1970: ts)
        } else {
            self.lastCheckDate = nil
        }
    }

    public var currentVersionString: String {
        let isRecognized = Bundle.main.bundleIdentifier == "com.coolmac.MacFanController"
        if isRecognized,
           let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String,
           !short.isEmpty {
            return short
        }
        return "1.3.4"
    }

    public var currentBuildNumber: Int {
        let isRecognized = Bundle.main.bundleIdentifier == "com.coolmac.MacFanController"
        if isRecognized,
           let raw = Bundle.main.infoDictionary?["CFBundleVersion"] as? String,
           let num = Int(raw) {
            return num
        }
        return 13
    }

    public var feedURL: URL {
        if let override = UserDefaults.standard.string(forKey: DefaultsKeys.customFeedURL),
           let url = URL(string: override),
           url.scheme == "https" {
            return url
        }
        return Self.defaultFeedURL
    }

    public var availableManifest: AppUpdateManifest? {
        switch state {
        case .updateAvailable(let manifest),
             .downloading(let manifest, _, _, _),
             .installing(let manifest, _, _):
            return manifest
        default:
            return nil
        }
    }

    public var overallProgress: Double? {
        switch state {
        case .downloading(_, let progress, _, _),
             .installing(_, let progress, _):
            return max(0.0, min(1.0, progress))
        default:
            return nil
        }
    }

    public var overallProgressPercent: Int? {
        overallProgress.map { Int(($0 * 100.0).rounded()) }
    }

    public var isBusy: Bool {
        switch state {
        case .checking, .downloading, .installing:
            return true
        default:
            return false
        }
    }

    private static func formatMB(_ bytes: Int64) -> String {
        String(format: "%.1f", Double(max(0, bytes)) / 1_048_576.0)
    }

    public var statusSummaryText: String {
        switch state {
        case .idle:
            if let last = lastCheckDate {
                let fmt = RelativeDateTimeFormatter()
                fmt.unitsStyle = .abbreviated
                fmt.locale = AppLanguageManager.shared.current.locale
                let rel = fmt.localizedString(for: last, relativeTo: Date())
                return L("Last checked \(rel)", "上次檢查：\(rel)")
            }
            return L("Current version v\(currentVersionString) (Build \(currentBuildNumber))", "目前版本 v\(currentVersionString)（建置 \(currentBuildNumber)）")
        case .checking:
            return L("Checking coolmac.pages.dev for updates…", "正在檢查 coolmac.pages.dev 更新…")
        case .upToDate(let ver, _):
            return L("Up to date (v\(ver))", "已是最新版本 (v\(ver))")
        case .updateAvailable(let manifest):
            return L("Update v\(manifest.version) available", "有可用更新 v\(manifest.version)")
        case .downloading(let manifest, let progress, let receivedBytes, let totalBytes):
            let pct = Int((max(0.0, min(1.0, progress)) * 100.0).rounded())
            if totalBytes > 0 {
                let rx = Self.formatMB(receivedBytes)
                let tot = Self.formatMB(totalBytes)
                return L("Downloading v\(manifest.version)… \(pct)% (\(rx) / \(tot) MB)", "正在下載 v\(manifest.version)… \(pct)%（\(rx) / \(tot) MB）")
            } else if receivedBytes > 0 {
                let rx = Self.formatMB(receivedBytes)
                return L("Downloading v\(manifest.version)… \(pct)% (\(rx) MB)", "正在下載 v\(manifest.version)… \(pct)%（\(rx) MB）")
            }
            return L("Downloading v\(manifest.version)… \(pct)%", "正在下載 v\(manifest.version)… \(pct)%")
        case .installing(let manifest, let progress, let stage):
            let pct = Int((max(0.0, min(1.0, progress)) * 100.0).rounded())
            switch stage {
            case .verifying:
                return L("Verifying v\(manifest.version) SHA-256… \(pct)%", "正在驗證 v\(manifest.version) SHA-256… \(pct)%")
            case .extracting:
                return L("Extracting v\(manifest.version)… \(pct)%", "正在解壓縮 v\(manifest.version)… \(pct)%")
            case .launching:
                return L("Installing & relaunching v\(manifest.version)… \(pct)%", "正在安裝並重新啟動 v\(manifest.version)… \(pct)%")
            }
        case .failed(let message):
            return message
        }
    }

    public nonisolated static func isRemoteVersionNewer(
        remoteVersion: String,
        remoteBuild: Int,
        localVersion: String,
        localBuild: Int
    ) -> Bool {
        let remoteSem = SemanticVersion(remoteVersion)
        let localSem = SemanticVersion(localVersion)
        if remoteSem != localSem {
            return remoteSem > localSem
        }
        return remoteBuild > localBuild
    }

    public nonisolated static func verifySHA256(
        fileURL: URL,
        expectedHex: String,
        onProgress: (@Sendable (Double) -> Void)? = nil
    ) throws -> Bool {
        let cleanExpected = expectedHex.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard cleanExpected.count == 64 else { return false }
        let totalSize = Int64((try? FileManager.default.attributesOfItem(atPath: fileURL.path)[.size] as? NSNumber)?.int64Value ?? 0)
        let handle = try FileHandle(forReadingFrom: fileURL)
        defer { try? handle.close() }

        var hasher = SHA256()
        var hashedBytes: Int64 = 0
        var lastReportedBucket: Int = -1
        while autoreleasepool(invoking: {
            let chunk = try? handle.read(upToCount: 256 * 1024)
            if let chunk, !chunk.isEmpty {
                hasher.update(data: chunk)
                hashedBytes += Int64(chunk.count)
                if let onProgress, totalSize > 0 {
                    let frac = min(1.0, Double(hashedBytes) / Double(totalSize))
                    let bucket = Int((frac * 20.0).rounded(.down))
                    if bucket != lastReportedBucket {
                        lastReportedBucket = bucket
                        onProgress(frac)
                    }
                }
                return true
            }
            return false
        }) {}

        onProgress?(1.0)
        let digest = hasher.finalize()
        let actualHex = digest.map { String(format: "%02x", $0) }.joined()
        return actualHex == cleanExpected
    }

    public func startAutomaticUpdateScheduler() {
        configurePeriodicTimer()
        guard automaticallyChecksForUpdates else { return }

        // Check silently 5 seconds after launch if > 4 hours since last check
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard let self, self.automaticallyChecksForUpdates else { return }
            if let last = self.lastCheckDate, Date().timeIntervalSince(last) < 4 * 3600 {
                return
            }
            self.checkForUpdates(userInitiated: false)
        }
    }

    private func configurePeriodicTimer() {
        periodicTimer?.invalidate()
        periodicTimer = nil
        guard automaticallyChecksForUpdates else { return }

        let timer = Timer(timeInterval: 12 * 3600, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.automaticallyChecksForUpdates else { return }
                self.checkForUpdates(userInitiated: false)
            }
        }
        timer.tolerance = 300
        RunLoop.main.add(timer, forMode: .common)
        periodicTimer = timer
    }

    public func checkForUpdates(userInitiated: Bool = false) {
        guard !isBusy else { return }
        state = .checking

        activeTask?.cancel()
        let url = feedURL
        let localVer = currentVersionString
        let localBuild = currentBuildNumber

        activeTask = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                var request = URLRequest(url: url)
                request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
                request.timeoutInterval = 15
                request.setValue("CoolMac/\(localVer) (macOS)", forHTTPHeaderField: "User-Agent")

                let (data, response) = try await URLSession.shared.data(for: request)
                guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                    throw NSError(domain: "AutoUpdate", code: 1, userInfo: [
                        NSLocalizedDescriptionKey: L("Update server returned an unexpected response.", "更新伺服器回傳異常回應。")
                    ])
                }

                let rawManifest = try JSONDecoder().decode(AppUpdateManifest.self, from: data)
                let manifest = rawManifest.manifestForCurrentEdition()
                let now = Date()
                self.lastCheckDate = now

                if Self.isRemoteVersionNewer(
                    remoteVersion: manifest.version,
                    remoteBuild: manifest.build,
                    localVersion: localVer,
                    localBuild: localBuild
                ) {
                    self.state = .updateAvailable(manifest)
                    if userInitiated {
                        self.presentUpdateAvailableAlert(manifest: manifest)
                    }
                } else {
                    self.state = .upToDate(version: localVer, checkedAt: now)
                    if userInitiated {
                        self.presentUpToDateAlert(version: localVer)
                    }
                }
            } catch is CancellationError {
                self.state = .idle
            } catch {
                let msg = L("Update check failed: \(error.localizedDescription)", "檢查更新失敗：\(error.localizedDescription)")
                self.state = .failed(msg)
                if userInitiated {
                    self.presentErrorAlert(title: L("Update Check Failed", "檢查更新失敗"), message: error.localizedDescription)
                }
            }
        }
    }

    public func downloadAndInstall(manifest: AppUpdateManifest) {
        switch state {
        case .downloading, .installing:
            return
        default:
            break
        }

        guard let dmgURL = URL(string: manifest.downloadURL), dmgURL.scheme == "https" else {
            state = .failed(L("Invalid HTTPS update URL.", "無效的 HTTPS 更新網址。"))
            return
        }

        state = .downloading(manifest: manifest, progress: 0.01, receivedBytes: 0, totalBytes: 0)

        activeTask?.cancel()
        activeTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let workDir = FileManager.default.temporaryDirectory
                .appendingPathComponent("CoolMacUpdate-\(UUID().uuidString)", isDirectory: true)

            do {
                try FileManager.default.createDirectory(at: workDir, withIntermediateDirectories: true)
                let localDMG = workDir.appendingPathComponent("MacFanController.dmg")

                try await self.streamDownload(from: dmgURL, to: localDMG, manifest: manifest)

                self.state = .installing(manifest: manifest, progress: 0.80, stage: .verifying)

                let verifyProgress: @Sendable (Double) -> Void = { [weak self] frac in
                    let mapped = 0.80 + max(0.0, min(1.0, frac)) * 0.08
                    Task { @MainActor [weak self] in
                        self?.state = .installing(manifest: manifest, progress: mapped, stage: .verifying)
                    }
                }
                let validHash = try await Task.detached(priority: .userInitiated) {
                    try AutoUpdateService.verifySHA256(fileURL: localDMG, expectedHex: manifest.sha256, onProgress: verifyProgress)
                }.value

                guard validHash else {
                    try? FileManager.default.removeItem(at: workDir)
                    throw NSError(domain: "AutoUpdate", code: 2, userInfo: [
                        NSLocalizedDescriptionKey: L("Downloaded DMG failed SHA-256 integrity verification.", "下載的 DMG 未通過 SHA-256 完整性驗證。")
                    ])
                }

                self.state = .installing(manifest: manifest, progress: 0.88, stage: .extracting)

                let extractProgress: @Sendable (Double) -> Void = { [weak self] frac in
                    let mapped = 0.88 + max(0.0, min(1.0, frac)) * 0.08
                    Task { @MainActor [weak self] in
                        self?.state = .installing(manifest: manifest, progress: mapped, stage: .extracting)
                    }
                }
                let stagedApp = try await Task.detached(priority: .userInitiated) {
                    try AutoUpdateService.extractAppFromDMG(dmgURL: localDMG, workDir: workDir, onProgress: extractProgress)
                }.value

                self.state = .installing(manifest: manifest, progress: 0.98, stage: .launching)
                try self.launchDetachedInstallerAndTerminate(stagedAppURL: stagedApp, workDir: workDir)
            } catch is CancellationError {
                try? FileManager.default.removeItem(at: workDir)
                self.state = .updateAvailable(manifest)
            } catch {
                try? FileManager.default.removeItem(at: workDir)
                self.state = .failed(error.localizedDescription)
                self.presentErrorAlert(title: L("Update Installation Failed", "安裝更新失敗"), message: error.localizedDescription)
            }
        }
    }

    private final class DownloadProgressDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
        private let lock = NSLock()
        private let destination: URL
        private let onProgress: @Sendable (Int64, Int64) -> Void
        private var continuation: CheckedContinuation<Void, Error>?
        private var movedFile = false

        init(destination: URL, onProgress: @escaping @Sendable (Int64, Int64) -> Void, continuation: CheckedContinuation<Void, Error>) {
            self.destination = destination
            self.onProgress = onProgress
            self.continuation = continuation
        }

        private func finish(_ result: Result<Void, Error>) {
            lock.lock()
            let cont = continuation
            continuation = nil
            lock.unlock()
            guard let cont else { return }
            switch result {
            case .success:
                cont.resume()
            case .failure(let err):
                cont.resume(throwing: err)
            }
        }

        func urlSession(
            _ session: URLSession,
            downloadTask: URLSessionDownloadTask,
            didWriteData bytesWritten: Int64,
            totalBytesWritten: Int64,
            totalBytesExpectedToWrite: Int64
        ) {
            onProgress(totalBytesWritten, totalBytesExpectedToWrite)
        }

        func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
            if let http = downloadTask.response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                let code = http.statusCode
                finish(.failure(NSError(domain: "AutoUpdate", code: 3, userInfo: [
                    NSLocalizedDescriptionKey: L("Failed to download MacFanController.dmg (HTTP \(code)).", "下載 MacFanController.dmg 失敗（HTTP \(code)）。")
                ])))
                return
            }
            do {
                if FileManager.default.fileExists(atPath: destination.path) {
                    try FileManager.default.removeItem(at: destination)
                }
                try FileManager.default.moveItem(at: location, to: destination)
                lock.lock()
                movedFile = true
                lock.unlock()
                let finalSize = Int64((try? FileManager.default.attributesOfItem(atPath: destination.path)[.size] as? NSNumber)?.int64Value ?? 0)
                if finalSize > 0 {
                    onProgress(finalSize, finalSize)
                }
                finish(.success(()))
            } catch {
                finish(.failure(error))
            }
        }

        func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
            if let error {
                finish(.failure(error))
            } else {
                lock.lock()
                let moved = movedFile
                lock.unlock()
                if !moved {
                    finish(.failure(NSError(domain: "AutoUpdate", code: 3, userInfo: [
                        NSLocalizedDescriptionKey: L("Download completed without producing an update file.", "下載已完成但未產生更新檔案。")
                    ])))
                }
            }
        }
    }

    private func streamDownload(from url: URL, to destination: URL, manifest: AppUpdateManifest) async throws {
        var req = URLRequest(url: url)
        req.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        req.timeoutInterval = 120
        req.setValue("CoolMac/\(currentVersionString) (macOS)", forHTTPHeaderField: "User-Agent")

        final class SessionBox: @unchecked Sendable {
            var session: URLSession?
            var task: URLSessionDownloadTask?
        }
        let box = SessionBox()

        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                let delegate = DownloadProgressDelegate(
                    destination: destination,
                    onProgress: { [weak self] received, expected in
                        let denominator = expected > 0 ? Double(expected) : Double(max(received + 512_000, 4_000_000))
                        let rawFrac = max(0.0, min(1.0, Double(received) / denominator))
                        let mapped = 0.02 + rawFrac * 0.78
                        Task { @MainActor [weak self] in
                            guard let self else { return }
                            if case .downloading(_, let prev, let prevRx, _) = self.state {
                                let prevPct = Int((prev * 100.0).rounded())
                                let newPct = Int((mapped * 100.0).rounded())
                                if newPct == prevPct && (received - prevRx) < 131_072 && received != expected {
                                    return
                                }
                            }
                            self.state = .downloading(
                                manifest: manifest,
                                progress: mapped,
                                receivedBytes: received,
                                totalBytes: expected > 0 ? expected : 0
                            )
                        }
                    },
                    continuation: continuation
                )
                let config = URLSessionConfiguration.ephemeral
                config.timeoutIntervalForRequest = 60
                config.timeoutIntervalForResource = 300
                let session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
                let task = session.downloadTask(with: req)
                box.session = session
                box.task = task
                task.resume()
            }
        } onCancel: {
            box.task?.cancel()
            box.session?.invalidateAndCancel()
        }
        box.session?.finishTasksAndInvalidate()

        let finalBytes = Int64((try? FileManager.default.attributesOfItem(atPath: destination.path)[.size] as? NSNumber)?.int64Value ?? 0)
        self.state = .downloading(manifest: manifest, progress: 0.80, receivedBytes: finalBytes, totalBytes: finalBytes)
    }

    private nonisolated static func extractAppFromDMG(
        dmgURL: URL,
        workDir: URL,
        onProgress: (@Sendable (Double) -> Void)? = nil
    ) throws -> URL {
        let attachProc = Process()
        attachProc.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
        attachProc.arguments = ["attach", "-nobrowse", "-readonly", "-plist", dmgURL.path]

        let outPipe = Pipe()
        let errPipe = Pipe()
        attachProc.standardOutput = outPipe
        attachProc.standardError = errPipe

        try attachProc.run()
        attachProc.waitUntilExit()

        guard attachProc.terminationStatus == 0 else {
            let errText = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? "hdiutil attach failed"
            throw NSError(domain: "AutoUpdate", code: 4, userInfo: [NSLocalizedDescriptionKey: errText])
        }

        let plistData = outPipe.fileHandleForReading.readDataToEndOfFile()
        guard let plist = try PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any],
              let entities = plist["system-entities"] as? [[String: Any]] else {
            throw NSError(domain: "AutoUpdate", code: 5, userInfo: [
                NSLocalizedDescriptionKey: L("Could not parse mounted DMG volume list.", "無法解析已掛載的 DMG 磁碟區清單。")
            ])
        }

        let mountPoint = entities.compactMap { $0["mount-point"] as? String }.first
        guard let mountPoint else {
            throw NSError(domain: "AutoUpdate", code: 6, userInfo: [
                NSLocalizedDescriptionKey: L("No mount point found in update DMG.", "在更新 DMG 中找不到掛載點。")
            ])
        }

        defer {
            let detach = Process()
            detach.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
            detach.arguments = ["detach", mountPoint, "-force"]
            try? detach.run()
            detach.waitUntilExit()
        }

        onProgress?(0.35)
        let mountedVolumeURL = URL(fileURLWithPath: mountPoint, isDirectory: true)
        let expectedApp = "CoolMac.app"
        let candidateNames = ["CoolMac.app", "MacFanController.app", "Mac Fan Controller.app"]
        let subAppURL = candidateNames
            .map { mountedVolumeURL.appendingPathComponent($0, isDirectory: true) }
            .first { FileManager.default.fileExists(atPath: $0.path) }
        let rootContentsURL = mountedVolumeURL.appendingPathComponent("Contents/Info.plist")
        let mountedAppURL: URL? = subAppURL ?? (FileManager.default.fileExists(atPath: rootContentsURL.path) ? mountedVolumeURL : nil)

        guard let mountedAppURL else {
            throw NSError(domain: "AutoUpdate", code: 7, userInfo: [
                NSLocalizedDescriptionKey: L("\(expectedApp) was not found inside the downloaded DMG.", "在下載的 DMG 中找不到 \(expectedApp)。")
            ])
        }

        let infoPlistURL = mountedAppURL.appendingPathComponent("Contents/Info.plist")
        let allowedBundleID = "com.coolmac.MacFanController"
        guard let infoDict = NSDictionary(contentsOf: infoPlistURL) as? [String: Any],
              let bundleID = infoDict["CFBundleIdentifier"] as? String,
              bundleID == allowedBundleID else {
            throw NSError(domain: "AutoUpdate", code: 8, userInfo: [
                NSLocalizedDescriptionKey: L("Downloaded application bundle identifier did not match CoolMac bundle identifiers.", "下載的應用程式 Bundle 識別碼與 CoolMac 不符。")
            ])
        }

        let stagedAppURL = workDir.appendingPathComponent(expectedApp, isDirectory: true)
        if FileManager.default.fileExists(atPath: stagedAppURL.path) {
            try FileManager.default.removeItem(at: stagedAppURL)
        }
        try FileManager.default.copyItem(at: mountedAppURL, to: stagedAppURL)
        onProgress?(0.85)

        // Strip quarantine xattr on staged app
        let xattrProc = Process()
        xattrProc.executableURL = URL(fileURLWithPath: "/usr/bin/xattr")
        xattrProc.arguments = ["-cr", stagedAppURL.path]
        try? xattrProc.run()
        xattrProc.waitUntilExit()
        onProgress?(1.0)

        return stagedAppURL
    }

    public nonisolated static func resolveUpdateTarget(currentBundleURL: URL) -> (targetAppURL: URL, legacyBundleToRemove: String?) {
        let targetAppName = "CoolMac.app"
        let applicationsTarget = URL(fileURLWithPath: "/Applications/\(targetAppName)", isDirectory: true)
        let path = currentBundleURL.standardizedFileURL.path
        let isEphemeralOrReadOnlyMount = path.hasPrefix("/Volumes/") || path.contains("/AppTranslocation/")

        guard currentBundleURL.pathExtension == "app", !isEphemeralOrReadOnlyMount else {
            let legacy = currentBundleURL.pathExtension == "app" ? nil : "/Applications/MacFanController.app"
            return (applicationsTarget, legacy)
        }

        if currentBundleURL.lastPathComponent != targetAppName {
            let renamedTarget = currentBundleURL.deletingLastPathComponent().appendingPathComponent(targetAppName, isDirectory: true)
            return (renamedTarget, currentBundleURL.path)
        }
        return (currentBundleURL, nil)
    }

    private nonisolated static func shellSingleQuoted(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private nonisolated static func appleScriptDoubleQuoted(_ value: String) -> String {
        let escaped = value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "\"" + escaped + "\""
    }

    private func launchDetachedInstallerAndTerminate(stagedAppURL: URL, workDir: URL) throws {
        let (targetAppURL, legacyBundleToRemove) = Self.resolveUpdateTarget(currentBundleURL: Bundle.main.bundleURL)

        let pid = ProcessInfo.processInfo.processIdentifier
        let scriptURL = workDir.appendingPathComponent("install_update.sh")

        let currentUID = getuid()
        let currentGID = getgid()
        let helperInstalled = PrivilegedSMCWriter.helperInstalledPath
        let legacyRemoveCommand = legacyBundleToRemove.map { "rm -rf \(Self.shellSingleQuoted($0)) 2>/dev/null || true" } ?? "true"
        let adminSwapCmd = "TMP_NEW=\(Self.shellSingleQuoted(targetAppURL.path + ".new")); BACKUP=\(Self.shellSingleQuoted(targetAppURL.path + ".bak")); TARGET=\(Self.shellSingleQuoted(targetAppURL.path)); STAGED=\(Self.shellSingleQuoted(stagedAppURL.path)); rm -rf \"$TMP_NEW\" \"$BACKUP\" && ditto \"$STAGED\" \"$TMP_NEW\" && ( [ ! -e \"$TARGET\" ] || mv \"$TARGET\" \"$BACKUP\" ) && mv \"$TMP_NEW\" \"$TARGET\" && rm -rf \"$BACKUP\" && /usr/sbin/chown -R \(currentUID):\(currentGID) \"$TARGET\" && /usr/bin/xattr -cr \"$TARGET\""
        let osascriptSource = "do shell script \(Self.appleScriptDoubleQuoted(adminSwapCmd)) with administrator privileges"

        let script = """
        #!/bin/sh
        PID=\(pid)
        STAGED="$1"
        TARGET="$2"
        WORKDIR="$3"
        HELPER=\(Self.shellSingleQuoted(helperInstalled))
        TMP_NEW="${TARGET}.new"
        BACKUP="${TARGET}.bak"

        i=0
        while kill -0 "$PID" 2>/dev/null && [ $i -lt 50 ]; do
          sleep 0.2
          i=$((i + 1))
        done

        swap_app() {
          rm -rf "$TMP_NEW" "$BACKUP" 2>/dev/null || return 1
          ditto "$STAGED" "$TMP_NEW" 2>/dev/null || return 1
          if [ -e "$TARGET" ]; then
            mv "$TARGET" "$BACKUP" 2>/dev/null || { rm -rf "$TMP_NEW" 2>/dev/null; return 1; }
          fi
          if mv "$TMP_NEW" "$TARGET" 2>/dev/null; then
            rm -rf "$BACKUP" 2>/dev/null || true
            return 0
          fi
          if [ -e "$BACKUP" ]; then
            mv "$BACKUP" "$TARGET" 2>/dev/null || true
          fi
          rm -rf "$TMP_NEW" 2>/dev/null || true
          return 1
        }

        if swap_app; then
          \(legacyRemoveCommand)
          /usr/bin/xattr -cr "$TARGET" 2>/dev/null || true
        else
          /usr/bin/osascript -e \(Self.shellSingleQuoted(osascriptSource)) >/dev/null 2>&1
        fi

        if [ -u "$HELPER" ] && [ -x "$HELPER" ] && [ -x "$TARGET/Contents/MacOS/MacFanHelper" ]; then
          "$HELPER" upgrade-helper "$TARGET/Contents/MacOS/MacFanHelper" >/dev/null 2>&1 || true
        fi

        sleep 0.4
        /usr/bin/open -n "$TARGET" >/dev/null 2>&1 &
        sleep 1.0
        rm -rf "$WORKDIR" >/dev/null 2>&1
        """

        try script.write(to: scriptURL, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)

        let launcher = Process()
        launcher.executableURL = URL(fileURLWithPath: "/usr/bin/nohup")
        launcher.arguments = ["/bin/sh", scriptURL.path, stagedAppURL.path, targetAppURL.path, workDir.path]
        launcher.standardOutput = FileHandle.nullDevice
        launcher.standardError = FileHandle.nullDevice
        try launcher.run()

        NSApplication.shared.terminate(nil)
    }

    // MARK: - User Alerts

    public func presentUpdateAvailableAlert(manifest: AppUpdateManifest) {
        NSApp.activate()
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = L("A New Version of CoolMac is Available (v\(manifest.version))", "CoolMac 有新版本可用 (v\(manifest.version))")
        let notes = manifest.releaseNotes?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let notes, !notes.isEmpty {
            alert.informativeText = L("You are currently running v\(currentVersionString).\n\nWhat’s New:\n\(notes)", "您目前使用版本 v\(currentVersionString)。\n\n更新內容：\n\(notes)")
        } else {
            alert.informativeText = L("CoolMac v\(manifest.version) (Build \(manifest.build)) is ready to download and install. You are currently running v\(currentVersionString).", "CoolMac v\(manifest.version)（建置 \(manifest.build)）已可下載安裝。您目前使用版本 v\(currentVersionString)。")
        }
        alert.addButton(withTitle: L("Install & Relaunch", "安裝並重新啟動"))
        alert.addButton(withTitle: L("Later", "稍後"))

        let response = alert.runModal()
        if response == .alertFirstButtonReturn {
            downloadAndInstall(manifest: manifest)
        }
    }

    private func presentUpToDateAlert(version: String) {
        NSApp.activate()
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = L("You’re Up to Date!", "已是最新版本！")
        alert.informativeText = L("CoolMac v\(version) (Build \(currentBuildNumber)) is currently the newest version available.", "CoolMac v\(version)（建置 \(currentBuildNumber)）已是目前的最新版本。")
        alert.addButton(withTitle: L("OK", "好"))
        alert.runModal()
    }

    private func presentErrorAlert(title: String, message: String) {
        NSApp.activate()
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: L("OK", "好"))
        alert.runModal()
    }
}
