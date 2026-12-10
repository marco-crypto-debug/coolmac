import AppKit
import SwiftUI

public enum TrioMetrics {
    public static let groupSpacing: CGFloat = 18
    public static let cardCorner: CGFloat = 12
    public static let rowPaddingH: CGFloat = 14
    public static let rowPaddingV: CGFloat = 10
    public static let iconSize: CGFloat = 26
    public static let dividerInset: CGFloat = rowPaddingH + iconSize + 12
    public static let pageMargin: CGFloat = 24
    public static let selectionRingInset: CGFloat = 5
    public static let menuPickerWidth: CGFloat = 160
}

// MARK: - Power Card Surface Tokens (Adaptive Silver & Semantic Tints)

public struct PowerCardRGB: Equatable, Sendable {
    public let red: Double
    public let green: Double
    public let blue: Double

    public init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    public var color: Color {
        Color(red: red, green: green, blue: blue)
    }
}

public struct PowerCardSilver: Equatable, Sendable {
    public enum Role: Equatable, Sendable {
        case connected
        case disconnected
    }

    public let fillRGB: PowerCardRGB
    public let fillOpacity: Double
    public let strokeRGB: PowerCardRGB
    public let strokeOpacity: Double

    public var fill: Color { fillRGB.color.opacity(fillOpacity) }
    public var stroke: Color { strokeRGB.color.opacity(strokeOpacity) }

    public static func values(for role: Role, scheme: ColorScheme) -> PowerCardSilver {
        let dark = (scheme == .dark)
        switch role {
        case .connected:
            return dark
                ? PowerCardSilver(
                    fillRGB: PowerCardRGB(red: 0.70, green: 0.78, blue: 0.92),
                    fillOpacity: 0.22,
                    strokeRGB: PowerCardRGB(red: 0.82, green: 0.89, blue: 1.00),
                    strokeOpacity: 0.34
                )
                : PowerCardSilver(
                    fillRGB: PowerCardRGB(red: 0.62, green: 0.69, blue: 0.79),
                    fillOpacity: 0.22,
                    strokeRGB: PowerCardRGB(red: 0.35, green: 0.43, blue: 0.56),
                    strokeOpacity: 0.30
                )
        case .disconnected:
            return dark
                ? PowerCardSilver(
                    fillRGB: PowerCardRGB(red: 0.70, green: 0.78, blue: 0.92),
                    fillOpacity: 0.12,
                    strokeRGB: PowerCardRGB(red: 0.82, green: 0.89, blue: 1.00),
                    strokeOpacity: 0.18
                )
                : PowerCardSilver(
                    fillRGB: PowerCardRGB(red: 0.62, green: 0.69, blue: 0.79),
                    fillOpacity: 0.12,
                    strokeRGB: PowerCardRGB(red: 0.35, green: 0.43, blue: 0.56),
                    strokeOpacity: 0.18
                )
        }
    }
}

public enum PowerCardSurface: Equatable, Sendable {
    case tint(fillOpacity: Double, strokeOpacity: Double)
    case silver(PowerCardSilver.Role)

    public func fill(tint: Color, scheme: ColorScheme) -> Color {
        switch self {
        case let .tint(fillOpacity, _):
            return tint.opacity(fillOpacity)
        case let .silver(role):
            return PowerCardSilver.values(for: role, scheme: scheme).fill
        }
    }

    public func stroke(tint: Color, scheme: ColorScheme) -> Color {
        switch self {
        case let .tint(_, strokeOpacity):
            return tint.opacity(strokeOpacity)
        case let .silver(role):
            return PowerCardSilver.values(for: role, scheme: scheme).stroke
        }
    }
}

public extension View {
    func powerFlowCardSurface(fill: Color, stroke: Color) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return self
            .background(shape.fill(fill))
            .overlay {
                shape.strokeBorder(stroke, lineWidth: 1)
            }
    }
}

// MARK: - System Settings Style Chrome

public struct TrioSettingsIcon: View {
    public let symbol: String
    public var tint: Color
    public var size: CGFloat

    public init(symbol: String, tint: Color = .accentColor, size: CGFloat = TrioMetrics.iconSize) {
        self.symbol = symbol
        self.tint = tint
        self.size = size
    }

