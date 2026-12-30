import Foundation

public enum TrackpadEdge: String, Codable, CaseIterable, Identifiable, Sendable {
    case left
    case right
    case top
    case bottom

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .left: return L("Left Edge", "左邊緣")
        case .right: return L("Right Edge", "右邊緣")
        case .top: return L("Top Edge", "頂部邊緣")
        case .bottom: return L("Bottom Edge", "底部邊緣")
        }
    }
}

public enum TrackpadCorner: String, Codable, CaseIterable, Identifiable, Sendable {
    case topLeft
    case topRight
    case bottomLeft
    case bottomRight

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .topLeft: return L("Top Left", "左上角")
        case .topRight: return L("Top Right", "右上角")
        case .bottomLeft: return L("Bottom Left", "左下角")
        case .bottomRight: return L("Bottom Right", "右下角")
        }
    }
}

public enum TrackpadCornerAction: String, Codable, CaseIterable, Identifiable, Sendable {
    case none
    case mute
    case playPause
    case missionControl
    case lockScreen
    case showDesktop
    case appExpose
    case notificationCenter
    case screenshot
    case sleepDisplay
    case nextTrack
    case previousTrack

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .none: return L("Off", "關閉")
        case .mute: return L("Mute Audio", "靜音")
        case .playPause: return L("Play / Pause", "播放／暫停")
        case .missionControl: return L("Mission Control", "指揮中心")
        case .lockScreen: return L("Lock Screen", "鎖定螢幕")
        case .showDesktop: return L("Show Desktop", "顯示桌面")
        case .appExpose: return L("App Exposé", "應用程式 Exposé")
        case .notificationCenter: return L("Notification Center", "通知中心")
        case .screenshot: return L("Screenshot", "螢幕截圖")
        case .sleepDisplay: return L("Sleep Display", "關閉顯示器")
        case .nextTrack: return L("Next Track", "下一首曲目")
        case .previousTrack: return L("Previous Track", "上一首曲目")
        }
    }

    public var symbolName: String {
        switch self {
        case .none: return "minus.circle"
        case .mute: return "speaker.slash.fill"
        case .playPause: return "playpause.fill"
        case .missionControl: return "squares.leading.rectangle"
        case .lockScreen: return "lock.fill"
        case .showDesktop: return "menubar.dock.rectangle"
        case .appExpose: return "rectangle.3.group"
        case .notificationCenter: return "bell.badge.fill"
        case .screenshot: return "camera.viewfinder"
        case .sleepDisplay: return "moon.zzz.fill"
        case .nextTrack: return "forward.fill"
        case .previousTrack: return "backward.fill"
        }
    }
}

public enum TrackpadActiveArea: String, Codable, CaseIterable, Identifiable, Sendable {
    case full
    case bottomThreeQuarters
    case bottomHalf
    case bottomQuarter

    public var id: String { rawValue }

    public var maxY: Float {
        switch self {
        case .full: return 1.0
        case .bottomThreeQuarters: return 0.75
        case .bottomHalf: return 0.50
        case .bottomQuarter: return 0.25
        }
    }

    public var title: String {
        switch self {
        case .full: return L("Full Height", "全高")
        case .bottomThreeQuarters: return L("Bottom 75%", "底部 75%")
        case .bottomHalf: return L("Bottom 50%", "底部 50%")
        case .bottomQuarter: return L("Bottom 25%", "底部 25%")
        }
    }
}

public enum TrackpadRequiredModifier: String, Codable, CaseIterable, Identifiable, Sendable {
    case none
    case fn
    case option

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .none: return L("None", "無")
        case .fn: return L("Fn (Globe)", "Fn（地球儀）")
        case .option: return L("Option (⌥)", "Option (⌥)")
        }
    }
}

public enum TrackpadHapticStrength: String, Codable, CaseIterable, Identifiable, Sendable {
    case off
    case light
    case medium
    case strong

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .off: return L("Off", "關閉")
        case .light: return L("Light", "輕微")
        case .medium: return L("Medium", "中等")
        case .strong: return L("Strong", "強烈")
        }
    }
}

public enum TrackpadBottomEdgeMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case mediaScrub
    case trackSkip

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .mediaScrub: return L("Scrub Playback", "拖動播放進度")
        case .trackSkip: return L("Skip Tracks", "切換曲目")
        }
    }
}

public struct TrackpadGestureSettings: Codable, Equatable, Sendable {
    public var isEnabled: Bool
    public var volumeEdgeEnabled: Bool
    public var brightnessEdgeEnabled: Bool
    public var keyboardLightEdgeEnabled: Bool
    public var mediaStripEnabled: Bool
    public var bottomEdgeMode: TrackpadBottomEdgeMode
    public var bottomDoubleTapPlayPause: Bool
    public var swapSides: Bool
    public var preciseSliding: Bool
    public var pointerHold: Bool
    public var activeArea: TrackpadActiveArea
    public var requireModifier: TrackpadRequiredModifier
    public var hapticStrength: TrackpadHapticStrength
    public var edgeWidth: Double
    public var sensitivity: Double
    public var topLeftAction: TrackpadCornerAction
    public var topRightAction: TrackpadCornerAction
    public var bottomLeftAction: TrackpadCornerAction
    public var bottomRightAction: TrackpadCornerAction

    public init(
        isEnabled: Bool = false,
        volumeEdgeEnabled: Bool = true,
        brightnessEdgeEnabled: Bool = true,
        keyboardLightEdgeEnabled: Bool = true,
        mediaStripEnabled: Bool = true,
        bottomEdgeMode: TrackpadBottomEdgeMode = .mediaScrub,
        bottomDoubleTapPlayPause: Bool = false,
        swapSides: Bool = false,
        preciseSliding: Bool = false,
        pointerHold: Bool = true,
        activeArea: TrackpadActiveArea = .full,
        requireModifier: TrackpadRequiredModifier = .none,
        hapticStrength: TrackpadHapticStrength = .medium,
        edgeWidth: Double = 0.05,
        sensitivity: Double = 1.0,
        topLeftAction: TrackpadCornerAction = .missionControl,
        topRightAction: TrackpadCornerAction = .mute,
        bottomLeftAction: TrackpadCornerAction = .lockScreen,
        bottomRightAction: TrackpadCornerAction = .none
    ) {
        self.isEnabled = isEnabled
        self.volumeEdgeEnabled = volumeEdgeEnabled
        self.brightnessEdgeEnabled = brightnessEdgeEnabled
        self.keyboardLightEdgeEnabled = keyboardLightEdgeEnabled
        self.mediaStripEnabled = mediaStripEnabled
        self.bottomEdgeMode = bottomEdgeMode
        self.bottomDoubleTapPlayPause = bottomDoubleTapPlayPause
        self.swapSides = swapSides
        self.preciseSliding = preciseSliding
        self.pointerHold = pointerHold
        self.activeArea = activeArea
        self.requireModifier = requireModifier
        self.hapticStrength = hapticStrength
        self.edgeWidth = min(max(edgeWidth, 0.04), 0.24)
        self.sensitivity = min(max(sensitivity, 0.5), 2.0)
        self.topLeftAction = topLeftAction
        self.topRightAction = topRightAction
        self.bottomLeftAction = bottomLeftAction
        self.bottomRightAction = bottomRightAction
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            isEnabled: try c.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? false,
            volumeEdgeEnabled: try c.decodeIfPresent(Bool.self, forKey: .volumeEdgeEnabled) ?? true,
            brightnessEdgeEnabled: try c.decodeIfPresent(Bool.self, forKey: .brightnessEdgeEnabled) ?? true,
            keyboardLightEdgeEnabled: try c.decodeIfPresent(Bool.self, forKey: .keyboardLightEdgeEnabled) ?? true,
            mediaStripEnabled: try c.decodeIfPresent(Bool.self, forKey: .mediaStripEnabled) ?? true,
            bottomEdgeMode: try c.decodeIfPresent(TrackpadBottomEdgeMode.self, forKey: .bottomEdgeMode) ?? .mediaScrub,
            bottomDoubleTapPlayPause: try c.decodeIfPresent(Bool.self, forKey: .bottomDoubleTapPlayPause) ?? false,
            swapSides: try c.decodeIfPresent(Bool.self, forKey: .swapSides) ?? false,
            preciseSliding: try c.decodeIfPresent(Bool.self, forKey: .preciseSliding) ?? false,
            pointerHold: try c.decodeIfPresent(Bool.self, forKey: .pointerHold) ?? true,
            activeArea: try c.decodeIfPresent(TrackpadActiveArea.self, forKey: .activeArea) ?? .full,
            requireModifier: try c.decodeIfPresent(TrackpadRequiredModifier.self, forKey: .requireModifier) ?? .none,
            hapticStrength: try c.decodeIfPresent(TrackpadHapticStrength.self, forKey: .hapticStrength) ?? .medium,
            edgeWidth: try c.decodeIfPresent(Double.self, forKey: .edgeWidth) ?? 0.05,
            sensitivity: try c.decodeIfPresent(Double.self, forKey: .sensitivity) ?? 1.0,
            topLeftAction: try c.decodeIfPresent(TrackpadCornerAction.self, forKey: .topLeftAction) ?? .missionControl,
            topRightAction: try c.decodeIfPresent(TrackpadCornerAction.self, forKey: .topRightAction) ?? .mute,
            bottomLeftAction: try c.decodeIfPresent(TrackpadCornerAction.self, forKey: .bottomLeftAction) ?? .lockScreen,
            bottomRightAction: try c.decodeIfPresent(TrackpadCornerAction.self, forKey: .bottomRightAction) ?? .none
        )
    }

    public func action(for corner: TrackpadCorner) -> TrackpadCornerAction {
        switch corner {
        case .topLeft: return topLeftAction
        case .topRight: return topRightAction
        case .bottomLeft: return bottomLeftAction
        case .bottomRight: return bottomRightAction
        }
    }

    public mutating func setAction(_ action: TrackpadCornerAction, for corner: TrackpadCorner) {
        switch corner {
        case .topLeft: topLeftAction = action
        case .topRight: topRightAction = action
        case .bottomLeft: bottomLeftAction = action
        case .bottomRight: bottomRightAction = action
        }
    }

    public func isVolumeEdge(_ edge: TrackpadEdge) -> Bool {
        swapSides ? (edge == .left) : (edge == .right)
    }

    public func isBrightnessEdge(_ edge: TrackpadEdge) -> Bool {
        swapSides ? (edge == .right) : (edge == .left)
    }
}

