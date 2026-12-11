import AppKit
import Foundation
import SwiftUI
import XCTest
@testable import MacFanController

private final class MockCinemaTapEngine: CinemaAudioTapControlling, @unchecked Sendable {
    var startCount = 0
    var stopCount = 0
    var deviceName = "MacBook Pro Speakers"
    var errorToThrow: Error?
    var lastDeviceChangeHandler: (@Sendable () -> Void)?

    func start(dsp: CinemaAudioDSP, onDeviceChanged: @escaping @Sendable () -> Void) throws -> String {
        startCount += 1
        if let errorToThrow {
            throw errorToThrow
        }
        dsp.reset(sampleRate: 48_000.0)
        lastDeviceChangeHandler = onDeviceChanged
        return deviceName
    }

    func stop() {
        stopCount += 1
    }

    func currentDefaultOutputDeviceName() -> String {
        deviceName
    }
}

final class CinemaSoundTests: XCTestCase {
    func testCinemaDSPBypassIsBitExactForPlanarAndInterleaved() {
        let dsp = CinemaAudioDSP(sampleRate: 48_000.0)
        dsp.isBypassed = true

        let frames = 256
        let inL = (0..<frames).map { sinf(Float($0) * 0.1) * 0.5 }
        let inR = (0..<frames).map { cosf(Float($0) * 0.1) * 0.5 }
        var outL = [Float](repeating: 0, count: frames)
        var outR = [Float](repeating: 0, count: frames)

        inL.withUnsafeBufferPointer { lIn in
            inR.withUnsafeBufferPointer { rIn in
                outL.withUnsafeMutableBufferPointer { lOut in
                    outR.withUnsafeMutableBufferPointer { rOut in
                        dsp.processPlanar(
                            inLeft: lIn.baseAddress!,
                            inRight: rIn.baseAddress!,
                            outLeft: lOut.baseAddress!,
                            outRight: rOut.baseAddress!,
                            frameCount: frames
                        )
                    }
                }
            }
        }
        XCTAssertEqual(outL, inL)
        XCTAssertEqual(outR, inR)

        var interleavedIn = [Float](repeating: 0, count: frames * 2)
        for i in 0..<frames {
            interleavedIn[i * 2] = inL[i]
            interleavedIn[i * 2 + 1] = inR[i]
        }
        var interleavedOut = [Float](repeating: 0, count: frames * 2)
        interleavedIn.withUnsafeBufferPointer { inp in
            interleavedOut.withUnsafeMutableBufferPointer { outp in
                dsp.processInterleaved(input: inp.baseAddress!, output: outp.baseAddress!, frameCount: frames)
            }
        }
        XCTAssertEqual(interleavedOut, interleavedIn)
    }

