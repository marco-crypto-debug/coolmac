import Darwin
import Foundation
import Observation

@MainActor
@Observable
public final class AwakeSessionManager {
    public static let shared = AwakeSessionManager()

    public private(set) var phase: AwakeSessionPhase = .idle
    public var settings: AwakeSessionSettings {
        didSet {
            if isInitialized {
                persistSettings()
            }
        }
    }
    public private(set) var lidState: AwakeLidState = .open
    public private(set) var journal: AwakeRecoveryJournal = AwakeRecoveryJournal()
    public private(set) var remainingSeconds: TimeInterval = 0
    public private(set) var isBusy: Bool = false
    public private(set) var lastErrorMessage: String? = nil
    public private(set) var lastEndReason: AwakeSessionEndReason? = nil

    public var isSessionActive: Bool {
        if case .active = phase { return true }
        return false
    }

    public var activeSession: AwakeSession? {
        if case .active(let session) = phase { return session }
        return nil
    }

    public var shortCountdownText: String {
        guard let session = activeSession else { return "" }
        if session.isIndefinite { return "∞" }
        return AwakeSessionMath.formatCountdown(remainingSeconds)
    }

    private let backend: AwakeSystemBackend
    private let storageDirectory: URL
    private let clock: @Sendable () -> Date
    private let autoStartObservers: Bool
    private var isInitialized: Bool = false

    private var systemAssertionID: UInt32?
    private var displayAssertionID: UInt32?
    private var countdownTimer: Timer?
    private var lowPowerHeldByFloorRule: Bool = false
    private var postWakeBrightnessTask: Task<Void, Never>?
    public var postWakeBrightnessGuardDelays: [TimeInterval]
    public var onBuiltinLidDarkeningChanged: (@MainActor (Bool) -> Void)?

    private var settingsURL: URL { storageDirectory.appendingPathComponent("awake-settings.json") }
    private var sessionURL: URL { storageDirectory.appendingPathComponent("awake-session.json") }
    private var journalURL: URL { storageDirectory.appendingPathComponent("awake-journal.json") }

    public init(
        backend: AwakeSystemBackend = LiveAwakeSystemBackend.shared,
        storageDirectory: URL? = nil,
        clock: @escaping @Sendable () -> Date = { Date() },
        autoStartObservers: Bool = true
    ) {
        self.backend = backend
        self.clock = clock
        self.autoStartObservers = autoStartObservers
        self.postWakeBrightnessGuardDelays = autoStartObservers ? [0.35, 1.0] : []
        if autoStartObservers {
            self.onBuiltinLidDarkeningChanged = { active in
                DisplayControlManager.shared.setBuiltinLidDarkening(active)
            }
        }
        if let storageDirectory {
            self.storageDirectory = storageDirectory
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
            self.storageDirectory = appSupport.appendingPathComponent("CoolMac", isDirectory: true)
        }
        self.settings = Self.loadJSON(AwakeSessionSettings.self, from: self.storageDirectory.appendingPathComponent("awake-settings.json")) ?? AwakeSessionSettings()
        self.journal = Self.loadJSON(AwakeRecoveryJournal.self, from: self.storageDirectory.appendingPathComponent("awake-journal.json")) ?? AwakeRecoveryJournal()
        self.lidState = backend.currentLidState()
        self.isInitialized = true

        if autoStartObservers {
            startLidObserver()
        }
    }

    // MARK: - Session Lifecycle

    public func startSession(
        duration: TimeInterval? = nil,
        allowClosedLid: Bool? = nil,
        keepScreenAwake: Bool? = nil
    ) async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        lastErrorMessage = nil

        if case .needsRecovery = phase {
            await undoJournaledSideEffects()
            if journal.isDirty {
                phase = .needsRecovery(AwakeRecoverySummary.from(journal: journal, lastError: lastErrorMessage))
                return
            }
        } else if case .active = phase {
            stopCountdownTimer()
            releaseAllAssertions()
            await undoJournaledSideEffects()
            if journal.isDirty {
                phase = .needsRecovery(AwakeRecoverySummary.from(journal: journal, lastError: lastErrorMessage))
                return
            }
        }