public struct TrackpadTouchPoint: Sendable, Equatable {
    public let identifier: Int32
    public let x: Float
    public let y: Float
    public let isActive: Bool

    public init(identifier: Int32, x: Float, y: Float, isActive: Bool = true) {
        self.identifier = identifier
        self.x = x
        self.y = y
        self.isActive = isActive
    }
}

public struct TrackpadModifierState: Sendable, Equatable {
    public let fn: Bool
    public let option: Bool
    public let shift: Bool

    public init(fn: Bool = false, option: Bool = false, shift: Bool = false) {
        self.fn = fn
        self.option = option
        self.shift = shift
    }

    public static let none = TrackpadModifierState()
}

public struct TrackpadFrameInput: Sendable, Equatable {
    public let timestamp: TimeInterval
    public let touches: [TrackpadTouchPoint]
    public let modifiers: TrackpadModifierState

    public init(
        timestamp: TimeInterval,
        touches: [TrackpadTouchPoint],
        modifiers: TrackpadModifierState = .none
    ) {
        self.timestamp = timestamp
        self.touches = touches
        self.modifiers = modifiers
    }
}

public enum TrackpadGestureAction: Sendable, Equatable {
    case volumeStep(delta: Int, fine: Bool)
    case brightnessStep(delta: Int, fine: Bool)
    case keyboardLightStep(delta: Int, fine: Bool)
    case mediaScrub(fractionDelta: Double, fallbackSeconds: TimeInterval, fine: Bool, haptic: Bool)
    case nextTrack
    case previousTrack
    case playPause
    case cornerAction(TrackpadCorner, TrackpadCornerAction)

