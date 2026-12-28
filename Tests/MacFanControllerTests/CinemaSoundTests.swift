import AppKit
import CoreAudio
import Foundation
import SwiftUI
import XCTest
@testable import MacFanController

private final class MockCinemaTapEngine: CinemaAudioTapControlling, @unchecked Sendable {
    var startCount = 0
    var stopCount = 0
    var deviceName = "MacBook Pro Speakers"
    var deviceCategory: AudioOutputCategory = .builtInSpeakers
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

    func currentDefaultOutputDeviceInfo() -> CinemaAudioOutputDeviceInfo {
        CinemaAudioOutputDeviceInfo(name: deviceName, category: deviceCategory)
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

        // Fresh instance always starts at full 100% cinema depth
        let restoredDSP = CinemaAudioDSP(sampleRate: 48_000.0)
        let restored = CinemaSoundManager(engine: MockCinemaTapEngine(), dsp: restoredDSP, userDefaults: defaults, restoreSavedState: false)
        XCTAssertEqual(restored.intensity, 1.0, accuracy: 1e-6)
        XCTAssertEqual(restored.intensityPercent, 100)
        XCTAssertEqual(restoredDSP.intensity, 1.0, accuracy: 1e-5)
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
        XCTAssertEqual(onLight.height, offLight.height, accuracy: 2.0, "Enabling Cinema Mode should keep popover compact as a single On/Off toggle")
        XCTAssertEqual(onDark.height, offDark.height, accuracy: 2.0, "Enabling Cinema Mode should keep dark-mode popover compact as a single On/Off toggle")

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

    func testRACEDelayGeometryAndDeviceClassification() {
        let d14Near = CinemaAcousticMath.raceDelaySeconds(outputCategory: .builtInSpeakers, builtInDisplayWidthMeters: 0.302, listeningDistanceCm: 45)
        let d14Mid = CinemaAcousticMath.raceDelaySeconds(outputCategory: .builtInSpeakers, builtInDisplayWidthMeters: 0.302, listeningDistanceCm: 55)
        let d14Far = CinemaAcousticMath.raceDelaySeconds(outputCategory: .builtInSpeakers, builtInDisplayWidthMeters: 0.302, listeningDistanceCm: 80)
        let d16Mid = CinemaAcousticMath.raceDelaySeconds(outputCategory: .builtInSpeakers, builtInDisplayWidthMeters: 0.345, listeningDistanceCm: 55)
        let dExternalMid = CinemaAcousticMath.raceDelaySeconds(outputCategory: .externalSpeakers, builtInDisplayWidthMeters: 0.302, listeningDistanceCm: 55)
        let dFallbackSpacing = CinemaAcousticMath.speakerSpacingMeters(for: .builtInSpeakers, builtInDisplayWidthMeters: nil)

        XCTAssertEqual(dFallbackSpacing, CinemaAcousticMath.defaultBuiltInSpeakerSpacingMeters, accuracy: 1e-9)
        XCTAssertGreaterThan(d14Mid, 0.000130)
        XCTAssertLessThan(d14Mid, 0.000210)
        XCTAssertGreaterThan(d16Mid, d14Mid, "16-inch wider physical display should yield longer RACE delay")
        XCTAssertGreaterThan(dExternalMid, d16Mid, "External desktop speakers should yield longer RACE delay than built-in speakers")
        XCTAssertGreaterThan(d14Near, d14Mid, "Closer listening position increases interaural path difference")
        XCTAssertGreaterThan(d14Mid, d14Far, "Farther listening position narrows speaker angle and delay")

        // CoreAudio device classifier
        XCTAssertEqual(
            CinemaAcousticMath.classifyOutputDevice(name: "MacBook Pro Speakers", transportType: kAudioDeviceTransportTypeBuiltIn, dataSource: 0x6973706B),
            .builtInSpeakers
        )
        XCTAssertEqual(
            CinemaAcousticMath.classifyOutputDevice(name: "External Headphones", transportType: kAudioDeviceTransportTypeBuiltIn, dataSource: 0x6864706E),
            .headphones
        )
        XCTAssertEqual(
            CinemaAcousticMath.classifyOutputDevice(name: "Marco's AirPods Pro", transportType: kAudioDeviceTransportTypeBluetooth, dataSource: nil),
            .headphones
        )
        XCTAssertEqual(
            CinemaAcousticMath.classifyOutputDevice(name: "HomePod mini", transportType: kAudioDeviceTransportTypeBluetooth, dataSource: nil),
            .externalSpeakers
        )
        XCTAssertEqual(
            CinemaAcousticMath.classifyOutputDevice(name: "Studio Display Speakers", transportType: kAudioDeviceTransportTypeUSB, dataSource: nil),
            .externalSpeakers
        )
    }

    func testRACERecursionStabilityHeadphoneBypassAndDelaySweep() {
        let sr = 48_000.0
        let frames = 4096
        let tail = 2048..<frames
        var inL = [Float](repeating: 0, count: frames)
        let inR = [Float](repeating: 0, count: frames)
        for i in 0..<frames {
            inL[i] = sinf(Float(2.0 * Double.pi * 1000.0 * Double(i) / sr)) * 0.35
        }

        func run(xtc: Bool) -> ([Float], [Float]) {
            let dsp = CinemaAudioDSP(sampleRate: sr)
            dsp.mode = .unified
            dsp.xtcEnabled = xtc
            dsp.xtcDelaySeconds = 0.000165
            dsp.reset(sampleRate: sr)
            var outL = [Float](repeating: 0, count: frames)
            var outR = [Float](repeating: 0, count: frames)
            inL.withUnsafeBufferPointer { lIn in
                inR.withUnsafeBufferPointer { rIn in
                    outL.withUnsafeMutableBufferPointer { lOut in
                        outR.withUnsafeMutableBufferPointer { rOut in
                            dsp.processPlanar(inLeft: lIn.baseAddress!, inRight: rIn.baseAddress!, outLeft: lOut.baseAddress!, outRight: rOut.baseAddress!, frameCount: frames)
                        }
                    }
                }
            }
            return (outL, outR)
        }

        let (xtcL, xtcR) = run(xtc: true)
        let (_, noXtcR) = run(xtc: false)

        let xtcRightRMS = sqrt(tail.reduce(0.0) { $0 + Double(xtcR[$1] * xtcR[$1]) } / Double(tail.count))
        let noXtcRightRMS = sqrt(tail.reduce(0.0) { $0 + Double(noXtcR[$1] * noXtcR[$1]) } / Double(tail.count))
        let xtcDeltaRMS = sqrt(tail.reduce(0.0) { acc, i in
            let d = Double(xtcR[i] - noXtcR[i])
            return acc + d * d
        } / Double(tail.count))
        XCTAssertGreaterThan(xtcRightRMS, noXtcRightRMS * 1.2, "Active RACE XTC should inject delayed inverse cross-feed into opposite channel")
        XCTAssertGreaterThan(xtcDeltaRMS, 0.08, "Toggling RACE XTC for headphone bypass should substantially change opposite-channel cross-feed")

        for s in xtcL + xtcR {
            XCTAssertTrue(s.isFinite)
            XCTAssertLessThanOrEqual(abs(s), 0.95)
        }

        // Sweeping XTC delay live must remain click-free
        let sweepDSP = CinemaAudioDSP(sampleRate: sr)
        sweepDSP.mode = .unified
        sweepDSP.reset(sampleRate: sr)
        var sweepOutL = [Float](repeating: 0, count: frames)
        var sweepOutR = [Float](repeating: 0, count: frames)
        let chunk = 512
        inL.withUnsafeBufferPointer { lIn in
            inR.withUnsafeBufferPointer { rIn in
                sweepOutL.withUnsafeMutableBufferPointer { lOut in
                    sweepOutR.withUnsafeMutableBufferPointer { rOut in
                        for step in 0..<(frames / chunk) {
                            sweepDSP.xtcDelaySeconds = 0.000120 + Double(step) * 0.000015
                            let off = step * chunk
                            sweepDSP.processPlanar(inLeft: lIn.baseAddress! + off, inRight: rIn.baseAddress! + off, outLeft: lOut.baseAddress! + off, outRight: rOut.baseAddress! + off, frameCount: chunk)
                        }
                    }
                }
            }
        }
        var maxDelta: Float = 0
        for i in 1..<frames {
            maxDelta = max(maxDelta, abs(sweepOutL[i] - sweepOutL[i - 1]), abs(sweepOutR[i] - sweepOutR[i - 1]))
        }
        XCTAssertLessThan(maxDelta, 0.12, "Fractional-delay RACE sweep should remain smooth without click artifacts")
    }

    func testModesHaveDistinctProfilesAndCalibrationTonesAreBounded() {
        let sr = 48_000.0
        let frames = 4096
        let tail = 2048..<frames
        var bass = [Float](repeating: 0, count: frames)
        for i in 0..<frames {
            bass[i] = sinf(Float(2.0 * Double.pi * 70.0 * Double(i) / sr)) * 0.25
        }

        func measureBass(mode: CinemaSoundMode) -> Double {
            let dsp = CinemaAudioDSP(sampleRate: sr)
            dsp.mode = mode
            dsp.reset(sampleRate: sr)
            var outL = [Float](repeating: 0, count: frames)
            var outR = [Float](repeating: 0, count: frames)
            bass.withUnsafeBufferPointer { bIn in
                outL.withUnsafeMutableBufferPointer { lOut in
                    outR.withUnsafeMutableBufferPointer { rOut in
                        dsp.processPlanar(inLeft: bIn.baseAddress!, inRight: bIn.baseAddress!, outLeft: lOut.baseAddress!, outRight: rOut.baseAddress!, frameCount: frames)
                    }
                }
            }
            return sqrt(tail.reduce(0.0) { $0 + Double(outL[$1] * outL[$1]) } / Double(tail.count))
        }

        let unifiedBass = measureBass(mode: .unified)
        XCTAssertGreaterThan(unifiedBass, 0.20, "Unified mode should deliver rich sub-bass punch")

        // Calibration tones generate safe bounded noise from silent input
        let zeros = [Float](repeating: 0, count: frames)
        for tone in [CinemaCalibrationTone.pinkNoise, .centerCheck] {
            let dsp = CinemaAudioDSP(sampleRate: sr)
            dsp.calibrationTone = tone
            dsp.reset(sampleRate: sr)
            var outL = [Float](repeating: 0, count: frames)
            var outR = [Float](repeating: 0, count: frames)
            zeros.withUnsafeBufferPointer { zIn in
                outL.withUnsafeMutableBufferPointer { lOut in
                    outR.withUnsafeMutableBufferPointer { rOut in
                        dsp.processPlanar(inLeft: zIn.baseAddress!, inRight: zIn.baseAddress!, outLeft: lOut.baseAddress!, outRight: rOut.baseAddress!, frameCount: frames)
                    }
                }
            }
            let rms = sqrt(tail.reduce(0.0) { $0 + Double(outL[$1] * outL[$1]) } / Double(tail.count))
            XCTAssertGreaterThan(rms, 0.003, "Calibration tone \(tone.rawValue) should emit audible test noise")
            XCTAssertLessThan(rms, 0.35, "Calibration tone \(tone.rawValue) must stay at a safe listening level")
            for s in outL + outR {
                XCTAssertTrue(s.isFinite)
                XCTAssertLessThanOrEqual(abs(s), 0.95)
            }
        }
    }

    @MainActor
    func testManagerModesGeometryPersistenceAndHeadphoneAutoBypass() {
        let suiteName = "com.coolmac.tests.cinema.race.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let engine = MockCinemaTapEngine()
        let dsp = CinemaAudioDSP(sampleRate: 48_000.0)
        let manager = CinemaSoundManager(
            engine: engine,
            dsp: dsp,
            userDefaults: defaults,
            restoreSavedState: false,
            builtInDisplayWidthMeters: 0.302
        )

        manager.setEnabled(true)
        XCTAssertEqual(engine.startCount, 1)
        XCTAssertTrue(manager.isXTCActive)
        XCTAssertFalse(manager.isXTCAutoBypassed)
        XCTAssertTrue(dsp.xtcEnabled)

        // Live mode & geometry updates do not restart CoreAudio tap
        manager.setMode(.unified)
        manager.setListeningDistanceCm(65)
        XCTAssertEqual(engine.startCount, 1)
        XCTAssertEqual(dsp.mode, .unified)
        XCTAssertEqual(
            dsp.xtcDelaySeconds,
            CinemaAcousticMath.raceDelaySeconds(outputCategory: .builtInSpeakers, builtInDisplayWidthMeters: 0.302, listeningDistanceCm: 65),
            accuracy: 1e-9
        )

        // Switching to external speakers automatically widens RACE spacing
        engine.deviceName = "Studio Display Speakers"
        engine.deviceCategory = .externalSpeakers
        manager.setEnabled(true)
        XCTAssertEqual(manager.effectiveSpeakerSpacingMeters, CinemaAcousticMath.externalSpeakerSpacingMeters, accuracy: 1e-9)
        XCTAssertEqual(
            dsp.xtcDelaySeconds,
            CinemaAcousticMath.raceDelaySeconds(outputCategory: .externalSpeakers, builtInDisplayWidthMeters: 0.302, listeningDistanceCm: 65),
            accuracy: 1e-9
        )

        // Headphone auto-bypass turns off XTC cleanly
        engine.deviceName = "AirPods Pro"
        engine.deviceCategory = .headphones
        manager.setEnabled(true)
        XCTAssertTrue(manager.isXTCAutoBypassed)
        XCTAssertFalse(manager.isXTCActive)
        XCTAssertFalse(dsp.xtcEnabled)

        // Disabling auto-bypass forces XTC back on
        manager.setAutoBypassXTCOnHeadphones(false)
        XCTAssertFalse(manager.isXTCAutoBypassed)
        XCTAssertTrue(dsp.xtcEnabled)
        manager.setAutoBypassXTCOnHeadphones(true)
        XCTAssertFalse(dsp.xtcEnabled)

        // Calibration tone stops automatically when Cinema Mode turns off
        manager.setCalibrationTone(.pinkNoise)
        XCTAssertEqual(manager.calibrationTone, .pinkNoise)
        XCTAssertEqual(dsp.calibrationTone, .pinkNoise)
        manager.setEnabled(false)
        XCTAssertEqual(manager.calibrationTone, .off)
        XCTAssertEqual(dsp.calibrationTone, .off)

        // Persistence check (mode stays unified; speaker geometry auto-detects on launch)
        let restoredDSP = CinemaAudioDSP(sampleRate: 48_000.0)
        let restored = CinemaSoundManager(
            engine: MockCinemaTapEngine(),
            dsp: restoredDSP,
            userDefaults: defaults,
            restoreSavedState: false,
            builtInDisplayWidthMeters: 0.302
        )
        XCTAssertEqual(restored.mode, .unified)
        XCTAssertEqual(restored.listeningDistanceCm, CinemaAcousticMath.defaultListeningDistanceCm, accuracy: 1e-6)
        XCTAssertEqual(restoredDSP.mode, .unified)
    }

    @MainActor
    func testCinemaSoundDashboardViewRendersInLightAndDarkModes() {
        let suiteName = "com.coolmac.tests.cinema.dash.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let engine = MockCinemaTapEngine()
        let manager = CinemaSoundManager(engine: engine, dsp: CinemaAudioDSP(), userDefaults: defaults, restoreSavedState: false)
        manager.setEnabled(true)
        manager.setMode(.unified)

        for dark in [false, true] {
            let view = CinemaSoundDashboardView(manager: manager)
                .preferredColorScheme(dark ? .dark : .light)
            let hosting = NSHostingView(rootView: view)
            hosting.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            hosting.frame = NSRect(x: 0, y: 0, width: 720, height: 760)
            hosting.layoutSubtreeIfNeeded()
            XCTAssertGreaterThan(hosting.fittingSize.width, 0)
            XCTAssertGreaterThan(hosting.fittingSize.height, 0)
        }
    }

    func testUnifiedModeDeliversMaximumSpatialStageAndScalesWithIntensity() {
        XCTAssertEqual(CinemaSoundMode.allCases, [.unified])

        let sr = 48_000.0
        let frames = 4096
        let tail = 2048..<frames

        func measureSideAndBass(mode: CinemaSoundMode, intensity: Float) -> (sideGain: Double, bassRMS: Double) {
            // 1 kHz stereo side signal (L = +x, R = -x)
            let dspSide = CinemaAudioDSP(sampleRate: sr)
            dspSide.mode = mode
            dspSide.intensity = intensity
            dspSide.xtcEnabled = true
            dspSide.reset(sampleRate: sr)
            var inL = [Float](repeating: 0, count: frames)
            var inR = [Float](repeating: 0, count: frames)
            for i in 0..<frames {
                let s = sinf(Float(2.0 * Double.pi * 1000.0 * Double(i) / sr)) * 0.2
                inL[i] = s
                inR[i] = -s
            }
            var outL = [Float](repeating: 0, count: frames)
            var outR = [Float](repeating: 0, count: frames)
            inL.withUnsafeBufferPointer { lIn in
                inR.withUnsafeBufferPointer { rIn in
                    outL.withUnsafeMutableBufferPointer { lOut in
                        outR.withUnsafeMutableBufferPointer { rOut in
                            dspSide.processPlanar(inLeft: lIn.baseAddress!, inRight: rIn.baseAddress!, outLeft: lOut.baseAddress!, outRight: rOut.baseAddress!, frameCount: frames)
                        }
                    }
                }
            }
            for s in outL + outR {
                XCTAssertTrue(s.isFinite)
                XCTAssertLessThanOrEqual(abs(s), 0.95)
            }
            let inSideRMS = sqrt(tail.reduce(0.0) { acc, i in
                let d = Double(inL[i] - inR[i]) * 0.5
                return acc + d * d
            } / Double(tail.count))
            let outSideRMS = sqrt(tail.reduce(0.0) { acc, i in
                let d = Double(outL[i] - outR[i]) * 0.5
                return acc + d * d
            } / Double(tail.count))

            // 70 Hz centered sub-bass
            let dspBass = CinemaAudioDSP(sampleRate: sr)
            dspBass.mode = mode
            dspBass.intensity = intensity
            dspBass.xtcEnabled = true
            dspBass.reset(sampleRate: sr)
            var bIn = [Float](repeating: 0, count: frames)
            for i in 0..<frames {
                bIn[i] = sinf(Float(2.0 * Double.pi * 70.0 * Double(i) / sr)) * 0.2
            }
            var bOutL = [Float](repeating: 0, count: frames)
            var bOutR = [Float](repeating: 0, count: frames)
            bIn.withUnsafeBufferPointer { sIn in
                bOutL.withUnsafeMutableBufferPointer { lOut in
                    bOutR.withUnsafeMutableBufferPointer { rOut in
                        dspBass.processPlanar(inLeft: sIn.baseAddress!, inRight: sIn.baseAddress!, outLeft: lOut.baseAddress!, outRight: rOut.baseAddress!, frameCount: frames)
                    }
                }
            }
            let bassRMS = sqrt(tail.reduce(0.0) { $0 + Double(bOutL[$1] * bOutL[$1]) } / Double(tail.count))
            return (outSideRMS / inSideRMS, bassRMS)
        }

        let full = measureSideAndBass(mode: .unified, intensity: 1.0)
        let dry = measureSideAndBass(mode: .unified, intensity: 0.0)

        XCTAssertGreaterThan(full.sideGain, 1.8, "Unified mode should deliver strong 3D spatial widening")
        XCTAssertEqual(dry.sideGain, 1.0, accuracy: 0.05)
        XCTAssertGreaterThan(full.sideGain, dry.sideGain * 1.8)
        XCTAssertGreaterThan(full.bassRMS, dry.bassRMS * 1.15, "Unified mode should retain rich sub-bass over dry")
    }

    func testEnhancedDeviceClassificationUSBDACBluetoothSpeakersAndLocalizedJack() {
        // USB DAC reporting UAC2 Headphones terminal (0x0302) -> headphones
        XCTAssertEqual(
            CinemaAcousticMath.classifyOutputDevice(
                name: "FiiO K7",
                transportType: kAudioDeviceTransportTypeUSB,
                dataSource: nil,
                streamTerminalType: 0x0302
            ),
            .headphones
        )
        // USB DAC reporting Speaker terminal (0x0301) -> externalSpeakers
        XCTAssertEqual(
            CinemaAcousticMath.classifyOutputDevice(
                name: "Topping E30 II",
                transportType: kAudioDeviceTransportTypeUSB,
                dataSource: nil,
                streamTerminalType: 0x0301
            ),
            .externalSpeakers
        )
        // Bluetooth speakers must not be misclassified as headphones
        XCTAssertEqual(
            CinemaAcousticMath.classifyOutputDevice(name: "JBL Flip 6", transportType: kAudioDeviceTransportTypeBluetooth, dataSource: nil),
            .externalSpeakers
        )
        XCTAssertEqual(
            CinemaAcousticMath.classifyOutputDevice(name: "Marshall Stanmore III", transportType: kAudioDeviceTransportTypeBluetooth, dataSource: nil),
            .externalSpeakers
        )
        // Localized 3.5 mm jack names when DataSource is nil
        XCTAssertEqual(
            CinemaAcousticMath.classifyOutputDevice(name: "外置耳机", transportType: kAudioDeviceTransportTypeBuiltIn, dataSource: nil),
            .headphones
        )
        XCTAssertEqual(
            CinemaAcousticMath.classifyOutputDevice(name: "外部ヘッドフォン", transportType: kAudioDeviceTransportTypeBuiltIn, dataSource: nil),
            .headphones
        )
    }

    func testBRIRWaveParser4ChTrueStereoAnd14ChHeSuViChannelMapping() throws {
        func makeFloatWAV(channels: Int, sampleRate: Int, frames: [[Float]]) -> Data {
            let frameCount = frames.count
            let dataSize = frameCount * channels * 4
            var data = Data()
            func appendASCII(_ s: String) { data.append(contentsOf: s.utf8) }
            func appendU16(_ v: UInt16) { var le = v.littleEndian; withUnsafeBytes(of: &le) { data.append(contentsOf: $0) } }
            func appendU32(_ v: UInt32) { var le = v.littleEndian; withUnsafeBytes(of: &le) { data.append(contentsOf: $0) } }
            func appendF32(_ v: Float) { var bits = v.bitPattern.littleEndian; withUnsafeBytes(of: &bits) { data.append(contentsOf: $0) } }

            appendASCII("RIFF")
            appendU32(UInt32(36 + dataSize))
            appendASCII("WAVE")
            appendASCII("fmt ")
            appendU32(16)
            appendU16(3) // IEEE float
            appendU16(UInt16(channels))
            appendU32(UInt32(sampleRate))
            appendU32(UInt32(sampleRate * channels * 4))
            appendU16(UInt16(channels * 4))
            appendU16(32)
            appendASCII("data")
            appendU32(UInt32(dataSize))
            for f in frames {
                for c in 0..<channels {
                    appendF32(f[c])
                }
            }
            return data
        }

        // 4-ch True-Stereo WAV
        let wav4 = makeFloatWAV(channels: 4, sampleRate: 48_000, frames: [
            [0.8, 0.2, 0.1, 0.9],
            [0.0, 0.0, 0.0, 0.0]
        ])
        let k4 = try BRIRWaveParser.parse(data: wav4, targetSampleRate: 48_000)
        XCTAssertEqual(k4.length, 2)
        XCTAssertGreaterThan(k4.ll[0], k4.lr[0])
        XCTAssertGreaterThan(k4.rr[0], k4.rl[0])

        // 14-ch HeSuVi WAV: ch0=FL->L, ch1=FL->R, ch7=FR->R, ch8=FR->L
        var row = [Float](repeating: 0, count: 14)
        row[0] = 0.85 // LL
        row[1] = 0.25 // LR
        row[7] = 0.90 // RR
        row[8] = 0.15 // RL
        let wav14 = makeFloatWAV(channels: 14, sampleRate: 48_000, frames: [row, [Float](repeating: 0, count: 14)])
        let k14 = try BRIRWaveParser.parse(data: wav14, targetSampleRate: 48_000)
        XCTAssertEqual(k14.length, 2)
        XCTAssertGreaterThan(k14.rr[0], k14.rl[0], "HeSuVi right-side ear order must map ch7->RR and ch8->RL")
        XCTAssertGreaterThan(k14.ll[0], k14.lr[0])

        // 2-ch WAV must be rejected with unsupportedChannelCount(2)
        let wav2 = makeFloatWAV(channels: 2, sampleRate: 48_000, frames: [[0.5, 0.5]])
        XCTAssertThrowsError(try BRIRWaveParser.parse(data: wav2)) { err in
            XCTAssertEqual(err as? BRIRWaveParserError, .unsupportedChannelCount(2))
        }
    }

    func testHeadphoneBRIRAndSTFTConvolverExternalizesWithBoundedCeiling() {
        let sr = 48_000.0
        let frames = 8192
        let dsp = CinemaAudioDSP(sampleRate: sr)
        dsp.isHeadphoneOutput = true
        dsp.virtualRoomPreset = .cinemaHall
        dsp.mode = .unified
        dsp.intensity = 1.0
        dsp.reset(sampleRate: sr)

        // Left-only 1 kHz burst tests contralateral crossfeed + room externalization
        var inL = [Float](repeating: 0, count: frames)
        let inR = [Float](repeating: 0, count: frames)
        for i in 0..<frames {
            inL[i] = sinf(Float(2.0 * Double.pi * 1000.0 * Double(i) / sr)) * 0.45
        }
        var outL = [Float](repeating: 0, count: frames)
        var outR = [Float](repeating: 0, count: frames)
        inL.withUnsafeBufferPointer { lIn in
            inR.withUnsafeBufferPointer { rIn in
                outL.withUnsafeMutableBufferPointer { lOut in
                    outR.withUnsafeMutableBufferPointer { rOut in
                        dsp.processPlanar(inLeft: lIn.baseAddress!, inRight: rIn.baseAddress!, outLeft: lOut.baseAddress!, outRight: rOut.baseAddress!, frameCount: frames)
                    }
                }
            }
        }

        let tail = 3072..<frames
        let rmsL = sqrt(tail.reduce(0.0) { $0 + Double(outL[$1] * outL[$1]) } / Double(tail.count))
        let rmsR = sqrt(tail.reduce(0.0) { $0 + Double(outR[$1] * outR[$1]) } / Double(tail.count))
        XCTAssertGreaterThan(rmsL, 0.10, "Ipsilateral ear must receive strong virtual speaker energy")
        XCTAssertGreaterThan(rmsR, 0.03, "Contralateral ear must receive BRIR head-shadow + room reflections")
        XCTAssertGreaterThan(rmsL, rmsR, "Ipsilateral ear should remain louder than contralateral ear")

        for s in outL + outR {
            XCTAssertTrue(s.isFinite)
            XCTAssertLessThanOrEqual(abs(s), 0.95)
        }
    }

    @MainActor
    func testManagerAdaptiveHeadphoneRoutingAndPersistence() throws {
        let suiteName = "com.coolmac.tests.cinema.hp.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let engine = MockCinemaTapEngine()
        engine.deviceName = "MacBook Pro Speakers"
        engine.deviceCategory = .builtInSpeakers
        let dsp = CinemaAudioDSP(sampleRate: 48_000.0)
        let manager = CinemaSoundManager(engine: engine, dsp: dsp, userDefaults: defaults, restoreSavedState: false)

        // Speaker detected -> speaker RACE engine
        XCTAssertFalse(manager.isUsingHeadphoneEngine)
        XCTAssertFalse(dsp.isHeadphoneOutput)

        // Manual override -> forces headphone spatial engine even on speaker/DAC
        manager.setOutputRoutingOverride(.forceHeadphones)
        XCTAssertTrue(manager.isUsingHeadphoneEngine)
        XCTAssertTrue(dsp.isHeadphoneOutput)

        // Auto-detect routing always wins on relaunch
        let restoredDSP = CinemaAudioDSP(sampleRate: 48_000.0)
        let restored = CinemaSoundManager(engine: engine, dsp: restoredDSP, userDefaults: defaults, restoreSavedState: false)
        XCTAssertEqual(restored.outputRoutingOverride, .auto)
        XCTAssertFalse(restored.isUsingHeadphoneEngine)
        XCTAssertFalse(restoredDSP.isHeadphoneOutput)
    }
}
