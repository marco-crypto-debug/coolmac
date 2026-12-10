import AppKit
import CoreGraphics
import CoreText

public struct TrioIconRenderKey: Hashable, Sendable {
    public var pointSize: Int
    public var isDarkAppearance: Bool
    public var batteryPresent: Bool
    public var batteryPercent: Int
    public var isCharging: Bool
    public var isConnectedToPower: Bool
    public var isLowPowerMode: Bool
    public var topStyle: TrioTopBatteryStyle
    public var centerSlot: TrioCenterSlot
    public var bottomStyle: TrioBottomStyle
    public var centerText: String
    public var fanPercentage: Int
    public var isManualOverride: Bool
    public var isChargeHeldByLimiter: Bool
    public var topNumberFontSize: Int
    public var topNumberColor: TrioRGBAColor?
    public var outerRingColor: TrioRGBAColor?
    public var bottomArcColor: TrioRGBAColor?

    public init(
        pointSize: Int,
        isDarkAppearance: Bool,
        batteryPresent: Bool,
        batteryPercent: Int,
        isCharging: Bool,
        isConnectedToPower: Bool,
        isLowPowerMode: Bool,
        topStyle: TrioTopBatteryStyle,
        centerSlot: TrioCenterSlot,
        bottomStyle: TrioBottomStyle,
        centerText: String,
        fanPercentage: Int,
        isManualOverride: Bool,
        isChargeHeldByLimiter: Bool = false,
        topNumberFontSize: Int = Int(MenuBarDisplaySettings.defaultTrioTopNumberFontSize),
        topNumberColor: TrioRGBAColor? = nil,
        outerRingColor: TrioRGBAColor? = nil,
        bottomArcColor: TrioRGBAColor? = nil
    ) {
        self.pointSize = pointSize
        self.isDarkAppearance = isDarkAppearance
        self.batteryPresent = batteryPresent
        self.batteryPercent = max(0, min(100, batteryPercent))
        self.isCharging = isCharging
        self.isConnectedToPower = isConnectedToPower
        self.isLowPowerMode = isLowPowerMode
        self.topStyle = topStyle
        self.centerSlot = centerSlot
        self.bottomStyle = bottomStyle
        self.centerText = centerText
        self.fanPercentage = max(0, min(100, fanPercentage))
        self.isManualOverride = isManualOverride
        self.isChargeHeldByLimiter = isChargeHeldByLimiter
        self.topNumberFontSize = max(20, min(42, topNumberFontSize))
        self.topNumberColor = topNumberColor
        self.outerRingColor = outerRingColor
        self.bottomArcColor = bottomArcColor
    }
}

public enum TrioMenuBarIconRenderer {
    // 120×120 logical canvas with bold, full-bleed menu bar proportions
    private static let canvasSize: CGFloat = 120.0
    private static let artworkCenterX: CGFloat = 60.0
    private static let batteryCenterY: CGFloat = 60.8
    private static let batteryRadius: CGFloat = 53.2
    private static let batteryStart: CGFloat = 148.69008689281117 * .pi / 180.0
    private static let batterySweep: CGFloat = 242.6198262143777 * .pi / 180.0
    private static let boltTopGapWidth: CGFloat = 52.0
    private static let valueTopGapWidth: CGFloat = 72.0
    private static let valueThreeDigitTopGapWidth: CGFloat = 82.0
    private static let ringLineWidth: CGFloat = 10.8
    private static let bottomArcLineWidth: CGFloat = 13.0
    private static let bottomArcRadius: CGFloat = 52.2
    private static let inactiveTrackAlpha: CGFloat = 0.24

    private static let bottomDots: [CGPoint] = [
        CGPoint(x: 32.5, y: 105.2),
        CGPoint(x: 50.6, y: 112.4),
        CGPoint(x: 69.4, y: 112.4),
        CGPoint(x: 87.5, y: 105.2)
    ]
    private static let bottomDotRadius: CGFloat = 6.2
    private static let bottomArcStart: CGFloat = 132.0 * .pi / 180.0
    private static let bottomArcEnd: CGFloat = 48.0 * .pi / 180.0

    private final class RenderCache: @unchecked Sendable {
        let lock = NSLock()
        var images: [TrioIconRenderKey: NSImage] = [:]
        var order: [TrioIconRenderKey] = []

