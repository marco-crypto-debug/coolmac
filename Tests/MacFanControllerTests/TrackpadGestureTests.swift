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
        let settings = enabledSettings { $0.bottomEdgeMode = .trackSkip }

        _ = engine.process(frame(0.0, touches: [touch(x: 0.40, y: 0.03)]), settings: settings)
        XCTAssertEqual(engine.process(frame(0.04, touches: [touch(x: 0.44, y: 0.03)]), settings: settings), [])
        XCTAssertEqual(engine.process(frame(0.08, touches: [touch(x: 0.56, y: 0.03)]), settings: settings), [.nextTrack])
        XCTAssertEqual(engine.process(frame(0.12, touches: [touch(x: 0.78, y: 0.03)]), settings: settings), [])
        _ = engine.process(frame(0.16, touches: []), settings: settings)

        _ = engine.process(frame(0.30, touches: [touch(x: 0.60, y: 0.03)]), settings: settings)
        XCTAssertEqual(engine.process(frame(0.35, touches: [touch(x: 0.44, y: 0.03)]), settings: settings), [.previousTrack])
    }

    func testBottomEdgeMediaScrubSlide() {
        var engine = TrackpadGestureEngine()
        let settings = enabledSettings()
        XCTAssertEqual(settings.bottomEdgeMode, .mediaScrub)

        _ = engine.process(frame(0.0, touches: [touch(x: 0.30, y: 0.03)]), settings: settings)
        let initialSlide = engine.process(frame(0.05, touches: [touch(x: 0.32, y: 0.03)]), settings: settings)
        XCTAssertEqual(initialSlide.count, 1)
        if case let .mediaScrub(fractionDelta, fallbackSeconds, fine, haptic) = initialSlide.first {
            XCTAssertEqual(fractionDelta, 0.02 / TrackpadGestureEngine.scrubFullSpan, accuracy: 0.0001)
            XCTAssertEqual(fallbackSeconds, fractionDelta * TrackpadGestureEngine.scrubFallbackDuration, accuracy: 0.0001)
            XCTAssertFalse(fine)
            XCTAssertTrue(haptic)
        } else {
            XCTFail("Expected mediaScrub, got \(initialSlide)")
        }
        XCTAssertFalse(initialSlide.contains(.nextTrack))
        XCTAssertFalse(initialSlide.contains(.previousTrack))
        XCTAssertTrue(engine.isPointerHeld)

        let subNotchForward = engine.process(frame(0.08, touches: [touch(x: 0.328, y: 0.03)]), settings: settings)
        XCTAssertEqual(subNotchForward.count, 1)
        if case let .mediaScrub(fractionDelta, _, fine, haptic) = subNotchForward.first {
            XCTAssertGreaterThan(fractionDelta, 0)
            XCTAssertFalse(fine)
            XCTAssertFalse(haptic)
        } else {
            XCTFail("Expected continuous sub-notch mediaScrub, got \(subNotchForward)")
        }

        let detentCross = engine.process(frame(0.11, touches: [touch(x: 0.38, y: 0.03)]), settings: settings)
        XCTAssertEqual(detentCross.count, 1)
        if case let .mediaScrub(fractionDelta, _, _, haptic) = detentCross.first {
            XCTAssertGreaterThan(fractionDelta, 0)
            XCTAssertTrue(haptic)
        } else {
            XCTFail("Expected haptic detent mediaScrub, got \(detentCross)")
        }

        let backward = engine.process(frame(0.14, touches: [touch(x: 0.372, y: 0.03)]), settings: settings)
        XCTAssertEqual(backward.count, 1)
        if case let .mediaScrub(fractionDelta, fallbackSeconds, fine, haptic) = backward.first {
            XCTAssertLessThan(fractionDelta, 0)
            XCTAssertLessThan(fallbackSeconds, 0)
            XCTAssertFalse(fine)
            XCTAssertFalse(haptic)
        } else {
            XCTFail("Expected backward mediaScrub, got \(backward)")
        }
        _ = engine.process(frame(0.18, touches: []), settings: settings)

        let fineMods = TrackpadModifierState(option: true, shift: true)
        _ = engine.process(frame(0.20, touches: [touch(x: 0.40, y: 0.03)], modifiers: fineMods), settings: settings)
        let fineModSteps = engine.process(frame(0.25, touches: [touch(x: 0.42, y: 0.03)], modifiers: fineMods), settings: settings)
        XCTAssertEqual(fineModSteps.count, 1)
        if case let .mediaScrub(fractionDelta, _, fine, _) = fineModSteps.first {
            XCTAssertGreaterThan(fractionDelta, 0)
            XCTAssertTrue(fine)
            if case let .mediaScrub(stdFraction, _, _, _) = initialSlide.first {
                XCTAssertLessThan(fractionDelta, stdFraction)
            }
        } else {
            XCTFail("Expected fine mediaScrub, got \(fineModSteps)")
        }
        _ = engine.process(frame(0.30, touches: []), settings: settings)

        let preciseSettings = enabledSettings { $0.preciseSliding = true }
        _ = engine.process(frame(0.40, touches: [touch(x: 0.50, y: 0.03)]), settings: preciseSettings)
        let preciseSteps = engine.process(frame(0.45, touches: [touch(x: 0.48, y: 0.03)]), settings: preciseSettings)
        XCTAssertEqual(preciseSteps.count, 1)
        if case let .mediaScrub(fractionDelta, _, fine, _) = preciseSteps.first {
            XCTAssertLessThan(fractionDelta, 0)
            XCTAssertTrue(fine)
        } else {
            XCTFail("Expected precise mediaScrub, got \(preciseSteps)")
        }

        let fullForward = TrackpadGestureEngine.scrubDelta(dx: Float(TrackpadGestureEngine.scrubFullSpan))
        XCTAssertEqual(fullForward.fraction, 1.0, accuracy: 0.0001)
        XCTAssertEqual(fullForward.fallbackSeconds, TrackpadGestureEngine.scrubFallbackDuration, accuracy: 0.001)
        let fullBackward = TrackpadGestureEngine.scrubDelta(dx: -Float(TrackpadGestureEngine.scrubFullSpan))
        XCTAssertEqual(fullBackward.fraction, -1.0, accuracy: 0.0001)
        let fineFull = TrackpadGestureEngine.scrubDelta(dx: Float(TrackpadGestureEngine.scrubFullSpan), fine: true)
        XCTAssertEqual(fineFull.fraction, TrackpadGestureEngine.scrubFineScale, accuracy: 0.0001)

        final class SeekRecorder: @unchecked Sendable {
            private let lock = NSLock()
            private var values: [(Double, TimeInterval)] = []
            func record(fraction: Double, fallbackSeconds: TimeInterval) {
                lock.lock()
                values.append((fraction, fallbackSeconds))
                lock.unlock()
            }
            var snapshot: [(Double, TimeInterval)] {
                lock.lock()
                defer { lock.unlock() }
                return values
            }
        }
        let recorder = SeekRecorder()
        let executor = TrackpadActionExecutor(mediaSeekHandler: { fraction, fallbackSeconds in
            recorder.record(fraction: fraction, fallbackSeconds: fallbackSeconds)
        })
        executor.execute(.mediaScrub(fractionDelta: 0.012, fallbackSeconds: 2.16, fine: false, haptic: false), hapticStrength: .off)
        executor.execute(.mediaScrub(fractionDelta: -0.004, fallbackSeconds: -0.72, fine: true, haptic: true), hapticStrength: .off)
        let recorded = recorder.snapshot
        XCTAssertEqual(recorded.count, 2)
        XCTAssertEqual(recorded[0].0, 0.012, accuracy: 0.00001)
        XCTAssertEqual(recorded[0].1, 2.16, accuracy: 0.001)
        XCTAssertEqual(recorded[1].0, -0.004, accuracy: 0.00001)
        XCTAssertEqual(recorded[1].1, -0.72, accuracy: 0.001)
    }

    func testBottomEdgeMediaScrubLinearFullWidthMappingAndHaptics() {
        let settings = enabledSettings()

        func sweep(from startX: Float, to endX: Float, steps: Int, stepDuration: TimeInterval) -> (fraction: Double, hapticTimes: [TimeInterval]) {
            var engine = TrackpadGestureEngine()
            _ = engine.process(frame(0.0, touches: [touch(x: startX, y: 0.03)]), settings: settings)
            var total = 0.0
            var times: [TimeInterval] = []
            for i in 1...steps {
                let progress = Float(i) / Float(steps)
                let x = startX + (endX - startX) * progress
                let t = Double(i) * stepDuration
                let actions = engine.process(frame(t, touches: [touch(x: x, y: 0.03)]), settings: settings)
                for action in actions {
                    if case let .mediaScrub(fractionDelta, _, _, haptic) = action {
                        total += fractionDelta
                        if haptic { times.append(t) }
                    }
                }
            }
            return (total, times)
        }

        let slowForward = sweep(from: 0.08, to: 0.92, steps: 42, stepDuration: 0.06)
        let fastForward = sweep(from: 0.08, to: 0.92, steps: 42, stepDuration: 0.008)
        let fullBackward = sweep(from: 0.92, to: 0.08, steps: 42, stepDuration: 0.04)

        XCTAssertEqual(slowForward.fraction, 1.0, accuracy: 0.001)
        XCTAssertEqual(fastForward.fraction, 1.0, accuracy: 0.001)
        XCTAssertEqual(fullBackward.fraction, -1.0, accuracy: 0.001)

        XCTAssertGreaterThanOrEqual(slowForward.hapticTimes.count, 40)
        XCTAssertGreaterThanOrEqual(fastForward.hapticTimes.count, 10)
        for idx in 1..<fastForward.hapticTimes.count {
            XCTAssertGreaterThanOrEqual(
                fastForward.hapticTimes[idx] - fastForward.hapticTimes[idx - 1],
                TrackpadGestureEngine.scrubHapticMinInterval - 0.0001
            )
        }

        var reverseEngine = TrackpadGestureEngine()
        _ = reverseEngine.process(frame(0.00, touches: [touch(x: 0.40, y: 0.03)]), settings: settings)
        _ = reverseEngine.process(frame(0.05, touches: [touch(x: 0.415, y: 0.03)]), settings: settings)
        let reverseStep = reverseEngine.process(frame(0.10, touches: [touch(x: 0.395, y: 0.03)]), settings: settings)
        if case let .mediaScrub(fractionDelta, _, _, haptic) = reverseStep.first {
            XCTAssertLessThan(fractionDelta, 0)
            XCTAssertTrue(haptic)
        } else {
            XCTFail("Expected reverse mediaScrub haptic, got \(reverseStep)")
        }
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
            bottomEdgeMode: .trackSkip,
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

        let legacyJSON = #"{"isEnabled":true,"volumeEdgeEnabled":true,"brightnessEdgeEnabled":false,"keyboardLightEdgeEnabled":true,"mediaStripEnabled":true,"bottomDoubleTapPlayPause":true,"swapSides":true,"preciseSliding":false,"pointerHold":true,"activeArea":"bottomHalf","requireModifier":"fn","hapticStrength":"light","edgeWidth":0.08,"sensitivity":1.25,"topLeftAction":"missionControl","topRightAction":"mute","bottomLeftAction":"lockScreen","bottomRightAction":"none"}"#
        let legacyDecoded = try JSONDecoder().decode(TrackpadGestureSettings.self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(legacyDecoded.bottomEdgeMode, .mediaScrub)
        XCTAssertTrue(legacyDecoded.isEnabled)
        XCTAssertFalse(legacyDecoded.brightnessEdgeEnabled)
        XCTAssertTrue(legacyDecoded.bottomDoubleTapPlayPause)
        XCTAssertTrue(legacyDecoded.swapSides)
        XCTAssertEqual(legacyDecoded.activeArea, .bottomHalf)
        XCTAssertEqual(legacyDecoded.requireModifier, .fn)
        XCTAssertEqual(legacyDecoded.hapticStrength, .light)
        XCTAssertEqual(legacyDecoded.edgeWidth, 0.08, accuracy: 0.0001)
        XCTAssertEqual(legacyDecoded.sensitivity, 1.25, accuracy: 0.0001)
    }
}
