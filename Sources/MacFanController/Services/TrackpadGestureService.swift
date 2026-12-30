import AppKit
import ApplicationServices
import CoreGraphics
import Darwin
import Foundation
import Observation

private struct MTPoint {
    var x: Float
    var y: Float
}

private struct MTVector {
    var position: MTPoint
    var velocity: MTPoint
}

// Matches Apple's private 64-bit MultitouchSupport.framework contact layout (96 bytes).
private struct MTTouch {
    var frame: Int32
    var timestamp: Double
    var identifier: Int32
    var state: Int32
    var fingerID: Int32
    var handID: Int32
    var normalizedVector: MTVector
    var total: Float
    var pressure: Float
    var angle: Float
    var majorAxis: Float
    var minorAxis: Float
    var absoluteVector: MTVector
    var field14: Int32
    var field15: Int32
    var density: Float
}

private typealias MTDeviceRef = UnsafeMutableRawPointer
private typealias MTActuatorRef = UnsafeMutableRawPointer
private typealias MTContactCallbackFunction = @convention(c) (
    MTDeviceRef?,
    UnsafeMutableRawPointer?,
    Int32,
    Double,
    Int32
) -> Int32
private typealias MTDeviceCreateListFn = @convention(c) () -> Unmanaged<CFArray>?
private typealias MTRegisterContactFrameCallbackFn = @convention(c) (MTDeviceRef, MTContactCallbackFunction) -> Void
private typealias MTUnregisterContactFrameCallbackFn = @convention(c) (MTDeviceRef, MTContactCallbackFunction) -> Void
private typealias MTDeviceStartFn = @convention(c) (MTDeviceRef, Int32) -> Void
private typealias MTDeviceStopFn = @convention(c) (MTDeviceRef) -> Void
private typealias MTDeviceGetDeviceIDFn = @convention(c) (MTDeviceRef, UnsafeMutablePointer<UInt64>) -> Int32
private typealias MTActuatorCreateFromDeviceIDFn = @convention(c) (UInt64) -> MTActuatorRef?
private typealias MTActuatorOpenFn = @convention(c) (MTActuatorRef) -> Int32
private typealias MTActuatorCloseFn = @convention(c) (MTActuatorRef) -> Int32
private typealias MTActuatorActuateFn = @convention(c) (MTActuatorRef, Int32, UInt32, Float, Float) -> Int32

private struct MultitouchAPI {
    let handle: UnsafeMutableRawPointer
    let createList: MTDeviceCreateListFn
    let registerCallback: MTRegisterContactFrameCallbackFn
    let unregisterCallback: MTUnregisterContactFrameCallbackFn
    let start: MTDeviceStartFn
    let stop: MTDeviceStopFn
    let getDeviceID: MTDeviceGetDeviceIDFn?
    let actuatorCreate: MTActuatorCreateFromDeviceIDFn?
    let actuatorOpen: MTActuatorOpenFn?
    let actuatorClose: MTActuatorCloseFn?
    let actuatorActuate: MTActuatorActuateFn?

    static func load() -> MultitouchAPI? {
        let path = "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport"
        guard let handle = dlopen(path, RTLD_LAZY) else { return nil }
        guard
            let createSym = dlsym(handle, "MTDeviceCreateList"),
            let regSym = dlsym(handle, "MTRegisterContactFrameCallback"),
            let unregSym = dlsym(handle, "MTUnregisterContactFrameCallback"),
            let startSym = dlsym(handle, "MTDeviceStart"),
            let stopSym = dlsym(handle, "MTDeviceStop")
        else {
            dlclose(handle)
            return nil
        }
        let getDeviceID = dlsym(handle, "MTDeviceGetDeviceID").map { unsafeBitCast($0, to: MTDeviceGetDeviceIDFn.self) }
        let actuatorCreate = dlsym(handle, "MTActuatorCreateFromDeviceID").map { unsafeBitCast($0, to: MTActuatorCreateFromDeviceIDFn.self) }
        let actuatorOpen = dlsym(handle, "MTActuatorOpen").map { unsafeBitCast($0, to: MTActuatorOpenFn.self) }
        let actuatorClose = dlsym(handle, "MTActuatorClose").map { unsafeBitCast($0, to: MTActuatorCloseFn.self) }
        let actuatorActuate = dlsym(handle, "MTActuatorActuate").map { unsafeBitCast($0, to: MTActuatorActuateFn.self) }

        return MultitouchAPI(
            handle: handle,
            createList: unsafeBitCast(createSym, to: MTDeviceCreateListFn.self),
            registerCallback: unsafeBitCast(regSym, to: MTRegisterContactFrameCallbackFn.self),
            unregisterCallback: unsafeBitCast(unregSym, to: MTUnregisterContactFrameCallbackFn.self),
            start: unsafeBitCast(startSym, to: MTDeviceStartFn.self),
            stop: unsafeBitCast(stopSym, to: MTDeviceStopFn.self),
            getDeviceID: getDeviceID,
            actuatorCreate: actuatorCreate,
            actuatorOpen: actuatorOpen,
            actuatorClose: actuatorClose,
            actuatorActuate: actuatorActuate
        )
    }
}

