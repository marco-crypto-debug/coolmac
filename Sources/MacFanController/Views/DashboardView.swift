import AppKit
import SwiftUI

public struct DashboardView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.controlActiveState) private var controlActiveState
    @Bindable public var viewModel: FanViewModel

    @Namespace private var presetAnimationNamespace
    @State private var sensorSearchText: String = ""
    @State private var selectedSensorCategory: SensorCategory? = nil
    @State private var previewOverrideIsDark: Bool? = nil

    public init(viewModel: FanViewModel) {
        self.viewModel = viewModel
    }

    private var previewIsDarkBinding: Binding<Bool> {
        Binding<Bool>(
            get: { previewOverrideIsDark ?? (colorScheme == .dark) },
            set: { previewOverrideIsDark = $0 }
        )
    }

    public var body: some View {
        let currentLanguage = AppLanguageManager.shared.current
        HStack(spacing: 0) {
            sidebarPane
                .frame(width: 236)
                .background(
                    VisualEffectView(material: .sidebar, blendingMode: .behindWindow)
                )

            Divider()

            detailPane
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(nsColor: .windowBackgroundColor))
        }
        .id(currentLanguage)
        .environment(\.locale, currentLanguage.locale)
        .frame(minWidth: 880, idealWidth: 960, minHeight: 650, idealHeight: 750)
        .ignoresSafeArea(.container, edges: .top)
    }

    // MARK: - Sidebar Navigation (status-trio SettingsView style)

    private var sidebarSelectionFill: Color {
        controlActiveState == .inactive
            ? Color(nsColor: .unemphasizedSelectedContentBackgroundColor)
            : Color.accentColor.opacity(colorScheme == .dark ? 0.22 : 0.14)
    }

    private var sidebarPane: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Fixed top inset clearing macOS window traffic lights
            Color.clear.frame(height: 44)

            HStack(spacing: 9) {
                if let trioImg = viewModel.menuBarTrioImage(pointSize: 22, isDarkAppearance: colorScheme == .dark) {
                    Image(nsImage: trioImg)
                        .interpolation(.high)
                        .frame(width: 24, height: 24)
                } else {
                    TrioSettingsIcon(symbol: "fanblades.fill", tint: .blue, size: 24)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text("CoolMac")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(viewModel.isSimulatedMode ? L("Simulation Active", "模擬模式運作中") : L("Thermal & Power", "散熱與電力"))
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 14)

            VStack(alignment: .leading, spacing: 4) {
                ForEach(DashboardSection.allCases) { section in
                    sidebarRow(for: section)
                }
            }
            .padding(.horizontal, 10)

            Spacer()

            Divider()
                .opacity(0.5)
                .padding(.horizontal, 14)

            sidebarHardwareFooter
                .padding(12)
        }
    }

    private func sidebarTint(for section: DashboardSection) -> Color {
        switch section {
        case .cooling: return .blue
        case .batteryPower: return .green
        case .keepAwake: return .cyan
        case .displays: return .purple
        case .trackpad: return .teal
        case .music: return .pink
        case .cinemaSound: return .purple
        case .sensors: return .orange
        case .menuBar: return .indigo
        }
    }

    private func sidebarRow(for section: DashboardSection) -> some View {
        let isSelected = (viewModel.selectedDashboardSection == section)

        return Button {
            withAnimation(.easeInOut(duration: 0.15)) {
                viewModel.selectedDashboardSection = section
            }
        } label: {
            HStack(spacing: 10) {
                TrioSettingsIcon(
                    symbol: section.iconName,
                    tint: sidebarTint(for: section),
                    size: 23
                )

                Text(section.title)
                    .font(.system(size: 13, weight: isSelected ? .medium : .regular))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                if section == .batteryPower && viewModel.batteryState.isPresent {
                    Text("\(viewModel.batteryState.percentage)%")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(viewModel.batteryState.isCharging ? .green : .secondary)
                        .fixedSize()
                } else if section == .keepAwake {
                    if viewModel.awakeManager.isSessionActive {
                        Text(viewModel.awakeManager.shortCountdownText)
                            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.cyan)
                            .fixedSize()
                    } else if case .needsRecovery = viewModel.awakeManager.phase {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.orange)
                    }
                } else if section == .displays && !viewModel.displayManager.displays.isEmpty {
                    Text("\(viewModel.displayManager.displays.count)")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .fixedSize()
                } else if section == .trackpad && viewModel.trackpadManager.settings.isEnabled {
                    Text(L("On", "開啟"))
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.teal)
                        .fixedSize()
                } else if section == .music && viewModel.musicManager.settings.isEnabled {
                    if viewModel.musicManager.track.playbackState == .playing {
                        Image(systemName: "waveform")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.pink)
                    } else {
                        Text(L("On", "開啟"))
                            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(.pink)
                            .fixedSize()
                    }
                } else if section == .sensors && !viewModel.sensors.isEmpty {
                    Text("\(viewModel.sensors.count)")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .fixedSize()
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSelected ? sidebarSelectionFill : Color.clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var sidebarHardwareFooter: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 7) {
                    Image(systemName: "hifispeaker.2.fill")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(viewModel.cinemaSoundManager.isEnabled ? .purple : .secondary)
                    Text(L("Cinema Mode", "劇院模式"))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Toggle("", isOn: Binding(
                        get: { viewModel.cinemaSoundManager.isEnabled },
                        set: { viewModel.cinemaSoundManager.setEnabled($0) }
                    ))
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .labelsHidden()
                }

                if viewModel.cinemaSoundManager.isEnabled {
                    VStack(spacing: 3) {
                        HStack(spacing: 4) {
                            Text(L("Surround Intensity", "環繞強度"))
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            Text("\(viewModel.cinemaSoundManager.intensityPercent)%")
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(.purple)
                        }
                        Slider(
                            value: Binding(
                                get: { viewModel.cinemaSoundManager.intensity },
                                set: { viewModel.cinemaSoundManager.setIntensity($0) }
                            ),
                            in: 0.0...1.0
                        )
                        .controlSize(.mini)
                        .tint(.purple)
                    }
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(viewModel.cinemaSoundManager.isEnabled ? Color.purple.opacity(colorScheme == .dark ? 0.18 : 0.10) : Color.primary.opacity(colorScheme == .dark ? 0.06 : 0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(viewModel.cinemaSoundManager.isEnabled ? Color.purple.opacity(0.32) : Color.primary.opacity(0.08), lineWidth: 1)
            )
            .help(viewModel.cinemaSoundManager.lastErrorMessage ?? L("Spatial surround & bass boost", "空間立體環繞與低音強化"))

            HStack(spacing: 6) {
                Circle()
                    .fill(
                        viewModel.isSimulatedMode ? Color.orange :
                        (viewModel.hardwareFanCount == 0 ? Color.cyan :
                         (viewModel.isAuthorized ? Color.green :
                          (viewModel.isManualOrCurveOverride ? Color.yellow : Color.blue)))
                    )
                    .frame(width: 7.5, height: 7.5)

                Text(
                    viewModel.isSimulatedMode ? L("Simulated Hardware", "模擬硬體") :
                    (viewModel.hardwareFanCount == 0 ? L("Passive Cooling", "被動散熱") :
                     (viewModel.isAuthorized ? viewModel.privilegeStatus.localizedTitle :
                      (viewModel.isManualOrCurveOverride ? L("Auth Required", "需要授權") : L("Read-Only (Zero Perms)", "唯讀模式（無需權限）"))))
                )
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }

            if !viewModel.isSimulatedMode && viewModel.isAuthorized && !PrivilegedSMCWriter.shared.isRunningAsRoot {
                Button {
                    viewModel.revokeAuthorization()
                } label: {
                    Label(L("Revoke Root Access", "撤銷管理員權限"), systemImage: "lock.rotation")
                        .font(.system(size: 11.5, weight: .medium))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(viewModel.isAuthorizing)
                .help(L("Remove privileged helper and return to zero-permission Read-Only mode", "移除特權輔助程式並返回免權限唯讀模式"))
            }
        }
    }

    // MARK: - Right Detail Pane Router

    @ViewBuilder
    private var detailPane: some View {
        switch viewModel.selectedDashboardSection {
        case .cooling:
            coolingDetailPage
        case .batteryPower:
            batteryPowerDetailPage
        case .keepAwake:
            DashboardKeepAwakePage(manager: viewModel.awakeManager, viewModel: viewModel)
        case .displays:
            DisplaysDetailView(viewModel: viewModel, displayManager: viewModel.displayManager)
        case .trackpad:
            TrackpadDashboardView(viewModel: viewModel, trackpadManager: viewModel.trackpadManager)
        case .music:
            MusicPlayerDashboardView(viewModel: viewModel, musicManager: viewModel.musicManager)
        case .cinemaSound:
            CinemaSoundDashboardView(manager: viewModel.cinemaSoundManager)
        case .sensors:
            sensorsDetailPage
        case .menuBar:
            menuBarDetailPage
        }
    }

    private func pageHeader<Trailing: View>(
        title: String,
        subtitle: String,
        @ViewBuilder trailing: () -> Trailing = { EmptyView() }
    ) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            trailing()
        }
    }

    // MARK: - Section 1: Cooling & Fans

    private var coolingDetailPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TrioMetrics.groupSpacing) {
                pageHeader(
                    title: L("Cooling & Fans", "散熱與風扇"),
                    subtitle: viewModel.isSimulatedMode
                        ? L("Virtual dual-fan thermal inertia simulation", "虛擬雙風扇散熱慣性模擬")
                        : L("AppleSMC fan speed control, presets, and custom thermal response curves", "AppleSMC 風扇轉速控制、預設模式與自訂溫控曲線")
                ) {
                    if viewModel.fans.count > 1 {
                        Button {
                            viewModel.toggleLinkedManualControl()
                        } label: {
                            Label(
                                viewModel.isLinkedManualControl ? L("Linked Fans", "同步風扇") : L("Independent Fans", "獨立風扇"),
                                systemImage: viewModel.isLinkedManualControl ? "link" : "link.badge.plus"
                            )
                            .font(.system(size: 12, weight: .medium))
                        }
                        .buttonStyle(.bordered)
                        .tint(viewModel.isLinkedManualControl ? .teal : nil)
                        .help(L("Synchronize manual RPM percentage across all fans", "同步所有風扇的手動轉速百分比"))
                    }
                }

                if viewModel.isSafetyTripped {
                    safetyAlertBanner
                }
                if !viewModel.isSimulatedMode && viewModel.hardwareFanCount > 0 && !viewModel.isAuthorized && viewModel.isManualOrCurveOverride {
                    authorizationBanner
                }
                if viewModel.lastErrorMessage != nil {
                    errorBanner
                }

                presetPillSelector

                if viewModel.fans.isEmpty {
                    fanlessEmptyStateCard
                } else {
                    HStack(alignment: .top, spacing: 14) {
                        ForEach(viewModel.fans) { fan in
                            fanControlCard(for: fan)
                        }
                    }
                }

                powerSourceAutomationGroup

                TrioSettingsGroup(L("Thermal Overview", "溫度總覽")) {
                    HStack(spacing: 16) {
                        ThermalGaugeView(
                            temperature: viewModel.cpuTemperature,
                            title: L("CPU Average", "CPU 平均"),
                            icon: "cpu",
                            size: 108
                        )
                        .frame(maxWidth: .infinity)

                        ThermalGaugeView(
                            temperature: viewModel.gpuTemperature,
                            title: L("GPU Peak", "GPU 峰值"),
                            icon: "display",
                            size: 108
                        )
                        .frame(maxWidth: .infinity)

                        ThermalGaugeView(
                            temperature: viewModel.aneTemperature,
                            title: L("Neural Engine", "神經網路引擎"),
                            icon: "brain",
                            size: 108
                        )
                        .frame(maxWidth: .infinity)

                        ThermalGaugeView(
                            temperature: viewModel.batteryTemperature,
                            minTemp: 20.0,
                            maxTemp: 60.0,
                            title: L("Battery Pack", "電池模組"),
                            icon: "battery.100percent",
                            size: 108
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 16)
                }

                CurveEditorView(viewModel: viewModel)
            }
            .padding(.horizontal, TrioMetrics.pageMargin)
            .padding(.top, 26)
            .padding(.bottom, 28)
        }
    }

    private var presetPillSelector: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(BuiltinPresetType.allCases, id: \.self) { preset in
                    let isSelected = (viewModel.activeSelection == .builtin(preset))
                    Button {
                        withAnimation(.snappy(duration: 0.25)) {
                            viewModel.selectPreset(.builtin(preset))
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: preset.iconName)
                                .font(.system(size: 11, weight: .semibold))
                            Text(preset.localizedTitle)
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .padding(.horizontal, 13)
                        .padding(.vertical, 7.5)
                        .foregroundStyle(isSelected ? Color.white : Color.primary)
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(Color.accentColor)
                                    .matchedGeometryEffect(id: "ActivePresetPill", in: presetAnimationNamespace)
                            } else {
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.07 : 0.045))
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }

                ForEach(viewModel.customPresets) { custom in
                    let isSelected = (viewModel.activeSelection == .custom(custom.id))
                    Button {
                        withAnimation(.snappy(duration: 0.25)) {
                            viewModel.selectPreset(.custom(custom.id))
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "chart.xyaxis.line")
                                .font(.system(size: 11, weight: .semibold))
                            Text(custom.name)
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .padding(.horizontal, 13)
                        .padding(.vertical, 7.5)
                        .foregroundStyle(isSelected ? Color.white : Color.primary)
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(Color.indigo)
                                    .matchedGeometryEffect(id: "ActivePresetPill", in: presetAnimationNamespace)
                            } else {
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.07 : 0.045))
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button(L("Delete Preset", "刪除預設"), role: .destructive) {
                            viewModel.deleteCustomPreset(id: custom.id)
                        }
                    }
                }

                if viewModel.activeSelection == .manualFixed {
                    HStack(spacing: 6) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 11, weight: .semibold))
                        Text(L("Manual RPM", "手動轉速"))
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .padding(.horizontal, 13)
                    .padding(.vertical, 7.5)
                    .foregroundStyle(Color.white)
                    .background {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(Color.teal)
                            .matchedGeometryEffect(id: "ActivePresetPill", in: presetAnimationNamespace)
                    }
                }
            }
            .padding(5)
        }
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: TrioMetrics.cardCorner, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: TrioMetrics.cardCorner, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    private func fanControlCard(for fan: FanInfo) -> some View {
        let detentBound = viewModel.detentRPM(for: fan)
        let maxBound = Double(max(Float(detentBound) + 100.0, fan.maxRPM))
        let isTargetOff = (fan.mode == .manual && fan.targetRPM <= 1.0)

        return VStack(spacing: 14) {
            HStack(spacing: 14) {
                FanSpinnerView(
                    rpm: fan.currentRPM,
                    minRPM: fan.minRPM,
                    maxRPM: fan.maxRPM,
                    size: 56,
                    tintColor: isTargetOff ? .orange : (fan.mode == .auto ? .blue : .teal)
                )

                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(fan.name)
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(.primary)

                        Spacer()

                        Text(isTargetOff ? L("Off (0 RPM)", "關閉（0 RPM）") : (fan.mode == .auto ? L("Auto", "自動") : L("Manual", "手動")))
                            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(isTargetOff ? .orange : (fan.mode == .auto ? .blue : .teal))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background((isTargetOff ? Color.orange : (fan.mode == .auto ? Color.blue : Color.teal)).opacity(0.14), in: Capsule())
                    }

                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("\(Int(round(fan.currentRPM)).formatted())")
                            .font(.system(size: 23, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.primary)
                            .contentTransition(.numericText(value: Double(fan.currentRPM)))
                            .animation(.snappy, value: fan.currentRPM)

                        Text("RPM")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(.secondary)

                        Spacer()

                        Text(
                            isTargetOff
                                ? L("Target OFF (0%)", "目標關閉（0%）")
                                : L("Target \(Int(round(fan.targetRPM)).formatted()) (\(Int(round(fan.targetPercentage * 100)))%)", "目標 \(Int(round(fan.targetRPM)).formatted())（\(Int(round(fan.targetPercentage * 100)))%）")
                        )
                            .font(.system(size: 11, weight: .regular, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(isTargetOff ? .orange : .secondary)
                    }

                    HStack {
                        Text(L("Off", "關閉"))
                            .foregroundStyle(isTargetOff ? .orange : .secondary)
                        Spacer()
                        Text(L("Max \(Int(fan.maxRPM).formatted()) RPM", "最高 \(Int(fan.maxRPM).formatted()) RPM"))
                            .foregroundStyle(.secondary)
                    }
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .monospacedDigit()
                }
            }

            HStack(spacing: 10) {
                PanelCapsuleSlider(
                    value: Binding<Double>(
                        get: { viewModel.sliderRPM(for: fan) },
                        set: { val in
                            viewModel.setManualRPM(fanIndex: fan.id, rpm: Float(val), persist: false)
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

                Button {
                    viewModel.selectPreset(.builtin(.auto))
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .help(L("Restore System Auto Mode", "恢復系統自動模式"))
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: TrioMetrics.cardCorner, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: TrioMetrics.cardCorner, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    private var powerSourceAutomationGroup: some View {
        let autoCfg = viewModel.powerAutomation
        return TrioSettingsGroup(
            L("Power Source Auto-Switch", "電源自動切換"),
            footnote: L("Automatically switches cooling presets when your Mac connects to or disconnects from external AC power.", "當 Mac 接上或拔除外部電源時，自動切換散熱預設模式。")
        ) {
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    TrioSettingsIcon(
                        symbol: "bolt.badge.automatic.fill",
                        tint: autoCfg.isEnabled ? .blue : .secondary,
                        size: 28
                    )

                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("Auto-Switch Cooling Mode on Power Plug-In", "接上電源時自動切換散熱模式"))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.primary)
                        Text(
                            viewModel.batteryState.isConnectedToPower
                                ? L("Currently on AC Power — active rule: \(viewModel.displayTitle(for: autoCfg.pluggedInSelection))", "目前使用外接電源 — 套用規則：\(viewModel.displayTitle(for: autoCfg.pluggedInSelection))")
                                : L("Currently on Battery — active rule: \(viewModel.displayTitle(for: autoCfg.batterySelection))", "目前使用電池 — 套用規則：\(viewModel.displayTitle(for: autoCfg.batterySelection))")
                        )
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                    }

                    Spacer()

                    if viewModel.isSimulatedMode {
                        Button {
                            viewModel.toggleSimulatedPowerSource()
                        } label: {
                            Label(
                                viewModel.batteryState.isConnectedToPower ? L("Unplug Sim AC", "拔除模擬電源") : L("Plug In Sim AC", "接上模擬電源"),
                                systemImage: viewModel.batteryState.isConnectedToPower ? "powerplug.slash" : "powerplug.fill"
                            )
                            .font(.system(size: 11.5, weight: .medium))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }

                    Toggle(
                        "",
                        isOn: Binding<Bool>(
                            get: { viewModel.powerAutomation.isEnabled },
                            set: { enabled in
                                var next = viewModel.powerAutomation
                                next.isEnabled = enabled
                                viewModel.updatePowerAutomation(next)
                            }
                        )
                    )
                    .labelsHidden()
                    .toggleStyle(.switch)
                }

                Divider()
                    .opacity(0.45)

                HStack(spacing: 16) {
                    HStack(spacing: 8) {
                        Image(systemName: "powerplug.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.green)
                        Text(L("When Plugged In (AC):", "連接電源時（AC）："))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)

                        Menu {
                            ForEach(BuiltinPresetType.allCases, id: \.self) { preset in
                                Button(preset.localizedTitle) {
                                    var next = viewModel.powerAutomation
                                    next.pluggedInSelection = .builtin(preset)
                                    viewModel.updatePowerAutomation(next)
                                }
                            }
                            if !viewModel.customPresets.isEmpty {
                                Divider()
                                ForEach(viewModel.customPresets) { custom in
                                    Button(custom.name) {
                                        var next = viewModel.powerAutomation
                                        next.pluggedInSelection = .custom(custom.id)
                                        viewModel.updatePowerAutomation(next)
                                    }
                                }
                            }
                        } label: {
                            Text(viewModel.displayTitle(for: autoCfg.pluggedInSelection))
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .menuStyle(.borderedButton)
                        .fixedSize()
                    }

                    Spacer()

                    HStack(spacing: 8) {
                        Image(systemName: "battery.75percent")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.orange)
                        Text(L("When On Battery:", "使用電池時："))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)

                        Menu {
                            ForEach(BuiltinPresetType.allCases, id: \.self) { preset in
                                Button(preset.localizedTitle) {
                                    var next = viewModel.powerAutomation
                                    next.batterySelection = .builtin(preset)
                                    viewModel.updatePowerAutomation(next)
                                }
                            }
                            if !viewModel.customPresets.isEmpty {
                                Divider()
                                ForEach(viewModel.customPresets) { custom in
                                    Button(custom.name) {
                                        var next = viewModel.powerAutomation
                                        next.batterySelection = .custom(custom.id)
                                        viewModel.updatePowerAutomation(next)
                                    }
                                }
                            }
                        } label: {
                            Text(viewModel.displayTitle(for: autoCfg.batterySelection))
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .menuStyle(.borderedButton)
                        .fixedSize()
                    }
                }
            }
            .padding(16)
        }
    }

    private var fanlessEmptyStateCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "wind.slash")
                .font(.system(size: 24))
                .foregroundStyle(.blue)

            Text(L("No Physical Fans Detected", "未偵測到實體風扇"))
                .font(.system(size: 14, weight: .semibold))

            Text(L("This Mac uses passive cooling without physical fans.", "這部 Mac 採用無實體風扇的被動散熱設計。"))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 440)
        }
        .padding(22)
        .frame(maxWidth: .infinity)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: TrioMetrics.cardCorner, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: TrioMetrics.cardCorner, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    // MARK: - Section 2: Battery & Power (status-trio Power Monitoring & Health)

    private var batteryPowerDetailPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TrioMetrics.groupSpacing) {
                pageHeader(
                    title: L("Battery & Power", "電池與電力"),
                    subtitle: L("Real-time AppleSMC power flow, quad telemetry graphs, adapter rails, and battery health", "即時 AppleSMC 電力流向、四宮格遙測圖表、電源軌道與電池健康度")
                ) {
                    HStack(spacing: 8) {
                        Button {
                            viewModel.toggleLowPowerMode()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "leaf.fill")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(viewModel.batteryState.isLowPowerMode ? Color.black.opacity(0.88) : Color.orange)
                                Text(viewModel.batteryState.isLowPowerMode ? L("Low Power: On", "低耗電：開啟") : L("Low Power Mode", "低耗電模式"))
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(viewModel.batteryState.isLowPowerMode ? Color.black.opacity(0.88) : Color.primary)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5.5)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(
                                        viewModel.batteryState.isLowPowerMode
                                            ? Color(red: 1.0, green: 0.80, blue: 0.16)
                                            : Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.06)
                                    )
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .strokeBorder(
                                        viewModel.batteryState.isLowPowerMode ? Color.orange.opacity(0.45) : Color.primary.opacity(0.12),
                                        lineWidth: 1
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(viewModel.isTogglingLowPowerMode)

                        Button {
                            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.battery") {
                                NSWorkspace.shared.open(url)
                            }
                        } label: {
                            Label(L("Battery Settings…", "電池設定…"), systemImage: "arrow.up.forward.app")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .buttonStyle(.bordered)
                    }
                    .fixedSize()
                }

                TrioSettingsGroup {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 12) {
                            TrioSettingsIcon(
                                symbol: viewModel.batteryState.symbolName,
                                tint: viewModel.batteryState.isCharging ? .green : (viewModel.batteryState.percentage <= 20 ? .red : .blue),
                                size: 34
                            )

                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 8) {
                                    Text(viewModel.batteryState.summaryTitle(systemWatts: viewModel.powerTelemetry.systemWatts))
                                        .font(.system(size: 16, weight: .bold, design: .rounded))
                                        .monospacedDigit()

                                    if let cond = viewModel.batteryHealth.condition {
                                        Text(cond.localizedTitle)
                                            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                            .foregroundStyle(cond == .normal ? .green : .orange)
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 2)
                                            .background((cond == .normal ? Color.green : Color.orange).opacity(0.14), in: Capsule())
                                    }
                                }

                                Text(viewModel.batteryState.summarySubtitle)
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            if let maxPct = viewModel.batteryHealth.displayMaximumCapacityPercent {
                                VStack(alignment: .trailing, spacing: 1) {
                                    Text("\(maxPct)%")
                                        .font(.system(size: 18, weight: .bold, design: .rounded))
                                        .monospacedDigit()
                                        .foregroundStyle(.primary)
                                    Text(L("Max Capacity", "最大容量"))
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }

                        PowerInfoBarView(state: viewModel.powerInfoBarState)
                    }
                    .padding(16)
                }

                if viewModel.lastErrorMessage != nil {
                    errorBanner
                }

                if viewModel.isSimulatedMode {
                    HStack(spacing: 10) {
                        Label(L("Simulation Bench", "模擬測試台"), systemImage: "wand.and.stars")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.orange)

                        Spacer()

                        Button {
                            viewModel.toggleSimulatedPowerSource()
                        } label: {
                            Label(
                                viewModel.batteryState.isConnectedToPower ? L("Unplug Virtual Adapter", "拔除虛擬充電器") : L("Plug In Virtual Adapter", "接上虛擬充電器"),
                                systemImage: viewModel.batteryState.isConnectedToPower ? "powerplug.slash" : "powerplug.fill"
                            )
                            .font(.system(size: 11.5, weight: .medium))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: TrioMetrics.cardCorner, style: .continuous)
                            .fill(Color.orange.opacity(0.09))
                    )
                }

                if let flow = viewModel.powerFlowState {
                    TrioSettingsGroup(
                        L("Real-Time Power Flow", "即時電力流向"),
                        footnote: L("Proportional Sankey distribution across DC input, battery pack charging/discharging, built-in display backlight, USB-C ports, and residual system load.", "依比例呈現直流輸入、電池充放電、內建螢幕背光、USB-C 連接埠與其餘系統負載的桑基圖電力分配。")
                    ) {
                        BatteryPowerFlowView(
                            state: flow,
                            sourceCardWidth: 88,
                            branchCardWidth: 142
                        )
                        .padding(16)
                    }
                }

                TrioSettingsGroup(
                    L("Battery & Power Telemetry Graphs", "電池與電力遙測圖表"),
                    footnote: L("Hover any graph to scrub historical readings. Use the time window pill on Power Consumption (15 m / 1 h / 6 h / 24 h) to adjust the timeline.", "將游標移至任一圖表即可檢視歷史讀數；點擊功耗圖表上的時間區間按鈕（15 m / 1 h / 6 h / 24 h）可調整時間軸。")
                ) {
                    BatteryTelemetryQuadGraphsView(viewModel: viewModel)
                        .padding(18)
                }

                TrioSettingsGroup(L("Power History (Last 60 Seconds)", "功耗歷史（最近 60 秒）")) {
                    PowerHistoryChartView(points: viewModel.powerHistory)
                        .padding(16)
                }

                HStack(alignment: .top, spacing: 16) {
                    TrioSettingsGroup(L("Battery Health", "電池健康度")) {
                        PanelDetailRowsView(rows: batteryHealthRows, showDividers: true)
                    }
                    .frame(maxWidth: .infinity)

                    TrioSettingsGroup(L("Electrical & Adapter", "電氣與充電器資訊")) {
                        PanelDetailRowsView(rows: electricalAndAdapterRows, showDividers: true)
                    }
                    .frame(maxWidth: .infinity)
                }

                TrioSettingsGroup(
                    L("High Energy Impact Applications", "高耗電應用程式"),
                    footnote: L("Sampled from per-process CPU energy counters over a rolling window.", "從各程序 CPU 耗電計數器的滑動時間窗取樣計算。")
                ) {
                    HighEnergyAppsListView(apps: viewModel.topEnergyApps, compact: false)
                }
            }
            .padding(.horizontal, TrioMetrics.pageMargin)
            .padding(.top, 26)
            .padding(.bottom, 28)
        }
    }

    private var batteryHealthRows: [PanelDetailRowModel] {
        let h = viewModel.batteryHealth
        let b = viewModel.batteryState
        var rows: [PanelDetailRowModel] = []

        rows.append(PanelDetailRowModel(
            id: "charge_lvl",
            label: L("Current Charge", "目前電量"),
            value: b.isPresent ? "\(b.percentage)%" : L("AC Only", "僅外接電源")
        ))
        if let maxPct = h.displayMaximumCapacityPercent {
            rows.append(PanelDetailRowModel(id: "max_pct", label: L("Maximum Capacity", "最大容量"), value: "\(maxPct)%"))
        }
        if let fullMAh = h.maximumCapacityMAh {
            rows.append(PanelDetailRowModel(id: "full_mah", label: L("Full Charge Capacity", "完全充電容量"), value: "\(fullMAh.formatted()) mAh"))
        }
        if let desMAh = h.designCapacityMAh {
            rows.append(PanelDetailRowModel(id: "des_mah", label: L("Design Capacity", "設計容量"), value: "\(desMAh.formatted()) mAh"))
        }
        if let cond = h.condition {
            rows.append(PanelDetailRowModel(
                id: "cond",
                label: L("Battery Condition", "電池狀態"),
                value: cond.localizedTitle,
                valueTint: cond == .normal ? .positive : .caution
            ))
        }
        if let cycles = h.cycleCount {
            rows.append(PanelDetailRowModel(id: "cycles", label: L("Cycle Count", "循環使用次數"), value: "\(cycles.formatted())"))
        }
        if let temp = h.temperatureCelsius {
            rows.append(PanelDetailRowModel(id: "temp", label: L("Pack Temperature", "電池溫度"), value: PowerFormatters.temperature(temp)))
        }
        rows.append(PanelDetailRowModel(
            id: "lpm",
            label: L("Low Power Mode", "低耗電模式"),
            value: b.isLowPowerMode ? L("Enabled", "已啟用") : L("Off", "關閉"),
            valueTint: b.isLowPowerMode ? .caution : .secondary
        ))
        return rows
    }

    private var electricalAndAdapterRows: [PanelDetailRowModel] {
        let p = viewModel.powerTelemetry
        let b = viewModel.batteryState
        let h = viewModel.batteryHealth
        var rows: [PanelDetailRowModel] = []

        rows.append(PanelDetailRowModel(
            id: "sys_w",
            label: L("System Total (PSTR)", "系統總功耗 (PSTR)"),
            value: p.systemWatts.map { PowerFormatters.watts($0) } ?? "—"
        ))
        rows.append(PanelDetailRowModel(
            id: "in_w",
            label: L("Adapter Input (PDTR)", "充電器輸入 (PDTR)"),
            value: p.adapterInputWatts.map { PowerFormatters.watts($0) } ?? (b.isConnectedToPower ? "—" : "0.0 W")
        ))
        if let soc = p.socPackageWatts {
            rows.append(PanelDetailRowModel(id: "soc_w", label: L("SoC Package (PHPC)", "SoC 封裝功耗 (PHPC)"), value: PowerFormatters.watts(soc)))
        }
        if let disp = p.displayWatts {
            rows.append(PanelDetailRowModel(id: "disp_w", label: L("Display Backlight", "顯示器背光"), value: PowerFormatters.watts(disp)))
        }
        if let volts = p.batteryVolts {
            rows.append(PanelDetailRowModel(id: "volts", label: L("Battery Voltage", "電池電壓"), value: PowerFormatters.volts(volts)))
        }
        if let amps = p.batteryAmps {
            rows.append(PanelDetailRowModel(id: "amps", label: L("Battery Current", "電池電流"), value: PowerFormatters.amps(amps)))
        }
        rows.append(PanelDetailRowModel(
            id: "adapter",
            label: L("Power Adapter", "電源轉接器"),
            value: b.isConnectedToPower
                ? ([p.adapterRatedWatts.map { "\($0) W" }, p.chargingPortType].compactMap { $0 }.joined(separator: " · ").nonEmpty ?? L("Connected", "已連接"))
                : L("Disconnected", "未連接"),
            valueTint: b.isConnectedToPower ? .primary : .secondary
        ))
        if let usb = p.usbOutputWatts, usb >= 0.05 {
            rows.append(PanelDetailRowModel(id: "usb_total", label: L("USB-C Accessory Output", "USB-C 配件輸出"), value: PowerFormatters.watts(usb)))
        }
        rows.append(PanelDetailRowModel(
            id: "uptime",
            label: L("System Uptime", "系統運作時間"),
            value: PowerDurationFormatter.uptime(seconds: h.uptimeSeconds)
        ))
        return rows
    }

    // MARK: - Section 3: Thermal Matrix (All Sensors)

    private var filteredSensors: [ThermalSensor] {
        viewModel.sensors
            .filter { sensor in
                if let cat = selectedSensorCategory, sensor.category != cat {
                    return false
                }
                let q = sensorSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
                if !q.isEmpty {
                    return sensor.name.localizedCaseInsensitiveContains(q)
                        || sensor.category.rawValue.localizedCaseInsensitiveContains(q)
                        || sensor.category.localizedTitle.localizedCaseInsensitiveContains(q)
                }
                return true
            }
            .sorted { a, b in
                if a.category == b.category {
                    return a.temperature > b.temperature
                }
                return a.category.rawValue < b.category.rawValue
            }
    }

    private var sensorsDetailPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TrioMetrics.groupSpacing) {
                pageHeader(
                    title: L("Thermal Matrix", "溫度矩陣"),
                    subtitle: L("Live readings across all \(viewModel.sensors.count) hardware temperature channels", "全部 \(viewModel.sensors.count) 個硬體溫度通道的即時讀數")
                ) {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                        TextField(L("Filter sensors…", "篩選感測器…"), text: $sensorSearchText)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12))
                            .frame(width: 150)
                        if !sensorSearchText.isEmpty {
                            Button {
                                sensorSearchText = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color(nsColor: .controlBackgroundColor))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.10), lineWidth: 1)
                    )
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        sensorCategoryChip(title: L("All (\(viewModel.sensors.count))", "全部（\(viewModel.sensors.count)）"), icon: "square.grid.2x2", isSelected: selectedSensorCategory == nil) {
                            selectedSensorCategory = nil
                        }
                        ForEach(SensorCategory.allCases, id: \.self) { category in
                            let count = viewModel.sensors.filter { $0.category == category }.count
                            if count > 0 {
                                sensorCategoryChip(
                                    title: "\(category.localizedTitle) (\(count))",
                                    icon: category.iconName,
                                    isSelected: selectedSensorCategory == category
                                ) {
                                    selectedSensorCategory = category
                                }
                            }
                        }
                    }
                }

                TrioSettingsGroup(L("Detected Thermal Channels (\(filteredSensors.count))", "已偵測溫度通道（\(filteredSensors.count)）")) {
                    if filteredSensors.isEmpty {
                        HStack {
                            Text(L("No sensors match your current filter.", "找不到符合篩選條件的感測器。"))
                                .font(.system(size: 12.5))
                                .foregroundStyle(.secondary)
                            Spacer()
                        }
                        .padding(16)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(filteredSensors.enumerated()), id: \.element.id) { idx, sensor in
                                HStack(spacing: 12) {
                                    Image(systemName: sensor.category.iconName)
                                        .font(.system(size: 12.5, weight: .medium))
                                        .foregroundStyle(.blue)
                                        .frame(width: 20)

                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(sensor.name)
                                            .font(.system(size: 12.5, weight: .regular))
                                            .foregroundStyle(.primary)
                                        Text(sensor.category.localizedTitle)
                                            .font(.system(size: 10.5))
                                            .foregroundStyle(.secondary)
                                    }

                                    Spacer()

                                    let barFraction = max(0.05, min(1.0, (sensor.temperature - 20.0) / 80.0))
                                    ZStack(alignment: .leading) {
                                        Capsule()
                                            .fill(Color.primary.opacity(0.08))
                                            .frame(width: 84, height: 6)
                                        Capsule()
                                            .fill(sensor.temperature > 78 ? Color.orange : (sensor.temperature > 60 ? Color.teal : Color.blue))
                                            .frame(width: 84 * barFraction, height: 6)
                                    }

                                    Text(String(format: "%.1f °C", sensor.temperature))
                                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                                        .monospacedDigit()
                                        .foregroundStyle(sensor.temperature > 78 ? .orange : .primary)
                                        .frame(width: 62, alignment: .trailing)
                                }
                                .padding(.horizontal, TrioMetrics.rowPaddingH)
                                .padding(.vertical, 8.5)

                                if idx < filteredSensors.count - 1 {
                                    Divider()
                                        .opacity(0.35)
                                        .padding(.leading, TrioMetrics.rowPaddingH + 32)
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, TrioMetrics.pageMargin)
            .padding(.top, 26)
            .padding(.bottom, 28)
        }
    }

    private func sensorCategoryChip(title: String, icon: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .semibold))
                Text(title)
                    .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .background(
                Capsule()
                    .fill(isSelected ? Color.accentColor : Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                Capsule()
                    .strokeBorder(isSelected ? Color.clear : Color.primary.opacity(0.09), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Section 4: Menu Bar & Icon (status-trio Live Preview & Picture Cards)

    private var menuBarDetailPage: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 14) {
                pageHeader(
                    title: L("Menu Bar & Icon", "選單列與圖示"),
                    subtitle: L("Customize the Trio composite status ring and inline menu bar telemetry", "自訂 Trio 複合狀態環與選單列即時數據顯示")
                )

                MenuBarLivePreviewCard(
                    viewModel: viewModel,
                    isDarkBackground: previewIsDarkBinding
                )
            }
            .padding(.horizontal, TrioMetrics.pageMargin)
            .padding(.top, 26)
            .padding(.bottom, 14)

            Divider()
                .opacity(0.45)

            ScrollView {
                VStack(alignment: .leading, spacing: TrioMetrics.groupSpacing) {
                    TrioSettingsGroup(L("Status Icon Design", "狀態圖示設計")) {
                        TrioSettingsToggleRow(
                            symbol: "sparkles.rectangle.stack.fill",
                            tint: .indigo,
                            title: L("Show Menu Bar Icon", "顯示選單列圖示"),
                            subtitle: L("Display the status icon alongside any enabled text metrics", "在已啟用的文字數值旁顯示狀態圖示"),
                            isOn: menuBarFlagBinding(\.showIcon)
                        )

                        TrioSettingsDivider()

                        TrioSettingsPictureRow(
                            symbol: "circle.hexagongrid.fill",
                            tint: .blue,
                            title: L("Icon Style", "圖示樣式"),
                            subtitle: L("Trio Ring combines battery arc, center metric, and fan dots in one compact glyph", "Trio 狀態環將電池弧線、中央數值與風扇圓點整合於單一精簡圖示"),
                            selection: menuBarSelectionBinding(\.iconStyle),
                            options: MenuBarIconStyle.allCases,
                            previewSize: CGSize(width: 68, height: 42),
                            caption: { $0.title }
                        ) { style in
                            iconStyleMiniaturePreview(style: style)
                        }

                        if viewModel.menuBarSettings.iconStyle == .trioRing {
                            TrioSettingsDivider()

                            TrioSettingsPictureRow(
                                symbol: "battery.100percent.bolt",
                                tint: .green,
                                title: L("Top Ring Indicator", "頂部環狀指示"),
                                subtitle: L("What appears in the top gap of the outer battery ring", "外圈電池環頂部缺口所顯示的樣式"),
                                selection: menuBarSelectionBinding(\.trioTopStyle),
                                options: TrioTopBatteryStyle.allCases,
                                previewSize: CGSize(width: 68, height: 42),
                                caption: { $0.title }
                            ) { topOption in
                                trioVariantMiniaturePreview { s in
                                    s.trioTopStyle = topOption
                                }
                            }

                            TrioSettingsDivider()

                            TrioSettingsPictureRow(
                                symbol: "scope",
                                tint: .teal,
                                title: L("Center Slot", "中央顯示項目"),
                                subtitle: L("Choose the glyph or live numeric reading inside the ring", "選擇狀態環中央顯示的符號或即時數值"),
                                selection: menuBarSelectionBinding(\.trioCenterSlot),
                                options: TrioCenterSlot.allCases,
                                previewSize: CGSize(width: 62, height: 42),
                                caption: { $0.title }
                            ) { centerOption in
                                trioVariantMiniaturePreview { s in
                                    s.trioCenterSlot = centerOption
                                }
                            }

                            TrioSettingsDivider()

                            TrioSettingsPictureRow(
                                symbol: "ellipsis",
                                tint: .cyan,
                                title: L("Bottom Fan Indicator", "底部風扇指示"),
                                subtitle: L("Displays live fan speed percentage underneath the battery arc", "在電池弧線下方顯示即時風扇轉速百分比"),
                                selection: menuBarSelectionBinding(\.trioBottomStyle),
                                options: TrioBottomStyle.allCases,
                                previewSize: CGSize(width: 68, height: 42),
                                caption: { $0.title }
                            ) { bottomOption in
                                trioVariantMiniaturePreview { s in
                                    s.trioBottomStyle = bottomOption
                                }
                            }
                        }
                    }

                    if viewModel.menuBarSettings.iconStyle == .trioRing {
                        TrioSettingsGroup(
                            L("Advanced Icon Settings", "進階圖示設定"),
                            footnote: L("Adjust menu bar Trio icon size, top number scale, and custom colors for the top number and both rings. Leave color overrides off to follow live battery and fan status automatically.", "自訂選單列 Trio 圖示大小、頂部電量數字大小，以及頂部數字與內外兩個圓環的顏色。關閉自訂顏色時將自動跟隨電池與風扇狀態變色。")
                        ) {
                            TrioSettingsRow(
                                title: L("Icon Size", "圖示大小"),
                                subtitle: L("Rendered menu bar icon diameter in points (18–34 pt)", "選單列圖示顯示尺寸（18–34 pt）"),
                                leading: { TrioSettingsIcon(symbol: "arrow.up.left.and.arrow.down.right", tint: .cyan) },
                                trailing: {
                                    HStack(spacing: 8) {
                                        Slider(
                                            value: menuBarDoubleBinding(\.trioIconPointSize),
                                            in: MenuBarDisplaySettings.minTrioIconPointSize...MenuBarDisplaySettings.maxTrioIconPointSize,
                                            step: 1
                                        )
                                        .frame(width: 110)
                                        Text("\(Int(round(viewModel.menuBarSettings.trioIconPointSize))) pt")
                                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                                            .monospacedDigit()
                                            .frame(width: 42, alignment: .trailing)
                                    }
                                }
                            )

                            TrioSettingsDivider()

                            TrioSettingsRow(
                                title: L("Top Number Size", "頂部數字大小"),
                                subtitle: L("Battery percentage text scale inside the top ring gap (22–38)", "頂部電量百分比數字的字體大小（22–38）"),
                                leading: { TrioSettingsIcon(symbol: "textformat.size", tint: .blue) },
                                trailing: {
                                    HStack(spacing: 8) {
                                        Slider(
                                            value: menuBarDoubleBinding(\.trioTopNumberFontSize),
                                            in: MenuBarDisplaySettings.minTrioTopNumberFontSize...MenuBarDisplaySettings.maxTrioTopNumberFontSize,
                                            step: 1
                                        )
                                        .frame(width: 110)
                                        Text("\(Int(round(viewModel.menuBarSettings.trioTopNumberFontSize)))")
                                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                                            .monospacedDigit()
                                            .frame(width: 42, alignment: .trailing)
                                    }
                                }
                            )

                            TrioSettingsDivider()

                            trioColorOverrideRow(
                                symbol: "number.circle.fill",
                                tint: .green,
                                title: L("Top Number Color", "頂部數字顏色"),
                                subtitle: L("Custom color for the top battery percentage number", "自訂頂部電量數字顏色"),
                                keyPath: \.trioTopNumberColor,
                                defaultColor: TrioRGBAColor(red: 0.20, green: 0.85, blue: 0.35)
                            )

                            TrioSettingsDivider()

                            trioColorOverrideRow(
                                symbol: "circle.dashed",
                                tint: .mint,
                                title: L("Outer Battery Ring Color", "外圈電池圓環顏色"),
                                subtitle: L("Custom color for the outer battery progress ring", "自訂外圈電池進度環顏色"),
                                keyPath: \.trioOuterRingColor,
                                defaultColor: TrioRGBAColor(red: 0.20, green: 0.85, blue: 0.35)
                            )

                            TrioSettingsDivider()

                            trioColorOverrideRow(
                                symbol: "aqi.medium",
                                tint: .cyan,
                                title: L("Bottom Fan Ring Color", "底部風扇圓環顏色"),
                                subtitle: L("Custom color for the bottom fan speed arc or dots", "自訂底部風扇轉速弧線／圓點顏色"),
                                keyPath: \.trioBottomArcColor,
                                defaultColor: TrioRGBAColor(red: 0.12, green: 0.72, blue: 1.0)
                            )

                            TrioSettingsDivider()

                            TrioSettingsRow(
                                title: L("Reset Advanced Appearance", "重設進階外觀"),
                                subtitle: L("Restore default icon size, number scale, and automatic status colors", "恢復預設圖示大小、數字比例與自動狀態配色"),
                                leading: { TrioSettingsIcon(symbol: "arrow.counterclockwise", tint: .secondary) },
                                trailing: {
                                    Button(L("Reset", "重設")) {
                                        var updated = viewModel.menuBarSettings
                                        updated.trioIconPointSize = MenuBarDisplaySettings.defaultTrioIconPointSize
                                        updated.trioTopNumberFontSize = MenuBarDisplaySettings.defaultTrioTopNumberFontSize
                                        updated.trioTopNumberColor = nil
                                        updated.trioOuterRingColor = nil
                                        updated.trioBottomArcColor = nil
                                        viewModel.updateMenuBarSettings(updated)
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                }
                            )
                        }
                    }

                    TrioSettingsGroup(
                        L("Inline Text Readouts", "選單列文字數據"),
                        footnote: L("Selected metrics appear next to the menu bar icon using tabular monospaced digits.", "所選數據將以等寬數字顯示於選單列圖示旁。")
                    ) {
                        TrioSettingsToggleRow(
                            symbol: "bolt.fill",
                            tint: .orange,
                            title: L("System Power (W)", "系統功耗 (W)"),
                            subtitle: L("Live system wattage from AppleSMC PSTR", "來自 AppleSMC PSTR 的即時系統瓦數"),
                            isOn: menuBarFlagBinding(\.showPowerWatts)
                        )

                        TrioSettingsDivider()

                        TrioSettingsToggleRow(
                            symbol: "battery.100percent",
                            tint: .green,
                            title: L("Battery Percentage (%)", "電池電量百分比 (%)"),
                            subtitle: L("Current battery state of charge", "目前電池電量百分比"),
                            isOn: menuBarFlagBinding(\.showBatteryPercent)
                        )

                        TrioSettingsDivider()

                        TrioSettingsToggleRow(
                            symbol: "percent",
                            tint: .teal,
                            title: L("Fan Speed Percentage (%)", "風扇轉速百分比 (%)"),
                            subtitle: L("Average fan speed across active blowers", "所有運作中風扇的平均轉速百分比"),
                            isOn: menuBarFlagBinding(\.showPercentage)
                        )

                        TrioSettingsDivider()

                        TrioSettingsToggleRow(
                            symbol: "gauge.with.needle",
                            tint: .blue,
                            title: L("Fan Speed (RPM)", "風扇轉速 (RPM)"),
                            subtitle: L("Exact rotational speed in revolutions per minute", "以每分鐘轉速 (RPM) 顯示精確轉速"),
                            isOn: menuBarFlagBinding(\.showRPM)
                        )

                        TrioSettingsDivider()

                        TrioSettingsToggleRow(
                            symbol: "cpu",
                            tint: .red,
                            title: L("CPU Temperature (°C)", "CPU 溫度 (°C)"),
                            subtitle: L("Average Apple Silicon CPU die temperature", "Apple Silicon CPU 核心平均溫度"),
                            isOn: menuBarFlagBinding(\.showCPUTemp)
                        )

                        TrioSettingsDivider()

                        TrioSettingsToggleRow(
                            symbol: "display",
                            tint: .purple,
                            title: L("GPU Temperature (°C)", "GPU 溫度 (°C)"),
                            subtitle: L("Peak GPU cluster temperature", "GPU 核心叢集最高溫度"),
                            isOn: menuBarFlagBinding(\.showGPUTemp)
                        )
                    }

                    TrioSettingsGroup(
                        L("Startup & Login", "啟動與登入"),
                        footnote: L("Registers CoolMac in macOS Login Items so fan curves and telemetry start automatically when you log in.", "將 CoolMac 註冊至 macOS 登入項目，讓風扇曲線與遙測在登入時自動啟動。")
                    ) {
                        TrioSettingsToggleRow(
                            symbol: "power.circle.fill",
                            tint: .green,
                            title: L("Open at Login", "登入時開啟"),
                            subtitle: LaunchAtLoginService.shared.statusDescription,
                            isOn: Binding(
                                get: { LaunchAtLoginService.shared.isEnabled },
                                set: { _ = LaunchAtLoginService.shared.setEnabled($0) }
                            )
                        )

                        if LaunchAtLoginService.shared.requiresApproval {
                            TrioSettingsDivider()

                            HStack(spacing: 12) {
                                TrioSettingsIcon(symbol: "gearshape.fill", tint: .orange, size: 26)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(L("Login Item Approval Required", "需要核准登入項目"))
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundStyle(.primary)
                                    Text(L("Allow CoolMac under System Settings → General → Login Items.", "請在「系統設定」→「一般」→「登入項目」中允許 CoolMac。"))
                                        .font(.system(size: 11))
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                Button(L("Open Login Items…", "開啟登入項目…")) {
                                    LaunchAtLoginService.shared.openSystemLoginItemsSettings()
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                            .padding(.horizontal, TrioMetrics.rowPaddingH)
                            .padding(.vertical, TrioMetrics.rowPaddingV)
                        }

                        if let loginError = LaunchAtLoginService.shared.lastErrorMessage {
                            TrioSettingsDivider()

                            HStack(spacing: 10) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(.system(size: 13))
                                    .foregroundStyle(.orange)
                                Text(loginError)
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                Spacer()
                            }
                            .padding(.horizontal, TrioMetrics.rowPaddingH)
                            .padding(.vertical, TrioMetrics.rowPaddingV)
                        }
                    }

                    TrioSettingsGroup(
                        L("Language", "語言"),
                        footnote: L(
                            "Switches the interface language immediately across the menu bar popover, dashboard, and system menus.",
                            "立即切換選單列彈窗、主控制台與系統選單的介面語言。"
                        )
                    ) {
                        TrioSettingsRow(
                            title: L("App Language", "應用程式語言"),
                            subtitle: L("Choose English or Traditional Chinese", "選擇英文或繁體中文"),
                            leading: { TrioSettingsIcon(symbol: "globe", tint: .indigo) },
                            trailing: {
                                Picker(
                                    "",
                                    selection: Binding(
                                        get: { AppLanguageManager.shared.current },
                                        set: { AppLanguageManager.shared.current = $0 }
                                    )
                                ) {
                                    ForEach(AppLanguage.allCases) { option in
                                        Text(option.displayName).tag(option)
                                    }
                                }
                                .labelsHidden()
                                .pickerStyle(.menu)
                                .frame(width: TrioMetrics.menuPickerWidth)
                            }
                        )
                    }

                    TrioSettingsGroup(
                        L("Software Updates", "軟體更新"),
                        footnote: L(
                            "Updates are verified against the official SHA-256 manifest on coolmac.pages.dev before replacing the app bundle.",
                            "更新前會先以 coolmac.pages.dev 官方 SHA-256 雜湊清單進行驗證，再替換應用程式套件。"
                        )
                    ) {
                        TrioSettingsToggleRow(
                            symbol: "clock.arrow.2.circlepath",
                            tint: .blue,
                            title: L("Automatically Check for Updates", "自動檢查更新"),
                            subtitle: L("Periodically check coolmac.pages.dev in the background", "定期在背景檢查 coolmac.pages.dev 是否有新版本"),
                            isOn: Binding(
                                get: { AutoUpdateService.shared.automaticallyChecksForUpdates },
                                set: { AutoUpdateService.shared.automaticallyChecksForUpdates = $0 }
                            )
                        )

                        TrioSettingsDivider()

                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 12) {
                                TrioSettingsIcon(symbol: "arrow.down.app.fill", tint: .teal, size: 26)

                                VStack(alignment: .leading, spacing: 2) {
                                    let appName = "CoolMac"
                                    Text("\(appName) v\(AutoUpdateService.shared.currentVersionString)")
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundStyle(.primary)
                                    Text(AutoUpdateService.shared.statusSummaryText)
                                        .font(.system(size: 11.5))
                                        .monospacedDigit()
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                if let manifest = AutoUpdateService.shared.availableManifest {
                                    Button {
                                        AutoUpdateService.shared.downloadAndInstall(manifest: manifest)
                                    } label: {
                                        if AutoUpdateService.shared.isBusy {
                                            HStack(spacing: 6) {
                                                ProgressView().controlSize(.small)
                                                if let pct = AutoUpdateService.shared.overallProgressPercent {
                                                    Text(L("Updating \(pct)%", "更新中 \(pct)%"))
                                                        .monospacedDigit()
                                                } else {
                                                    Text(L("Updating…", "更新中…"))
                                                }
                                            }
                                        } else {
                                            Label(L("Install v\(manifest.version) & Relaunch", "安裝 v\(manifest.version) 並重新啟動"), systemImage: "arrow.triangle.2.circlepath")
                                        }
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .controlSize(.small)
                                    .disabled(AutoUpdateService.shared.isBusy)
                                } else {
                                    Button {
                                        AutoUpdateService.shared.checkForUpdates(userInitiated: true)
                                    } label: {
                                        if AutoUpdateService.shared.isBusy {
                                            HStack(spacing: 6) {
                                                ProgressView().controlSize(.small)
                                                Text(L("Checking…", "檢查中…"))
                                            }
                                        } else {
                                            Text(L("Check for Updates…", "檢查更新…"))
                                        }
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                    .disabled(AutoUpdateService.shared.isBusy)
                                }
                            }

                            if let progress = AutoUpdateService.shared.overallProgress,
                               let pct = AutoUpdateService.shared.overallProgressPercent {
                                HStack(spacing: 10) {
                                    ProgressView(value: progress, total: 1.0)
                                        .progressViewStyle(.linear)
                                        .tint(.accentColor)
                                    Text("\(pct)%")
                                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                                        .monospacedDigit()
                                        .foregroundStyle(.primary)
                                        .frame(width: 38, alignment: .trailing)
                                }
                                .padding(.leading, 38)
                            }
                        }
                        .padding(.horizontal, TrioMetrics.rowPaddingH)
                        .padding(.vertical, TrioMetrics.rowPaddingV)
                    }
                }
                .padding(.horizontal, TrioMetrics.pageMargin)
                .padding(.top, 18)
                .padding(.bottom, 28)
            }
        }
    }

    private func menuBarFlagBinding(_ keyPath: WritableKeyPath<MenuBarDisplaySettings, Bool>) -> Binding<Bool> {
        Binding<Bool>(
            get: { viewModel.menuBarSettings[keyPath: keyPath] },
            set: { newVal in
                var copy = viewModel.menuBarSettings
                copy[keyPath: keyPath] = newVal
                viewModel.updateMenuBarSettings(copy)
            }
        )
    }

    private func menuBarSelectionBinding<T>(_ keyPath: WritableKeyPath<MenuBarDisplaySettings, T>) -> Binding<T> {
        Binding<T>(
            get: { viewModel.menuBarSettings[keyPath: keyPath] },
            set: { newVal in
                var copy = viewModel.menuBarSettings
                copy[keyPath: keyPath] = newVal
                viewModel.updateMenuBarSettings(copy)
            }
        )
    }

    private func menuBarDoubleBinding(_ keyPath: WritableKeyPath<MenuBarDisplaySettings, Double>) -> Binding<Double> {
        Binding<Double>(
            get: { viewModel.menuBarSettings[keyPath: keyPath] },
            set: { newVal in
                var copy = viewModel.menuBarSettings
                copy[keyPath: keyPath] = newVal
                viewModel.updateMenuBarSettings(copy)
            }
        )
    }

    @ViewBuilder
    private func trioColorOverrideRow(
        symbol: String,
        tint: Color,
        title: String,
        subtitle: String,
        keyPath: WritableKeyPath<MenuBarDisplaySettings, TrioRGBAColor?>,
        defaultColor: TrioRGBAColor
    ) -> some View {
        let currentOverride = viewModel.menuBarSettings[keyPath: keyPath]
        let enabledBinding = Binding<Bool>(
            get: { viewModel.menuBarSettings[keyPath: keyPath] != nil },
            set: { isOn in
                var copy = viewModel.menuBarSettings
                copy[keyPath: keyPath] = isOn ? (copy[keyPath: keyPath] ?? defaultColor) : nil
                viewModel.updateMenuBarSettings(copy)
            }
        )
        let colorBinding = Binding<Color>(
            get: {
                let c = viewModel.menuBarSettings[keyPath: keyPath] ?? defaultColor
                return Color(.sRGB, red: c.red, green: c.green, blue: c.blue, opacity: c.alpha)
            },
            set: { newColor in
                let nsColor = NSColor(newColor).usingColorSpace(.sRGB) ?? NSColor.systemCyan
                var copy = viewModel.menuBarSettings
                copy[keyPath: keyPath] = TrioRGBAColor(
                    red: Double(nsColor.redComponent),
                    green: Double(nsColor.greenComponent),
                    blue: Double(nsColor.blueComponent),
                    alpha: Double(nsColor.alphaComponent)
                )
                viewModel.updateMenuBarSettings(copy)
            }
        )

        TrioSettingsRow(
            title: title,
            subtitle: subtitle,
            leading: { TrioSettingsIcon(symbol: symbol, tint: tint) },
            trailing: {
                HStack(spacing: 10) {
                    if currentOverride != nil {
                        ColorPicker("", selection: colorBinding, supportsOpacity: false)
                            .labelsHidden()
                    } else {
                        Text(L("Auto", "自動"))
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    Toggle("", isOn: enabledBinding)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                }
            }
        )
    }

    private func iconStyleMiniaturePreview(style: MenuBarIconStyle) -> some View {
        let dark = previewIsDarkBinding.wrappedValue
        return ZStack {
            (dark ? Color(red: 0.11, green: 0.13, blue: 0.18) : Color(red: 0.90, green: 0.92, blue: 0.96))

            if style == .trioRing {
                let key = TrioMenuBarIconRenderer.makeKey(
                    pointSize: 22,
                    isDarkAppearance: dark,
                    settings: viewModel.menuBarSettings,
                    battery: viewModel.batteryState,
                    power: viewModel.powerTelemetry,
                    fanPercentage: max(35, viewModel.averageFanPercentage),
                    isManualOverride: viewModel.isManualOrCurveOverride
                )
                if let img = TrioMenuBarIconRenderer.render(key: key, scaleFactor: 2.0) {
                    Image(nsImage: img)
                        .interpolation(.high)
                }
            } else {
                SpinningFanGlyphView(
                    rpm: max(viewModel.averageRPM, 2400),
                    minRPM: viewModel.averageMinRPM,
                    maxRPM: viewModel.averageMaxRPM,
                    pointSize: 16,
                    color: dark ? Color.white.opacity(0.92) : Color.black.opacity(0.85)
                )
            }
        }
    }

    private func trioVariantMiniaturePreview(mutate: (inout MenuBarDisplaySettings) -> Void) -> some View {
        let dark = previewIsDarkBinding.wrappedValue
        var sampleSettings = viewModel.menuBarSettings
        mutate(&sampleSettings)

        var sampleBattery = viewModel.batteryState
        if sampleSettings.trioTopStyle == .smart && !sampleBattery.isCharging && !sampleBattery.isConnectedToPower {
            sampleBattery.isCharging = true
            sampleBattery.isConnectedToPower = true
        }

        let key = TrioMenuBarIconRenderer.makeKey(
            pointSize: 23,
            isDarkAppearance: dark,
            settings: sampleSettings,
            battery: sampleBattery,
            power: viewModel.powerTelemetry,
            fanPercentage: max(50, viewModel.averageFanPercentage),
            isManualOverride: viewModel.isManualOrCurveOverride
        )

        return ZStack {
            (dark ? Color(red: 0.11, green: 0.13, blue: 0.18) : Color(red: 0.90, green: 0.92, blue: 0.96))
            if let img = TrioMenuBarIconRenderer.render(key: key, scaleFactor: 2.0) {
                Image(nsImage: img)
                    .interpolation(.high)
            }
        }
    }

    // MARK: - Shared Banners

    private var authorizationBanner: some View {
        HStack(spacing: 14) {
            TrioSettingsIcon(symbol: "lock.shield.fill", tint: .orange, size: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(L("Administrator Privileges Required for Hardware Control", "硬體控制需要管理員權限"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                Text(L("Authorize once to enable AppleSMC fan speed and battery charge limit writes via Privileged Helper.", "授權一次即可透過特權輔助程式啟用 AppleSMC 風扇轉速與電池充電上限寫入。"))
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                viewModel.requestAuthorization()
            } label: {
                if viewModel.isAuthorizing {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.small)
                        Text(L("Authorizing…", "正在授權…"))
                    }
                } else {
                    Label(L("Authorize Hardware Control", "授權硬體控制"), systemImage: "touchid")
                        .font(.system(size: 12, weight: .semibold))
                }
            }
            .buttonStyle(.borderedProminent)
            .tint(.orange)
            .disabled(viewModel.isAuthorizing)
        }
        .padding(14)
        .background(Color.orange.opacity(0.11), in: RoundedRectangle(cornerRadius: TrioMetrics.cardCorner, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: TrioMetrics.cardCorner, style: .continuous)
                .strokeBorder(Color.orange.opacity(0.30), lineWidth: 1)
        )
    }

    private var errorBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.octagon.fill")
                .font(.system(size: 17))
                .foregroundStyle(.red)

            Text(viewModel.lastErrorMessage ?? L("Hardware write error", "硬體寫入錯誤"))
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.primary)

            Spacer()

            Button {
                viewModel.clearError()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(12)
        .background(Color.red.opacity(0.12), in: RoundedRectangle(cornerRadius: TrioMetrics.cardCorner, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: TrioMetrics.cardCorner, style: .continuous)
                .strokeBorder(Color.red.opacity(0.28), lineWidth: 1)
        )
    }

    private var safetyAlertBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 18))
                .foregroundStyle(.red)

            VStack(alignment: .leading, spacing: 2) {
                Text(L("Thermal Watchdog Activated", "已觸發過熱保護機制"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.red)
                if let msg = viewModel.safetyMessage {
                    Text(msg)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            Button(L("Acknowledge", "知道了")) {
                viewModel.isSafetyTripped = false
            }
            .buttonStyle(.bordered)
        }
        .padding(14)
        .background(Color.red.opacity(0.11), in: RoundedRectangle(cornerRadius: TrioMetrics.cardCorner, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: TrioMetrics.cardCorner, style: .continuous)
                .strokeBorder(Color.red.opacity(0.30), lineWidth: 1)
        )
    }
}

private extension String {
    var nonEmpty: String? {
        isEmpty ? nil : self
    }
}
