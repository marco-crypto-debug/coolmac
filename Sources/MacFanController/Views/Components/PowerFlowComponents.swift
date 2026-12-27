import AppKit
import SwiftUI

// MARK: - 3-Rail Summary Power Bar (status-trio PowerInfoBarView)

public struct PowerInfoBarView: View {
    @Environment(\.colorScheme) private var colorScheme
    public let state: PowerInfoBarState

    public init(state: PowerInfoBarState) {
        self.state = state
    }

    public var body: some View {
        HStack(spacing: 8) {
            ForEach(state.items) { item in
                card(for: item)
            }
        }
    }

    private func card(for item: PowerInfoBarItem) -> some View {
        let tint = Self.tint(for: item.kind)
        let surface = Self.surface(for: item.kind)

        return VStack(alignment: .center, spacing: 2) {
            HStack(spacing: 5) {
                Image(systemName: Self.symbolName(for: item.kind))
                    .font(.system(size: Self.iconSize(for: item.kind), weight: .medium))
                    .foregroundStyle(tint)

                if let value = item.value {
                    Text(value)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                } else {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(Color.secondary.opacity(0.18))
                        .frame(width: 42, height: 12)
                }
            }

            Text(item.kind.title)
                .font(.system(size: 10.5, weight: .regular))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(
            surface.fill(tint: tint, scheme: colorScheme),
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(surface.stroke(tint: tint, scheme: colorScheme), lineWidth: 1)
        }
        .help(item.helpText)
    }

    private static func symbolName(for kind: PowerInfoBarKind) -> String {
        switch kind {
        case .input: return "powerplug.fill"
        case .inputDisconnected: return "powerplug"
        case .batteryCharging: return "battery.100percent.bolt"
        case .batteryDischarging, .batteryIdle: return "battery.100percent"
        case .system: return "laptopcomputer"
        }
    }

    private static func iconSize(for kind: PowerInfoBarKind) -> CGFloat {
        switch kind {
        case .input, .inputDisconnected: return 14
        case .batteryCharging, .batteryDischarging, .batteryIdle: return 12
        case .system: return 13
        }
    }

    private static func tint(for kind: PowerInfoBarKind) -> Color {
        switch kind {
        case .input: return .primary
        case .inputDisconnected: return .secondary
        case .batteryCharging: return .green
        case .batteryDischarging: return .orange
        case .batteryIdle: return .secondary
        case .system: return .blue
        }
    }

    private static func surface(for kind: PowerInfoBarKind) -> PowerCardSurface {
        switch kind {
        case .input: return .silver(.connected)
        case .inputDisconnected: return .silver(.disconnected)
        case .batteryCharging, .batteryDischarging, .batteryIdle, .system:
            return .tint(fillOpacity: 0.16, strokeOpacity: 0.30)
        }
    }
}

// MARK: - Sankey Power Flow Geometry & Diagram (status-trio BatteryPowerFlowView)

private enum PowerFlowCardGeometry {
    static let connectionOverlap: CGFloat = 6
    static let liveThreshold: CGFloat = 0.5

    static func ribbonStartX(inputCardRight: CGFloat) -> CGFloat {
        inputCardRight - connectionOverlap
    }

    static func ribbonEndX(branchCardLeft: CGFloat) -> CGFloat {
        branchCardLeft + connectionOverlap
    }
}

private struct PowerFlowRibbonMask: Shape {
    let cardFrames: [CGRect]

    func path(in rect: CGRect) -> Path {
        var path = Path(rect)
        for frame in cardFrames {
            path.addPath(RoundedRectangle(cornerRadius: 12, style: .continuous).path(in: frame))
        }
        return path
    }
}

public struct BatteryPowerFlowView: View {
    @Environment(\.colorScheme) private var colorScheme
    public let state: PowerFlowDiagramState
    public var sourceCardWidth: CGFloat
    public var branchCardWidth: CGFloat

    private var destinations: [PowerFlowDiagramState.Metric] { state.destinations }
    private let topPadding: CGFloat = 2

    private static let minRow: CGFloat = 18
    private static let maxRow: CGFloat = 80
    private static let labelRow: CGFloat = 34
    private static let denseRow: CGFloat = 23
    private static let rowGap: CGFloat = 6
    private static let inputCardHeight: CGFloat = 86
    private static let bundleInset: CGFloat = 0.05
    private static let cardFill: Double = 0.16
    private static let cardStroke: Double = 0.30
    private static let ribbonFillStart: Double = 0.22
    private static let ribbonFillEnd: Double = 0.62

    public init(
        state: PowerFlowDiagramState,
        sourceCardWidth: CGFloat = 66,
        branchCardWidth: CGFloat = 104
    ) {
        self.state = state
        self.sourceCardWidth = sourceCardWidth
        self.branchCardWidth = branchCardWidth
    }

    private func rowHeight(_ index: Int) -> CGFloat {
        let share = min(1, max(0, state.flowFraction(for: destinations[index]) ?? 0))
        return Self.minRow + (Self.maxRow - Self.minRow) * CGFloat(share)
    }

    private func showsLabel(_ index: Int) -> Bool {
        rowHeight(index) >= Self.labelRow
    }

    private var columnHeight: CGFloat {
        guard !destinations.isEmpty else { return 0 }
        return destinations.indices.reduce(CGFloat.zero) { $0 + rowHeight($1) }
            + Self.rowGap * CGFloat(destinations.count - 1)
    }

    private var diagramHeight: CGFloat {
        switch destinations.count {
        case 0, 1: return Self.inputCardHeight
        default: return topPadding * 2 + max(Self.inputCardHeight, columnHeight)
        }
    }

