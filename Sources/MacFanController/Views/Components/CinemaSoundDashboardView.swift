import AppKit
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

                outputStatusGroup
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
                Text(L("Cinema Mode", "劇院模式"))
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.primary)
                Text(L("One-tap cinema 3D spatial sound, automatically tuned for headphones or speakers", "一鍵開啟電影級 3D 空間音效，自動為你嘅耳機或喇叭套用最佳調音"))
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
            return manager.isUsingHeadphoneEngine ? .teal : .purple
        }()
        let label: String = {
            if manager.lastErrorMessage != nil {
                return L("Permission Needed", "需要權限")
            }
            if !manager.isEnabled {
                return L("Off", "已關閉")
            }
            return manager.isUsingHeadphoneEngine
                ? L("Headphone Spatial", "耳機空間音效")
                : L("3D Speakers", "3D 揚聲器")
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

    private var outputStatusGroup: some View {
        let deviceLabel = manager.activeDeviceName.isEmpty ? L("System Output", "系統輸出") : manager.activeDeviceName
        let activeEngineSummary: String = manager.isUsingHeadphoneEngine
            ? L("Headphone Spatial Audio", "耳機 3D 空間音效")
            : L("3D Speaker Soundstage", "揚聲器 3D 聲場")

        return TrioSettingsGroup(
            L("Spatial Audio", "空間音效")
        ) {
            HStack(spacing: 10) {
                TrioSettingsIcon(
                    symbol: manager.isUsingHeadphoneEngine ? "headphones" : "hifispeaker.2",
                    tint: manager.isUsingHeadphoneEngine ? .teal : .purple
                )
                VStack(alignment: .leading, spacing: 1) {
                    Text(deviceLabel)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(activeEngineSummary)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(L("Auto", "自動"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        Capsule(style: .continuous)
                            .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.05))
                    )
            }
            .padding(.horizontal, TrioMetrics.rowPaddingH)
            .padding(.vertical, 10)
        }
    }
}
