import SwiftUI

public struct CinemaSoundDashboardView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Bindable public var manager: CinemaSoundManager

    public init(manager: CinemaSoundManager) {
        self.manager = manager
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TrioMetrics.groupSpacing) {
                headerSection

                if let error = manager.lastErrorMessage {
                    errorBanner(error)
                }

                soundModeGroup
                raceCalibrationGroup
                calibrationTestGroup
            }
            .padding(24)
        }
        .onDisappear {
            manager.stopCalibrationTone()
        }
    }

    private var headerSection: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(L("Cinema Sound", "劇院音效"))
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.primary)
                Text(L("System-wide Core Audio Process Tap with recursive RACE crosstalk cancellation", "透過原生系統音訊擷取與遞迴 RACE 串音消除，為 MacBook 喇叭拓寬全景聲場"))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            HStack(spacing: 10) {
                statusBadge
                Toggle("", isOn: Binding(
                    get: { manager.isEnabled },
                    set: { manager.setEnabled($0) }
                ))
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
            }
        }
    }

    private var statusBadge: some View {
        let tint: Color = {
            if manager.lastErrorMessage != nil { return .orange }
            if !manager.isEnabled { return .secondary }
            return manager.isXTCAutoBypassed ? .teal : .purple
        }()
        let label: String = {
            if manager.lastErrorMessage != nil {
                return L("Permission Needed", "需要權限")
            }
            if !manager.isEnabled {
                return L("Off", "已關閉")
            }
            if manager.isXTCAutoBypassed {
                return L("Headphone Safe", "耳機安全模式")
            }
            return "RACE \(manager.computedXTCDelayMicroseconds)µs"
        }()

        return HStack(spacing: 5) {
            Circle()
                .fill(tint)
                .frame(width: 7, height: 7)
            Text(label)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(tint)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(
            Capsule(style: .continuous)
                .fill(tint.opacity(colorScheme == .dark ? 0.18 : 0.12))
        )
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.orange)
            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: TrioMetrics.cardCorner, style: .continuous)
                .fill(Color.orange.opacity(colorScheme == .dark ? 0.16 : 0.10))
        )
        .overlay(
            RoundedRectangle(cornerRadius: TrioMetrics.cardCorner, style: .continuous)
                .strokeBorder(Color.orange.opacity(0.35), lineWidth: 1)
        )
    }

    private var soundModeGroup: some View {
        TrioSettingsGroup(
            L("Sound Mode & Intensity", "音效模式與強度"),
            footnote: L("Sub-bass below 200 Hz bypasses crosstalk cancellation to preserve punch and prevent speaker overload.", "200 Hz 以下低頻直通並居中，避免串音消除造成的相位抵消與筆電單元過載。")
        ) {
            HStack(spacing: 10) {
                ForEach(CinemaSoundMode.allCases) { mode in
                    modeCard(for: mode)
                }
            }
            .padding(.horizontal, TrioMetrics.rowPaddingH)
            .padding(.vertical, 12)

            TrioSettingsDivider(inset: TrioMetrics.rowPaddingH)

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(L("Spatial Depth", "空間感強度"))
                        .font(.system(size: 13))
                        .foregroundStyle(.primary)
                    Spacer()
                    Text("\(manager.intensityPercent)%")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.purple)
                }
                Slider(
                    value: Binding(
                        get: { manager.intensity },
                        set: { manager.setIntensity($0) }
                    ),
                    in: 0.0...1.0
                )
                .tint(.purple)
            }
            .padding(.horizontal, TrioMetrics.rowPaddingH)
            .padding(.vertical, 10)

        }
    }

    private func modeCard(for mode: CinemaSoundMode) -> some View {
        let isSelected = (manager.mode == mode)
        return Button {
            manager.setMode(mode)
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: mode.symbolName)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(isSelected ? .purple : .secondary)
                    Text(mode.title)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Spacer()
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(.purple)
                    }
                }
                Text(mode.subtitle)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(isSelected ? Color.purple.opacity(colorScheme == .dark ? 0.18 : 0.10) : Color.primary.opacity(colorScheme == .dark ? 0.05 : 0.03))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(isSelected ? Color.purple.opacity(0.45) : Color.primary.opacity(0.08), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var raceCalibrationGroup: some View {
        let deviceLabel = manager.activeDeviceName.isEmpty ? L("System Output", "系統輸出") : manager.activeDeviceName
        let deviceSubtitle = L(
            "Detected: \(deviceLabel) (\(manager.outputCategory.title))",
            "偵測裝置：\(deviceLabel)（\(manager.outputCategory.title)）"
        )

        return TrioSettingsGroup(
            L("RACE Speaker Calibration", "RACE 揚聲器幾何校準"),
            footnote: L("RACE sends a microsecond-delayed inverted cross-feed (200 Hz–6.8 kHz) to cancel opposite-ear crosstalk on narrow MacBook speakers.", "RACE 會在 200 Hz–6.8 kHz 頻段發送微秒級反相交叉延遲訊號，抵消 MacBook 窄間距喇叭的跨耳串音。")
        ) {
            TrioSettingsRow(
                title: L("Speaker Profile", "揚聲器尺寸規格"),
                subtitle: L("Matches physical left/right speaker spacing", "對應左右揚聲器實際物理間距"),
                leading: { TrioSettingsIcon(symbol: "laptopcomputer", tint: .purple) },
                trailing: {
                    Picker("", selection: Binding(
                        get: { manager.speakerProfile },
                        set: { manager.setSpeakerProfile($0) }
                    )) {
                        ForEach(MacBookSpeakerProfile.allCases) { profile in
                            Text(profile.title).tag(profile)
                        }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .frame(width: 170)
                }
            )

            TrioSettingsDivider()

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    TrioSettingsIcon(symbol: "ruler", tint: .indigo)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(L("Listening Distance", "聽音距離"))
                            .font(.system(size: 13))
                            .foregroundStyle(.primary)
                        Text(L("Distance from your head to the MacBook display", "頭部與螢幕之間的距離"))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("\(Int(manager.listeningDistanceCm.rounded())) cm · \(manager.computedXTCDelayMicroseconds) µs")
                        .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.purple)
                }
                Slider(
                    value: Binding(
                        get: { manager.listeningDistanceCm },
                        set: { manager.setListeningDistanceCm($0) }
                    ),
                    in: CinemaAcousticMath.minListeningDistanceCm...CinemaAcousticMath.maxListeningDistanceCm,
                    step: 1
                )
                .tint(.purple)
                .padding(.leading, TrioMetrics.iconSize + 12)
            }
            .padding(.horizontal, TrioMetrics.rowPaddingH)
            .padding(.vertical, TrioMetrics.rowPaddingV)

            TrioSettingsDivider()

            TrioSettingsToggleRow(
                symbol: "airpodspro",
                tint: .teal,
                title: L("Auto-Bypass XTC on Headphones", "耳機自動停用串音消除"),
                subtitle: deviceSubtitle,
                isOn: Binding(
                    get: { manager.autoBypassXTCOnHeadphones },
                    set: { manager.setAutoBypassXTCOnHeadphones($0) }
                )
            )
        }
    }

    private var calibrationTestGroup: some View {
        TrioSettingsGroup(
            L("Acoustic Sweet-Spot Calibration", "聲場校準測試音"),
            footnote: L("Sit centered in front of the screen. Play a test tone and slide Listening Distance until stereo pink noise extends past the screen edges, or cover one ear during Center Check until crosstalk minimizes.", "請正坐於螢幕正中。播放測試音並微調「聽音距離」，直到粉紅噪音聲場突破螢幕兩側，或單耳遮蔽時跨耳漏音降至最低。")
        ) {
            HStack(spacing: 10) {
                calibrationButton(for: .pinkNoise, symbol: "waveform")
                calibrationButton(for: .centerCheck, symbol: "ear")

                Spacer()

                if manager.calibrationTone != .off {
                    Button {
                        manager.stopCalibrationTone()
                    } label: {
                        Label(L("Stop", "停止"), systemImage: "stop.fill")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                    .controlSize(.small)
                }
            }
            .padding(.horizontal, TrioMetrics.rowPaddingH)
            .padding(.vertical, 12)
        }
    }

    private func calibrationButton(for tone: CinemaCalibrationTone, symbol: String) -> some View {
        let isPlaying = (manager.calibrationTone == tone)
        return Button {
            manager.setCalibrationTone(isPlaying ? .off : tone)
        } label: {
            Label(tone.title, systemImage: isPlaying ? "speaker.wave.3.fill" : symbol)
                .font(.system(size: 12, weight: .medium))
        }
        .buttonStyle(.bordered)
        .tint(isPlaying ? .purple : nil)
        .controlSize(.small)
    }
}