        let now = clock()
        let endsAt: Date? = duration.map { now.addingTimeInterval(AwakeSessionMath.clampDuration($0)) }
        let useClosedLid = allowClosedLid ?? settings.allowClosedLid
        let useScreenAwake = keepScreenAwake ?? settings.keepScreenAwake

        let session = AwakeSession(
            startedAt: now,
            endsAt: endsAt,
            extensions: [],
            allowClosedLid: useClosedLid,
            keepScreenAwake: useScreenAwake
        )

        systemAssertionID = backend.acquireSystemAwakeAssertion(reason: "CoolMac awake session")
        if useScreenAwake {
            displayAssertionID = backend.acquireDisplayAwakeAssertion(reason: "CoolMac keep display awake")
        }

        if useClosedLid {
            let alreadyDisabled = backend.readClosedLidSleepDisabled() == true
            if !alreadyDisabled {
                journal.sleepDisabledByUs = true
                journal.sessionEndsAt = session.endsAt
                persistJournal()

                let result = await backend.setClosedLidSleepDisabled(true)
                if case .failure(let error) = result {
                    journal.sleepDisabledByUs = false
                    journal.sessionEndsAt = nil
                    persistJournal()
                    releaseAllAssertions()
                    lastErrorMessage = error.localizedDescription
                    return
                }
            }
        }

        journal.sessionEndsAt = session.endsAt
        persistJournal()
        persistSession(session)

        phase = .active(session)
        remainingSeconds = session.isIndefinite ? 0 : session.remaining(at: now)
        lastEndReason = nil
        lowPowerHeldByFloorRule = false

        if autoStartObservers && !session.isIndefinite {
            startCountdownTimer()
        } else {
            stopCountdownTimer()
        }

