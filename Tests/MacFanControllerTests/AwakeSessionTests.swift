import AppKit
import SwiftUI
import XCTest
@testable import MacFanController

private final class FakeClock: @unchecked Sendable {
    private let lock = NSLock()
    private var current: Date

    init(_ start: Date = Date(timeIntervalSince1970: 1_765_000_000)) {
        self.current = start
    }

    func now() -> Date {
        lock.lock()
        defer { lock.unlock() }
        return current
    }

    func advance(by seconds: TimeInterval) {
        lock.lock()
        current = current.addingTimeInterval(seconds)
        lock.unlock()
    }
}

private struct FakeBackendError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

private final class FakeAwakeSystemBackend: AwakeSystemBackend, @unchecked Sendable {
    private let lock = NSLock()

    var nextAssertionID: UInt32 = 100
    var activeSystemAssertions: [UInt32] = []
    var activeDisplayAssertions: [UInt32] = []
    var releasedAssertions: [UInt32] = []

    var closedLidSleepDisabled: Bool = false
    var setClosedLidCalls: [Bool] = []
    var setClosedLidSyncCalls: [Bool] = []
    var failClosedLidEnable: Bool = false
    var failClosedLidDisable: Bool = false
    var failClosedLidSyncDisable: Bool = false

    var lowPowerMode: Bool = false
    var setLowPowerCalls: [Bool] = []
    var failLowPowerDisable: Bool = false

    var lidState: AwakeLidState = .open
    var lidObserverStarted: Bool = false
    var lidObserverStopped: Bool = false

    var displayBrightness: Float = 0.75
    var displayBrightnessSets: [Float] = []
    var displaySleepRequests: Int = 0
    var displayWakeRequests: Int = 0

    var keyboardBrightness: Float = 0.5
    var keyboardBrightnessSets: [Float] = []

    var audioDeviceUID: String = "BuiltInSpeakerDevice"
    var audioDeviceName: String = "MacBook Pro Speakers"
    var audioMuted: Bool = false
    var audioMuteCalls: Int = 0
    var audioRestores: [SavedAudioMuteEntry] = []
    var failAudioRestore: Bool = false

    var lockScreenCalls: Int = 0
    var sleepSystemCalls: Int = 0

    func acquireSystemAwakeAssertion(reason: String) -> UInt32? {
        lock.lock()
        defer { lock.unlock() }
        let id = nextAssertionID
        nextAssertionID += 1
        activeSystemAssertions.append(id)
        return id
    }

    func acquireDisplayAwakeAssertion(reason: String) -> UInt32? {
        lock.lock()
        defer { lock.unlock() }
        let id = nextAssertionID
        nextAssertionID += 1
        activeDisplayAssertions.append(id)
        return id
    }

    func releaseAssertion(_ id: UInt32) {
        lock.lock()
        defer { lock.unlock() }
        releasedAssertions.append(id)
        activeSystemAssertions.removeAll { $0 == id }
        activeDisplayAssertions.removeAll { $0 == id }
    }

    func setClosedLidSleepDisabled(_ disabled: Bool) async -> Result<Void, Error> {
        lock.withLock {
            setClosedLidCalls.append(disabled)
            if disabled && failClosedLidEnable {
                return .failure(FakeBackendError(message: "helper refused disablesleep 1"))
            }
            if !disabled && failClosedLidDisable {
                return .failure(FakeBackendError(message: "helper refused disablesleep 0"))
            }
            closedLidSleepDisabled = disabled
            return .success(())
        }
    }