        func image(for key: TrioIconRenderKey, build: () -> NSImage?) -> NSImage? {
            lock.lock()
            if let existing = images[key] {
                lock.unlock()
                return existing
            }
            lock.unlock()

            guard let built = build() else { return nil }

            lock.lock()
            images[key] = built
            order.append(key)
            if order.count > 96 {
                let evicted = order.removeFirst()
                images.removeValue(forKey: evicted)
            }
            lock.unlock()
            return built
        }
    }

    private static let cache = RenderCache()

    public static func currentSystemIsDarkMenuBar() -> Bool {
        if Thread.isMainThread {
            return MainActor.assumeIsolated {
                let appearance = NSApp?.effectiveAppearance ?? NSAppearance.currentDrawing()
                return isAppearanceDark(appearance)
            }
        }
        return isAppearanceDark(NSAppearance.currentDrawing())
    }

    private static func isAppearanceDark(_ appearance: NSAppearance) -> Bool {
        if let match = appearance.bestMatch(from: [.aqua, .darkAqua, .vibrantLight, .vibrantDark]) {
            return match == .darkAqua || match == .vibrantDark
        }
        var brightness: CGFloat = 1.0
        appearance.performAsCurrentDrawingAppearance {
            brightness = NSColor.labelColor.usingColorSpace(.deviceRGB)?.brightnessComponent ?? 1.0
        }
        return brightness > 0.5
    }

    public static func makeKey(
        pointSize: CGFloat = 22.0,
        isDarkAppearance: Bool? = nil,
        settings: MenuBarDisplaySettings,
        battery: BatteryStateSnapshot,
        power: PowerTelemetrySnapshot,
        fanPercentage: Int,
        isManualOverride: Bool,
        isChargeHeldByLimiter: Bool = false
    ) -> TrioIconRenderKey {
        let dark = isDarkAppearance ?? currentSystemIsDarkMenuBar()
        let centerStr: String = {
            switch settings.trioCenterSlot {
            case .fanGlyph:
                return ""
            case .powerWatts:
                if let w = power.primaryMenuBarWatts {
                    return "\(Int(round(max(0, w))))W"
                }
                return "—W"
            case .batteryPercent:
                return "\(battery.percentage)"
            case .fanPercent:
                return "\(fanPercentage)"
            }
        }()

        return TrioIconRenderKey(
            pointSize: max(12, Int(round(pointSize))),
            isDarkAppearance: dark,
            batteryPresent: battery.isPresent,
            batteryPercent: battery.percentage,
            isCharging: battery.isCharging,
            isConnectedToPower: battery.isConnectedToPower,
            isLowPowerMode: battery.isLowPowerMode,
            topStyle: settings.trioTopStyle,
            centerSlot: settings.trioCenterSlot,
            bottomStyle: settings.trioBottomStyle,
            centerText: centerStr,
            fanPercentage: fanPercentage,
            isManualOverride: isManualOverride,
            isChargeHeldByLimiter: isChargeHeldByLimiter,
            topNumberFontSize: Int(round(settings.trioTopNumberFontSize)),
            topNumberColor: settings.trioTopNumberColor,
            outerRingColor: settings.trioOuterRingColor,
            bottomArcColor: settings.trioBottomArcColor
        )
    }

    public static func render(key: TrioIconRenderKey, scaleFactor: CGFloat = 2.0) -> NSImage? {
        cache.image(for: key) {
            rasterize(key: key, scaleFactor: max(2.0, scaleFactor))
        }
    }

    /// Returns a drawing-handler-backed `NSImage` that resolves the `NSStatusBarButton`'s
    /// actual wallpaper-adaptive appearance (`NSAppearance.currentDrawing()`) at draw time,
    /// so Light-mode apps on dark wallpapers still draw white/bright menu bar strokes.
    public static func renderDynamicMenuBarImage(baseKey: TrioIconRenderKey, scaleFactor: CGFloat = 2.0) -> NSImage {
        let ptSize = CGFloat(baseKey.pointSize)
        let img = NSImage(size: NSSize(width: ptSize, height: ptSize), flipped: false) { rect in
            let drawingDark = isAppearanceDark(NSAppearance.currentDrawing())
            var resolvedKey = baseKey
            resolvedKey.isDarkAppearance = drawingDark
            guard let cached = render(key: resolvedKey, scaleFactor: scaleFactor) else {
                return false
            }
            cached.draw(in: rect)
            return true
        }
        img.isTemplate = false
        return img
    }