        lidState = backend.currentLidState()
        if lidState == .closed {
            await applyLidClosedActions()
        }
    }

    public func updateTimer(duration: TimeInterval?) async {
        guard case .active(var session) = phase else { return }
        let now = clock()
        if let duration {
            session.endsAt = now.addingTimeInterval(AwakeSessionMath.clampDuration(duration))
        } else {
            session.endsAt = nil
        }
        journal.sessionEndsAt = session.endsAt
        persistSession(session)
        persistJournal()

        phase = .active(session)
        remainingSeconds = session.isIndefinite ? 0 : session.remaining(at: now)
        if autoStartObservers && !session.isIndefinite {
            startCountdownTimer()
        } else {
            stopCountdownTimer()
        }
    }

    public func extendSession(by seconds: TimeInterval) async {
        guard seconds.isFinite, seconds > 0, case .active(var session) = phase else { return }
        let now = clock()
        let baseEnd = session.endsAt ?? now
        let maxEnd = now.addingTimeInterval(AwakeSessionMath.maxDurationSeconds)
        let proposedEnd = min(maxEnd, baseEnd.addingTimeInterval(seconds))
        let actualAdded = max(0, proposedEnd.timeIntervalSince(baseEnd))
        guard actualAdded > 0 else { return }

        session.endsAt = proposedEnd
        session.extensions.append(actualAdded)
        journal.sessionEndsAt = session.endsAt
        persistSession(session)
        persistJournal()

        phase = .active(session)
        remainingSeconds = session.remaining(at: now)
        if autoStartObservers {
            startCountdownTimer()
        }
    }

    public func endSession(reason: AwakeSessionEndReason = .user) async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        lastErrorMessage = nil

        stopCountdownTimer()
        releaseAllAssertions()
        removeFile(at: sessionURL)
        lowPowerHeldByFloorRule = false

        let currentLid = lidState
        let shouldSleepAfterEnd: Bool = {
            guard currentLid == .closed else { return false }
            switch reason {
            case .timerExpired:
                return settings.sleepOnTimerEndWithLidClosed
            case .batteryFloor, .thermalCritical:
                return true
            case .user, .appTerminating, .recovery:
                return false
            }
        }()

        await undoJournaledSideEffects()
        lastEndReason = reason
        remainingSeconds = 0

        if journal.isDirty {
            phase = .needsRecovery(AwakeRecoverySummary.from(journal: journal, lastError: lastErrorMessage))
        } else {
            phase = .idle
            if shouldSleepAfterEnd {
                _ = backend.sleepSystemNow()
            }
        }
    }

    public func reconcileOnLaunch() async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        lastErrorMessage = nil

        journal = Self.loadJSON(AwakeRecoveryJournal.self, from: journalURL) ?? AwakeRecoveryJournal()
        lidState = backend.currentLidState()
        let persistedSession = Self.loadJSON(AwakeSession.self, from: sessionURL)
        let now = clock()

        if let session = persistedSession, !session.isExpired(at: now) {
            if systemAssertionID == nil {
                systemAssertionID = backend.acquireSystemAwakeAssertion(reason: "CoolMac resumed awake session")
            }
            if session.keepScreenAwake && displayAssertionID == nil {
                displayAssertionID = backend.acquireDisplayAwakeAssertion(reason: "CoolMac keep display awake")
            }
            if session.allowClosedLid && backend.readClosedLidSleepDisabled() != true {
                journal.sleepDisabledByUs = true
                journal.sessionEndsAt = session.endsAt
                persistJournal()
                if case .failure(let error) = await backend.setClosedLidSleepDisabled(true) {
                    journal.sleepDisabledByUs = false
                    persistJournal()
                    lastErrorMessage = error.localizedDescription
                }
            }

            phase = .active(session)
            remainingSeconds = session.remaining(at: now)
            if autoStartObservers {
                startCountdownTimer()
            }
            if lidState == .open && journal.hasLidActions {
                await undoLidActions(restoreLowPower: !lowPowerHeldByFloorRule)
            }
            return
        }

        if persistedSession != nil {
            removeFile(at: sessionURL)
        }

        if journal.isDirty {
            await undoJournaledSideEffects()
            if journal.isDirty {
                phase = .needsRecovery(AwakeRecoverySummary.from(journal: journal, lastError: lastErrorMessage))
            } else {
                phase = .idle
                lastEndReason = .recovery
            }
        } else {
            journal.sessionEndsAt = nil
            persistJournal()
            phase = .idle
        }
    }

    public func retryRecovery() async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        lastErrorMessage = nil

        await undoJournaledSideEffects()
        if journal.isDirty {
            phase = .needsRecovery(AwakeRecoverySummary.from(journal: journal, lastError: lastErrorMessage))
        } else {
            phase = .idle
            lastEndReason = .recovery
        }
    }

    // MARK: - Lid & Floor Rules

    public func handleLidStateChange(_ newState: AwakeLidState) async {
        lidState = newState
        guard case .active = phase else { return }

        switch newState {
        case .closed:
            await applyLidClosedActions()
        case .open:
            await undoLidActions(restoreLowPower: !lowPowerHeldByFloorRule)
        case .closedWithExternalDisplay:
            break
        }
    }

    public func evaluateFloorRules(
        onBattery: Bool,
        batteryPercent: Int?,
        thermalState: ProcessInfo.ThermalState
    ) async {
        guard case .active = phase else { return }

        let decision = AwakeFloorRules.evaluate(
            onBattery: onBattery,
            batteryPercent: batteryPercent,
            thermalState: thermalState,
            lidState: lidState,
            settings: settings
        )

        if let endReason = decision.shouldEndReason {
            await endSession(reason: endReason)
            return
        }

        lowPowerHeldByFloorRule = (decision.lowPowerCause == "thermal" || decision.lowPowerCause == "battery")

        if decision.shouldEnableLowPower {
            await enableLowPowerIfNeeded()
        } else if journal.lowPowerSetByUs {
            await disableLowPowerIfSetByUs()
        }
    }

    public func cleanupOnTermination() {
        cancelPostWakeBrightnessGuard()
        stopCountdownTimer()
        backend.stopObservingLid()
        releaseAllAssertions()
        removeFile(at: sessionURL)

        if !journal.savedAudioOutputs.isEmpty {
            var remaining: [SavedAudioMuteEntry] = []
            for entry in journal.savedAudioOutputs.reversed() {
                if !backend.restoreAudioOutput(entry) {
                    remaining.insert(entry, at: 0)
                }
            }
            journal.savedAudioOutputs = remaining
        }

        if let kb = journal.savedKeyboardBrightness {
            if backend.setKeyboardBrightness(kb) {
                journal.savedKeyboardBrightness = nil
            }
        }

        if let disp = journal.savedDisplayBrightness {
            if backend.setBuiltinDisplayBrightness(disp) {
                journal.savedDisplayBrightness = nil
            }
        }
        onBuiltinLidDarkeningChanged?(false)

        if journal.sleepDisabledByUs {
            if backend.setClosedLidSleepDisabledSynchronously(false) {
                journal.sleepDisabledByUs = false
            }
        }

        journal.sessionEndsAt = nil
        persistJournal()
        remainingSeconds = 0
        lastEndReason = .appTerminating
        phase = journal.isDirty ? .needsRecovery(AwakeRecoverySummary.from(journal: journal)) : .idle
    }

    // MARK: - Internal Actions

    private func cancelPostWakeBrightnessGuard() {
        postWakeBrightnessTask?.cancel()
        postWakeBrightnessTask = nil
    }

    private func schedulePostWakeBrightnessGuard(target: Float) {
        cancelPostWakeBrightnessGuard()
        guard target > 0.05, !postWakeBrightnessGuardDelays.isEmpty else { return }
        let delays = postWakeBrightnessGuardDelays
        postWakeBrightnessTask = Task { @MainActor [weak self] in
            var elapsed: TimeInterval = 0
            for delay in delays {
                let delta = max(0, delay - elapsed)
                elapsed = delay
                if delta > 0 {
                    try? await Task.sleep(nanoseconds: UInt64(delta * 1_000_000_000))
                }
                guard !Task.isCancelled, let self, self.lidState == .open else { return }
                if let pending = self.journal.savedDisplayBrightness {
                    if self.backend.setBuiltinDisplayBrightness(pending) {
                        self.journal.savedDisplayBrightness = nil
                        self.persistJournal()
                    }
                } else if let live = self.backend.getBuiltinDisplayBrightness(),
                          (live <= 0.05 || (target > 0.15 && live < min(target * 0.5, 0.25))) {
                    _ = self.backend.setBuiltinDisplayBrightness(target)
                }
            }
        }
    }

    private func applyLidClosedActions() async {
        cancelPostWakeBrightnessGuard()

        if settings.lockScreenOnLidClose {
            _ = backend.lockScreenImmediately()
        }

        if settings.darkenDisplayOnLidClose {
            onBuiltinLidDarkeningChanged?(true)
            if journal.savedDisplayBrightness == nil, let brightness = backend.getBuiltinDisplayBrightness() {
                if brightness > 0.02 {
                    journal.savedDisplayBrightness = brightness
                    persistJournal()
                }
                _ = backend.setBuiltinDisplayBrightness(0.0)
                backend.requestDisplaySleep()
            }
            if journal.savedKeyboardBrightness == nil, let kb = backend.getKeyboardBrightness() {
                journal.savedKeyboardBrightness = kb
                persistJournal()
                _ = backend.setKeyboardBrightness(0.0)
            }
        }

        if settings.muteAudioOnLidClose {
            if let entry = backend.muteDefaultAudioOutput() {
                if !journal.savedAudioOutputs.contains(where: { $0.deviceUID == entry.deviceUID }) {
                    journal.savedAudioOutputs.append(entry)
                    persistJournal()
                }
            }
        }

        if settings.lowPowerOnLidClose {
            await enableLowPowerIfNeeded()
        }
    }

    private func undoLidActions(restoreLowPower: Bool) async {
        cancelPostWakeBrightnessGuard()

        if let disp = journal.savedDisplayBrightness {
            backend.wakeDisplay()
            if backend.setBuiltinDisplayBrightness(disp) {
                journal.savedDisplayBrightness = nil
            }
            onBuiltinLidDarkeningChanged?(false)
            schedulePostWakeBrightnessGuard(target: disp)
        } else {
            onBuiltinLidDarkeningChanged?(false)
        }

        if let kb = journal.savedKeyboardBrightness {
            if backend.setKeyboardBrightness(kb) {
                journal.savedKeyboardBrightness = nil
            }
        }

        if !journal.savedAudioOutputs.isEmpty {
            var remaining: [SavedAudioMuteEntry] = []
            for entry in journal.savedAudioOutputs.reversed() {
                if !backend.restoreAudioOutput(entry) {
                    remaining.insert(entry, at: 0)
                }
            }
            journal.savedAudioOutputs = remaining
        }

        if restoreLowPower && journal.lowPowerSetByUs {
            await disableLowPowerIfSetByUs()
        }

        persistJournal()
    }

    private func undoJournaledSideEffects() async {
        cancelPostWakeBrightnessGuard()

        if !journal.savedAudioOutputs.isEmpty {
            var remaining: [SavedAudioMuteEntry] = []
            for entry in journal.savedAudioOutputs.reversed() {
                if !backend.restoreAudioOutput(entry) {
                    remaining.insert(entry, at: 0)
                }
            }
            journal.savedAudioOutputs = remaining
        }

        if let kb = journal.savedKeyboardBrightness {
            if backend.setKeyboardBrightness(kb) {
                journal.savedKeyboardBrightness = nil
            }
        }

        if let disp = journal.savedDisplayBrightness {
            if lidState == .open {
                backend.wakeDisplay()
            }
            if backend.setBuiltinDisplayBrightness(disp) {
                journal.savedDisplayBrightness = nil
            }
        }
        onBuiltinLidDarkeningChanged?(false)

        if journal.lowPowerSetByUs {
            await disableLowPowerIfSetByUs()
        }

        if journal.sleepDisabledByUs {
            let result = await backend.setClosedLidSleepDisabled(false)
            switch result {
            case .success:
                journal.sleepDisabledByUs = false
            case .failure(let error):
                lastErrorMessage = error.localizedDescription
            }
        }

        journal.sessionEndsAt = nil
        persistJournal()
    }

    private func enableLowPowerIfNeeded() async {
        guard !journal.lowPowerSetByUs else { return }
        if backend.readLowPowerMode() == true { return }

        journal.lowPowerSetByUs = true
        persistJournal()

        let result = await backend.setLowPowerMode(true)
        if case .failure(let error) = result {
            journal.lowPowerSetByUs = false
            persistJournal()
            lastErrorMessage = error.localizedDescription
        }
    }

    private func disableLowPowerIfSetByUs() async {
        guard journal.lowPowerSetByUs else { return }
        let result = await backend.setLowPowerMode(false)
        switch result {
        case .success:
            journal.lowPowerSetByUs = false
            persistJournal()
        case .failure(let error):
            lastErrorMessage = error.localizedDescription
        }
    }

    private func releaseAllAssertions() {
        if let id = systemAssertionID {
            backend.releaseAssertion(id)
            systemAssertionID = nil
        }
        if let id = displayAssertionID {
            backend.releaseAssertion(id)
            displayAssertionID = nil
        }
    }

    // MARK: - Timers & Observers

    private func startLidObserver() {
        backend.startObservingLid { [weak self] newState in
            Task { @MainActor in
                await self?.handleLidStateChange(newState)
            }
        }
    }

    private func startCountdownTimer() {
        stopCountdownTimer()
        let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                await self?.tickCountdown()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        countdownTimer = timer
    }

    private func stopCountdownTimer() {
        countdownTimer?.invalidate()
        countdownTimer = nil
    }

    public func tickCountdown() async {
        guard case .active(let session) = phase else {
            stopCountdownTimer()
            return
        }
        let now = clock()
        let remaining = session.remaining(at: now)
        remainingSeconds = remaining
        if session.isExpired(at: now) {
            await endSession(reason: .timerExpired)
        }
    }

    // MARK: - Atomic Persistence

    private func persistSettings() {
        writeJSONAtomically(settings, to: settingsURL)
    }

    private func persistSession(_ session: AwakeSession) {
        writeJSONAtomically(session, to: sessionURL)
    }

    private func persistJournal() {
        if journal.isDirty || journal.sessionEndsAt != nil {
            writeJSONAtomically(journal, to: journalURL)
        } else {
            removeFile(at: journalURL)
        }
    }

    private func writeJSONAtomically<T: Encodable>(_ value: T, to url: URL) {
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: storageDirectory, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(value)
            let tmpURL = url.appendingPathExtension("tmp.\(UUID().uuidString)")
            try data.write(to: tmpURL, options: .atomic)
            if rename(tmpURL.path, url.path) != 0 {
                try? fm.removeItem(at: tmpURL)
            }
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }

    private func removeFile(at url: URL) {
        let fm = FileManager.default
        if fm.fileExists(atPath: url.path) {
            try? fm.removeItem(at: url)
        }
    }

    private static func loadJSON<T: Decodable>(_ type: T.Type, from url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(type, from: data)
    }
}
