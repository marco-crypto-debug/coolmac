import AppKit
import Foundation
import Observation
import ServiceManagement

public enum LaunchAtLoginStatus: Equatable, Sendable {
    case disabled
    case enabled
    case requiresApproval
    case enabledViaLaunchAgent

    public var isEnabled: Bool {
        switch self {
        case .enabled, .requiresApproval, .enabledViaLaunchAgent:
            return true
        case .disabled:
            return false
        }
    }
}

public protocol LaunchAtLoginBackend: Sendable {
    var isBundledApp: Bool { get }
    var bundlePath: String { get }
    var bundleIdentifier: String { get }
    var launchAgentPlistURL: URL { get }

    func smAppServiceStatus() -> SMAppService.Status
    func registerSMAppService() throws
    func unregisterSMAppService() throws
    @MainActor func openSystemLoginItemsSettings()
}

public struct SystemLaunchAtLoginBackend: LaunchAtLoginBackend {
    public init() {}

    public var isBundledApp: Bool {
        Bundle.main.bundleURL.pathExtension.caseInsensitiveCompare("app") == .orderedSame
    }

    public var bundlePath: String {
        Bundle.main.bundleURL.path
    }

    public var bundleIdentifier: String {
        Bundle.main.bundleIdentifier ?? "com.coolmac.MacFanController"
    }

    public var launchAgentPlistURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("LaunchAgents", isDirectory: true)
            .appendingPathComponent("\(bundleIdentifier).plist", isDirectory: false)
    }

    public func smAppServiceStatus() -> SMAppService.Status {
        SMAppService.mainApp.status
    }

    public func registerSMAppService() throws {
        try SMAppService.mainApp.register()
    }

    public func unregisterSMAppService() throws {
        try SMAppService.mainApp.unregister()
    }

    @MainActor
    public func openSystemLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}

@MainActor
@Observable
public final class LaunchAtLoginService {
    public static let shared = LaunchAtLoginService()

    public private(set) var status: LaunchAtLoginStatus = .disabled
    public private(set) var lastErrorMessage: String? = nil

    public var isEnabled: Bool {
        status.isEnabled
    }

    public var requiresApproval: Bool {
        status == .requiresApproval
    }

    public var statusDescription: String {
        switch status {
        case .disabled:
            return L("Launch CoolMac automatically in your menu bar when you log in", "登入時自動在選單列啟動 CoolMac")
        case .enabled:
            return L("CoolMac starts automatically at login", "CoolMac 已設定於登入時自動啟動")
        case .requiresApproval:
            return L("Waiting for approval in System Settings → General → Login Items", "等待在「系統設定 → 一般 → 登入項目」中核准")
        case .enabledViaLaunchAgent:
            return L("CoolMac starts automatically at login (Login LaunchAgent)", "CoolMac 已設定於登入時自動啟動（登入 LaunchAgent）")
        }
    }

    private final class ActivationObserverToken: @unchecked Sendable {
        var observer: NSObjectProtocol?

        deinit {
            if let observer {
                NotificationCenter.default.removeObserver(observer)
            }
        }
    }

    private let backend: LaunchAtLoginBackend
    @ObservationIgnored private let activationObserverToken: ActivationObserverToken?

