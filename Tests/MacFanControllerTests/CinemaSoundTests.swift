import Foundation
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
}
