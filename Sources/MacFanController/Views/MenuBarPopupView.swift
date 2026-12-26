import SwiftUI
import AppKit

public enum PopoverRoute: Equatable, Sendable {
    case summary
    case batteryDetails
    case keepAwake
    case displays
    case trackpad
    case music
}

public struct MenuBarPopupView: View {

    @Environment(\.colorScheme) private var colorScheme
    @Bindable public var viewModel: FanViewModel
    public var onOpenDashboard: () -> Void
    public var onDismissPopover: () -> Void
    public var showsStandaloneBackground: Bool

    @State private var route: PopoverRoute
    @State private var isBatteryHeaderHovered = false
    @State private var isCoolingHeaderHovered = false
    @State private var isGearHovered = false
    @State private var isMenuHovered = false
    @State private var isInfoHovered = false
    @State private var showTelemetryInfoPopover = false

    public init(
        viewModel: FanViewModel,
        initialRoute: PopoverRoute = .summary,
        showsStandaloneBackground: Bool = false,
        onDismissPopover: @escaping () -> Void = {},
        onOpenDashboard: @escaping () -> Void
    ) {
        self.viewModel = viewModel
        self._route = State(initialValue: initialRoute)
        self.showsStandaloneBackground = showsStandaloneBackground
        self.onDismissPopover = onDismissPopover
        self.onOpenDashboard = onOpenDashboard
    }

    private var averageRPM: Float {
        viewModel.averageRPM
    }

    private var appVersionText: String {
        let isRecognized = Bundle.main.bundleIdentifier == "com.coolmac.MacFanController"
        let prefix = "v"
        if isRecognized,
           let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String {
            return "\(prefix)\(short)"
        }
        return "\(prefix)1.3.4"
    }

    private var updater: AutoUpdateService {
        AutoUpdateService.shared
    }

    private var launchAtLogin: LaunchAtLoginService {
        LaunchAtLoginService.shared
    }

    private var batteryAccentColor: Color {
        switch viewModel.batteryState.tintRole {
        case .positive: return .green
        case .caution: return .orange
        case .critical: return .red
        case .primary: return .primary
        case .secondary: return .secondary
        }
    }

    public var body: some View {
        Group {
            switch route {
            case .summary:
                summaryPage
            case .batteryDetails:
                batteryDetailsPage
            case .keepAwake:
                PopoverKeepAwakePage(
                    manager: viewModel.awakeManager,
                    onBack: {
                        route = .summary
                    },
                    onOpenDashboard: {
                        openDashboard(section: .keepAwake)
                    }
                )
            case .displays:
                PopoverDisplaysPage(
                    displayManager: viewModel.displayManager,
                    onBack: {
                        route = .summary
                    },
                    onOpenDisplayDashboard: {
                        openDashboard(section: .displays)
                    }
                )
            case .trackpad:
                PopoverTrackpadPage(
                    trackpadManager: viewModel.trackpadManager,
                    onBack: {
                        route = .summary
                    },
                    onOpenTrackpadDashboard: {
                        openDashboard(section: .trackpad)
                    }
                )
            case .music:
                PopoverMusicPlayerPage(
                    musicManager: viewModel.musicManager,
                    onBack: {
                        route = .summary
                    },
                    onOpenDashboard: {
                        openDashboard(section: .music)
                    }
                )
            }
        }
        .id(AppLanguageManager.shared.current)
        .environment(\.locale, AppLanguageManager.shared.current.locale)
        .padding(14)
        .frame(width: 332)
        .fixedSize(horizontal: false, vertical: true)
        .background {
            if showsStandaloneBackground {
                VisualEffectView(material: .popover, blendingMode: .behindWindow)
            }
        }
    }

    // MARK: - Route 1: Summary View

    private var summaryPage: some View {
        VStack(alignment: .leading, spacing: 12) {
            batterySummaryModule

            Divider()
                .opacity(0.45)

            coolingSummaryHeader

            if viewModel.isSafetyTripped {
                safetyAlertPill
            }

            if !viewModel.isSimulatedMode
                && !viewModel.isAuthorized
                && (viewModel.hardwareFanCount > 0 && viewModel.isManualOrCurveOverride) {
                authorizationPill
            }

            if let err = viewModel.lastErrorMessage {
                errorAlertPill(message: err)
            }

            if let manifest = updater.availableManifest {
                updateAvailablePill(manifest: manifest)
            }

            presetsGridSection

            if !viewModel.fans.isEmpty {
                quickManualSliderSection
            }

            powerSourceAutomationSection

            Divider()
                .opacity(0.45)

            popoverFooter
        }
    }