private final class MultitouchCallbackBridge: @unchecked Sendable {
    static let shared = MultitouchCallbackBridge()
    private let lock = NSLock()
    private var handler: ((TrackpadFrameInput) -> Void)?

    func setHandler(_ handler: ((TrackpadFrameInput) -> Void)?) {
        lock.lock()
        self.handler = handler
        lock.unlock()
    }

    func dispatch(_ frame: TrackpadFrameInput) {
        lock.lock()
        let currentHandler = handler
        lock.unlock()
        currentHandler?(frame)
    }
}

private let mtContactCallback: MTContactCallbackFunction = { _, touchesRawPtr, count, timestamp, _ in
    var points: [TrackpadTouchPoint] = []
    if let touchesRawPtr, count > 0 {
        let touchesPtr = touchesRawPtr.assumingMemoryBound(to: MTTouch.self)
        points.reserveCapacity(Int(count))
        for index in 0..<Int(count) {
            let touch = touchesPtr[index]
            // States 3 (making contact) and 4 (touching) represent active finger contacts.
            let isActive = (touch.state == 3 || touch.state == 4)
            points.append(TrackpadTouchPoint(
                identifier: touch.identifier,
                x: touch.normalizedVector.position.x,
                y: touch.normalizedVector.position.y,
                isActive: isActive
            ))
        }
    }
    let flags = CGEventSource.flagsState(.combinedSessionState)
    let modifiers = TrackpadModifierState(
        fn: flags.contains(.maskSecondaryFn),
        option: flags.contains(.maskAlternate),
        shift: flags.contains(.maskShift)
    )
    let frame = TrackpadFrameInput(timestamp: timestamp, touches: points, modifiers: modifiers)
    MultitouchCallbackBridge.shared.dispatch(frame)
    return 0
}

public final class MultitouchTrackpadMonitor: @unchecked Sendable {
    private let lock = NSLock()
    private var api: MultitouchAPI?
    private var retainedDevices: CFArray?
    private var activeDevices: [MTDeviceRef] = []
    private var isRunning: Bool = false

    public init() {
        self.api = MultitouchAPI.load()
    }

    deinit {
        stop()
        if let handle = api?.handle {
            dlclose(handle)
        }
    }

    public static func detectConnectedTrackpadCount() -> Int {
        guard let api = MultitouchAPI.load() else { return 0 }
        defer { dlclose(api.handle) }
        guard let list = api.createList()?.takeRetainedValue() else { return 0 }
        return CFArrayGetCount(list)
    }

    public var isAvailable: Bool {
        api != nil
    }

    @discardableResult
    public func start(onFrame: @escaping (TrackpadFrameInput) -> Void) -> Int {
        lock.lock()
        defer { lock.unlock() }

        stopLocked()

        guard let api else { return 0 }
        guard let list = api.createList()?.takeRetainedValue() else { return 0 }
        let count = CFArrayGetCount(list)
        guard count > 0 else { return 0 }

        MultitouchCallbackBridge.shared.setHandler(onFrame)
        retainedDevices = list

        var started: [MTDeviceRef] = []
        for i in 0..<count {
            guard let rawPtr = CFArrayGetValueAtIndex(list, i) else { continue }
            let device = UnsafeMutableRawPointer(mutating: rawPtr)
            api.registerCallback(device, mtContactCallback)
            api.start(device, 0)
            started.append(device)
        }
        activeDevices = started
        isRunning = !started.isEmpty
        return started.count
    }

    public func stop() {
        lock.lock()
        defer { lock.unlock() }
        stopLocked()
    }

    private func stopLocked() {
        guard isRunning || !activeDevices.isEmpty else { return }
        if let api {
            for device in activeDevices {
                api.unregisterCallback(device, mtContactCallback)
                api.stop(device)
            }
        }
        activeDevices.removeAll()
        retainedDevices = nil
        isRunning = false
        MultitouchCallbackBridge.shared.setHandler(nil)
    }
}