    public var body: some View {
        RoundedRectangle(cornerRadius: size * 0.25, style: .continuous)
            .fill(tint.gradient)
            .frame(width: size, height: size)
            .overlay {
                Image(systemName: symbol)
                    .font(.system(size: size * 0.52, weight: .semibold))
                    .foregroundStyle(.white)
            }
    }
}

public struct TrioSettingsGroup<Content: View>: View {
    public var title: String?
    public var footnote: String?
    @ViewBuilder public let content: Content

    public init(
        _ title: String? = nil,
        footnote: String? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.footnote = footnote
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                    .padding(.leading, 2)
            }

            VStack(spacing: 0) {
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(nsColor: .controlBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: TrioMetrics.cardCorner, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: TrioMetrics.cardCorner, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            )

            if let footnote {
                Text(footnote)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 2)
            }
        }
    }
}

public struct TrioSettingsDivider: View {
    public var inset: CGFloat

    public init(inset: CGFloat = TrioMetrics.dividerInset) {
        self.inset = inset
    }

    public var body: some View {
        Divider()
            .opacity(0.45)
            .padding(.leading, inset)
    }
}

public struct TrioSettingsRow<Leading: View, Trailing: View>: View {
    public let title: String
    public var subtitle: String?
    @ViewBuilder public var leading: Leading
    @ViewBuilder public var trailing: Trailing

    public init(
        title: String,
        subtitle: String? = nil,
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.title = title
        self.subtitle = subtitle
        self.leading = leading()
        self.trailing = trailing()
    }

    public var body: some View {
        HStack(alignment: .center, spacing: 12) {
            if !(Leading.self == EmptyView.self) {
                leading
                    .frame(width: TrioMetrics.iconSize, height: TrioMetrics.iconSize)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(.primary)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 12)

            trailing
        }
        .padding(.horizontal, TrioMetrics.rowPaddingH)
        .padding(.vertical, TrioMetrics.rowPaddingV)
    }
}

public struct TrioSettingsToggleRow: View {
    public let symbol: String
    public var tint: Color
    public let title: String
    public var subtitle: String?
    @Binding public var isOn: Bool

    public init(
        symbol: String,
        tint: Color = .accentColor,
        title: String,
        subtitle: String? = nil,
        isOn: Binding<Bool>
    ) {
        self.symbol = symbol
        self.tint = tint
        self.title = title
        self.subtitle = subtitle
        self._isOn = isOn
    }

    public var body: some View {
        TrioSettingsRow(
            title: title,
            subtitle: subtitle,
            leading: { TrioSettingsIcon(symbol: symbol, tint: tint) },
            trailing: {
                Toggle("", isOn: $isOn)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .labelsHidden()
            }
        )
    }
}

public extension View {
    func trioSelectionRing(_ isOn: Bool, cornerRadius: CGFloat = 7) -> some View {
        let gap = TrioMetrics.selectionRingInset / 2
        let width = TrioMetrics.selectionRingInset / 2
        return self
            .padding(TrioMetrics.selectionRingInset)
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius + gap + width, style: .continuous)
                    .strokeBorder(isOn ? Color.accentColor : Color.clear, lineWidth: width)
            )
    }
}

public struct TrioSettingsPictureRow<T: Hashable & Identifiable, Preview: View>: View {
    public let symbol: String
    public var tint: Color
    public let title: String
    public var subtitle: String?
    @Binding public var selection: T
    public let options: [T]
    public var previewSize: CGSize
    public let caption: (T) -> String
    @ViewBuilder public let preview: (T) -> Preview

    public init(
        symbol: String,
        tint: Color = .accentColor,
        title: String,
        subtitle: String? = nil,
        selection: Binding<T>,
        options: [T],
        previewSize: CGSize = CGSize(width: 68, height: 42),
        caption: @escaping (T) -> String,
        @ViewBuilder preview: @escaping (T) -> Preview
    ) {
        self.symbol = symbol
        self.tint = tint
        self.title = title
        self.subtitle = subtitle
        self._selection = selection
        self.options = options
        self.previewSize = previewSize
        self.caption = caption
        self.preview = preview
    }