    private func centerY(_ index: Int) -> CGFloat {
        let rows = destinations.indices.reduce(CGFloat.zero) { $0 + rowHeight($1) }
        let column = rows + Self.rowGap * CGFloat(destinations.count - 1)
        var top = topPadding + max(0, (Self.inputCardHeight - column) / 2)
        for row in 0..<index {
            top += rowHeight(row) + Self.rowGap
        }
        return top + rowHeight(index) / 2
    }

    private struct Ribbon: Identifiable {
        let id: Int
        let startY: CGFloat
        let endY: CGFloat
        let thickness: CGFloat
        let endThickness: CGFloat
        let color: Color
    }

    private func buildRibbons() -> [Ribbon] {
        let count = destinations.count
        guard count > 0 else { return [] }
        let fractions = destinations.map {
            max(0, CGFloat(state.flowFraction(for: $0) ?? 0))
        }
        let total = fractions.reduce(0, +)
        guard total > 0 else { return [] }

        let bundleHeight = Self.inputCardHeight * (1 - 2 * Self.bundleInset)
        let top = diagramHeight / 2 - bundleHeight / 2
        let live = destinations.indices.filter { fractions[$0] > 0 }
        guard !live.isEmpty else { return [] }

        let minimum = min(CGFloat(6), bundleHeight / CGFloat(live.count))
        var thicknesses = Array(repeating: CGFloat.zero, count: count)
        var remaining = bundleHeight
        var pending = live

        while !pending.isEmpty {
            let weight = pending.reduce(CGFloat.zero) { $0 + fractions[$1] }
            guard weight > 0 else { break }
            let small = pending.filter { remaining * fractions[$0] / weight < minimum }
            if small.isEmpty {
                for index in pending {
                    thicknesses[index] = remaining * fractions[index] / weight
                }
                break
            }
            for index in small {
                thicknesses[index] = minimum
                remaining -= minimum
            }
            pending.removeAll { small.contains($0) }
        }

        var offset = top
        return live.map { index in
            let thickness = thicknesses[index]
            let startY = offset + thickness / 2
            offset += thickness
            let endThickness = min(thickness, max(0, rowHeight(index) - 8))
            return Ribbon(
                id: index,
                startY: startY,
                endY: centerY(index),
                thickness: thickness,
                endThickness: endThickness,
                color: Self.color(for: destinations[index].kind)
            )
        }
    }

    public var body: some View {
        GeometryReader { geometry in
            let width = max(sourceCardWidth + branchCardWidth + 24, geometry.size.width)
            let left: CGFloat = state.input == nil
                ? 0
                : PowerFlowCardGeometry.ribbonStartX(inputCardRight: sourceCardWidth)
            let right = PowerFlowCardGeometry.ribbonEndX(branchCardLeft: width - branchCardWidth)
            let center = diagramHeight / 2
            let liveRibbons = (state.input != nil && !destinations.isEmpty)
                ? buildRibbons().filter { $0.thickness > PowerFlowCardGeometry.liveThreshold }
                : []

            let inputFrame = CGRect(
                x: 0,
                y: center - Self.inputCardHeight / 2,
                width: sourceCardWidth,
                height: Self.inputCardHeight
            )
            let branchFrames = destinations.indices.map { index in
                CGRect(
                    x: width - branchCardWidth,
                    y: centerY(index) - rowHeight(index) / 2,
                    width: branchCardWidth,
                    height: rowHeight(index)
                )
            }

            ZStack {
                ZStack {
                    ForEach(liveRibbons) { item in
                        ribbonPath(
                            from: left,
                            to: right,
                            startY: item.startY,
                            endY: item.endY,
                            thickness: item.thickness,
                            endThickness: item.endThickness,
                            color: item.color
                        )
                    }
                }
                .frame(width: width, height: diagramHeight)
                .mask {
                    PowerFlowRibbonMask(cardFrames: [inputFrame] + branchFrames)
                        .fill(style: FillStyle(eoFill: true))
                }

                if let input = state.input {
                    let inputColor = Self.color(for: input.kind)
                    let inputSurface = Self.surface(for: input.kind)
                    metricNode(
                        input,
                        symbol: Self.symbol(for: input.kind),
                        color: inputColor,
                        height: Self.inputCardHeight,
                        singleLine: false,
                        iconSize: Self.iconSize(for: input.kind),
                        iconLeading: false
                    )
                    .frame(width: destinations.isEmpty ? width : sourceCardWidth)
                    .powerFlowCardSurface(
                        fill: inputSurface.fill(tint: inputColor, scheme: colorScheme),
                        stroke: inputSurface.stroke(tint: inputColor, scheme: colorScheme)
                    )
                    .position(x: destinations.isEmpty ? width / 2 : sourceCardWidth / 2, y: center)
                }

                ForEach(Array(destinations.enumerated()), id: \.offset) { index, item in
                    let h = rowHeight(index)
                    let single = !showsLabel(index)
                    let isDense = single && h <= Self.denseRow
                    metricNode(
                        item,
                        symbol: Self.symbol(for: item.kind),
                        color: Self.color(for: item.kind),
                        height: h,
                        singleLine: single,
                        dense: isDense,
                        iconSize: isDense ? 10 : Self.iconSize(for: item.kind),
                        iconLeading: true
                    )
                    .frame(width: state.input == nil ? width : branchCardWidth)
                    .powerFlowCardSurface(
                        fill: Self.color(for: item.kind).opacity(Self.cardFill),
                        stroke: Self.color(for: item.kind).opacity(Self.cardStroke)
                    )
                    .position(x: state.input == nil ? width / 2 : width - branchCardWidth / 2, y: centerY(index))
                }
            }
        }
        .frame(height: diagramHeight)
    }

    private static func symbol(for kind: PowerFlowDiagramState.Kind) -> String {
        switch kind {
        case .input: return "powerplug.fill"
        case .batterySource: return "battery.100percent"
        case .charging: return "battery.100percent.bolt"
        case .display: return "display"
        case .usb: return "cable.connector"
        case .system: return "cpu"
        }
    }