// Directly drives the Force Touch Taptic Engine via MTActuator so feedback stays crisp
// even when CoolMac runs as a background accessory app without a focused window.
private final class TrackpadHapticActuator: @unchecked Sendable {
    private let lock = NSLock()
    private var api: MultitouchAPI?
    private var actuators: [MTActuatorRef] = []

    init() {
        self.api = MultitouchAPI.load()
    }

    deinit {
        closeAll()
        if let handle = api?.handle {
            dlclose(handle)
        }
    }

    func prepare() {
        lock.lock()
        defer { lock.unlock() }
        ensureActuatorsLocked()
    }

    func closeAll() {
        lock.lock()
        defer { lock.unlock() }
        closeAllLocked()
    }

    @discardableResult
    func actuate(_ strength: TrackpadHapticStrength) -> Bool {
        guard strength != .off else { return true }
        let actuationID: Int32
        switch strength {
        case .off: return true
        case .light: actuationID = 3
        case .medium: actuationID = 4
        case .strong: actuationID = 6
        }

        lock.lock()
        defer { lock.unlock() }
        ensureActuatorsLocked()
        guard let actuateFn = api?.actuatorActuate, !actuators.isEmpty else {
            return false
        }

        var succeeded = false
        for actuator in actuators {
            if actuateFn(actuator, actuationID, 0, 0.0, 0.0) == 0 {
                succeeded = true
            }
        }
        if !succeeded {
            // Reopen actuators once in case sleep/wake invalidated the handles.
            closeAllLocked()
            ensureActuatorsLocked()
            for actuator in actuators {
                if actuateFn(actuator, actuationID, 0, 0.0, 0.0) == 0 {
                    succeeded = true
                }
            }
        }
        return succeeded
    }

    private func ensureActuatorsLocked() {
        guard actuators.isEmpty else { return }
        guard let api,
              let getDeviceID = api.getDeviceID,
              let createFn = api.actuatorCreate,
              let openFn = api.actuatorOpen,
              let list = api.createList()?.takeRetainedValue() else {
            return
        }
        let count = CFArrayGetCount(list)
        for i in 0..<count {
            guard let rawPtr = CFArrayGetValueAtIndex(list, i) else { continue }
            let device = UnsafeMutableRawPointer(mutating: rawPtr)
            var deviceID: UInt64 = 0
            guard getDeviceID(device, &deviceID) == 0, deviceID != 0 else { continue }
            guard let actuator = createFn(deviceID) else { continue }
            if openFn(actuator) == 0 {
                actuators.append(actuator)
            } else {
                Unmanaged<AnyObject>.fromOpaque(actuator).release()
            }
        }
    }

    private func closeAllLocked() {
        guard !actuators.isEmpty else { return }
        let closeFn = api?.actuatorClose
        for actuator in actuators {
            _ = closeFn?(actuator)
            Unmanaged<AnyObject>.fromOpaque(actuator).release()
        }
        actuators.removeAll()
    }
}

private final class SkyLightCursorBridge: @unchecked Sendable {
    static let shared = SkyLightCursorBridge()

    private typealias ConnectionIDFn = @convention(c) () -> UInt32
    private typealias SetConnectionPropertyFn = @convention(c) (UInt32, UInt32, CFString, CFTypeRef) -> Int32

    private let lock = NSLock()
    private var configured = false

    // Allows an LSUIElement background accessory app to freeze the hardware cursor via
    // CGAssociateMouseAndMouseCursorPosition(0) without being the frontmost app.
    func enableBackgroundCursorControl() {
        lock.lock()
        defer { lock.unlock() }
        guard !configured else { return }

        let path = "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight"
        guard let handle = dlopen(path, RTLD_LAZY) else { return }
        let connSym = dlsym(handle, "SLSMainConnectionID") ?? dlsym(handle, "_CGSDefaultConnection")
        let setSym = dlsym(handle, "SLSSetConnectionProperty") ?? dlsym(handle, "CGSSetConnectionProperty")
        guard let connSym, let setSym else { return }

        let getConn = unsafeBitCast(connSym, to: ConnectionIDFn.self)
        let setProp = unsafeBitCast(setSym, to: SetConnectionPropertyFn.self)
        let cid = getConn()
        guard cid != 0 else { return }

        _ = setProp(cid, cid, "SetsCursorInBackground" as CFString, kCFBooleanTrue)
        configured = true
    }
}

private final class PointerHoldTapBridge: @unchecked Sendable {
    static let shared = PointerHoldTapBridge()
    private let lock = NSLock()
    private var frozen: Bool = false
    private var anchor: CGPoint? = nil
    private var tap: CFMachPort?

    func frozenState() -> (isFrozen: Bool, anchor: CGPoint?) {
        lock.lock()
        let state = (frozen, anchor)
        lock.unlock()
        return state
    }