    func testCinemaDSPBoostsBassWidensHighsAndLimitsHotPeaks() {
        let sr = 48_000.0
        let dsp = CinemaAudioDSP(sampleRate: sr)

        // 1. Sub-bass 70 Hz sine wave should gain energy in Cinema Mode
        let frames = 4096
        var bassL = [Float](repeating: 0, count: frames)
        var bassR = [Float](repeating: 0, count: frames)
        for i in 0..<frames {
            let s = sinf(Float(2.0 * Double.pi * 70.0 * Double(i) / sr)) * 0.25
            bassL[i] = s
            bassR[i] = s
        }
        var outL = [Float](repeating: 0, count: frames)
        var outR = [Float](repeating: 0, count: frames)
        bassL.withUnsafeBufferPointer { lIn in
            bassR.withUnsafeBufferPointer { rIn in
                outL.withUnsafeMutableBufferPointer { lOut in
                    outR.withUnsafeMutableBufferPointer { rOut in
                        dsp.processPlanar(
                            inLeft: lIn.baseAddress!,
                            inRight: rIn.baseAddress!,
                            outLeft: lOut.baseAddress!,
                            outRight: rOut.baseAddress!,
                            frameCount: frames
                        )
                    }
                }
            }
        }
        let tail = 2048..<frames
        let inRMS = sqrt(tail.reduce(0.0) { $0 + Double(bassL[$1] * bassL[$1]) } / Double(tail.count))
        let outRMS = sqrt(tail.reduce(0.0) { $0 + Double(outL[$1] * outL[$1]) } / Double(tail.count))
        XCTAssertGreaterThan(outRMS, inRMS * 1.4, "Cinema Mode should audibly boost 70 Hz sub-bass")

        // 2. Stereo 1 kHz signal (L != R) should widen side channel (|L - R| increases)
        dsp.reset(sampleRate: sr)
        var stereoL = [Float](repeating: 0, count: frames)
        var stereoR = [Float](repeating: 0, count: frames)
        for i in 0..<frames {
            let s = sinf(Float(2.0 * Double.pi * 1000.0 * Double(i) / sr))
            stereoL[i] = s * 0.25
            stereoR[i] = s * 0.10
        }
        stereoL.withUnsafeBufferPointer { lIn in
            stereoR.withUnsafeBufferPointer { rIn in
                outL.withUnsafeMutableBufferPointer { lOut in
                    outR.withUnsafeMutableBufferPointer { rOut in
                        dsp.processPlanar(
                            inLeft: lIn.baseAddress!,
                            inRight: rIn.baseAddress!,
                            outLeft: lOut.baseAddress!,
                            outRight: rOut.baseAddress!,
                            frameCount: frames
                        )
                    }
                }
            }
        }
        let inSideRMS = sqrt(tail.reduce(0.0) { $0 + Double(pow(stereoL[$1] - stereoR[$1], 2)) } / Double(tail.count))
        let outSideRMS = sqrt(tail.reduce(0.0) { $0 + Double(pow(outL[$1] - outR[$1], 2)) } / Double(tail.count))
        XCTAssertGreaterThan(outSideRMS, inSideRMS * 1.4, "Cinema Mode should widen stereo soundstage above 150 Hz")

        // 3. Hot transient (amplitude 2.5) must never clip past 0.95 or produce NaN/Inf
        let hot = [Float](repeating: 2.5, count: 512)
        var hotOutL = [Float](repeating: 0, count: 512)
        var hotOutR = [Float](repeating: 0, count: 512)
        hot.withUnsafeBufferPointer { hIn in
            hotOutL.withUnsafeMutableBufferPointer { lOut in
                hotOutR.withUnsafeMutableBufferPointer { rOut in
                    dsp.processPlanar(
                        inLeft: hIn.baseAddress!,
                        inRight: hIn.baseAddress!,
                        outLeft: lOut.baseAddress!,
                        outRight: rOut.baseAddress!,
                        frameCount: 512
                    )
                }
            }
        }
        for sample in hotOutL + hotOutR {
            XCTAssertTrue(sample.isFinite)
            XCTAssertLessThanOrEqual(abs(sample), 0.95)
        }
    }

    func testCinemaDSPLimiterHasNoDiscontinuityCrackleOnLoudTransients() {
        let sr = 48_000.0
        let dsp = CinemaAudioDSP(sampleRate: sr)

        // Smooth 250 Hz sine ramping from 0.1 to 0.95 (simulates loud movie/music swell)
        let frames = 4096
        var inL = [Float](repeating: 0, count: frames)
        var inR = [Float](repeating: 0, count: frames)
        for i in 0..<frames {
            let env = 0.1 + 0.85 * Float(i) / Float(frames - 1)
            let s = sinf(Float(2.0 * Double.pi * 250.0 * Double(i) / sr)) * env
            inL[i] = s
            inR[i] = s * 0.85
        }
        var outL = [Float](repeating: 0, count: frames)
        var outR = [Float](repeating: 0, count: frames)
        inL.withUnsafeBufferPointer { lIn in
            inR.withUnsafeBufferPointer { rIn in
                outL.withUnsafeMutableBufferPointer { lOut in
                    outR.withUnsafeMutableBufferPointer { rOut in
                        dsp.processPlanar(
                            inLeft: lIn.baseAddress!,
                            inRight: rIn.baseAddress!,
                            outLeft: lOut.baseAddress!,
                            outRight: rOut.baseAddress!,
                            frameCount: frames
                        )
                    }
                }
            }
        }

        var maxDelta: Float = 0
        for i in 1..<frames {
            maxDelta = max(maxDelta, abs(outL[i] - outL[i - 1]), abs(outR[i] - outR[i - 1]))
        }
        XCTAssertLessThan(maxDelta, 0.08, "Smooth 250 Hz swell must not exhibit sample-to-sample discontinuity crackle (got \(maxDelta))")
    }