    private static func color(for kind: PowerFlowDiagramState.Kind) -> Color {
        switch kind {
        case .input: return .primary
        case .batterySource: return .orange
        case .charging: return .green
        case .display: return .indigo
        case .usb: return .orange
        case .system: return .blue
        }
    }

    private static func surface(for kind: PowerFlowDiagramState.Kind) -> PowerCardSurface {
        switch kind {
        case .input: return .silver(.connected)
        case .batterySource, .charging, .display, .usb, .system:
            return .tint(fillOpacity: Self.cardFill, strokeOpacity: Self.cardStroke)
        }
    }

    private static func iconSize(for kind: PowerFlowDiagramState.Kind) -> CGFloat {
        switch kind {
        case .input: return 15
        case .batterySource: return 13
        case .charging: return 12
        case .display, .usb, .system: return 13
        }
    }

    private func metricNode(
        _ value: PowerFlowDiagramState.Metric,
        symbol: String,
        color: Color,
        height: CGFloat,
        singleLine: Bool,
        dense: Bool = false,
        iconSize: CGFloat,
        iconLeading: Bool
    ) -> some View {
        Group {
            if iconLeading {
                if singleLine {
                    HStack(spacing: dense ? 4 : 6) {
                        Image(systemName: symbol)
                            .foregroundStyle(color)
                            .font(.system(size: iconSize, weight: .medium))
                            .frame(width: 18)
                        Text(value.value)
                            .font(.system(size: dense ? 10 : 11, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    VStack(spacing: 1) {
                        HStack(spacing: 6) {
                            Image(systemName: symbol)
                                .foregroundStyle(color)
                                .font(.system(size: iconSize, weight: .medium))
                                .frame(width: 18)
                            Text(value.value)
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        Text(value.label)
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                }
            } else {
                VStack(spacing: 2) {
                    Image(systemName: symbol)
                        .foregroundStyle(color)
                        .font(.system(size: 15, weight: .medium))

                    Text(value.value)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)

                    Text(value.label)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    if let detail = value.detail {
                        Text(detail)
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .center)
            }
        }
        .padding(.horizontal, 8)
        .frame(height: height)
        .help(value.help ?? value.label)
    }

    private func ribbonPath(
        from start: CGFloat,
        to end: CGFloat,
        startY: CGFloat,
        endY: CGFloat,
        thickness: CGFloat,
        endThickness: CGFloat,
        color: Color
    ) -> some View {
        Path { path in
            let control = (end - start) * 0.5
            path.move(to: CGPoint(x: start, y: startY - thickness / 2))
            path.addCurve(
                to: CGPoint(x: end, y: endY - endThickness / 2),
                control1: CGPoint(x: start + control, y: startY - thickness / 2),
                control2: CGPoint(x: end - control, y: endY - endThickness / 2)
            )
            path.addLine(to: CGPoint(x: end, y: endY + endThickness / 2))
            path.addCurve(
                to: CGPoint(x: start, y: startY + thickness / 2),
                control1: CGPoint(x: end - control, y: endY + endThickness / 2),
                control2: CGPoint(x: start + control, y: startY + thickness / 2)
            )
            path.closeSubpath()
        }
        .fill(
            LinearGradient(
                colors: [color.opacity(Self.ribbonFillStart), color.opacity(Self.ribbonFillEnd)],
                startPoint: .leading,
                endPoint: .trailing
            )
        )
    }
}

// MARK: - Rolling 60s Power History Chart

public struct PowerHistoryChartView: View {
    @Environment(\.colorScheme) private var colorScheme
    public let points: [PowerHistoryPoint]
    public var chartHeight: CGFloat

    public init(points: [PowerHistoryPoint], chartHeight: CGFloat = 136) {
        self.points = points
        self.chartHeight = chartHeight
    }

    private var maxScaleWatts: Double {
        let peak = points.reduce(10.0) { cur, pt in
            max(cur, pt.inputWatts, pt.systemWatts)
        }
        return ceil(peak / 5.0) * 5.0 + 5.0
    }

    private var averageSystemWatts: Double {
        guard !points.isEmpty else { return 0 }
        return points.reduce(0.0) { $0 + $1.systemWatts } / Double(points.count)
    }

    private var peakSystemWatts: Double {
        points.map(\.systemWatts).max() ?? 0
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 14) {
                legendDot(color: .blue, label: L("System Load", "系統負載"))
                legendDot(color: .teal, label: L("Adapter Input", "充電器輸入"))
                Spacer(minLength: 0)
            }

            HStack(spacing: 12) {
                Text(L("Avg \(PowerFormatters.watts(averageSystemWatts))", "平均 \(PowerFormatters.watts(averageSystemWatts))"))
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Text(L("Peak \(PowerFormatters.watts(peakSystemWatts))", "峰值 \(PowerFormatters.watts(peakSystemWatts))"))
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Spacer(minLength: 0)
            }

            GeometryReader { geo in
                let w = max(1, geo.size.width)
                let h = max(1, geo.size.height)
                let scaleTop = maxScaleWatts

                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.primary.opacity(colorScheme == .dark ? 0.06 : 0.035))

                    // Horizontal guide lines
                    Path { p in
                        for step in [0.25, 0.5, 0.75] {
                            let y = h * CGFloat(step)
                            p.move(to: CGPoint(x: 0, y: y))
                            p.addLine(to: CGPoint(x: w, y: y))
                        }
                    }
                    .stroke(Color.primary.opacity(0.07), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))

                    if points.count >= 2 {
                        // Adapter input line
                        seriesAreaPath(values: points.map(\.inputWatts), maxVal: scaleTop, width: w, height: h)
                            .fill(
                                LinearGradient(
                                    colors: [Color.teal.opacity(0.18), Color.teal.opacity(0.01)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )

                        seriesLinePath(values: points.map(\.inputWatts), maxVal: scaleTop, width: w, height: h)
                            .stroke(Color.teal.opacity(0.80), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))

                        // System load area + line
                        seriesAreaPath(values: points.map(\.systemWatts), maxVal: scaleTop, width: w, height: h)
                            .fill(
                                LinearGradient(
                                    colors: [Color.blue.opacity(0.26), Color.blue.opacity(0.02)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )

                        seriesLinePath(values: points.map(\.systemWatts), maxVal: scaleTop, width: w, height: h)
                            .stroke(Color.blue, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                    } else {
                        Text(L("Collecting live power samples…", "正在收集即時功耗數據…"))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }

                    VStack {
                        Text(PowerFormatters.watts(scaleTop))
                            .font(.system(size: 9.5, weight: .medium, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .padding(6)
                        Spacer()
                        HStack {
                            Text(L("60s ago", "60 秒前"))
                            Spacer()
                            Text(L("Now", "現在"))
                        }
                        .font(.system(size: 9.5))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.bottom, 5)
                    }
                }
            }
            .frame(height: chartHeight)
        }
    }

    private func legendDot(color: Color, label: String) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
        }
    }

    private func seriesLinePath(values: [Double], maxVal: Double, width: CGFloat, height: CGFloat) -> Path {
        Path { path in
            guard values.count >= 2, maxVal > 0 else { return }
            let count = values.count
            for (idx, val) in values.enumerated() {
                let x = width * CGFloat(idx) / CGFloat(max(1, count - 1))
                let ratio = max(0, min(1, val / maxVal))
                let y = height - CGFloat(ratio) * (height - 14) - 7
                if idx == 0 {
                    path.move(to: CGPoint(x: x, y: y))
                } else {
                    path.addLine(to: CGPoint(x: x, y: y))
                }
            }
        }
    }

    private func seriesAreaPath(values: [Double], maxVal: Double, width: CGFloat, height: CGFloat) -> Path {
        var path = seriesLinePath(values: values, maxVal: maxVal, width: width, height: height)
        guard values.count >= 2 else { return path }
        path.addLine(to: CGPoint(x: width, y: height))
        path.addLine(to: CGPoint(x: 0, y: height))
        path.closeSubpath()
        return path
    }
}

// MARK: - Top Energy Impact Applications List

public struct HighEnergyAppsListView: View {
    public let apps: [AppEnergyEntry]
    public var compact: Bool

    public init(apps: [AppEnergyEntry], compact: Bool = false) {
        self.apps = apps
        self.compact = compact
    }

    public var body: some View {
        if apps.isEmpty {
            HStack(spacing: 8) {
                Image(systemName: "bolt.shield")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                Text(L("No apps with significant energy impact right now", "目前沒有高耗電應用程式"))
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.horizontal, compact ? 8 : TrioMetrics.rowPaddingH)
            .padding(.vertical, compact ? 6 : 10)
        } else {
            VStack(spacing: 0) {
                ForEach(Array(apps.enumerated()), id: \.element.id) { idx, entry in
                    HStack(spacing: 9) {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: entry.bundlePath))
                            .resizable()
                            .interpolation(.high)
                            .frame(width: compact ? 16 : 20, height: compact ? 16 : 20)

                        Text(entry.name)
                            .font(.system(size: compact ? 12 : 12.5, weight: .regular))
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        Spacer(minLength: 8)

                        Text(entry.valueText)
                            .font(.system(size: compact ? 11.5 : 12, weight: .medium, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, compact ? 8 : TrioMetrics.rowPaddingH)
                    .padding(.vertical, compact ? 4.5 : 8)

                    if !compact && idx < apps.count - 1 {
                        Divider()
                            .opacity(0.35)
                            .padding(.leading, TrioMetrics.rowPaddingH + 29)
                    }
                }
            }
        }
    }
}

// MARK: - 2x2 Quad Battery & Power Telemetry Graphs (Battery Level, Temperature, Power Consumption, Max Capacity)

public struct BatteryTelemetryQuadGraphsView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Bindable public var viewModel: FanViewModel

    @State private var hoveredLevelIndex: Int? = nil
    @State private var hoveredTempIndex: Int? = nil
    @State private var hoveredPowerIndex: Int? = nil
    @State private var hoveredInputIndex: Int? = nil

    public init(viewModel: FanViewModel) {
        self.viewModel = viewModel
    }

    private var snapshot: BatteryQuadTelemetrySnapshot {
        viewModel.batteryQuadTelemetry
    }

    private var points: [BatteryQuadTelemetrySnapshot.Point] {
        snapshot.points
    }

    private var cardBackgroundFill: Color {
        colorScheme == .dark
            ? Color(red: 0.165, green: 0.172, blue: 0.215)
            : Color(red: 0.945, green: 0.955, blue: 0.975)
    }

    private var cardBorderStroke: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.15)
            : Color.black.opacity(0.11)
    }