    func setFrozen(_ value: Bool, anchor: CGPoint? = nil) {
        lock.lock()
        frozen = value
        if value {
            if let anchor {
                self.anchor = anchor
            }
        } else {
            self.anchor = nil
        }
        lock.unlock()
    }

    func setTap(_ port: CFMachPort?) {
        lock.lock()
        tap = port
        lock.unlock()
    }

    func reenableTap() {
        lock.lock()
        let port = tap
        lock.unlock()
        if let port {
            CGEvent.tapEnable(tap: port, enable: true)
        }
    }
}

private let pointerHoldEventTapCallback: CGEventTapCallBack = { _, type, event, _ in
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        PointerHoldTapBridge.shared.reenableTap()
        return Unmanaged.passUnretained(event)
    }
    if type == .mouseMoved || type == .leftMouseDragged || type == .rightMouseDragged || type == .otherMouseDragged {
        let state = PointerHoldTapBridge.shared.frozenState()
        if state.isFrozen {
            if let anchor = state.anchor {
                CGWarpMouseCursorPosition(anchor)
            }
            return nil
        }
    }
    return Unmanaged.passUnretained(event)
}

private final class PointerHoldController: @unchecked Sendable {
    private let lock = NSLock()
    private var isHeld: Bool = false
    private var anchorPoint: CGPoint? = nil
    private var eventTap: CFMachPort? = nil
    private var runLoopSource: CFRunLoopSource? = nil
    private var tapRunLoop: CFRunLoop? = nil
    private var pendingReleaseWorkItem: DispatchWorkItem? = nil
    private let releaseQueue = DispatchQueue(label: "com.coolmac.trackpad.pointerrelease", qos: .userInteractive)

    var isTapActive: Bool {
        lock.lock()
        let active = (eventTap != nil)
        lock.unlock()
        return active
    }

    func startTapIfNeeded() {
        SkyLightCursorBridge.shared.enableBackgroundCursorControl()
        lock.lock()
        if eventTap != nil {
            lock.unlock()
            return
        }
        lock.unlock()

        let mask = CGEventMask(1 << CGEventType.mouseMoved.rawValue)
            | CGEventMask(1 << CGEventType.leftMouseDragged.rawValue)
            | CGEventMask(1 << CGEventType.rightMouseDragged.rawValue)
            | CGEventMask(1 << CGEventType.otherMouseDragged.rawValue)
        let tap = CGEvent.tapCreate(
            tap: .cghidEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: pointerHoldEventTapCallback,
            userInfo: nil
        ) ?? CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: pointerHoldEventTapCallback,
            userInfo: nil
        )
        guard let tap else {
            return
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        lock.lock()
        self.eventTap = tap
        self.runLoopSource = source
        lock.unlock()
        PointerHoldTapBridge.shared.setTap(tap)

        let ready = DispatchSemaphore(value: 0)
        let thread = Thread { [weak self] in
            let runLoop = CFRunLoopGetCurrent()
            if let self {
                self.lock.lock()
                self.tapRunLoop = runLoop
                let localSource = self.runLoopSource
                let localTap = self.eventTap
                self.lock.unlock()
                if let localSource {
                    CFRunLoopAddSource(runLoop, localSource, .commonModes)
                }
                if let localTap {
                    CGEvent.tapEnable(tap: localTap, enable: true)
                }
            }
            ready.signal()
            CFRunLoopRun()
        }
        thread.name = "com.coolmac.trackpad.pointerhold"
        thread.qualityOfService = .userInteractive
        thread.start()
        _ = ready.wait(timeout: .now() + 0.5)
    }

    func captureAnchor() {
        let location = CGEvent(source: nil)?.location
        lock.lock()
        anchorPoint = location
        lock.unlock()
    }

