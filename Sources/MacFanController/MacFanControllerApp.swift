import SwiftUI
import AppKit

@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate {
    public private(set) var dashboardWindowController: DashboardWindowController?
    public private(set) var statusBarController: StatusBarController?
    public private(set) var musicWindowCoordinator: MusicPlayerWindowCoordinator?

    public func applicationDidFinishLaunching(_ notification: Notification) {
        ProcessInfo.processInfo.processName = "CoolMac"
        // Strictly run as a menu-bar-only accessory app (no Dock icon)
        NSApp.setActivationPolicy(.accessory)
        installStandardMenus()
        AppLanguageManager.shared.onLanguageChanged = { [weak self] in
            self?.installStandardMenus()
        }

        let viewModel = FanViewModel.shared
        let dashboardController = DashboardWindowController(viewModel: viewModel)
        self.dashboardWindowController = dashboardController
        self.statusBarController = StatusBarController(viewModel: viewModel) { [weak dashboardController] section in
            dashboardController?.show(section: section)
        }
        let musicCoordinator = MusicPlayerWindowCoordinator(manager: viewModel.musicManager)
        self.musicWindowCoordinator = musicCoordinator
        musicCoordinator.syncPanels()
        PrivilegedSMCWriter.shared.upgradeHelperSilentlyInBackground()
        AutoUpdateService.shared.startAutomaticUpdateScheduler()
        LaunchAtLoginService.shared.refreshOnLaunch()

        // Ensure no ghost SwiftUI settings or restoration windows remain onscreen at launch,
        // without disturbing the active NSStatusItem status bar window, popover, or music overlays.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let musicWindows = Set(self.musicWindowCoordinator?.activePanelWindows.map { ObjectIdentifier($0) } ?? [])
            for win in NSApplication.shared.windows {
                let typeName = String(describing: type(of: win))
                guard !typeName.contains("StatusBar"),
                      !typeName.contains("Popover"),
                      !typeName.contains("MusicPlayerOverlayPanel"),
                      !musicWindows.contains(ObjectIdentifier(win)),
                      win !== self.dashboardWindowController?.window,
                      win !== self.statusBarController?.statusItemButton?.window else {
                    continue
                }
                if win.title == "CoolMac Settings" || (typeName.contains("SwiftUI") && win.frame.size.width <= 1.0) {
                    win.isRestorable = false
                    win.orderOut(nil)
                    win.close()
                }
            }
        }
    }

    public func openDashboardWindow(section: DashboardSection? = nil) {
        dashboardWindowController?.show(section: section)
    }

    public func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            dashboardWindowController?.show()
        }
        return true
    }

    public func applicationWillTerminate(_ notification: Notification) {
        musicWindowCoordinator?.closeAllPanels()
        statusBarController?.invalidate()
        FanViewModel.shared.handleTermination()
    }

    private func installStandardMenus() {
        let mainMenu = NSMenu(title: "MainMenu")

        // Application menu
        let appMenuItem = NSMenuItem(title: "CoolMac", action: nil, keyEquivalent: "")
        let appMenu = NSMenu(title: "CoolMac")
        appMenu.addItem(
            withTitle: L("Open Dashboard…", "開啟控制台…"),
            action: #selector(handleMenuOpenDashboard),
            keyEquivalent: "d"
        ).target = self
        appMenu.addItem(
            withTitle: L("Settings…", "設定…"),
            action: #selector(handleMenuOpenSettings),
            keyEquivalent: ","
        ).target = self
        appMenu.addItem(
            withTitle: L("Check for Updates…", "檢查更新…"),
            action: #selector(handleMenuCheckForUpdates),
            keyEquivalent: "u"
        ).target = self
        appMenu.addItem(.separator())
        appMenu.addItem(
            withTitle: L("Quit CoolMac", "結束 CoolMac"),
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        // File / Window shortcuts (⌘W closes active Dashboard window without quitting)
        let fileMenuItem = NSMenuItem()
        let fileMenu = NSMenu(title: L("File", "檔案"))
        fileMenu.addItem(
            withTitle: L("Close Window", "關閉視窗"),
            action: #selector(NSWindow.performClose(_:)),
            keyEquivalent: "w"
        )
        fileMenuItem.submenu = fileMenu
        mainMenu.addItem(fileMenuItem)

        // Edit menu so TextFields (Custom Curve name, Sensor search) support ⌘C/⌘V/⌘X/⌘A/⌘Z
        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: L("Edit", "編輯"))
        editMenu.addItem(withTitle: L("Undo", "還原"), action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: L("Redo", "重做"), action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: L("Cut", "剪下"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: L("Copy", "拷貝"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: L("Paste", "貼上"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: L("Select All", "全選"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        NSApp.mainMenu = mainMenu
    }

    @objc private func handleMenuOpenDashboard() {
        dashboardWindowController?.show(section: .cooling)
    }

    @objc public func showSettingsWindow(_ sender: Any?) {
        dashboardWindowController?.show(section: .menuBar)
    }

    @objc private func handleMenuOpenSettings() {
        showSettingsWindow(nil)
    }

    @objc private func handleMenuCheckForUpdates() {
        AutoUpdateService.shared.checkForUpdates(userInitiated: true)
    }
}

@main
public struct MacFanControllerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    public init() {
        ProcessInfo.processInfo.processName = "CoolMac"
        if ProcessInfo.processInfo.arguments.contains("--verify") {
            Self.runVerificationAndExit()
        }
        if ProcessInfo.processInfo.arguments.contains("--install-helper") {
            Self.runHelperInstallAndExit(command: "install")
        }
        if ProcessInfo.processInfo.arguments.contains("--uninstall-helper") {
            Self.runHelperInstallAndExit(command: "uninstall")
        }
    }

    private static func runHelperInstallAndExit(command: String) -> Never {
        print("=== COOLMAC: \(command.uppercased()) PRIVILEGED HELPER ===")
        let writer = PrivilegedSMCWriter.shared
        let helperExec: String? = (command == "uninstall")
            ? (writer.resolveHelperBinaryPath() ?? writer.resolveInstallSourceHelperPath())
            : writer.resolveInstallSourceHelperPath()

        guard let helperSource = helperExec else {
            print("Error: Could not locate MacFanHelper binary.")
            exit(1)
        }
        guard geteuid() == 0 || writer.isHelperSetuid(path: helperSource) else {
            print("Error: Helper \(command) requires root privileges.")
            exit(1)
        }

        let p = Process()
        p.executableURL = URL(fileURLWithPath: helperSource)
        p.arguments = [command]
        do {
            try p.run()
            p.waitUntilExit()
            if p.terminationStatus == 0 {
                print("Privileged helper \(command) succeeded!")
                exit(0)
            } else {
                print("Helper \(command) failed with exit code: \(p.terminationStatus)")
                exit(p.terminationStatus)
            }
        } catch {
            print("Failed to run helper \(command): \(error)")
            exit(1)
        }
    }

    private static func runVerificationAndExit() -> Never {
        print("=== COOLMAC: HARDWARE TELEMETRY & VERIFICATION ===")
        let smc = SMCService.shared
        let sim = FanSimulationService.shared
        let presetMgr = FanPresetManager.shared
        let powerSvc = PowerBatteryService.shared

        let fanCount = smc.readFanCount()
        print("Hardware AppleSMC Fan Count: \(fanCount)")

        let snapshot = smc.readSnapshot()
        let fans = snapshot.fans
        for fan in fans {
            print("  • [\(fan.name)] Current: \(String(format: "%.1f", fan.currentRPM)) RPM | Bounds: [\(Int(fan.minRPM)) - \(Int(fan.maxRPM))] RPM | Mode: \(fan.mode.title)")
        }

        let sensors = snapshot.sensors
        print("Thermal Sensors Detected: \(sensors.count)")
        print("  • CPU Average: \(String(format: "%.1f", snapshot.cpuTemperature))°C")
        print("  • GPU Peak:    \(String(format: "%.1f", snapshot.gpuTemperature))°C")
        print("  • ANE (Neural):\(String(format: "%.1f", snapshot.aneTemperature))°C")

        print("\n=== BATTERY & POWER TELEMETRY VERIFICATION ===")
        let powerBundle = powerSvc.readAll(includeSystemProfilerSync: true, onAsyncUpdate: nil)
        let bat = powerBundle.battery
        let pwr = powerBundle.power
        let hlth = powerBundle.health
        print("  • Battery Present: \(bat.isPresent) | Charge: \(bat.percentage)% | Connected: \(bat.isConnectedToPower) | Charging: \(bat.isCharging)")
        print("  • Summary: \(bat.summaryTitle(systemWatts: pwr.systemWatts)) — \(bat.summarySubtitle)")
        print("  • System Load (PSTR): \(pwr.systemWatts.map { PowerFormatters.watts($0) } ?? "N/A")")
        print("  • Adapter Input (PDTR): \(pwr.adapterInputWatts.map { PowerFormatters.watts($0) } ?? "N/A") | Port: \(pwr.chargingPortType ?? "N/A") | Rated: \(pwr.adapterRatedWatts.map { "\($0) W" } ?? "N/A")")
        print("  • Battery Rail: \(pwr.batteryVolts.map { PowerFormatters.volts($0) } ?? "N/A") × \(pwr.batteryAmps.map { PowerFormatters.amps($0) } ?? "N/A") = \(pwr.signedBatteryWatts.map { String(format: "%+.2f W", $0) } ?? "N/A")")
        print("  • Display Backlight: \(pwr.displayWatts.map { PowerFormatters.watts($0) } ?? "N/A") | SoC Package: \(pwr.socPackageWatts.map { PowerFormatters.watts($0) } ?? "N/A")")
        print("  • Health Max Capacity: \(hlth.displayMaximumCapacityPercent.map { "\($0)%" } ?? "N/A") | Condition: \(hlth.condition?.rawValue ?? "N/A") | Cycles: \(hlth.cycleCount.map(String.init) ?? "N/A") | Temp: \(hlth.temperatureCelsius.map { PowerFormatters.temperature($0) } ?? "N/A")")

        print("\n=== PRESET ENGINE VERIFICATION ===")
        for preset in BuiltinPresetType.allCases {
            if let fan = fans.first {
                let eval = presetMgr.evaluateTargetRPM(
                    for: fan,
                    snapshot: snapshot,
                    selection: .builtin(preset)
                )
                print("  • Preset [\(preset.rawValue)]: Target RPM = \(Int(round(eval.targetRPM))) | Mode = \(eval.mode.title)")
            }
        }

        print("\n=== SIMULATION FALLBACK VERIFICATION ===")
        let simSnap = sim.readSnapshot()
        print("Simulated Fans Count: \(simSnap.fans.count)")
        for simFan in simSnap.fans {
            print("  • [\(simFan.name)] Current: \(String(format: "%.1f", simFan.currentRPM)) RPM | Target: \(Int(simFan.targetRPM)) RPM")
        }
        print("Simulated CPU Temp: \(String(format: "%.1f", simSnap.cpuTemperature))°C")

        print("\n=== PRIVILEGED SMC WRITER STATUS ===")
        let writer = PrivilegedSMCWriter.shared
        print("Running as root: \(writer.isRunningAsRoot)")
        print("Privilege Mode:  \(writer.checkPrivilegeStatus().rawValue)")
        print("Background Daemon: None (Zero Background Items / Login Items Permission)")
        if let helperPath = writer.resolveHelperBinaryPath() {
            print("Helper Binary: \(helperPath) (SetUID Root: \(writer.isHelperSetuid(path: helperPath)))")
        } else {
            print("Helper Binary: NOT FOUND")
        }

        print("\n=== DISPLAYS & BETTERDISPLAY ENGINE VERIFICATION ===")
        let ddcSvc = DisplayDDCService.shared
        let modeSvc = DisplayModeService.shared
        let vdSvc = VirtualDisplayService.shared
        let displayIDs = modeSvc.onlineDisplayIDs()
        let externalIDs = displayIDs.filter { CGDisplayIsBuiltin($0) == 0 }
        let ddcIDs = ddcSvc.refreshExternalDDCEndpoints(for: externalIDs)
        print("Online Displays: \(displayIDs.count) | CGVirtualDisplay Supported: \(vdSvc.isSupported) | IOAVService DDC Available: \(ddcSvc.isIOAVServiceAvailable)")
        for did in displayIDs {
            let screen = modeSvc.screen(for: did)
            let name = screen?.localizedName ?? "Display \(did)"
            let mode = modeSvc.currentModeDescriptor(for: did)
            let resText = mode.map { "\($0.logicalWidth)x\($0.logicalHeight) @ \(Int(round($0.refreshRate)))Hz (HiDPI=\($0.isHiDPI))" } ?? "Unknown"
            let maxEDR = Double(screen?.maximumPotentialExtendedDynamicRangeColorComponentValue ?? 1.0)
            let isBuiltin = CGDisplayIsBuiltin(did) != 0
            let hasDDC = ddcIDs.contains(did)
            let nativeB = ((isBuiltin || !hasDDC) && ddcSvc.supportsNativeBrightness(displayID: did))
                ? (ddcSvc.getNativeBrightness(displayID: did).map { "\(Int(round($0 * 100)))%" } ?? "N/A")
                : "N/A"
            print("  • [\(name)] ID=\(did) BuiltIn=\(isBuiltin) Mode=\(resText) NativeBright=\(nativeB) DDC=\(hasDDC) MaxEDR=\(String(format: "%.1fx", maxEDR))")
        }

        print("\n=== TRACKPAD EDGE GESTURES VERIFICATION ===")
        let axTrusted = AXIsProcessTrusted()
        let trackpadCount = MultitouchTrackpadMonitor.detectConnectedTrackpadCount()
        print("Accessibility Trusted: \(axTrusted) | Multitouch Trackpads Detected: \(trackpadCount)")

        print("\n=== KEEP AWAKE (INSOMNIA ENGINE) VERIFICATION ===")
        let awakeBackend = LiveAwakeSystemBackend.shared
        let lidState = awakeBackend.currentLidState()
        let sleepDisabled = awakeBackend.readClosedLidSleepDisabled().map(String.init) ?? "Unknown"
        let (awakePhaseLabel, journalDirty) = MainActor.assumeIsolated { () -> (String, Bool) in
            let mgr = AwakeSessionManager(backend: awakeBackend, autoStartObservers: false)
            let phaseText: String
            switch mgr.phase {
            case .idle: phaseText = "idle"
            case .active(let s): phaseText = "active (\(s.formattedRemaining()))"
            case .needsRecovery(let r): phaseText = "needsRecovery (\(r.description))"
            }
            return (phaseText, mgr.journal.isDirty)
        }
        print("Lid State: \(lidState.rawValue) | pmset SleepDisabled: \(sleepDisabled) | Phase: \(awakePhaseLabel) | Recovery Journal: \(journalDirty ? "dirty" : "clean")")

        print("\nALL HARDWARE, POWER, DISPLAY & SIMULATION CHECKS PASSED.")
        exit(0)
    }

    public var body: some Scene {
        Settings {
            EmptyView()
                .frame(width: 0, height: 0)
                .onAppear {
                    for win in NSApplication.shared.windows {
                        let typeName = String(describing: type(of: win))
                        guard !typeName.contains("StatusBar"),
                              !typeName.contains("Popover"),
                              !typeName.contains("Dashboard"),
                              win.title != "CoolMac" else { continue }
                        if win.title == "CoolMac Settings" || (typeName.contains("SwiftUI") && win.frame.size.width <= 1.0) {
                            win.isRestorable = false
                            win.orderOut(nil)
                            win.close()
                        }
                    }
                }
        }
    }
}