    public var summaryText: String {
        switch self {
        case let .volumeStep(delta, fine):
            return (delta > 0 ? L("Volume Up", "調高音量") : L("Volume Down", "調低音量")) + (fine ? L(" (Fine)", "（微調）") : "")
        case let .brightnessStep(delta, fine):
            return (delta > 0 ? L("Brightness Up", "調高亮度") : L("Brightness Down", "調低亮度")) + (fine ? L(" (Fine)", "（微調）") : "")
        case let .keyboardLightStep(delta, fine):
            return (delta > 0 ? L("Keyboard Light Up", "調高鍵盤背光") : L("Keyboard Light Down", "調低鍵盤背光")) + (fine ? L(" (Fine)", "（微調）") : "")
        case let .mediaScrub(fractionDelta, _, fine, _):
            return (fractionDelta >= 0 ? L("Seek Forward", "快轉") : L("Seek Backward", "倒退")) + (fine ? L(" (Fine)", "（微調）") : "")
        case .nextTrack: return L("Next Track", "下一首曲目")
        case .previousTrack: return L("Previous Track", "上一首曲目")
        case .playPause: return L("Play / Pause", "播放／暫停")
        case let .cornerAction(corner, action):
            return "\(corner.title) · \(action.title)"
        }
    }

    public var associatedEdge: TrackpadEdge? {
        switch self {
        case .volumeStep, .brightnessStep, .keyboardLightStep, .mediaScrub, .nextTrack, .previousTrack, .playPause:
            return nil
        case .cornerAction:
            return nil
        }
    }
}

public enum TrackpadGesturePhase: Sendable, Equatable {
    case idle
    case edgeCandidate(edge: TrackpadEdge, fingerID: Int32, startX: Float, startY: Float, startTime: TimeInterval)
    case edgeSliding(edge: TrackpadEdge, fingerID: Int32, lastX: Float, lastY: Float, accumulator: Float, swipedMedia: Bool)
    case cornerCandidate(corner: TrackpadCorner, fingerID: Int32, startX: Float, startY: Float, startTime: TimeInterval)
    case suppressed
}

public struct TrackpadGestureEngine: Sendable {
    public static let cornerZoneSize: Float = 0.15
    public static let dragThreshold: Float = 0.014
    public static let tapMaxDuration: TimeInterval = 0.24
    public static let tapMaxTravel: Float = 0.045
    public static let doubleTapMaxInterval: TimeInterval = 0.36
    public static let standardStepDistance: Float = 0.055
    public static let fineStepDistance: Float = 0.032
    public static let mediaSwipeThreshold: Float = 0.14
    public static let scrubFullSpan: Double = 0.84
    public static let scrubFineScale: Double = 0.25
    public static let scrubFallbackDuration: TimeInterval = 180.0
    public static let scrubHapticFractionStep: Double = 0.02
    public static let scrubFineHapticFractionStep: Double = 0.005
    public static let scrubHapticMinInterval: TimeInterval = 0.022

    public static func scrubDelta(
        dx: Float,
        fine: Bool = false,
        sensitivity: Double = 1.0
    ) -> (fraction: Double, fallbackSeconds: TimeInterval) {
        let sens = min(max(sensitivity, 0.5), 2.0)
        let scale = (1.0 / scrubFullSpan) * sens * (fine ? scrubFineScale : 1.0)
        let fraction = Double(dx) * scale
        return (fraction, fraction * scrubFallbackDuration)
    }