    private var gridLineStroke: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.09)
            : Color.black.opacity(0.08)
    }

    private static let greenStroke = Color(red: 0.42, green: 0.85, blue: 0.50)
    private static let blueStroke = Color(red: 0.25, green: 0.62, blue: 0.98)
    private static let purpleStroke = Color(red: 0.64, green: 0.31, blue: 0.97)
    private static let tealStroke = Color(red: 0.14, green: 0.74, blue: 0.78)
    private static let orangeStroke = Color(red: 0.98, green: 0.65, blue: 0.18)
    private static let dashedRefOrange = Color(red: 0.92, green: 0.52, blue: 0.20)

    public var body: some View {
        VStack(spacing: 22) {
            HStack(alignment: .top, spacing: 18) {
                batteryLevelPanel
                    .frame(maxWidth: .infinity)

                batteryTemperaturePanel
                    .frame(maxWidth: .infinity)
            }

            HStack(alignment: .top, spacing: 18) {
                powerConsumptionPanel
                    .frame(maxWidth: .infinity)

                powerInputRecordPanel
                    .frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: 1. Top-Left: Battery Level (%)

    private var batteryLevelPanel: some View {
        let activeIdx = hoveredLevelIndex ?? max(0, points.count - 1)
        let activePt = points.indices.contains(activeIdx) ? points[activeIdx] : nil
        let shownPct = activePt.map { Int(round($0.batteryPercentage)) } ?? snapshot.currentPercentage

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .bottom, spacing: 22) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("Battery Level", "電池電量"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                    Text("\(shownPct) %")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(snapshot.chargeHeaderTitle)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                    HStack(spacing: 5) {
                        Image(systemName: "clock")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Text(snapshot.chargeHeaderValue)
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.primary)
                    }
                }

                Spacer(minLength: 4)

                Image(systemName: viewModel.batteryState.symbolName)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 3)
            }
            .padding(.horizontal, 2)

            GeometryReader { geo in
                let w = max(1, geo.size.width)
                let h = max(1, geo.size.height)
                let plotLeft: CGFloat = 48
                let plotRight: CGFloat = w - 6
                let plotWidth = max(1, plotRight - plotLeft)
                let topY: CGFloat = 24
                let botY: CGFloat = h - 34
                let midY: CGFloat = (topY + botY) * 0.5
                let plotHeight = max(1, botY - topY)

                ZStack(alignment: .topLeading) {
                    chartSurface

                    // 100%, 50%, 0% horizontal grid lines
                    Path { p in
                        for y in [topY, midY, botY] {
                            p.move(to: CGPoint(x: plotLeft, y: y))
                            p.addLine(to: CGPoint(x: w, y: y))
                        }
                        // Center X-axis tick mark
                        let midX = plotLeft + plotWidth * 0.5
                        p.move(to: CGPoint(x: midX, y: botY))
                        p.addLine(to: CGPoint(x: midX, y: botY + 8))
                    }
                    .stroke(gridLineStroke, lineWidth: 1)

                    // Left Y-axis percentage labels
                    Text("100 %")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .position(x: 26, y: topY)

                    Text("50 %")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .position(x: 24, y: midY)

                    Text("0 %")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .position(x: 21, y: botY)

                    if points.count >= 2 {
                        // Green area fill strictly under real recorded timestamps
                        timeSeriesAreaPath(
                            points: points,
                            value: \.batteryPercentage,
                            minVal: 0,
                            maxVal: 100,
                            leftX: plotLeft,
                            rightX: plotRight,
                            topY: topY,
                            bottomY: botY,
                            areaBottomY: botY
                        )
                        .fill(
                            LinearGradient(
                                colors: [Self.greenStroke.opacity(0.38), Self.greenStroke.opacity(0.04)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )

                        // Green stroke
                        timeSeriesLinePath(
                            points: points,
                            value: \.batteryPercentage,
                            minVal: 0,
                            maxVal: 100,
                            leftX: plotLeft,
                            rightX: plotRight,
                            topY: topY,
                            bottomY: botY
                        )
                        .stroke(Self.greenStroke, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                    } else {
                        collectingBadge
                            .position(x: plotLeft + plotWidth * 0.5, y: midY)
                    }

                    // Active / Latest point dot + floating callout
                    if let pt = activePt {
                        let ptX = xForTimestamp(pt.timestamp, leftX: plotLeft, rightX: plotRight)
                        let ptY = topY + CGFloat(1.0 - max(0, min(100, pt.batteryPercentage)) / 100.0) * plotHeight

                        if hoveredLevelIndex != nil {
                            Path { p in
                                p.move(to: CGPoint(x: ptX, y: topY))
                                p.addLine(to: CGPoint(x: ptX, y: botY))
                            }
                            .stroke(Self.greenStroke.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                        }

                        Circle()
                            .fill(Self.greenStroke.opacity(0.28))
                            .frame(width: 15, height: 15)
                            .position(x: ptX, y: ptY)

                        Circle()
                            .fill(Self.greenStroke)
                            .frame(width: 9.5, height: 9.5)
                            .position(x: ptX, y: ptY)

                        let calloutX = min(w - 42, max(plotLeft + 46, ptX - 28))
                        VStack(alignment: .trailing, spacing: 0) {
                            Text("\(Int(round(pt.batteryPercentage))) %")
                                .font(.system(size: 18, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(.primary)
                            Text(Self.formatClock(pt.timestamp))
                                .font(.system(size: 11.5, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(.primary.opacity(0.85))
                        }
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(cardBackgroundFill.opacity(0.78), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .position(x: calloutX, y: topY + 9)
                    }

                    // Bottom X-axis timestamps anchored to true windowStart / midpoint / windowEnd
                    let midTime = snapshot.windowStart.addingTimeInterval(snapshot.windowEnd.timeIntervalSince(snapshot.windowStart) * 0.5)
                    HStack {
                        Text(Self.formatClock(snapshot.windowStart))
                        Spacer()
                        Text(Self.formatClock(midTime))
                        Spacer()
                        Text(Self.formatClock(snapshot.windowEnd))
                    }
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .padding(.leading, plotLeft)
                    .padding(.trailing, 10)
                    .position(x: w * 0.5, y: h - 15)
                }
                .contentShape(Rectangle())
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let loc):
                        hoveredLevelIndex = nearestPointIndex(forX: loc.x, leftX: plotLeft, rightX: plotRight)
                    case .ended:
                        hoveredLevelIndex = nil
                    }
                }
            }
            .frame(height: 178)
        }
    }

    // MARK: 2. Top-Right: Battery Temperature (°C)

    private var batteryTemperaturePanel: some View {
        let activeIdx = hoveredTempIndex ?? max(0, points.count - 1)
        let activePt = points.indices.contains(activeIdx) ? points[activeIdx] : nil
        let shownTemp = activePt?.temperatureCelsius ?? snapshot.currentTemperatureCelsius

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("Battery Temperature", "電池溫度"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                    Text(PowerFormatters.compactTemperature(shownTemp))
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                }

                Spacer()

                if let pt = activePt, hoveredTempIndex != nil {
                    Text(Self.formatClock(pt.timestamp))
                        .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Self.blueStroke)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Self.blueStroke.opacity(0.14), in: Capsule())
                        .padding(.bottom, 2)
                }
            }
            .padding(.horizontal, 2)

            GeometryReader { geo in
                let w = max(1, geo.size.width)
                let h = max(1, geo.size.height)
                let topY: CGFloat = 24
                let botY: CGFloat = h - 22
                let midY: CGFloat = (topY + botY) * 0.5
                let vals = points.map(\.temperatureCelsius)
                let minV = (vals.min() ?? 28.0) - 0.8
                let maxV = max(minV + 2.5, (vals.max() ?? 35.0) + 1.1)

                ZStack(alignment: .topLeading) {
                    chartSurface

                    Path { p in
                        for y in [topY, midY, botY] {
                            p.move(to: CGPoint(x: 0, y: y))
                            p.addLine(to: CGPoint(x: w, y: y))
                        }
                    }
                    .stroke(gridLineStroke, lineWidth: 1)

                    if points.count >= 2 {
                        timeSeriesAreaPath(
                            points: points,
                            value: \.temperatureCelsius,
                            minVal: minV,
                            maxVal: maxV,
                            leftX: 8,
                            rightX: w - 8,
                            topY: topY,
                            bottomY: botY,
                            areaBottomY: h
                        )
                        .fill(
                            LinearGradient(
                                colors: [Self.blueStroke.opacity(0.36), Self.blueStroke.opacity(0.02)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )

                        timeSeriesLinePath(
                            points: points,
                            value: \.temperatureCelsius,
                            minVal: minV,
                            maxVal: maxV,
                            leftX: 8,
                            rightX: w - 8,
                            topY: topY,
                            bottomY: botY
                        )
                        .stroke(Self.blueStroke, style: StrokeStyle(lineWidth: 2.1, lineCap: .round, lineJoin: .round))
                    } else {
                        collectingBadge
                            .position(x: w * 0.5, y: midY)
                    }

                    if let pt = activePt {
                        let ptX = xForTimestamp(pt.timestamp, leftX: 8, rightX: w - 8)
                        let ratio = (pt.temperatureCelsius - minV) / max(0.001, maxV - minV)
                        let ptY = botY - CGFloat(max(0, min(1, ratio))) * (botY - topY)

                        if hoveredTempIndex != nil {
                            Path { p in
                                p.move(to: CGPoint(x: ptX, y: topY))
                                p.addLine(to: CGPoint(x: ptX, y: botY))
                            }
                            .stroke(Self.blueStroke.opacity(0.40), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                        }

                        Circle()
                            .fill(Self.blueStroke)
                            .frame(width: 8.5, height: 8.5)
                            .position(x: ptX, y: ptY)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .contentShape(Rectangle())
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let loc):
                        hoveredTempIndex = nearestPointIndex(forX: loc.x, leftX: 8, rightX: w - 8)
                    case .ended:
                        hoveredTempIndex = nil
                    }
                }
            }
            .frame(height: 178)
        }
    }

    // MARK: 3. Bottom-Left: Power Consumption (W)

    private var powerConsumptionPanel: some View {
        let activeIdx = hoveredPowerIndex
        let activePt = activeIdx.flatMap { points.indices.contains($0) ? points[$0] : nil }
        let shownWatts = activePt?.powerWatts ?? snapshot.averagePowerWatts

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .bottom, spacing: 11) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("Power Consumption", "功耗"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    HStack(spacing: 5) {
                        ZStack {
                            Circle()
                                .fill(Self.dashedRefOrange.opacity(0.18))
                                .frame(width: 20, height: 20)
                            Circle()
                                .strokeBorder(Self.dashedRefOrange.opacity(0.65), lineWidth: 1.2)
                                .frame(width: 20, height: 20)
                            Text("ø")
                                .font(.system(size: 11.5, weight: .bold, design: .rounded))
                                .foregroundStyle(Self.dashedRefOrange)
                                .offset(y: -0.5)
                        }
                        .help(L("Average Power Consumption over \(viewModel.powerGraphTimeRange.rawValue)", "過去 \(viewModel.powerGraphTimeRange.rawValue) 的平均功耗"))

                        Text(PowerFormatters.wattsTwoDecimals(shownWatts))
                            .font(.system(size: 18.5, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(L("Time Remaining", "剩餘時間"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    HStack(spacing: 4) {
                        Image(systemName: "clock")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Text(snapshot.timeRemainingText)
                            .font(.system(size: 18.5, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }

                Spacer(minLength: 2)

                let rangePillFill: Color = colorScheme == .dark ? Color.white.opacity(0.11) : Color.black.opacity(0.07)
                let rangePillStroke: Color = colorScheme == .dark ? Color.white.opacity(0.22) : Color.black.opacity(0.14)
                Button {
                    let all = PowerGraphTimeRange.allCases
                    if let cur = all.firstIndex(of: viewModel.powerGraphTimeRange) {
                        withAnimation(.snappy(duration: 0.2)) {
                            viewModel.powerGraphTimeRange = all[(cur + 1) % all.count]
                        }
                    }
                } label: {
                    Text(viewModel.powerGraphTimeRange.rawValue)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(rangePillFill))
                        .overlay(Capsule().strokeBorder(rangePillStroke, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .fixedSize()
                .contextMenu {
                    ForEach(PowerGraphTimeRange.allCases) { option in
                        Button(option.rawValue) {
                            viewModel.powerGraphTimeRange = option
                        }
                    }
                }
                .help(L("Click to cycle time window (15 m / 1 h / 6 h / 24 h)", "點擊切換時間區間（15 m / 1 h / 6 h / 24 h）"))
            }
            .padding(.horizontal, 2)

            GeometryReader { geo in
                let w = max(1, geo.size.width)
                let h = max(1, geo.size.height)
                let topY: CGFloat = 24
                let botY: CGFloat = h - 22
                let midY: CGFloat = (topY + botY) * 0.5
                let vals = points.map(\.powerWatts)
                let minV = max(0, (vals.min() ?? 4.0) * 0.72)
                let maxV = max(minV + 6.0, (vals.max() ?? 24.0) * 1.15)
                let avgRatio = (snapshot.averagePowerWatts - minV) / max(0.001, maxV - minV)
                let avgY = botY - CGFloat(max(0.05, min(0.95, avgRatio))) * (botY - topY)

                ZStack(alignment: .topLeading) {
                    chartSurface

                    Path { p in
                        for y in [topY, midY, botY] {
                            p.move(to: CGPoint(x: 0, y: y))
                            p.addLine(to: CGPoint(x: w, y: y))
                        }
                    }
                    .stroke(gridLineStroke, lineWidth: 1)

                    if points.count >= 2 {
                        timeSeriesAreaPath(
                            points: points,
                            value: \.powerWatts,
                            minVal: minV,
                            maxVal: maxV,
                            leftX: 8,
                            rightX: w - 8,
                            topY: topY,
                            bottomY: botY,
                            areaBottomY: h
                        )
                        .fill(
                            LinearGradient(
                                colors: [Self.purpleStroke.opacity(0.36), Self.purpleStroke.opacity(0.05)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )

                        // Orange dashed average line (ø)
                        Path { p in
                            p.move(to: CGPoint(x: 0, y: avgY))
                            p.addLine(to: CGPoint(x: w, y: avgY))
                        }
                        .stroke(Self.dashedRefOrange.opacity(0.88), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))

                        timeSeriesLinePath(
                            points: points,
                            value: \.powerWatts,
                            minVal: minV,
                            maxVal: maxV,
                            leftX: 8,
                            rightX: w - 8,
                            topY: topY,
                            bottomY: botY
                        )
                        .stroke(Self.purpleStroke, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                    } else {
                        collectingBadge
                            .position(x: w * 0.5, y: midY)
                    }

                    if let pt = activePt ?? points.last {
                        let ptX = xForTimestamp(pt.timestamp, leftX: 8, rightX: w - 8)
                        let ratio = (pt.powerWatts - minV) / max(0.001, maxV - minV)
                        let ptY = botY - CGFloat(max(0, min(1, ratio))) * (botY - topY)

                        if hoveredPowerIndex != nil {
                            Path { p in
                                p.move(to: CGPoint(x: ptX, y: topY))
                                p.addLine(to: CGPoint(x: ptX, y: botY))
                            }
                            .stroke(Self.purpleStroke.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                        }

                        Circle()
                            .fill(Self.purpleStroke)
                            .frame(width: 8.5, height: 8.5)
                            .position(x: ptX, y: ptY)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .contentShape(Rectangle())
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let loc):
                        hoveredPowerIndex = nearestPointIndex(forX: loc.x, leftX: 8, rightX: w - 8)
                    case .ended:
                        hoveredPowerIndex = nil
                    }
                }
            }
            .frame(height: 178)
        }
    }

    // MARK: 4. Bottom-Right: Power Input Record (W & Wh)

    private var powerInputRecordPanel: some View {
        let activeIdx = hoveredInputIndex ?? max(0, points.count - 1)
        let activePt = points.indices.contains(activeIdx) ? points[activeIdx] : nil
        let shownInputWatts = activePt?.inputWatts ?? snapshot.currentInputWatts

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .bottom, spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("Power Input", "電源輸入"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    Text(PowerFormatters.watts(shownInputWatts))
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(L("Energy In", "累計輸入"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    HStack(spacing: 4) {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Self.tealStroke)
                        Text(String(format: "%.1f Wh", snapshot.totalInputWh))
                            .font(.system(size: 18.5, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }

                Spacer(minLength: 2)

                if let pt = activePt, hoveredInputIndex != nil {
                    Text(Self.formatClock(pt.timestamp))
                        .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Self.tealStroke)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Self.tealStroke.opacity(0.14), in: Capsule())
                        .padding(.bottom, 2)
                } else if snapshot.peakInputWatts >= 0.5 {
                    Text(L("Peak \(PowerFormatters.watts(snapshot.peakInputWatts))", "峰值 \(PowerFormatters.watts(snapshot.peakInputWatts))"))
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Self.tealStroke)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Self.tealStroke.opacity(0.14), in: Capsule())
                        .padding(.bottom, 2)
                }
            }
            .padding(.horizontal, 2)

            GeometryReader { geo in
                let w = max(1, geo.size.width)
                let h = max(1, geo.size.height)
                let topY: CGFloat = 24
                let botY: CGFloat = h - 22
                let midY: CGFloat = (topY + botY) * 0.5
                let vals = points.map(\.inputWatts)
                let minV = 0.0
                let maxV = max(10.0, ceil((vals.max() ?? 10.0) / 5.0) * 5.0 + 5.0)

                ZStack(alignment: .topLeading) {
                    chartSurface

                    Path { p in
                        for y in [topY, midY, botY] {
                            p.move(to: CGPoint(x: 0, y: y))
                            p.addLine(to: CGPoint(x: w, y: y))
                        }
                    }
                    .stroke(gridLineStroke, lineWidth: 1)

                    if points.count >= 2 {
                        timeSeriesAreaPath(
                            points: points,
                            value: \.inputWatts,
                            minVal: minV,
                            maxVal: maxV,
                            leftX: 8,
                            rightX: w - 8,
                            topY: topY,
                            bottomY: botY,
                            areaBottomY: h
                        )
                        .fill(
                            LinearGradient(
                                colors: [Self.tealStroke.opacity(0.36), Self.tealStroke.opacity(0.03)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )

                        timeSeriesLinePath(
                            points: points,
                            value: \.inputWatts,
                            minVal: minV,
                            maxVal: maxV,
                            leftX: 8,
                            rightX: w - 8,
                            topY: topY,
                            bottomY: botY
                        )
                        .stroke(Self.tealStroke, style: StrokeStyle(lineWidth: 2.1, lineCap: .round, lineJoin: .round))
                    } else {
                        collectingBadge
                            .position(x: w * 0.5, y: midY)
                    }

                    if let pt = activePt {
                        let ptX = xForTimestamp(pt.timestamp, leftX: 8, rightX: w - 8)
                        let ratio = (pt.inputWatts - minV) / max(0.001, maxV - minV)
                        let ptY = botY - CGFloat(max(0, min(1, ratio))) * (botY - topY)

                        if hoveredInputIndex != nil {
                            Path { p in
                                p.move(to: CGPoint(x: ptX, y: topY))
                                p.addLine(to: CGPoint(x: ptX, y: botY))
                            }
                            .stroke(Self.tealStroke.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                        }

                        Circle()
                            .fill(Self.tealStroke)
                            .frame(width: 8.5, height: 8.5)
                            .position(x: ptX, y: ptY)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .contentShape(Rectangle())
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let loc):
                        hoveredInputIndex = nearestPointIndex(forX: loc.x, leftX: 8, rightX: w - 8)
                    case .ended:
                        hoveredInputIndex = nil
                    }
                }
            }
            .frame(height: 178)
        }
    }

    // MARK: - Shared Geometry & Formatting Helpers

    private var chartSurface: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(cardBackgroundFill)
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(cardBorderStroke, lineWidth: 1)
            )
    }

    private var collectingBadge: some View {
        Text(L("Collecting live telemetry…", "正在收集即時遙測數據…"))
            .font(.system(size: 11, weight: .medium, design: .rounded))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(cardBackgroundFill.opacity(0.9), in: Capsule())
            .overlay(Capsule().strokeBorder(cardBorderStroke, lineWidth: 1))
    }

    private func xForTimestamp(_ date: Date, leftX: CGFloat, rightX: CGFloat) -> CGFloat {
        let span = max(1.0, snapshot.windowEnd.timeIntervalSince(snapshot.windowStart))
        let u = max(0.0, min(1.0, date.timeIntervalSince(snapshot.windowStart) / span))
        return leftX + (rightX - leftX) * CGFloat(u)
    }

    private func nearestPointIndex(forX x: CGFloat, leftX: CGFloat, rightX: CGFloat) -> Int? {
        guard !points.isEmpty, rightX > leftX else { return nil }
        var bestIdx: Int? = nil
        var bestDist: CGFloat = .greatestFiniteMagnitude
        for (idx, pt) in points.enumerated() {
            let px = xForTimestamp(pt.timestamp, leftX: leftX, rightX: rightX)
            let dist = abs(px - x)
            if dist < bestDist {
                bestDist = dist
                bestIdx = idx
            }
        }
        return bestIdx
    }

    private func timeSeriesLinePath(
        points: [BatteryQuadTelemetrySnapshot.Point],
        value: KeyPath<BatteryQuadTelemetrySnapshot.Point, Double>,
        minVal: Double,
        maxVal: Double,
        leftX: CGFloat,
        rightX: CGFloat,
        topY: CGFloat,
        bottomY: CGFloat
    ) -> Path {
        Path { path in
            guard points.count >= 2 else { return }
            let spanVal = max(0.0001, maxVal - minVal)
            let height = max(1, bottomY - topY)
            for (idx, pt) in points.enumerated() {
                let x = xForTimestamp(pt.timestamp, leftX: leftX, rightX: rightX)
                let ratio = max(0, min(1, (pt[keyPath: value] - minVal) / spanVal))
                let y = bottomY - CGFloat(ratio) * height
                if idx == 0 {
                    path.move(to: CGPoint(x: x, y: y))
                } else {
                    path.addLine(to: CGPoint(x: x, y: y))
                }
            }
        }
    }

    private func timeSeriesAreaPath(
        points: [BatteryQuadTelemetrySnapshot.Point],
        value: KeyPath<BatteryQuadTelemetrySnapshot.Point, Double>,
        minVal: Double,
        maxVal: Double,
        leftX: CGFloat,
        rightX: CGFloat,
        topY: CGFloat,
        bottomY: CGFloat,
        areaBottomY: CGFloat
    ) -> Path {
        var path = timeSeriesLinePath(
            points: points,
            value: value,
            minVal: minVal,
            maxVal: maxVal,
            leftX: leftX,
            rightX: rightX,
            topY: topY,
            bottomY: bottomY
        )
        guard let first = points.first, let last = points.last, points.count >= 2 else { return path }
        let firstX = xForTimestamp(first.timestamp, leftX: leftX, rightX: rightX)
        let lastX = xForTimestamp(last.timestamp, leftX: leftX, rightX: rightX)
        path.addLine(to: CGPoint(x: lastX, y: areaBottomY))
        path.addLine(to: CGPoint(x: firstX, y: areaBottomY))
        path.closeSubpath()
        return path
    }

    private static let clockFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "HH:mm"
        return df
    }()

    private static func formatClock(_ date: Date) -> String {
        clockFormatter.string(from: date)
    }
}