    public var body: some View {
        HStack(alignment: .center, spacing: 12) {
            TrioSettingsIcon(symbol: symbol, tint: tint)
                .frame(width: TrioMetrics.iconSize, height: TrioMetrics.iconSize)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .regular))
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 12)

            HStack(alignment: .top, spacing: 6) {
                ForEach(options) { option in
                    let isSelected = (selection == option)
                    Button {
                        withAnimation(.snappy(duration: 0.18)) {
                            selection = option
                        }
                    } label: {
                        VStack(spacing: 4) {
                            preview(option)
                                .frame(width: previewSize.width, height: previewSize.height)
                                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
                                )
                                .trioSelectionRing(isSelected, cornerRadius: 7)

                            Text(caption(option))
                                .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                                .foregroundStyle(isSelected ? .primary : .secondary)
                                .lineLimit(2)
                                .multilineTextAlignment(.center)
                                .frame(width: previewSize.width + 6)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, TrioMetrics.rowPaddingH)
        .padding(.vertical, TrioMetrics.rowPaddingV)
    }
}

// MARK: - Popover Action Chrome & Detail Rows

public struct PanelActionGlyph: View {
    public let systemName: String
    public var size: CGFloat
    public var isHovered: Bool

    public init(systemName: String, size: CGFloat = 13, isHovered: Bool = false) {
        self.systemName = systemName
        self.size = size
        self.isHovered = isHovered
    }

    public var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size, weight: .medium))
            .foregroundStyle(isHovered ? .primary : .secondary)
            .frame(width: 26, height: 26)
            .background(
                Circle()
                    .fill(isHovered ? Color.primary.opacity(0.09) : Color.clear)
            )
            .contentShape(Circle())
    }
}

public struct NavigationBackRow<Trailing: View>: View {
    public let title: String
    public let onBack: () -> Void
    @ViewBuilder public var trailing: Trailing
    @State private var isBackHovered = false

    public init(
        title: String,
        onBack: @escaping () -> Void,
        @ViewBuilder trailing: () -> Trailing = { EmptyView() }
    ) {
        self.title = title
        self.onBack = onBack
        self.trailing = trailing()
    }

    public var body: some View {
        HStack(spacing: 8) {
            Button(action: onBack) {
                HStack(spacing: 5) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Text(title)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(.primary)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(isBackHovered ? Color.primary.opacity(0.08) : Color.clear)
                )
                .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            .buttonStyle(.plain)
            .onHover { isBackHovered = $0 }

            Spacer()

            trailing
        }
    }
}

public struct PanelDetailRowModel: Identifiable, Equatable, Sendable {
    public let id: String
    public let label: String
    public let value: String
    public var valueTint: BatteryTintRole

    public init(id: String, label: String, value: String, valueTint: BatteryTintRole = .primary) {
        self.id = id
        self.label = label
        self.value = value
        self.valueTint = valueTint
    }
}

public struct PanelDetailRowsView: View {
    public let rows: [PanelDetailRowModel]
    public var showDividers: Bool
    @State private var copiedId: String?
    @State private var hoveredId: String?

    public init(rows: [PanelDetailRowModel], showDividers: Bool = false) {
        self.rows = rows
        self.showDividers = showDividers
    }

    private func color(for role: BatteryTintRole) -> Color {
        switch role {
        case .primary: return .primary
        case .secondary: return .secondary
        case .positive: return .green
        case .caution: return .orange
        case .critical: return .red
        }
    }

    public var body: some View {
        VStack(spacing: showDividers ? 0 : 2) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { idx, row in
                let isCopied = (copiedId == row.id)
                let isHovered = (hoveredId == row.id)

                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString("\(row.label): \(row.value)", forType: .string)
                    copiedId = row.id
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) {
                        if copiedId == row.id {
                            copiedId = nil
                        }
                    }
                } label: {
                    HStack(spacing: 10) {
                        Text(row.label)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)

                        Spacer(minLength: 8)

                        Text(isCopied ? L("Copied", "已拷貝") : row.value)
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(isCopied ? Color.accentColor : color(for: row.valueTint))
                            .lineLimit(1)
                    }
                    .padding(.horizontal, showDividers ? TrioMetrics.rowPaddingH : 8)
                    .padding(.vertical, showDividers ? 8 : 4.5)
                    .background(
                        RoundedRectangle(cornerRadius: showDividers ? 0 : 6, style: .continuous)
                            .fill(isHovered ? Color.primary.opacity(0.06) : Color.clear)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { hovering in
                    hoveredId = hovering ? row.id : (hoveredId == row.id ? nil : hoveredId)
                }
                .help(L("Click to copy \(row.label)", "點擊拷貝 \(row.label)"))

                if showDividers && idx < rows.count - 1 {
                    Divider()
                        .opacity(0.35)
                        .padding(.leading, TrioMetrics.rowPaddingH)
                }
            }
        }
    }
}