    public static func scrubHapticDetentDelta(
        fractionDelta: Double,
        fine: Bool = false
    ) -> Float {
        guard fractionDelta != 0 else { return 0 }
        let fractionStep = fine ? scrubFineHapticFractionStep : scrubHapticFractionStep
        return Float(fractionDelta / fractionStep)
    }

    public private(set) var phase: TrackpadGesturePhase = .idle

    private var candidateMaxTravel: Float = 0
    private var lastCornerTap: (corner: TrackpadCorner, timestamp: TimeInterval)? = nil
    private var lastBottomTapTime: TimeInterval? = nil
    private var lastSlideTimestamp: TimeInterval? = nil
    private var lastScrubHapticTimestamp: TimeInterval? = nil
    private var smoothedSlideSpeed: Float = 0

    public init() {}

    public var isPointerHeld: Bool {
        if case .edgeSliding = phase { return true }
        return false
    }

    public mutating func reset() {
        phase = .idle
        candidateMaxTravel = 0
        lastCornerTap = nil
        lastBottomTapTime = nil
        lastSlideTimestamp = nil
        lastScrubHapticTimestamp = nil
        smoothedSlideSpeed = 0
    }

    public mutating func process(
        _ frame: TrackpadFrameInput,
        settings: TrackpadGestureSettings
    ) -> [TrackpadGestureAction] {
        guard settings.isEnabled else {
            reset()
            return []
        }

        let activeTouches = frame.touches.filter(\.isActive)

        if activeTouches.count > 1 {
            phase = .suppressed
            candidateMaxTravel = 0
            lastCornerTap = nil
            lastBottomTapTime = nil
            return []
        }

        guard let touch = activeTouches.first else {
            return handleAllFingersLifted(timestamp: frame.timestamp, settings: settings)
        }

        switch phase {
        case .suppressed:
            return []

        case .idle:
            beginTouch(touch, timestamp: frame.timestamp, settings: settings)
            return []

        case let .cornerCandidate(corner, fingerID, startX, startY, startTime):
            guard touch.identifier == fingerID else {
                phase = .suppressed
                candidateMaxTravel = 0
                return []
            }
            let dx = touch.x - startX
            let dy = touch.y - startY
            let dist = hypot(dx, dy)
            candidateMaxTravel = max(candidateMaxTravel, dist)

            guard dist >= Self.dragThreshold else { return [] }

            if let edge = adjacentSlideEdge(from: corner, dx: dx, dy: dy, startY: startY, settings: settings),
               isModifierSatisfied(frame.modifiers, required: settings.requireModifier) {
                phase = .edgeSliding(
                    edge: edge,
                    fingerID: fingerID,
                    lastX: startX,
                    lastY: startY,
                    accumulator: 0,
                    swipedMedia: false
                )
                candidateMaxTravel = 0
                lastCornerTap = nil
                lastSlideTimestamp = startTime
                lastScrubHapticTimestamp = nil
                smoothedSlideSpeed = 0
                return processEdgeSlide(touch: touch, timestamp: frame.timestamp, modifiers: frame.modifiers, settings: settings)
            }

            phase = .suppressed
            candidateMaxTravel = 0
            return []

        case let .edgeCandidate(edge, fingerID, startX, startY, startTime):
            guard touch.identifier == fingerID else {
                phase = .suppressed
                candidateMaxTravel = 0
                return []
            }
            let dx = touch.x - startX
            let dy = touch.y - startY
            let dist = hypot(dx, dy)
            candidateMaxTravel = max(candidateMaxTravel, dist)

            guard dist >= Self.dragThreshold else { return [] }

            let edgeLimit = Float(min(max(settings.edgeWidth, 0.04), 0.24)) + 0.03
            let stillInEdge: Bool = switch edge {
            case .left: touch.x <= edgeLimit
            case .right: touch.x >= 1.0 - edgeLimit
            case .top: touch.y >= 1.0 - edgeLimit
            case .bottom: touch.y <= edgeLimit
            }

            let aligned: Bool = switch edge {
            case .left, .right:
                (stillInEdge && abs(dy) >= abs(dx) * 0.35) || abs(dy) >= abs(dx) * 0.7
            case .top, .bottom:
                (stillInEdge && abs(dx) >= abs(dy) * 0.35) || abs(dx) >= abs(dy) * 0.7
            }

            guard aligned,
                  canSlide(edge: edge, settings: settings),
                  isModifierSatisfied(frame.modifiers, required: settings.requireModifier) else {
                phase = .suppressed
                candidateMaxTravel = 0
                return []
            }

            phase = .edgeSliding(
                edge: edge,
                fingerID: fingerID,
                lastX: startX,
                lastY: startY,
                accumulator: 0,
                swipedMedia: false
            )
            candidateMaxTravel = 0
            lastBottomTapTime = nil
            lastSlideTimestamp = startTime
            lastScrubHapticTimestamp = nil
            smoothedSlideSpeed = 0
            return processEdgeSlide(touch: touch, timestamp: frame.timestamp, modifiers: frame.modifiers, settings: settings)

        case .edgeSliding:
            return processEdgeSlide(touch: touch, timestamp: frame.timestamp, modifiers: frame.modifiers, settings: settings)
        }
    }

