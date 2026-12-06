import XCTest
@testable import MacFanController

final class TrackpadGestureTests: XCTestCase {
    private func enabledSettings(_ configure: (inout TrackpadGestureSettings) -> Void = { _ in }) -> TrackpadGestureSettings {
        var s = TrackpadGestureSettings(isEnabled: true)
        configure(&s)
        return s
    }

    private func touch(_ id: Int32 = 1, x: Float, y: Float, active: Bool = true) -> TrackpadTouchPoint {
        TrackpadTouchPoint(identifier: id, x: x, y: y, isActive: active)
    }

    private func frame(
        _ t: TimeInterval,
        touches: [TrackpadTouchPoint],
        modifiers: TrackpadModifierState = .none
    ) -> TrackpadFrameInput {
        TrackpadFrameInput(timestamp: t, touches: touches, modifiers: modifiers)
    }

    func testLeftEdgeBrightnessSlideUpAndDown() {
        var engine = TrackpadGestureEngine()
        let settings = enabledSettings()

        XCTAssertEqual(engine.process(frame(0.0, touches: [touch(x: 0.03, y: 0.30)]), settings: settings), [])
        XCTAssertFalse(engine.isPointerHeld)

        let upActions = engine.process(frame(0.05, touches: [touch(x: 0.03, y: 0.36)]), settings: settings)
        XCTAssertEqual(upActions, [.brightnessStep(delta: 1, fine: false)])
        XCTAssertTrue(engine.isPointerHeld)

        let downActions = engine.process(frame(0.10, touches: [touch(x: 0.03, y: 0.24)]), settings: settings)
        XCTAssertEqual(downActions, [.brightnessStep(delta: -1, fine: false), .brightnessStep(delta: -1, fine: false)])

        XCTAssertEqual(engine.process(frame(0.15, touches: []), settings: settings), [])
        XCTAssertEqual(engine.phase, .idle)
        XCTAssertFalse(engine.isPointerHeld)
    }

    func testRightEdgeVolumeSlideUpAndDown() {
        var engine = TrackpadGestureEngine()
        let settings = enabledSettings()

        _ = engine.process(frame(0.0, touches: [touch(x: 0.97, y: 0.40)]), settings: settings)
        let up = engine.process(frame(0.04, touches: [touch(x: 0.97, y: 0.46)]), settings: settings)
        XCTAssertEqual(up, [.volumeStep(delta: 1, fine: false)])
        XCTAssertTrue(engine.isPointerHeld)

        let down = engine.process(frame(0.08, touches: [touch(x: 0.97, y: 0.40)]), settings: settings)
        XCTAssertEqual(down, [.volumeStep(delta: -1, fine: false)])
    }

    func testSwapSidesReversesVolumeAndBrightness() {
        var engine = TrackpadGestureEngine()
        let settings = enabledSettings { $0.swapSides = true }

        _ = engine.process(frame(0.0, touches: [touch(x: 0.03, y: 0.40)]), settings: settings)
        let leftActions = engine.process(frame(0.05, touches: [touch(x: 0.03, y: 0.46)]), settings: settings)
        XCTAssertEqual(leftActions, [.volumeStep(delta: 1, fine: false)])
        _ = engine.process(frame(0.10, touches: []), settings: settings)

        _ = engine.process(frame(0.20, touches: [touch(x: 0.97, y: 0.40)]), settings: settings)
        let rightActions = engine.process(frame(0.25, touches: [touch(x: 0.97, y: 0.46)]), settings: settings)
        XCTAssertEqual(rightActions, [.brightnessStep(delta: 1, fine: false)])
    }

    func testTopEdgeKeyboardLightSlide() {
        var engine = TrackpadGestureEngine()
        let settings = enabledSettings()

        _ = engine.process(frame(0.0, touches: [touch(x: 0.45, y: 0.97)]), settings: settings)
        let right = engine.process(frame(0.05, touches: [touch(x: 0.52, y: 0.97)]), settings: settings)
        XCTAssertEqual(right, [.keyboardLightStep(delta: 1, fine: false)])

        let left = engine.process(frame(0.10, touches: [touch(x: 0.45, y: 0.97)]), settings: settings)
        XCTAssertEqual(left, [.keyboardLightStep(delta: -1, fine: false)])
    }

    func testBottomEdgeMediaSwipeFiresOncePerTouch() {
        var engine = TrackpadGestureEngine()
        let settings = enabledSettings()

        _ = engine.process(frame(0.0, touches: [touch(x: 0.40, y: 0.03)]), settings: settings)
        XCTAssertEqual(engine.process(frame(0.04, touches: [touch(x: 0.44, y: 0.03)]), settings: settings), [])
        XCTAssertEqual(engine.process(frame(0.08, touches: [touch(x: 0.56, y: 0.03)]), settings: settings), [.nextTrack])
        XCTAssertEqual(engine.process(frame(0.12, touches: [touch(x: 0.78, y: 0.03)]), settings: settings), [])
        _ = engine.process(frame(0.16, touches: []), settings: settings)

        _ = engine.process(frame(0.30, touches: [touch(x: 0.60, y: 0.03)]), settings: settings)
        XCTAssertEqual(engine.process(frame(0.35, touches: [touch(x: 0.44, y: 0.03)]), settings: settings), [.previousTrack])
    }