// MARK: - Live Menu Bar Preview Card (StatusIconPreviewCard style)

public struct MenuBarLivePreviewCard: View {
    public var viewModel: FanViewModel
    @Binding public var isDarkBackground: Bool

    public init(viewModel: FanViewModel, isDarkBackground: Binding<Bool>) {
        self.viewModel = viewModel
        self._isDarkBackground = isDarkBackground
    }

    public var body: some View {
        let fgPrimary = isDarkBackground ? Color.white.opacity(0.95) : Color.black.opacity(0.88)
        let fgSecondary = isDarkBackground ? Color.white.opacity(0.55) : Color.black.opacity(0.48)
        let barGradient = isDarkBackground
            ? LinearGradient(
                colors: [
                    Color(red: 0.11, green: 0.13, blue: 0.18),
                    Color(red: 0.08, green: 0.09, blue: 0.13)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            : LinearGradient(
                colors: [
                    Color(red: 0.91, green: 0.93, blue: 0.97),
                    Color(red: 0.85, green: 0.88, blue: 0.93)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

        VStack(spacing: 6) {
            HStack(spacing: 14) {
                appearanceToggleButton

                Spacer()

                // Highlighted live MacFanController Menu Bar item
                HStack(spacing: 5) {
                    if viewModel.menuBarSettings.showIcon {
                        switch viewModel.menuBarSettings.iconStyle {
                        case .trioRing:
                            if let nsImg = viewModel.menuBarTrioImage(pointSize: CGFloat(viewModel.menuBarSettings.trioIconPointSize), isDarkAppearance: isDarkBackground) {
                                Image(nsImage: nsImg)
                                    .interpolation(.high)
                            } else {
                                Image(systemName: "fanblades.fill")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(fgPrimary)
                            }
                        case .fanBlades:
                            SpinningFanGlyphView(
                                rpm: viewModel.averageRPM,
                                minRPM: viewModel.averageMinRPM,
                                maxRPM: viewModel.averageMaxRPM,
                                pointSize: 16,
                                color: fgPrimary
                            )
                        }
                    }

                    let inlineText = viewModel.menuBarLabelText
                    if !inlineText.isEmpty {
                        Text(verbatim: inlineText)
                            .font(.system(size: 12.5, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(fgPrimary)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isDarkBackground ? Color.white.opacity(0.12) : Color.black.opacity(0.08))
                )

                // Realistic macOS peer status items for scale & contrast reference
                HStack(spacing: 11) {
                    Image(systemName: "wifi")
                        .font(.system(size: 12, weight: .medium))
                    Image(systemName: "switch.2")
                        .font(.system(size: 12, weight: .medium))
                    Text(L("Fri 11:30 PM", "週五 下午 11:30"))
                        .font(.system(size: 12, weight: .medium))
                        .monospacedDigit()
                }
                .foregroundStyle(fgSecondary)
            }
            .padding(.horizontal, 14)
            .frame(height: 44)
            .background(barGradient)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.10), lineWidth: 1)
            )
        }
    }

    private var appearanceToggleButton: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.18)) {
                isDarkBackground.toggle()
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: isDarkBackground ? "moon.fill" : "sun.max.fill")
                    .font(.system(size: 10, weight: .semibold))
                Text(isDarkBackground ? L("Dark Menu Bar", "深色選單列") : L("Light Menu Bar", "淺色選單列"))
                    .font(.system(size: 11, weight: .medium))
            }
            .foregroundStyle(isDarkBackground ? Color.white.opacity(0.88) : Color.black.opacity(0.82))
            .padding(.horizontal, 9)
            .padding(.vertical, 4.5)
            .background(
                Capsule()
                    .fill(isDarkBackground ? Color.white.opacity(0.14) : Color.black.opacity(0.08))
            )
        }
        .buttonStyle(.plain)
        .help(L("Preview menu bar item on Dark vs Light desktop wallpaper", "預覽選單列項目在深色與淺色桌面背景上的效果"))
    }
}
