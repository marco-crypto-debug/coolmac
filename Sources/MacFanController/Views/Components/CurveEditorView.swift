import SwiftUI

public struct CurveEditorView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Bindable public var viewModel: FanViewModel

    @State private var editingPresetId: UUID?
    @State private var presetName: String
    @State private var sensorBinding: TargetSensorBinding
    @State private var points: [CurveControlPoint]
    @State private var draggingPointId: UUID? = nil
    @State private var selectedPointId: UUID? = nil

    private let minTemp: Double = 25.0
    private let maxTemp: Double = 100.0

    private static func defaultPoints() -> [CurveControlPoint] {
        [
            CurveControlPoint(temperature: 38.0, rpmPercentage: 15.0),
            CurveControlPoint(temperature: 55.0, rpmPercentage: 40.0),
            CurveControlPoint(temperature: 75.0, rpmPercentage: 75.0),
            CurveControlPoint(temperature: 90.0, rpmPercentage: 100.0)
        ]
    }

    public init(viewModel: FanViewModel, editingPreset: CustomCurvePreset? = nil) {
        self.viewModel = viewModel
        let initialPreset: CustomCurvePreset? = {
            if let explicit = editingPreset { return explicit }
            if case .custom(let id) = viewModel.activeSelection {
                return viewModel.customPresets.first(where: { $0.id == id })
            }
            return nil
        }()

        if let existing = initialPreset {
            _editingPresetId = State(initialValue: existing.id)
            _presetName = State(initialValue: existing.name)
            _sensorBinding = State(initialValue: existing.sensorBinding)
            _points = State(initialValue: existing.controlPoints.sorted { $0.temperature < $1.temperature })
        } else {
            _editingPresetId = State(initialValue: nil)
            _presetName = State(initialValue: L("Custom Performance", "自訂效能曲線"))
            _sensorBinding = State(initialValue: .cpuAverage)
            _points = State(initialValue: Self.defaultPoints())
        }
    }

    private var currentSensorTemp: Double {
        switch sensorBinding {
        case .cpuAverage:
            return viewModel.cpuTemperature
        case .gpuPeak:
            return viewModel.gpuTemperature
        case .ane:
            return viewModel.aneTemperature
        }
    }

    private func resetToNewDraft() {
        editingPresetId = nil
        presetName = L("Custom Performance", "自訂效能曲線")
        sensorBinding = .cpuAverage
        points = Self.defaultPoints()
        selectedPointId = nil
        draggingPointId = nil
    }

    private func loadPreset(_ preset: CustomCurvePreset) {
        editingPresetId = preset.id
        presetName = preset.name
        sensorBinding = preset.sensorBinding
        points = preset.controlPoints.sorted { $0.temperature < $1.temperature }
        selectedPointId = nil
        draggingPointId = nil
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 12) {
                TrioSettingsIcon(symbol: "chart.xyaxis.line", tint: .indigo)

                VStack(alignment: .leading, spacing: 2) {
                    Text(editingPresetId == nil ? L("Create Custom Fan Curve", "建立自訂風扇曲線") : L("Edit Custom Fan Curve", "編輯自訂風扇曲線"))
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(.primary)
                    Text(L("Drag control points to map temperature thresholds to fan speed.", "拖曳控制點以設定溫度與風扇轉速的對應關係。"))
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if editingPresetId != nil {
                    Button {
                        resetToNewDraft()
                    } label: {
                        Label(L("New Curve", "新增曲線"), systemImage: "plus")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                Picker(L("Sensor", "感測器"), selection: $sensorBinding) {
                    ForEach(TargetSensorBinding.allCases, id: \.self) { sensor in
                        Label(sensor.localizedTitle, systemImage: sensor.iconName).tag(sensor)
                    }
                }
                .pickerStyle(.menu)
                .frame(width: 185)
            }

            HStack(spacing: 10) {
                TextField(L("Preset Name", "預設名稱"), text: $presetName)
                    .textFieldStyle(.roundedBorder)

                if let existingId = editingPresetId {
                    Button(role: .destructive) {
                        viewModel.deleteCustomPreset(id: existingId)
                        resetToNewDraft()
                    } label: {
                        Label(L("Delete", "刪除"), systemImage: "trash")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .buttonStyle(.bordered)
                }

                Button {
                    let sortedPoints = points.sorted { $0.temperature < $1.temperature }
                    let trimmed = presetName.trimmingCharacters(in: .whitespacesAndNewlines)
                    let preset = CustomCurvePreset(
                        id: editingPresetId ?? UUID(),
                        name: trimmed.isEmpty ? L("Custom Curve", "自訂曲線") : trimmed,
                        sensorBinding: sensorBinding,
                        controlPoints: sortedPoints
                    )
                    editingPresetId = preset.id
                    points = sortedPoints
                    viewModel.saveCustomPreset(preset)
                    viewModel.selectPreset(.custom(preset.id))
                } label: {
                    Label(
                        editingPresetId == nil ? L("Save & Apply", "儲存並套用") : L("Update & Apply", "更新並套用"),
                        systemImage: "checkmark.circle.fill"
                    )
                    .font(.system(size: 12.5, weight: .semibold))
                }
                .buttonStyle(.borderedProminent)
            }

            VStack(alignment: .leading, spacing: 8) {
                GeometryReader { geo in
                    let w = max(1.0, geo.size.width)
                    let h = max(1.0, geo.size.height)

                    ZStack(alignment: .topLeading) {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.primary.opacity(colorScheme == .dark ? 0.07 : 0.04))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                            )

                        Path { path in
                            for temp in stride(from: 30.0, through: 90.0, by: 15.0) {
                                let x = tempToX(temp, width: w)
                                path.move(to: CGPoint(x: x, y: 0))
                                path.addLine(to: CGPoint(x: x, y: h))
                            }
                            for pct in stride(from: 25.0, through: 75.0, by: 25.0) {
                                let y = pctToY(pct, height: h)
                                path.move(to: CGPoint(x: 0, y: y))
                                path.addLine(to: CGPoint(x: w, y: y))
                            }
                        }
                        .stroke(Color.primary.opacity(0.07), lineWidth: 1)

                        let sorted = points.sorted { $0.temperature < $1.temperature }
                        Path { path in
                            guard let first = sorted.first else { return }
                            let start = CGPoint(x: tempToX(first.temperature, width: w), y: pctToY(first.rpmPercentage, height: h))
                            path.move(to: CGPoint(x: 0, y: start.y))
                            path.addLine(to: start)

                            for p in sorted.dropFirst() {
                                let pt = CGPoint(x: tempToX(p.temperature, width: w), y: pctToY(p.rpmPercentage, height: h))
                                path.addLine(to: pt)
                            }
                            if let last = sorted.last {
                                path.addLine(to: CGPoint(x: w, y: pctToY(last.rpmPercentage, height: h)))
                                path.addLine(to: CGPoint(x: w, y: h))
                                path.addLine(to: CGPoint(x: 0, y: h))
                                path.closeSubpath()
                            }
                        }
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color.accentColor.opacity(colorScheme == .dark ? 0.28 : 0.18),
                                    Color.accentColor.opacity(0.02)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )

                        Path { path in
                            guard let first = sorted.first else { return }
                            let start = CGPoint(x: tempToX(first.temperature, width: w), y: pctToY(first.rpmPercentage, height: h))
                            path.move(to: CGPoint(x: 0, y: start.y))
                            path.addLine(to: start)

                            for p in sorted.dropFirst() {
                                let pt = CGPoint(x: tempToX(p.temperature, width: w), y: pctToY(p.rpmPercentage, height: h))
                                path.addLine(to: pt)
                            }
                            if let last = sorted.last {
                                path.addLine(to: CGPoint(x: w, y: pctToY(last.rpmPercentage, height: h)))
                            }
                        }
                        .stroke(
                            LinearGradient(
                                colors: [Color.teal, Color.blue, Color.orange, Color.red],
                                startPoint: .leading,
                                endPoint: .trailing
                            ),
                            style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round)
                        )

                        let liveX = tempToX(currentSensorTemp, width: w)
                        let activeCurve = CustomCurvePreset(name: "", controlPoints: sorted)
                        let livePct = activeCurve.targetPercentage(for: currentSensorTemp)
                        let liveY = pctToY(livePct, height: h)

                        Path { path in
                            path.move(to: CGPoint(x: liveX, y: 0))
                            path.addLine(to: CGPoint(x: liveX, y: h))
                        }
                        .stroke(Color.primary.opacity(0.28), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))

                        Circle()
                            .fill(Color.accentColor)
                            .frame(width: 9, height: 9)
                            .overlay(Circle().stroke(Color.white, lineWidth: 2))
                            .position(x: liveX, y: liveY)

                        ForEach(points) { point in
                            let ptX = tempToX(point.temperature, width: w)
                            let ptY = pctToY(point.rpmPercentage, height: h)
                            let isSelected = (selectedPointId == point.id || draggingPointId == point.id)
                            let tooltipYOffset: CGFloat = (point.rpmPercentage > 82.0) ? 24 : -24
                            let clampedTooltipXOffset: CGFloat = {
                                if ptX < 52 { return 52 - ptX }
                                if ptX > w - 52 { return (w - 52) - ptX }
                                return 0
                            }()

                            ZStack {
                                Circle()
                                    .fill(isSelected ? Color.accentColor : Color.blue)
                                    .frame(width: isSelected ? 17 : 14, height: isSelected ? 17 : 14)
                                    .shadow(color: Color.black.opacity(0.20), radius: 3, x: 0, y: 1.5)

                                Circle()
                                    .stroke(Color.white, lineWidth: 2)
                                    .frame(width: isSelected ? 17 : 14, height: isSelected ? 17 : 14)

                                if isSelected {
                                    Text("\(Int(round(point.temperature)))°C · \(Int(round(point.rpmPercentage)))%")
                                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                        .monospacedDigit()
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 3)
                                        .background(Color.black.opacity(0.84))
                                        .clipShape(Capsule())
                                        .fixedSize()
                                        .offset(x: clampedTooltipXOffset, y: tooltipYOffset)
                                }
                            }
                            .position(x: ptX, y: ptY)
                            .gesture(
                                DragGesture(minimumDistance: 0)
                                    .onChanged { value in
                                        draggingPointId = point.id
                                        selectedPointId = point.id
                                        if let idx = points.firstIndex(where: { $0.id == point.id }) {
                                            points[idx].temperature = xToTemp(value.location.x, width: w)
                                            points[idx].rpmPercentage = yToPct(value.location.y, height: h)
                                        }
                                    }
                                    .onEnded { _ in
                                        draggingPointId = nil
                                        points.sort { $0.temperature < $1.temperature }
                                    }
                            )
                        }
                    }
                }
                .frame(height: 184)

                HStack {
                    Text("\(Int(minTemp))°C")
                        .font(.system(size: 10.5, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(L("Current \(sensorBinding.localizedTitle): \(Int(round(currentSensorTemp)))°C", "目前 \(sensorBinding.localizedTitle)：\(Int(round(currentSensorTemp)))°C"))
                        .font(.system(size: 11.5, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(Int(maxTemp))°C")
                        .font(.system(size: 10.5, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(16)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: TrioMetrics.cardCorner, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: TrioMetrics.cardCorner, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
        .onChange(of: viewModel.activeSelection) { _, newSelection in
            if case .custom(let id) = newSelection {
                if let found = viewModel.customPresets.first(where: { $0.id == id }),
                   editingPresetId != found.id {
                    loadPreset(found)
                }
            } else if let currentEditId = editingPresetId,
                      !viewModel.customPresets.contains(where: { $0.id == currentEditId }) {
                resetToNewDraft()
            }
        }
    }

    private func tempToX(_ temp: Double, width: CGFloat) -> CGFloat {
        guard width > 0, temp.isFinite else { return 0 }
        let clamped = max(minTemp, min(temp, maxTemp))
        return CGFloat((clamped - minTemp) / (maxTemp - minTemp)) * width
    }

    private func xToTemp(_ x: CGFloat, width: CGFloat) -> Double {
        guard width > 0 else { return minTemp }
        let clampedX = max(0, min(x, width))
        let factor = Double(clampedX / width)
        return minTemp + factor * (maxTemp - minTemp)
    }

    private func pctToY(_ pct: Double, height: CGFloat) -> CGFloat {
        guard height > 0, pct.isFinite else { return height }
        let clamped = max(0.0, min(pct, 100.0))
        return CGFloat(1.0 - (clamped / 100.0)) * height
    }

    private func yToPct(_ y: CGFloat, height: CGFloat) -> Double {
        guard height > 0 else { return 0.0 }
        let clampedY = max(0, min(y, height))
        let factor = Double(1.0 - (clampedY / height))
        return factor * 100.0
    }
}
