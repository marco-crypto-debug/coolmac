import AppKit
import SwiftUI

public struct TrackpadDashboardView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Bindable public var viewModel: FanViewModel
    @Bindable public var trackpadManager: TrackpadGestureManager

    public init(viewModel: FanViewModel, trackpadManager: TrackpadGestureManager) {
        self.viewModel = viewModel
        self.trackpadManager = trackpadManager
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TrioMetrics.groupSpacing) {
                headerRow

                accessibilityBanner

                interactiveTrackpadCard
                edgeControlsGroup
                cornerShortcutsGroup
                ergonomicsGroup
            }
            .padding(.horizontal, TrioMetrics.pageMargin)
            .padding(.top, 26)
            .padding(.bottom, 28)
        }
        .onAppear {
            trackpadManager.refreshAccessibilityStatus()
        }
    }

    private var headerRow: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(L("Trackpad Edges", "觸控板邊緣"))
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(.primary)

                    statusPill
                }

                Text(L("Slide along trackpad edges for volume, brightness, keyboard light, media, and corner double-tap shortcuts", "沿著觸控板邊緣滑動控制音量、亮度、鍵盤背光與媒體，並支援角落雙擊捷徑"))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            HStack(spacing: 8) {
                Text(trackpadManager.settings.isEnabled ? L("Enabled", "已啟用") : L("Disabled", "已停用"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(trackpadManager.settings.isEnabled ? .teal : .secondary)

                Toggle("", isOn: $trackpadManager.settings.isEnabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
            }
        }
    }

    private var statusPill: some View {
        let isLive = trackpadManager.settings.isEnabled && trackpadManager.isMonitoringActive
        let label: String = {
            if trackpadManager.connectedTrackpadCount == 0 {
                return L("No Trackpad", "未偵測到觸控板")
            }
            if isLive {
                return trackpadManager.connectedTrackpadCount == 1
                    ? L("Live · 1 Trackpad", "運行中 · 1 部觸控板")
                    : L("Live · \(trackpadManager.connectedTrackpadCount) Trackpads", "運行中 · \(trackpadManager.connectedTrackpadCount) 部觸控板")
            }
            return L(
                "\(trackpadManager.connectedTrackpadCount) Trackpad\(trackpadManager.connectedTrackpadCount == 1 ? "" : "s") Ready",
                "\(trackpadManager.connectedTrackpadCount) 部觸控板已就緒"
            )
        }()

        return HStack(spacing: 5) {
            Circle()
                .fill(isLive ? Color.teal : Color.secondary.opacity(0.6))
                .frame(width: 6.5, height: 6.5)
            Text(label)
                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                .foregroundStyle(isLive ? .teal : .secondary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background(
            (isLive ? Color.teal : Color.primary).opacity(isLive ? 0.14 : 0.06),
            in: Capsule()
        )
    }

    private var accessibilityBanner: some View {
        let isGranted = trackpadManager.isAccessibilityTrusted
        let tint: Color = isGranted ? .green : .orange

        return HStack(spacing: 12) {
            TrioSettingsIcon(symbol: isGranted ? "checkmark.shield.fill" : "hand.raised.fill", tint: tint)

            VStack(alignment: .leading, spacing: 2) {
                Text(isGranted ? L("Accessibility Permission Granted", "已授予輔助使用權限") : L("Accessibility Access Needed for System Controls", "需要輔助使用權限以進行系統控制"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                Text(
                    isGranted
                        ? L("CoolMac is authorized to freeze the pointer during edge slides and post native macOS volume, brightness, and media HUD controls.", "CoolMac 已獲授權，可在邊緣滑動時鎖定指標並觸發原生 macOS 音量、亮度與媒體 HUD 控制。")
                        : L("Grant Accessibility permission so CoolMac can post volume, brightness, media, and shortcut events.", "請授予輔助使用權限，讓 CoolMac 可發送音量、亮度、媒體與捷徑事件。")
                )
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 10)

            if isGranted {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 11, weight: .semibold))
                    Text(L("Granted", "已授權"))
                        .font(.system(size: 11.5, weight: .semibold))
                }
                .foregroundStyle(.green)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color.green.opacity(colorScheme == .dark ? 0.20 : 0.14), in: Capsule())
            } else {
                Button {
                    trackpadManager.requestAccessibilityPermission()
                } label: {
                    Label(L("Grant Access", "授予權限"), systemImage: "lock.open.fill")
                        .font(.system(size: 11.5, weight: .semibold))
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
                .controlSize(.small)
            }
        }
        .padding(.horizontal, TrioMetrics.rowPaddingH)
        .padding(.vertical, 11)
        .background(
            tint.opacity(colorScheme == .dark ? 0.14 : 0.10),
            in: RoundedRectangle(cornerRadius: TrioMetrics.cardCorner, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: TrioMetrics.cardCorner, style: .continuous)
                .strokeBorder(tint.opacity(0.32), lineWidth: 1)
        )
    }

    // MARK: - Interactive Trackpad Surface Diagram

    private var interactiveTrackpadCard: some View {
        TrioSettingsGroup(
            L("Interactive Trackpad Map", "互動觸控板示意圖"),
            footnote: L("Click any edge or corner below to test its action. Active gestures highlight live on the pad.", "點擊下方任何邊緣或角落即可測試對應動作，觸發手勢時會即時高亮顯示。")
        ) {
            VStack(spacing: 12) {
                trackpadSurfaceDiagram
                    .frame(maxWidth: .infinity)
                    .padding(.top, 14)
                    .padding(.horizontal, 18)

                HStack(spacing: 10) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.teal)
                    Text(trackpadManager.lastTriggeredSummary ?? L("Slide an edge or click a zone above to test", "滑動邊緣或點擊上方區域進行測試"))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(trackpadManager.lastTriggeredSummary == nil ? .secondary : .primary)
                    Spacer()
                    if trackpadManager.settings.swapSides {
                        Text(L("Sides Swapped", "左右已互換"))
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundStyle(.teal)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Color.teal.opacity(0.14), in: Capsule())
                    }
                }
                .padding(.horizontal, TrioMetrics.rowPaddingH)
                .padding(.bottom, 12)
            }
        }
    }

    private var trackpadSurfaceDiagram: some View {
        let settings = trackpadManager.settings
        let leftIsVolume = settings.swapSides
        let leftEnabled = leftIsVolume ? settings.volumeEdgeEnabled : settings.brightnessEdgeEnabled
        let rightEnabled = leftIsVolume ? settings.brightnessEdgeEnabled : settings.volumeEdgeEnabled
        let leftTitle = leftIsVolume ? L("Volume", "音量") : L("Brightness", "亮度")
        let leftSymbol = leftIsVolume ? "speaker.wave.2.fill" : "sun.max.fill"
        let leftTint: Color = leftIsVolume ? .teal : .orange
        let rightTitle = leftIsVolume ? L("Brightness", "亮度") : L("Volume", "音量")
        let rightSymbol = leftIsVolume ? "sun.max.fill" : "speaker.wave.2.fill"
        let rightTint: Color = leftIsVolume ? .orange : .teal

        return ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: colorScheme == .dark
                            ? [Color(white: 0.16), Color(white: 0.12)]
                            : [Color(white: 0.94), Color(white: 0.89)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.18 : 0.14), lineWidth: 1.5)
                )

            VStack(spacing: 0) {
                // Top row: Top-Left Corner, Top Edge, Top-Right Corner
                HStack(spacing: 8) {
                    cornerZoneButton(.topLeft, alignment: .topLeading)
                    edgeZoneButton(
                        edge: .top,
                        title: L("Keyboard Light", "鍵盤背光"),
                        symbol: "light.max",
                        tint: .indigo,
                        enabled: settings.keyboardLightEdgeEnabled,
                        action: .keyboardLightStep(delta: 1, fine: settings.preciseSliding)
                    )
                    cornerZoneButton(.topRight, alignment: .topTrailing)
                }

                Spacer(minLength: 8)

                // Middle row: Left Edge, Center Surface, Right Edge
                HStack(spacing: 10) {
                    verticalEdgeZoneButton(
                        edge: .left,
                        title: leftTitle,
                        symbol: leftSymbol,
                        tint: leftTint,
                        enabled: leftEnabled,
                        action: leftIsVolume
                            ? .volumeStep(delta: 1, fine: settings.preciseSliding)
                            : .brightnessStep(delta: 1, fine: settings.preciseSliding)
                    )

                    VStack(spacing: 4) {
                        Image(systemName: "hand.draw.fill")
                            .font(.system(size: 20, weight: .medium))
                            .foregroundStyle(.secondary.opacity(0.65))
                        Text(L("Normal Trackpad Area", "一般觸控板區域"))
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Text(L("Multi-finger & center gestures pass through untouched", "多指與中央區域手勢不受影響"))
                            .font(.system(size: 10))
                            .foregroundStyle(.tertiary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    verticalEdgeZoneButton(
                        edge: .right,
                        title: rightTitle,
                        symbol: rightSymbol,
                        tint: rightTint,
                        enabled: rightEnabled,
                        action: leftIsVolume
                            ? .brightnessStep(delta: 1, fine: settings.preciseSliding)
                            : .volumeStep(delta: 1, fine: settings.preciseSliding)
                    )
                }

                Spacer(minLength: 8)

                // Bottom row: Bottom-Left Corner, Bottom Media Strip, Bottom-Right Corner
                HStack(spacing: 8) {
                    let isScrub = settings.bottomEdgeMode == .mediaScrub
                    let bottomTitle: String = isScrub
                        ? (settings.bottomDoubleTapPlayPause ? L("Scrub Playback · Double-Tap Play", "拖動進度 · 雙擊播放") : L("Scrub Playback", "拖動播放進度"))
                        : (settings.bottomDoubleTapPlayPause ? L("Media · Double-Tap Play", "媒體 · 雙擊播放") : L("Media Strip", "媒體控制條"))
                    let bottomSymbol = isScrub ? "goforward.5" : "playpause.fill"
                    let bottomAction: TrackpadGestureAction = isScrub
                        ? .mediaScrub(fractionDelta: 0.02, fallbackSeconds: 3.6, fine: settings.preciseSliding, haptic: true)
                        : .nextTrack

                    cornerZoneButton(.bottomLeft, alignment: .bottomLeading)
                    edgeZoneButton(
                        edge: .bottom,
                        title: bottomTitle,
                        symbol: bottomSymbol,
                        tint: .pink,
                        enabled: settings.mediaStripEnabled || settings.bottomDoubleTapPlayPause,
                        action: bottomAction
                    )
                    cornerZoneButton(.bottomRight, alignment: .bottomTrailing)
                }
            }
            .padding(10)
        }
        .frame(maxWidth: 540)
        .frame(height: 228)
    }

    private func edgeZoneButton(
        edge: TrackpadEdge,
        title: String,
        symbol: String,
        tint: Color,
        enabled: Bool,
        action: TrackpadGestureAction
    ) -> some View {
        let isHighlighted = (trackpadManager.activeEdgeHighlight == edge)
        return Button {
            trackpadManager.triggerTestAction(action)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 10.5, weight: .semibold))
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(isHighlighted ? .white : (enabled ? tint : .secondary))
            .frame(maxWidth: .infinity)
            .frame(height: 32)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(isHighlighted ? tint : (enabled ? tint.opacity(colorScheme == .dark ? 0.20 : 0.14) : Color.primary.opacity(0.05)))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(enabled ? tint.opacity(isHighlighted ? 0.9 : 0.42) : Color.primary.opacity(0.08), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1.0 : 0.55)
        .help(L("Test \(title)", "測試\(title)"))
    }

    private func verticalEdgeZoneButton(
        edge: TrackpadEdge,
        title: String,
        symbol: String,
        tint: Color,
        enabled: Bool,
        action: TrackpadGestureAction
    ) -> some View {
        let isHighlighted = (trackpadManager.activeEdgeHighlight == edge)
        return Button {
            trackpadManager.triggerTestAction(action)
        } label: {
            VStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .semibold))
                Text(title)
                    .font(.system(size: 10.5, weight: .semibold))
                    .lineLimit(1)
                Text(trackpadManager.settings.activeArea.title)
                    .font(.system(size: 9, weight: .medium))
                    .opacity(0.8)
                    .lineLimit(1)
            }
            .foregroundStyle(isHighlighted ? .white : (enabled ? tint : .secondary))
            .frame(width: 82)
            .frame(maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isHighlighted ? tint : (enabled ? tint.opacity(colorScheme == .dark ? 0.20 : 0.14) : Color.primary.opacity(0.05)))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(enabled ? tint.opacity(isHighlighted ? 0.9 : 0.42) : Color.primary.opacity(0.08), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1.0 : 0.55)
        .help(L("Test \(title)", "測試\(title)"))
    }

    private func cornerZoneButton(_ corner: TrackpadCorner, alignment: Alignment) -> some View {
        let action = trackpadManager.settings.action(for: corner)
        let isConfigured = (action != .none)
        let isHighlighted = (trackpadManager.activeCornerHighlight == corner)

        return Button {
            if isConfigured {
                trackpadManager.triggerTestAction(.cornerAction(corner, action))
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: action.symbolName)
                    .font(.system(size: 10, weight: .semibold))
                Text(action.title)
                    .font(.system(size: 10, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(isHighlighted ? .white : (isConfigured ? .primary : .secondary))
            .padding(.horizontal, 8)
            .frame(width: 112, height: 32, alignment: alignment)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(isHighlighted ? Color.accentColor : Color.primary.opacity(isConfigured ? (colorScheme == .dark ? 0.14 : 0.08) : 0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(isHighlighted ? Color.accentColor : Color.primary.opacity(isConfigured ? 0.18 : 0.08), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(!isConfigured)
        .help(isConfigured ? L("Test \(corner.title): \(action.title)", "測試\(corner.title)：\(action.title)") : L("\(corner.title) corner is off", "\(corner.title)捷徑已關閉"))
    }

    // MARK: - Edge Controls Group

    private var edgeControlsGroup: some View {
        let swap = trackpadManager.settings.swapSides
        return TrioSettingsGroup(
            L("Edge Slide Controls", "邊緣滑動控制"),
            footnote: L("Slide a single finger along any enabled trackpad edge. Multi-finger gestures are automatically ignored.", "沿任一已啟用的觸控板邊緣單指滑動；多指手勢會自動忽略。")
        ) {
            VStack(spacing: 0) {
                TrioSettingsToggleRow(
                    symbol: "speaker.wave.2.fill",
                    tint: .teal,
                    title: swap ? L("Volume Edge (Left)", "音量邊緣（左側）") : L("Volume Edge (Right)", "音量邊緣（右側）"),
                    subtitle: swap
                        ? L("Slide up or down along the left edge to adjust system volume", "沿左邊緣上下滑動以調整系統音量")
                        : L("Slide up or down along the right edge to adjust system volume", "沿右邊緣上下滑動以調整系統音量"),
                    isOn: $trackpadManager.settings.volumeEdgeEnabled
                )
                TrioSettingsDivider()

                TrioSettingsToggleRow(
                    symbol: "sun.max.fill",
                    tint: .orange,
                    title: swap ? L("Brightness Edge (Right)", "亮度邊緣（右側）") : L("Brightness Edge (Left)", "亮度邊緣（左側）"),
                    subtitle: swap
                        ? L("Slide up or down along the right edge to adjust display brightness", "沿右邊緣上下滑動以調整螢幕亮度")
                        : L("Slide up or down along the left edge to adjust display brightness", "沿左邊緣上下滑動以調整螢幕亮度"),
                    isOn: $trackpadManager.settings.brightnessEdgeEnabled
                )
                TrioSettingsDivider()

                TrioSettingsToggleRow(
                    symbol: "light.max",
                    tint: .indigo,
                    title: L("Keyboard Backlight (Top Edge)", "鍵盤背光（頂部邊緣）"),
                    subtitle: L("Slide left or right along the top edge to adjust keyboard illumination", "沿頂部邊緣左右滑動以調整鍵盤背光"),
                    isOn: $trackpadManager.settings.keyboardLightEdgeEnabled
                )
                TrioSettingsDivider()

                TrioSettingsToggleRow(
                    symbol: "forward.end.fill",
                    tint: .pink,
                    title: L("Media Strip (Bottom Edge)", "媒體控制條（底部邊緣）"),
                    subtitle: trackpadManager.settings.bottomEdgeMode == .mediaScrub
                        ? L("Slide right or left along the bottom edge to scrub video and music playback time", "沿底部邊緣左右滑動以拖動影片與音樂播放進度")
                        : L("Swipe right for next track or left for previous track along the bottom edge", "沿底部邊緣右滑下一首、左滑上一首"),
                    isOn: $trackpadManager.settings.mediaStripEnabled
                )
                TrioSettingsDivider()

                TrioSettingsRow(
                    title: L("Bottom Edge Action", "底部邊緣拖動功能"),
                    subtitle: L("Choose whether sliding along the bottom edge scrubs video/music playback time or skips tracks", "選擇沿底部邊緣拖動時調整影片／音樂播放時間點，或切換上一首／下一首"),
                    leading: { TrioSettingsIcon(symbol: "goforward.5", tint: .pink) },
                    trailing: {
                        Picker("", selection: $trackpadManager.settings.bottomEdgeMode) {
                            ForEach(TrackpadBottomEdgeMode.allCases) { mode in
                                Text(mode.title).tag(mode)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .frame(width: TrioMetrics.menuPickerWidth)
                    }
                )
                .disabled(!trackpadManager.settings.mediaStripEnabled)
                .opacity(trackpadManager.settings.mediaStripEnabled ? 1.0 : 0.55)
                TrioSettingsDivider()

                TrioSettingsToggleRow(
                    symbol: "playpause.fill",
                    tint: .purple,
                    title: L("Bottom Double-Tap Play / Pause", "底部雙擊播放／暫停"),
                    subtitle: L("Double-tap along the bottom edge to toggle media playback", "在底部邊緣雙擊以切換媒體播放狀態"),
                    isOn: $trackpadManager.settings.bottomDoubleTapPlayPause
                )
                TrioSettingsDivider()

                TrioSettingsToggleRow(
                    symbol: "arrow.left.arrow.right",
                    tint: .blue,
                    title: L("Swap Left & Right Sides", "交換左右兩側"),
                    subtitle: L("Place volume on the left edge and display brightness on the right edge", "將音量移至左邊緣、螢幕亮度移至右邊緣"),
                    isOn: $trackpadManager.settings.swapSides
                )
            }
        }
    }

    // MARK: - Corner Double-Tap Shortcuts

    private var cornerShortcutsGroup: some View {
        TrioSettingsGroup(
            L("Corner Double-Tap Shortcuts", "角落雙擊捷徑"),
            footnote: L("Quickly double-tap any corner of the trackpad to trigger a system shortcut. Dragging out of a corner still slides the adjacent edge.", "快速雙擊觸控板任一角落即可觸發系統捷徑；從角落拖曳仍會觸發相鄰邊緣滑動。")
        ) {
            VStack(spacing: 0) {
                cornerActionRow(
                    corner: .topLeft,
                    symbol: "arrow.up.left.square.fill",
                    tint: .blue,
                    selection: $trackpadManager.settings.topLeftAction
                )
                TrioSettingsDivider()
                cornerActionRow(
                    corner: .topRight,
                    symbol: "arrow.up.right.square.fill",
                    tint: .teal,
                    selection: $trackpadManager.settings.topRightAction
                )
                TrioSettingsDivider()
                cornerActionRow(
                    corner: .bottomLeft,
                    symbol: "arrow.down.left.square.fill",
                    tint: .orange,
                    selection: $trackpadManager.settings.bottomLeftAction
                )
                TrioSettingsDivider()
                cornerActionRow(
                    corner: .bottomRight,
                    symbol: "arrow.down.right.square.fill",
                    tint: .purple,
                    selection: $trackpadManager.settings.bottomRightAction
                )
            }
        }
    }

    private func cornerActionRow(
        corner: TrackpadCorner,
        symbol: String,
        tint: Color,
        selection: Binding<TrackpadCornerAction>
    ) -> some View {
        TrioSettingsRow(
            title: L("\(corner.title) Corner", "\(corner.title)"),
            subtitle: selection.wrappedValue == .none ? L("Disabled", "已停用") : L("Double-tap triggers \(selection.wrappedValue.title)", "雙擊觸發\(selection.wrappedValue.title)"),
            leading: { TrioSettingsIcon(symbol: symbol, tint: tint) },
            trailing: {
                Picker("", selection: selection) {
                    ForEach(TrackpadCornerAction.allCases) { action in
                        Label(action.title, systemImage: action.symbolName)
                            .tag(action)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(width: TrioMetrics.menuPickerWidth)
            }
        )
    }

    // MARK: - Feel & Ergonomics

    private var ergonomicsGroup: some View {
        TrioSettingsGroup(
            L("Feel & Ergonomics", "手感與人體工學"),
            footnote: L("Hold Shift + Option while sliding for quarter-step fine control at any time.", "滑動時按住 Shift + Option 可隨時進行 1/4 格精細微調。")
        ) {
            VStack(spacing: 0) {
                TrioSettingsRow(
                    title: L("Haptic Feedback", "觸覺回饋"),
                    subtitle: L("Tactile Force Touch click on each gesture step", "每個手勢刻度提供 Force Touch 震動回饋"),
                    leading: { TrioSettingsIcon(symbol: "waveform.path", tint: .teal) },
                    trailing: {
                        Picker("", selection: $trackpadManager.settings.hapticStrength) {
                            ForEach(TrackpadHapticStrength.allCases) { strength in
                                Text(strength.title).tag(strength)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .frame(width: TrioMetrics.menuPickerWidth)
                    }
                )
                TrioSettingsDivider()

                TrioSettingsToggleRow(
                    symbol: "slider.horizontal.3",
                    tint: .blue,
                    title: L("Precise Sliding (Quarter Steps)", "精細滑動（1/4 格步進）"),
                    subtitle: L("Always emit fine Shift + Option steps for smoother volume and brightness control", "固定使用 Shift + Option 精細刻度，提供更平順的音量與亮度控制"),
                    isOn: $trackpadManager.settings.preciseSliding
                )
                TrioSettingsDivider()

                TrioSettingsToggleRow(
                    symbol: "cursorarrow.motionlines",
                    tint: .purple,
                    title: L("Pointer Hold While Sliding", "滑動時鎖定指標"),
                    subtitle: L("Freeze cursor movement during active edge slides and release immediately on lift", "邊緣滑動時暫時固定游標，手指離開後立即釋放"),
                    isOn: $trackpadManager.settings.pointerHold
                )
                TrioSettingsDivider()

                TrioSettingsRow(
                    title: L("Side Edge Active Area", "側邊感應高度"),
                    subtitle: L("Limit left and right edge zones to the lower portion of the trackpad", "將左右邊緣感應區域限制在觸控板下半部"),
                    leading: { TrioSettingsIcon(symbol: "rectangle.bottomhalf.inset.filled", tint: .indigo) },
                    trailing: {
                        Picker("", selection: $trackpadManager.settings.activeArea) {
                            ForEach(TrackpadActiveArea.allCases) { area in
                                Text(area.title).tag(area)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .frame(width: TrioMetrics.menuPickerWidth)
                    }
                )
                TrioSettingsDivider()

                TrioSettingsRow(
                    title: L("Require Modifier Key", "需要搭配修飾鍵"),
                    subtitle: L("Only trigger edge slides while holding a chosen modifier key", "僅在按住指定修飾鍵時才觸發邊緣滑動"),
                    leading: { TrioSettingsIcon(symbol: "keyboard.fill", tint: .orange) },
                    trailing: {
                        Picker("", selection: $trackpadManager.settings.requireModifier) {
                            ForEach(TrackpadRequiredModifier.allCases) { modifier in
                                Text(modifier.title).tag(modifier)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .frame(width: TrioMetrics.menuPickerWidth)
                    }
                )
                TrioSettingsDivider()

                sliderRow(
                    symbol: "arrow.left.and.right.square.fill",
                    tint: .teal,
                    title: L("Edge Zone Width", "邊緣感應寬度"),
                    subtitle: L("How wide each edge strip extends inward from the trackpad border", "設定邊緣感應區域從觸控板邊界向內延伸的寬度"),
                    valueText: "\(Int(round(trackpadManager.settings.edgeWidth * 100)))%",
                    value: $trackpadManager.settings.edgeWidth,
                    range: 0.04...0.24,
                    sliderSymbol: "arrow.left.and.right"
                )
                TrioSettingsDivider()

                sliderRow(
                    symbol: "gauge.with.dots.needle.67percent",
                    tint: .blue,
                    title: L("Slide Sensitivity", "滑動靈敏度"),
                    subtitle: L("Higher sensitivity triggers steps with shorter finger travel", "靈敏度越高，手指滑動越短距離即可觸發刻度"),
                    valueText: String(format: "%.2f×", trackpadManager.settings.sensitivity),
                    value: $trackpadManager.settings.sensitivity,
                    range: 0.5...2.0,
                    sliderSymbol: "gauge.medium"
                )
            }
        }
    }

    private func sliderRow(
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
}

// MARK: - Compact Menu Bar Popover Page

public struct PopoverTrackpadPage: View {
    @Environment(\.colorScheme) private var colorScheme
    @Bindable public var trackpadManager: TrackpadGestureManager
    public var onBack: () -> Void
    public var onOpenTrackpadDashboard: () -> Void

    public init(
        trackpadManager: TrackpadGestureManager,
        onBack: @escaping () -> Void,
        onOpenTrackpadDashboard: @escaping () -> Void
    ) {
        self.trackpadManager = trackpadManager
        self.onBack = onBack
        self.onOpenTrackpadDashboard = onOpenTrackpadDashboard
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            NavigationBackRow(
                title: L("Trackpad Edges", "觸控板邊緣"),
                onBack: onBack,
                trailing: {
                    Toggle("", isOn: $trackpadManager.settings.isEnabled)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                }
            )

            HStack(spacing: 8) {
                Image(systemName: trackpadManager.isAccessibilityTrusted ? "checkmark.shield.fill" : "hand.raised.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(trackpadManager.isAccessibilityTrusted ? .green : .orange)
                Text(trackpadManager.isAccessibilityTrusted ? L("Accessibility permission granted", "已授予輔助使用權限") : L("Accessibility permission required", "需要輔助使用權限"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.primary)
                Spacer()
                if trackpadManager.isAccessibilityTrusted {
                    Text(L("Granted", "已授權"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.green)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Color.green.opacity(colorScheme == .dark ? 0.22 : 0.14), in: Capsule())
                } else {
                    Button(L("Grant", "授權")) {
                        trackpadManager.requestAccessibilityPermission()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                    .controlSize(.mini)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill((trackpadManager.isAccessibilityTrusted ? Color.green : Color.orange).opacity(colorScheme == .dark ? 0.16 : 0.12))
            )

            VStack(spacing: 0) {
                compactToggleRow(
                    symbol: "speaker.wave.2.fill",
                    tint: .teal,
                    title: trackpadManager.settings.swapSides ? L("Volume (Left)", "音量（左側）") : L("Volume (Right)", "音量（右側）"),
                    isOn: $trackpadManager.settings.volumeEdgeEnabled
                )
                Divider().opacity(0.35).padding(.leading, 34)
                compactToggleRow(
                    symbol: "sun.max.fill",
                    tint: .orange,
                    title: trackpadManager.settings.swapSides ? L("Brightness (Right)", "亮度（右側）") : L("Brightness (Left)", "亮度（左側）"),
                    isOn: $trackpadManager.settings.brightnessEdgeEnabled
                )
                Divider().opacity(0.35).padding(.leading, 34)
                compactToggleRow(
                    symbol: "light.max",
                    tint: .indigo,
                    title: L("Keyboard Light (Top)", "鍵盤背光（頂部）"),
                    isOn: $trackpadManager.settings.keyboardLightEdgeEnabled
                )
                Divider().opacity(0.35).padding(.leading, 34)
                compactToggleRow(
                    symbol: "forward.end.fill",
                    tint: .pink,
                    title: L("Media Strip (Bottom)", "媒體控制條（底部）"),
                    isOn: $trackpadManager.settings.mediaStripEnabled
                )
                Divider().opacity(0.35).padding(.leading, 34)
                HStack(spacing: 8) {
                    Image(systemName: "goforward.5")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.pink)
                        .frame(width: 18)
                    Text(L("Bottom Drag", "底部拖動"))
                        .font(.system(size: 11.5, weight: .medium))
                    Spacer()
                    Picker("", selection: $trackpadManager.settings.bottomEdgeMode) {
                        ForEach(TrackpadBottomEdgeMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .controlSize(.small)
                    .frame(width: 126)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .disabled(!trackpadManager.settings.mediaStripEnabled)
                .opacity(trackpadManager.settings.mediaStripEnabled ? 1.0 : 0.55)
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

            VStack(spacing: 0) {
                compactToggleRow(
                    symbol: "arrow.left.arrow.right",
                    tint: .blue,
                    title: L("Swap Left & Right Sides", "交換左右兩側"),
                    isOn: $trackpadManager.settings.swapSides
                )
                Divider().opacity(0.35).padding(.leading, 34)
                HStack(spacing: 8) {
                    Image(systemName: "waveform.path")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.teal)
                        .frame(width: 18)
                    Text(L("Haptics", "觸覺回饋"))
                        .font(.system(size: 11.5, weight: .medium))
                    Spacer()
                    Picker("", selection: $trackpadManager.settings.hapticStrength) {
                        ForEach(TrackpadHapticStrength.allCases) { strength in
                            Text(strength.title).tag(strength)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .controlSize(.small)
                    .frame(width: 96)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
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
                    onOpenTrackpadDashboard()
                } label: {
                    Label(L("Trackpad & Corner Settings", "觸控板與角落設定"), systemImage: "hand.draw.fill")
                        .font(.system(size: 11.5, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Spacer()
            }
        }
        .onAppear {
            trackpadManager.refreshAccessibilityStatus()
        }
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