    public init(backend: LaunchAtLoginBackend = SystemLaunchAtLoginBackend(), observeAppActivation: Bool = true) {
        self.backend = backend
        let token = observeAppActivation ? ActivationObserverToken() : nil
        self.activationObserverToken = token
        refreshStatus()

        if let token {
            token.observer = NotificationCenter.default.addObserver(
                forName: NSApplication.didBecomeActiveNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.refreshStatus()
                }
            }
        }
    }

    public func refreshOnLaunch() {
        refreshStatus()
        if status == .enabledViaLaunchAgent, backend.isBundledApp {
            syncLaunchAgentBundlePathIfNeeded()
        }
    }

    public func refreshStatus() {
        let smStatus = backend.isBundledApp ? backend.smAppServiceStatus() : .notFound
        switch smStatus {
        case .enabled:
            status = .enabled
            return
        case .requiresApproval:
            status = .requiresApproval
            return
        case .notRegistered, .notFound:
            break
        @unknown default:
            break
        }

        if FileManager.default.fileExists(atPath: backend.launchAgentPlistURL.path) {
            status = .enabledViaLaunchAgent
        } else {
            status = .disabled
        }
    }

    @discardableResult
    public func setEnabled(_ enabled: Bool) -> Bool {
        lastErrorMessage = nil

        if enabled {
            guard backend.isBundledApp else {
                lastErrorMessage = L("Open at Login is available when running from the CoolMac.app bundle.", "「登入時開啟」僅在從 CoolMac.app 執行時可用。")
                refreshStatus()
                return false
            }

            do {
                try backend.registerSMAppService()
                let smStatus = backend.smAppServiceStatus()
                if smStatus == .enabled || smStatus == .requiresApproval {
                    removeFallbackLaunchAgentIfPresent()
                    refreshStatus()
                    return true
                }
            } catch {
                // Ad-hoc signed or moved apps can be rejected by SMAppService on some macOS builds;
                // fall back cleanly to a per-user LaunchAgent plist so Open at Login remains functional.
                do {
                    try writeFallbackLaunchAgentPlist()
                    refreshStatus()
                    return true
                } catch let fallbackError {
                    lastErrorMessage = L("Unable to enable Open at Login: \(fallbackError.localizedDescription)", "無法啟用「登入時開啟」：\(fallbackError.localizedDescription)")
                    refreshStatus()
                    return false
                }
            }

            // SMAppService returned without throwing, but status remained notRegistered/notFound
            do {
                try writeFallbackLaunchAgentPlist()
                refreshStatus()
                return true
            } catch let fallbackError {
                lastErrorMessage = L("Unable to enable Open at Login: \(fallbackError.localizedDescription)", "無法啟用「登入時開啟」：\(fallbackError.localizedDescription)")
                refreshStatus()
                return false
            }
        } else {
            var unregisterError: Error?
            if backend.isBundledApp {
                let smStatus = backend.smAppServiceStatus()
                if smStatus == .enabled || smStatus == .requiresApproval {
                    do {
                        try backend.unregisterSMAppService()
                    } catch {
                        unregisterError = error
                    }
                }
            }

            removeFallbackLaunchAgentIfPresent()
            refreshStatus()

            if status == .disabled {
                return true
            }

            if let unregisterError {
                lastErrorMessage = L("Unable to disable Open at Login: \(unregisterError.localizedDescription)", "無法停用「登入時開啟」：\(unregisterError.localizedDescription)")
            }
            return false
        }
    }

    public func toggle() {
        _ = setEnabled(!isEnabled)
    }

    public func openSystemLoginItemsSettings() {
        backend.openSystemLoginItemsSettings()
    }

    private func writeFallbackLaunchAgentPlist() throws {
        let plistURL = backend.launchAgentPlistURL
        let directoryURL = plistURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)

        let payload: [String: Any] = [
            "Label": backend.bundleIdentifier,
            "ProgramArguments": ["/usr/bin/open", "-a", backend.bundlePath],
            "RunAtLoad": true,
            "ProcessType": "Interactive"
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: payload, format: .xml, options: 0)
        try data.write(to: plistURL, options: .atomic)
    }

    private func removeFallbackLaunchAgentIfPresent() {
        let plistURL = backend.launchAgentPlistURL
        if FileManager.default.fileExists(atPath: plistURL.path) {
            try? FileManager.default.removeItem(at: plistURL)
        }
    }

    private func syncLaunchAgentBundlePathIfNeeded() {
        let plistURL = backend.launchAgentPlistURL
        guard let data = try? Data(contentsOf: plistURL),
              let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
              let args = plist["ProgramArguments"] as? [String] else {
            return
        }
        let expectedArgs = ["/usr/bin/open", "-a", backend.bundlePath]
        if args != expectedArgs {
            try? writeFallbackLaunchAgentPlist()
        }
    }
}