    func setClosedLidSleepDisabledSynchronously(_ disabled: Bool) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        setClosedLidSyncCalls.append(disabled)
        if !disabled && failClosedLidSyncDisable {
            return false
        }
        closedLidSleepDisabled = disabled
        return true
    }

    func readClosedLidSleepDisabled() -> Bool? {
        lock.lock()
        defer { lock.unlock() }
        return closedLidSleepDisabled
    }

    func setLowPowerMode(_ enabled: Bool) async -> Result<Void, Error> {
        lock.withLock {
            setLowPowerCalls.append(enabled)
            if !enabled && failLowPowerDisable {
                return .failure(FakeBackendError(message: "lpm restore failed"))
            }
            lowPowerMode = enabled
            return .success(())
        }
    }

    func readLowPowerMode() -> Bool? {
        lock.lock()
        defer { lock.unlock() }
        return lowPowerMode
    }

    func currentLidState() -> AwakeLidState {
        lock.lock()
        defer { lock.unlock() }
        return lidState
    }

    func startObservingLid(onChange: @escaping @Sendable (AwakeLidState) -> Void) {
        lock.lock()
        lidObserverStarted = true
        lock.unlock()
    }

    func stopObservingLid() {
        lock.lock()
        lidObserverStopped = true
        lock.unlock()
    }

    func getBuiltinDisplayBrightness() -> Float? {
        lock.lock()
        defer { lock.unlock() }
        return displayBrightness
    }

    func setBuiltinDisplayBrightness(_ value: Float) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        displayBrightness = value
        displayBrightnessSets.append(value)
        return true
    }

    func requestDisplaySleep() {
        lock.lock()
        displaySleepRequests += 1
        lock.unlock()
    }

    func wakeDisplay() {
        lock.lock()
        displayWakeRequests += 1
        lock.unlock()
    }

    func getKeyboardBrightness() -> Float? {
        lock.lock()
        defer { lock.unlock() }
        return keyboardBrightness
    }

    func setKeyboardBrightness(_ value: Float) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        keyboardBrightness = value
        keyboardBrightnessSets.append(value)
        return true
    }

    func muteDefaultAudioOutput() -> SavedAudioMuteEntry? {
        lock.lock()
        defer { lock.unlock() }
        let entry = SavedAudioMuteEntry(deviceUID: audioDeviceUID, name: audioDeviceName, wasMuted: audioMuted)
        audioMuted = true
        audioMuteCalls += 1
        return entry
    }

    func restoreAudioOutput(_ entry: SavedAudioMuteEntry) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if failAudioRestore { return false }
        audioMuted = entry.wasMuted
        audioRestores.append(entry)
        return true
    }

    func lockScreenImmediately() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        lockScreenCalls += 1
        return true
    }

    func sleepSystemNow() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        sleepSystemCalls += 1
        return true
    }
}

final class AwakeSessionTests: XCTestCase {
    private var tempDirs: [URL] = []

    override func tearDown() {
        for dir in tempDirs {
            try? FileManager.default.removeItem(at: dir)
        }
        tempDirs.removeAll()
        super.tearDown()
    }