    private static func rasterize(key: TrioIconRenderKey, scaleFactor: CGFloat) -> NSImage? {
        let ptSize = CGFloat(key.pointSize)
        let pixelDim = max(24, Int(ceil(ptSize * scaleFactor * 2.0))) // 2x supersample for ultra-crisp menu bar anti-aliasing
        guard let ctx = CGContext(
            data: nil,
            width: pixelDim,
            height: pixelDim,
            bitsPerComponent: 8,
            bytesPerRow: pixelDim * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)
        ctx.interpolationQuality = .high
        ctx.clear(CGRect(x: 0, y: 0, width: pixelDim, height: pixelDim))

        let drawScale = CGFloat(pixelDim) / canvasSize
        ctx.saveGState()
        ctx.translateBy(x: 0, y: CGFloat(pixelDim))
        ctx.scaleBy(x: drawScale, y: -drawScale)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        let foreground = key.isDarkAppearance
            ? CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.96)
            : CGColor(red: 0.06, green: 0.07, blue: 0.09, alpha: 0.92)

        let greenColor = key.isDarkAppearance
            ? CGColor(red: 0.22, green: 0.86, blue: 0.42, alpha: 1.0)
            : CGColor(red: 0.12, green: 0.70, blue: 0.31, alpha: 1.0)

        let criticalColor = key.isDarkAppearance
            ? CGColor(red: 1.0, green: 0.30, blue: 0.26, alpha: 1.0)
            : CGColor(red: 0.88, green: 0.18, blue: 0.16, alpha: 1.0)

        let lowPowerColor = key.isDarkAppearance
            ? CGColor(red: 1.0, green: 0.82, blue: 0.16, alpha: 1.0)
            : CGColor(red: 0.86, green: 0.62, blue: 0.02, alpha: 1.0)

        let manualCyanColor = key.isDarkAppearance
            ? CGColor(red: 0.22, green: 0.84, blue: 0.96, alpha: 1.0)
            : CGColor(red: 0.02, green: 0.56, blue: 0.76, alpha: 1.0)

        // 1. Draw Outer Battery Ring & Top Gap Indicator
        drawOuterBatteryRing(
            key: key,
            in: ctx,
            foreground: foreground,
            greenColor: greenColor,
            criticalColor: criticalColor,
            lowPowerColor: lowPowerColor,
            holdColor: manualCyanColor
        )

        // 2. Draw Center Slot
        drawCenterSlot(
            key: key,
            in: ctx,
            foreground: foreground,
            manualColor: manualCyanColor
        )

        // 3. Draw Bottom Fan Indicator
        drawBottomIndicator(
            key: key,
            in: ctx,
            foreground: foreground,
            manualColor: manualCyanColor
        )

        ctx.restoreGState()

