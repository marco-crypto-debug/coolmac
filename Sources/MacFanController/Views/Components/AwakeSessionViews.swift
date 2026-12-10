import AppKit
import SwiftUI

// MARK: - Localized Formatting Helpers

extension AwakeLidState {
    var localizedLabel: String {
        switch self {
        case .open:
            return L("Lid Open", "未闔蓋")
        case .closed:
            return L("Lid Closed", "已闔蓋")
        case .closedWithExternalDisplay:
            return L("Clamshell (External Display)", "闔蓋模式（外接顯示器）")
        }
    }

    var symbolName: String {
        switch self {
        case .open:
            return "laptopcomputer"
        case .closed:
            return "laptopcomputer.slash"
        case .closedWithExternalDisplay:
            return "display"
        }
    }
}

extension AwakeSessionEndReason {
    var localizedLabel: String {
        switch self {
        case .user:
            return L("Ended manually", "手動結束")
        case .timerExpired:
            return L("Timer completed", "計時結束")
        case .batteryFloor:
            return L("Battery safety floor reached", "已達電池安全下限")
        case .thermalCritical:
            return L("Critical thermal protection", "高溫過熱保護")
        case .appTerminating:
            return L("CoolMac quit", "CoolMac 已結束")
        case .recovery:
            return L("Restored after recovery", "異常復原完成")
        }
    }
}

// MARK: - Dashboard Keep Awake Page

public struct DashboardKeepAwakePage: View {
    @Environment(\.colorScheme) private var colorScheme
    @Bindable public var manager: AwakeSessionManager
    @Bindable public var viewModel: FanViewModel

    @State private var customHours: Int
    @State private var customMinutes: Int

    public init(manager: AwakeSessionManager, viewModel: FanViewModel) {
        self.manager = manager
        self.viewModel = viewModel
        let totalMins = max(1, Int(round(manager.settings.defaultDurationSeconds / 60.0)))
        self._customHours = State(initialValue: min(24, totalMins / 60))
        self._customMinutes = State(initialValue: totalMins % 60)
    }

    private var customDurationSeconds: TimeInterval {
        let total = TimeInterval(customHours * 3600 + customMinutes * 60)
        return AwakeSessionMath.clampDuration(total)
    }

    private var heroTint: Color {
        switch manager.phase {
        case .idle:
            return .secondary
        case .active:
            return .cyan
        case .needsRecovery:
            return .orange
        }
    }