    func setHeld(_ shouldHold: Bool, warpToAnchor: Bool = false, releaseGrace: Bool = false) {
        SkyLightCursorBridge.shared.enableBackgroundCursorControl()
        if shouldHold && !isTapActive && AXIsProcessTrusted() {
            startTapIfNeeded()
        }
        lock.lock()
        if shouldHold {
            pendingReleaseWorkItem?.cancel()
            pendingReleaseWorkItem = nil
            let changed = !isHeld
            isHeld = true
            if anchorPoint == nil {
                anchorPoint = CGEvent(source: nil)?.location
            }
            let anchor = anchorPoint
            lock.unlock()

            PointerHoldTapBridge.shared.setFrozen(true, anchor: anchor)
            if changed {
                CGAssociateMouseAndMouseCursorPosition(0)
            }
            if let anchor, (changed || warpToAnchor), let current = CGEvent(source: nil)?.location {
                if hypot(current.x - anchor.x, current.y - anchor.y) > 0.5 {
                    CGWarpMouseCursorPosition(anchor)
                }
            }
            return
        }

        guard isHeld else {
            pendingReleaseWorkItem?.cancel()
            pendingReleaseWorkItem = nil
            anchorPoint = nil
            lock.unlock()
            PointerHoldTapBridge.shared.setFrozen(false)
            return
        }

        if releaseGrace {
            if pendingReleaseWorkItem == nil {
                let work = DispatchWorkItem { [weak self] in
                    self?.completeRelease()
                }
                pendingReleaseWorkItem = work
                lock.unlock()
                releaseQueue.asyncAfter(deadline: .now() + 0.045, execute: work)
            } else {
                lock.unlock()
            }
            return
        }

        pendingReleaseWorkItem?.cancel()
        pendingReleaseWorkItem = nil
        isHeld = false
        anchorPoint = nil
        lock.unlock()

        PointerHoldTapBridge.shared.setFrozen(false)
        CGAssociateMouseAndMouseCursorPosition(1)
    }

    private func completeRelease() {
        lock.lock()
        let wasHeld = isHeld
        isHeld = false
        anchorPoint = nil
        pendingReleaseWorkItem = nil
        lock.unlock()

        PointerHoldTapBridge.shared.setFrozen(false)
        if wasHeld {
            CGAssociateMouseAndMouseCursorPosition(1)
        }
    }

    func stop() {
        setHeld(false)
        PointerHoldTapBridge.shared.setTap(nil)

        lock.lock()
        let tap = eventTap
        let source = runLoopSource
        let runLoop = tapRunLoop
        eventTap = nil
        runLoopSource = nil
        tapRunLoop = nil
        lock.unlock()

        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let runLoop {
            if let source {
                CFRunLoopRemoveSource(runLoop, source, .commonModes)
            }
            CFRunLoopStop(runLoop)
        }
    }

    deinit {
        stop()
    }
}

public final class TrackpadActionExecutor: @unchecked Sendable {
    private typealias SACLockScreenImmediateFn = @convention(c) () -> Void
    private typealias CoreDockSendNotificationFn = @convention(c) (CFString, UnsafeMutableRawPointer?) -> Void

    private let hapticActuator = TrackpadHapticActuator()
    private let mediaSeekHandler: @Sendable (Double, TimeInterval) -> Void

    public init(
        mediaSeekHandler: @escaping @Sendable (Double, TimeInterval) -> Void = { fraction, fallbackSeconds in
            Task { @MainActor in
                MusicPlayerManager.shared.seekBy(fraction: fraction, fallbackSeconds: fallbackSeconds)
            }
        }
    ) {
        self.mediaSeekHandler = mediaSeekHandler
    }

    public func prepareHaptics() {
        hapticActuator.prepare()
    }

    public func releaseHaptics() {
        hapticActuator.closeAll()
    }

    public func execute(_ action: TrackpadGestureAction, hapticStrength: TrackpadHapticStrength) {
        switch action {
        case let .mediaScrub(fractionDelta, fallbackSeconds, _, haptic):
            if haptic {
                triggerHaptic(hapticStrength)
            }
            mediaSeekHandler(fractionDelta, fallbackSeconds)
            return
        default:
            triggerHaptic(hapticStrength)
        }

        switch action {
        case let .volumeStep(delta, fine):
            let key: Int32 = delta >= 0 ? 0 : 1
            for _ in 0..<max(1, abs(delta)) {
                postSystemDefinedKey(key, fine: fine)
            }
        case let .brightnessStep(delta, fine):
            let key: Int32 = delta >= 0 ? 2 : 3
            for _ in 0..<max(1, abs(delta)) {
                postSystemDefinedKey(key, fine: fine)
            }
        case let .keyboardLightStep(delta, fine):
            let key: Int32 = delta >= 0 ? 21 : 22
            for _ in 0..<max(1, abs(delta)) {
                postSystemDefinedKey(key, fine: fine)
            }
        case .mediaScrub:
            break
        case .nextTrack:
            postSystemDefinedKey(17, fine: false)
        case .previousTrack:
            postSystemDefinedKey(18, fine: false)
        case .playPause:
            postSystemDefinedKey(16, fine: false)
        case let .cornerAction(_, cornerAction):
            executeCornerAction(cornerAction)
        }
    }