    private mutating func handleAllFingersLifted(
        timestamp: TimeInterval,
        settings: TrackpadGestureSettings
    ) -> [TrackpadGestureAction] {
        defer {
            phase = .idle
            candidateMaxTravel = 0
            lastSlideTimestamp = nil
            lastScrubHapticTimestamp = nil
            smoothedSlideSpeed = 0
        }

        switch phase {
        case let .cornerCandidate(corner, _, _, _, startTime):
            let duration = timestamp - startTime
            guard duration >= 0, duration <= Self.tapMaxDuration, candidateMaxTravel <= Self.tapMaxTravel else {
                lastCornerTap = nil
                return []
            }
            if let prev = lastCornerTap,
               prev.corner == corner,
               (timestamp - prev.timestamp) >= 0,
               (timestamp - prev.timestamp) <= Self.doubleTapMaxInterval {
                lastCornerTap = nil
                let action = settings.action(for: corner)
                return action == .none ? [] : [.cornerAction(corner, action)]
            } else {
                lastCornerTap = (corner, timestamp)
                return []
            }

        case let .edgeCandidate(edge, _, _, _, startTime):
            guard edge == .bottom, settings.bottomDoubleTapPlayPause else { return [] }
            let duration = timestamp - startTime
            guard duration >= 0, duration <= Self.tapMaxDuration, candidateMaxTravel <= Self.tapMaxTravel else {
                lastBottomTapTime = nil
                return []
            }
            if let prev = lastBottomTapTime,
               (timestamp - prev) >= 0,
               (timestamp - prev) <= Self.doubleTapMaxInterval {
                lastBottomTapTime = nil
                return [.playPause]
            } else {
                lastBottomTapTime = timestamp
                return []
            }

        case .idle, .edgeSliding, .suppressed:
            return []
        }
    }

    private mutating func beginTouch(
        _ touch: TrackpadTouchPoint,
        timestamp: TimeInterval,
        settings: TrackpadGestureSettings
    ) {
        candidateMaxTravel = 0

        if let corner = detectCorner(x: touch.x, y: touch.y),
           settings.action(for: corner) != .none {
            phase = .cornerCandidate(
                corner: corner,
                fingerID: touch.identifier,
                startX: touch.x,
                startY: touch.y,
                startTime: timestamp
            )
            return
        }

        if let edge = detectEdge(x: touch.x, y: touch.y, settings: settings) {
            phase = .edgeCandidate(
                edge: edge,
                fingerID: touch.identifier,
                startX: touch.x,
                startY: touch.y,
                startTime: timestamp
            )
            return
        }

        phase = .suppressed
    }