    func testBottomDoubleTapPlayPause() {
        var engine = TrackpadGestureEngine()
        let disabled = enabledSettings { $0.bottomDoubleTapPlayPause = false }

        _ = engine.process(frame(0.00, touches: [touch(x: 0.50, y: 0.03)]), settings: disabled)
        _ = engine.process(frame(0.08, touches: []), settings: disabled)
        _ = engine.process(frame(0.16, touches: [touch(x: 0.50, y: 0.03)]), settings: disabled)
        XCTAssertEqual(engine.process(frame(0.24, touches: []), settings: disabled), [])

        let enabled = enabledSettings { $0.bottomDoubleTapPlayPause = true }
        _ = engine.process(frame(1.00, touches: [touch(x: 0.50, y: 0.03)]), settings: enabled)
        XCTAssertEqual(engine.process(frame(1.08, touches: []), settings: enabled), [])
        _ = engine.process(frame(1.18, touches: [touch(x: 0.51, y: 0.03)]), settings: enabled)
        XCTAssertEqual(engine.process(frame(1.26, touches: []), settings: enabled), [.playPause])
    }

    func testAllFourCornerDoubleTaps() {
        var engine = TrackpadGestureEngine()
        let settings = enabledSettings {
            $0.topLeftAction = .missionControl
            $0.topRightAction = .mute
            $0.bottomLeftAction = .lockScreen
            $0.bottomRightAction = .screenshot
        }

        let cases: [(TrackpadCorner, Float, Float, TrackpadCornerAction)] = [
            (.topLeft, 0.05, 0.95, .missionControl),
            (.topRight, 0.95, 0.95, .mute),
            (.bottomLeft, 0.05, 0.05, .lockScreen),
            (.bottomRight, 0.95, 0.05, .screenshot)
        ]

        var t: TimeInterval = 0.0
        for (corner, x, y, expected) in cases {
            _ = engine.process(frame(t, touches: [touch(x: x, y: y)]), settings: settings)
            XCTAssertEqual(engine.process(frame(t + 0.07, touches: []), settings: settings), [])
            _ = engine.process(frame(t + 0.16, touches: [touch(x: x, y: y)]), settings: settings)
            let result = engine.process(frame(t + 0.23, touches: []), settings: settings)
            XCTAssertEqual(result, [.cornerAction(corner, expected)], "expected \(expected) for \(corner)")
            t += 1.0
        }
    }

    func testCornerDragTransitionsSmoothlyToEdgeSlide() {
        var engine = TrackpadGestureEngine()
        let settings = enabledSettings { $0.bottomRightAction = .mute }

        _ = engine.process(frame(0.0, touches: [touch(x: 0.96, y: 0.06)]), settings: settings)
        let actions = engine.process(frame(0.06, touches: [touch(x: 0.96, y: 0.13)]), settings: settings)
        XCTAssertEqual(actions, [.volumeStep(delta: 1, fine: false)])
        XCTAssertTrue(engine.isPointerHeld)
    }

    func testActiveAreaFiltersUpperSideEdgeTouches() {
        var engine = TrackpadGestureEngine()
        let settings = enabledSettings { $0.activeArea = .bottomHalf }

        _ = engine.process(frame(0.0, touches: [touch(x: 0.97, y: 0.70)]), settings: settings)
        XCTAssertEqual(engine.phase, .suppressed)
        XCTAssertEqual(engine.process(frame(0.05, touches: [touch(x: 0.97, y: 0.80)]), settings: settings), [])
        _ = engine.process(frame(0.10, touches: []), settings: settings)

        _ = engine.process(frame(0.20, touches: [touch(x: 0.97, y: 0.30)]), settings: settings)
        let lowerActions = engine.process(frame(0.25, touches: [touch(x: 0.97, y: 0.36)]), settings: settings)
        XCTAssertEqual(lowerActions, [.volumeStep(delta: 1, fine: false)])
    }