        guard let cgImage = ctx.makeImage() else { return nil }
        let image = NSImage(cgImage: cgImage, size: NSSize(width: ptSize, height: ptSize))
        image.isTemplate = false
        return image
    }

    // MARK: - Outer Battery Ring

    private enum TopAccessory {
        case none
        case bolt
        case plug
        case text(String)
    }

    private static func drawOuterBatteryRing(
        key: TrioIconRenderKey,
        in ctx: CGContext,
        foreground: CGColor,
        greenColor: CGColor,
        criticalColor: CGColor,
        lowPowerColor: CGColor,
        holdColor: CGColor
    ) {
        let accessory: TopAccessory = {
            guard key.batteryPresent else {
                return key.topStyle == .ringOnly ? .none : .plug
            }
            switch key.topStyle {
            case .ringOnly:
                return .none
            case .percentage:
                return .text("\(key.batteryPercent)")
            case .smart:
                if key.isCharging {
                    return .bolt
                } else if key.isConnectedToPower {
                    return .plug
                } else {
                    return .none
                }
            }
        }()

        let hasGap: Bool
        let gapWidth: CGFloat
        switch accessory {
        case .none:
            hasGap = false
            gapWidth = 0
        case .bolt, .plug:
            hasGap = true
            gapWidth = boltTopGapWidth
        case .text(let s):
            hasGap = true
            let sizeRatio = CGFloat(key.topNumberFontSize) / 32.0
            let baseGap = s.count >= 3 ? valueThreeDigitTopGapWidth : valueTopGapWidth
            gapWidth = min(98.0, max(54.0, baseGap * sizeRatio))
        }

        let ringColor: CGColor = {
            if let custom = key.outerRingColor {
                return CGColor(srgbRed: custom.red, green: custom.green, blue: custom.blue, alpha: custom.alpha)
            }
            guard key.batteryPresent else { return foreground }
            if key.isLowPowerMode { return lowPowerColor }
            if key.isCharging || key.isConnectedToPower { return greenColor }
            if key.batteryPercent <= 20 { return criticalColor }
            return foreground
        }()

        // Track
        let trackAlphaColor = foreground.copy(alpha: inactiveTrackAlpha) ?? foreground
        ctx.setLineWidth(ringLineWidth)
        ctx.setStrokeColor(trackAlphaColor)
        ctx.addPath(batteryArc(from: 0.0, to: 1.0, hasTopGap: hasGap, topGapWidth: gapWidth))
        ctx.strokePath()

        // Progress Fill
        let rawProgress = key.batteryPresent ? (Double(key.batteryPercent) / 100.0) : 1.0
        let mappedProgress = splitFillProgress(rawProgress, hasTopGap: hasGap, topGapWidth: gapWidth)
        if mappedProgress > 0.005 {
            ctx.setLineWidth(ringLineWidth)
            ctx.setStrokeColor(ringColor)
            ctx.addPath(batteryArc(from: 0.0, to: mappedProgress, hasTopGap: hasGap, topGapWidth: gapWidth))
            ctx.strokePath()
        }

        // Top Gap Accessory
        switch accessory {
        case .none:
            break
        case .bolt:
            let boltPath = chargingBoltPath(scale: 1.38)
            ctx.setFillColor((key.isCharging || key.isConnectedToPower) ? greenColor : foreground)
            ctx.addPath(boltPath)
            ctx.fillPath()
        case .plug:
            drawSymbol(
                names: ["powerplug.portrait.fill", "powerplug.fill", "bolt.fill"],
                pointSize: 22.5,
                center: CGPoint(x: artworkCenterX, y: 12.0),
                color: key.isChargeHeldByLimiter ? holdColor : greenColor,
                in: ctx
            )
        case .text(let valueStr):
            let baseSize = CGFloat(key.topNumberFontSize)
            let fontSize: CGFloat = valueStr.count >= 3 ? max(20.0, baseSize - 2.5) : baseSize
            let textColor: CGColor = key.topNumberColor.map {
                CGColor(srgbRed: $0.red, green: $0.green, blue: $0.blue, alpha: $0.alpha)
            } ?? ringColor
            drawCenteredText(
                valueStr,
                fontSize: fontSize,
                center: CGPoint(x: artworkCenterX, y: 12.6),
                color: textColor,
                in: ctx
            )
        }
    }

    // MARK: - Center Slot

    private static func drawCenterSlot(
        key: TrioIconRenderKey,
        in ctx: CGContext,
        foreground: CGColor,
        manualColor: CGColor
    ) {
        let center = CGPoint(x: artworkCenterX, y: batteryCenterY)
        switch key.centerSlot {
        case .fanGlyph:
            let tint = key.isManualOverride ? manualColor : foreground
            drawSymbol(
                names: ["fanblades.fill"],
                pointSize: 45.0,
                center: center,
                color: tint,
                in: ctx
            )
        case .powerWatts, .batteryPercent, .fanPercent:
            let text = key.centerText
            let count = text.count
            let fontSize: CGFloat
            if count >= 4 {
                fontSize = 29.0
            } else if count == 3 {
                fontSize = 35.5
            } else {
                fontSize = 44.0
            }
            let tint = (key.centerSlot == .fanPercent && key.isManualOverride) ? manualColor : foreground
            drawCenteredText(text, fontSize: fontSize, center: center, color: tint, in: ctx)
        }
    }

    // MARK: - Bottom Fan Speed Indicator

    private static func drawBottomIndicator(
        key: TrioIconRenderKey,
        in ctx: CGContext,
        foreground: CGColor,
        manualColor: CGColor
    ) {
        let customBottomColor: CGColor? = key.bottomArcColor.map {
            CGColor(srgbRed: $0.red, green: $0.green, blue: $0.blue, alpha: $0.alpha)
        }
        let inactive = foreground.copy(alpha: inactiveTrackAlpha) ?? foreground
        let active = customBottomColor ?? (key.isManualOverride ? manualColor : foreground)
        let pct = Double(key.fanPercentage) / 100.0

        switch key.bottomStyle {
        case .hidden:
            return
        case .dots:
            let litCount: Int = {
                if key.fanPercentage <= 2 { return 0 }
                if key.fanPercentage <= 28 { return 1 }
                if key.fanPercentage <= 56 { return 2 }
                if key.fanPercentage <= 84 { return 3 }
                return 4
            }()
            for (idx, pt) in bottomDots.enumerated() {
                ctx.setFillColor(idx < litCount ? active : inactive)
                ctx.fillEllipse(in: CGRect(
                    x: pt.x - bottomDotRadius,
                    y: pt.y - bottomDotRadius,
                    width: bottomDotRadius * 2.0,
                    height: bottomDotRadius * 2.0
                ))
            }
        case .arc:
            let trackColor = foreground.copy(alpha: 0.30) ?? inactive
            let track = CGMutablePath()
            track.addArc(
                center: CGPoint(x: artworkCenterX, y: batteryCenterY),
                radius: bottomArcRadius,
                startAngle: bottomArcStart,
                endAngle: bottomArcEnd,
                clockwise: true
            )
            ctx.setLineWidth(bottomArcLineWidth)
            ctx.setStrokeColor(trackColor)
            ctx.addPath(track)
            ctx.strokePath()

            let clamped = max(0.0, min(1.0, pct))
            if clamped > 0.01 {
                let sweep = bottomArcStart - bottomArcEnd
                let endAngle = bottomArcStart - sweep * CGFloat(clamped)
                let fill = CGMutablePath()
                fill.addArc(
                    center: CGPoint(x: artworkCenterX, y: batteryCenterY),
                    radius: bottomArcRadius,
                    startAngle: bottomArcStart,
                    endAngle: endAngle,
                    clockwise: true
                )
                let railColor = customBottomColor ?? manualColor
                ctx.saveGState()
                ctx.setShadow(offset: .zero, blur: 6.0, color: railColor.copy(alpha: 0.75))
                ctx.setLineWidth(bottomArcLineWidth)
                ctx.setStrokeColor(railColor)
                ctx.addPath(fill)
                ctx.strokePath()
                ctx.restoreGState()
            }
        }
    }

    // MARK: - Geometry & Drawing Primitives

    private static func splitFillProgress(_ progress: Double, hasTopGap: Bool, topGapWidth: CGFloat) -> Double {
        let clamped = max(0.0, min(1.0, progress.isFinite ? progress : 0.0))
        guard hasTopGap, topGapWidth > 0 else { return clamped }
        let arcLen = batteryRadius * batterySweep
        let gap = min(0.9, max(0.0, Double(topGapWidth / arcLen)))
        let visibleLen = 1.0 - gap
        let visCoord = min(visibleLen, clamped * visibleLen)
        let halfVis = visibleLen / 2.0
        return visCoord <= halfVis ? visCoord : (visCoord + gap)
    }

    private static func singleArc(center: CGPoint, radius: CGFloat, startAngle: CGFloat, endAngle: CGFloat) -> CGPath {
        let sub = CGMutablePath()
        sub.addArc(center: center, radius: radius, startAngle: startAngle, endAngle: endAngle, clockwise: false)
        return sub
    }

    private static func batteryArc(from start: Double, to end: Double, hasTopGap: Bool, topGapWidth: CGFloat) -> CGPath {
        let s = max(0.0, min(1.0, start))
        let e = max(0.0, min(1.0, end))
        let path = CGMutablePath()
        guard e > s else { return path }
        let center = CGPoint(x: artworkCenterX, y: batteryCenterY)

        guard hasTopGap, topGapWidth > 0 else {
            path.addPath(singleArc(
                center: center,
                radius: batteryRadius,
                startAngle: batteryStart + batterySweep * CGFloat(s),
                endAngle: batteryStart + batterySweep * CGFloat(e)
            ))
            return path
        }

        let arcLen = batteryRadius * batterySweep
        let gapFrac = min(0.9, max(0.0, Double(topGapWidth / arcLen)))
        let gapStart = (1.0 - gapFrac) / 2.0
        let gapEnd = gapStart + gapFrac

        let firstEnd = min(e, gapStart)
        if firstEnd > s {
            path.addPath(singleArc(
                center: center,
                radius: batteryRadius,
                startAngle: batteryStart + batterySweep * CGFloat(s),
                endAngle: batteryStart + batterySweep * CGFloat(firstEnd)
            ))
        }

        let secondStart = max(s, gapEnd)
        if e > secondStart {
            path.addPath(singleArc(
                center: center,
                radius: batteryRadius,
                startAngle: batteryStart + batterySweep * CGFloat(secondStart),
                endAngle: batteryStart + batterySweep * CGFloat(e)
            ))
        }
        return path
    }

    private static func chargingBoltPath(scale: CGFloat) -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 62.1, y: 2.2))
        path.addQuadCurve(to: CGPoint(x: 62.6, y: 3.3), control: CGPoint(x: 62.8, y: 2.5))
        path.addLine(to: CGPoint(x: 61.2, y: 7.8))
        path.addLine(to: CGPoint(x: 65.9, y: 7.8))
        path.addQuadCurve(to: CGPoint(x: 67.3, y: 8.6), control: CGPoint(x: 66.9, y: 7.8))
        path.addQuadCurve(to: CGPoint(x: 67.0, y: 10.0), control: CGPoint(x: 67.6, y: 9.3))
        path.addLine(to: CGPoint(x: 57.0, y: 21.3))
        path.addQuadCurve(to: CGPoint(x: 55.6, y: 21.6), control: CGPoint(x: 56.4, y: 22.0))
        path.addQuadCurve(to: CGPoint(x: 55.3, y: 20.5), control: CGPoint(x: 55.0, y: 21.3))
        path.addLine(to: CGPoint(x: 57.4, y: 14.1))
        path.addLine(to: CGPoint(x: 52.9, y: 14.1))
        path.addQuadCurve(to: CGPoint(x: 51.6, y: 13.3), control: CGPoint(x: 52.0, y: 14.1))
        path.addQuadCurve(to: CGPoint(x: 51.9, y: 12.0), control: CGPoint(x: 51.3, y: 12.6))
        path.addLine(to: CGPoint(x: 61.1, y: 2.7))
        path.addQuadCurve(to: CGPoint(x: 62.1, y: 2.2), control: CGPoint(x: 61.6, y: 2.1))
        path.closeSubpath()

        let pivot = CGPoint(x: artworkCenterX, y: 2.1)
        var transform = CGAffineTransform(
            a: scale,
            b: 0,
            c: 0,
            d: scale,
            tx: pivot.x * (1.0 - scale),
            ty: pivot.y * (1.0 - scale)
        )
        return path.copy(using: &transform) ?? path
    }

    private static func roundedBoldFont(size: CGFloat) -> NSFont {
        let base = NSFont.monospacedDigitSystemFont(ofSize: size, weight: .bold)
        if let desc = base.fontDescriptor.withDesign(.rounded),
           let rounded = NSFont(descriptor: desc, size: size) {
            return rounded
        }
        return base
    }

    private static func drawCenteredText(
        _ string: String,
        fontSize: CGFloat,
        center: CGPoint,
        color: CGColor,
        in ctx: CGContext
    ) {
        let nsColor = NSColor(cgColor: color) ?? .labelColor
        let attr = NSAttributedString(
            string: string,
            attributes: [
                .font: roundedBoldFont(size: fontSize),
                .foregroundColor: nsColor
            ]
        )
        let line = CTLineCreateWithAttributedString(attr)
        let bounds = CTLineGetBoundsWithOptions(line, [.useGlyphPathBounds])

        ctx.saveGState()
        ctx.setFillColor(color)
        ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        ctx.textPosition = CGPoint(
            x: center.x - bounds.midX,
            y: center.y + bounds.midY
        )
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }

    private static func drawSymbol(
        names: [String],
        pointSize: CGFloat,
        center: CGPoint,
        color: CGColor,
        in ctx: CGContext
    ) {
        let nsColor = NSColor(cgColor: color) ?? .labelColor
        let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .semibold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [nsColor]))
        guard let rawImg = names.lazy.compactMap({ NSImage(systemSymbolName: $0, accessibilityDescription: nil) }).first,
              let symbol = rawImg.withSymbolConfiguration(config) else {
            return
        }

        ctx.saveGState()
        let gc = NSGraphicsContext(cgContext: ctx, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = gc
        ctx.scaleBy(x: 1, y: -1)

        let size = symbol.size
        let rect = CGRect(
            x: center.x - size.width / 2.0,
            y: -(center.y + size.height / 2.0),
            width: size.width,
            height: size.height
        )
        symbol.draw(in: rect)

        NSGraphicsContext.restoreGraphicsState()
        ctx.restoreGState()
    }
}