    @MainActor
    func testCinemaSoundManagerLifecyclePersistenceAndErrorRecovery() {
        let suiteName = "com.coolmac.tests.cinema.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let engine = MockCinemaTapEngine()
        let manager = CinemaSoundManager(engine: engine, userDefaults: defaults, restoreSavedState: false)

        XCTAssertFalse(manager.isEnabled)
        XCTAssertEqual(manager.phase, .off)

        // Toggle ON
        manager.toggle()
        XCTAssertTrue(manager.isEnabled)
        XCTAssertEqual(manager.phase, .active(deviceName: "MacBook Pro Speakers"))
        XCTAssertEqual(engine.startCount, 1)
        XCTAssertNil(manager.lastErrorMessage)

        // Restoring into a fresh manager instance honors persisted ON state
        let restoredEngine = MockCinemaTapEngine()
        let restored = CinemaSoundManager(engine: restoredEngine, userDefaults: defaults, restoreSavedState: false)
        restored.startIfNeeded()
        XCTAssertTrue(restored.isEnabled)
        XCTAssertEqual(restoredEngine.startCount, 1)

        // Toggle OFF
        manager.toggle()
        XCTAssertFalse(manager.isEnabled)
        XCTAssertEqual(manager.phase, .off)
        XCTAssertGreaterThanOrEqual(engine.stopCount, 1)

        // Error during start rolls back cleanly
        engine.errorToThrow = CinemaAudioTapError.tapCreationFailed(-66748)
        manager.setEnabled(true)
        XCTAssertFalse(manager.isEnabled)
        if case .failed(let msg) = manager.phase {
            XCTAssertFalse(msg.isEmpty)
        } else {
            XCTFail("Expected failed phase when tap creation throws")
        }
        XCTAssertNotNil(manager.lastErrorMessage)

        // Cleanup on termination stops engine safely
        let stopsBefore = engine.stopCount
        manager.cleanupOnTermination()
        XCTAssertEqual(engine.stopCount, stopsBefore + 1)
    }

    func testCinemaDSPIntensityScalesMonotonicallyAndClamps() {
        let sr = 48_000.0
        let dsp = CinemaAudioDSP(sampleRate: sr)
        XCTAssertEqual(dsp.intensity, 1.0, accuracy: 1e-6)

        // Boundary & non-finite clamping
        dsp.intensity = -0.5
        XCTAssertEqual(dsp.intensity, 0.0, accuracy: 1e-6)
        dsp.intensity = 1.8
        XCTAssertEqual(dsp.intensity, 1.0, accuracy: 1e-6)
        dsp.intensity = 0.5
        dsp.intensity = .nan
        XCTAssertEqual(dsp.intensity, 0.5, accuracy: 1e-6)
        dsp.intensity = .infinity
        XCTAssertEqual(dsp.intensity, 0.5, accuracy: 1e-6)

        let frames = 4096
        let tail = 2048..<frames
        var stereoL = [Float](repeating: 0, count: frames)
        var stereoR = [Float](repeating: 0, count: frames)
        var bassL = [Float](repeating: 0, count: frames)
        var bassR = [Float](repeating: 0, count: frames)
        for i in 0..<frames {
            let s1k = sinf(Float(2.0 * Double.pi * 1000.0 * Double(i) / sr))
            stereoL[i] = s1k * 0.25
            stereoR[i] = s1k * 0.10
            let s70 = sinf(Float(2.0 * Double.pi * 70.0 * Double(i) / sr)) * 0.25
            bassL[i] = s70
            bassR[i] = s70
        }
        let inSideRMS = sqrt(tail.reduce(0.0) { $0 + Double(pow(stereoL[$1] - stereoR[$1], 2)) } / Double(tail.count))

        func measureSideRMS(at level: Float) -> Double {
            dsp.intensity = level
            dsp.reset(sampleRate: sr)
            var outL = [Float](repeating: 0, count: frames)
            var outR = [Float](repeating: 0, count: frames)
            stereoL.withUnsafeBufferPointer { lIn in
                stereoR.withUnsafeBufferPointer { rIn in
                    outL.withUnsafeMutableBufferPointer { lOut in
                        outR.withUnsafeMutableBufferPointer { rOut in
                            dsp.processPlanar(inLeft: lIn.baseAddress!, inRight: rIn.baseAddress!, outLeft: lOut.baseAddress!, outRight: rOut.baseAddress!, frameCount: frames)
                        }
                    }
                }
            }
            return sqrt(tail.reduce(0.0) { $0 + Double(pow(outL[$1] - outR[$1], 2)) } / Double(tail.count))
        }

        func measureBassRMS(at level: Float) -> Double {
            dsp.intensity = level
            dsp.reset(sampleRate: sr)
            var outL = [Float](repeating: 0, count: frames)
            var outR = [Float](repeating: 0, count: frames)
            bassL.withUnsafeBufferPointer { lIn in
                bassR.withUnsafeBufferPointer { rIn in
                    outL.withUnsafeMutableBufferPointer { lOut in
                        outR.withUnsafeMutableBufferPointer { rOut in
                            dsp.processPlanar(inLeft: lIn.baseAddress!, inRight: rIn.baseAddress!, outLeft: lOut.baseAddress!, outRight: rOut.baseAddress!, frameCount: frames)
                        }
                    }
                }
            }
            return sqrt(tail.reduce(0.0) { $0 + Double(outL[$1] * outL[$1]) } / Double(tail.count))
        }

        let side0 = measureSideRMS(at: 0.0)
        let side50 = measureSideRMS(at: 0.5)
        let side100 = measureSideRMS(at: 1.0)
        XCTAssertEqual(side0, inSideRMS, accuracy: inSideRMS * 0.05, "0% intensity should stay near dry stereo width")
        XCTAssertGreaterThan(side50, side0 * 1.15, "50% intensity should widen beyond 0%")
        XCTAssertGreaterThan(side100, side50 * 1.15, "100% intensity should widen beyond 50%")

        let bass0 = measureBassRMS(at: 0.0)
        let bass50 = measureBassRMS(at: 0.5)
        let bass100 = measureBassRMS(at: 1.0)
        XCTAssertGreaterThan(bass50, bass0 * 1.10, "50% intensity should boost bass over 0%")
        XCTAssertGreaterThan(bass100, bass50 * 1.10, "100% intensity should boost bass over 50%")
    }