    func testRequiredModifierGatesEdgeSlides() {
        var engine = TrackpadGestureEngine()
        let fnSettings = enabledSettings { $0.requireModifier = .fn }

        _ = engine.process(frame(0.0, touches: [touch(x: 0.97, y: 0.40)]), settings: fnSettings)
        XCTAssertEqual(engine.process(frame(0.05, touches: [touch(x: 0.97, y: 0.47)]), settings: fnSettings), [])
        XCTAssertEqual(engine.phase, .suppressed)
        _ = engine.process(frame(0.10, touches: []), settings: fnSettings)

        let fnMod = TrackpadModifierState(fn: true)
        _ = engine.process(frame(0.20, touches: [touch(x: 0.97, y: 0.40)], modifiers: fnMod), settings: fnSettings)
        let withFn = engine.process(frame(0.25, touches: [touch(x: 0.97, y: 0.47)], modifiers: fnMod), settings: fnSettings)
        XCTAssertEqual(withFn, [.volumeStep(delta: 1, fine: false)])
        _ = engine.process(frame(0.30, touches: []), settings: fnSettings)

        let optionSettings = enabledSettings { $0.requireModifier = .option }
        let optMod = TrackpadModifierState(option: true)
        _ = engine.process(frame(0.40, touches: [touch(x: 0.03, y: 0.40)], modifiers: optMod), settings: optionSettings)
        let withOpt = engine.process(frame(0.45, touches: [touch(x: 0.03, y: 0.47)], modifiers: optMod), settings: optionSettings)
        XCTAssertEqual(withOpt, [.brightnessStep(delta: 1, fine: false)])
    }

    func testFineControlViaModifiersAndPreciseSlidingSetting() {
        var engine = TrackpadGestureEngine()
        let normal = enabledSettings()
        let fineMods = TrackpadModifierState(option: true, shift: true)

        _ = engine.process(frame(0.0, touches: [touch(x: 0.97, y: 0.40)], modifiers: fineMods), settings: normal)
        let modFine = engine.process(frame(0.05, touches: [touch(x: 0.97, y: 0.44)], modifiers: fineMods), settings: normal)
        XCTAssertEqual(modFine, [.volumeStep(delta: 1, fine: true)])
        _ = engine.process(frame(0.10, touches: []), settings: normal)

        let precise = enabledSettings { $0.preciseSliding = true }
        _ = engine.process(frame(0.20, touches: [touch(x: 0.03, y: 0.40)]), settings: precise)
        let settingFine = engine.process(frame(0.25, touches: [touch(x: 0.03, y: 0.44)]), settings: precise)
        XCTAssertEqual(settingFine, [.brightnessStep(delta: 1, fine: true)])
    }

    func testMultiFingerTouchSuppressesGestureAndReleasesPointerHold() {
        var engine = TrackpadGestureEngine()
        let settings = enabledSettings()

        _ = engine.process(frame(0.0, touches: [touch(1, x: 0.97, y: 0.40)]), settings: settings)
        _ = engine.process(frame(0.05, touches: [touch(1, x: 0.97, y: 0.46)]), settings: settings)
        XCTAssertTrue(engine.isPointerHeld)

        let twoFingers = [touch(1, x: 0.97, y: 0.50), touch(2, x: 0.50, y: 0.50)]
        XCTAssertEqual(engine.process(frame(0.08, touches: twoFingers), settings: settings), [])
        XCTAssertEqual(engine.phase, .suppressed)
        XCTAssertFalse(engine.isPointerHeld)

        XCTAssertEqual(engine.process(frame(0.12, touches: [touch(1, x: 0.97, y: 0.60)]), settings: settings), [])
        XCTAssertEqual(engine.phase, .suppressed)

        _ = engine.process(frame(0.16, touches: []), settings: settings)
        XCTAssertEqual(engine.phase, .idle)
    }

    func testCenterStartSuppressedUntilAllFingersLift() {
        var engine = TrackpadGestureEngine()
        let settings = enabledSettings()

        _ = engine.process(frame(0.0, touches: [touch(x: 0.50, y: 0.50)]), settings: settings)
        XCTAssertEqual(engine.phase, .suppressed)
        XCTAssertFalse(engine.isPointerHeld)

        XCTAssertEqual(engine.process(frame(0.05, touches: [touch(x: 0.98, y: 0.60)]), settings: settings), [])
        XCTAssertEqual(engine.phase, .suppressed)

        _ = engine.process(frame(0.10, touches: []), settings: settings)
        XCTAssertEqual(engine.phase, .idle)
    }

    func testSettingsCodableRoundTripAndCornerHelpers() throws {
        var original = TrackpadGestureSettings(
            isEnabled: true,
            volumeEdgeEnabled: true,
            brightnessEdgeEnabled: false,
            keyboardLightEdgeEnabled: true,
            mediaStripEnabled: false,
            bottomDoubleTapPlayPause: true,
            swapSides: true,
            preciseSliding: true,
            pointerHold: false,
            activeArea: .bottomThreeQuarters,
            requireModifier: .option,
            hapticStrength: .strong,
            edgeWidth: 0.12,
            sensitivity: 1.45,
            topLeftAction: .appExpose,
            topRightAction: .notificationCenter,
            bottomLeftAction: .sleepDisplay,
            bottomRightAction: .showDesktop
        )
        original.setAction(.playPause, for: .bottomRight)
        XCTAssertEqual(original.action(for: .bottomRight), .playPause)
        XCTAssertEqual(original.action(for: .topLeft), .appExpose)

        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(TrackpadGestureSettings.self, from: data)
        XCTAssertEqual(decoded, original)
    }
}