    private var batterySummaryModule: some View {
        VStack(alignment: .leading, spacing: 9) {
            Button {
                route = .batteryDetails
                viewModel.setPopoverBatteryDetailsVisible(true)
            } label: {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(
                                viewModel.batteryState.isCharging
                                    ? Color.green.opacity(0.16)
                                    : Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.06)
                            )
                            .frame(width: 32, height: 32)

                        Image(systemName: viewModel.batteryState.symbolName)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(batteryAccentColor)
                    }

                    VStack(alignment: .leading, spacing: 1.5) {
                        HStack(spacing: 6) {
                            Text(viewModel.batteryState.summaryTitle(systemWatts: viewModel.powerTelemetry.systemWatts))
                                .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(.primary)

                            if let maxCap = viewModel.batteryHealth.displayMaximumCapacityPercent, maxCap < 100 {
                                Text(L("\(maxCap)% Health", "健康度 \(maxCap)%"))
                                    .font(.system(size: 10, weight: .medium, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1.5)
                                    .background(Color.primary.opacity(0.07), in: Capsule())
                            }
                        }

                        Text(viewModel.batteryState.summarySubtitle)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 6)

                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(isBatteryHeaderHovered ? Color.primary.opacity(0.07) : Color.clear)
                )
                .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
            .onHover { isBatteryHeaderHovered = $0 }
            .help(L("Inspect real-time power flow, adapter details, and battery health", "檢視即時電力流向、充電器詳情與電池健康度"))

            PowerInfoBarView(state: viewModel.powerInfoBarState)

            lowPowerModeQuickButton

            cinemaModeQuickToggle

            keepAwakeQuickButton

            displaysQuickButton

            trackpadQuickButton

            if viewModel.musicManager.settings.isSurfaceEnabled(.menuBar) {
                MenuBarMusicMiniCard(musicManager: viewModel.musicManager) {
                    route = .music
                }
            }
        }
    }

    private var cinemaModeQuickToggle: some View {
        let manager = viewModel.cinemaSoundManager
        let isActive = manager.isEnabled
        let errorMessage = manager.lastErrorMessage
        let summaryLabel = manager.statusSummaryLabel

        return VStack(spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: errorMessage != nil ? "exclamationmark.triangle.fill" : (manager.isXTCAutoBypassed && isActive ? "airpodspro" : "hifispeaker.2.fill"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(errorMessage != nil ? .orange : (isActive ? (manager.isXTCAutoBypassed ? .teal : .purple) : .secondary))

                VStack(alignment: .leading, spacing: 0.5) {
                    Text(L("Cinema Mode", "劇院模式"))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.primary)
                    Text(summaryLabel)
                        .font(.system(size: 10, design: .rounded))
                        .foregroundStyle(errorMessage != nil ? .orange : .secondary)
                        .lineLimit(1)
                }

                Spacer()

                Toggle("", isOn: Binding(
                    get: { manager.isEnabled },
                    set: { manager.setEnabled($0) }
                ))
                .toggleStyle(.switch)
                .controlSize(.mini)
                .labelsHidden()
            }
            .contentShape(Rectangle())
            .onTapGesture {
                manager.toggle()
            }

            if isActive {
                VStack(spacing: 6) {
                    HStack(spacing: 4) {
                        ForEach(CinemaSoundMode.allCases) { mode in
                            let selected = (manager.mode == mode)
                            Button {
                                manager.setMode(mode)
                            } label: {
                                Text(mode.compactTitle)
                                    .font(.system(size: 9.5, weight: selected ? .semibold : .medium))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.82)
                                    .foregroundStyle(selected ? .white : .secondary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 3.5)
                                    .padding(.horizontal, 2)
                                    .background(
                                        Capsule(style: .continuous)
                                            .fill(selected ? Color.purple : Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.06))
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    VStack(spacing: 4) {
                        HStack(spacing: 6) {
                            Text(L("Spatial Depth", "空間感強度"))
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("\(manager.intensityPercent)%")
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(.purple)
                        }
                        PanelCapsuleSlider(
                            value: Binding(
                                get: { manager.intensity },
                                set: { manager.setIntensity($0) }
                            ),
                            in: 0.0...1.0,
                            leadingSymbol: "speaker.wave.3.fill",
                            tint: .purple,
                            animateExternalChanges: false,
                            showsZeroAsOff: false
                        )
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isActive ? Color.purple.opacity(colorScheme == .dark ? 0.16 : 0.10) : Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.055))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(isActive ? Color.purple.opacity(0.35) : Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    private var keepAwakeQuickButton: some View {
        let manager = viewModel.awakeManager
        let isActive = manager.isSessionActive
        let needsRecovery: Bool = {
            if case .needsRecovery = manager.phase { return true }
            return false
        }()
        let summaryLabel: String = {
            if needsRecovery {
                return L("Recovery required", "需要復原系統狀態")
            }
            if let session = manager.activeSession {
                return session.allowClosedLid
                    ? L("Closed-lid awake enabled", "已啟用闔蓋防休眠")
                    : L("Timed keep-awake active", "定時防休眠運作中")
            }
            return L("Timed awake & closed-lid mode", "定時防休眠與闔蓋運作")
        }()

        return Button {
            route = .keepAwake
        } label: {
            HStack(spacing: 8) {
                Image(systemName: needsRecovery ? "exclamationmark.triangle.fill" : (isActive ? "eye.fill" : "eye.slash"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(needsRecovery ? .orange : (isActive ? .cyan : .secondary))

                VStack(alignment: .leading, spacing: 0.5) {
                    Text(L("Keep Awake", "防休眠"))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.primary)
                    Text(summaryLabel)
                        .font(.system(size: 10, design: .rounded))
                        .foregroundStyle(needsRecovery ? .orange : .secondary)
                        .lineLimit(1)
                }

                Spacer()

                if isActive {
                    Text(manager.shortCountdownText)
                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.cyan)
                        .padding(.horizontal, 5.5)
                        .padding(.vertical, 1.5)
                        .background(Color.cyan.opacity(0.16), in: Capsule())
                } else if needsRecovery {
                    Text(L("FIX", "復原"))
                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 5.5)
                        .padding(.vertical, 1.5)
                        .background(Color.orange.opacity(0.16), in: Capsule())
                } else {
                    Text(L("Off", "關閉"))
                        .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                }

                Image(systemName: "chevron.right")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.055))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var trackpadQuickButton: some View {
        let manager = viewModel.trackpadManager
        let enabled = manager.settings.isEnabled
        let summaryLabel: String = {
            if !enabled {
                return L("Edge slides & corner shortcuts (Off)", "邊緣滑動與角落捷徑（關閉）")
            }
            if !manager.isAccessibilityTrusted {
                return L("Accessibility permission required", "需要輔助使用權限")
            }
            return manager.settings.swapSides
                ? L("Volume (L) · Brightness (R) · Media", "音量（左）· 亮度（右）· 媒體")
                : L("Brightness (L) · Volume (R) · Media", "亮度（左）· 音量（右）· 媒體")
        }()

        return Button {
            route = .trackpad
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "hand.draw.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(enabled ? .teal : .secondary)

                VStack(alignment: .leading, spacing: 0.5) {
                    Text(L("Trackpad Edges", "觸控板邊緣"))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.primary)
                    Text(summaryLabel)
                        .font(.system(size: 10, design: .rounded))
                        .foregroundStyle(!manager.isAccessibilityTrusted && enabled ? .orange : .secondary)
                        .lineLimit(1)
                }

                Spacer()

                if enabled {
                    Text(L("ON", "開啟"))
                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        .foregroundStyle(.teal)
                        .padding(.horizontal, 5.5)
                        .padding(.vertical, 1.5)
                        .background(Color.teal.opacity(0.16), in: Capsule())
                }

                Image(systemName: "chevron.right")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.055))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var displaysQuickButton: some View {
        let displays = viewModel.displayManager.displays
        let xdrActive = displays.contains(where: { $0.xdrBoostEnabled })
        let summaryLabel: String = {
            if let main = displays.first {
                if displays.count > 1 {
                    return L("\(displays.count) Displays · \(main.activeResolutionSummary)", "\(displays.count) 部顯示器 · \(main.activeResolutionSummary)")
                }
                return main.activeResolutionSummary
            }
            return L("Brightness, HiDPI & Virtual Screens", "亮度、HiDPI 與虛擬螢幕")
        }()

        return Button {
            route = .displays
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "display.2")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(xdrActive ? .orange : .purple)

                VStack(alignment: .leading, spacing: 0.5) {
                    Text(L("Displays & Brightness", "顯示器與亮度"))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.primary)
                    Text(summaryLabel)
                        .font(.system(size: 10, design: .rounded))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                if xdrActive {
                    Text("XDR")
                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 5.5)
                        .padding(.vertical, 1.5)
                        .background(Color.orange.opacity(0.16), in: Capsule())
                }

                Image(systemName: "chevron.right")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.055))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .help(L("Adjust display brightness, DDC/CI contrast, XDR boost, HiDPI scaling, and virtual screens", "調整顯示器亮度、DDC/CI 對比、XDR 增強、HiDPI 縮放與虛擬螢幕"))
    }

    private var lowPowerModeQuickButton: some View {
        let isOn = viewModel.batteryState.isLowPowerMode
        return Button {
            viewModel.toggleLowPowerMode()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: isOn ? "battery.100percent.circle.fill" : "leaf.fill")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(isOn ? Color.black.opacity(0.88) : Color.yellow)

                Text(L("Low Power Mode", "低耗電模式"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(isOn ? Color.black.opacity(0.88) : Color.primary)

                Spacer()

                if viewModel.isTogglingLowPowerMode {
                    ProgressView()
                        .controlSize(.mini)
                } else {
                    Text(isOn ? L("On", "開啟") : L("Off", "關閉"))
                        .font(.system(size: 10.5, weight: .bold, design: .rounded))
                        .foregroundStyle(isOn ? Color.black.opacity(0.88) : Color.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(
                            Capsule()
                                .fill(isOn ? Color.black.opacity(0.14) : Color.primary.opacity(0.08))
                        )
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6.5)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(
                        isOn
                            ? Color(red: 1.0, green: 0.80, blue: 0.16)
                            : Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.055)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(
                        isOn ? Color.orange.opacity(0.45) : Color.primary.opacity(0.08),
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(.plain)
        .disabled(viewModel.isTogglingLowPowerMode)
        .help(isOn ? L("Disable macOS Low Power Mode", "停用 macOS 低耗電模式") : L("Enable macOS Low Power Mode to reduce energy usage", "啟用 macOS 低耗電模式以降低耗電量"))
    }

    private var coolingSummaryHeader: some View {
        let isZeroStop = viewModel.isManualZeroStopActive
        let coolingTint: Color = isZeroStop ? .orange : (viewModel.isManualOrCurveOverride ? .teal : .blue)
        let activeModeTitle = viewModel.displayTitle(for: viewModel.activeSelection)
        return HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(coolingTint.opacity(colorScheme == .dark ? 0.18 : 0.12))
                    .frame(width: 32, height: 32)

                SpinningFanGlyphView(
                    rpm: isZeroStop ? 0 : viewModel.averageRPM,
                    minRPM: viewModel.averageMinRPM,
                    maxRPM: viewModel.averageMaxRPM,
                    pointSize: 14.5,
                    color: coolingTint
                )
            }

            VStack(alignment: .leading, spacing: 1.5) {
                HStack(spacing: 6) {
                    Text(
                        isZeroStop
                            ? L("Cooling · OFF (0 RPM)", "散熱 · 關閉（0 RPM）")
                            : "\(activeModeTitle) · \(viewModel.averageFanPercentage)%"
                    )
                        .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(isZeroStop ? .orange : .primary)
                        .lineLimit(1)

                    if viewModel.isSimulatedMode {
                        Text(L("Sim", "模擬"))
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(Color.orange.opacity(0.16), in: Capsule())
                    }
                }

                HStack(spacing: 5) {
                    if isZeroStop && averageRPM > 100 {
                        Text(L("0 RPM target (\(Int(round(averageRPM)).formatted()) spinning down)", "目標 0 RPM（\(Int(round(averageRPM)).formatted()) 減速中）"))
                            .foregroundStyle(.orange)
                    } else {
                        Text("\(Int(round(isZeroStop ? 0 : averageRPM)).formatted()) RPM")
                    }
                    Text("·")
                    Text("CPU \(Int(round(viewModel.cpuTemperature)))°C")
                        .foregroundStyle(viewModel.cpuTemperature > 78 ? .orange : .secondary)
                    Text("·")
                    Text("GPU \(Int(round(viewModel.gpuTemperature)))°C")
                }
                .font(.system(size: 11.5, weight: .regular, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }

            Spacer(minLength: 4)

            Button {
                openDashboard(section: .cooling)
            } label: {
                PanelActionGlyph(
                    systemName: "slider.horizontal.3",
                    size: 12.5,
                    isHovered: isCoolingHeaderHovered
                )
            }
            .buttonStyle(.plain)
            .onHover { isCoolingHeaderHovered = $0 }
            .help(L("Open Cooling & Fan Curves", "開啟散熱與風扇曲線"))
        }
        .padding(.horizontal, 4)
    }

    @ViewBuilder
    private func presetButton(for preset: BuiltinPresetType) -> some View {
        let isSelected = (viewModel.activeSelection == .builtin(preset))
        Button {
            viewModel.selectPreset(.builtin(preset))
        } label: {
            HStack(spacing: 6) {
                Image(systemName: preset.iconName)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(isSelected ? Color.white : Color.accentColor)
                    .frame(width: 14)

                Text(preset.localizedTitle)
                    .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 9)
            .padding(.vertical, 6.5)
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(
                        isSelected
                            ? Color.accentColor
                            : Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.055)
                    )
            )
        }
        .buttonStyle(.plain)
    }

    private var presetsGridSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                GridRow {
                    ForEach(BuiltinPresetType.allCases.prefix(2), id: \.self) { preset in
                        presetButton(for: preset)
                    }
                }
                GridRow {
                    ForEach(BuiltinPresetType.allCases.suffix(from: 2), id: \.self) { preset in
                        presetButton(for: preset)
                    }
                }
            }

            if !viewModel.customPresets.isEmpty {
                VStack(spacing: 4) {
                    ForEach(viewModel.customPresets) { custom in
                        let isSelected = (viewModel.activeSelection == .custom(custom.id))
                        Button {
                            viewModel.selectPreset(.custom(custom.id))
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "chart.xyaxis.line")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(isSelected ? Color.white : Color.indigo)
                                Text(custom.name)
                                    .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                                    .lineLimit(1)
                                Spacer()
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .foregroundStyle(isSelected ? Color.white : Color.primary)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(
                                        isSelected
                                            ? Color.indigo
                                            : Color.primary.opacity(colorScheme == .dark ? 0.07 : 0.05)
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(L("Delete Preset", "刪除預設"), role: .destructive) {
                                viewModel.deleteCustomPreset(id: custom.id)
                            }
                        }
                    }
                }
            }
        }
    }

    private var quickManualSliderSection: some View {
        VStack(alignment: .leading, spacing: 5) {
            if let firstFan = viewModel.fans.first {
                let detentBound = viewModel.detentRPM(for: firstFan)
                let maxBound = Double(max(Float(detentBound) + 100.0, firstFan.maxRPM))
                let sliderValue = viewModel.sliderRPM(for: firstFan)
                let isFanOff = sliderValue <= 1.0 && viewModel.activeSelection != .builtin(.auto)

                HStack(spacing: 6) {
                    Text(L("Manual Fan Speed", "手動風扇轉速"))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)

                    Spacer()

                    Text(isFanOff ? L("OFF · 0 RPM", "關閉 · 0 RPM") : "\(Int(round(sliderValue)).formatted()) RPM")
                        .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(
                            isFanOff
                                ? .orange
                                : (viewModel.activeSelection == .manualFixed ? .teal : .secondary)
                        )

                    if viewModel.activeSelection != .builtin(.auto) {
                        Button {
                            viewModel.selectPreset(.builtin(.auto))
                        } label: {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .help(L("Restore System Auto fan control", "恢復系統自動風扇控制"))
                    }
                }

                PanelCapsuleSlider(
                    value: Binding<Double>(
                        get: { viewModel.sliderRPM(for: firstFan) },
                        set: { val in
                            viewModel.setManualRPM(fanIndex: firstFan.id, rpm: Float(val), persist: false)
                        }
                    ),
                    in: 0.0...maxBound,
                    detentValue: detentBound,
                    leadingSymbol: "fanblades.fill",
                    tint: .teal,
                    animateExternalChanges: viewModel.activeSelection != .manualFixed,
                    onEditingChanged: { editing in
                        if !editing {
                            viewModel.persistManualRPM()
                        }
                    }
                )

                HStack {
                    Text(L("Off", "關閉"))
                        .foregroundStyle(isFanOff ? .orange : .secondary)
                    Spacer()
                    Text(L("Max (\(Int(maxBound).formatted()) RPM)", "最高（\(Int(maxBound).formatted()) RPM）"))
                        .foregroundStyle(.secondary)
                }
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .monospacedDigit()
                .padding(.horizontal, 2)
            }
        }
    }

    private var powerSourceAutomationSection: some View {
        let autoCfg = viewModel.powerAutomation
        let isOn = autoCfg.isEnabled
        let acTitle = viewModel.displayTitle(for: autoCfg.pluggedInSelection)
        let batTitle = viewModel.displayTitle(for: autoCfg.batterySelection)

        return HStack(spacing: 8) {
            Button {
                viewModel.togglePowerAutomation()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: isOn ? "bolt.badge.automatic.fill" : "bolt.badge.automatic")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(isOn ? Color.white : Color.accentColor)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(L("Plug-In Auto Mode", "接電自動模式"))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(isOn ? Color.white : Color.primary)
                        Text(L("AC: \(acTitle) · Bat: \(batTitle)", "電源：\(acTitle) · 電池：\(batTitle)"))
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(isOn ? Color.white.opacity(0.86) : Color.secondary)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)

            Menu {
                Section(L("When Plugged In (AC Power)", "連接電源時（AC）")) {
                    ForEach(BuiltinPresetType.allCases, id: \.self) { preset in
                        Button {
                            var updated = viewModel.powerAutomation
                            updated.pluggedInSelection = .builtin(preset)
                            updated.isEnabled = true
                            viewModel.updatePowerAutomation(updated)
                        } label: {
                            HStack {
                                Text(preset.localizedTitle)
                                if autoCfg.pluggedInSelection == .builtin(preset) {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                    ForEach(viewModel.customPresets) { custom in
                        Button {
                            var updated = viewModel.powerAutomation
                            updated.pluggedInSelection = .custom(custom.id)
                            updated.isEnabled = true
                            viewModel.updatePowerAutomation(updated)
                        } label: {
                            HStack {
                                Text(custom.name)
                                if autoCfg.pluggedInSelection == .custom(custom.id) {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }

                Section(L("When On Battery", "使用電池時")) {
                    ForEach(BuiltinPresetType.allCases, id: \.self) { preset in
                        Button {
                            var updated = viewModel.powerAutomation
                            updated.batterySelection = .builtin(preset)
                            updated.isEnabled = true
                            viewModel.updatePowerAutomation(updated)
                        } label: {
                            HStack {
                                Text(preset.localizedTitle)
                                if autoCfg.batterySelection == .builtin(preset) {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                    ForEach(viewModel.customPresets) { custom in
                        Button {
                            var updated = viewModel.powerAutomation
                            updated.batterySelection = .custom(custom.id)
                            updated.isEnabled = true
                            viewModel.updatePowerAutomation(updated)
                        } label: {
                            HStack {
                                Text(custom.name)
                                if autoCfg.batterySelection == .custom(custom.id) {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }

                if viewModel.isSimulatedMode {
                    Divider()
                    Button {
                        viewModel.toggleSimulatedPowerSource()
                    } label: {
                        Label(
                            viewModel.batteryState.isConnectedToPower
                                ? L("Simulate Unplugging AC Adapter", "模擬拔除電源充電器")
                                : L("Simulate Plugging In AC Adapter", "模擬接上電源充電器"),
                            systemImage: viewModel.batteryState.isConnectedToPower ? "powerplug.slash" : "powerplug.fill"
                        )
                    }
                }
            } label: {
                Text(isOn ? L("On", "開啟") : L("Off", "關閉"))
                    .font(.system(size: 10.5, weight: .bold, design: .rounded))
                    .foregroundStyle(isOn ? Color.white : Color.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(
                        Capsule()
                            .fill(isOn ? Color.white.opacity(0.22) : Color.primary.opacity(0.08))
                    )
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6.5)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(
                    isOn
                        ? Color.accentColor
                        : Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.055)
                )
        )
    }

    private var popoverFooter: some View {
        HStack(spacing: 8) {
            Button {
                openDashboard(section: .cooling)
            } label: {
                HStack(spacing: 5) {
                    PanelActionGlyph(systemName: "gearshape", size: 13, isHovered: isGearHovered)
                    Text(L("Dashboard", "控制台"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(isGearHovered ? .primary : .secondary)
                }
            }
            .buttonStyle(.plain)
            .onHover { isGearHovered = $0 }
            .help(L("Open CoolMac window", "開啟 CoolMac 視窗"))

            Spacer()

            Text(appVersionText)
                .font(.system(size: 11, weight: .regular, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.tertiary)

            Menu {
                Button {
                    openDashboard(section: .cooling)
                } label: {
                    Label(L("Cooling & Fans…", "散熱與風扇…"), systemImage: "fanblades.fill")
                }

                Button {
                    openDashboard(section: .batteryPower)
                } label: {
                    Label(L("Battery & Power…", "電池與電力…"), systemImage: "bolt.batteryblock.fill")
                }

                Button {
                    openDashboard(section: .displays)
                } label: {
                    Label(L("Displays & HiDPI…", "顯示器與 HiDPI…"), systemImage: "display.2")
                }

                Button {
                    openDashboard(section: .menuBar)
                } label: {
                    Label(L("Menu Bar & Icon…", "選單列與圖示…"), systemImage: "menubar.rectangle")
                }

                Divider()

                Button {
                    openSystemBatterySettings()
                } label: {
                    Label(L("System Battery Settings…", "系統電池設定…"), systemImage: "battery.100percent")
                }

                if !viewModel.isSimulatedMode && viewModel.isAuthorized && !PrivilegedSMCWriter.shared.isRunningAsRoot {
                    Button {
                        viewModel.revokeAuthorization()
                    } label: {
                        Label(L("Revoke Root Access (Read-Only)", "撤銷管理員權限（唯讀）"), systemImage: "lock.rotation")
                    }
                }

                Divider()

                Button {
                    if let manifest = updater.availableManifest {
                        updater.presentUpdateAvailableAlert(manifest: manifest)
                    } else {
                        updater.checkForUpdates(userInitiated: true)
                    }
                } label: {
                    Label(
                        updater.availableManifest.map { L("Install Update (v\($0.version))…", "安裝更新（v\($0.version)）…") } ?? L("Check for Updates…", "檢查更新…"),
                        systemImage: "arrow.triangle.2.circlepath.circle"
                    )
                }

                Toggle(
                    isOn: Binding(
                        get: { launchAtLogin.isEnabled },
                        set: { _ = launchAtLogin.setEnabled($0) }
                    )
                ) {
                    Label(L("Open at Login", "登入時開啟"), systemImage: "power.circle")
                }

                if launchAtLogin.requiresApproval {
                    Button {
                        launchAtLogin.openSystemLoginItemsSettings()
                    } label: {
                        Label(L("Approve Login Item in Settings…", "前往設定核准登入項目…"), systemImage: "gearshape")
                    }
                }

                Toggle(
                    isOn: Binding(
                        get: { updater.automaticallyChecksForUpdates },
                        set: { updater.automaticallyChecksForUpdates = $0 }
                    )
                ) {
                    Label(L("Automatically Check for Updates", "自動檢查更新"), systemImage: "clock.arrow.2.circlepath")
                }

                Divider()

                Button(role: .destructive) {
                    NSApplication.shared.terminate(nil)
                } label: {
                    Label(L("Quit CoolMac", "結束 CoolMac"), systemImage: "power")
                }
            } label: {
                PanelActionGlyph(systemName: "ellipsis.circle", size: 14, isHovered: isMenuHovered)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .onHover { isMenuHovered = $0 }
        }
    }

    // MARK: - Route 2: Battery & Power Details View

    private var batteryDetailsBody: some View {
        VStack(alignment: .leading, spacing: 10) {
            PanelDetailRowsView(rows: buildBatteryDetailRows())

            if !viewModel.topEnergyApps.isEmpty {
                Divider()
                    .opacity(0.35)
                    .padding(.horizontal, 6)

                VStack(alignment: .leading, spacing: 4) {
                    Text(L("High Energy Impact", "高耗電項目"))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)

                    HighEnergyAppsListView(apps: viewModel.topEnergyApps, compact: true)
                }
            }
        }
    }

    private var batteryDetailsPage: some View {
        VStack(alignment: .leading, spacing: 11) {
            NavigationBackRow(
                title: viewModel.batteryState.summaryTitle(systemWatts: viewModel.powerTelemetry.systemWatts),
                onBack: {
                    route = .summary
                    viewModel.setPopoverBatteryDetailsVisible(false)
                },
                trailing: {
                    Button {
                        showTelemetryInfoPopover.toggle()
                    } label: {
                        PanelActionGlyph(systemName: "info.circle", size: 13, isHovered: isInfoHovered)
                    }
                    .buttonStyle(.plain)
                    .onHover { isInfoHovered = $0 }
                    .popover(isPresented: $showTelemetryInfoPopover, arrowEdge: .bottom) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(L("Power Telemetry Sources", "電力遙測來源"))
                                .font(.system(size: 12.5, weight: .semibold))
                            Text(L("Reads unprivileged AppleSMC power rails (PSTR system load, PDTR adapter input, B0AV×B0AC battery rail, PDBR display backlight, D1–D4 USB-C output) combined with AppleSmartBattery and SPPowerDataType health metrics.", "讀取非特權 AppleSMC 電力軌道（PSTR 系統負載、PDTR 充電器輸入、B0AV×B0AC 電池軌道、PDBR 顯示器背光、D1–D4 USB-C 輸出），並結合 AppleSmartBattery 與 SPPowerDataType 健康度指標。"))
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(12)
                        .frame(width: 260)
                    }
                }
            )

            Text(viewModel.batteryState.summarySubtitle)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6)

            if let flow = viewModel.powerFlowState {
                BatteryPowerFlowView(
                    state: flow,
                    sourceCardWidth: 64,
                    branchCardWidth: 98
                )
                .padding(.vertical, 2)
            } else {
                PowerInfoBarView(state: viewModel.powerInfoBarState)
            }

            lowPowerModeQuickButton

            Divider()
                .opacity(0.45)

            VerticalCapLayout(maxHeight: 520) {
                ViewThatFits(in: .vertical) {
                    batteryDetailsBody
                        .fixedSize(horizontal: false, vertical: true)

                    ScrollView(.vertical, showsIndicators: true) {
                        batteryDetailsBody
                            .padding(.trailing, 4)
                    }
                    .frame(height: 520)
                }
            }

            Divider()
                .opacity(0.45)

            HStack(spacing: 8) {
                Button {
                    openDashboard(section: .batteryPower)
                } label: {
                    Label(L("Power Dashboard", "電力控制台"), systemImage: "chart.xyaxis.line")
                        .font(.system(size: 11.5, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Spacer()

                Button {
                    openSystemBatterySettings()
                } label: {
                    Text(L("Battery Settings…", "電池設定…"))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func buildBatteryDetailRows() -> [PanelDetailRowModel] {
        var rows: [PanelDetailRowModel] = []
        let p = viewModel.powerTelemetry
        let h = viewModel.batteryHealth
        let b = viewModel.batteryState

        if let sys = p.systemWatts {
            rows.append(PanelDetailRowModel(id: "sys_w", label: L("System Load", "系統負載"), value: PowerFormatters.watts(sys)))
        }
        if let input = p.adapterInputWatts, b.isConnectedToPower || input >= 1.0 {
            rows.append(PanelDetailRowModel(id: "in_w", label: L("Adapter Input", "充電器輸入"), value: PowerFormatters.watts(input)))
        }
        if let signed = p.signedBatteryWatts {
            let role: BatteryTintRole = signed > 0.25 ? .positive : (signed < -0.25 ? .caution : .secondary)
            let prefix = signed > 0.25 ? "+" : (signed < -0.25 ? "−" : "")
            rows.append(PanelDetailRowModel(
                id: "bat_w",
                label: L("Battery Rail", "電池軌道"),
                value: "\(prefix)\(PowerFormatters.watts(abs(signed)))",
                valueTint: role
            ))
        }
        if let disp = p.displayWatts, disp >= 0.05 {
            rows.append(PanelDetailRowModel(id: "disp_w", label: L("Display Backlight", "顯示器背光"), value: PowerFormatters.watts(disp)))
        }
        if let soc = p.socPackageWatts, soc >= 0.1 {
            rows.append(PanelDetailRowModel(id: "soc_w", label: L("SoC Package", "SoC 封裝功耗"), value: PowerFormatters.watts(soc)))
        }
        for port in p.usbPorts {
            rows.append(PanelDetailRowModel(
                id: "usb_\(port.channel)",
                label: port.displayLabel,
                value: PowerFormatters.watts(port.watts)
            ))
        }

        if b.isConnectedToPower {
            var adapterParts: [String] = []
            if let rated = p.adapterRatedWatts {
                adapterParts.append("\(rated) W")
            }
            if let port = p.chargingPortType {
                adapterParts.append(port)
            }
            if !adapterParts.isEmpty {
                rows.append(PanelDetailRowModel(
                    id: "adapter_info",
                    label: L("Power Adapter", "電源轉接器"),
                    value: adapterParts.joined(separator: " · ")
                ))
            }
        }

        if let volts = p.batteryVolts {
            rows.append(PanelDetailRowModel(id: "volts", label: L("Pack Voltage", "電池電壓"), value: PowerFormatters.volts(volts)))
        }
        if let amps = p.batteryAmps {
            rows.append(PanelDetailRowModel(id: "amps", label: L("Pack Current", "電池電流"), value: PowerFormatters.amps(amps)))
        }

        if let maxPct = h.displayMaximumCapacityPercent {
            if let curMAh = h.maximumCapacityMAh {
                rows.append(PanelDetailRowModel(
                    id: "health_cap",
                    label: L("Maximum Capacity", "最大容量"),
                    value: "\(maxPct)% · \(curMAh.formatted()) mAh"
                ))
            } else {
                rows.append(PanelDetailRowModel(id: "health_cap", label: L("Maximum Capacity", "最大容量"), value: "\(maxPct)%"))
            }
        }
        if let cond = h.condition {
            rows.append(PanelDetailRowModel(
                id: "cond",
                label: L("Condition", "電池狀態"),
                value: cond.localizedTitle,
                valueTint: cond == .normal ? .positive : .caution
            ))
        }
        if let cycles = h.cycleCount {
            rows.append(PanelDetailRowModel(id: "cycles", label: L("Cycle Count", "循環使用次數"), value: "\(cycles.formatted())"))
        }
        if let temp = h.temperatureCelsius {
            rows.append(PanelDetailRowModel(id: "bat_temp", label: L("Battery Temp", "電池溫度"), value: PowerFormatters.temperature(temp)))
        }
        rows.append(PanelDetailRowModel(
            id: "uptime",
            label: L("System Uptime", "系統運作時間"),
            value: PowerDurationFormatter.uptime(seconds: h.uptimeSeconds)
        ))
        return rows
    }

    // MARK: - Alert Pills & Actions

    private var safetyAlertPill: some View {
        HStack(spacing: 7) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
                .font(.system(size: 11.5))
            Text(viewModel.safetyMessage ?? L("Thermal Watchdog Active (Auto Restored)", "過熱保護已觸發（已恢復自動模式）"))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.red)
                .lineLimit(2)
            Spacer()
        }
        .padding(8)
        .background(Color.red.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func errorAlertPill(message: String) -> some View {
        HStack(spacing: 7) {
            Image(systemName: "exclamationmark.circle.fill")
                .foregroundStyle(.red)
                .font(.system(size: 11.5))
            Text(message)
                .font(.system(size: 11))
                .foregroundStyle(.primary)
                .lineLimit(2)
            Spacer()
            Button {
                viewModel.clearError()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(8)
        .background(Color.red.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var authorizationPill: some View {
        Button {
            viewModel.requestAuthorization()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(.orange)

                VStack(alignment: .leading, spacing: 1) {
                    Text(viewModel.isAuthorizing ? L("Authorizing…", "正在授權…") : L("Authorize Hardware Control", "授權硬體控制"))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.primary)
                    Text(L("Administrator access required for SMC fan & charge control", "SMC 風扇與充電控制需要管理員權限"))
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if viewModel.isAuthorizing {
                    ProgressView()
                        .controlSize(.mini)
                } else {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(Color.orange.opacity(0.13), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.orange.opacity(0.32), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(viewModel.isAuthorizing)
    }

    private func openDashboard(section: DashboardSection) {
        viewModel.selectedDashboardSection = section
        onDismissPopover()
        onOpenDashboard()
    }

    private func updateAvailablePill(manifest: AppUpdateManifest) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 13.5))
                    .foregroundStyle(.blue)

                VStack(alignment: .leading, spacing: 1) {
                    let titleApp = "CoolMac"
                    Text(L("\(titleApp) v\(manifest.version) Available", "\(titleApp) v\(manifest.version) 可供更新"))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.primary)
                    Text(updater.statusSummaryText)
                        .font(.system(size: 10))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                if let pct = updater.overallProgressPercent {
                    Text("\(pct)%")
                        .font(.system(size: 11.5, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.blue)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Color.blue.opacity(0.16), in: Capsule())
                } else {
                    Button(L("Update", "更新")) {
                        updater.downloadAndInstall(manifest: manifest)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.mini)
                }
            }

            if let progress = updater.overallProgress {
                ProgressView(value: progress, total: 1.0)
                    .progressViewStyle(.linear)
                    .tint(.blue)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Color.blue.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.blue.opacity(0.28), lineWidth: 1)
        )
    }

    private func openSystemBatterySettings() {
        onDismissPopover()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.battery") {
            NSWorkspace.shared.open(url)
        }
    }
}

struct VerticalCapLayout: Layout {
    var maxHeight: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let first = subviews.first else { return .zero }
        let effectiveMax = proposal.height.map { min($0, maxHeight) } ?? maxHeight
        let cappedProposal = ProposedViewSize(width: proposal.width, height: effectiveMax)
        return first.sizeThatFits(cappedProposal)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let first = subviews.first else { return }
        first.place(
            at: bounds.origin,
            anchor: .topLeading,
            proposal: ProposedViewSize(width: bounds.width, height: bounds.height)
        )
    }
}