    private mutating func processEdgeSlide(
        touch: TrackpadTouchPoint,
        timestamp: TimeInterval,
        modifiers: TrackpadModifierState,
        settings: TrackpadGestureSettings
    ) -> [TrackpadGestureAction] {
        guard case let .edgeSliding(edge, fingerID, lastX, lastY, accumulator, swipedMedia) = phase else {
            return []
        }

        guard touch.identifier == fingerID,
              isModifierSatisfied(modifiers, required: settings.requireModifier) else {
            phase = .suppressed
            return []
        }

        let dx = touch.x - lastX
        let dy = touch.y - lastY
        let dt = lastSlideTimestamp.map { timestamp - $0 } ?? 0
        lastSlideTimestamp = timestamp
        if dt > 0.001, dt < 0.5 {
            let axisDelta = (edge == .left || edge == .right) ? abs(dy) : abs(dx)
            let instantSpeed = axisDelta / Float(dt)
            if smoothedSlideSpeed == 0 {
                smoothedSlideSpeed = instantSpeed
            } else {
                smoothedSlideSpeed = smoothedSlideSpeed * 0.55 + instantSpeed * 0.45
            }
        } else if dt >= 0.5 {
            smoothedSlideSpeed = 0
        }
        let fine = settings.preciseSliding || (modifiers.shift && modifiers.option)
        let sens = Float(min(max(settings.sensitivity, 0.5), 2.0))
        let stepDistance = (fine ? Self.fineStepDistance : Self.standardStepDistance) / sens
        var actions: [TrackpadGestureAction] = []

        switch edge {
        case .left, .right:
            var acc = accumulator + dy
            while abs(acc) >= stepDistance {
                let delta = acc > 0 ? 1 : -1
                acc -= Float(delta) * stepDistance
                if settings.isVolumeEdge(edge) {
                    actions.append(.volumeStep(delta: delta, fine: fine))
                } else {
                    actions.append(.brightnessStep(delta: delta, fine: fine))
                }
            }
            phase = .edgeSliding(
                edge: edge,
                fingerID: fingerID,
                lastX: touch.x,
                lastY: touch.y,
                accumulator: acc,
                swipedMedia: swipedMedia
            )

        case .top:
            var acc = accumulator + dx
            while abs(acc) >= stepDistance {
                let delta = acc > 0 ? 1 : -1
                acc -= Float(delta) * stepDistance
                actions.append(.keyboardLightStep(delta: delta, fine: fine))
            }
            phase = .edgeSliding(
                edge: edge,
                fingerID: fingerID,
                lastX: touch.x,
                lastY: touch.y,
                accumulator: acc,
                swipedMedia: swipedMedia
            )

        case .bottom:
            switch settings.bottomEdgeMode {
            case .mediaScrub:
                var hapticAcc = accumulator
                if abs(dx) > 0.0002 {
                    let delta = Self.scrubDelta(
                        dx: dx,
                        fine: fine,
                        sensitivity: settings.sensitivity
                    )
                    let detentDelta = Self.scrubHapticDetentDelta(
                        fractionDelta: delta.fraction,
                        fine: fine
                    )
                    if (hapticAcc > 0 && detentDelta < 0) || (hapticAcc < 0 && detentDelta > 0) {
                        hapticAcc = 0
                    }
                    hapticAcc += detentDelta
                    var shouldHaptic = false
                    if abs(hapticAcc) >= 1.0 {
                        let elapsed = lastScrubHapticTimestamp.map { timestamp - $0 } ?? .infinity
                        if elapsed >= Self.scrubHapticMinInterval {
                            shouldHaptic = true
                            lastScrubHapticTimestamp = timestamp
                            hapticAcc = hapticAcc.truncatingRemainder(dividingBy: 1.0)
                        } else {
                            hapticAcc = hapticAcc > 0 ? 1.0 : -1.0
                        }
                    }
                    actions.append(.mediaScrub(
                        fractionDelta: delta.fraction,
                        fallbackSeconds: delta.fallbackSeconds,
                        fine: fine,
                        haptic: shouldHaptic
                    ))
                }
                phase = .edgeSliding(
                    edge: edge,
                    fingerID: fingerID,
                    lastX: touch.x,
                    lastY: touch.y,
                    accumulator: hapticAcc,
                    swipedMedia: swipedMedia
                )
            case .trackSkip:
                let acc = accumulator + dx
                let threshold = Self.mediaSwipeThreshold / sens
                var didSwipe = swipedMedia
                if !didSwipe && abs(acc) >= threshold {
                    actions.append(acc > 0 ? .nextTrack : .previousTrack)
                    didSwipe = true
                }
                phase = .edgeSliding(
                    edge: edge,
                    fingerID: fingerID,
                    lastX: touch.x,
                    lastY: touch.y,
                    accumulator: acc,
                    swipedMedia: didSwipe
                )
            }
        }

        return actions
    }

