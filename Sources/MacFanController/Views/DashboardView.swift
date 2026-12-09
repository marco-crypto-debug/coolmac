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
                    Text(viewModel.isSimulatedMode ? "Simulation Active" : "Thermal & Power")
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
        case .displays: return .purple
        case .trackpad: return .teal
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
                } else if section == .displays && !viewModel.displayManager.displays.isEmpty {
                    Text("\(viewModel.displayManager.displays.count)")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .fixedSize()
                } else if section == .trackpad && viewModel.trackpadManager.settings.isEnabled {
                    Text("On")
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.teal)
                        .fixedSize()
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
                    viewModel.isSimulatedMode ? "Simulated Hardware" :
                    (viewModel.hardwareFanCount == 0 ? "Passive Cooling" :
                     (viewModel.isAuthorized ? viewModel.privilegeStatus.rawValue :
                      (viewModel.isManualOrCurveOverride ? "Auth Required" : "Read-Only (Zero Perms)")))
                )
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }

            if !viewModel.isSimulatedMode && viewModel.isAuthorized && !PrivilegedSMCWriter.shared.isRunningAsRoot {
                Button {
                    viewModel.revokeAuthorization()
                } label: {
                    Label("Revoke Root Access", systemImage: "lock.rotation")
                        .font(.system(size: 11.5, weight: .medium))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(viewModel.isAuthorizing)
                .help("Remove privileged helper and return to zero-permission Read-Only mode")
            }

            Button {
                viewModel.toggleSimulationMode()
            } label: {
                Label(
                    viewModel.isSimulatedMode ? "Use Real Hardware" : "Simulate Hardware",
                    systemImage: viewModel.isSimulatedMode ? "cpu" : "wand.and.stars"
                )
                .font(.system(size: 11.5, weight: .medium))
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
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
        case .displays:
            DisplaysDetailView(viewModel: viewModel, displayManager: viewModel.displayManager)
        case .trackpad:
            TrackpadDashboardView(viewModel: viewModel, trackpadManager: viewModel.trackpadManager)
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
                    title: "Cooling & Fans",
                    subtitle: viewModel.isSimulatedMode
                        ? "Virtual dual-fan thermal inertia simulation"
                        : "AppleSMC fan speed control, presets, and custom thermal response curves"
                ) {
                    if viewModel.fans.count > 1 {
                        Button {
                            viewModel.toggleLinkedManualControl()
                        } label: {
                            Label(
                                viewModel.isLinkedManualControl ? "Linked Fans" : "Independent Fans",
                                systemImage: viewModel.isLinkedManualControl ? "link" : "link.badge.plus"
                            )
                            .font(.system(size: 12, weight: .medium))
                        }
                        .buttonStyle(.bordered)
                        .tint(viewModel.isLinkedManualControl ? .teal : nil)
                        .help("Synchronize manual RPM percentage across all fans")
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

                TrioSettingsGroup("Thermal Overview") {
                    HStack(spacing: 16) {
                        ThermalGaugeView(
                            temperature: viewModel.cpuTemperature,
                            title: "CPU Average",
                            icon: "cpu",
                            size: 108
                        )
                        .frame(maxWidth: .infinity)

                        ThermalGaugeView(
                            temperature: viewModel.gpuTemperature,
                            title: "GPU Peak",
                            icon: "display",
                            size: 108
                        )
                        .frame(maxWidth: .infinity)

                        ThermalGaugeView(
                            temperature: viewModel.aneTemperature,
                            title: "Neural Engine",
                            icon: "brain",
                            size: 108
                        )
                        .frame(maxWidth: .infinity)

                        ThermalGaugeView(
                            temperature: viewModel.batteryTemperature,
                            minTemp: 20.0,
                            maxTemp: 60.0,
                            title: "Battery Pack",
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
                            Text(preset.rawValue)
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
                        Button("Delete Preset", role: .destructive) {
                            viewModel.deleteCustomPreset(id: custom.id)
                        }
                    }
                }

                if viewModel.activeSelection == .manualFixed {
                    HStack(spacing: 6) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 11, weight: .semibold))
                        Text("Manual RPM")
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

                        Text(isTargetOff ? "Off (0 RPM)" : (fan.mode == .auto ? "Auto" : "Manual"))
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
                                ? "Target OFF (0%)"
                                : "Target \(Int(round(fan.targetRPM)).formatted()) (\(Int(round(fan.targetPercentage * 100)))%)"
                        )
                            .font(.system(size: 11, weight: .regular, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(isTargetOff ? .orange : .secondary)
                    }

                    HStack {
                        Text("Off")
                            .foregroundStyle(isTargetOff ? .orange : .secondary)
                        Spacer()
                        Text("Max \(Int(fan.maxRPM).formatted()) RPM")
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
                .help("Restore System Auto Mode")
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
            "Power Source Auto-Switch",
            footnote: "Automatically switches cooling presets when your Mac connects to or disconnects from external AC power."
        ) {
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    TrioSettingsIcon(
                        symbol: "bolt.badge.automatic.fill",
                        tint: autoCfg.isEnabled ? .blue : .secondary,
                        size: 28
                    )

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Auto-Switch Cooling Mode on Power Plug-In")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.primary)
                        Text(
                            viewModel.batteryState.isConnectedToPower
                                ? "Currently on AC Power — active rule: \(viewModel.displayTitle(for: autoCfg.pluggedInSelection))"
                                : "Currently on Battery — active rule: \(viewModel.displayTitle(for: autoCfg.batterySelection))"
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
                                viewModel.batteryState.isConnectedToPower ? "Unplug Sim AC" : "Plug In Sim AC",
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
                        Text("When Plugged In (AC):")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)

                        Menu {
                            ForEach(BuiltinPresetType.allCases, id: \.self) { preset in
                                Button(preset.rawValue) {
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
                        Text("When On Battery:")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)

                        Menu {
                            ForEach(BuiltinPresetType.allCases, id: \.self) { preset in
                                Button(preset.rawValue) {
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

            Text("No Physical Fans Detected")
                .font(.system(size: 14, weight: .semibold))

            Text("This Mac uses passive cooling. Enable Simulation Mode to test virtual dual-fan curves and thermal response.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 440)

            Button {
                viewModel.toggleSimulationMode()
            } label: {
                Label("Simulate Hardware", systemImage: "wand.and.stars")
                    .font(.system(size: 12, weight: .semibold))
            }
            .buttonStyle(.borderedProminent)
            .padding(.top, 2)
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
                    title: "Battery & Power",
                    subtitle: "Real-time AppleSMC power flow, quad telemetry graphs, adapter rails, and battery health"
                ) {
                    HStack(spacing: 8) {
                        Button {
                            viewModel.toggleLowPowerMode()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "leaf.fill")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(viewModel.batteryState.isLowPowerMode ? Color.black.opacity(0.88) : Color.orange)
                                Text(viewModel.batteryState.isLowPowerMode ? "Low Power: On" : "Low Power Mode")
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
                            Label("Battery Settings…", systemImage: "arrow.up.forward.app")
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
                                        Text(cond.rawValue)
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
                                    Text("Max Capacity")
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
                        Label("Simulation Bench", systemImage: "wand.and.stars")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.orange)

                        Spacer()

                        Button {
                            viewModel.toggleSimulatedPowerSource()
                        } label: {
                            Label(
                                viewModel.batteryState.isConnectedToPower ? "Unplug Virtual Adapter" : "Plug In Virtual Adapter",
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
                        "Real-Time Power Flow",
                        footnote: "Proportional Sankey distribution across DC input, battery pack charging/discharging, built-in display backlight, USB-C ports, and residual system load."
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
                    "Battery & Power Telemetry Graphs",
                    footnote: "Hover any graph to scrub historical readings. Use the time window pill on Power Consumption (15 m / 1 h / 6 h / 24 h) to adjust the timeline."
                ) {
                    BatteryTelemetryQuadGraphsView(viewModel: viewModel)
                        .padding(18)
                }

                TrioSettingsGroup("Power History (Last 60 Seconds)") {
                    PowerHistoryChartView(points: viewModel.powerHistory)
                        .padding(16)
                }

                HStack(alignment: .top, spacing: 16) {
                    TrioSettingsGroup("Battery Health") {
                        PanelDetailRowsView(rows: batteryHealthRows, showDividers: true)
                    }
                    .frame(maxWidth: .infinity)

                    TrioSettingsGroup("Electrical & Adapter") {
                        PanelDetailRowsView(rows: electricalAndAdapterRows, showDividers: true)
                    }
                    .frame(maxWidth: .infinity)
                }

                TrioSettingsGroup(
                    "High Energy Impact Applications",
                    footnote: "Sampled from per-process CPU energy counters over a rolling window."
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
            label: "Current Charge",
            value: b.isPresent ? "\(b.percentage)%" : "AC Only"
        ))
        if let maxPct = h.displayMaximumCapacityPercent {
            rows.append(PanelDetailRowModel(id: "max_pct", label: "Maximum Capacity", value: "\(maxPct)%"))
        }
        if let fullMAh = h.maximumCapacityMAh {
            rows.append(PanelDetailRowModel(id: "full_mah", label: "Full Charge Capacity", value: "\(fullMAh.formatted()) mAh"))
        }
        if let desMAh = h.designCapacityMAh {
            rows.append(PanelDetailRowModel(id: "des_mah", label: "Design Capacity", value: "\(desMAh.formatted()) mAh"))
        }
        if let cond = h.condition {
            rows.append(PanelDetailRowModel(
                id: "cond",
                label: "Battery Condition",
                value: cond.rawValue,
                valueTint: cond == .normal ? .positive : .caution
            ))
        }
        if let cycles = h.cycleCount {
            rows.append(PanelDetailRowModel(id: "cycles", label: "Cycle Count", value: "\(cycles.formatted())"))
        }
        if let temp = h.temperatureCelsius {
            rows.append(PanelDetailRowModel(id: "temp", label: "Pack Temperature", value: PowerFormatters.temperature(temp)))
        }
        rows.append(PanelDetailRowModel(
            id: "lpm",
            label: "Low Power Mode",
            value: b.isLowPowerMode ? "Enabled" : "Off",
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
            label: "System Total (PSTR)",
            value: p.systemWatts.map { PowerFormatters.watts($0) } ?? "—"
        ))
        rows.append(PanelDetailRowModel(
            id: "in_w",
            label: "Adapter Input (PDTR)",
            value: p.adapterInputWatts.map { PowerFormatters.watts($0) } ?? (b.isConnectedToPower ? "—" : "0.0 W")
        ))
        if let soc = p.socPackageWatts {
            rows.append(PanelDetailRowModel(id: "soc_w", label: "SoC Package (PHPC)", value: PowerFormatters.watts(soc)))
        }
        if let disp = p.displayWatts {
            rows.append(PanelDetailRowModel(id: "disp_w", label: "Display Backlight", value: PowerFormatters.watts(disp)))
        }
        if let volts = p.batteryVolts {
            rows.append(PanelDetailRowModel(id: "volts", label: "Battery Voltage", value: PowerFormatters.volts(volts)))
        }
        if let amps = p.batteryAmps {
            rows.append(PanelDetailRowModel(id: "amps", label: "Battery Current", value: PowerFormatters.amps(amps)))
        }
        rows.append(PanelDetailRowModel(
            id: "adapter",
            label: "Power Adapter",
            value: b.isConnectedToPower
                ? ([p.adapterRatedWatts.map { "\($0) W" }, p.chargingPortType].compactMap { $0 }.joined(separator: " · ").nonEmpty ?? "Connected")
                : "Disconnected",
            valueTint: b.isConnectedToPower ? .primary : .secondary
        ))
        if let usb = p.usbOutputWatts, usb >= 0.05 {
            rows.append(PanelDetailRowModel(id: "usb_total", label: "USB-C Accessory Output", value: PowerFormatters.watts(usb)))
        }
        rows.append(PanelDetailRowModel(
            id: "uptime",
            label: "System Uptime",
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
                    title: "Thermal Matrix",
                    subtitle: "Live readings across all \(viewModel.sensors.count) hardware temperature channels"
                ) {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                        TextField("Filter sensors…", text: $sensorSearchText)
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
                        sensorCategoryChip(title: "All (\(viewModel.sensors.count))", icon: "square.grid.2x2", isSelected: selectedSensorCategory == nil) {
                            selectedSensorCategory = nil
                        }
                        ForEach(SensorCategory.allCases, id: \.self) { category in
                            let count = viewModel.sensors.filter { $0.category == category }.count
                            if count > 0 {
                                sensorCategoryChip(
                                    title: "\(category.rawValue) (\(count))",
                                    icon: category.iconName,
                                    isSelected: selectedSensorCategory == category
                                ) {
                                    selectedSensorCategory = category
                                }
                            }
                        }
                    }
                }

                TrioSettingsGroup("Detected Thermal Channels (\(filteredSensors.count))") {
                    if filteredSensors.isEmpty {
                        HStack {
                            Text("No sensors match your current filter.")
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
                                        Text(sensor.category.rawValue)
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
                    title: "Menu Bar & Icon",
                    subtitle: "Customize the Trio composite status ring and inline menu bar telemetry"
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
                    TrioSettingsGroup("Status Icon Design") {
                        TrioSettingsToggleRow(
                            symbol: "sparkles.rectangle.stack.fill",
                            tint: .indigo,
                            title: "Show Menu Bar Icon",
                            subtitle: "Display the status icon alongside any enabled text metrics",
                            isOn: menuBarFlagBinding(\.showIcon)
                        )

                        TrioSettingsDivider()

                        TrioSettingsPictureRow(
                            symbol: "circle.hexagongrid.fill",
                            tint: .blue,
                            title: "Icon Style",
                            subtitle: "Trio Ring combines battery arc, center metric, and fan dots in one compact glyph",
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
                                title: "Top Ring Indicator",
                                subtitle: "What appears in the top gap of the outer battery ring",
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
                                title: "Center Slot",
                                subtitle: "Choose the glyph or live numeric reading inside the ring",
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
                                title: "Bottom Fan Indicator",
                                subtitle: "Displays live fan speed percentage underneath the battery arc",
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

                    TrioSettingsGroup(
                        "Inline Text Readouts",
                        footnote: "Selected metrics appear next to the menu bar icon using tabular monospaced digits."
                    ) {
                        TrioSettingsToggleRow(
                            symbol: "bolt.fill",
                            tint: .orange,
                            title: "System Power (W)",
                            subtitle: "Live system wattage from AppleSMC PSTR",
                            isOn: menuBarFlagBinding(\.showPowerWatts)
                        )

                        TrioSettingsDivider()

                        TrioSettingsToggleRow(
                            symbol: "battery.100percent",
                            tint: .green,
                            title: "Battery Percentage (%)",
                            subtitle: "Current battery state of charge",
                            isOn: menuBarFlagBinding(\.showBatteryPercent)
                        )

                        TrioSettingsDivider()

                        TrioSettingsToggleRow(
                            symbol: "percent",
                            tint: .teal,
                            title: "Fan Speed Percentage (%)",
                            subtitle: "Average fan speed across active blowers",
                            isOn: menuBarFlagBinding(\.showPercentage)
                        )

                        TrioSettingsDivider()

                        TrioSettingsToggleRow(
                            symbol: "gauge.with.needle",
                            tint: .blue,
                            title: "Fan Speed (RPM)",
                            subtitle: "Exact rotational speed in revolutions per minute",
                            isOn: menuBarFlagBinding(\.showRPM)
                        )

                        TrioSettingsDivider()

                        TrioSettingsToggleRow(
                            symbol: "cpu",
                            tint: .red,
                            title: "CPU Temperature (°C)",
                            subtitle: "Average Apple Silicon CPU die temperature",
                            isOn: menuBarFlagBinding(\.showCPUTemp)
                        )

                        TrioSettingsDivider()

                        TrioSettingsToggleRow(
                            symbol: "display",
                            tint: .purple,
                            title: "GPU Temperature (°C)",
                            subtitle: "Peak GPU cluster temperature",
                            isOn: menuBarFlagBinding(\.showGPUTemp)
                        )
                    }

                    TrioSettingsGroup(
                        "Startup & Login",
                        footnote: "Registers CoolMac in macOS Login Items so fan curves and telemetry start automatically when you log in."
                    ) {
                        TrioSettingsToggleRow(
                            symbol: "power.circle.fill",
                            tint: .green,
                            title: "Open at Login",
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
                                    Text("Login Item Approval Required")
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundStyle(.primary)
                                    Text("Allow CoolMac under System Settings → General → Login Items.")
                                        .font(.system(size: 11))
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                Button("Open Login Items…") {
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
                            title: "Automatically Check for Updates",
                            subtitle: "Periodically check coolmac.pages.dev in the background",
                            isOn: Binding(
                                get: { AutoUpdateService.shared.automaticallyChecksForUpdates },
                                set: { AutoUpdateService.shared.automaticallyChecksForUpdates = $0 }
                            )
                        )

                        TrioSettingsDivider()

                        HStack(spacing: 12) {
                            TrioSettingsIcon(symbol: "arrow.down.app.fill", tint: .teal, size: 26)

                            VStack(alignment: .leading, spacing: 2) {
                                let appName = "CoolMac"
                                Text("\(appName) v\(AutoUpdateService.shared.currentVersionString)")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(.primary)
                                Text(AutoUpdateService.shared.statusSummaryText)
                                    .font(.system(size: 11.5))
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
                                            Text("Updating…")
                                        }
                                    } else {
                                        Label("Install v\(manifest.version) & Relaunch", systemImage: "arrow.triangle.2.circlepath")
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
                                            Text("Checking…")
                                        }
                                    } else {
                                        Text("Check for Updates…")
                                    }
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                                .disabled(AutoUpdateService.shared.isBusy)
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
                Text("Administrator Privileges Required for Hardware Control")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                Text("Authorize once to enable AppleSMC fan speed and battery charge limit writes via Privileged Helper.")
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
                        Text("Authorizing…")
                    }
                } else {
                    Label("Authorize Hardware Control", systemImage: "touchid")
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

            Text(viewModel.lastErrorMessage ?? "Hardware write error")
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
                Text("Thermal Watchdog Activated")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.red)
                if let msg = viewModel.safetyMessage {
                    Text(msg)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            Button("Acknowledge") {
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