    private func makeTempDir() -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("coolmac-awake-tests-\(UUID().uuidString)", isDirectory: true)
        tempDirs.append(url)
        return url
    }

    @MainActor
    private func makeManager(
        backend: FakeAwakeSystemBackend = FakeAwakeSystemBackend(),
        clock: FakeClock = FakeClock(),
        storageDir: URL? = nil
    ) -> (AwakeSessionManager, FakeAwakeSystemBackend, FakeClock, URL) {
        let dir = storageDir ?? makeTempDir()
        let manager = AwakeSessionManager(
            backend: backend,
            storageDirectory: dir,
            clock: { clock.now() },
            autoStartObservers: false
        )
        return (manager, backend, clock, dir)
    }

    func testAwakeSessionMathClampingAndFormatting() {
        XCTAssertEqual(AwakeSessionMath.clampDuration(10), AwakeSessionMath.minDurationSeconds)
        XCTAssertEqual(AwakeSessionMath.clampDuration(999_999), AwakeSessionMath.maxDurationSeconds)
        XCTAssertEqual(AwakeSessionMath.clampDuration(.nan), 3600)
        XCTAssertEqual(AwakeSessionMath.clampDuration(.infinity), 3600)
        XCTAssertEqual(AwakeSessionMath.clampDuration(1800), 1800)

        XCTAssertEqual(AwakeSessionMath.formatCountdown(0), "0s")
        XCTAssertEqual(AwakeSessionMath.formatCountdown(45), "45s")
        XCTAssertEqual(AwakeSessionMath.formatCountdown(90), "1m 30s")
        XCTAssertEqual(AwakeSessionMath.formatCountdown(3660), "1h 01m")
        XCTAssertEqual(AwakeSessionMath.formatCountdown(86400), "1d")
        XCTAssertEqual(AwakeSessionMath.formatCountdown(90000), "1d 1h")
    }

    func testAwakeFloorRulesDecisionTable() {
        let settings = AwakeSessionSettings(
            lowPowerOnLidClose: true,
            batteryLowPowerFloorPercent: 40,
            batteryEndFloorPercent: 10,
            thermalRulesEnabled: true
        )

        let batLPM = AwakeFloorRules.evaluate(onBattery: true, batteryPercent: 35, thermalState: .nominal, lidState: .open, settings: settings)
        XCTAssertNil(batLPM.shouldEndReason)
        XCTAssertTrue(batLPM.shouldEnableLowPower)
        XCTAssertEqual(batLPM.lowPowerCause, "battery")

        let batEnd = AwakeFloorRules.evaluate(onBattery: true, batteryPercent: 10, thermalState: .nominal, lidState: .open, settings: settings)
        XCTAssertEqual(batEnd.shouldEndReason, .batteryFloor)
        XCTAssertTrue(batEnd.shouldEnableLowPower)

        var zeroEndSettings = settings
        zeroEndSettings.batteryEndFloorPercent = 0
        let noEnd = AwakeFloorRules.evaluate(onBattery: true, batteryPercent: 5, thermalState: .nominal, lidState: .open, settings: zeroEndSettings)
        XCTAssertNil(noEnd.shouldEndReason)
        XCTAssertTrue(noEnd.shouldEnableLowPower)

        let acPower = AwakeFloorRules.evaluate(onBattery: false, batteryPercent: 5, thermalState: .nominal, lidState: .open, settings: settings)
        XCTAssertNil(acPower.shouldEndReason)
        XCTAssertFalse(acPower.shouldEnableLowPower)

        let seriousHeat = AwakeFloorRules.evaluate(onBattery: false, batteryPercent: 90, thermalState: .serious, lidState: .open, settings: settings)
        XCTAssertNil(seriousHeat.shouldEndReason)
        XCTAssertTrue(seriousHeat.shouldEnableLowPower)
        XCTAssertEqual(seriousHeat.lowPowerCause, "thermal")

        let criticalHeat = AwakeFloorRules.evaluate(onBattery: false, batteryPercent: 90, thermalState: .critical, lidState: .open, settings: settings)
        XCTAssertEqual(criticalHeat.shouldEndReason, .thermalCritical)
        XCTAssertTrue(criticalHeat.shouldEnableLowPower)

        let lidClosedLPM = AwakeFloorRules.evaluate(onBattery: false, batteryPercent: 100, thermalState: .nominal, lidState: .closed, settings: settings)
        XCTAssertNil(lidClosedLPM.shouldEndReason)
        XCTAssertTrue(lidClosedLPM.shouldEnableLowPower)
        XCTAssertEqual(lidClosedLPM.lowPowerCause, "lidClosed")
    }

    func testAwakeSessionSettingsCodableRoundTripAndTolerantDecoding() throws {
        let original = AwakeSessionSettings(
            defaultDurationSeconds: 7200,
            allowClosedLid: true,
            keepScreenAwake: true,
            darkenDisplayOnLidClose: false,
            muteAudioOnLidClose: false,
            lockScreenOnLidClose: true,
            lowPowerOnLidClose: false,
            batteryLowPowerFloorPercent: 50,
            batteryEndFloorPercent: 15,
            thermalRulesEnabled: false,
            sleepOnTimerEndWithLidClosed: false
        )
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(AwakeSessionSettings.self, from: data)
        XCTAssertEqual(decoded, original)

        let partialJSON = Data("{\"allowClosedLid\": true, \"defaultDurationSeconds\": 10, \"batteryEndFloorPercent\": 150}".utf8)
        let tolerant = try JSONDecoder().decode(AwakeSessionSettings.self, from: partialJSON)
        XCTAssertTrue(tolerant.allowClosedLid)
        XCTAssertEqual(tolerant.defaultDurationSeconds, AwakeSessionMath.minDurationSeconds)
        XCTAssertEqual(tolerant.batteryEndFloorPercent, 100)
        XCTAssertEqual(tolerant.batteryLowPowerFloorPercent, 40)
        XCTAssertTrue(tolerant.thermalRulesEnabled)
    }

    @MainActor
    func testOpenLidSessionLifecycleDoesNotCallPmset() async {
        let (manager, backend, clock, _) = makeManager()
        manager.settings.allowClosedLid = false
        manager.settings.keepScreenAwake = true

        await manager.startSession(duration: 1800)
        XCTAssertTrue(manager.isSessionActive)
        XCTAssertEqual(backend.activeSystemAssertions.count, 1)
        XCTAssertEqual(backend.activeDisplayAssertions.count, 1)
        XCTAssertTrue(backend.setClosedLidCalls.isEmpty)
        XCTAssertEqual(manager.remainingSeconds, 1800, accuracy: 0.5)

        await manager.extendSession(by: 900)
        XCTAssertEqual(manager.activeSession?.extensions, [900])
        XCTAssertEqual(manager.remainingSeconds, 2700, accuracy: 0.5)

        clock.advance(by: 2700)
        await manager.tickCountdown()
        XCTAssertEqual(manager.phase, .idle)
        XCTAssertEqual(manager.lastEndReason, .timerExpired)
        XCTAssertTrue(backend.activeSystemAssertions.isEmpty)
        XCTAssertTrue(backend.activeDisplayAssertions.isEmpty)
        XCTAssertTrue(backend.setClosedLidCalls.isEmpty)
        XCTAssertEqual(backend.sleepSystemCalls, 0)

        await manager.startSession(duration: 600)
        XCTAssertTrue(manager.isSessionActive)
        await manager.endSession(reason: .user)
        XCTAssertEqual(manager.phase, .idle)
        XCTAssertEqual(manager.lastEndReason, .user)
    }

    @MainActor
    func testClosedLidSessionJournalAndSleepOnTimerExpiration() async {
        let (manager, backend, clock, dir) = makeManager()
        manager.settings.allowClosedLid = true
        manager.settings.sleepOnTimerEndWithLidClosed = true
        manager.settings.darkenDisplayOnLidClose = false
        manager.settings.muteAudioOnLidClose = false
        manager.settings.lowPowerOnLidClose = false

        await manager.startSession(duration: 600)
        XCTAssertTrue(backend.closedLidSleepDisabled)
        XCTAssertEqual(backend.setClosedLidCalls, [true])
        XCTAssertTrue(manager.journal.sleepDisabledByUs)
        XCTAssertTrue(FileManager.default.fileExists(atPath: dir.appendingPathComponent("awake-journal.json").path))

        backend.lidState = .closed
        await manager.handleLidStateChange(.closed)

        clock.advance(by: 600)
        await manager.tickCountdown()
        XCTAssertEqual(manager.phase, .idle)
        XCTAssertEqual(manager.lastEndReason, .timerExpired)
        XCTAssertFalse(backend.closedLidSleepDisabled)
        XCTAssertEqual(backend.setClosedLidCalls, [true, false])
        XCTAssertFalse(manager.journal.isDirty)
        XCTAssertEqual(backend.sleepSystemCalls, 1)
    }

    @MainActor
    func testCrashRecoveryPartialFailureRetryAndIdempotency() async throws {
        let dir = makeTempDir()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let dirtyJournal = AwakeRecoveryJournal(
            sleepDisabledByUs: true,
            lowPowerSetByUs: true,
            savedDisplayBrightness: 0.8,
            savedKeyboardBrightness: 0.4,
            savedAudioOutputs: [SavedAudioMuteEntry(deviceUID: "BuiltInSpeakerDevice", name: "Speakers", wasMuted: false)],
            sessionEndsAt: Date(timeIntervalSince1970: 1_764_999_000)
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let journalData = try encoder.encode(dirtyJournal)
        try journalData.write(to: dir.appendingPathComponent("awake-journal.json"))

        let backend = FakeAwakeSystemBackend()
        backend.closedLidSleepDisabled = true
        backend.lowPowerMode = true
        backend.displayBrightness = 0.0
        backend.keyboardBrightness = 0.0
        backend.audioMuted = true
        backend.failClosedLidDisable = true

        let (manager, _, _, _) = makeManager(backend: backend, storageDir: dir)
        await manager.reconcileOnLaunch()

        guard case .needsRecovery(let summary) = manager.phase else {
            XCTFail("Expected .needsRecovery when pmset disablesleep 0 fails")
            return
        }
        XCTAssertFalse(summary.pendingItems.isEmpty)
        XCTAssertEqual(backend.displayBrightness, 0.8, accuracy: 0.01)
        XCTAssertEqual(backend.keyboardBrightness, 0.4, accuracy: 0.01)
        XCTAssertFalse(backend.audioMuted)
        XCTAssertFalse(backend.lowPowerMode)
        XCTAssertTrue(manager.journal.sleepDisabledByUs)

        backend.failClosedLidDisable = false
        await manager.retryRecovery()
        XCTAssertEqual(manager.phase, .idle)
        XCTAssertEqual(manager.lastEndReason, .recovery)
        XCTAssertFalse(backend.closedLidSleepDisabled)
        XCTAssertFalse(manager.journal.isDirty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: dir.appendingPathComponent("awake-journal.json").path))

        let callsBeforeSecondReconcile = backend.setClosedLidCalls.count
        await manager.reconcileOnLaunch()
        XCTAssertEqual(manager.phase, .idle)
        XCTAssertEqual(backend.setClosedLidCalls.count, callsBeforeSecondReconcile)
    }

    @MainActor
    func testLidCloseOpenActionsAndExternalDisplayNoOp() async {
        let (manager, backend, _, _) = makeManager()
        manager.settings.lockScreenOnLidClose = true
        manager.settings.darkenDisplayOnLidClose = true
        manager.settings.muteAudioOnLidClose = true
        manager.settings.lowPowerOnLidClose = true

        // Idle lid close should be a no-op
        await manager.handleLidStateChange(.closed)
        XCTAssertEqual(backend.lockScreenCalls, 0)
        XCTAssertEqual(backend.audioMuteCalls, 0)
        XCTAssertTrue(backend.displayBrightnessSets.isEmpty)

        await manager.startSession(duration: 1800)
        await manager.handleLidStateChange(.closedWithExternalDisplay)
        XCTAssertEqual(backend.lockScreenCalls, 0)
        XCTAssertEqual(backend.audioMuteCalls, 0)

        await manager.handleLidStateChange(.closed)
        XCTAssertEqual(backend.lockScreenCalls, 1)
        XCTAssertEqual(backend.displayBrightness, 0.0, accuracy: 0.01)
        XCTAssertEqual(backend.keyboardBrightness, 0.0, accuracy: 0.01)
        XCTAssertEqual(backend.displaySleepRequests, 1)
        XCTAssertTrue(backend.audioMuted)
        XCTAssertTrue(backend.lowPowerMode)

        await manager.handleLidStateChange(.open)
        XCTAssertEqual(backend.displayBrightness, 0.75, accuracy: 0.01)
        XCTAssertEqual(backend.keyboardBrightness, 0.5, accuracy: 0.01)
        XCTAssertEqual(backend.displayWakeRequests, 1)
        XCTAssertFalse(backend.audioMuted)
        XCTAssertFalse(backend.lowPowerMode)
        XCTAssertFalse(manager.journal.hasLidActions)
    }

    @MainActor
    func testFloorRuleIntegrationBatteryAndThermal() async {
        let (manager, backend, _, _) = makeManager()
        manager.settings.allowClosedLid = true
        manager.settings.batteryLowPowerFloorPercent = 40
        manager.settings.batteryEndFloorPercent = 15
        manager.settings.thermalRulesEnabled = true
        manager.settings.darkenDisplayOnLidClose = false
        manager.settings.muteAudioOnLidClose = false
        manager.settings.lowPowerOnLidClose = false

        await manager.startSession(duration: 3600)
        await manager.evaluateFloorRules(onBattery: true, batteryPercent: 30, thermalState: .nominal)
        XCTAssertTrue(backend.lowPowerMode)
        XCTAssertTrue(manager.isSessionActive)

        await manager.handleLidStateChange(.closed)
        await manager.evaluateFloorRules(onBattery: true, batteryPercent: 12, thermalState: .nominal)
        XCTAssertEqual(manager.phase, .idle)
        XCTAssertEqual(manager.lastEndReason, .batteryFloor)
        XCTAssertFalse(backend.closedLidSleepDisabled)
        XCTAssertFalse(backend.lowPowerMode)
        XCTAssertEqual(backend.sleepSystemCalls, 1)

        backend.lidState = .open
        await manager.startSession(duration: 3600)
        await manager.evaluateFloorRules(onBattery: false, batteryPercent: 95, thermalState: .critical)
        XCTAssertEqual(manager.phase, .idle)
        XCTAssertEqual(manager.lastEndReason, .thermalCritical)
    }

    @MainActor
    func testCleanupOnTerminationRestoresSynchronously() async {
        let (manager, backend, _, dir) = makeManager()
        manager.settings.allowClosedLid = true
        manager.settings.darkenDisplayOnLidClose = true
        manager.settings.muteAudioOnLidClose = true
        manager.settings.lowPowerOnLidClose = false

        await manager.startSession(duration: 3600)
        await manager.handleLidStateChange(.closed)
        XCTAssertTrue(backend.closedLidSleepDisabled)
        XCTAssertTrue(backend.audioMuted)

        manager.cleanupOnTermination()
        XCTAssertEqual(manager.phase, .idle)
        XCTAssertEqual(manager.lastEndReason, .appTerminating)
        XCTAssertFalse(backend.closedLidSleepDisabled)
        XCTAssertEqual(backend.setClosedLidSyncCalls, [false])
        XCTAssertFalse(backend.audioMuted)
        XCTAssertEqual(backend.displayBrightness, 0.75, accuracy: 0.01)
        XCTAssertEqual(backend.keyboardBrightness, 0.5, accuracy: 0.01)
        XCTAssertTrue(backend.lidObserverStopped)
        XCTAssertFalse(manager.journal.isDirty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: dir.appendingPathComponent("awake-journal.json").path))
    }

    @MainActor
    func testOffscreenSwiftUIRenderingInLightAndDarkModes() async throws {
        let (manager, _, _, _) = makeManager()
        let vm = FanViewModel(autoStartTelemetry: false, awakeManager: manager)
        await manager.startSession(duration: 3600)

        for dark in [false, true] {
            let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)!

            let dashView = DashboardKeepAwakePage(manager: manager, viewModel: vm)
                .environment(\.colorScheme, dark ? .dark : .light)
                .frame(width: 720, height: 860)
            let dashHost = NSHostingView(rootView: dashView)
            dashHost.appearance = appearance
            dashHost.frame = NSRect(origin: .zero, size: NSSize(width: 720, height: 860))
            dashHost.layoutSubtreeIfNeeded()
            let dashRep = try XCTUnwrap(dashHost.bitmapImageRepForCachingDisplay(in: dashHost.bounds))
            appearance.performAsCurrentDrawingAppearance {
                dashHost.cacheDisplay(in: dashHost.bounds, to: dashRep)
            }
            XCTAssertGreaterThan(dashRep.pixelsWide, 0)

            let popView = PopoverKeepAwakePage(manager: manager, onBack: {}, onOpenDashboard: {})
                .environment(\.colorScheme, dark ? .dark : .light)
                .frame(width: 332, height: 420)
            let popHost = NSHostingView(rootView: popView)
            popHost.appearance = appearance
            popHost.frame = NSRect(origin: .zero, size: NSSize(width: 332, height: 420))
            popHost.layoutSubtreeIfNeeded()
            let popRep = try XCTUnwrap(popHost.bitmapImageRepForCachingDisplay(in: popHost.bounds))
            appearance.performAsCurrentDrawingAppearance {
                popHost.cacheDisplay(in: popHost.bounds, to: popRep)
            }
            XCTAssertGreaterThan(popRep.pixelsWide, 0)
        }
    }

    @MainActor
    func testIndefiniteSessionAndSeamlessTimerSwitching() async {
        let (manager, backend, clock, _) = makeManager()
        manager.settings.allowClosedLid = true

        await manager.startSession(duration: nil)
        XCTAssertTrue(manager.isSessionActive)
        XCTAssertTrue(manager.activeSession?.isIndefinite == true)
        XCTAssertEqual(manager.shortCountdownText, "∞")
        XCTAssertEqual(backend.setClosedLidCalls, [true])

        clock.advance(by: 600)
        await manager.tickCountdown()
        XCTAssertTrue(manager.isSessionActive)

        await manager.updateTimer(duration: 3600)
        XCTAssertFalse(manager.activeSession?.isIndefinite ?? true)
        XCTAssertEqual(manager.remainingSeconds, 3600, accuracy: 1.0)
        XCTAssertEqual(backend.setClosedLidCalls, [true])

        await manager.updateTimer(duration: nil)
        XCTAssertTrue(manager.activeSession?.isIndefinite == true)
        XCTAssertEqual(manager.shortCountdownText, "∞")
        XCTAssertEqual(backend.setClosedLidCalls, [true])

        await manager.updateTimer(duration: 600)
        clock.advance(by: 601)
        await manager.tickCountdown()
        XCTAssertEqual(manager.phase, .idle)
        XCTAssertEqual(manager.lastEndReason, .timerExpired)
        XCTAssertEqual(backend.setClosedLidCalls, [true, false])
    }

    func testLiveBackendRestoreAudioOutputTreatsDisconnectedDeviceAsResolved() {
        let backend = LiveAwakeSystemBackend()
        let ghostDevice = SavedAudioMuteEntry(
            deviceUID: "nonexistent-bluetooth-earbuds-uid-\(UUID().uuidString)",
            name: "Redmi Buds 5 Pro",
            wasMuted: false
        )
        XCTAssertTrue(backend.restoreAudioOutput(ghostDevice))
    }

    @MainActor
    func testLidOpenPostWakeBrightnessGuardRestoresSnappedLowBrightness() async {
        let (manager, backend, _, _) = makeManager()
        manager.settings.allowClosedLid = true
        manager.settings.darkenDisplayOnLidClose = true
        manager.settings.lockScreenOnLidClose = true
        manager.settings.lowPowerOnLidClose = false
        manager.settings.muteAudioOnLidClose = false
        manager.postWakeBrightnessGuardDelays = [0.02]

        var lidDarkeningEvents: [Bool] = []
        manager.onBuiltinLidDarkeningChanged = { lidDarkeningEvents.append($0) }

        await manager.startSession(duration: 1800)
        await manager.handleLidStateChange(.closed)
        XCTAssertEqual(lidDarkeningEvents, [true])
        XCTAssertEqual(backend.displayBrightness, 0.0, accuracy: 0.01)
        XCTAssertEqual(manager.journal.savedDisplayBrightness ?? -1, 0.75, accuracy: 0.01)

        await manager.handleLidStateChange(.open)
        XCTAssertEqual(lidDarkeningEvents, [true, false])
        XCTAssertEqual(backend.displayWakeRequests, 1)
        XCTAssertEqual(backend.displayBrightness, 0.75, accuracy: 0.01)

        // Simulate macOS CoreBrightness snapping backlight back down to near-zero right after panel wake.
        backend.displayBrightness = 0.04
        try? await Task.sleep(nanoseconds: 80_000_000)
        XCTAssertEqual(backend.displayBrightness, 0.75, accuracy: 0.01)
    }
}