    private func detectCorner(x: Float, y: Float) -> TrackpadCorner? {
        let c = Self.cornerZoneSize
        if x <= c && y >= 1.0 - c { return .topLeft }
        if x >= 1.0 - c && y >= 1.0 - c { return .topRight }
        if x <= c && y <= c { return .bottomLeft }
        if x >= 1.0 - c && y <= c { return .bottomRight }
        return nil
    }

    private func detectEdge(x: Float, y: Float, settings: TrackpadGestureSettings) -> TrackpadEdge? {
        let w = Float(min(max(settings.edgeWidth, 0.04), 0.24))
        var candidates: [(TrackpadEdge, Float)] = []

        if x <= w, y <= settings.activeArea.maxY, canSlide(edge: .left, settings: settings) {
            candidates.append((.left, x))
        }
        if x >= 1.0 - w, y <= settings.activeArea.maxY, canSlide(edge: .right, settings: settings) {
            candidates.append((.right, 1.0 - x))
        }
        if y >= 1.0 - w, settings.keyboardLightEdgeEnabled {
            candidates.append((.top, 1.0 - y))
        }
        if y <= w, (settings.mediaStripEnabled || settings.bottomDoubleTapPlayPause) {
            candidates.append((.bottom, y))
        }

        return candidates.min(by: { $0.1 < $1.1 })?.0
    }

    private func adjacentSlideEdge(
        from corner: TrackpadCorner,
        dx: Float,
        dy: Float,
        startY: Float,
        settings: TrackpadGestureSettings
    ) -> TrackpadEdge? {
        let vertical: TrackpadEdge = (corner == .topLeft || corner == .bottomLeft) ? .left : .right
        let horizontal: TrackpadEdge = (corner == .topLeft || corner == .topRight) ? .top : .bottom

        if abs(dy) >= abs(dx) {
            if startY <= settings.activeArea.maxY && canSlide(edge: vertical, settings: settings) {
                return vertical
            }
        } else {
            if canSlide(edge: horizontal, settings: settings) {
                return horizontal
            }
        }
        return nil
    }

    private func canSlide(edge: TrackpadEdge, settings: TrackpadGestureSettings) -> Bool {
        switch edge {
        case .left:
            return settings.swapSides ? settings.volumeEdgeEnabled : settings.brightnessEdgeEnabled
        case .right:
            return settings.swapSides ? settings.brightnessEdgeEnabled : settings.volumeEdgeEnabled
        case .top:
            return settings.keyboardLightEdgeEnabled
        case .bottom:
            return settings.mediaStripEnabled
        }
    }

    private func isModifierSatisfied(
        _ modifiers: TrackpadModifierState,
        required: TrackpadRequiredModifier
    ) -> Bool {
        switch required {
        case .none: return true
        case .fn: return modifiers.fn
        case .option: return modifiers.option
        }
    }
}