    func testCinemaDSPIntensityLiveRampHasNoDiscontinuityCrackle() {
        let sr = 48_000.0
        let dsp = CinemaAudioDSP(sampleRate: sr)
        let chunk = 2048
        let total = chunk * 4
        var inL = [Float](repeating: 0, count: total)
        var inR = [Float](repeating: 0, count: total)
        for i in 0..<total {
            let s = sinf(Float(2.0 * Double.pi * 250.0 * Double(i) / sr))
            inL[i] = s * 0.45
            inR[i] = s * 0.25
        }
        var outL = [Float](repeating: 0, count: total)
        var outR = [Float](repeating: 0, count: total)
        let levels: [Float] = [1.0, 0.0, 0.65, 1.0]

        inL.withUnsafeBufferPointer { lIn in
            inR.withUnsafeBufferPointer { rIn in
                outL.withUnsafeMutableBufferPointer { lOut in
                    outR.withUnsafeMutableBufferPointer { rOut in
                        for (idx, level) in levels.enumerated() {
                            dsp.intensity = level
                            let offset = idx * chunk
                            dsp.processPlanar(
                                inLeft: lIn.baseAddress! + offset,
                                inRight: rIn.baseAddress! + offset,
                                outLeft: lOut.baseAddress! + offset,
                                outRight: rOut.baseAddress! + offset,
                                frameCount: chunk
                            )
                        }
                    }
                }
            }
        }

        var maxDelta: Float = 0
        for i in 0..<total {
            XCTAssertTrue(outL[i].isFinite && outR[i].isFinite)
            XCTAssertLessThanOrEqual(abs(outL[i]), 0.95)
            XCTAssertLessThanOrEqual(abs(outR[i]), 0.95)
            if i > 0 {
                maxDelta = max(maxDelta, abs(outL[i] - outL[i - 1]), abs(outR[i] - outR[i - 1]))
            }
        }
        XCTAssertLessThan(maxDelta, 0.08, "Live intensity jumps must ramp smoothly without discontinuity crackle (got \(maxDelta))")
    }

