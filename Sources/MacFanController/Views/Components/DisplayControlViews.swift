import AppKit
import CoreGraphics
import SwiftUI

public struct DisplaysDetailView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Bindable public var viewModel: FanViewModel
    @Bindable public var displayManager: DisplayControlManager

    public init(viewModel: FanViewModel, displayManager: DisplayControlManager) {
        self.viewModel = viewModel
        self.displayManager = displayManager
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TrioMetrics.groupSpacing) {
                headerRow

                if let msg = displayManager.lastStatusMessage {
                    statusBanner(message: msg)
                }

                if displayManager.displays.isEmpty {
                    emptyDisplaysCard
                } else {
                    displaySelectorStrip

                    if let selected = displayManager.selectedDisplay {
                        brightnessAndColorGroup(for: selected)
                    }
                }
            }
            .padding(.horizontal, TrioMetrics.pageMargin)
            .padding(.top, 26)
            .padding(.bottom, 28)
        }
        .onAppear {
            displayManager.refreshDisplays(queryDDC: true, onlyReapplyIfDrifted: true)
        }
    }

    private var headerRow: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(L("Displays", "顯示器"))
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.primary)
                Text(L("Native & DDC/CI brightness, XDR headroom boost, and color warmth", "原生與 DDC/CI 亮度、XDR 亮度增強與色溫"))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if let dispWatts = viewModel.powerTelemetry.displayWatts, dispWatts >= 0.05 {
                HStack(spacing: 5) {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.orange)
                    Text(L("Backlight \(PowerFormatters.watts(dispWatts))", "背光 \(PowerFormatters.watts(dispWatts))"))
                        .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.05), in: Capsule())
            }

            Button {
                displayManager.refreshDisplays(queryDDC: true, onlyReapplyIfDrifted: true)
            } label: {
                Label(L("Refresh", "重新整理"), systemImage: "arrow.clockwise")
                    .font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(.bordered)
            .disabled(displayManager.isRefreshing)
        }
    }

    private func statusBanner(message: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 14))
                .foregroundStyle(.blue)
            Text(message)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.primary)
            Spacer()
            Button {
                displayManager.lastStatusMessage = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(Color.blue.opacity(0.10), in: RoundedRectangle(cornerRadius: TrioMetrics.cardCorner, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: TrioMetrics.cardCorner, style: .continuous)
                .strokeBorder(Color.blue.opacity(0.24), lineWidth: 1)
        )
    }

    private var emptyDisplaysCard: some View {
        VStack(spacing: 8) {
            Image(systemName: "display.trianglebadge.exclamationmark")
                .font(.system(size: 24))
                .foregroundStyle(.secondary)
            Text(L("No Active Displays Detected", "未偵測到作用中的顯示器"))
                .font(.system(size: 14, weight: .semibold))
            Text(L("Click Refresh to detect connected displays.", "請點擊「重新整理」以偵測已連接的顯示器。"))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: TrioMetrics.cardCorner, style: .continuous))
    }

    private var displaySelectorStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(displayManager.displays) { display in
                    let isSelected = (displayManager.selectedDisplay?.id == display.id)
                    Button {
                        displayManager.selectedDisplayID = display.id
                    } label: {
                        displaySelectorCard(display, isSelected: isSelected)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func displaySelectorCard(_ display: ManagedDisplayInfo, isSelected: Bool) -> some View {
        let iconName = display.isBuiltIn ? "laptopcomputer" : "display"
        let tint: Color = display.isBuiltIn ? .blue : .teal

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                TrioSettingsIcon(symbol: iconName, tint: tint, size: 26)

                VStack(alignment: .leading, spacing: 1) {
                    Text(display.name)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(display.kindBadgeText)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 6)

                if display.isMain {
                    Text(L("Main", "主顯示器"))
                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        .foregroundStyle(.blue)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.blue.opacity(0.14), in: Capsule())
                }
            }

            HStack(spacing: 6) {
                Text(display.activeResolutionSummary)
                    .font(.system(size: 11.5, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.primary)

                Spacer()

                if display.supportsXDRBoost {
                    Text(display.xdrBoostEnabled ? L("XDR Boost", "XDR 增強") : "XDR")
                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        .foregroundStyle(display.xdrBoostEnabled ? .orange : .secondary)
                        .padding(.horizontal, 5.5)
                        .padding(.vertical, 1.5)
                        .background(
                            (display.xdrBoostEnabled ? Color.orange : Color.primary).opacity(display.xdrBoostEnabled ? 0.16 : 0.08),
                            in: Capsule()
                        )
                }

                if let pct = display.primaryHardwareBrightnessPercent {
                    Text("\(pct)%")
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(13)
        .frame(width: 268, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: TrioMetrics.cardCorner, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: TrioMetrics.cardCorner, style: .continuous)
                .strokeBorder(
                    isSelected ? Color.accentColor : Color.primary.opacity(0.08),
                    lineWidth: isSelected ? 2 : 1
                )
        )
    }

    // MARK: - Brightness, DDC/CI, XDR & Color Controls

    private func brightnessAndColorGroup(for display: ManagedDisplayInfo) -> some View {
        TrioSettingsGroup(
            L("Brightness, DDC/CI & XDR Boost — \(display.name)", "亮度、DDC/CI 與 XDR 增強 — \(display.name)"),
            footnote: display.supportsDDC
                ? L("Controls external monitor hardware registers directly over Apple Silicon I2C (IOAVService DDC/CI) with zero background polling.", "透過 Apple Silicon I2C (IOAVService DDC/CI) 直接控制外接螢幕硬體暫存器，無需背景輪詢。")
                : (display.supportsNativeBrightness
                    ? L("Uses macOS DisplayServices native backlight control and Metal EDR headroom for XDR displays.", "使用 macOS DisplayServices 原生背光控制與 XDR 顯示器的 Metal EDR 動態餘裕。")
                    : L("Adjusts per-display color lookup tables via CoreGraphics gamma curves.", "透過 CoreGraphics Gamma 曲線調整各顯示器色彩對照表。"))
        ) {
            VStack(spacing: 0) {
                if display.supportsNativeBrightness {
                    let brightVal = display.nativeBrightness ?? 0.75
                    sliderSettingRow(
                        symbol: "sun.max.fill",
                        tint: .orange,
                        title: L("Display Brightness", "顯示器亮度"),
                        subtitle: L("Native Apple backlight level", "Apple 原生背光亮度"),
                        valueText: "\(Int(round(brightVal * 100)))%",
                        value: Binding<Double>(
                            get: { display.nativeBrightness ?? 0.75 },
                            set: { displayManager.setNativeBrightness($0, for: display.id) }
                        ),
                        range: 0.0...1.0,
                        sliderSymbol: "sun.max.fill"
                    )
                    TrioSettingsDivider()
                }

                if display.supportsDDC {
                    let ddcB = Double(display.ddcBrightness ?? 50)
                    sliderSettingRow(
                        symbol: "sun.max.fill",
                        tint: .orange,
                        title: L("DDC Hardware Brightness", "DDC 硬體亮度"),
                        subtitle: L("VCP 0x10 Luminance over video cable", "透過視訊線控制 VCP 0x10 亮度"),
                        valueText: display.ddcBrightness.map { "\($0)%" } ?? L("Reading…", "讀取中…"),
                        value: Binding<Double>(
                            get: { ddcB },
                            set: { displayManager.setDDCBrightness(Int(round($0)), for: display.id) }
                        ),
                        range: 0.0...100.0,
                        sliderSymbol: "sun.max.fill"
                    )
                    TrioSettingsDivider()

                    let ddcC = Double(display.ddcContrast ?? 50)
                    sliderSettingRow(
                        symbol: "circle.lefthalf.filled",
                        tint: .blue,
                        title: L("DDC Hardware Contrast", "DDC 硬體對比"),
                        subtitle: L("VCP 0x12 Panel Contrast", "VCP 0x12 面板對比度"),
                        valueText: display.ddcContrast.map { "\($0)%" } ?? "—",
                        value: Binding<Double>(
                            get: { ddcC },
                            set: { displayManager.setDDCContrast(Int(round($0)), for: display.id) }
                        ),
                        range: 0.0...100.0,
                        sliderSymbol: "circle.lefthalf.filled"
                    )
                    TrioSettingsDivider()

                    ddcAudioAndInputRow(for: display)
                    TrioSettingsDivider()
                }

                if display.supportsXDRBoost {
                    xdrBoostSection(for: display)
                    TrioSettingsDivider()
                }

                sliderSettingRow(
                    symbol: "moon.stars.fill",
                    tint: .indigo,
                    title: L("Software Dimmer", "軟體調光"),
                    subtitle: L("PWM-free CoreGraphics luminance scaling below hardware minimum", "無 PWM 閃爍的 CoreGraphics 亮度縮放，可低於硬體最低亮度"),
                    valueText: "\(Int(round(display.softwareBrightness * 100)))%",
                    value: Binding<Double>(
                        get: { display.softwareBrightness },
                        set: { displayManager.setSoftwareBrightness($0, for: display.id) }
                    ),
                    range: 0.25...1.0,
                    sliderSymbol: "moon.fill"
                )

                TrioSettingsDivider()

                sliderSettingRow(
                    symbol: "flame.fill",
                    tint: .orange,
                    title: L("Warmth / Blue-Light Filter", "色溫／抗藍光濾鏡"),
                    subtitle: L("Shifts white point warmer (~6500K → ~2700K) for night comfort", "將白點調暖（約 6500K → 2700K）以提升夜間觀看舒適度"),
                    valueText: display.colorWarmth <= 0.01 ? L("Neutral", "中性") : "\(Int(round(display.colorWarmth * 100)))%",
                    value: Binding<Double>(
                        get: { display.colorWarmth },
                        set: { displayManager.setColorWarmth($0, for: display.id) }
                    ),
                    range: 0.0...1.0,
                    sliderSymbol: "flame.fill"
                )

                if display.softwareBrightness < 0.99 || display.colorWarmth > 0.01 || display.xdrBoostEnabled {
                    TrioSettingsDivider()
                    HStack {
                        Spacer()
                        Button {
                            displayManager.resetColorAdjustments(for: display.id)
                        } label: {
                            Label(L("Reset Color & Boost to Default", "重設色彩與增強至預設值"), systemImage: "arrow.counterclockwise")
                                .font(.system(size: 11.5, weight: .medium))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                    .padding(.horizontal, TrioMetrics.rowPaddingH)
                    .padding(.vertical, TrioMetrics.rowPaddingV)
                }
            }
        }
    }

    private func sliderSettingRow(
        symbol: String,
        tint: Color,
        title: String,
        subtitle: String,
        valueText: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        sliderSymbol: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                TrioSettingsIcon(symbol: symbol, tint: tint)

                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.primary)
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Text(valueText)
                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }

            PanelCapsuleSlider(
                value: value,
                in: range,
                leadingSymbol: sliderSymbol,
                tint: tint,
                animateExternalChanges: false,
                showsZeroAsOff: false
            )
        }
        .padding(.horizontal, TrioMetrics.rowPaddingH)
        .padding(.vertical, TrioMetrics.rowPaddingV + 2)
    }

    public struct DDCAudioControlState: Equatable, Sendable {
        public let isAudioUnsupported: Bool
        public let isMuteDisabled: Bool
        public let muteTitle: String
        public let showsVolumeSlider: Bool
        public let volumeValueText: String
        public let isInputSourceEnabled: Bool
    }

    public static func ddcAudioControlState(for display: ManagedDisplayInfo) -> DDCAudioControlState {
        let isAudioUnsupported = (display.ddcBrightness != nil && display.ddcVolume == nil)
        return DDCAudioControlState(
            isAudioUnsupported: isAudioUnsupported,
            isMuteDisabled: isAudioUnsupported,
            muteTitle: isAudioUnsupported ? L("Mute N/A", "不支援靜音") : (display.ddcMuted ? L("Unmute", "取消靜音") : L("Mute", "靜音")),
            showsVolumeSlider: !isAudioUnsupported,
            volumeValueText: isAudioUnsupported ? "N/A" : (display.ddcVolume.map { "\($0)%" } ?? "—"),
            isInputSourceEnabled: true
        )
    }

    private func ddcAudioAndInputRow(for display: ManagedDisplayInfo) -> some View {
        let audioState = Self.ddcAudioControlState(for: display)

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                TrioSettingsIcon(
                    symbol: audioState.isAudioUnsupported
                        ? "speaker.slash.fill"
                        : (display.ddcMuted ? "speaker.slash.fill" : "speaker.wave.2.fill"),
                    tint: audioState.isAudioUnsupported ? .secondary : .teal
                )

                VStack(alignment: .leading, spacing: 1) {
                    Text(L("Monitor Audio & Input Source", "螢幕音訊與輸入源"))
                        .font(.system(size: 13, weight: .medium))
                    Text(audioState.isAudioUnsupported
                        ? L("Audio unsupported on this monitor · DDC VCP 0x60 Input", "此螢幕不支援音訊控制 · DDC VCP 0x60 輸入源")
                        : L("DDC VCP 0x62 Volume · 0x8D Mute · 0x60 Input", "DDC VCP 0x62 音量 · 0x8D 靜音 · 0x60 輸入源"))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button {
                    displayManager.toggleDDCMute(for: display.id)
                } label: {
                    Label(
                        audioState.muteTitle,
                        systemImage: audioState.isAudioUnsupported
                            ? "speaker.slash.fill"
                            : (display.ddcMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    )
                    .font(.system(size: 11.5, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .tint(!audioState.isAudioUnsupported && display.ddcMuted ? .orange : nil)
                .disabled(audioState.isMuteDisabled)

                Menu {
                    ForEach(DisplayInputSource.allCases) { src in
                        Button {
                            displayManager.setDDCInputSource(src, for: display.id)
                        } label: {
                            HStack {
                                Label(src.title, systemImage: src.symbolName)
                                if display.ddcInputSource == src.rawValue {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    let activeName = display.ddcInputSource.map { DisplayInputSource.displayTitle(for: $0) } ?? L("Input", "輸入源")
                    Label(activeName, systemImage: "cable.connector")
                        .font(.system(size: 11.5, weight: .medium))
                }
                .menuStyle(.borderedButton)
                .fixedSize()
                .disabled(!audioState.isInputSourceEnabled)
            }

            if audioState.showsVolumeSlider {
                HStack(spacing: 10) {
                    PanelCapsuleSlider(
                        value: Binding<Double>(
                            get: { Double(display.ddcVolume ?? 50) },
                            set: { displayManager.setDDCVolume(Int(round($0)), for: display.id) }
                        ),
                        in: 0.0...100.0,
                        leadingSymbol: display.ddcMuted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                        tint: .teal,
                        animateExternalChanges: false,
                        showsZeroAsOff: false
                    )

                    Text(audioState.volumeValueText)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 38, alignment: .trailing)
                }
            } else {
                HStack(spacing: 8) {
                    Image(systemName: "speaker.slash")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Text(L("DDC audio volume & mute unsupported by monitor", "此螢幕不支援 DDC 音量與靜音控制"))
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(audioState.volumeValueText)
                        .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .frame(minHeight: 22)
                .background(
                    Capsule(style: .continuous)
                        .fill(Color.primary.opacity(colorScheme == .dark ? 0.06 : 0.04))
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                )
            }
        }
        .padding(.horizontal, TrioMetrics.rowPaddingH)
        .padding(.vertical, TrioMetrics.rowPaddingV + 2)
    }

    private func xdrBoostSection(for display: ManagedDisplayInfo) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                TrioSettingsIcon(symbol: "sun.max.trianglebadge.exclamationmark.fill", tint: .yellow)

                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(L("XDR / HDR Extra Brightness Boost", "XDR / HDR 額外亮度增強"))
                            .font(.system(size: 13, weight: .medium))
                        Text(String(format: "%.1f× / %.1f× EDR", display.currentEDRHeadroom, display.maxPotentialEDRHeadroom))
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(Color.orange.opacity(0.14), in: Capsule())
                    }
                    Text(L("Unlocks extended dynamic range headroom past standard 500–600 nit SDR cap using Metal 16-bit EDR", "透過 Metal 16 位元 EDR 突破標準 500–600 尼特 SDR 上限，釋放延伸動態範圍亮度"))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Toggle(
                    "",
                    isOn: Binding<Bool>(
                        get: { display.xdrBoostEnabled },
                        set: { displayManager.setXDRBoost(enabled: $0, intensity: nil, for: display.id) }
                    )
                )
                .labelsHidden()
                .toggleStyle(.switch)
            }

            if display.xdrBoostEnabled {
                HStack(spacing: 10) {
                    PanelCapsuleSlider(
                        value: Binding<Double>(
                            get: { display.xdrBoostIntensity },
                            set: { displayManager.setXDRBoost(enabled: true, intensity: $0, for: display.id) }
                        ),
                        in: 0.1...1.0,
                        leadingSymbol: "sparkles",
                        tint: .orange,
                        animateExternalChanges: false,
                        showsZeroAsOff: false
                    )

                    Text("\(Int(round(100 + display.xdrBoostIntensity * 100)))%")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.orange)
                        .frame(width: 44, alignment: .trailing)
                }
            }
        }
        .padding(.horizontal, TrioMetrics.rowPaddingH)
        .padding(.vertical, TrioMetrics.rowPaddingV + 2)
    }

}

// MARK: - Popover Displays Route (332pt Compact View)

public struct PopoverDisplaysPage: View {
    @Environment(\.colorScheme) private var colorScheme
    @Bindable public var displayManager: DisplayControlManager
    public var onBack: () -> Void
    public var onOpenDisplayDashboard: () -> Void

    public init(
        displayManager: DisplayControlManager,
        onBack: @escaping () -> Void,
        onOpenDisplayDashboard: @escaping () -> Void
    ) {
        self.displayManager = displayManager
        self.onBack = onBack
        self.onOpenDisplayDashboard = onOpenDisplayDashboard
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            NavigationBackRow(
                title: L("Displays & Brightness", "顯示器與亮度"),
                onBack: onBack,
                trailing: {
                    Button {
                        displayManager.refreshDisplays(queryDDC: true, onlyReapplyIfDrifted: true)
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help(L("Refresh display brightness & DDC state", "重新整理顯示器亮度與 DDC 狀態"))
                }
            )

            VerticalCapLayout(maxHeight: 460) {
                ViewThatFits(in: .vertical) {
                    displaysListBody
                        .fixedSize(horizontal: false, vertical: true)

                    ScrollView(.vertical, showsIndicators: true) {
                        displaysListBody
                            .padding(.trailing, 4)
                    }
                    .frame(height: 460)
                }
            }

            Divider()
                .opacity(0.45)

            HStack(spacing: 8) {
                Button {
                    onOpenDisplayDashboard()
                } label: {
                    Label(L("Displays", "顯示器"), systemImage: "display.2")
                        .font(.system(size: 11.5, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Spacer()
            }
        }
        .onAppear {
            displayManager.refreshDisplays(queryDDC: true, onlyReapplyIfDrifted: true)
        }
    }

    private var displaysListBody: some View {
        VStack(alignment: .leading, spacing: 9) {
            if displayManager.displays.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "display.trianglebadge.exclamationmark")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                    Text(L("No active displays detected", "未偵測到作用中的顯示器"))
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(Color.primary.opacity(colorScheme == .dark ? 0.07 : 0.045))
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            } else {
                ForEach(displayManager.displays) { display in
                    compactDisplayCard(display)
                }
            }

        }
    }

    private func compactDisplayCard(_ display: ManagedDisplayInfo) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 7) {
                Image(systemName: display.isBuiltIn ? "laptopcomputer" : "display")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(display.isBuiltIn ? .blue : .teal)

                VStack(alignment: .leading, spacing: 0.5) {
                    Text(display.name)
                        .font(.system(size: 12, weight: .semibold))
                        .lineLimit(1)
                    Text(display.activeResolutionSummary)
                        .font(.system(size: 10, design: .rounded))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                if display.supportsXDRBoost {
                    Button {
                        displayManager.setXDRBoost(enabled: !display.xdrBoostEnabled, for: display.id)
                    } label: {
                        Text(display.xdrBoostEnabled ? L("XDR On", "XDR 開啟") : "XDR")
                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                            .foregroundStyle(display.xdrBoostEnabled ? .white : .orange)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2.5)
                            .background(
                                Capsule()
                                    .fill(display.xdrBoostEnabled ? Color.orange : Color.orange.opacity(0.14))
                            )
                    }
                    .buttonStyle(.plain)
                    .help(L("Toggle XDR Extra Brightness Boost", "切換 XDR 額外亮度增強"))
                }

            }

            if display.supportsNativeBrightness {
                let pct = Int(round((display.nativeBrightness ?? 0.75) * 100.0))
                HStack(spacing: 8) {
                    PanelCapsuleSlider(
                        value: Binding<Double>(
                            get: { display.nativeBrightness ?? 0.75 },
                            set: { displayManager.setNativeBrightness($0, for: display.id) }
                        ),
                        in: 0.0...1.0,
                        leadingSymbol: "sun.max.fill",
                        tint: .orange,
                        animateExternalChanges: false,
                        showsZeroAsOff: false
                    )

                    Text("\(pct)%")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 34, alignment: .trailing)
                }
            } else if display.supportsDDC {
                let bVal = display.ddcBrightness ?? 50
                HStack(spacing: 8) {
                    PanelCapsuleSlider(
                        value: Binding<Double>(
                            get: { Double(bVal) },
                            set: { displayManager.setDDCBrightness(Int(round($0)), for: display.id) }
                        ),
                        in: 0.0...100.0,
                        leadingSymbol: "sun.max.fill",
                        tint: .orange,
                        animateExternalChanges: false,
                        showsZeroAsOff: false
                    )

                    Text(display.ddcBrightness.map { "\($0)%" } ?? "DDC")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 34, alignment: .trailing)
                }
            } else {
                let swPct = Int(round(display.softwareBrightness * 100.0))
                HStack(spacing: 8) {
                    PanelCapsuleSlider(
                        value: Binding<Double>(
                            get: { display.softwareBrightness },
                            set: { displayManager.setSoftwareBrightness($0, for: display.id) }
                        ),
                        in: 0.25...1.0,
                        leadingSymbol: "moon.stars.fill",
                        tint: .indigo,
                        animateExternalChanges: false,
                        showsZeroAsOff: false
                    )

                    Text("\(swPct)%")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 34, alignment: .trailing)
                }
            }
        }
        .padding(9)
        .background(Color.primary.opacity(colorScheme == .dark ? 0.07 : 0.045))
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }
}