    private func executeCornerAction(_ action: TrackpadCornerAction) {
        switch action {
        case .none:
            break
        case .mute:
            postSystemDefinedKey(7, fine: false)
        case .playPause:
            postSystemDefinedKey(16, fine: false)
        case .nextTrack:
            postSystemDefinedKey(17, fine: false)
        case .previousTrack:
            postSystemDefinedKey(18, fine: false)
        case .missionControl:
            runProcess("/usr/bin/open", arguments: ["-a", "Mission Control"])
        case .lockScreen:
            lockScreenImmediate()
        case .sleepDisplay:
            runProcess("/usr/bin/pmset", arguments: ["displaysleepnow"])
        case .showDesktop:
            if !sendCoreDockNotification("com.apple.showdesktop.awake") {
                postKeyCombo(keyCode: 103, flags: [])
            }
        case .appExpose:
            if !sendCoreDockNotification("com.apple.expose.front.awake") {
                postKeyCombo(keyCode: 125, flags: [.maskControl])
            }
        case .notificationCenter:
            if !sendCoreDockNotification("com.apple.notificationcenter.toggle") {
                runProcess(
                    "/usr/bin/osascript",
                    arguments: ["-e", "tell application \"System Events\" to click menu bar item 1 of menu bar 1 of application process \"ControlCenter\""]
                )
            }
        case .screenshot:
            postKeyCombo(keyCode: 23, flags: [.maskCommand, .maskShift])
        }
    }

    private func triggerHaptic(_ strength: TrackpadHapticStrength) {
        guard strength != .off else { return }
        if hapticActuator.actuate(strength) {
            return
        }
        let pattern: NSHapticFeedbackManager.FeedbackPattern
        switch strength {
        case .off:
            return
        case .light:
            pattern = .alignment
        case .medium:
            pattern = .generic
        case .strong:
            pattern = .levelChange
        }
        DispatchQueue.main.async {
            NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
        }
    }

    private func postSystemDefinedKey(_ keyCode: Int32, fine: Bool) {
        let fineModifierFlags: NSEvent.ModifierFlags = fine ? [.shift, .option] : []
        let cgFlags: CGEventFlags = fine ? [.maskShift, .maskAlternate] : []
        for isKeyDown in [true, false] {
            let keyFlags = isKeyDown ? 0x0A00 : 0x0B00
            let data1 = (Int(keyCode) << 16) | keyFlags
            let modifierFlags = NSEvent.ModifierFlags(rawValue: UInt(keyFlags)).union(fineModifierFlags)
            guard let nsEvent = NSEvent.otherEvent(
                with: .systemDefined,
                location: .zero,
                modifierFlags: modifierFlags,
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                subtype: 8,
                data1: data1,
                data2: -1
            ), let cgEvent = nsEvent.cgEvent else { continue }
            if !cgFlags.isEmpty {
                cgEvent.flags = cgFlags
            }
            cgEvent.post(tap: .cghidEventTap)
        }
    }

    private func postKeyCombo(keyCode: CGKeyCode, flags: CGEventFlags) {
        let source = CGEventSource(stateID: .hidSystemState)
        guard
            let down = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
            let up = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false)
        else { return }
        down.flags = flags
        up.flags = flags
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }

    private func lockScreenImmediate() {
        let loginPath = "/System/Library/PrivateFrameworks/login.framework/Versions/Current/login"
        if let handle = dlopen(loginPath, RTLD_LAZY) {
            defer { dlclose(handle) }
            if let sym = dlsym(handle, "SACLockScreenImmediate") {
                let lockFn = unsafeBitCast(sym, to: SACLockScreenImmediateFn.self)
                lockFn()
                return
            }
        }
        postKeyCombo(keyCode: 12, flags: [.maskControl, .maskCommand])
    }

    private func sendCoreDockNotification(_ notification: String) -> Bool {
        let path = "/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices"
        guard let handle = dlopen(path, RTLD_LAZY) else { return false }
        defer { dlclose(handle) }
        guard let sym = dlsym(handle, "CoreDockSendNotification") else { return false }
        let fn = unsafeBitCast(sym, to: CoreDockSendNotificationFn.self)
        fn(notification as CFString, nil)
        return true
    }

    private func runProcess(_ launchPath: String, arguments: [String]) {
        DispatchQueue.global(qos: .userInitiated).async {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: launchPath)
            process.arguments = arguments
            process.standardOutput = Pipe()
            process.standardError = Pipe()
            try? process.run()
        }
    }
}

private struct TrackpadFrameResult {
    let actions: [TrackpadGestureAction]
    let shouldCaptureAnchor: Bool
    let shouldHoldPointer: Bool
    let shouldWarpToAnchor: Bool
    let shouldUseReleaseGrace: Bool
    let settings: TrackpadGestureSettings
    let activeEdge: TrackpadEdge?
}