    @MainActor
    func testCinemaSoundManagerIntensityPersistenceClampingAndLiveUpdate() {
        let suiteName = "com.coolmac.tests.cinema.intensity.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let engine = MockCinemaTapEngine()
        let dsp = CinemaAudioDSP(sampleRate: 48_000.0)
        let manager = CinemaSoundManager(engine: engine, dsp: dsp, userDefaults: defaults, restoreSavedState: false)

        XCTAssertEqual(manager.intensity, 1.0, accuracy: 1e-6)
        XCTAssertEqual(manager.intensityPercent, 100)
        XCTAssertEqual(dsp.intensity, 1.0, accuracy: 1e-6)

        manager.setEnabled(true)
        XCTAssertEqual(engine.startCount, 1)

        // Live update propagates to DSP without restarting CoreAudio tap
        manager.setIntensity(0.45)
        XCTAssertEqual(manager.intensity, 0.45, accuracy: 1e-6)
        XCTAssertEqual(manager.intensityPercent, 45)
        XCTAssertEqual(dsp.intensity, 0.45, accuracy: 1e-5)
        XCTAssertEqual(engine.startCount, 1)

        // Clamping and non-finite guards
        manager.setIntensity(-0.5)
        XCTAssertEqual(manager.intensity, 0.0, accuracy: 1e-6)
        XCTAssertEqual(dsp.intensity, 0.0, accuracy: 1e-6)

        manager.setIntensity(1.8)
        XCTAssertEqual(manager.intensity, 1.0, accuracy: 1e-6)
        XCTAssertEqual(dsp.intensity, 1.0, accuracy: 1e-6)

        manager.setIntensity(0.6)
        manager.setIntensity(.nan)
        XCTAssertEqual(manager.intensity, 0.6, accuracy: 1e-6)
        XCTAssertEqual(dsp.intensity, 0.6, accuracy: 1e-5)
        XCTAssertEqual(engine.startCount, 1)

        // Persistence across fresh instance
        let restoredDSP = CinemaAudioDSP(sampleRate: 48_000.0)
        let restored = CinemaSoundManager(engine: MockCinemaTapEngine(), dsp: restoredDSP, userDefaults: defaults, restoreSavedState: false)
        XCTAssertEqual(restored.intensity, 0.6, accuracy: 1e-6)
        XCTAssertEqual(restored.intensityPercent, 60)
        XCTAssertEqual(restoredDSP.intensity, 0.6, accuracy: 1e-5)
    }

    @MainActor
    func testCinemaIntensityControlsRenderInLightAndDarkModes() {
        let suiteName = "com.coolmac.tests.cinema.ui.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let engine = MockCinemaTapEngine()
        let manager = CinemaSoundManager(engine: engine, dsp: CinemaAudioDSP(), userDefaults: defaults, restoreSavedState: false)
        let vm = FanViewModel(
            autoStartTelemetry: false,
            presetManager: FanPresetManager(userDefaults: defaults),
            cinemaSoundManager: manager
        )
        defer { vm.stopTelemetry() }
        vm.isSimulatedMode = true
        vm.pollTelemetry(forceFull: true)

        func measurePopup(dark: Bool) -> NSSize {
            let view = MenuBarPopupView(viewModel: vm, initialRoute: .summary, showsStandaloneBackground: true, onOpenDashboard: {})
                .preferredColorScheme(dark ? .dark : .light)
            let controller = NSHostingController(rootView: view)
            controller.sizingOptions = [.preferredContentSize]
            controller.safeAreaRegions = []
            controller.view.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            controller.view.layoutSubtreeIfNeeded()
            return controller.view.fittingSize
        }

        let offLight = measurePopup(dark: false)
        let offDark = measurePopup(dark: true)
        XCTAssertEqual(offLight.width, 332, accuracy: 1.0)
        XCTAssertEqual(offDark.width, 332, accuracy: 1.0)

        manager.setEnabled(true)
        manager.setIntensity(0.72)

        let onLight = measurePopup(dark: false)
        let onDark = measurePopup(dark: true)
        XCTAssertEqual(onLight.width, 332, accuracy: 1.0)
        XCTAssertEqual(onDark.width, 332, accuracy: 1.0)
        XCTAssertGreaterThan(onLight.height, offLight.height + 20, "Enabling Cinema Mode should expand popover cleanly for the intensity slider")
        XCTAssertGreaterThan(onDark.height, offDark.height + 20, "Enabling Cinema Mode should expand dark-mode popover cleanly for the intensity slider")

        // DashboardView light/dark offscreen layout check with Cinema Mode ON
        for dark in [false, true] {
            let dash = DashboardView(viewModel: vm)
                .preferredColorScheme(dark ? .dark : .light)
            let hosting = NSHostingView(rootView: dash)
            hosting.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            hosting.frame = NSRect(x: 0, y: 0, width: 960, height: 760)
            hosting.layoutSubtreeIfNeeded()
            XCTAssertGreaterThan(hosting.fittingSize.width, 0)
            XCTAssertGreaterThan(hosting.fittingSize.height, 0)
        }
    }
}
