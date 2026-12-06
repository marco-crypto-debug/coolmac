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
                    Text("Trackpad Edges")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(.primary)

                    statusPill
                }

                Text("Slide along trackpad edges for volume, brightness, keyboard light, media, and corner double-tap shortcuts")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            HStack(spacing: 8) {
                Text(trackpadManager.settings.isEnabled ? "Enabled" : "Disabled")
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
                return "No Trackpad"
            }
            if isLive {
                return trackpadManager.connectedTrackpadCount == 1
                    ? "Live · 1 Trackpad"
                    : "Live · \(trackpadManager.connectedTrackpadCount) Trackpads"
            }
            return "\(trackpadManager.connectedTrackpadCount) Trackpad\(trackpadManager.connectedTrackpadCount == 1 ? "" : "s") Ready"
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
                Text(isGranted ? "Accessibility Permission Granted" : "Accessibility Access Needed for System Controls")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                Text(
                    isGranted
                        ? "CoolMac is authorized to freeze the pointer during edge slides and post native macOS volume, brightness, and media HUD controls."
                        : "Grant Accessibility permission so CoolMac can post volume, brightness, media, and shortcut events."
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
                    Text("Granted")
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
                    Label("Grant Access", systemImage: "lock.open.fill")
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
            "Interactive Trackpad Map",
            footnote: "Click any edge or corner below to test its action. Active gestures highlight live on the pad."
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
                    Text(trackpadManager.lastTriggeredSummary ?? "Slide an edge or click a zone above to test")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(trackpadManager.lastTriggeredSummary == nil ? .secondary : .primary)
                    Spacer()
                    if trackpadManager.settings.swapSides {
                        Text("Sides Swapped")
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
        let leftTitle = leftIsVolume ? "Volume" : "Brightness"
        let leftSymbol = leftIsVolume ? "speaker.wave.2.fill" : "sun.max.fill"
        let leftTint: Color = leftIsVolume ? .teal : .orange
        let rightTitle = leftIsVolume ? "Brightness" : "Volume"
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
                        title: "Keyboard Light",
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
                        Text("Normal Trackpad Area")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Text("Multi-finger & center gestures pass through untouched")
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
                    cornerZoneButton(.bottomLeft, alignment: .bottomLeading)
                    edgeZoneButton(
                        edge: .bottom,
                        title: settings.bottomDoubleTapPlayPause ? "Media · Double-Tap Play" : "Media Strip",
                        symbol: "playpause.fill",
                        tint: .pink,
                        enabled: settings.mediaStripEnabled || settings.bottomDoubleTapPlayPause,
                        action: .nextTrack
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
        .help("Test \(title)")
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
        .help("Test \(title)")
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
        .help(isConfigured ? "Test \(corner.title): \(action.title)" : "\(corner.title) corner is off")
    }

    // MARK: - Edge Controls Group

    private var edgeControlsGroup: some View {
        let swap = trackpadManager.settings.swapSides
        return TrioSettingsGroup(
            "Edge Slide Controls",
            footnote: "Slide a single finger along any enabled trackpad edge. Multi-finger gestures are automatically ignored."
        ) {
            VStack(spacing: 0) {
                TrioSettingsToggleRow(
                    symbol: "speaker.wave.2.fill",
                    tint: .teal,
                    title: "Volume Edge (\(swap ? "Left" : "Right"))",
                    subtitle: "Slide up or down along the \(swap ? "left" : "right") edge to adjust system volume",
                    isOn: $trackpadManager.settings.volumeEdgeEnabled
                )
                TrioSettingsDivider()

                TrioSettingsToggleRow(
                    symbol: "sun.max.fill",
                    tint: .orange,
                    title: "Brightness Edge (\(swap ? "Right" : "Left"))",
                    subtitle: "Slide up or down along the \(swap ? "right" : "left") edge to adjust display brightness",
                    isOn: $trackpadManager.settings.brightnessEdgeEnabled
                )
                TrioSettingsDivider()

                TrioSettingsToggleRow(
                    symbol: "light.max",
                    tint: .indigo,
                    title: "Keyboard Backlight (Top Edge)",
                    subtitle: "Slide left or right along the top edge to adjust keyboard illumination",
                    isOn: $trackpadManager.settings.keyboardLightEdgeEnabled
                )
                TrioSettingsDivider()

                TrioSettingsToggleRow(
                    symbol: "forward.end.fill",
                    tint: .pink,
                    title: "Media Strip (Bottom Edge)",
                    subtitle: "Swipe right for next track or left for previous track along the bottom edge",
                    isOn: $trackpadManager.settings.mediaStripEnabled
                )
                TrioSettingsDivider()

                TrioSettingsToggleRow(
                    symbol: "playpause.fill",
                    tint: .purple,
                    title: "Bottom Double-Tap Play / Pause",
                    subtitle: "Double-tap along the bottom edge to toggle media playback",
                    isOn: $trackpadManager.settings.bottomDoubleTapPlayPause
                )
                TrioSettingsDivider()

                TrioSettingsToggleRow(
                    symbol: "arrow.left.arrow.right",
                    tint: .blue,
                    title: "Swap Left & Right Sides",
                    subtitle: "Place volume on the left edge and display brightness on the right edge",
                    isOn: $trackpadManager.settings.swapSides
                )
            }
        }
    }

    // MARK: - Corner Double-Tap Shortcuts

    private var cornerShortcutsGroup: some View {
        TrioSettingsGroup(
            "Corner Double-Tap Shortcuts",
            footnote: "Quickly double-tap any corner of the trackpad to trigger a system shortcut. Dragging out of a corner still slides the adjacent edge."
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
            title: "\(corner.title) Corner",
            subtitle: selection.wrappedValue == .none ? "Disabled" : "Double-tap triggers \(selection.wrappedValue.title)",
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
            "Feel & Ergonomics",
            footnote: "Hold Shift + Option while sliding for quarter-step fine control at any time."
        ) {
            VStack(spacing: 0) {
                TrioSettingsRow(
                    title: "Haptic Feedback",
                    subtitle: "Tactile Force Touch click on each gesture step",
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
                    title: "Precise Sliding (Quarter Steps)",
                    subtitle: "Always emit fine Shift + Option steps for smoother volume and brightness control",
                    isOn: $trackpadManager.settings.preciseSliding
                )
                TrioSettingsDivider()

                TrioSettingsToggleRow(
                    symbol: "cursorarrow.motionlines",
                    tint: .purple,
                    title: "Pointer Hold While Sliding",
                    subtitle: "Freeze cursor movement during active edge slides and release immediately on lift",
                    isOn: $trackpadManager.settings.pointerHold
                )
                TrioSettingsDivider()

                TrioSettingsRow(
                    title: "Side Edge Active Area",
                    subtitle: "Limit left and right edge zones to the lower portion of the trackpad",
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
                    title: "Require Modifier Key",
                    subtitle: "Only trigger edge slides while holding a chosen modifier key",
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
                    title: "Edge Zone Width",
                    subtitle: "How wide each edge strip extends inward from the trackpad border",
                    valueText: "\(Int(round(trackpadManager.settings.edgeWidth * 100)))%",
                    value: $trackpadManager.settings.edgeWidth,
                    range: 0.04...0.16,
                    sliderSymbol: "arrow.left.and.right"
                )
                TrioSettingsDivider()

                sliderRow(
                    symbol: "gauge.with.dots.needle.67percent",
                    tint: .blue,
                    title: "Slide Sensitivity",
                    subtitle: "Higher sensitivity triggers steps with shorter finger travel",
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
                title: "Trackpad Edges",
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
                Text(trackpadManager.isAccessibilityTrusted ? "Accessibility permission granted" : "Accessibility permission required")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.primary)
                Spacer()
                if trackpadManager.isAccessibilityTrusted {
                    Text("Granted")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.green)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Color.green.opacity(colorScheme == .dark ? 0.22 : 0.14), in: Capsule())
                } else {
                    Button("Grant") {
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
                    title: "Volume (\(trackpadManager.settings.swapSides ? "Left" : "Right"))",
                    isOn: $trackpadManager.settings.volumeEdgeEnabled
                )
                Divider().opacity(0.35).padding(.leading, 34)
                compactToggleRow(
                    symbol: "sun.max.fill",
                    tint: .orange,
                    title: "Brightness (\(trackpadManager.settings.swapSides ? "Right" : "Left"))",
                    isOn: $trackpadManager.settings.brightnessEdgeEnabled
                )
                Divider().opacity(0.35).padding(.leading, 34)
                compactToggleRow(
                    symbol: "light.max",
                    tint: .indigo,
                    title: "Keyboard Light (Top)",
                    isOn: $trackpadManager.settings.keyboardLightEdgeEnabled
                )
                Divider().opacity(0.35).padding(.leading, 34)
                compactToggleRow(
                    symbol: "forward.end.fill",
                    tint: .pink,
                    title: "Media Strip (Bottom)",
                    isOn: $trackpadManager.settings.mediaStripEnabled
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

            VStack(spacing: 0) {
                compactToggleRow(
                    symbol: "arrow.left.arrow.right",
                    tint: .blue,
                    title: "Swap Left & Right Sides",
                    isOn: $trackpadManager.settings.swapSides
                )
                Divider().opacity(0.35).padding(.leading, 34)
                HStack(spacing: 8) {
                    Image(systemName: "waveform.path")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.teal)
                        .frame(width: 18)
                    Text("Haptics")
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
                    Label("Trackpad & Corner Settings", systemImage: "hand.draw.fill")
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