private final class TrackpadProcessingState: @unchecked Sendable {
    private let lock = NSLock()
    private var engine = TrackpadGestureEngine()
    private var settings: TrackpadGestureSettings

    init(settings: TrackpadGestureSettings) {
        self.settings = settings
    }

    func updateSettings(_ newSettings: TrackpadGestureSettings) {
        lock.lock()
        settings = newSettings
        if !newSettings.isEnabled {
            engine.reset()
        }
        lock.unlock()
    }

    func reset() {
        lock.lock()
        engine.reset()
        lock.unlock()
    }

    func process(_ frame: TrackpadFrameInput) -> TrackpadFrameResult {
        lock.lock()
        defer { lock.unlock() }
        let previousPhase = engine.phase
        let currentSettings = settings
        let actions = engine.process(frame, settings: currentSettings)
        let newPhase = engine.phase

        let enteredCandidate: Bool
        if case .idle = previousPhase {
            switch newPhase {
            case .edgeCandidate, .cornerCandidate:
                enteredCandidate = true
            default:
                enteredCandidate = false
            }
        } else {
            enteredCandidate = false
        }

        let modifierReady: Bool = switch currentSettings.requireModifier {
        case .none: true
        case .fn: frame.modifiers.fn
        case .option: frame.modifiers.option
        }

        let isHoldingPhase: Bool
        switch newPhase {
        case .edgeSliding:
            isHoldingPhase = true
        case .edgeCandidate:
            isHoldingPhase = modifierReady
        case .cornerCandidate:
            isHoldingPhase = modifierReady
        case .idle, .suppressed:
            isHoldingPhase = false
        }

        let shouldHold = currentSettings.pointerHold && isHoldingPhase
        let enteredSliding: Bool
        if case .edgeSliding = newPhase {
            if case .edgeSliding = previousPhase {
                enteredSliding = false
            } else {
                enteredSliding = true
            }
        } else {
            enteredSliding = false
        }

        let activeEdge: TrackpadEdge?
        if case let .edgeSliding(edge, _, _, _, _, _) = newPhase {
            activeEdge = edge
        } else {
            activeEdge = nil
        }

        let shouldUseReleaseGrace: Bool
        if case .idle = newPhase {
            shouldUseReleaseGrace = true
        } else {
            shouldUseReleaseGrace = false
        }

        return TrackpadFrameResult(
            actions: actions,
            shouldCaptureAnchor: currentSettings.pointerHold && enteredCandidate,
            shouldHoldPointer: shouldHold,
            shouldWarpToAnchor: shouldHold && enteredSliding,
            shouldUseReleaseGrace: shouldUseReleaseGrace,
            settings: currentSettings,
            activeEdge: activeEdge
        )
    }
}

@Observable
@MainActor
public final class TrackpadGestureManager {
    public static let shared = TrackpadGestureManager()

    private static let defaultsKey = "coolmac.trackpadGestureSettings.v1"

    public var settings: TrackpadGestureSettings {
        didSet {
            guard settings != oldValue else { return }
            persistSettings()
            processingState.updateSettings(settings)
            if !settings.pointerHold || !settings.isEnabled {
                pointerHoldController.setHeld(false)
            }
            if settings.isEnabled {
                startIfNeeded()
            } else {
                stop()
            }
        }
    }

    public private(set) var isAccessibilityTrusted: Bool = false
    public private(set) var connectedTrackpadCount: Int = 0
    public private(set) var isMonitoringActive: Bool = false
    public private(set) var activeEdgeHighlight: TrackpadEdge? = nil
    public private(set) var activeCornerHighlight: TrackpadCorner? = nil
    public private(set) var lastTriggeredSummary: String? = nil

    private let monitor = MultitouchTrackpadMonitor()
    private let executor = TrackpadActionExecutor()
    private let pointerHoldController = PointerHoldController()
    private let processingState: TrackpadProcessingState
    private var highlightClearTask: Task<Void, Never>?
    private var permissionPollTask: Task<Void, Never>?

    public init() {
        let loaded = Self.loadPersistedSettings()
        self.settings = loaded
        self.processingState = TrackpadProcessingState(settings: loaded)
        self.isAccessibilityTrusted = AXIsProcessTrusted()
        self.connectedTrackpadCount = MultitouchTrackpadMonitor.detectConnectedTrackpadCount()
    }

    deinit {
        monitor.stop()
        pointerHoldController.stop()
        executor.releaseHaptics()
    }