    private var heroSymbol: String {
        switch manager.phase {
        case .idle:
            return "eye.slash"
        case .active:
            return "eye.fill"
        case .needsRecovery:
            return "exclamationmark.triangle.fill"
        }
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TrioMetrics.groupSpacing) {
                headerRow
                heroStatusCard
                sessionBehaviorGroup
                lidCloseActionsGroup
                batteryThermalSafetyGroup
                recoveryDiagnosticsGroup
            }
            .padding(.horizontal, TrioMetrics.pageMargin)
            .padding(.top, 26)
            .padding(.bottom, 28)
        }
    }

    private var headerRow: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(L("Keep Awake", "防休眠"))
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(.primary)

                    phaseBadge
                }

                Text(L("Timed keep-awake and closed-lid sessions with battery, thermal, and crash-safe recovery", "定時防休眠與闔蓋運作，支援電池與高溫保護及當機自動復原"))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }

            Spacer()
        }
    }

    private var phaseBadge: some View {
        let label: String = {
            switch manager.phase {
            case .idle:
                return L("Idle", "待機中")
            case .active:
                return L("Active · \(manager.shortCountdownText)", "運作中 · \(manager.shortCountdownText)")
            case .needsRecovery:
                return L("Recovery Needed", "需要復原")
            }
        }()

        return HStack(spacing: 5) {
            Circle()
                .fill(heroTint)
                .frame(width: 6.5, height: 6.5)
            Text(label)
                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(manager.phase == .idle ? .secondary : heroTint)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background(
            (manager.phase == .idle ? Color.primary : heroTint).opacity(manager.phase == .idle ? 0.06 : 0.15),
            in: Capsule()
        )
    }

    // MARK: - Hero Session Status Card

    private var heroStatusCard: some View {
        TrioSettingsGroup {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: 14) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(heroTint.opacity(colorScheme == .dark ? 0.22 : 0.14))
                            .frame(width: 48, height: 48)
                        Image(systemName: heroSymbol)
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(heroTint)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        switch manager.phase {
                        case .idle:
                            Text(L("No Active Session", "目前無防休眠工作階段"))
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.primary)
                            Text(L("Choose a duration below to keep your Mac awake", "請在下方選擇時間以保持 Mac 喚醒"))
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)

                        case .active(let session):
                            if let endsAt = session.endsAt {
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text(manager.shortCountdownText)
                                        .font(.system(size: 26, weight: .bold, design: .rounded))
                                        .monospacedDigit()
                                        .foregroundStyle(.primary)
                                    Text(L("remaining", "剩餘"))
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(.secondary)
                                }
                                Text(L("Ends at \(endsAt.formatted(date: .omitted, time: .shortened))", "預計於 \(endsAt.formatted(date: .omitted, time: .shortened)) 結束"))
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                            } else {
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text("∞")
                                        .font(.system(size: 28, weight: .bold, design: .rounded))
                                        .foregroundStyle(.primary)
                                    Text(L("Indefinite", "無限期"))
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(.cyan)
                                }
                                Text(L("Awake until stopped, a timer is set, or a safety floor triggers", "持續喚醒，直到手動結束、設定倒數或觸發安全下限"))
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                            }

                        case .needsRecovery(let summary):
                            Text(L("System State Needs Recovery", "系統狀態需要復原"))
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.orange)
                            Text(summary.description)
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    Spacer()
                }

                if case .active(let session) = manager.phase, !session.isIndefinite {
                    let progress = sessionProgress(session)
                    ProgressView(value: progress, total: 1.0)
                        .progressViewStyle(.linear)
                        .tint(.cyan)
                }

                statusPillsRow

                Divider()
                    .opacity(0.45)

                switch manager.phase {
                case .idle:
                    idleControlsSection
                case .active(let session):
                    activeControlsSection(session: session)
                case .needsRecovery:
                    recoveryControlsSection
                }

                if let err = manager.lastErrorMessage, !err.isEmpty {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.circle.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.red)
                        Text(err)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.red)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        Color.red.opacity(colorScheme == .dark ? 0.18 : 0.10),
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                    )
                }
            }
            .padding(16)
        }
    }

    private func sessionProgress(_ session: AwakeSession) -> Double {
        let total = session.totalDuration
        guard total > 0 else { return 1.0 }
        let elapsed = max(0, total - manager.remainingSeconds)
        return min(1.0, max(0.0, elapsed / total))
    }

    private var statusPillsRow: some View {
        let closedLidEnabled = manager.activeSession?.allowClosedLid ?? manager.settings.allowClosedLid
        let screenAwakeEnabled = manager.activeSession?.keepScreenAwake ?? manager.settings.keepScreenAwake

        return HStack(spacing: 8) {
            statusPill(
                symbol: "laptopcomputer.slash",
                label: closedLidEnabled ? L("Closed-Lid On", "闔蓋防休眠：開") : L("Closed-Lid Off", "闔蓋防休眠：關"),
                tint: closedLidEnabled ? .cyan : .secondary,
                active: closedLidEnabled
            )

            statusPill(
                symbol: "sun.max.fill",
                label: screenAwakeEnabled ? L("Screen Awake", "保持螢幕喚醒") : L("Screen Normal", "螢幕自動休眠"),
                tint: screenAwakeEnabled ? .orange : .secondary,
                active: screenAwakeEnabled
            )

            statusPill(
                symbol: manager.lidState.symbolName,
                label: manager.lidState.localizedLabel,
                tint: manager.lidState == .closed ? .indigo : .secondary,
                active: manager.lidState != .open
            )

            Spacer()
        }
    }

    private func statusPill(symbol: String, label: String, tint: Color, active: Bool) -> some View {
        HStack(spacing: 4.5) {
            Image(systemName: symbol)
                .font(.system(size: 10.5, weight: .semibold))
            Text(label)
                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
        }
        .foregroundStyle(active ? tint : .secondary)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            (active ? tint : Color.primary).opacity(active ? 0.14 : 0.06),
            in: Capsule()
        )
    }

    private var idleControlsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Button {
                    Task {
                        await manager.startSession(duration: nil)
                    }
                } label: {
                    Label(L("Keep Awake (∞)", "開始防休眠（無限 ∞）"), systemImage: "infinity")
                        .font(.system(size: 12.5, weight: .semibold))
                }
                .buttonStyle(.borderedProminent)
                .tint(.cyan)
                .controlSize(.regular)
                .disabled(manager.isBusy)

                ForEach(AwakeSessionMath.presets, id: \.label) { preset in
                    Button {
                        selectPreset(seconds: preset.seconds)
                        Task {
                            await manager.startSession(duration: preset.seconds)
                        }
                    } label: {
                        Text(preset.label)
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .frame(minWidth: 40)
                    }
                    .buttonStyle(.bordered)
                    .tint(.primary)
                    .controlSize(.regular)
                    .disabled(manager.isBusy)
                }

                Spacer()
            }

            HStack(spacing: 14) {
                HStack(spacing: 6) {
                    Text(L("Custom Timer:", "自訂倒數："))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)

                    Stepper(value: $customHours, in: 0...24) {
                        Text("\(customHours)" + L("h", "小時"))
                            .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .frame(minWidth: 36, alignment: .trailing)
                    }
                    .onChange(of: customHours) { _, _ in
                        syncCustomDurationToSettings()
                    }

                    Stepper(value: $customMinutes, in: 0...55, step: 5) {
                        Text("\(customMinutes)" + L("m", "分"))
                            .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .frame(minWidth: 36, alignment: .trailing)
                    }
                    .onChange(of: customMinutes) { _, _ in
                        syncCustomDurationToSettings()
                    }
                }

                Spacer()

                Button {
                    syncCustomDurationToSettings()
                    Task {
                        await manager.startSession(duration: customDurationSeconds)
                    }
                } label: {
                    Label(L("Start Timed", "定時開始"), systemImage: "timer")
                        .font(.system(size: 12, weight: .semibold))
                }
                .buttonStyle(.bordered)
                .tint(.cyan)
                .controlSize(.regular)
                .disabled(manager.isBusy || (customHours == 0 && customMinutes == 0))
            }
        }
    }

    private func activeControlsSection(session: AwakeSession) -> some View {
        HStack(spacing: 8) {
            if session.isIndefinite {
                Text(L("Set timer:", "改為倒數："))
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)

                ForEach(AwakeSessionMath.presets.prefix(4), id: \.label) { preset in
                    Button {
                        Task {
                            await manager.updateTimer(duration: preset.seconds)
                        }
                    } label: {
                        Text(preset.label)
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                    }
                    .buttonStyle(.bordered)
                    .tint(.cyan)
                    .controlSize(.regular)
                    .disabled(manager.isBusy)
                }
            } else {
                extendButton(label: "+15m", seconds: 15 * 60)
                extendButton(label: "+30m", seconds: 30 * 60)
                extendButton(label: "+1h", seconds: 60 * 60)

                Button {
                    Task {
                        await manager.updateTimer(duration: nil)
                    }
                } label: {
                    Text("∞")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                }
                .buttonStyle(.bordered)
                .tint(.secondary)
                .controlSize(.regular)
                .disabled(manager.isBusy)
            }

            Spacer()

            Button(role: .destructive) {
                Task {
                    await manager.endSession(reason: .user)
                }
            } label: {
                Label(L("End Session", "結束工作階段"), systemImage: "stop.fill")
                    .font(.system(size: 12.5, weight: .semibold))
            }
            .buttonStyle(.borderedProminent)
            .tint(.red)
            .controlSize(.regular)
            .disabled(manager.isBusy)
        }
    }

    private func extendButton(label: String, seconds: TimeInterval) -> some View {
        Button {
            Task {
                await manager.extendSession(by: seconds)
            }
        } label: {
            Text(label)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .monospacedDigit()
        }
        .buttonStyle(.bordered)
        .tint(.cyan)
        .controlSize(.regular)
        .disabled(manager.isBusy)
    }

    private var recoveryControlsSection: some View {
        HStack(spacing: 12) {
            Text(L("Previous session changes were not fully restored. Retry recovery to re-enable normal macOS sleep and restore audio or brightness.", "上次工作階段的系統變更尚未完全復原。請點擊重試以恢復正常休眠、音量與亮度。")) 
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer()

            Button {
                Task {
                    await manager.retryRecovery()
                }
            } label: {
                Label(L("Retry Recovery", "重試復原"), systemImage: "arrow.clockwise")
                    .font(.system(size: 12, weight: .semibold))
            }
            .buttonStyle(.borderedProminent)
            .tint(.orange)
            .controlSize(.regular)
            .disabled(manager.isBusy)
        }
    }

    private func selectPreset(seconds: TimeInterval) {
        let totalMins = Int(round(seconds / 60.0))
        customHours = totalMins / 60
        customMinutes = totalMins % 60
        manager.settings.defaultDurationSeconds = AwakeSessionMath.clampDuration(seconds)
    }

    private func syncCustomDurationToSettings() {
        let total = TimeInterval(customHours * 3600 + customMinutes * 60)
        if total >= AwakeSessionMath.minDurationSeconds {
            manager.settings.defaultDurationSeconds = AwakeSessionMath.clampDuration(total)
        }
    }

    // MARK: - Session Behavior

    private var sessionBehaviorGroup: some View {
        TrioSettingsGroup(
            L("Session Behavior", "工作階段行為"),
            footnote: L("Closed-lid awake toggles pmset disablesleep via CoolMac's privileged helper. Keep your Mac ventilated — avoid placing a running closed-lid Mac in an enclosed bag.", "闔蓋防休眠會透過 CoolMac 特權輔助程式切換 pmset disablesleep。運作時請確保通風良好，切勿在闔蓋運作時放入密閉背包。")
        ) {
            VStack(spacing: 0) {
                TrioSettingsToggleRow(
                    symbol: "laptopcomputer.slash",
                    tint: .cyan,
                    title: L("Allow Closed-Lid Awake", "允許闔蓋保持喚醒"),
                    subtitle: L("Keep running with the lid shut without an external monitor (uses pmset disablesleep)", "無外接顯示器時闔蓋仍維持運作（使用 pmset disablesleep）"),
                    isOn: $manager.settings.allowClosedLid
                )
                TrioSettingsDivider()

                TrioSettingsToggleRow(
                    symbol: "sun.max.fill",
                    tint: .orange,
                    title: L("Keep Screen On & Unlocked", "保持螢幕開啟不休眠"),
                    subtitle: L("Prevent display sleep while the session is active", "工作階段期間防止顯示器自動關閉"),
                    isOn: $manager.settings.keepScreenAwake
                )
                TrioSettingsDivider()

                TrioSettingsToggleRow(
                    symbol: "moon.zzz.fill",
                    tint: .indigo,
                    title: L("Sleep When Timer or Safety Ends With Lid Closed", "闔蓋時計時或安全結束後自動休眠"),
                    subtitle: L("Put Mac to sleep automatically if the lid is closed when the timer finishes", "計時結束且螢幕為闔蓋狀態時自動讓 Mac 進入休眠"),
                    isOn: $manager.settings.sleepOnTimerEndWithLidClosed
                )
            }
        }
    }

    // MARK: - When Lid Closes

    private var lidCloseActionsGroup: some View {
        TrioSettingsGroup(
            L("When Lid Closes", "闔蓋時自動執行"),
            footnote: L("All lid-close adjustments are recorded in a recovery journal and reversed automatically when you open the lid or end the session.", "所有闔蓋變更都會寫入復原日誌，開蓋或結束工作階段時會自動還原。")
        ) {
            VStack(spacing: 0) {
                TrioSettingsToggleRow(
                    symbol: "sun.min.fill",
                    tint: .blue,
                    title: L("Darken Display & Keyboard Backlight", "關閉內建螢幕與鍵盤背光"),
                    subtitle: L("Lower built-in display and keyboard brightness to zero on lid close, then restore on open", "闔蓋時將螢幕與鍵盤背光降至 0，開蓋後自動恢復原亮度"),
                    isOn: $manager.settings.darkenDisplayOnLidClose
                )
                TrioSettingsDivider()

                TrioSettingsToggleRow(
                    symbol: "speaker.slash.fill",
                    tint: .purple,
                    title: L("Mute Audio Output", "靜音預設音訊輸出"),
                    subtitle: L("Mute the default output device while closed and restore its prior mute state on open", "闔蓋時靜音預設音訊裝置，開蓋後恢復原本靜音狀態"),
                    isOn: $manager.settings.muteAudioOnLidClose
                )
                TrioSettingsDivider()

                TrioSettingsToggleRow(
                    symbol: "lock.fill",
                    tint: .orange,
                    title: L("Lock Screen Immediately", "立即鎖定螢幕"),
                    subtitle: L("Lock macOS login session as soon as the lid closes", "偵測到闔蓋時立即鎖定 macOS 畫面"),
                    isOn: $manager.settings.lockScreenOnLidClose
                )
                TrioSettingsDivider()

                TrioSettingsToggleRow(
                    symbol: "leaf.fill",
                    tint: .green,
                    title: L("Enable Low Power Mode", "啟用低耗電模式"),
                    subtitle: L("Turn on Low Power Mode while the lid stays closed during a session", "工作階段闔蓋期間自動啟用低耗電模式"),
                    isOn: $manager.settings.lowPowerOnLidClose
                )
            }
        }
    }

    // MARK: - Battery & Thermal Safety

    private var batteryThermalSafetyGroup: some View {
        TrioSettingsGroup(
            L("Battery & Thermal Safety", "電池與高溫安全保護"),
            footnote: L("Battery rules only apply on battery power. Thermal protection triggers Low Power Mode at serious heat and ends the session at critical heat.", "電池規則僅在使用電池供電時生效。高溫保護會在偏高溫度時啟用低耗電模式，嚴重過熱時自動結束防休眠。")
        ) {
            VStack(spacing: 0) {
                TrioSettingsRow(
                    title: L("Low Power Mode Battery Floor", "低耗電模式電量下限"),
                    subtitle: L("Enable Low Power Mode when battery drops to or below this level", "電量低於或等於此數值時自動開啟低耗電模式"),
                    leading: { TrioSettingsIcon(symbol: "battery.50", tint: .yellow) },
                    trailing: {
                        Stepper(value: $manager.settings.batteryLowPowerFloorPercent, in: 0...80, step: 5) {
                            Text(manager.settings.batteryLowPowerFloorPercent == 0 ? L("Off", "關閉") : "\(manager.settings.batteryLowPowerFloorPercent)%")
                                .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(manager.settings.batteryLowPowerFloorPercent == 0 ? .secondary : .primary)
                                .frame(minWidth: 42, alignment: .trailing)
                        }
                    }
                )
                TrioSettingsDivider()

                TrioSettingsRow(
                    title: L("Auto-End Session Battery Floor", "自動結束電量下限"),
                    subtitle: L("End the session automatically when battery drops to or below this level", "電量低於或等於此數值時自動結束防休眠工作階段"),
                    leading: { TrioSettingsIcon(symbol: "battery.25", tint: .red) },
                    trailing: {
                        Stepper(value: $manager.settings.batteryEndFloorPercent, in: 0...50, step: 5) {
                            Text(manager.settings.batteryEndFloorPercent == 0 ? L("Off", "關閉") : "\(manager.settings.batteryEndFloorPercent)%")
                                .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(manager.settings.batteryEndFloorPercent == 0 ? .secondary : .primary)
                                .frame(minWidth: 42, alignment: .trailing)
                        }
                    }
                )
                TrioSettingsDivider()

                TrioSettingsToggleRow(
                    symbol: "thermometer.high",
                    tint: .orange,
                    title: L("Thermal Protection", "高溫過熱保護"),
                    subtitle: L("Enable Low Power Mode at serious heat and end session at critical heat", "系統高溫時開啟低耗電模式，嚴重過熱時自動結束工作階段"),
                    isOn: $manager.settings.thermalRulesEnabled
                )
            }
        }
    }

    // MARK: - Recovery & Diagnostics

    private var recoveryDiagnosticsGroup: some View {
        TrioSettingsGroup(L("Recovery & Diagnostics", "復原與診斷")) {
            VStack(spacing: 0) {
                TrioSettingsRow(
                    title: L("Current Lid State", "目前螢幕蓋狀態"),
                    leading: { TrioSettingsIcon(symbol: manager.lidState.symbolName, tint: .cyan) },
                    trailing: {
                        Text(manager.lidState.localizedLabel)
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                )
                TrioSettingsDivider()

                TrioSettingsRow(
                    title: L("Recovery Journal", "復原日誌狀態"),
                    leading: { TrioSettingsIcon(symbol: manager.journal.isDirty ? "doc.badge.gearshape" : "checkmark.shield.fill", tint: manager.journal.isDirty ? .orange : .green) },
                    trailing: {
                        Text(manager.journal.isDirty ? L("Dirty (Active Changes)", "有待還原項目") : L("Clean", "乾淨"))
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(manager.journal.isDirty ? .orange : .green)
                    }
                )
                TrioSettingsDivider()

                TrioSettingsRow(
                    title: L("Last End Reason", "上次結束原因"),
                    leading: { TrioSettingsIcon(symbol: "clock.arrow.circlepath", tint: .secondary) },
                    trailing: {
                        Text(manager.lastEndReason?.localizedLabel ?? L("None", "無"))
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                )
            }
        }
    }
}

// MARK: - Compact Menu Bar Popover Page

public struct PopoverKeepAwakePage: View {
    @Environment(\.colorScheme) private var colorScheme
    @Bindable public var manager: AwakeSessionManager
    public var onBack: () -> Void
    public var onOpenDashboard: () -> Void

    private static let quickPresets: [(label: String, seconds: TimeInterval)] = [
        ("30m", 30 * 60),
        ("1h", 60 * 60),
        ("2h", 2 * 60 * 60),
        ("4h", 4 * 60 * 60)
    ]

    public init(
        manager: AwakeSessionManager,
        onBack: @escaping () -> Void,
        onOpenDashboard: @escaping () -> Void
    ) {
        self.manager = manager
        self.onBack = onBack
        self.onOpenDashboard = onOpenDashboard
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            NavigationBackRow(
                title: L("Keep Awake", "防休眠"),
                onBack: onBack,
                trailing: {
                    if manager.isSessionActive {
                        Text(manager.shortCountdownText)
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.cyan)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(Color.cyan.opacity(0.16), in: Capsule())
                    }
                }
            )

            if case .needsRecovery(let summary) = manager.phase {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.orange)
                    Text(summary.description)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    Button(L("Retry", "重試")) {
                        Task { await manager.retryRecovery() }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                    .controlSize(.mini)
                    .disabled(manager.isBusy)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.orange.opacity(colorScheme == .dark ? 0.18 : 0.12))
                )
            }

            if case .active(let session) = manager.phase {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: "eye.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.cyan)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(manager.shortCountdownText)
                                .font(.system(size: 17, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(.primary)
                            if let endsAt = session.endsAt {
                                Text(L("Ends \(endsAt.formatted(date: .omitted, time: .shortened))", "結束於 \(endsAt.formatted(date: .omitted, time: .shortened))"))
                                    .font(.system(size: 10))
                                    .foregroundStyle(.secondary)
                            } else {
                                Text(L("Indefinite · tap a timer below", "無限期 · 點擊下方開始倒數"))
                                    .font(.system(size: 10))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Button(role: .destructive) {
                            Task { await manager.endSession(reason: .user) }
                        } label: {
                            Text(L("End", "結束"))
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.red)
                        .controlSize(.small)
                        .disabled(manager.isBusy)
                    }

                    if session.isIndefinite {
                        HStack(spacing: 6) {
                            ForEach(Self.quickPresets, id: \.label) { preset in
                                Button {
                                    Task { await manager.updateTimer(duration: preset.seconds) }
                                } label: {
                                    Text(preset.label)
                                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                                        .monospacedDigit()
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.bordered)
                                .tint(.cyan)
                                .controlSize(.small)
                                .disabled(manager.isBusy)
                            }
                        }
                    } else {
                        HStack(spacing: 6) {
                            compactExtendButton(label: "+15m", seconds: 15 * 60)
                            compactExtendButton(label: "+30m", seconds: 30 * 60)
                            compactExtendButton(label: "+1h", seconds: 60 * 60)
                            Button {
                                Task { await manager.updateTimer(duration: nil) }
                            } label: {
                                Text("∞")
                                    .font(.system(size: 12, weight: .bold, design: .rounded))
                                    .frame(minWidth: 22)
                            }
                            .buttonStyle(.bordered)
                            .tint(.secondary)
                            .controlSize(.small)
                            .disabled(manager.isBusy)
                        }
                    }
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.cyan.opacity(colorScheme == .dark ? 0.14 : 0.08))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.cyan.opacity(0.28), lineWidth: 1)
                )
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Button {
                        Task {
                            await manager.startSession(duration: nil)
                        }
                    } label: {
                        Label(L("Keep Awake (∞)", "開始防休眠（無限 ∞）"), systemImage: "infinity")
                            .font(.system(size: 12, weight: .semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.cyan)
                    .controlSize(.small)
                    .disabled(manager.isBusy)

                    HStack(spacing: 6) {
                        ForEach(Self.quickPresets, id: \.label) { preset in
                            Button {
                                Task {
                                    await manager.startSession(duration: preset.seconds)
                                }
                            } label: {
                                Text(preset.label)
                                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                            .tint(.cyan)
                            .controlSize(.small)
                            .disabled(manager.isBusy)
                        }
                    }
                }
            }

            if let err = manager.lastErrorMessage, !err.isEmpty {
                Text(err)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.red)
                    .lineLimit(2)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color.red.opacity(colorScheme == .dark ? 0.16 : 0.10))
                    )
            }

            VStack(spacing: 0) {
                compactToggleRow(
                    symbol: "laptopcomputer.slash",
                    tint: .cyan,
                    title: L("Allow Closed-Lid Awake", "允許闔蓋防休眠"),
                    isOn: $manager.settings.allowClosedLid
                )
                Divider().opacity(0.35).padding(.leading, 34)
                compactToggleRow(
                    symbol: "sun.max.fill",
                    tint: .orange,
                    title: L("Keep Screen Awake", "保持螢幕開啟"),
                    isOn: $manager.settings.keepScreenAwake
                )
            }
            .padding(.vertical, 2)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.07 : 0.045))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            )

            Divider()
                .opacity(0.45)

            HStack(spacing: 8) {
                Button {
                    onOpenDashboard()
                } label: {
                    Label(L("Keep Awake Settings", "防休眠設定"), systemImage: "eye.fill")
                        .font(.system(size: 11.5, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Spacer()
            }
        }
    }

    private func compactExtendButton(label: String, seconds: TimeInterval) -> some View {
        Button {
            Task { await manager.extendSession(by: seconds) }
        } label: {
            Text(label)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .tint(.cyan)
        .controlSize(.small)
        .disabled(manager.isBusy)
    }

    private func compactToggleRow(
        symbol: String,
        tint: Color,
        title: String,
        isOn: Binding<Bool>
    ) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 18)
            Text(title)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.primary)
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6.5)
    }
}
