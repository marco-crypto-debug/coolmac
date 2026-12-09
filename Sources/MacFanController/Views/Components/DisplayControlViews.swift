import AppKit
import CoreGraphics
import SwiftUI

public struct DisplaysDetailView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Bindable public var viewModel: FanViewModel
    @Bindable public var displayManager: DisplayControlManager

    @State private var showHiDPIOnly: Bool = false
    @State private var showAllResolutions: Bool = false
    @State private var showAdvancedModesTable: Bool = false
    @State private var showVirtualBridge: Bool = false
    @State private var newVirtualName: String = ""
    @State private var newVirtualWidthText: String = "2560"
    @State private var newVirtualHeightText: String = "1440"
    @State private var newVirtualHiDPI: Bool = true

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
                        resolutionAndArrangementGroup(for: selected)
                    }
                }

                virtualDisplaysGroup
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
                Text(L("Displays & HiDPI", "顯示器與 HiDPI"))
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.primary)
                Text(L("Native & DDC/CI brightness, XDR headroom boost, HiDPI scaling, and virtual screens", "原生與 DDC/CI 亮度、XDR 亮度增強、HiDPI 縮放與虛擬螢幕"))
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
            Text(L("Click Refresh or connect a virtual display below.", "請點擊「重新整理」或在下方連接虛擬顯示器。"))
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
        let iconName = display.isVirtual ? "rectangle.dashed" : (display.isBuiltIn ? "laptopcomputer" : "display")
        let tint: Color = display.isVirtual ? .purple : (display.isBuiltIn ? .blue : .teal)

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

                if display.effectiveIsHiDPI {
                    Text("HiDPI")
                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        .foregroundStyle(.green)
                        .padding(.horizontal, 5.5)
                        .padding(.vertical, 1.5)
                        .background(Color.green.opacity(0.14), in: Capsule())
                }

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

    // MARK: - HiDPI Resolutions & Arrangement

    private func resolutionAndArrangementGroup(for display: ManagedDisplayInfo) -> some View {
        let filteredOptions = showHiDPIOnly
            ? display.resolutionOptions.filter { $0.isHiDPI }
            : display.resolutionOptions
        let refreshModes = displayManager.availableRefreshModes(for: display)
        let hiDPIBridgeOptions = display.recommendedHiDPIBridgeOptions
        let currentResLabel = "\(display.effectiveLogicalWidth) × \(display.effectiveLogicalHeight)\(display.effectiveIsHiDPI ? " · HiDPI" : "")"
        let currentHzLabel = "\(Int(round(display.effectiveRefreshRate))) Hz"

        return TrioSettingsGroup(
            L("Resolution & Refresh Rate", "解析度與更新率"),
            footnote: L("Pick your preferred resolution (including high-res HiDPI Retina) and refresh rate directly.", "直接選擇您偏好的解析度（包含高解析度 HiDPI Retina）與螢幕更新率。")
        ) {
            VStack(spacing: 0) {
                // 1. Simple Resolution Picker (High-Res HiDPI + Native)
                HStack(spacing: 12) {
                    TrioSettingsIcon(symbol: "rectangle.expand.diagonal", tint: .blue)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(L("Resolution", "解析度"))
                            .font(.system(size: 13, weight: .medium))
                        Text(
                            display.isUsingHiDPIBridge
                                ? L("High-res Retina HiDPI active (2× sharp scaling)", "高解析度 Retina HiDPI 已啟用（2× 清晰縮放）")
                                : (display.effectiveIsHiDPI
                                    ? L("Crisp Retina scaling (HiDPI)", "清晰 Retina 縮放 (HiDPI)")
                                    : L("Standard native scaling — pick a HiDPI size for sharper text", "標準原生縮放 — 選擇 HiDPI 解析度可讓文字更銳利"))
                        )
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    }

                    Spacer()

                    if !display.resolutionOptions.isEmpty || !hiDPIBridgeOptions.isEmpty {
                        Menu {
                            if !hiDPIBridgeOptions.isEmpty {
                                Section(L("High-Res HiDPI (Retina Sharp)", "高解析度 HiDPI（Retina 銳利）")) {
                                    ForEach(hiDPIBridgeOptions) { bridge in
                                        let isCurrentBridge = display.isUsingHiDPIBridge
                                            && display.bridgedHiDPIWidth == bridge.width
                                            && display.bridgedHiDPIHeight == bridge.height
                                        Button {
                                            _ = displayManager.setHiDPIBridgeResolution(
                                                width: bridge.width,
                                                height: bridge.height,
                                                for: display.id
                                            )
                                        } label: {
                                            HStack {
                                                Text("\(bridge.resolutionLabel) (HiDPI)")
                                                if isCurrentBridge {
                                                    Image(systemName: "checkmark")
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            if !display.resolutionOptions.isEmpty {
                                Section(hiDPIBridgeOptions.isEmpty ? L("Resolutions", "解析度") : L("Native Display Modes", "原生顯示模式")) {
                                    ForEach(display.resolutionOptions) { option in
                                        let isCurrent = !display.isUsingHiDPIBridge
                                            && option.logicalWidth == display.logicalWidth
                                            && option.logicalHeight == display.logicalHeight
                                            && option.isHiDPI == display.isHiDPI
                                        Button {
                                            _ = displayManager.setResolutionOption(option, for: display.id)
                                        } label: {
                                            HStack {
                                                Text("\(option.resolutionLabel)\(option.isHiDPI ? " (HiDPI)" : "")")
                                                if isCurrent {
                                                    Image(systemName: "checkmark")
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        } label: {
                            Label(currentResLabel, systemImage: "aspectratio")
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                        }
                        .menuStyle(.borderedButton)
                        .fixedSize()
                    } else {
                        Text(currentResLabel)
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, TrioMetrics.rowPaddingH)
                .padding(.vertical, TrioMetrics.rowPaddingV + 1)

                TrioSettingsDivider()

                if !hiDPIBridgeOptions.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(L("Fast HiDPI Switch", "快速 HiDPI 切換"))
                                .font(.system(size: 12.5, weight: .medium))
                            Spacer()
                            if display.isUsingHiDPIBridge {
                                Button {
                                    _ = displayManager.restoreNativeResolution(for: display.id)
                                } label: {
                                    Text(L("Exit HiDPI (Native)", "退出 HiDPI（原生）"))
                                        .font(.system(size: 11, weight: .medium))
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                        }

                        HStack(spacing: 8) {
                            ForEach(hiDPIBridgeOptions) { bridge in
                                let isActive = display.isUsingHiDPIBridge
                                    && display.bridgedHiDPIWidth == bridge.width
                                    && display.bridgedHiDPIHeight == bridge.height
                                Button {
                                    _ = displayManager.setHiDPIBridgeResolution(
                                        width: bridge.width,
                                        height: bridge.height,
                                        for: display.id
                                    )
                                } label: {
                                    Text("\(bridge.resolutionLabel) HiDPI")
                                        .font(.system(size: 11.5, weight: isActive ? .bold : .medium, design: .rounded))
                                        .monospacedDigit()
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .foregroundStyle(isActive ? Color.white : Color.primary)
                                        .background(
                                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                .fill(isActive ? Color.green : Color.primary.opacity(colorScheme == .dark ? 0.09 : 0.06))
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(.horizontal, TrioMetrics.rowPaddingH)
                    .padding(.vertical, TrioMetrics.rowPaddingV + 1)

                    TrioSettingsDivider()
                }

                // 2. Simple Refresh Rate Picker
                HStack(spacing: 12) {
                    TrioSettingsIcon(symbol: "gauge.with.dots.needle.67percent", tint: .green)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(L("Refresh Rate", "更新率"))
                            .font(.system(size: 13, weight: .medium))
                        Text(L("Higher Hz makes scrolling and motion smoother", "較高的 Hz 可讓捲動與動態畫面更流暢"))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    if refreshModes.count > 1 {
                        Menu {
                            ForEach(refreshModes) { mode in
                                let isCurrentHz = abs(mode.refreshRate - display.effectiveRefreshRate) < 0.6
                                Button {
                                    _ = displayManager.setRefreshRate(mode.refreshRate, for: display.id)
                                } label: {
                                    HStack {
                                        Text(mode.refreshRateLabel)
                                        if isCurrentHz {
                                            Image(systemName: "checkmark")
                                        }
                                    }
                                }
                            }
                        } label: {
                            Text(currentHzLabel)
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                        }
                        .menuStyle(.borderedButton)
                        .fixedSize()
                    } else {
                        Text(currentHzLabel)
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.05), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                }
                .padding(.horizontal, TrioMetrics.rowPaddingH)
                .padding(.vertical, TrioMetrics.rowPaddingV + 1)

                if (!display.isMain && display.mirrorMasterID == nil) || displayManager.displays.count > 1 {
                    TrioSettingsDivider()

                    HStack(spacing: 10) {
                        TrioSettingsIcon(symbol: "display.2", tint: .purple)

                        VStack(alignment: .leading, spacing: 1) {
                            Text(L("Display Arrangement", "顯示器排列"))
                                .font(.system(size: 13, weight: .medium))
                            Text(display.mirrorMasterID != nil ? L("Currently mirroring another screen", "目前正鏡像另一個螢幕") : L("Extended desktop", "延伸桌面"))
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        if !display.isMain && display.mirrorMasterID == nil {
                            Button {
                                _ = displayManager.setMainDisplay(display.id)
                            } label: {
                                Label(L("Set as Main Display", "設為主顯示器"), systemImage: "star.fill")
                                    .font(.system(size: 11.5, weight: .medium))
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }

                        if displayManager.displays.count > 1 {
                            Menu {
                                if display.mirrorMasterID != nil {
                                    Button {
                                        _ = displayManager.setMirroring(displayID: display.id, masterID: nil)
                                    } label: {
                                        Label(L("Stop Mirroring (Extend Desktop)", "停止鏡像（延伸桌面）"), systemImage: "rectangle.split.2x1")
                                    }
                                    Divider()
                                }
                                ForEach(displayManager.displays.filter { $0.id != display.id }) { candidate in
                                    Button {
                                        _ = displayManager.setMirroring(displayID: display.id, masterID: candidate.id)
                                    } label: {
                                        HStack {
                                            Text(L("Mirror \(candidate.name)", "鏡像 \(candidate.name)"))
                                            if display.mirrorMasterID == candidate.id {
                                                Image(systemName: "checkmark")
                                            }
                                        }
                                    }
                                }
                            } label: {
                                Label(
                                    display.mirrorMasterID == nil ? L("Mirror…", "鏡像…") : L("Mirrored", "已鏡像"),
                                    systemImage: "rectangle.on.rectangle"
                                )
                                .font(.system(size: 11.5, weight: .medium))
                            }
                            .menuStyle(.borderedButton)
                            .fixedSize()
                        }
                    }
                    .padding(.horizontal, TrioMetrics.rowPaddingH)
                    .padding(.vertical, TrioMetrics.rowPaddingV + 1)
                }

                TrioSettingsDivider()

                // 3. Collapsible Full Modes Table for Power Users
                Button {
                    showAdvancedModesTable.toggle()
                } label: {
                    HStack(spacing: 8) {
                        Text(L("All Display Modes (\(display.resolutionOptions.count))", "所有顯示模式（\(display.resolutionOptions.count)）"))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Image(systemName: showAdvancedModesTable ? "chevron.up" : "chevron.down")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                    .padding(.horizontal, TrioMetrics.rowPaddingH)
                    .padding(.vertical, 9)
                }
                .buttonStyle(.plain)

                if showAdvancedModesTable {
                    TrioSettingsDivider(inset: 0)

                    HStack(spacing: 10) {
                        Button {
                            showHiDPIOnly.toggle()
                        } label: {
                            Label(
                                showHiDPIOnly ? L("HiDPI Modes Only", "僅顯示 HiDPI 模式") : L("All Modes (\(display.resolutionOptions.count))", "所有模式（\(display.resolutionOptions.count)）"),
                                systemImage: showHiDPIOnly ? "sparkles.rectangle.stack.fill" : "rectangle.3.group"
                            )
                            .font(.system(size: 11.5, weight: .medium))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .tint(showHiDPIOnly ? .green : nil)

                        Spacer()
                    }
                    .padding(.horizontal, TrioMetrics.rowPaddingH)
                    .padding(.vertical, 8)

                    TrioSettingsDivider(inset: 0)

                    if filteredOptions.isEmpty {
                        HStack {
                            Text(L("No matching display modes available.", "找不到符合的顯示模式。"))
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                            Spacer()
                        }
                        .padding(14)
                    } else {
                        let visibleOptions = showAllResolutions ? filteredOptions : Array(filteredOptions.prefix(16))
                        VStack(spacing: 0) {
                            ForEach(Array(visibleOptions.enumerated()), id: \.element.id) { idx, option in
                                let isCurrentOption = (option.logicalWidth == display.logicalWidth
                                    && option.logicalHeight == display.logicalHeight
                                    && option.isHiDPI == display.isHiDPI)

                                HStack(spacing: 10) {
                                    VStack(alignment: .leading, spacing: 1.5) {
                                        HStack(spacing: 6) {
                                            Text(option.resolutionLabel)
                                                .font(.system(size: 12.5, weight: isCurrentOption ? .semibold : .regular, design: .rounded))
                                                .monospacedDigit()

                                            if option.isHiDPI {
                                                Text("HiDPI")
                                                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                                                    .foregroundStyle(.green)
                                                    .padding(.horizontal, 5)
                                                    .padding(.vertical, 1)
                                                    .background(Color.green.opacity(0.14), in: Capsule())
                                            } else {
                                                Text("1×")
                                                    .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                                                    .foregroundStyle(.secondary)
                                                    .padding(.horizontal, 5)
                                                    .padding(.vertical, 1)
                                                    .background(Color.primary.opacity(0.07), in: Capsule())
                                            }

                                            if !option.aspectRatioLabel.isEmpty {
                                                Text(option.aspectRatioLabel)
                                                    .font(.system(size: 10, weight: .medium))
                                                    .foregroundStyle(.tertiary)
                                            }
                                        }

                                        Text(L("Backing \(option.pixelWidth) × \(option.pixelHeight) px", "實體像素 \(option.pixelWidth) × \(option.pixelHeight) px"))
                                            .font(.system(size: 10.5))
                                            .foregroundStyle(.secondary)
                                    }

                                    Spacer()

                                    HStack(spacing: 6) {
                                        ForEach(option.modes.prefix(4)) { mode in
                                            let isExactMode = isCurrentOption && abs(mode.refreshRate - display.refreshRate) < 0.6
                                            Button {
                                                _ = displayManager.applyResolutionMode(mode, to: display.id)
                                            } label: {
                                                Text(mode.refreshRateLabel)
                                                    .font(.system(size: 11, weight: isExactMode ? .bold : .medium, design: .rounded))
                                                    .monospacedDigit()
                                                    .padding(.horizontal, 8)
                                                    .padding(.vertical, 4)
                                                    .foregroundStyle(isExactMode ? Color.white : Color.primary)
                                                    .background(
                                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                            .fill(isExactMode ? Color.accentColor : Color.primary.opacity(colorScheme == .dark ? 0.09 : 0.06))
                                                    )
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                                .padding(.horizontal, TrioMetrics.rowPaddingH)
                                .padding(.vertical, 8.5)

                                if idx < visibleOptions.count - 1 {
                                    TrioSettingsDivider(inset: TrioMetrics.rowPaddingH)
                                }
                            }

                            if filteredOptions.count > 16 {
                                TrioSettingsDivider(inset: TrioMetrics.rowPaddingH)
                                HStack {
                                    Spacer()
                                    Button {
                                        showAllResolutions.toggle()
                                    } label: {
                                        Text(showAllResolutions ? L("Show Fewer", "顯示較少") : L("Show All \(filteredOptions.count) Resolutions", "顯示全部 \(filteredOptions.count) 種解析度"))
                                            .font(.system(size: 11.5, weight: .medium))
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                    Spacer()
                                }
                                .padding(.vertical, 8)
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Virtual & Dummy Displays (BetterDisplay / BetterDummy)

    private var virtualDisplaysGroup: some View {
        let externalPhysical = (displayManager.selectedDisplay.flatMap { (!$0.isBuiltIn && !$0.isVirtual) ? $0 : nil })
            ?? displayManager.displays.first(where: { !$0.isBuiltIn && !$0.isVirtual })
        let anyVirtualEnabled = displayManager.virtualPresets.contains(where: \.isEnabled)
        let isExpanded = showVirtualBridge || anyVirtualEnabled

        return TrioSettingsGroup(
            L("Virtual & Dummy Displays (Optional Advanced)", "虛擬與假顯示器（進階選用）"),
            footnote: L("Optional: create virtual macOS screens (60–144 Hz) for headless Macs, streaming PiP, or mirroring onto external monitors.", "選用功能：建立 macOS 虛擬螢幕（60–144 Hz），適用於無螢幕 Mac、直播子母畫面或外接螢幕鏡像。")
        ) {
            VStack(spacing: 0) {
                Button {
                    showVirtualBridge.toggle()
                } label: {
                    HStack(spacing: 12) {
                        TrioSettingsIcon(symbol: "rectangle.dashed", tint: .purple)

                        VStack(alignment: .leading, spacing: 1) {
                            Text(anyVirtualEnabled ? L("Virtual Displays Active", "虛擬顯示器已啟用") : L("Virtual & Dummy Screens", "虛擬與假螢幕"))
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(.primary)
                            Text(L("Show virtual presets & custom HiDPI dummy builder", "顯示虛擬預設與自訂 HiDPI 假螢幕建立工具"))
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                    .padding(.horizontal, TrioMetrics.rowPaddingH)
                    .padding(.vertical, TrioMetrics.rowPaddingV + 1)
                }
                .buttonStyle(.plain)

                if isExpanded {
                    TrioSettingsDivider()

                    ForEach(displayManager.virtualPresets) { preset in
                    HStack(spacing: 12) {
                        TrioSettingsIcon(
                            symbol: preset.isEnabled ? "rectangle.inset.filled" : "rectangle.dashed",
                            tint: preset.isEnabled ? .purple : .secondary
                        )

                        VStack(alignment: .leading, spacing: 1.5) {
                            Text(preset.name)
                                .font(.system(size: 13, weight: .medium))
                            Text("\(preset.resolutionLabel) · \(Int(round(preset.refreshRate))) Hz")
                                .font(.system(size: 11, design: .rounded))
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Menu {
                            ForEach([60.0, 120.0, 144.0], id: \.self) { hz in
                                Button {
                                    displayManager.setVirtualDisplayRefreshRate(hz, for: preset.id)
                                } label: {
                                    HStack {
                                        Text("\(Int(hz)) Hz")
                                        if abs(preset.refreshRate - hz) < 0.6 {
                                            Image(systemName: "checkmark")
                                        }
                                    }
                                }
                            }
                        } label: {
                            Text("\(Int(round(preset.refreshRate))) Hz")
                                .font(.system(size: 10.5, weight: .medium, design: .rounded))
                                .monospacedDigit()
                        }
                        .menuStyle(.borderedButton)
                        .controlSize(.mini)
                        .fixedSize()
                        .help(L("Preferred refresh rate for this virtual display", "此虛擬顯示器的偏好更新率"))

                        if let physical = externalPhysical {
                            let activeVirtualID = displayManager.activeVirtualDisplayID(for: preset.id)
                            let isCurrentlyMirrored = (activeVirtualID != nil && physical.mirrorMasterID == activeVirtualID)
                            Button {
                                if isCurrentlyMirrored {
                                    _ = displayManager.setMirroring(displayID: physical.id, masterID: nil)
                                } else {
                                    _ = displayManager.mirrorPhysicalDisplayToVirtual(
                                        physicalID: physical.id,
                                        virtualPresetID: preset.id
                                    )
                                }
                            } label: {
                                Text(isCurrentlyMirrored ? L("Unmirror", "取消鏡像") : L("HiDPI Mirror \(physical.name)", "HiDPI 鏡像 \(physical.name)"))
                                    .font(.system(size: 10.5, weight: .medium))
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                            .tint(isCurrentlyMirrored ? .purple : nil)
                            .help(isCurrentlyMirrored
                                ? L("Stop mirroring and extend desktop", "停止鏡像並切換為延伸桌面")
                                : L("Mirror external monitor onto this virtual HiDPI screen", "將外接螢幕鏡像至此虛擬 HiDPI 螢幕"))
                        }

                        if !preset.isBuiltin {
                            Button(role: .destructive) {
                                displayManager.deleteCustomVirtualDisplay(preset.id)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }

                        Toggle(
                            "",
                            isOn: Binding<Bool>(
                                get: { preset.isEnabled },
                                set: { _ in _ = displayManager.toggleVirtualDisplay(preset.id) }
                            )
                        )
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .disabled(!displayManager.isVirtualDisplaySupported)
                    }
                    .padding(.horizontal, TrioMetrics.rowPaddingH)
                    .padding(.vertical, TrioMetrics.rowPaddingV)

                    TrioSettingsDivider()
                }

                // Custom Virtual Display Builder
                HStack(spacing: 8) {
                    TextField(L("Custom Name", "自訂名稱"), text: $newVirtualName)
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 160)

                    TextField(L("Width", "寬度"), text: $newVirtualWidthText)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 68)

                    Text("×")
                        .foregroundStyle(.secondary)

                    TextField(L("Height", "高度"), text: $newVirtualHeightText)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 68)

                    Toggle("HiDPI", isOn: $newVirtualHiDPI)
                        .toggleStyle(.checkbox)
                        .font(.system(size: 11.5))

                    Spacer()

                    Button {
                        let w = Int(newVirtualWidthText) ?? 2560
                        let h = Int(newVirtualHeightText) ?? 1440
                        displayManager.addCustomVirtualDisplay(
                            name: newVirtualName,
                            width: w,
                            height: h,
                            hiDPI: newVirtualHiDPI
                        )
                        newVirtualName = ""
                    } label: {
                        Label(L("Add Virtual Screen", "新增虛擬螢幕"), systemImage: "plus")
                            .font(.system(size: 11.5, weight: .semibold))
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .tint(.purple)
                }
                    .padding(.horizontal, TrioMetrics.rowPaddingH)
                    .padding(.vertical, 12)
                }
            }
        }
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
                    Label(L("Displays & Virtual Screens", "顯示器與虛擬螢幕"), systemImage: "display.2")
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

            if let targetDisplay = displayManager.displays.first(where: { !$0.isBuiltIn && !$0.isVirtual })
                ?? displayManager.displays.first(where: { !$0.isVirtual }) {
                let bridgeOpts = targetDisplay.recommendedHiDPIBridgeOptions
                let builtInHiDPIOpts = targetDisplay.resolutionOptions.filter { $0.isHiDPI }

                if !bridgeOpts.isEmpty {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(L("Fast HiDPI Switch · \(targetDisplay.name)", "快速 HiDPI 切換 · \(targetDisplay.name)"))
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Spacer()
                            Button {
                                _ = displayManager.restoreNativeResolution(for: targetDisplay.id)
                            } label: {
                                Text(L("Native", "原生"))
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(!targetDisplay.isUsingHiDPIBridge ? Color.white : Color.secondary)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(
                                        Capsule()
                                            .fill(!targetDisplay.isUsingHiDPIBridge
                                                ? Color.accentColor
                                                : Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.06))
                                    )
                            }
                            .buttonStyle(.plain)
                            .help(L("Switch back to native display mode", "切回原生顯示模式"))
                        }
                        .padding(.horizontal, 4)

                        HStack(spacing: 6) {
                            ForEach(bridgeOpts.prefix(3)) { bridge in
                                let isActive = targetDisplay.isUsingHiDPIBridge
                                    && targetDisplay.bridgedHiDPIWidth == bridge.width
                                    && targetDisplay.bridgedHiDPIHeight == bridge.height
                                Button {
                                    _ = displayManager.setHiDPIBridgeResolution(
                                        width: bridge.width,
                                        height: bridge.height,
                                        for: targetDisplay.id
                                    )
                                } label: {
                                    Text("\(bridge.width)×\(bridge.height)")
                                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                                        .monospacedDigit()
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 5.5)
                                        .foregroundStyle(isActive ? Color.white : Color.primary)
                                        .background(
                                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                .fill(isActive
                                                    ? Color.green
                                                    : Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.055))
                                        )
                                }
                                .buttonStyle(.plain)
                                .help(L("Switch \(targetDisplay.name) to \(bridge.resolutionLabel) HiDPI", "將 \(targetDisplay.name) 切換至 \(bridge.resolutionLabel) HiDPI"))
                            }
                        }
                    }
                    .padding(.top, 2)
                } else if !builtInHiDPIOpts.isEmpty {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(L("Fast HiDPI Switch · \(targetDisplay.name)", "快速 HiDPI 切換 · \(targetDisplay.name)"))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .padding(.horizontal, 4)

                        HStack(spacing: 6) {
                            ForEach(builtInHiDPIOpts.prefix(3)) { opt in
                                let isActive = (opt.logicalWidth == targetDisplay.logicalWidth
                                    && opt.logicalHeight == targetDisplay.logicalHeight
                                    && opt.isHiDPI == targetDisplay.isHiDPI)
                                Button {
                                    _ = displayManager.setResolutionOption(opt, for: targetDisplay.id)
                                } label: {
                                    Text("\(opt.logicalWidth)×\(opt.logicalHeight)")
                                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                                        .monospacedDigit()
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 5.5)
                                        .foregroundStyle(isActive ? Color.white : Color.primary)
                                        .background(
                                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                .fill(isActive
                                                    ? Color.green
                                                    : Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.055))
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(.top, 2)
                }
            }
        }
    }

    private func compactDisplayCard(_ display: ManagedDisplayInfo) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 7) {
                Image(systemName: display.isVirtual ? "rectangle.dashed" : (display.isBuiltIn ? "laptopcomputer" : "display"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(display.isVirtual ? .purple : (display.isBuiltIn ? .blue : .teal))

                VStack(alignment: .leading, spacing: 0.5) {
                    Text(display.name)
                        .font(.system(size: 12, weight: .semibold))
                        .lineLimit(1)
                    Text("\(display.activeResolutionSummary)\(display.effectiveIsHiDPI ? " · HiDPI" : "")")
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

                let hiDPIBridgeOptions = display.recommendedHiDPIBridgeOptions
                if !display.resolutionOptions.isEmpty || !hiDPIBridgeOptions.isEmpty {
                    let refreshModes = displayManager.availableRefreshModes(for: display)
                    Menu {
                        if !hiDPIBridgeOptions.isEmpty {
                            Section(L("High-Res HiDPI (Retina)", "高解析度 HiDPI（Retina）")) {
                                ForEach(hiDPIBridgeOptions) { bridge in
                                    let isCurrentBridge = display.isUsingHiDPIBridge
                                        && display.bridgedHiDPIWidth == bridge.width
                                        && display.bridgedHiDPIHeight == bridge.height
                                    Button {
                                        _ = displayManager.setHiDPIBridgeResolution(
                                            width: bridge.width,
                                            height: bridge.height,
                                            for: display.id
                                        )
                                    } label: {
                                        HStack {
                                            Text("\(bridge.resolutionLabel) (HiDPI)")
                                            if isCurrentBridge {
                                                Image(systemName: "checkmark")
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        if !display.resolutionOptions.isEmpty {
                            Section(hiDPIBridgeOptions.isEmpty ? L("Resolutions", "解析度") : L("Native", "原生")) {
                                ForEach(display.resolutionOptions) { opt in
                                    Button {
                                        _ = displayManager.setResolutionOption(opt, for: display.id)
                                    } label: {
                                        HStack {
                                            Text("\(opt.resolutionLabel)\(opt.isHiDPI ? " (HiDPI)" : "")")
                                            if !display.isUsingHiDPIBridge
                                                && opt.logicalWidth == display.logicalWidth
                                                && opt.logicalHeight == display.logicalHeight
                                                && opt.isHiDPI == display.isHiDPI {
                                                Image(systemName: "checkmark")
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    } label: {
                        Text("\(display.effectiveLogicalWidth)×\(display.effectiveLogicalHeight)")
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(display.isUsingHiDPIBridge ? .green : .secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2.5)
                            .background(
                                Capsule()
                                    .fill(
                                        display.isUsingHiDPIBridge
                                            ? Color.green.opacity(0.16)
                                            : Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.06)
                                    )
                            )
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help(L("Choose resolution (keeps current refresh rate)", "選擇解析度（維持目前更新率）"))

                    if refreshModes.count > 1 {
                        Menu {
                            ForEach(refreshModes) { mode in
                                Button {
                                    _ = displayManager.setRefreshRate(mode.refreshRate, for: display.id)
                                } label: {
                                    HStack {
                                        Text(mode.refreshRateLabel)
                                        if abs(mode.refreshRate - display.effectiveRefreshRate) < 0.6 {
                                            Image(systemName: "checkmark")
                                        }
                                    }
                                }
                            }
                        } label: {
                            Text("\(Int(round(display.effectiveRefreshRate)))Hz")
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2.5)
                                .background(
                                    Capsule()
                                        .fill(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.06))
                                )
                        }
                        .menuStyle(.borderlessButton)
                        .menuIndicator(.hidden)
                        .fixedSize()
                        .help(L("Choose refresh rate (keeps current resolution)", "選擇更新率（維持目前解析度）"))
                    }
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