    public func refreshAccessibilityStatus() {
        isAccessibilityTrusted = AXIsProcessTrusted()
        connectedTrackpadCount = MultitouchTrackpadMonitor.detectConnectedTrackpadCount()
        if settings.isEnabled && isAccessibilityTrusted && settings.pointerHold && !pointerHoldController.isTapActive {
            pointerHoldController.startTapIfNeeded()
        }
        updatePermissionPolling()
    }

    private func updatePermissionPolling() {
        let needsPoll = settings.isEnabled && (!isAccessibilityTrusted || (settings.pointerHold && !pointerHoldController.isTapActive))
        if needsPoll {
            guard permissionPollTask == nil else { return }
            permissionPollTask = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(1))
                    guard let self, !Task.isCancelled else { break }
                    self.isAccessibilityTrusted = AXIsProcessTrusted()
                    if self.settings.isEnabled && self.isAccessibilityTrusted && self.settings.pointerHold && !self.pointerHoldController.isTapActive {
                        self.pointerHoldController.startTapIfNeeded()
                    }
                    let done = !self.settings.isEnabled || (self.isAccessibilityTrusted && (!self.settings.pointerHold || self.pointerHoldController.isTapActive))
                    if done {
                        self.permissionPollTask = nil
                        break
                    }
                }
            }
        } else {
            permissionPollTask?.cancel()
            permissionPollTask = nil
        }
    }

    public func requestAccessibilityPermission() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        refreshAccessibilityStatus()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    public func startIfNeeded() {
        refreshAccessibilityStatus()
        guard settings.isEnabled else {
            stop()
            return
        }
        if settings.pointerHold {
            pointerHoldController.startTapIfNeeded()
        }
        updatePermissionPolling()
        guard !isMonitoringActive else { return }

        executor.prepareHaptics()
        processingState.updateSettings(settings)
        let state = processingState
        let hold = pointerHoldController
        let exec = executor

        let startedCount = monitor.start { [weak self] frame in
            let result = state.process(frame)
            if result.shouldCaptureAnchor {
                hold.captureAnchor()
            }
            hold.setHeld(
                result.shouldHoldPointer,
                warpToAnchor: result.shouldWarpToAnchor,
                releaseGrace: result.shouldUseReleaseGrace
            )
            guard !result.actions.isEmpty else { return }
            for action in result.actions {
                exec.execute(action, hapticStrength: result.settings.hapticStrength)
            }
            let lastAction = result.actions.last
            let activeEdge = result.activeEdge
            Task { @MainActor [weak self] in
                self?.recordTriggeredAction(lastAction, activeEdge: activeEdge)
            }
        }

        connectedTrackpadCount = startedCount
        isMonitoringActive = startedCount > 0
    }

    public func stop() {
        permissionPollTask?.cancel()
        permissionPollTask = nil
        monitor.stop()
        processingState.reset()
        pointerHoldController.stop()
        executor.releaseHaptics()
        isMonitoringActive = false
        activeEdgeHighlight = nil
        activeCornerHighlight = nil
    }

    public func triggerTestAction(_ action: TrackpadGestureAction) {
        executor.execute(action, hapticStrength: settings.hapticStrength)
        recordTriggeredAction(action, activeEdge: edge(for: action))
    }

    private func edge(for action: TrackpadGestureAction) -> TrackpadEdge? {
        switch action {
        case .volumeStep:
            return settings.swapSides ? .left : .right
        case .brightnessStep:
            return settings.swapSides ? .right : .left
        case .keyboardLightStep:
            return .top
        case .mediaScrub, .nextTrack, .previousTrack, .playPause:
            return .bottom
        case .cornerAction:
            return nil
        }
    }

    private func recordTriggeredAction(_ action: TrackpadGestureAction?, activeEdge: TrackpadEdge?) {
        guard let action else { return }
        lastTriggeredSummary = action.summaryText
        if case let .cornerAction(corner, _) = action {
            activeCornerHighlight = corner
            activeEdgeHighlight = nil
        } else {
            activeEdgeHighlight = activeEdge ?? edge(for: action)
            activeCornerHighlight = nil
        }

        highlightClearTask?.cancel()
        highlightClearTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(900))
            guard !Task.isCancelled else { return }
            self?.activeEdgeHighlight = nil
            self?.activeCornerHighlight = nil
        }
    }

    private func persistSettings() {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        UserDefaults.standard.set(data, forKey: Self.defaultsKey)
    }

    private static func loadPersistedSettings() -> TrackpadGestureSettings {
        guard let data = UserDefaults.standard.data(forKey: defaultsKey),
              let decoded = try? JSONDecoder().decode(TrackpadGestureSettings.self, from: data) else {
            return TrackpadGestureSettings()
        }
        return decoded
    }
}
