import Foundation

public enum TrackpadEdge: String, Codable, CaseIterable, Identifiable, Sendable {
    case left
    case right
    case top
    case bottom

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .left: return "Left Edge"
        case .right: return "Right Edge"
        case .top: return "Top Edge"
        case .bottom: return "Bottom Edge"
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
        case .topLeft: return "Top Left"
        case .topRight: return "Top Right"
        case .bottomLeft: return "Bottom Left"
        case .bottomRight: return "Bottom Right"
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
        case .none: return "Off"
        case .mute: return "Mute Audio"
        case .playPause: return "Play / Pause"
        case .missionControl: return "Mission Control"
        case .lockScreen: return "Lock Screen"
        case .showDesktop: return "Show Desktop"
        case .appExpose: return "App Exposé"
        case .notificationCenter: return "Notification Center"
        case .screenshot: return "Screenshot"
        case .sleepDisplay: return "Sleep Display"
        case .nextTrack: return "Next Track"
        case .previousTrack: return "Previous Track"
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
        case .full: return "Full Height"
        case .bottomThreeQuarters: return "Bottom 75%"
        case .bottomHalf: return "Bottom 50%"
        case .bottomQuarter: return "Bottom 25%"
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
        case .none: return "None"
        case .fn: return "Fn (Globe)"
        case .option: return "Option (⌥)"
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
        case .off: return "Off"
        case .light: return "Light"
        case .medium: return "Medium"
        case .strong: return "Strong"
        }
    }
}

public struct TrackpadGestureSettings: Codable, Equatable, Sendable {
    public var isEnabled: Bool
    public var volumeEdgeEnabled: Bool
    public var brightnessEdgeEnabled: Bool
    public var keyboardLightEdgeEnabled: Bool
    public var mediaStripEnabled: Bool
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
    case nextTrack
    case previousTrack
    case playPause
    case cornerAction(TrackpadCorner, TrackpadCornerAction)

    public var summaryText: String {
        switch self {
        case let .volumeStep(delta, fine):
            return (delta > 0 ? "Volume Up" : "Volume Down") + (fine ? " (Fine)" : "")
        case let .brightnessStep(delta, fine):
            return (delta > 0 ? "Brightness Up" : "Brightness Down") + (fine ? " (Fine)" : "")
        case let .keyboardLightStep(delta, fine):
            return (delta > 0 ? "Keyboard Light Up" : "Keyboard Light Down") + (fine ? " (Fine)" : "")
        case .nextTrack: return "Next Track"
        case .previousTrack: return "Previous Track"
        case .playPause: return "Play / Pause"
        case let .cornerAction(corner, action):
            return "\(corner.title) · \(action.title)"
        }
    }

    public var associatedEdge: TrackpadEdge? {
        switch self {
        case .volumeStep, .brightnessStep, .keyboardLightStep, .nextTrack, .previousTrack, .playPause:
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

    public private(set) var phase: TrackpadGesturePhase = .idle

    private var candidateMaxTravel: Float = 0
    private var lastCornerTap: (corner: TrackpadCorner, timestamp: TimeInterval)? = nil
    private var lastBottomTapTime: TimeInterval? = nil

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

        case let .cornerCandidate(corner, fingerID, startX, startY, _):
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
                return processEdgeSlide(touch: touch, modifiers: frame.modifiers, settings: settings)
            }

            phase = .suppressed
            candidateMaxTravel = 0
            return []

        case let .edgeCandidate(edge, fingerID, startX, startY, _):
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
            return processEdgeSlide(touch: touch, modifiers: frame.modifiers, settings: settings)

        case .edgeSliding:
            return processEdgeSlide(touch: touch, modifiers: frame.modifiers, settings: settings)
        }
    }

    private mutating func handleAllFingersLifted(
        timestamp: TimeInterval,
        settings: TrackpadGestureSettings
    ) -> [TrackpadGestureAction] {
        defer {
            phase = .idle
            candidateMaxTravel = 0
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
