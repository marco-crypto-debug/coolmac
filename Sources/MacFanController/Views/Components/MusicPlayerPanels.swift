import AppKit
import Darwin
import Observation
import SwiftUI

// MARK: - Custom Overlay NSPanel

public final class MusicPlayerOverlayPanel: NSPanel {
    public var allowsKeyWindow: Bool
    public var allowsUnconstrainedFrame: Bool
    public var alwaysActiveAppearance: Bool

    public init(
        contentRect: NSRect,
        movableByBackground: Bool = true,
        panelLevel: NSWindow.Level = .floating,
        allowsKeyWindow: Bool = true,
        allowsUnconstrainedFrame: Bool = false,
        alwaysActiveAppearance: Bool = true,
        extraStyleMask: NSWindow.StyleMask = []
    ) {
        self.allowsKeyWindow = allowsKeyWindow
        self.allowsUnconstrainedFrame = allowsUnconstrainedFrame
        self.alwaysActiveAppearance = alwaysActiveAppearance
        let baseMask: NSWindow.StyleMask = [.borderless, .nonactivatingPanel]
        super.init(
            contentRect: contentRect,
            styleMask: baseMask.union(extraStyleMask),
            backing: .buffered,
            defer: false
        )
        self.isFloatingPanel = true
        self.level = panelLevel
        self.isOpaque = false
        self.backgroundColor = .clear
        self.hasShadow = false
        self.isRestorable = false
        self.isReleasedWhenClosed = false
        self.hidesOnDeactivate = false
        self.titleVisibility = .hidden
        self.titlebarAppearsTransparent = true
        self.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        self.isMovable = movableByBackground
        self.isMovableByWindowBackground = movableByBackground
        self.animationBehavior = .none
    }

    public override var canBecomeKey: Bool { allowsKeyWindow }
    public override var canBecomeMain: Bool { false }

    // Keep NSGlassEffectView's active SDF glass layer (opacity = 1.0) engaged on non-activating floating panels
    // even before the user clicks the window or after it resigns key.
    @objc private var _hasActiveAppearance: Bool { alwaysActiveAppearance }
    @objc private var _hasKeyAppearance: Bool { alwaysActiveAppearance }

    public override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        allowsUnconstrainedFrame ? frameRect : super.constrainFrameRect(frameRect, to: screen)
    }
}

// MARK: - Native AppKit Continuous-Corner & Liquid Glass Panel Container

@available(macOS 26.0, *)
@MainActor
private final class AlwaysActiveGlassEffectView: NSGlassEffectView {
    private nonisolated(unsafe) var observers: [NSObjectProtocol] = []
    var adaptiveScrimEnabled: Bool = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        enforceActiveGlass()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        for obs in observers {
            NotificationCenter.default.removeObserver(obs)
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        for obs in observers {
            NotificationCenter.default.removeObserver(obs)
        }
        observers.removeAll()
        if let window {
            let nc = NotificationCenter.default
            observers.append(nc.addObserver(forName: NSWindow.didResignKeyNotification, object: window, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in self?.enforceActiveGlass() }
            })
            observers.append(nc.addObserver(forName: NSWindow.didBecomeKeyNotification, object: window, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in self?.enforceActiveGlass() }
            })
            observers.append(nc.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in self?.enforceActiveGlass() }
            })
        }
        enforceActiveGlass()
    }

    override func layout() {
        super.layout()
        enforceActiveGlass()
    }

    func enforceActiveGlass() {
        style = adaptiveScrimEnabled ? .regular : .clear
        if responds(to: NSSelectorFromString("set_subduedState:")) {
            setValue(0, forKey: "_subduedState")
        }
        if responds(to: NSSelectorFromString("set_scrimState:")) {
            setValue(adaptiveScrimEnabled ? 1 : 0, forKey: "_scrimState")
        }
    }
}

@MainActor
private final class RoundedGlassPanelContainerView: NSView {
    private let hostingView: NSView
    private let isDraggable: Bool
    private let supportsNativeGlass: Bool
    private var glassViewStorage: NSView?
    private var currentCornerRadius: CGFloat
    private var currentStyle: PlayerVisualStyle
    private var currentTintColor: NSColor?
    private var currentAdaptiveScrim: Bool
    private var hasAppliedInitialConfiguration = false

    override var isFlipped: Bool { true }

    init(
        hostingView: NSView,
        cornerRadius: CGFloat,
        style: PlayerVisualStyle,
        tintColor: NSColor?,
        adaptiveScrim: Bool = false,
        isDraggable: Bool,
        supportsNativeGlass: Bool
    ) {
        self.hostingView = hostingView
        self.currentCornerRadius = cornerRadius
        self.currentStyle = style
        self.currentAdaptiveScrim = adaptiveScrim
        self.isDraggable = isDraggable
        self.supportsNativeGlass = supportsNativeGlass
        super.init(frame: .zero)

        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        layer?.cornerCurve = .continuous
        layer?.cornerRadius = cornerRadius
        layer?.masksToBounds = true
        layer?.contentsGravity = .topLeft

        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = NSColor.clear.cgColor
        hostingView.layer?.cornerCurve = .continuous
        hostingView.layer?.cornerRadius = cornerRadius
        hostingView.layer?.masksToBounds = true
        hostingView.layer?.contentsGravity = .topLeft
        hostingView.autoresizingMask = [.width, .height]

        applyConfiguration(cornerRadius: cornerRadius, style: style, tintColor: tintColor, adaptiveScrim: adaptiveScrim)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var mouseDownCanMoveWindow: Bool { isDraggable }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        if isDraggable {
            window?.performDrag(with: event)
        } else {
            super.mouseDown(with: event)
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if #available(macOS 26.0, *), let glass = glassViewStorage as? AlwaysActiveGlassEffectView {
            glass.frame = bounds
            glass.enforceActiveGlass()
        }
        needsLayout = true
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let hasNativeGlass = glassViewStorage != nil
        layer?.cornerCurve = .continuous
        if layer?.animation(forKey: "coolmacCornerRadius") == nil {
            layer?.cornerRadius = hasNativeGlass ? 0 : currentCornerRadius
        }
        layer?.masksToBounds = !hasNativeGlass

        if let glass = glassViewStorage {
            glass.frame = bounds
        } else {
            hostingView.frame = bounds
        }
        hostingView.layer?.cornerCurve = .continuous
        if hostingView.layer?.animation(forKey: "coolmacCornerRadius") == nil {
            hostingView.layer?.cornerRadius = currentCornerRadius
        }
        hostingView.layer?.masksToBounds = true
        CATransaction.commit()
    }

    func applyConfiguration(cornerRadius: CGFloat, style: PlayerVisualStyle, tintColor: NSColor?, adaptiveScrim: Bool = false) {
        let previousRadius = currentCornerRadius
        let radiusChanged = abs(previousRadius - cornerRadius) > 0.5
        let wantsNativeGlass = supportsNativeGlass && (style == .liquidGlass || style == .clearGlass)
        let hasNativeGlass = glassViewStorage != nil
        let tintUnchanged = (currentTintColor == nil && tintColor == nil)
            || (currentTintColor != nil && tintColor != nil && currentTintColor == tintColor)

        if hasAppliedInitialConfiguration
            && !radiusChanged
            && currentStyle == style
            && currentAdaptiveScrim == adaptiveScrim
            && tintUnchanged
            && wantsNativeGlass == hasNativeGlass {
            return
        }

        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let shouldAnimateCorner = hasAppliedInitialConfiguration && radiusChanged && !reduceMotion
        hasAppliedInitialConfiguration = true
        currentCornerRadius = cornerRadius
        currentStyle = style
        currentTintColor = tintColor
        currentAdaptiveScrim = adaptiveScrim

        let animateCorner: (CALayer?) -> Void = { targetLayer in
            guard let targetLayer else { return }
            targetLayer.cornerCurve = .continuous
            targetLayer.masksToBounds = true
            if shouldAnimateCorner {
                let anim = CABasicAnimation(keyPath: "cornerRadius")
                anim.fromValue = previousRadius
                anim.toValue = cornerRadius
                anim.duration = 0.40
                anim.timingFunction = CAMediaTimingFunction(controlPoints: 0.16, 1.0, 0.30, 1.0)
                targetLayer.add(anim, forKey: "coolmacCornerRadius")
            }
            targetLayer.cornerRadius = cornerRadius
        }

        if !wantsNativeGlass {
            animateCorner(layer)
        } else {
            layer?.cornerRadius = 0
            layer?.masksToBounds = false
        }
        animateCorner(hostingView.layer)

        if #available(macOS 26.0, *), wantsNativeGlass {
            let glass: AlwaysActiveGlassEffectView
            if let existing = glassViewStorage as? AlwaysActiveGlassEffectView {
                glass = existing
            } else {
                hostingView.removeFromSuperview()
                glass = AlwaysActiveGlassEffectView(frame: bounds)
                glass.autoresizingMask = [.width, .height]
                addSubview(glass)
                glassViewStorage = glass
            }
            glass.adaptiveScrimEnabled = adaptiveScrim
            glass.enforceActiveGlass()
            if shouldAnimateCorner {
                NSAnimationContext.runAnimationGroup { ctx in
                    ctx.duration = 0.40
                    ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.16, 1.0, 0.30, 1.0)
                    glass.animator().cornerRadius = cornerRadius
                }
            } else {
                glass.cornerRadius = cornerRadius
            }
            glass.tintColor = (style == .clearGlass) ? nil : tintColor
            if glass.contentView !== hostingView {
                glass.contentView = hostingView
            }
            glass.enforceActiveGlass()
        } else {
            if let existing = glassViewStorage {
                if #available(macOS 26.0, *), let glass = existing as? NSGlassEffectView {
                    glass.contentView = nil
                }
                existing.removeFromSuperview()
                glassViewStorage = nil
            }
            if hostingView.superview !== self {
                hostingView.removeFromSuperview()
                hostingView.frame = bounds
                addSubview(hostingView)
            }
        }

        needsLayout = true
        window?.invalidateShadow()
    }
}

// MARK: - Window Drag Backdrop (AppKit performDrag bridge)

private final class DragThroughNSView: NSView {
    override var mouseDownCanMoveWindow: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        window?.performDrag(with: event)
    }
}

private struct WindowDragHandleView: NSViewRepresentable {
    func makeNSView(context: Context) -> DragThroughNSView {
        let view = DragThroughNSView()
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.clear.cgColor
        return view
    }

    func updateNSView(_ nsView: DragThroughNSView, context: Context) {}
}

// MARK: - First-Mouse NSHostingView

private final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

// MARK: - SkyLight Lock Screen Space Bridge

@MainActor
private final class SkyLightLockScreenBridge {
    private typealias MainConnectionFn = @convention(c) () -> Int32
    private typealias GetActiveSpaceFn = @convention(c) (Int32) -> UInt64
    private typealias SpaceGetTypeFn = @convention(c) (Int32, UInt64) -> Int32
    private typealias ManagedDisplayGetCurrentSpaceFn = @convention(c) (Int32, CFString) -> UInt64
    private typealias SpaceCreateFn = @convention(c) (Int32, Int32, Int32) -> UInt64
    private typealias SpaceSetAbsoluteLevelFn = @convention(c) (Int32, UInt64, Int32) -> Int32
    private typealias SpaceAddWindowsFn = @convention(c) (Int32, UInt64, CFArray, Int32) -> Void
    private typealias AddWindowsToSpacesFn = @convention(c) (Int32, CFArray, CFArray) -> Void
    private typealias RemoveWindowsFromSpacesFn = @convention(c) (Int32, CFArray, CFArray) -> Void
    private typealias ShowSpacesFn = @convention(c) (Int32, CFArray) -> Void
    private typealias HideSpacesFn = @convention(c) (Int32, CFArray) -> Void
    private typealias SpaceDestroyFn = @convention(c) (Int32, UInt64) -> Void

    private var handle: UnsafeMutableRawPointer?
    private var mainConnection: MainConnectionFn?
    private var getActiveSpace: GetActiveSpaceFn?
    private var spaceGetType: SpaceGetTypeFn?
    private var managedDisplayGetCurrentSpace: ManagedDisplayGetCurrentSpaceFn?
    private var spaceCreate: SpaceCreateFn?
    private var spaceSetLevel: SpaceSetAbsoluteLevelFn?
    private var spaceAddWindows: SpaceAddWindowsFn?
    private var addWindowsToSpaces: AddWindowsToSpacesFn?
    private var removeWindowsFromSpaces: RemoveWindowsFromSpacesFn?
    private var showSpaces: ShowSpacesFn?
    private var hideSpaces: HideSpacesFn?
    private var spaceDestroy: SpaceDestroyFn?
    private var lockScreenSpaceLevel: Int32 = 400
    private var activeSpaceID: UInt64 = 0
    private var attachedWindowNumbers: [Int] = []

    init() {
        let path = "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight"
        guard let h = dlopen(path, RTLD_LAZY) else { return }
        handle = h
        if let sym = dlsym(h, "SLSMainConnectionID") { mainConnection = unsafeBitCast(sym, to: MainConnectionFn.self) }
        if let sym = dlsym(h, "SLSGetActiveSpace") { getActiveSpace = unsafeBitCast(sym, to: GetActiveSpaceFn.self) }
        if let sym = dlsym(h, "SLSSpaceGetType") { spaceGetType = unsafeBitCast(sym, to: SpaceGetTypeFn.self) }
        if let sym = dlsym(h, "SLSManagedDisplayGetCurrentSpace") { managedDisplayGetCurrentSpace = unsafeBitCast(sym, to: ManagedDisplayGetCurrentSpaceFn.self) }
        if let sym = dlsym(h, "SLSSpaceCreate") { spaceCreate = unsafeBitCast(sym, to: SpaceCreateFn.self) }
        if let sym = dlsym(h, "SLSSpaceSetAbsoluteLevel") { spaceSetLevel = unsafeBitCast(sym, to: SpaceSetAbsoluteLevelFn.self) }
        if let sym = dlsym(h, "SLSSpaceAddWindowsAndRemoveFromSpaces") { spaceAddWindows = unsafeBitCast(sym, to: SpaceAddWindowsFn.self) }
        if let sym = dlsym(h, "SLSAddWindowsToSpaces") { addWindowsToSpaces = unsafeBitCast(sym, to: AddWindowsToSpacesFn.self) }
        if let sym = dlsym(h, "SLSRemoveWindowsFromSpaces") { removeWindowsFromSpaces = unsafeBitCast(sym, to: RemoveWindowsFromSpacesFn.self) }
        if let sym = dlsym(h, "SLSShowSpaces") { showSpaces = unsafeBitCast(sym, to: ShowSpacesFn.self) }
        if let sym = dlsym(h, "SLSHideSpaces") { hideSpaces = unsafeBitCast(sym, to: HideSpacesFn.self) }
        if let sym = dlsym(h, "SLSSpaceDestroy") { spaceDestroy = unsafeBitCast(sym, to: SpaceDestroyFn.self) }
        if let sym = dlsym(h, "kSLSSpaceAbsoluteLevelNotificationCenterAtScreenLock") {
            lockScreenSpaceLevel = sym.assumingMemoryBound(to: Int32.self).pointee
        }
    }

    func isCurrentSpaceFullscreen(for screen: NSScreen?) -> Bool {
        guard let mainConnection, let spaceGetType else { return false }
        let cid = mainConnection()
        var spaceID: UInt64 = 0
        if let screen,
           let managedDisplayGetCurrentSpace,
           let screenNumber = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber {
            let displayID = CGDirectDisplayID(screenNumber.uint32Value)
            if let uuid = CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue(),
               let uuidString = CFUUIDCreateString(nil, uuid) {
                spaceID = managedDisplayGetCurrentSpace(cid, uuidString)
            }
        }
        if spaceID == 0, let getActiveSpace {
            spaceID = getActiveSpace(cid)
        }
        guard spaceID != 0 else { return false }
        // kCGSSpaceFullscreen == 4
        return spaceGetType(cid, spaceID) == 4
    }

    func syncAttachedWindows(_ windowNumbers: [Int]) {
        let unique = Array(Set(windowNumbers.filter { $0 > 0 })).sorted()
        guard !unique.isEmpty else {
            detachLockScreenSpace()
            return
        }
        guard let mainConnection, let spaceCreate, let spaceSetLevel, let showSpaces else {
            return
        }
        if activeSpaceID != 0 && attachedWindowNumbers == unique {
            return
        }
        let cid = mainConnection()
        if activeSpaceID == 0 {
            let sid = spaceCreate(cid, 1, 0)
            guard sid != 0 else { return }
            _ = spaceSetLevel(cid, sid, lockScreenSpaceLevel)
            activeSpaceID = sid
        }
        let spaceArray = [NSNumber(value: activeSpaceID)] as CFArray
        let removed = attachedWindowNumbers.filter { !unique.contains($0) }
        if !removed.isEmpty, let removeWindowsFromSpaces {
            let remArray = removed.map { NSNumber(value: $0) } as CFArray
            removeWindowsFromSpaces(cid, remArray, spaceArray)
        }
        let winArray = unique.map { NSNumber(value: $0) } as CFArray
        if let addWindowsToSpaces {
            addWindowsToSpaces(cid, winArray, spaceArray)
        } else {
            spaceAddWindows?(cid, activeSpaceID, winArray, 7)
        }
        showSpaces(cid, spaceArray)
        attachedWindowNumbers = unique
    }

    func detachLockScreenSpace() {
        guard activeSpaceID != 0, let mainConnection else { return }
        let cid = mainConnection()
        let spaceArray = [NSNumber(value: activeSpaceID)] as CFArray
        if !attachedWindowNumbers.isEmpty, let removeWindowsFromSpaces {
            let winArray = attachedWindowNumbers.map { NSNumber(value: $0) } as CFArray
            removeWindowsFromSpaces(cid, winArray, spaceArray)
        }
        hideSpaces?(cid, spaceArray)
        spaceDestroy?(cid, activeSpaceID)
        activeSpaceID = 0
        attachedWindowNumbers.removeAll()
    }
}

// MARK: - Multi-Surface Overlay Window Coordinator

@MainActor
public final class MusicPlayerWindowCoordinator {
    public static let shared = MusicPlayerWindowCoordinator()
    private static let savedOriginsKey = "com.coolmac.musicPlayerOrigins.v1"

    public static let floatingWidth: CGFloat = 296
    public static let floatingCompactHeight: CGFloat = 138
    public static let floatingExpandedHeight: CGFloat = 478
    public static let floatingCombinedLyricsHeight: CGFloat = 478
    public static let floatingBaseHeight: CGFloat = 138
    public static let floatingDrawerHeight: CGFloat = 164
    public static let lockScreenCompactSize = CGSize(width: 416, height: 248)
    public static let lockScreenDoubleButtonsSize = CGSize(width: 112, height: 52)

    private let manager: MusicPlayerManager
    private var panels: [MusicPlayerSurface: MusicPlayerOverlayPanel] = [:]
    private var panelContainers: [MusicPlayerSurface: RoundedGlassPanelContainerView] = [:]
    private var lockScreenPanels: [MusicPlayerOverlayPanel] = []
    private var lockScreenDoubleButtonPanels: [MusicPlayerOverlayPanel] = []
    private var lockScreenCollapseTask: Task<Void, Never>?
    private let skyLightBridge = SkyLightLockScreenBridge()
    private var lockPreviewKeyMonitor: Any?
    private var songNotificationPanel: MusicPlayerOverlayPanel?
    private var songNotificationDismissTask: Task<Void, Never>?
    private var savedOrigins: [MusicPlayerSurface: CGPoint] = [:]
    private var moveObservers: [MusicPlayerSurface: NSObjectProtocol] = [:]
    private var snapTasks: [MusicPlayerSurface: Task<Void, Never>] = [:]
    private var isProgrammaticMove = false
    private var lastTargetFloatingHeight: CGFloat?
    private var floatingResizeGeneration: Int = 0
    private var isHiddenForBorderlessFullscreen: Bool = false
    private var fullscreenTransitionTask: Task<Void, Never>?
    private var fullscreenRestoreTask: Task<Void, Never>?
    nonisolated(unsafe) private var screenObserver: NSObjectProtocol?
    nonisolated(unsafe) private var workspaceObservers: [NSObjectProtocol] = []

    public static func desiredFloatingCollectionBehavior(hideInFullscreen: Bool) -> NSWindow.CollectionBehavior {
        if hideInFullscreen {
            return [.canJoinAllSpaces, .stationary, .ignoresCycle]
        }
        return [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    }

    public init(manager: MusicPlayerManager = .shared) {
        self.manager = manager
        self.savedOrigins = Self.loadSavedOrigins()
        self.manager.onSurfacesChanged = { [weak self] in
            Task { @MainActor [weak self] in
                self?.syncPanels()
            }
        }
        self.manager.onLockScreenWillExpand = { [weak self] in
            if Thread.isMainThread {
                MainActor.assumeIsolated {
                    self?.updateLockScreenPanelFrames(forceExpanded: true)
                }
            } else {
                Task { @MainActor [weak self] in
                    self?.updateLockScreenPanelFrames(forceExpanded: true)
                }
            }
        }
        self.manager.onLockScreenExpansionChanged = { [weak self] in
            if Thread.isMainThread {
                MainActor.assumeIsolated {
                    self?.updateLockScreenPanelFrames()
                }
            } else {
                Task { @MainActor [weak self] in
                    self?.updateLockScreenPanelFrames()
                }
            }
        }
        self.manager.onTrackChangedNotification = { [weak self] snapshot in
            Task { @MainActor [weak self] in
                self?.showSongChangeNotification(for: snapshot)
            }
        }
        self.screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.repositionAnchoredPanels()
                self?.handleFullscreenTransitionSignal()
            }
        }
        let wsNC = NSWorkspace.shared.notificationCenter
        self.workspaceObservers = [
            wsNC.addObserver(
                forName: NSWorkspace.didActivateApplicationNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.handleFullscreenTransitionSignal()
                }
            },
            wsNC.addObserver(
                forName: NSWorkspace.activeSpaceDidChangeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.handleFullscreenTransitionSignal()
                }
            }
        ]
    }

    deinit {
        fullscreenTransitionTask?.cancel()
        fullscreenRestoreTask?.cancel()
        if let obs = screenObserver {
            NotificationCenter.default.removeObserver(obs)
        }
        let wsNC = NSWorkspace.shared.notificationCenter
        for obs in workspaceObservers {
            wsNC.removeObserver(obs)
        }
    }

    public var activePanelWindows: [NSWindow] {
        panels.values.filter { $0.isVisible }
            + lockScreenPanels.filter { $0.isVisible }
            + lockScreenDoubleButtonPanels.filter { $0.isVisible }
    }

    public func resetSavedPositions() {
        savedOrigins.removeAll()
        UserDefaults.standard.removeObject(forKey: Self.savedOriginsKey)
        repositionAnchoredPanels()
    }

    public func syncPanels() {
        let settings = manager.settings
        let shouldAutoHide = settings.autoHideWhenStopped
            && manager.track.playbackState == .stopped
            && !manager.track.hasTrack

        guard settings.isEnabled else {
            closeAllPanels()
            return
        }

        syncLockScreenPanels()

        if shouldAutoHide {
            closePanel(for: .floating)
            return
        }

        let managedSurfaces: [MusicPlayerSurface] = [.floating]
        for surface in managedSurfaces {
            if settings.enabledSurfaces.contains(surface) {
                ensurePanel(for: surface)
                syncContainerAppearance(for: surface)
            } else {
                closePanel(for: surface)
            }
        }
    }

    public func closeAllPanels() {
        closeLockScreenPanels()
        dismissSongChangeNotification()
        for (_, task) in snapTasks { task.cancel() }
        snapTasks.removeAll()
        for (surface, panel) in panels {
            recordOrigin(panel.frame.origin, for: surface)
            if let obs = moveObservers.removeValue(forKey: surface) {
                NotificationCenter.default.removeObserver(obs)
            }
            panel.orderOut(nil)
            panel.close()
        }
        panels.removeAll()
        panelContainers.removeAll()
    }

    public func repositionAnchoredPanels() {
        if !lockScreenPanels.isEmpty {
            syncLockScreenPanels()
        }
    }

    // MARK: - Lock Screen Overlay Lifecycle

    public static let lockScreenCompactShadowInset: CGFloat = 36

    public static func lockScreenCollapsedBottomOffset(forScreenHeight height: CGFloat) -> CGFloat {
        max(248, height * 0.26)
    }

    private func lockScreenPanelFrame(for screen: NSScreen, isPreview: Bool, forceExpanded: Bool = false) -> NSRect {
        if isPreview || forceExpanded || manager.isLockScreenExpanded {
            return screen.frame
        }
        let size = Self.lockScreenCompactSize
        let x = screen.frame.midX - size.width * 0.5
        let bottomOffset = Self.lockScreenCollapsedBottomOffset(forScreenHeight: screen.frame.height)
        let desiredY = screen.frame.minY + bottomOffset - Self.lockScreenCompactShadowInset
        let y = min(screen.frame.maxY - size.height - 96, max(screen.frame.minY + 12, desiredY))
        return NSRect(x: x, y: y, width: size.width, height: size.height)
    }

    private func lockScreenDoubleButtonFrame(for screen: NSScreen) -> NSRect {
        let size = Self.lockScreenDoubleButtonsSize
        let x = screen.frame.maxX - size.width - 28
        let y = screen.frame.minY + 26
        return NSRect(x: x, y: y, width: size.width, height: size.height)
    }

    private func updateLockScreenPanelFrames(forceExpanded: Bool = false) {
        guard !lockScreenPanels.isEmpty else { return }
        lockScreenCollapseTask?.cancel()
        lockScreenCollapseTask = nil

        let isPreview = manager.isLockScreenPreviewActive && !manager.isScreenLocked
        let isExpanded = isPreview || forceExpanded || manager.isLockScreenExpanded
        let screens: [NSScreen] = isPreview
            ? [NSScreen.main ?? NSScreen.screens.first].compactMap { $0 }
            : NSScreen.screens
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

        let applyFrames = { [weak self] in
            guard let self else { return }
            for (panel, screen) in zip(self.lockScreenPanels, screens) {
                let target = self.lockScreenPanelFrame(for: screen, isPreview: isPreview, forceExpanded: forceExpanded)
                panel.allowsKeyWindow = isPreview || forceExpanded || self.manager.isLockScreenExpanded
                if panel.frame != target {
                    panel.setFrame(target, display: true)
                    panel.contentView?.layoutSubtreeIfNeeded()
                }
                if self.manager.isScreenLocked {
                    panel.orderFrontRegardless()
                }
            }
            for (pillPanel, screen) in zip(self.lockScreenDoubleButtonPanels, screens) {
                let pillTarget = self.lockScreenDoubleButtonFrame(for: screen)
                if pillPanel.frame != pillTarget {
                    pillPanel.setFrame(pillTarget, display: true)
                }
                if self.manager.isScreenLocked {
                    pillPanel.orderFrontRegardless()
                }
            }
        }

        if isExpanded || reduceMotion {
            // Snap panel to full screen immediately BEFORE SwiftUI animates so GeometryReader never races AppKit frame interpolation.
            applyFrames()
        } else {
            // Keep full-screen frame during collapse spring, then shrink back above the macOS login safe zone.
            for panel in lockScreenPanels {
                panel.allowsKeyWindow = false
            }
            lockScreenCollapseTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(550))
                guard !Task.isCancelled, let self, !self.manager.isLockScreenExpanded else { return }
                applyFrames()
            }
        }
    }

    private func syncLockScreenPanels() {
        guard manager.shouldShowLockScreenPlayer else {
            closeLockScreenPanels()
            return
        }
        let isPreview = manager.isLockScreenPreviewActive && !manager.isScreenLocked
        let screens: [NSScreen] = isPreview
            ? [NSScreen.main ?? NSScreen.screens.first].compactMap { $0 }
            : NSScreen.screens
        guard !screens.isEmpty else {
            closeLockScreenPanels()
            return
        }

        let needsDoubleButtonPanels = !isPreview
        if lockScreenPanels.count != screens.count || (needsDoubleButtonPanels && lockScreenDoubleButtonPanels.count != screens.count) || (!needsDoubleButtonPanels && !lockScreenDoubleButtonPanels.isEmpty) {
            closeLockScreenPanels()
            for screen in screens {
                let targetFrame = lockScreenPanelFrame(for: screen, isPreview: isPreview)
                let level: NSWindow.Level = isPreview
                    ? .screenSaver
                    : NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()) + 1)
                let panel = MusicPlayerOverlayPanel(
                    contentRect: targetFrame,
                    movableByBackground: false,
                    panelLevel: level,
                    allowsKeyWindow: isPreview || manager.isLockScreenExpanded,
                    allowsUnconstrainedFrame: true,
                    extraStyleMask: []
                )
                panel.hasShadow = false
                panel.backgroundColor = .clear
                panel.isOpaque = false
                panel.appearance = NSAppearance(named: .darkAqua)
                panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]

                let hosting = FirstMouseHostingView(
                    rootView: LockScreenMusicPlayerView(manager: manager, isPreview: isPreview)
                )
                hosting.sizingOptions = []
                hosting.wantsLayer = true
                hosting.layer?.backgroundColor = NSColor.clear.cgColor
                panel.contentView = hosting
                panel.setFrame(targetFrame, display: true)
                panel.orderFrontRegardless()
                if isPreview {
                    panel.makeKeyAndOrderFront(nil)
                }
                lockScreenPanels.append(panel)

                if needsDoubleButtonPanels {
                    let pillFrame = lockScreenDoubleButtonFrame(for: screen)
                    let pillPanel = MusicPlayerOverlayPanel(
                        contentRect: pillFrame,
                        movableByBackground: false,
                        panelLevel: NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()) + 2),
                        allowsKeyWindow: false,
                        allowsUnconstrainedFrame: true,
                        extraStyleMask: []
                    )
                    pillPanel.hasShadow = false
                    pillPanel.backgroundColor = .clear
                    pillPanel.isOpaque = false
                    pillPanel.appearance = NSAppearance(named: .darkAqua)
                    pillPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]

                    let pillHosting = FirstMouseHostingView(
                        rootView: LockScreenDoubleButtonsView(manager: manager)
                    )
                    pillHosting.sizingOptions = []
                    pillHosting.wantsLayer = true
                    pillHosting.layer?.backgroundColor = NSColor.clear.cgColor
                    pillPanel.contentView = pillHosting
                    pillPanel.setFrame(pillFrame, display: true)
                    pillPanel.orderFrontRegardless()
                    lockScreenDoubleButtonPanels.append(pillPanel)
                }
            }
        } else {
            for (panel, screen) in zip(lockScreenPanels, screens) {
                let targetFrame = lockScreenPanelFrame(for: screen, isPreview: isPreview)
                if panel.frame != targetFrame {
                    panel.setFrame(targetFrame, display: true)
                }
                if !panel.isVisible {
                    panel.orderFrontRegardless()
                }
            }
            for (pillPanel, screen) in zip(lockScreenDoubleButtonPanels, screens) {
                let pillTarget = lockScreenDoubleButtonFrame(for: screen)
                if pillPanel.frame != pillTarget {
                    pillPanel.setFrame(pillTarget, display: true)
                }
                if !pillPanel.isVisible {
                    pillPanel.orderFrontRegardless()
                }
            }
        }

        if manager.isScreenLocked {
            syncLockScreenSpaceWindows()
        } else if isPreview {
            installLockPreviewKeyMonitor()
        }
    }

    private func syncLockScreenSpaceWindows() {
        guard manager.isScreenLocked || LiveDisplayControlBackend.querySystemScreenLocked(bypassCache: true) else {
            skyLightBridge.detachLockScreenSpace()
            return
        }
        let numbers = (lockScreenPanels + lockScreenDoubleButtonPanels)
            .map { $0.windowNumber }
            .filter { $0 > 0 }
        skyLightBridge.syncAttachedWindows(numbers)
    }

    private func closeLockScreenPanels() {
        lockScreenCollapseTask?.cancel()
        lockScreenCollapseTask = nil
        removeLockPreviewKeyMonitor()
        for panel in lockScreenPanels {
            panel.orderOut(nil)
            panel.close()
        }
        lockScreenPanels.removeAll()
        for pillPanel in lockScreenDoubleButtonPanels {
            pillPanel.orderOut(nil)
            pillPanel.close()
        }
        lockScreenDoubleButtonPanels.removeAll()
        skyLightBridge.detachLockScreenSpace()
    }

    private func installLockPreviewKeyMonitor() {
        guard lockPreviewKeyMonitor == nil else { return }
        lockPreviewKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            switch event.keyCode {
            case 53: // Escape
                self.manager.dismissLockScreenPreview()
                return nil
            case 49: // Space
                self.manager.performHaptic(.generic)
                self.manager.playPause()
                return nil
            case 123: // Left Arrow
                self.manager.performHaptic(.generic)
                self.manager.previousTrack()
                return nil
            case 124: // Right Arrow
                self.manager.performHaptic(.generic)
                self.manager.nextTrack()
                return nil
            default:
                return event
            }
        }
    }

    private func removeLockPreviewKeyMonitor() {
        if let monitor = lockPreviewKeyMonitor {
            NSEvent.removeMonitor(monitor)
            lockPreviewKeyMonitor = nil
        }
    }

    // MARK: - Liquid Glass New Song Toast Notification

    public func showSongChangeNotification(for snapshot: TrackSnapshot) {
        guard manager.settings.isEnabled, manager.settings.songChangeNotificationsEnabled, snapshot.hasTrack else {
            return
        }
        guard !manager.isScreenLocked else { return }
        songNotificationDismissTask?.cancel()
        songNotificationDismissTask = nil

        let screen = NSScreen.main ?? NSScreen.screens.first
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let toastSize = CGSize(width: 288, height: 64)
        let targetFrame = NSRect(
            x: visible.maxX - toastSize.width - 18,
            y: visible.maxY - toastSize.height - 16,
            width: toastSize.width,
            height: toastSize.height
        )

        let hosting = NSHostingView(
            rootView: SongChangeToastView(manager: manager, track: snapshot, hostedInNativeGlassPanel: true) {
                self.dismissSongChangeNotification()
            }
        )
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor

        let container = RoundedGlassPanelContainerView(
            hostingView: hosting,
            cornerRadius: 20,
            style: manager.settings.visualStyle,
            tintColor: nil,
            isDraggable: false,
            supportsNativeGlass: true
        )

        let panel: MusicPlayerOverlayPanel
        if let existing = songNotificationPanel {
            panel = existing
            panel.contentView = container
            panel.setFrame(targetFrame, display: true)
        } else {
            panel = MusicPlayerOverlayPanel(
                contentRect: targetFrame,
                movableByBackground: false,
                panelLevel: .statusBar,
                allowsKeyWindow: false
            )
            panel.contentView = container
            songNotificationPanel = panel
        }

        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.24
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1.0
        }

        songNotificationDismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(3.5))
            guard !Task.isCancelled else { return }
            self?.dismissSongChangeNotification()
        }
    }

    public func dismissSongChangeNotification() {
        songNotificationDismissTask?.cancel()
        songNotificationDismissTask = nil
        guard let panel = songNotificationPanel else { return }
        songNotificationPanel = nil
        NSAnimationContext.runAnimationGroup({
            ctx in
            ctx.duration = 0.22
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0
        }, completionHandler: {
            Task { @MainActor in
                panel.orderOut(nil)
                panel.close()
            }
        })
    }

    // MARK: - Panel Lifecycle

    private func ensurePanel(for surface: MusicPlayerSurface) {
        if let existing = panels[surface] {
            if surface == .floating {
                applyFloatingFullscreenPolicy(to: existing)
            }
            updatePanelGeometry(existing, for: surface)
            if !existing.isVisible && !(surface == .floating && isHiddenForBorderlessFullscreen) {
                existing.orderFrontRegardless()
            }
            return
        }

        let initialRect = initialFrame(for: surface)
        let panel = MusicPlayerOverlayPanel(
            contentRect: initialRect,
            movableByBackground: true,
            panelLevel: .floating,
            allowsKeyWindow: true,
            allowsUnconstrainedFrame: false
        )
        if surface == .floating {
            panel.collectionBehavior = Self.desiredFloatingCollectionBehavior(
                hideInFullscreen: manager.settings.hideFloatingInFullscreen
            )
        }
        panel.contentView = makeHostingView(for: surface)
        panels[surface] = panel
        installMoveObserver(for: panel, surface: surface)
        updatePanelGeometry(panel, for: surface)
        panel.alphaValue = 1.0
        if surface == .floating {
            applyFloatingFullscreenPolicy(to: panel)
            syncContainerAppearance(for: surface)
        }
        if !(surface == .floating && isHiddenForBorderlessFullscreen) {
            panel.orderFrontRegardless()
            panel.contentView?.layoutSubtreeIfNeeded()
            panel.displayIfNeeded()
        }
    }

    private func handleFullscreenTransitionSignal() {
        refreshFloatingFullscreenSuppression(forceOrderFront: true)
        fullscreenTransitionTask?.cancel()
        fullscreenTransitionTask = Task { @MainActor [weak self] in
            for delayMs in [60, 180, 380] {
                try? await Task.sleep(for: .milliseconds(delayMs))
                guard !Task.isCancelled, let self else { return }
                self.refreshFloatingFullscreenSuppression(forceOrderFront: true)
            }
        }
    }

    private func ensureFullscreenRestoreMonitor() {
        guard fullscreenRestoreTask == nil else { return }
        fullscreenRestoreTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled, let self else { return }
                guard self.isHiddenForBorderlessFullscreen, let panel = self.panels[.floating] else {
                    self.fullscreenRestoreTask = nil
                    return
                }
                self.applyFloatingFullscreenPolicy(to: panel, forceOrderFront: true)
                if !self.isHiddenForBorderlessFullscreen {
                    self.fullscreenRestoreTask = nil
                    return
                }
            }
        }
    }

    private func stopFullscreenRestoreMonitor() {
        fullscreenRestoreTask?.cancel()
        fullscreenRestoreTask = nil
    }

    private func refreshFloatingFullscreenSuppression(forceOrderFront: Bool = false) {
        guard let panel = panels[.floating] else {
            isHiddenForBorderlessFullscreen = false
            stopFullscreenRestoreMonitor()
            return
        }
        applyFloatingFullscreenPolicy(to: panel, forceOrderFront: forceOrderFront)
    }

    private func applyFloatingFullscreenPolicy(to panel: MusicPlayerOverlayPanel, forceOrderFront: Bool = false) {
        let hideEnabled = manager.settings.hideFloatingInFullscreen
        let targetBehavior = Self.desiredFloatingCollectionBehavior(hideInFullscreen: hideEnabled)
        if panel.collectionBehavior != targetBehavior {
            panel.collectionBehavior = targetBehavior
        }

        let targetScreen = panel.screen ?? NSScreen.main
        let isFullscreen = skyLightBridge.isCurrentSpaceFullscreen(for: targetScreen)
            || isFrontmostAppBorderlessFullscreen(on: targetScreen)
        let shouldSuppress = hideEnabled && isFullscreen
        let wasHidden = isHiddenForBorderlessFullscreen
        isHiddenForBorderlessFullscreen = shouldSuppress

        if shouldSuppress {
            if panel.isVisible || !wasHidden {
                panel.orderOut(nil)
            }
            ensureFullscreenRestoreMonitor()
        } else {
            stopFullscreenRestoreMonitor()
            if manager.settings.isSurfaceEnabled(.floating), (wasHidden || forceOrderFront || !panel.isVisible) {
                panel.alphaValue = 1.0
                panel.orderFrontRegardless()
                panel.displayIfNeeded()
            }
        }
    }

    private func isFrontmostAppBorderlessFullscreen(on screen: NSScreen?) -> Bool {
        guard let screen, let frontApp = NSWorkspace.shared.frontmostApplication else { return false }
        if frontApp.bundleIdentifier == Bundle.main.bundleIdentifier || frontApp.bundleIdentifier == "com.apple.finder" {
            return false
        }
        guard let windowList = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
            return false
        }
        let targetPID = frontApp.processIdentifier
        let screenFrame = screen.frame
        let minWidth = screenFrame.width - 4
        let minHeight = screenFrame.height - 4
        for info in windowList {
            guard let pid = info[kCGWindowOwnerPID as String] as? pid_t, pid == targetPID else { continue }
            let layer = (info[kCGWindowLayer as String] as? Int) ?? 0
            guard layer == 0 else { continue }
            let alpha = (info[kCGWindowAlpha as String] as? Double) ?? 1.0
            guard alpha > 0.01 else { continue }
            guard let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsDict) else { continue }
            if bounds.width >= minWidth && bounds.height >= minHeight {
                return true
            }
        }
        return false
    }

    private func closePanel(for surface: MusicPlayerSurface) {
        panelContainers.removeValue(forKey: surface)
        guard let panel = panels.removeValue(forKey: surface) else { return }
        recordOrigin(panel.frame.origin, for: surface)
        if let obs = moveObservers.removeValue(forKey: surface) {
            NotificationCenter.default.removeObserver(obs)
        }
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            panel.orderOut(nil)
            panel.close()
        } else {
            NSAnimationContext.runAnimationGroup({
                ctx in
                ctx.duration = 0.16
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().alphaValue = 0.0
            }, completionHandler: {
                Task { @MainActor in
                    panel.orderOut(nil)
                    panel.close()
                }
            })
        }
    }

    private func installMoveObserver(for panel: MusicPlayerOverlayPanel, surface: MusicPlayerSurface) {
        if let existing = moveObservers.removeValue(forKey: surface) {
            NotificationCenter.default.removeObserver(existing)
        }
        moveObservers[surface] = NotificationCenter.default.addObserver(
            forName: NSWindow.didMoveNotification,
            object: panel,
            queue: .main
        ) { [weak self, weak panel] _ in
            Task { @MainActor [weak self, weak panel] in
                guard let self, let panel, !self.isProgrammaticMove else { return }
                self.recordOrigin(panel.frame.origin, for: surface)
                if self.manager.settings.snapToScreenEdges {
                    self.scheduleEdgeSnap(for: surface, panel: panel)
                }
            }
        }
    }

    private func scheduleEdgeSnap(for surface: MusicPlayerSurface, panel: MusicPlayerOverlayPanel) {
        snapTasks[surface]?.cancel()
        snapTasks[surface] = Task { @MainActor [weak self, weak panel] in
            try? await Task.sleep(for: .milliseconds(160))
            guard !Task.isCancelled, let self, let panel, self.manager.settings.snapToScreenEdges else { return }
            guard let screen = panel.screen ?? NSScreen.main ?? NSScreen.screens.first else { return }
            let visible = screen.visibleFrame
            let frame = panel.frame
            let threshold: CGFloat = 18
            let margin: CGFloat = 12
            var newX = frame.origin.x
            var newY = frame.origin.y
            if abs(frame.minX - visible.minX) <= threshold {
                newX = visible.minX + margin
            } else if abs(frame.maxX - visible.maxX) <= threshold {
                newX = visible.maxX - frame.width - margin
            }
            if abs(frame.minY - visible.minY) <= threshold {
                newY = visible.minY + margin
            } else if abs(frame.maxY - visible.maxY) <= threshold {
                newY = visible.maxY - frame.height - margin
            }
            guard abs(newX - frame.origin.x) > 0.5 || abs(newY - frame.origin.y) > 0.5 else { return }
            let snapped = NSRect(x: newX, y: newY, width: frame.width, height: frame.height)
            self.isProgrammaticMove = true
            NSAnimationContext.runAnimationGroup({
                ctx in
                ctx.duration = 0.16
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().setFrame(snapped, display: true)
            }, completionHandler: { [weak self] in
                Task { @MainActor [weak self] in
                    self?.isProgrammaticMove = false
                    self?.recordOrigin(snapped.origin, for: surface)
                }
            })
        }
    }

    private func recordOrigin(_ origin: CGPoint, for surface: MusicPlayerSurface) {
        savedOrigins[surface] = origin
        Self.saveOrigins(savedOrigins)
    }

    private static func loadSavedOrigins() -> [MusicPlayerSurface: CGPoint] {
        guard let raw = UserDefaults.standard.dictionary(forKey: savedOriginsKey) as? [String: [Double]] else {
            return [:]
        }
        var result: [MusicPlayerSurface: CGPoint] = [:]
        for (key, coords) in raw {
            guard let surface = MusicPlayerSurface(rawValue: key), coords.count == 2 else { continue }
            let pt = CGPoint(x: coords[0], y: coords[1])
            if isPointOnAnyScreen(pt) {
                result[surface] = pt
            }
        }
        return result
    }

    private static func saveOrigins(_ origins: [MusicPlayerSurface: CGPoint]) {
        var encoded: [String: [Double]] = [:]
        for (surface, point) in origins {
            encoded[surface.rawValue] = [Double(point.x), Double(point.y)]
        }
        UserDefaults.standard.set(encoded, forKey: savedOriginsKey)
    }

    private static func isPointOnAnyScreen(_ point: CGPoint) -> Bool {
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return true }
        return screens.contains { $0.frame.insetBy(dx: -160, dy: -160).contains(point) }
    }

    private func desiredCornerRadius(for surface: MusicPlayerSurface) -> CGFloat {
        switch surface {
        case .floating:
            let isTall = manager.isLyricsDrawerOpen
                || (manager.isQueueDrawerOpen && manager.settings.floatingLayout == .expanded)
                || manager.isAudioOutputDrawerOpen
                || manager.settings.floatingLayout == .expanded
            return isTall ? 34 : 26
        case .lockScreen:
            return 0
        }
    }

    private func desiredAdaptiveScrim(for surface: MusicPlayerSurface) -> Bool {
        surface == .floating && manager.settings.glassTextContrast == .adaptiveScrim
    }

    private func desiredNativeGlassTint(for surface: MusicPlayerSurface) -> NSColor? {
        let isRichDark = (surface == .floating) && (
            manager.isLyricsDrawerOpen
                || (manager.isQueueDrawerOpen && manager.settings.floatingLayout == .expanded)
        )
        if isRichDark {
            return NSColor.black.withAlphaComponent(0.16)
        }
        if desiredAdaptiveScrim(for: surface) {
            return NSColor.black.withAlphaComponent(0.12)
        }
        return nil
    }

    private func syncContainerAppearance(for surface: MusicPlayerSurface) {
        guard let container = panelContainers[surface] else { return }
        container.applyConfiguration(
            cornerRadius: desiredCornerRadius(for: surface),
            style: manager.settings.visualStyle,
            tintColor: desiredNativeGlassTint(for: surface),
            adaptiveScrim: desiredAdaptiveScrim(for: surface)
        )
    }

    private func makeHostingView(for surface: MusicPlayerSurface) -> NSView {
        let rootView: AnyView
        switch surface {
        case .floating:
            rootView = AnyView(
                FloatingMusicPlayerView(manager: manager, hostedInNativeGlassPanel: true) { [weak self] in
                    self?.updateFloatingPanelHeight()
                }
            )
        case .lockScreen:
            rootView = AnyView(LockScreenMusicPlayerView(manager: manager, isPreview: false))
        }

        let hosting = NSHostingView(rootView: rootView)
        hosting.sizingOptions = []
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor

        switch surface {
        case .floating:
            let container = RoundedGlassPanelContainerView(
                hostingView: hosting,
                cornerRadius: desiredCornerRadius(for: surface),
                style: manager.settings.visualStyle,
                tintColor: desiredNativeGlassTint(for: surface),
                adaptiveScrim: desiredAdaptiveScrim(for: surface),
                isDraggable: true,
                supportsNativeGlass: true
            )
            panelContainers[surface] = container
            return container
        case .lockScreen:
            return hosting
        }
    }

    private func initialFrame(for surface: MusicPlayerSurface) -> NSRect {
        let screen = targetScreen(for: surface)
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let full = screen?.frame ?? visible

        switch surface {
        case .floating:
            let height = desiredFloatingHeight()
            let origin = savedOrigins[.floating] ?? CGPoint(
                x: visible.maxX - Self.floatingWidth - 24,
                y: visible.maxY - height - 28
            )
            return NSRect(origin: origin, size: CGSize(width: Self.floatingWidth, height: height))
        case .lockScreen:
            return full
        }
    }

    private func updatePanelGeometry(_ panel: MusicPlayerOverlayPanel, for surface: MusicPlayerSurface) {
        switch surface {
        case .floating:
            updateFloatingPanelHeight()
        case .lockScreen:
            break
        }
    }

    private func desiredFloatingHeight() -> CGFloat {
        if manager.isLyricsDrawerOpen || (manager.isQueueDrawerOpen && manager.settings.floatingLayout == .expanded) {
            return Self.floatingCombinedLyricsHeight
        }
        if manager.isAudioOutputDrawerOpen {
            return Self.floatingExpandedHeight
        }
        let isExpanded = manager.settings.floatingLayout == .expanded
        if isExpanded {
            let hasBottomDrawer = manager.isSourcesDrawerOpen
                || manager.isSearchDrawerOpen
            let drawerHeight: CGFloat = manager.isSourcesDrawerOpen ? 146 : Self.floatingDrawerHeight
            return hasBottomDrawer ? (Self.floatingExpandedHeight + drawerHeight) : Self.floatingExpandedHeight
        }
        let hasDrawer = manager.isSourcesDrawerOpen
            || manager.isQueueDrawerOpen
            || manager.isSearchDrawerOpen
        let drawerHeight: CGFloat = manager.isSourcesDrawerOpen ? 146 : Self.floatingDrawerHeight
        return hasDrawer ? (Self.floatingCompactHeight + drawerHeight) : Self.floatingCompactHeight
    }

    public func activateFloatingPanelForInput() {
        guard let panel = panels[.floating] else { return }
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    private func updateFloatingPanelHeight() {
        syncContainerAppearance(for: .floating)
        guard let panel = panels[.floating] else { return }
        let targetHeight = desiredFloatingHeight()
        let current = panel.frame
        guard abs(current.height - targetHeight) > 0.5 || abs(current.width - Self.floatingWidth) > 0.5 else {
            lastTargetFloatingHeight = targetHeight
            return
        }
        lastTargetFloatingHeight = targetHeight
        floatingResizeGeneration += 1
        let generation = floatingResizeGeneration
        let visible = (panel.screen ?? NSScreen.main ?? NSScreen.screens.first)?.visibleFrame
        var newY = current.maxY - targetHeight
        if let visible {
            let minY = visible.minY + 8
            let maxY = visible.maxY - targetHeight - 8
            if newY < minY {
                newY = min(minY, maxY)
            } else if newY > maxY {
                newY = maxY
            }
        }
        let newFrame = NSRect(x: current.origin.x, y: newY, width: Self.floatingWidth, height: targetHeight)
        isProgrammaticMove = true
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            panel.setFrame(newFrame, display: true)
            isProgrammaticMove = false
            recordOrigin(newFrame.origin, for: .floating)
            panel.invalidateShadow()
            return
        }
        NSAnimationContext.runAnimationGroup({
            context in
            context.duration = 0.40
            context.allowsImplicitAnimation = false
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.16, 1.0, 0.30, 1.0)
            panel.animator().setFrame(newFrame, display: true)
        }, completionHandler: { [weak self, weak panel] in
            Task { @MainActor [weak self, weak panel] in
                guard let self, self.floatingResizeGeneration == generation else { return }
                self.isProgrammaticMove = false
                self.recordOrigin(newFrame.origin, for: .floating)
                panel?.invalidateShadow()
            }
        })
    }

    private func targetScreen(for surface: MusicPlayerSurface) -> NSScreen? {
        NSScreen.main ?? NSScreen.screens.first
    }
}

// MARK: - Shared Liquid Glass Chrome & Visual Components

private struct LiqoriaTactileButtonBody<Label: View>: View {
    let label: Label
    let isPressed: Bool
    let pressedScale: CGFloat
    let hoverScale: CGFloat
    let enableHaptics: Bool

    @State private var isHovering: Bool = false

    var body: some View {
        label
            .scaleEffect(isPressed ? pressedScale : (isHovering ? hoverScale : 1.0))
            .brightness(isPressed ? -0.04 : (isHovering ? 0.06 : 0.0))
            .opacity(isPressed ? 0.84 : 1.0)
            .animation(.spring(response: 0.20, dampingFraction: 0.66), value: isPressed)
            .animation(.spring(response: 0.24, dampingFraction: 0.74), value: isHovering)
            .onHover { hovering in
                if hovering && !isHovering && enableHaptics {
                    MusicPlayerManager.shared.performHoverHaptic()
                }
                isHovering = hovering
            }
            .onChange(of: isPressed) { _, pressed in
                if pressed && enableHaptics {
                    MusicPlayerManager.shared.performHaptic(.generic)
                }
            }
    }
}

private struct LiqoriaPressButtonStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.89
    var hoverScale: CGFloat = 1.045
    var enableHaptics: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        LiqoriaTactileButtonBody(
            label: configuration.label,
            isPressed: configuration.isPressed,
            pressedScale: pressedScale,
            hoverScale: hoverScale,
            enableHaptics: enableHaptics
        )
    }
}

private struct SoundGlowLayerView: View {
    let visuals: MusicPlaybackVisualState?
    let staticGlowStrength: Double
    let glowMultiplier: Double
    let accentRGB: (Double, Double, Double)
    let cornerRadius: CGFloat
    let isDark: Bool
    let multiplier: Double

    private var accentColor: Color {
        Color(red: accentRGB.0, green: accentRGB.1, blue: accentRGB.2)
    }

    var body: some View {
        let rawGlow = (visuals?.soundGlowStrength ?? staticGlowStrength) * glowMultiplier
        let clampedGlow = min(max(rawGlow.isFinite ? rawGlow : 0, 0), 1)
        let strength = min(1.0, clampedGlow * multiplier)
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let warmHighlight = Color(
            red: min(1.0, accentRGB.0 * 1.18 + 0.08),
            green: min(1.0, accentRGB.1 * 1.05 + 0.04),
            blue: min(1.0, accentRGB.2 * 0.92 + 0.10)
        )
        let deepAccent = Color(
            red: accentRGB.0 * 0.65,
            green: accentRGB.1 * 0.65,
            blue: min(1.0, accentRGB.2 * 0.85 + 0.12)
        )

        ZStack {
            if #available(macOS 15.0, *) {
                MeshGradient(
                    width: 3,
                    height: 3,
                    points: [
                        [0.0, 0.0], [0.5, 0.0], [1.0, 0.0],
                        [0.0, 0.5], [0.50, 0.50], [1.0, 0.5],
                        [0.0, 1.0], [0.5, 1.0], [1.0, 1.0]
                    ],
                    colors: [
                        .clear, warmHighlight.opacity(isDark ? 0.16 : 0.10), accentColor.opacity(isDark ? 0.24 : 0.14),
                        deepAccent.opacity(isDark ? 0.18 : 0.10), accentColor.opacity(isDark ? 0.34 : 0.20), .clear,
                        accentColor.opacity(isDark ? 0.38 : 0.22), warmHighlight.opacity(isDark ? 0.42 : 0.24), deepAccent.opacity(isDark ? 0.22 : 0.12)
                    ]
                )
            } else {
                RadialGradient(
                    colors: [
                        accentColor.opacity(isDark ? 0.44 : 0.28),
                        accentColor.opacity(isDark ? 0.18 : 0.10),
                        .clear
                    ],
                    center: .bottom,
                    startRadius: 2,
                    endRadius: 230
                )
            }
            RadialGradient(
                colors: [
                    warmHighlight.opacity(isDark ? 0.26 : 0.16),
                    .clear
                ],
                center: .topTrailing,
                startRadius: 4,
                endRadius: 190
            )
        }
        .blendMode(isDark ? .plusLighter : .normal)
        .clipShape(shape)
        .opacity(strength > 0.008 ? strength : 0.0)
        .animation(.linear(duration: 0.06), value: strength)
        .allowsHitTesting(false)
    }
}

private struct GlassSpecularRimView: View {
    let visuals: MusicPlaybackVisualState?
    let staticGlowStrength: Double
    let glowMultiplier: Double
    let accentRGB: (Double, Double, Double)
    let cornerRadius: CGFloat
    let isDark: Bool

    private var accentColor: Color {
        Color(red: accentRGB.0, green: accentRGB.1, blue: accentRGB.2)
    }

    var body: some View {
        let rawGlow = (visuals?.soundGlowStrength ?? staticGlowStrength) * glowMultiplier
        let clampedGlow = min(max(rawGlow.isFinite ? rawGlow : 0, 0), 1)
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        ZStack {
            shape.strokeBorder(
                LinearGradient(
                    colors: [
                        Color.white.opacity(isDark ? 0.42 : 0.78),
                        accentColor.opacity(0.18),
                        Color.white.opacity(isDark ? 0.10 : 0.24),
                        Color.white.opacity(isDark ? 0.24 : 0.50)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1.0
            )
            shape.inset(by: 1.0)
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(isDark ? 0.16 : 0.34),
                            .clear,
                            accentColor.opacity(0.08)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.5
                )
            shape.strokeBorder(
                LinearGradient(
                    colors: [
                        Color.white.opacity(isDark ? 0.22 : 0.20),
                        accentColor.opacity(0.42),
                        .clear,
                        Color.white.opacity(isDark ? 0.14 : 0.16)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1.0
            )
            .opacity(clampedGlow > 0.01 ? clampedGlow : 0.0)
            .animation(.linear(duration: 0.06), value: clampedGlow)
        }
        .allowsHitTesting(false)
    }
}

private struct LiquidGlassSurfaceModifier: ViewModifier {
    let style: PlayerVisualStyle
    let accentRGB: (Double, Double, Double)
    let glowStrength: Double
    let visuals: MusicPlaybackVisualState?
    let glowMultiplier: Double
    let cornerRadius: CGFloat
    let interactive: Bool
    let draggable: Bool
    let ambientArtwork: NSImage?
    let ambientArtworkPreBlurred: Bool
    let richArtworkBackdrop: Bool
    let hostedInNativeGlassPanel: Bool

    @Environment(\.colorScheme) private var colorScheme

    private var accentColor: Color {
        Color(red: accentRGB.0, green: accentRGB.1, blue: accentRGB.2)
    }

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let isDark = (colorScheme == .dark)

        if #available(macOS 26.0, *), (style == .liquidGlass || style == .clearGlass) {
            if hostedInNativeGlassPanel {
                content
                    .background {
                        ZStack {
                            ambientBackdropLayer(shape: shape, isDark: isDark, nativeGlass: true)
                            SoundGlowLayerView(
                                visuals: visuals,
                                staticGlowStrength: glowStrength,
                                glowMultiplier: glowMultiplier,
                                accentRGB: accentRGB,
                                cornerRadius: cornerRadius,
                                isDark: isDark || richArtworkBackdrop,
                                multiplier: style == .clearGlass ? 0.45 : 0.65
                            )
                        }
                    }
                    .overlay {
                        GlassSpecularRimView(
                            visuals: visuals,
                            staticGlowStrength: glowStrength,
                            glowMultiplier: glowMultiplier,
                            accentRGB: accentRGB,
                            cornerRadius: cornerRadius,
                            isDark: isDark || richArtworkBackdrop
                        )
                    }
                    .clipShape(shape)
            } else {
                let baseGlass: Glass = .clear
                let glassTint: Color? = richArtworkBackdrop ? Color.black.opacity(isDark ? 0.12 : 0.16) : nil
                let tintedGlass: Glass = glassTint.map { baseGlass.tint($0) } ?? baseGlass
                let finalGlass: Glass = interactive ? tintedGlass.interactive() : tintedGlass

                content
                    .background {
                        ZStack {
                            ambientBackdropLayer(shape: shape, isDark: isDark, nativeGlass: true)
                            SoundGlowLayerView(
                                visuals: visuals,
                                staticGlowStrength: glowStrength,
                                glowMultiplier: glowMultiplier,
                                accentRGB: accentRGB,
                                cornerRadius: cornerRadius,
                                isDark: isDark || richArtworkBackdrop,
                                multiplier: style == .clearGlass ? 0.55 : 0.75
                            )
                        }
                    }
                    .glassEffect(finalGlass, in: shape)
                    .overlay {
                        GlassSpecularRimView(
                            visuals: visuals,
                            staticGlowStrength: glowStrength,
                            glowMultiplier: glowMultiplier,
                            accentRGB: accentRGB,
                            cornerRadius: cornerRadius,
                            isDark: isDark || richArtworkBackdrop
                        )
                    }
                    .clipShape(shape)
            }
        } else {
            content
                .background {
                    ZStack {
                        LiquidGlassBackground(
                            style: style,
                            accentRGB: accentRGB,
                            glowStrength: visuals == nil ? glowStrength : 0.25,
                            cornerRadius: cornerRadius,
                            interactive: interactive
                        )
                        if draggable && !hostedInNativeGlassPanel {
                            WindowDragHandleView()
                                .clipShape(shape)
                        }
                        ambientBackdropLayer(shape: shape, isDark: isDark || style == .midnight, nativeGlass: false)
                        SoundGlowLayerView(
                            visuals: visuals,
                            staticGlowStrength: glowStrength,
                            glowMultiplier: glowMultiplier,
                            accentRGB: accentRGB,
                            cornerRadius: cornerRadius,
                            isDark: isDark || richArtworkBackdrop || style == .midnight,
                            multiplier: 0.72
                        )
                    }
                }
                .overlay {
                    GlassSpecularRimView(
                        visuals: visuals,
                        staticGlowStrength: glowStrength,
                        glowMultiplier: glowMultiplier,
                        accentRGB: accentRGB,
                        cornerRadius: cornerRadius,
                        isDark: isDark || richArtworkBackdrop || style == .midnight
                    )
                }
                .clipShape(shape)
        }
    }

    @ViewBuilder
    private func ambientBackdropLayer(shape: RoundedRectangle, isDark: Bool, nativeGlass: Bool) -> some View {
        if richArtworkBackdrop {
            GeometryReader { geo in
                ZStack {
                    if let artwork = ambientArtwork {
                        if ambientArtworkPreBlurred {
                            Image(nsImage: artwork)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(width: geo.size.width, height: geo.size.height)
                                .scaleEffect(1.22)
                                .opacity(nativeGlass ? (isDark ? 0.12 : 0.10) : (isDark ? 0.34 : 0.38))
                        } else {
                            Image(nsImage: artwork)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(width: geo.size.width, height: geo.size.height)
                                .blur(radius: nativeGlass ? 56 : 46)
                                .scaleEffect(1.38)
                                .saturation(1.25)
                                .opacity(nativeGlass ? (isDark ? 0.12 : 0.10) : (isDark ? 0.34 : 0.38))
                        }
                    } else {
                        LinearGradient(
                            colors: [accentColor.opacity(nativeGlass ? 0.10 : 0.28), Color.black.opacity(nativeGlass ? 0.10 : 0.36)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    }
                    LinearGradient(
                        colors: [
                            Color.black.opacity(nativeGlass ? 0.05 : 0.18),
                            Color.black.opacity(nativeGlass ? 0.04 : 0.14),
                            Color.black.opacity(nativeGlass ? 0.12 : 0.30)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .clipped()
            }
            .clipShape(shape)
            .allowsHitTesting(false)
        } else if let artwork = ambientArtwork, style != .clearGlass {
            GeometryReader { geo in
                if ambientArtworkPreBlurred {
                    Image(nsImage: artwork)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .scaleEffect(1.18)
                        .opacity(nativeGlass ? (isDark ? 0.06 : 0.04) : (isDark ? 0.14 : 0.08))
                        .clipped()
                } else {
                    Image(nsImage: artwork)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .blur(radius: 52)
                        .scaleEffect(1.28)
                        .saturation(1.15)
                        .opacity(nativeGlass ? (isDark ? 0.06 : 0.04) : (isDark ? 0.14 : 0.08))
                        .clipped()
                }
            }
            .clipShape(shape)
            .allowsHitTesting(false)
        }
    }
}

private extension View {
    func liquidGlassSurface(
        style: PlayerVisualStyle,
        accentRGB: (Double, Double, Double),
        glowStrength: Double = 0,
        visuals: MusicPlaybackVisualState? = nil,
        glowMultiplier: Double = 1.0,
        cornerRadius: CGFloat = 24,
        interactive: Bool = true,
        draggable: Bool = true,
        ambientArtwork: NSImage? = nil,
        ambientArtworkPreBlurred: Bool = false,
        richArtworkBackdrop: Bool = false,
        hostedInNativeGlassPanel: Bool = false
    ) -> some View {
        modifier(
            LiquidGlassSurfaceModifier(
                style: style,
                accentRGB: accentRGB,
                glowStrength: glowStrength,
                visuals: visuals,
                glowMultiplier: glowMultiplier,
                cornerRadius: cornerRadius,
                interactive: interactive,
                draggable: draggable,
                ambientArtwork: ambientArtwork,
                ambientArtworkPreBlurred: ambientArtworkPreBlurred,
                richArtworkBackdrop: richArtworkBackdrop,
                hostedInNativeGlassPanel: hostedInNativeGlassPanel
            )
        )
    }
}

public struct LiquidGlassBackground: View {
    public let style: PlayerVisualStyle
    public let accentRGB: (Double, Double, Double)
    public let glowStrength: Double
    public let cornerRadius: CGFloat
    public var interactive: Bool = true

    @Environment(\.colorScheme) private var colorScheme

    public init(
        style: PlayerVisualStyle,
        accentRGB: (Double, Double, Double),
        glowStrength: Double,
        cornerRadius: CGFloat = 20,
        interactive: Bool = true
    ) {
        self.style = style
        self.accentRGB = accentRGB
        self.glowStrength = glowStrength
        self.cornerRadius = cornerRadius
        self.interactive = interactive
    }

    private var accentColor: Color {
        Color(red: accentRGB.0, green: accentRGB.1, blue: accentRGB.2)
    }

    private var clampedGlow: Double {
        min(max(glowStrength.isFinite ? glowStrength : 0, 0), 1)
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let isDark = (colorScheme == .dark)

        ZStack {
            switch style {
            case .liquidGlass:
                VisualEffectView(material: .hudWindow, blendingMode: .behindWindow, state: .active)
                shape.fill(
                    LinearGradient(
                        colors: isDark
                            ? [Color.white.opacity(0.10), Color.white.opacity(0.03), Color.black.opacity(0.18)]
                            : [Color.white.opacity(0.46), Color.white.opacity(0.22), Color.white.opacity(0.12)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                if clampedGlow > 0.01 {
                    soundGlowOverlay(isDark: isDark, multiplier: 1.0)
                }
            case .clearGlass:
                VisualEffectView(material: .underWindowBackground, blendingMode: .behindWindow, state: .active)
                shape.fill(isDark ? Color.white.opacity(0.05) : Color.white.opacity(0.16))
                if clampedGlow > 0.01 {
                    soundGlowOverlay(isDark: isDark, multiplier: 0.78)
                }
            case .frosted:
                VisualEffectView(material: .popover, blendingMode: .behindWindow, state: .active)
                shape.fill(
                    isDark ? Color(white: 0.14, opacity: 0.52) : Color(white: 0.96, opacity: 0.62)
                )
                if clampedGlow > 0.01 {
                    soundGlowOverlay(isDark: isDark, multiplier: 0.65)
                }
            case .midnight:
                VisualEffectView(material: .hudWindow, blendingMode: .behindWindow, state: .active)
                shape.fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.06, green: 0.07, blue: 0.10, opacity: 0.88),
                            Color(red: 0.03, green: 0.04, blue: 0.06, opacity: 0.94)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                if clampedGlow > 0.01 {
                    soundGlowOverlay(isDark: true, multiplier: 0.95)
                }
            }
        }
        .clipShape(shape)
        .overlay {
            let isGlass = (style == .liquidGlass || style == .clearGlass)
            shape.strokeBorder(
                LinearGradient(
                    colors: isGlass
                        ? [
                            Color.white.opacity(isDark ? 0.36 : 0.75),
                            accentColor.opacity(0.16 + 0.32 * clampedGlow),
                            Color.white.opacity(isDark ? 0.10 : 0.24)
                        ]
                        : [
                            Color.white.opacity(style == .midnight ? 0.16 : (isDark ? 0.24 : 0.60)),
                            Color.white.opacity(style == .midnight ? 0.05 : 0.10)
                        ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1.0
            )
        }
    }

    @ViewBuilder
    private func soundGlowOverlay(isDark: Bool, multiplier: Double) -> some View {
        let strength = clampedGlow * multiplier
        RadialGradient(
            colors: [
                accentColor.opacity((isDark ? 0.34 : 0.22) * strength + 0.04),
                accentColor.opacity((isDark ? 0.14 : 0.08) * strength),
                .clear
            ],
            center: .bottom,
            startRadius: 4,
            endRadius: 210
        )
        .blendMode(isDark ? .plusLighter : .normal)
        .animation(.easeOut(duration: 0.18), value: clampedGlow)
    }
}

public struct MusicWaveformView: View {
    public let bands: [Double]
    public let visuals: MusicPlaybackVisualState?
    public let bandIndices: [Int]?
    public let accent: Color
    public let height: CGFloat
    public let barWidth: CGFloat
    public let spacing: CGFloat

    public init(
        bands: [Double] = [],
        visuals: MusicPlaybackVisualState? = nil,
        bandIndices: [Int]? = nil,
        accent: Color,
        height: CGFloat = 22,
        barWidth: CGFloat = 3,
        spacing: CGFloat = 2.5
    ) {
        self.bands = bands
        self.visuals = visuals
        self.bandIndices = bandIndices
        self.accent = accent
        self.height = height
        self.barWidth = barWidth
        self.spacing = spacing
    }

    private var activeBands: [Double] {
        let source = visuals?.waveformBands ?? bands
        if let indices = bandIndices, !source.isEmpty {
            return indices.compactMap { $0 < source.count ? source[$0] : nil }
        }
        return source
    }

    public var body: some View {
        let displayBands = activeBands
        HStack(alignment: .center, spacing: spacing) {
            ForEach(Array(displayBands.enumerated()), id: \.offset) { _, level in
                let clamped = min(max(level.isFinite ? level : 0.08, 0.08), 1.0)
                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [accent.opacity(0.95), accent.opacity(0.45)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: barWidth, height: max(3, height * clamped))
            }
        }
        .frame(height: height)
        .animation(.easeOut(duration: 0.11), value: bands)
    }
}

// MARK: - Private Shared Subviews

private struct MusicArtworkThumbnail: View {
    let image: NSImage?
    let sourceApp: MusicSourceApp
    let accent: Color
    let size: CGFloat
    let cornerRadius: CGFloat
    let glowStrength: Double
    var showSourceBadge: Bool = false
    var isPlaying: Bool = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let sourceTint = Color(red: sourceApp.accentRGB.0, green: sourceApp.accentRGB.1, blue: sourceApp.accentRGB.2)
        let badgeSize = max(13, min(20, size * 0.28))
        let bloomStrength = min(max(glowStrength.isFinite ? glowStrength : 0, 0), 1)

        ZStack(alignment: .bottomLeading) {
            ZStack {
                if let image {
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: size, height: size)
                        .clipped()
                        .id(ObjectIdentifier(image))
                        .transition(
                            reduceMotion
                                ? .opacity
                                : .asymmetric(
                                    insertion: .scale(scale: 1.03).combined(with: .opacity),
                                    removal: .opacity
                                )
                        )
                } else {
                    ZStack {
                        LinearGradient(
                            colors: [accent.opacity(0.78), accent.opacity(0.28)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        Image(systemName: sourceApp.symbolName)
                            .font(.system(size: size * 0.38, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.92))
                    }
                    .frame(width: size, height: size)
                }
            }
            .frame(width: size, height: size)
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.36), Color.white.opacity(0.10)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.75
                )
            }
            .animation(
                reduceMotion ? .easeOut(duration: 0.14) : .spring(response: 0.38, dampingFraction: 0.86),
                value: image.map { ObjectIdentifier($0) }
            )

            if showSourceBadge && sourceApp != .other {
                ZStack {
                    Circle()
                        .fill(sourceTint)
                    Image(systemName: sourceApp.symbolName)
                        .font(.system(size: badgeSize * 0.54, weight: .bold))
                        .foregroundStyle(sourceApp == .spotify ? Color.black : Color.white)
                }
                .frame(width: badgeSize, height: badgeSize)
                .overlay(Circle().strokeBorder(Color.white.opacity(0.85), lineWidth: 1))
                .padding(max(3, size * 0.04))
            }
        }
        .frame(width: size, height: size)
        .scaleEffect(isPlaying ? 1.0 : (size >= 140 ? 0.92 : 0.96))
        .animation(
            reduceMotion ? .easeOut(duration: 0.14) : .spring(response: 0.42, dampingFraction: 0.82),
            value: isPlaying
        )
        .shadow(color: accent.opacity((isPlaying ? 0.26 : 0.10) * max(0.15, bloomStrength)), radius: isPlaying ? size * 0.14 : size * 0.06, y: isPlaying ? size * 0.05 : size * 0.02)
        .shadow(color: Color.black.opacity(isPlaying ? 0.24 : 0.14), radius: isPlaying ? size * 0.09 : size * 0.04, y: isPlaying ? 6 : 2)
    }
}

private struct FloatingHeroArtworkView: View {
    let image: NSImage?
    let sourceApp: MusicSourceApp
    let accent: Color
    let cornerRadius: CGFloat
    var glowStrength: Double = 0.2
    var visuals: MusicPlaybackVisualState? = nil
    let showSourceBadge: Bool
    let badgeSize: CGFloat
    let badgePadding: CGFloat
    let isPlaying: Bool
    let pauseScale: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let sourceTint = Color(red: sourceApp.accentRGB.0, green: sourceApp.accentRGB.1, blue: sourceApp.accentRGB.2)
        let rawGlow = visuals?.soundGlowStrength ?? glowStrength
        let bloomStrength = min(max(rawGlow.isFinite ? rawGlow : 0, 0), 1)

        ZStack(alignment: .bottomLeading) {
            Color.clear
                .overlay {
                    if let image {
                        Image(nsImage: image)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .id(ObjectIdentifier(image))
                            .transition(
                                reduceMotion
                                    ? .opacity
                                    : .asymmetric(
                                        insertion: .scale(scale: 1.03).combined(with: .opacity),
                                        removal: .opacity
                                    )
                            )
                    } else {
                        ZStack {
                            LinearGradient(
                                colors: [accent.opacity(0.78), accent.opacity(0.28)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                            Image(systemName: sourceApp.symbolName)
                                .font(.system(size: badgeSize * 1.4, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.92))
                        }
                    }
                }
                .clipShape(shape)
                .overlay {
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.36), Color.white.opacity(0.10)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.75
                    )
                }
                .animation(
                    reduceMotion ? .easeOut(duration: 0.14) : .spring(response: 0.38, dampingFraction: 0.86),
                    value: image.map { ObjectIdentifier($0) }
                )

            if showSourceBadge && sourceApp != .other {
                ZStack {
                    Circle()
                        .fill(sourceTint)
                    Image(systemName: sourceApp.symbolName)
                        .font(.system(size: badgeSize * 0.54, weight: .bold))
                        .foregroundStyle(sourceApp == .spotify ? Color.black : Color.white)
                }
                .frame(width: badgeSize, height: badgeSize)
                .overlay(Circle().strokeBorder(Color.white.opacity(0.85), lineWidth: 1))
                .padding(badgePadding)
            }
        }
        .scaleEffect(isPlaying ? 1.0 : pauseScale)
        .animation(
            reduceMotion ? .easeOut(duration: 0.14) : .spring(response: 0.42, dampingFraction: 0.82),
            value: isPlaying
        )
        .shadow(color: accent.opacity((isPlaying ? 0.24 : 0.10) * max(0.15, bloomStrength)), radius: isPlaying ? 14 : 6, y: isPlaying ? 5 : 2)
        .shadow(color: Color.black.opacity(isPlaying ? 0.22 : 0.12), radius: isPlaying ? 10 : 4, y: isPlaying ? 5 : 2)
    }
}

private struct MusicScrubberBar: View {
    var elapsed: TimeInterval = 0
    var visuals: MusicPlaybackVisualState? = nil
    let duration: TimeInterval
    let accent: Color
    let trackBackground: Color
    let showTimestamps: Bool
    let timestampColor: Color
    var showRemainingTime: Bool = false
    var timestampsAbove: Bool = false
    let onSeek: (TimeInterval) -> Void

    @State private var isDragging = false
    @State private var isHovered = false
    @State private var dragFraction: Double = 0
    @State private var lastHapticBucket: Int = -1

    private var isInteractiveActive: Bool { isDragging || isHovered }

    private var effectiveElapsed: TimeInterval {
        visuals?.liveElapsed ?? elapsed
    }

    private var currentFraction: Double {
        if isDragging { return dragFraction }
        guard duration > 0 else { return 0 }
        return min(max(effectiveElapsed / duration, 0), 1)
    }

    private var displayedElapsed: TimeInterval {
        if isDragging, duration > 0 { return dragFraction * duration }
        return effectiveElapsed
    }

    private var trailingTimeText: String {
        if showRemainingTime && duration > 0 {
            let remaining = max(0, duration - displayedElapsed)
            return "-" + MusicTimeFormatter.format(remaining)
        }
        return MusicTimeFormatter.format(duration)
    }

    var body: some View {
        if timestampsAbove && showTimestamps {
            HStack(spacing: 8) {
                Text(MusicTimeFormatter.format(displayedElapsed))
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(timestampColor)
                    .contentTransition(.numericText())
                    .frame(minWidth: 28, alignment: .leading)

                scrubberTrack

                Text(trailingTimeText)
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(timestampColor)
                    .contentTransition(.numericText())
                    .frame(minWidth: 34, alignment: .trailing)
            }
        } else {
            VStack(spacing: 4) {
                scrubberTrack
                if showTimestamps {
                    HStack {
                        Text(MusicTimeFormatter.format(displayedElapsed))
                            .contentTransition(.numericText())
                        Spacer()
                        Text(trailingTimeText)
                            .contentTransition(.numericText())
                    }
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(timestampColor)
                }
            }
        }
    }

    private var scrubberTrack: some View {
        GeometryReader { geo in
            let width = max(1, geo.size.width)
            let barHeight: CGFloat = isDragging ? 6.0 : (isHovered ? 5.0 : 3.5)
            let fillWidth = max(0, width * currentFraction)
            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(trackBackground)
                    .frame(height: barHeight)
                Capsule(style: .continuous)
                    .fill(accent)
                    .frame(width: fillWidth, height: barHeight)
                if isInteractiveActive && duration > 0 {
                    Circle()
                        .fill(Color.white)
                        .frame(width: isDragging ? 11 : 9, height: isDragging ? 11 : 9)
                        .shadow(color: Color.black.opacity(0.28), radius: 2.5, y: 1)
                        .offset(x: max(0, min(width - (isDragging ? 11 : 9), fillWidth - (isDragging ? 5.5 : 4.5))))
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .frame(maxHeight: .infinity, alignment: .center)
            .animation(.spring(response: 0.24, dampingFraction: 0.78), value: isInteractiveActive)
            .contentShape(Rectangle())
            .onHover { hovering in
                if hovering && !isHovered {
                    MusicPlayerManager.shared.performHoverHaptic()
                }
                isHovered = hovering
            }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard duration > 0 else { return }
                        let wasDragging = isDragging
                        isDragging = true
                        let fraction = min(max(value.location.x / width, 0), 1)
                        dragFraction = fraction
                        let bucket = Int((fraction * 20.0).rounded())
                        if !wasDragging {
                            lastHapticBucket = bucket
                            MusicPlayerManager.shared.performHaptic(.alignment)
                        } else if bucket != lastHapticBucket {
                            lastHapticBucket = bucket
                            MusicPlayerManager.shared.performStepHaptic()
                        }
                    }
                    .onEnded { value in
                        guard duration > 0 else {
                            isDragging = false
                            lastHapticBucket = -1
                            return
                        }
                        let finalFraction = min(max(value.location.x / width, 0), 1)
                        isDragging = false
                        lastHapticBucket = -1
                        MusicPlayerManager.shared.performHaptic(.generic)
                        onSeek(finalFraction * duration)
                    }
            )
        }
        .frame(height: 14)
    }
}

private struct MusicTransportButton: View {
    let symbol: String
    let size: CGFloat
    let foreground: Color
    let background: Color
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(foreground)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: size + 14, height: size + 14)
                .background(
                    Circle()
                        .fill(background.opacity(isHovered ? 1.0 : 0.72))
                )
        }
        .buttonStyle(LiqoriaPressButtonStyle())
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.14)) {
                isHovered = hovering
            }
        }
    }
}

// MARK: - 1. Floating Liquid Glass Music Player

private enum FloatingCardVisualState: Equatable {
    case compact
    case expanded
    case lyrics
    case queue
    case audioOutput
}

private enum FloatingBottomDrawerVisualState: Equatable {
    case none
    case sources
    case queue
    case search
}

public struct FloatingMusicPlayerView: View {
    @Bindable public var manager: MusicPlayerManager
    public var hostedInNativeGlassPanel: Bool = false
    public var onLayoutChange: (() -> Void)?

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showQueueHistory = false
    @Namespace private var queueTabNamespace
    @Namespace private var artworkHeroNamespace

    public init(
        manager: MusicPlayerManager,
        hostedInNativeGlassPanel: Bool = false,
        onLayoutChange: (() -> Void)? = nil
    ) {
        self.manager = manager
        self.hostedInNativeGlassPanel = hostedInNativeGlassPanel
        self.onLayoutChange = onLayoutChange
    }

    private var accentColor: Color {
        let rgb = manager.accentColorRGB
        return Color(red: rgb.0, green: rgb.1, blue: rgb.2)
    }

    private var isDarkSurface: Bool {
        manager.settings.visualStyle == .midnight || colorScheme == .dark
    }

    private var primaryText: Color {
        isDarkSurface ? .white : Color(white: 0.08)
    }

    private var secondaryText: Color {
        isDarkSurface ? .white.opacity(0.78) : Color(white: 0.28)
    }

    private var iconTint: Color {
        isDarkSurface ? .white.opacity(0.90) : Color(white: 0.22)
    }

    private var textContrastShadow: Color {
        isDarkSurface ? Color.black.opacity(0.42) : Color.white.opacity(0.55)
    }

    private var compactWaveBands: [Double] {
        let bands = manager.waveformBands
        guard bands.count >= 5 else { return bands }
        return [bands[2], bands[5], bands[8], bands[11], bands[14]]
    }

    private var isCombinedLyricsActive: Bool {
        manager.isLyricsDrawerOpen
    }

    private var isCombinedQueueActive: Bool {
        manager.isQueueDrawerOpen && manager.settings.floatingLayout == .expanded
    }

    private var isAudioOutputActive: Bool {
        manager.isAudioOutputDrawerOpen
    }

    private var isTallCardActive: Bool {
        isCombinedLyricsActive || isCombinedQueueActive || isAudioOutputActive || manager.settings.floatingLayout == .expanded
    }

    private var cardCornerRadius: CGFloat {
        isTallCardActive ? 34 : 26
    }

    private var usesRichDarkGlass: Bool {
        isCombinedLyricsActive || isCombinedQueueActive
    }

    private var cardVisualState: FloatingCardVisualState {
        if isCombinedLyricsActive { return .lyrics }
        if isCombinedQueueActive { return .queue }
        if isAudioOutputActive { return .audioOutput }
        return manager.settings.floatingLayout == .expanded ? .expanded : .compact
    }

    private var bottomDrawerState: FloatingBottomDrawerVisualState {
        guard !isCombinedLyricsActive && !isCombinedQueueActive && !isAudioOutputActive else { return .none }
        if manager.isSourcesDrawerOpen { return .sources }
        if manager.isQueueDrawerOpen { return .queue }
        if manager.isSearchDrawerOpen { return .search }
        return .none
    }

    private var topCardHeight: CGFloat {
        switch cardVisualState {
        case .lyrics, .queue:
            return MusicPlayerWindowCoordinator.floatingCombinedLyricsHeight
        case .audioOutput, .expanded:
            return MusicPlayerWindowCoordinator.floatingExpandedHeight
        case .compact:
            return MusicPlayerWindowCoordinator.floatingCompactHeight
        }
    }

    private var cardAnimation: Animation? {
        reduceMotion ? .easeOut(duration: 0.16) : .spring(response: 0.40, dampingFraction: 0.90, blendDuration: 0)
    }

    private var cardTransition: AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(
            insertion: .opacity.combined(with: .offset(y: 8)).combined(with: .scale(scale: 0.988, anchor: .top)),
            removal: .opacity.combined(with: .offset(y: -5)).combined(with: .scale(scale: 0.992, anchor: .top))
        )
    }

    private var drawerTransition: AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(
            insertion: .opacity.combined(with: .offset(y: -8)),
            removal: .opacity.combined(with: .offset(y: -6))
        )
    }

    private var heroTrackTitleFontSize: CGFloat {
        switch cardVisualState {
        case .expanded: return 14.5
        case .lyrics, .queue: return 14
        case .compact, .audioOutput: return 13.5
        }
    }

    private var heroTrackSubtitleFontSize: CGFloat {
        switch cardVisualState {
        case .expanded, .lyrics, .queue: return 12
        case .compact, .audioOutput: return 11.5
        }
    }

    private var heroTrackPrimaryColor: Color {
        usesRichDarkGlass ? .white : primaryText
    }

    private var heroTrackSecondaryColor: Color {
        usesRichDarkGlass ? .white.opacity(0.72) : secondaryText
    }

    private var heroTrackTitleText: String {
        if manager.track.hasTrack { return manager.track.title }
        return cardVisualState == .audioOutput ? L("Audio Output", "音訊輸出") : L("Not Playing", "目前沒有播放")
    }

    private var heroTrackSubtitleText: String {
        if manager.track.hasTrack {
            return manager.track.artist.isEmpty ? manager.track.sourceApp.displayName : manager.track.artist
        }
        switch cardVisualState {
        case .compact: return L("Spotify · Apple Music", "Spotify · Apple Music")
        case .audioOutput: return L("Select Device", "選擇輸出裝置")
        case .expanded, .lyrics, .queue: return manager.track.sourceApp.displayName
        }
    }

    private var floatingTrackInfoOverlay: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(heroTrackTitleText)
                .font(.system(size: heroTrackTitleFontSize, weight: .bold))
                .foregroundStyle(heroTrackPrimaryColor)
                .lineLimit(1)
                .contentTransition(.opacity)
            Text(heroTrackSubtitleText)
                .font(.system(size: heroTrackSubtitleFontSize, weight: .medium))
                .foregroundStyle(heroTrackSecondaryColor)
                .lineLimit(1)
                .contentTransition(.opacity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .animation(.easeInOut(duration: 0.22), value: manager.track.id)
        .allowsHitTesting(false)
    }

    private var heroArtworkCornerRadius: CGFloat {
        switch cardVisualState {
        case .expanded: return 20
        case .lyrics, .queue, .compact: return 11
        case .audioOutput: return 10
        }
    }

    private var heroArtworkBadgeSize: CGFloat {
        switch cardVisualState {
        case .expanded: return 20
        case .compact: return 13.5
        case .lyrics, .queue: return 13
        case .audioOutput: return 13
        }
    }

    private var heroArtworkBadgePadding: CGFloat {
        cardVisualState == .expanded ? 10.5 : 3
    }

    private var heroArtworkHelpText: String {
        switch cardVisualState {
        case .expanded: return L("Switch to Compact Player", "切換回精簡橫條")
        case .compact: return L("Expand Album View", "展開大封面卡片")
        case .lyrics, .queue, .audioOutput: return L("Back to Player", "返回播放器")
        }
    }

    private func handleHeroArtworkTap() {
        withAnimation(cardAnimation) {
            switch cardVisualState {
            case .expanded, .compact:
                manager.toggleFloatingLayout()
            case .lyrics:
                manager.isLyricsDrawerOpen = false
            case .queue:
                manager.isQueueDrawerOpen = false
            case .audioOutput:
                manager.isAudioOutputDrawerOpen = false
            }
        }
    }

    @ViewBuilder
    private func applyGlassTextContrast<Content: View>(_ content: Content, usesGlass: Bool) -> some View {
        if !usesGlass {
            content
        } else {
            switch manager.settings.glassTextContrast {
            case .standard:
                content
                    .shadow(color: textContrastShadow, radius: 2.2, x: 0, y: 0.7)
            case .crispHalo:
                content
                    .shadow(color: Color.black.opacity(0.64), radius: 1.2, x: 0, y: 0.6)
                    .shadow(color: Color.black.opacity(0.36), radius: 5.0, x: 0, y: 1.5)
            case .adaptiveScrim:
                content
                    .shadow(color: Color.black.opacity(0.45), radius: 1.8, x: 0, y: 0.7)
            }
        }
    }

    public var body: some View {
        let usesGlassStyle = (manager.settings.visualStyle == .liquidGlass || manager.settings.visualStyle == .clearGlass)
        let usesCrispHaloScrim = usesGlassStyle && manager.settings.glassTextContrast == .crispHalo
        Color.clear
            .frame(width: MusicPlayerWindowCoordinator.floatingWidth)
            .frame(maxHeight: .infinity)
            .overlay(alignment: .top) {
                VStack(spacing: 0) {
                    ZStack(alignment: .top) {
                        if usesCrispHaloScrim {
                            RadialGradient(
                                colors: [
                                    Color.black.opacity(0.18),
                                    Color.black.opacity(0.08),
                                    Color.clear
                                ],
                                center: .center,
                                startRadius: 10,
                                endRadius: 175
                            )
                            .allowsHitTesting(false)
                        }

                        applyGlassTextContrast(
                            Group {
                                switch cardVisualState {
                                case .lyrics:
                                    combinedLyricsCardBody
                                        .transition(cardTransition)
                                case .queue:
                                    combinedQueueCardBody
                                        .transition(cardTransition)
                                case .audioOutput:
                                    audioOutputCardBody
                                        .transition(cardTransition)
                                case .expanded:
                                    expandedCardBody
                                        .transition(cardTransition)
                                case .compact:
                                    compactCardBody
                                        .transition(cardTransition)
                                }
                            },
                            usesGlass: usesGlassStyle
                        )

                        applyGlassTextContrast(floatingTrackInfoOverlay, usesGlass: usesGlassStyle)
                            .matchedGeometryEffect(
                                id: "floatingTrackInfo",
                                in: artworkHeroNamespace,
                                properties: .frame,
                                isSource: false
                            )
                            .zIndex(9)

                        Button {
                            handleHeroArtworkTap()
                        } label: {
                            FloatingHeroArtworkView(
                                image: manager.artworkImage,
                                sourceApp: manager.track.sourceApp,
                                accent: accentColor,
                                cornerRadius: heroArtworkCornerRadius,
                                glowStrength: 0.2,
                                visuals: cardVisualState == .audioOutput ? nil : manager.visuals,
                                showSourceBadge: true,
                                badgeSize: heroArtworkBadgeSize,
                                badgePadding: heroArtworkBadgePadding,
                                isPlaying: manager.track.playbackState.isPlaying,
                                pauseScale: cardVisualState == .expanded ? 0.92 : 0.96
                            )
                        }
                        .buttonStyle(LiqoriaPressButtonStyle(pressedScale: cardVisualState == .expanded ? 0.96 : 0.94))
                        .help(heroArtworkHelpText)
                        .matchedGeometryEffect(
                            id: "floatingHeroArtwork",
                            in: artworkHeroNamespace,
                            properties: .frame,
                            isSource: false
                        )
                        .zIndex(10)
                    }
                    .frame(width: MusicPlayerWindowCoordinator.floatingWidth, height: topCardHeight, alignment: .top)
                    .clipped()
                    .compositingGroup()
                    .animation(cardAnimation, value: cardVisualState)

                    if bottomDrawerState != .none {
                        applyGlassTextContrast(
                            VStack(spacing: 0) {
                                activeDrawerSection
                            },
                            usesGlass: usesGlassStyle
                        )
                        .id(bottomDrawerState)
                        .frame(width: MusicPlayerWindowCoordinator.floatingWidth, alignment: .top)
                        .clipped()
                        .transition(drawerTransition)
                    }
                }
                .frame(width: MusicPlayerWindowCoordinator.floatingWidth, alignment: .top)
                .fixedSize(horizontal: false, vertical: true)
                .animation(cardAnimation, value: bottomDrawerState)
            }
            .clipped()
        .liquidGlassSurface(
            style: manager.settings.visualStyle,
            accentRGB: manager.accentColorRGB,
            visuals: manager.visuals,
            cornerRadius: cardCornerRadius,
            interactive: true,
            draggable: true,
            ambientArtwork: isTallCardActive ? manager.blurredAmbientArtwork : nil,
            ambientArtworkPreBlurred: true,
            richArtworkBackdrop: usesRichDarkGlass,
            hostedInNativeGlassPanel: hostedInNativeGlassPanel
        )
        .contextMenu {
            Button(manager.settings.floatingLayout == .expanded ? L("Compact Mini Player", "切換為精簡橫條") : L("Expanded Album Card", "展開大封面卡片")) {
                manager.performHaptic()
                withAnimation(cardAnimation) {
                    manager.toggleFloatingLayout()
                }
            }
            Button(L("Preview Lock Screen Player", "預覽鎖定畫面播放器")) {
                manager.toggleLockScreenPreview()
            }
            Divider()
            Menu(L("Glass Style", "玻璃風格")) {
                ForEach(PlayerVisualStyle.allCases) { style in
                    Button {
                        manager.setVisualStyle(style)
                    } label: {
                        if manager.settings.visualStyle == style {
                            Label(style.title, systemImage: "checkmark")
                        } else {
                            Text(style.title)
                        }
                    }
                }
            }
            Menu(L("Text Contrast", "字體對比度")) {
                ForEach(GlassTextContrastMode.allCases) { mode in
                    Button {
                        manager.setGlassTextContrast(mode)
                    } label: {
                        if manager.settings.glassTextContrast == mode {
                            Label(mode.title, systemImage: "checkmark")
                        } else {
                            Text(mode.title)
                        }
                    }
                }
            }
            Button {
                manager.setHideFloatingInFullscreen(!manager.settings.hideFloatingInFullscreen)
            } label: {
                if manager.settings.hideFloatingInFullscreen {
                    Label(L("Hide in Full Screen", "全屏幕自動隱藏"), systemImage: "checkmark")
                } else {
                    Text(L("Hide in Full Screen", "全屏幕自動隱藏"))
                }
            }
            Divider()
            Button(L("Reset Window Positions", "重設視窗位置")) {
                MusicPlayerWindowCoordinator.shared.resetSavedPositions()
            }
        }
        .onChange(of: cardVisualState) { _, _ in onLayoutChange?() }
        .onChange(of: bottomDrawerState) { _, _ in onLayoutChange?() }
    }

    private var compactCardBody: some View {
        VStack(spacing: 10) {
            HStack(spacing: 11) {
                Color.clear
                    .frame(width: 48, height: 48)
                    .matchedGeometryEffect(
                        id: "floatingHeroArtwork",
                        in: artworkHeroNamespace,
                        properties: .frame,
                        isSource: cardVisualState == .compact
                    )

                Color.clear
                    .frame(maxWidth: .infinity)
                    .frame(height: 36)
                    .matchedGeometryEffect(
                        id: "floatingTrackInfo",
                        in: artworkHeroNamespace,
                        properties: .frame,
                        isSource: cardVisualState == .compact
                    )

                if manager.settings.waveformEnabled {
                    MusicWaveformView(
                        visuals: manager.visuals,
                        bandIndices: [2, 5, 8, 11, 13, 15],
                        accent: accentColor.opacity(0.92),
                        height: 15,
                        barWidth: 2,
                        spacing: 1.8
                    )
                }
            }

            MusicScrubberBar(
                visuals: manager.visuals,
                duration: manager.track.duration,
                accent: isDarkSurface ? .white.opacity(0.90) : Color(white: 0.28),
                trackBackground: primaryText.opacity(0.14),
                showTimestamps: true,
                timestampColor: secondaryText,
                showRemainingTime: true,
                timestampsAbove: true
            ) { seconds in
                manager.seek(to: seconds)
            }

            HStack(spacing: 4) {
                HStack(spacing: 4) {
                    Button {
                        toggleDrawer(.sources)
                    } label: {
                        Image(systemName: "rectangle.stack")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(manager.isSourcesDrawerOpen ? (isDarkSurface ? Color.black : Color.white) : iconTint)
                            .frame(width: 26, height: 26)
                            .background(
                                Circle()
                                    .fill(manager.isSourcesDrawerOpen ? (isDarkSurface ? Color.white : accentColor) : primaryText.opacity(0.08))
                            )
                    }
                    .buttonStyle(LiqoriaPressButtonStyle())
                    .help(L("Switch Audio Source", "切換播放來源"))

                    Button {
                        toggleDrawer(.lyrics)
                    } label: {
                        Image(systemName: manager.isLyricsDrawerOpen ? "quote.bubble.fill" : "quote.bubble")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(manager.isLyricsDrawerOpen ? (isDarkSurface ? Color.black : Color.white) : iconTint)
                            .frame(width: 26, height: 26)
                            .background(
                                Circle()
                                    .fill(manager.isLyricsDrawerOpen ? (isDarkSurface ? Color.white : accentColor) : primaryText.opacity(0.08))
                            )
                    }
                    .buttonStyle(LiqoriaPressButtonStyle())
                    .help(L("Synced Lyrics", "同步歌詞"))
                }

                Spacer(minLength: 4)

                HStack(spacing: 16) {
                    Button { manager.previousTrack() } label: {
                        Image(systemName: "backward.fill")
                            .font(.system(size: 14.5, weight: .semibold))
                            .foregroundStyle(iconTint)
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(LiqoriaPressButtonStyle())

                    Button { manager.playPause() } label: {
                        Image(systemName: manager.track.playbackState.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 19, weight: .bold))
                            .foregroundStyle(primaryText)
                            .contentTransition(.symbolEffect(.replace))
                            .frame(width: 30, height: 26)
                    }
                    .buttonStyle(LiqoriaPressButtonStyle())

                    Button { manager.nextTrack() } label: {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 14.5, weight: .semibold))
                            .foregroundStyle(iconTint)
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(LiqoriaPressButtonStyle())
                }

                Spacer(minLength: 4)

                HStack(spacing: 4) {
                    Button {
                        toggleDrawer(.queue)
                    } label: {
                        Image(systemName: "list.bullet")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(manager.isQueueDrawerOpen ? (isDarkSurface ? Color.black : Color.white) : iconTint)
                            .frame(width: 26, height: 26)
                            .background(
                                Circle()
                                    .fill(manager.isQueueDrawerOpen ? (isDarkSurface ? Color.white : accentColor) : primaryText.opacity(0.08))
                            )
                    }
                    .buttonStyle(LiqoriaPressButtonStyle())
                    .help(L("Up Next Queue", "待播清單"))

                    Button {
                        toggleDrawer(.search)
                    } label: {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(manager.isSearchDrawerOpen ? (isDarkSurface ? Color.black : Color.white) : iconTint)
                            .frame(width: 26, height: 26)
                            .background(
                                Circle()
                                    .fill(manager.isSearchDrawerOpen ? (isDarkSurface ? Color.white : accentColor) : primaryText.opacity(0.08))
                            )
                    }
                    .buttonStyle(LiqoriaPressButtonStyle())
                    .help(L("Search Anywhere", "全域搜尋"))
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
    }

    @ViewBuilder
    private func cardMoreOptionsMenu(isOnDarkGlass: Bool) -> some View {
        let tint = isOnDarkGlass ? Color.white.opacity(0.90) : iconTint
        let fill = isOnDarkGlass ? Color.white.opacity(0.14) : primaryText.opacity(0.09)
        Menu {
            Button {
                manager.copyTrackLink()
            } label: {
                Label(L("Copy Link", "複製連結"), systemImage: "link")
            }
            .disabled(!manager.track.hasTrack)

            Button {
                manager.showArtistInSourceApp()
            } label: {
                Label(L("Show Artist", "顯示歌手"), systemImage: "music.mic")
            }
            .disabled(!manager.track.hasTrack)

            Button {
                toggleDrawer(.lyrics)
            } label: {
                Label(L("Lyrics", "歌詞"), systemImage: "quote.bubble")
            }

            Divider()

            Button {
                manager.refreshLyrics(force: true)
            } label: {
                Label(L("Refresh Lyrics", "重新整理歌詞"), systemImage: "arrow.clockwise")
            }

            Button {
                withAnimation(cardAnimation) {
                    manager.toggleFloatingLayout()
                }
            } label: {
                Label(
                    manager.settings.floatingLayout == .expanded ? L("Compact Mini Player", "切換精簡橫條") : L("Expanded Album Card", "展開大封面卡片"),
                    systemImage: "dock.rectangle"
                )
            }

            Divider()

            Button {
                manager.openActiveSourceApp()
            } label: {
                Label(L("Open Source App", "開啟音樂應用程式"), systemImage: "arrow.up.forward.app")
            }

            Button {
                MusicPlayerWindowCoordinator.shared.resetSavedPositions()
            } label: {
                Label(L("Reset Window Positions", "重設視窗位置"), systemImage: "arrow.counterclockwise")
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 28, height: 28)
                .background(Circle().fill(fill))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(L("More Options", "更多選項"))
    }

    private var combinedLyricsCardBody: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                Color.clear
                    .frame(width: 44, height: 44)
                    .matchedGeometryEffect(
                        id: "floatingHeroArtwork",
                        in: artworkHeroNamespace,
                        properties: .frame,
                        isSource: cardVisualState == .lyrics
                    )

                Color.clear
                    .frame(maxWidth: .infinity)
                    .frame(height: 38)
                    .matchedGeometryEffect(
                        id: "floatingTrackInfo",
                        in: artworkHeroNamespace,
                        properties: .frame,
                        isSource: cardVisualState == .lyrics
                    )

                Button {
                    manager.toggleLike()
                } label: {
                    Image(systemName: manager.track.isLiked ? "heart.fill" : "heart")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(manager.track.isLiked ? Color.pink : Color.white.opacity(0.88))
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(Color.white.opacity(0.14)))
                }
                .buttonStyle(LiqoriaPressButtonStyle())
                .help(L("Like Track", "喜愛曲目"))

                cardMoreOptionsMenu(isOnDarkGlass: true)
            }

            SyncedLyricsContentView(
                manager: manager,
                accentColor: accentColor,
                primaryText: .white,
                secondaryText: .white.opacity(0.76),
                largeTypography: true,
                fontScale: manager.settings.lyricsFontScale
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            MusicScrubberBar(
                visuals: manager.visuals,
                duration: manager.track.duration,
                accent: .white.opacity(0.92),
                trackBackground: .white.opacity(0.20),
                showTimestamps: true,
                timestampColor: .white.opacity(0.68),
                showRemainingTime: true
            ) { seconds in
                manager.seek(to: seconds)
            }

            HStack(spacing: 28) {
                Button { manager.previousTrack() } label: {
                    Image(systemName: "backward.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.92))
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(LiqoriaPressButtonStyle())

                Button { manager.playPause() } label: {
                    Image(systemName: manager.track.playbackState.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(Color.white)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 36, height: 32)
                }
                .buttonStyle(LiqoriaPressButtonStyle())

                Button { manager.nextTrack() } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.92))
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(LiqoriaPressButtonStyle())
            }
            .padding(.vertical, 2)

            HStack(spacing: 8) {
                Button {
                    toggleDrawer(.lyrics)
                } label: {
                    Image(systemName: "quote.bubble.fill")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(Color.black.opacity(0.86))
                        .frame(width: 32, height: 28)
                        .background(
                            Capsule(style: .continuous)
                                .fill(Color.white.opacity(0.92))
                        )
                }
                .buttonStyle(LiqoriaPressButtonStyle())
                .help(L("Close Lyrics", "關閉歌詞"))

                Spacer()

                HStack(spacing: 6) {
                    Button {
                        manager.adjustLyricsFontScale(by: -0.10)
                    } label: {
                        Image(systemName: "minus")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(Color.white.opacity(0.86))
                            .frame(width: 20, height: 22)
                    }
                    .buttonStyle(LiqoriaPressButtonStyle())

                    Button {
                        manager.resetLyricsFontScale()
                    } label: {
                        Text(String(format: "%.2fx", manager.settings.lyricsFontScale))
                            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(Color.white.opacity(0.94))
                            .frame(minWidth: 38)
                    }
                    .buttonStyle(.plain)
                    .help(L("Reset Lyrics Size", "重設歌詞大小"))

                    Button {
                        manager.adjustLyricsFontScale(by: 0.10)
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(Color.white.opacity(0.86))
                            .frame(width: 20, height: 22)
                    }
                    .buttonStyle(LiqoriaPressButtonStyle())
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(
                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(0.14))
                )

                Spacer()

                Button {
                    if manager.settings.floatingLayout != .expanded {
                        manager.setFloatingLayout(.expanded)
                    }
                    toggleDrawer(.queue)
                } label: {
                    Image(systemName: "list.bullet")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.88))
                        .frame(width: 32, height: 28)
                        .background(
                            Capsule(style: .continuous)
                                .fill(Color.white.opacity(0.12))
                        )
                }
                .buttonStyle(LiqoriaPressButtonStyle())
                .help(L("Up Next Queue", "待播清單"))
            }
            .frame(height: 32)
            .padding(.horizontal, 12)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var combinedQueueCardBody: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                Color.clear
                    .frame(width: 44, height: 44)
                    .matchedGeometryEffect(
                        id: "floatingHeroArtwork",
                        in: artworkHeroNamespace,
                        properties: .frame,
                        isSource: cardVisualState == .queue
                    )

                Color.clear
                    .frame(maxWidth: .infinity)
                    .frame(height: 38)
                    .matchedGeometryEffect(
                        id: "floatingTrackInfo",
                        in: artworkHeroNamespace,
                        properties: .frame,
                        isSource: cardVisualState == .queue
                    )

                Button {
                    manager.toggleLike()
                } label: {
                    Image(systemName: manager.track.isLiked ? "heart.fill" : "heart")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(manager.track.isLiked ? Color.pink : Color.white.opacity(0.88))
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(Color.white.opacity(0.14)))
                }
                .buttonStyle(LiqoriaPressButtonStyle())

                cardMoreOptionsMenu(isOnDarkGlass: true)
            }

            HStack(spacing: 8) {
                queueModePill(
                    symbol: "shuffle",
                    isActive: manager.track.shuffleEnabled,
                    helpText: L("Shuffle", "隨機播放")
                ) {
                    manager.toggleShuffle()
                }

                queueModePill(
                    symbol: manager.track.repeatMode.symbolName,
                    isActive: manager.track.repeatMode != .off,
                    helpText: L("Repeat", "重複播放")
                ) {
                    manager.cycleRepeat()
                }

                queueModePill(
                    symbol: "infinity",
                    isActive: false,
                    helpText: L("Autoplay", "自動播放")
                ) {
                    manager.openActiveSourceApp()
                }

                queueModePill(
                    symbol: "rectangle.stack",
                    isActive: manager.isSourcesDrawerOpen,
                    helpText: L("Audio Sources", "播放來源")
                ) {
                    toggleDrawer(.sources)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 4) {
                    Button {
                        withAnimation(.spring(response: 0.30, dampingFraction: 0.78)) {
                            showQueueHistory = false
                        }
                    } label: {
                        Text(L("Playing Next", "接下來播放"))
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(!showQueueHistory ? Color.black.opacity(0.88) : Color.white.opacity(0.76))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 5)
                            .background {
                                if !showQueueHistory {
                                    Capsule(style: .continuous)
                                        .fill(Color.white.opacity(0.92))
                                        .matchedGeometryEffect(id: "queueTabPill", in: queueTabNamespace)
                                }
                            }
                    }
                    .buttonStyle(LiqoriaPressButtonStyle(pressedScale: 0.94, hoverScale: 1.02))

                    Button {
                        withAnimation(.spring(response: 0.30, dampingFraction: 0.78)) {
                            showQueueHistory = true
                        }
                    } label: {
                        Text(L("History", "播放記錄"))
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(showQueueHistory ? Color.black.opacity(0.88) : Color.white.opacity(0.76))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 5)
                            .background {
                                if showQueueHistory {
                                    Capsule(style: .continuous)
                                        .fill(Color.white.opacity(0.92))
                                        .matchedGeometryEffect(id: "queueTabPill", in: queueTabNamespace)
                                }
                            }
                    }
                    .buttonStyle(LiqoriaPressButtonStyle(pressedScale: 0.94, hoverScale: 1.02))
                    Spacer()
                }
                .padding(3)
                .background(Capsule(style: .continuous).fill(Color.white.opacity(0.10)))

                let activeItems = showQueueHistory ? manager.recentlyPlayed : manager.queue
                if activeItems.isEmpty {
                    VStack(spacing: 6) {
                        if !showQueueHistory && manager.isQueueLoading {
                            ProgressView()
                                .controlSize(.small)
                                .tint(.white.opacity(0.8))
                            Text(L("Loading Playing Next…", "正在載入接下來播放…"))
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Color.white.opacity(0.68))
                        } else {
                            Image(systemName: showQueueHistory ? "clock.arrow.circlepath" : "list.bullet")
                                .font(.system(size: 20, weight: .medium))
                                .foregroundStyle(Color.white.opacity(0.45))
                            Text(
                                showQueueHistory
                                    ? L("No listening history yet", "尚無播放記錄")
                                    : L("Queue is empty", "待播清單為空")
                            )
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(0.68))
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .transition(.opacity)
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        LazyVStack(spacing: 6) {
                            ForEach(activeItems) { item in
                                HStack(spacing: 10) {
                                    Button {
                                        manager.playQueueOrHistoryItem(item)
                                    } label: {
                                        HStack(spacing: 10) {
                                            queueRowArtwork(item: item)
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(item.title)
                                                    .font(.system(size: 12.5, weight: .semibold))
                                                    .foregroundStyle(Color.white)
                                                    .lineLimit(1)
                                                Text(item.artist)
                                                    .font(.system(size: 11, weight: .medium))
                                                    .foregroundStyle(Color.white.opacity(0.68))
                                                    .lineLimit(1)
                                            }
                                            .frame(maxWidth: .infinity, alignment: .leading)

                                            if item.duration > 0 {
                                                Text(MusicTimeFormatter.format(item.duration))
                                                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                                    .foregroundStyle(Color.white.opacity(0.52))
                                            }
                                        }
                                        .padding(.vertical, 5)
                                        .padding(.horizontal, 6)
                                        .background(
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .fill(Color.white.opacity(0.06))
                                        )
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(LiqoriaPressButtonStyle(pressedScale: 0.97, hoverScale: 1.015))

                                    if !showQueueHistory {
                                        Button {
                                            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                                                manager.removeFromQueue(id: item.id)
                                            }
                                        } label: {
                                            Image(systemName: "xmark.circle.fill")
                                                .font(.system(size: 14))
                                                .foregroundStyle(Color.white.opacity(0.55))
                                        }
                                        .buttonStyle(LiqoriaPressButtonStyle(pressedScale: 0.88, hoverScale: 1.08))
                                    }
                                }
                                .contextMenu {
                                    if !showQueueHistory {
                                        Button(L("Play Now", "立即播放")) {
                                            manager.playQueueOrHistoryItem(item)
                                        }
                                        Button(L("Move Up", "上移")) {
                                            manager.moveQueueItem(id: item.id, by: -1)
                                        }
                                        Button(L("Move Down", "下移")) {
                                            manager.moveQueueItem(id: item.id, by: 1)
                                        }
                                        Divider()
                                        Button(L("Remove from Queue", "從待播清單移除"), role: .destructive) {
                                            manager.removeFromQueue(id: item.id)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            MusicScrubberBar(
                visuals: manager.visuals,
                duration: manager.track.duration,
                accent: .white.opacity(0.92),
                trackBackground: .white.opacity(0.20),
                showTimestamps: true,
                timestampColor: .white.opacity(0.68),
                showRemainingTime: true
            ) { seconds in
                manager.seek(to: seconds)
            }

            HStack(spacing: 28) {
                Button { manager.previousTrack() } label: {
                    Image(systemName: "backward.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.92))
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(LiqoriaPressButtonStyle())

                Button { manager.playPause() } label: {
                    Image(systemName: manager.track.playbackState.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(Color.white)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 36, height: 32)
                }
                .buttonStyle(LiqoriaPressButtonStyle())

                Button { manager.nextTrack() } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.92))
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(LiqoriaPressButtonStyle())
            }
            .padding(.vertical, 2)

            HStack {
                Button {
                    toggleDrawer(.lyrics)
                } label: {
                    Image(systemName: "quote.bubble")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.88))
                        .frame(width: 32, height: 28)
                }
                .buttonStyle(LiqoriaPressButtonStyle())
                .help(L("Synced Lyrics", "同步歌詞"))

                Spacer()

                Button {
                    toggleDrawer(.audioOutput)
                } label: {
                    Image(systemName: "laptopcomputer")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.88))
                        .frame(width: 32, height: 28)
                }
                .buttonStyle(LiqoriaPressButtonStyle())
                .help(L("Audio Output", "音訊輸出"))

                Spacer()

                Button {
                    toggleDrawer(.queue)
                } label: {
                    Image(systemName: "list.bullet")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(Color.black.opacity(0.86))
                        .frame(width: 32, height: 28)
                        .background(
                            Capsule(style: .continuous)
                                .fill(Color.white.opacity(0.92))
                        )
                }
                .buttonStyle(LiqoriaPressButtonStyle())
                .help(L("Close Queue", "關閉待播清單"))
            }
            .frame(height: 32)
            .padding(.horizontal, 12)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    @ViewBuilder
    private func queueRowArtwork(item: MusicQueueItem) -> some View {
        Group {
            if let urlStr = item.artworkURL, let url = URL(string: urlStr) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let img):
                        img.resizable().aspectRatio(contentMode: .fill)
                    default:
                        ZStack {
                            Color.white.opacity(0.14)
                            Image(systemName: item.sourceApp.symbolName)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Color.white.opacity(0.86))
                        }
                    }
                }
            } else {
                ZStack {
                    Color.white.opacity(0.14)
                    Image(systemName: item.sourceApp.symbolName)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.86))
                }
            }
        }
        .frame(width: 36, height: 36)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.6)
        )
    }

    @ViewBuilder
    private func queueModePill(symbol: String, isActive: Bool, helpText: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(isActive ? Color.black.opacity(0.88) : Color.white.opacity(0.84))
                .frame(maxWidth: .infinity)
                .frame(height: 28)
                .background(
                    Capsule(style: .continuous)
                        .fill(isActive ? Color.white.opacity(0.92) : Color.white.opacity(0.14))
                )
        }
        .buttonStyle(LiqoriaPressButtonStyle())
        .help(helpText)
    }

    private var audioOutputCardBody: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                MusicArtworkThumbnail(
                    image: manager.artworkImage,
                    sourceApp: manager.track.sourceApp,
                    accent: accentColor,
                    size: 262,
                    cornerRadius: 20,
                    glowStrength: 0.22,
                    showSourceBadge: false,
                    isPlaying: manager.track.playbackState.isPlaying
                )
                .blur(radius: 18)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .opacity(0.65)

                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        Color.clear
                            .frame(width: 40, height: 40)
                            .matchedGeometryEffect(
                                id: "floatingHeroArtwork",
                                in: artworkHeroNamespace,
                                properties: .frame,
                                isSource: cardVisualState == .audioOutput
                            )
                        Color.clear
                            .frame(maxWidth: .infinity)
                            .frame(height: 36)
                            .matchedGeometryEffect(
                                id: "floatingTrackInfo",
                                in: artworkHeroNamespace,
                                properties: .frame,
                                isSource: cardVisualState == .audioOutput
                            )
                    }

                    Divider().opacity(0.16)

                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 6) {
                            let devices = manager.audioOutputDevices
                            if devices.isEmpty {
                                Text(L("No output devices detected", "未偵測到音訊輸出裝置"))
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(secondaryText)
                                    .frame(maxWidth: .infinity, alignment: .center)
                                    .padding(.vertical, 24)
                            } else {
                                ForEach(devices) { device in
                                    Button {
                                        withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
                                            manager.selectAudioOutputDevice(device.id)
                                        }
                                    } label: {
                                        HStack(spacing: 10) {
                                            Image(systemName: device.symbolName)
                                                .font(.system(size: 13, weight: .semibold))
                                                .foregroundStyle(device.isDefault ? Color.white : primaryText)
                                                .frame(width: 20)
                                            Text(device.name)
                                                .font(.system(size: 12.5, weight: .semibold))
                                                .foregroundStyle(device.isDefault ? Color.white : primaryText)
                                                .lineLimit(1)
                                            Spacer()
                                            if device.isDefault {
                                                Image(systemName: "checkmark")
                                                    .font(.system(size: 11.5, weight: .bold))
                                                    .foregroundStyle(Color.white)
                                            }
                                        }
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 9)
                                        .background(
                                            Capsule(style: .continuous)
                                                .fill(device.isDefault ? Color.black.opacity(0.62) : primaryText.opacity(0.08))
                                        )
                                    }
                                    .buttonStyle(LiqoriaPressButtonStyle(pressedScale: 0.97))
                                }
                            }
                        }
                    }
                    .frame(maxHeight: .infinity)
                }
                .padding(14)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(.ultraThinMaterial)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(Color.white.opacity(isDarkSurface ? 0.24 : 0.62), lineWidth: 0.85)
                )
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .padding(.bottom, 12)

            HStack {
                Button {
                    toggleDrawer(.lyrics)
                } label: {
                    Image(systemName: "quote.bubble")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(iconTint)
                        .frame(width: 32, height: 28)
                }
                .buttonStyle(LiqoriaPressButtonStyle())
                .help(L("Synced Lyrics", "同步歌詞"))

                Spacer()

                Button {
                    withAnimation(cardAnimation) {
                        manager.isAudioOutputDrawerOpen = false
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(primaryText)
                        .frame(width: 32, height: 28)
                        .background(
                            Capsule(style: .continuous)
                                .fill(primaryText.opacity(0.12))
                        )
                }
                .buttonStyle(LiqoriaPressButtonStyle())
                .help(L("Close Audio Output", "關閉音訊輸出"))

                Spacer()

                Button {
                    if manager.settings.floatingLayout != .expanded {
                        manager.setFloatingLayout(.expanded)
                    }
                    toggleDrawer(.queue)
                } label: {
                    Image(systemName: "list.bullet")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(iconTint)
                        .frame(width: 32, height: 28)
                }
                .buttonStyle(LiqoriaPressButtonStyle())
                .help(L("Up Next Queue", "待播清單"))
            }
            .frame(height: 32)
            .padding(.horizontal, 12)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear {
            manager.refreshAudioOutputDevices()
        }
    }

    private var expandedCardBody: some View {
        VStack(spacing: 12) {
            VStack(spacing: 10) {
                Color.clear
                    .frame(width: 262, height: 262)
                    .matchedGeometryEffect(
                        id: "floatingHeroArtwork",
                        in: artworkHeroNamespace,
                        properties: .frame,
                        isSource: cardVisualState == .expanded
                    )

                HStack(spacing: 10) {
                    Color.clear
                        .frame(maxWidth: .infinity)
                        .frame(height: 38)
                        .matchedGeometryEffect(
                            id: "floatingTrackInfo",
                            in: artworkHeroNamespace,
                            properties: .frame,
                            isSource: cardVisualState == .expanded
                        )

                    Button {
                        manager.toggleLike()
                    } label: {
                        Image(systemName: manager.track.isLiked ? "heart.fill" : "heart")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(manager.track.isLiked ? Color.pink : iconTint)
                            .contentTransition(.symbolEffect(.replace))
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(primaryText.opacity(0.09)))
                    }
                    .buttonStyle(LiqoriaPressButtonStyle())
                    .help(L("Like Track", "喜愛曲目"))

                    cardMoreOptionsMenu(isOnDarkGlass: false)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

            MusicScrubberBar(
                visuals: manager.visuals,
                duration: manager.track.duration,
                accent: isDarkSurface ? .white.opacity(0.90) : Color(white: 0.28),
                trackBackground: primaryText.opacity(0.14),
                showTimestamps: true,
                timestampColor: secondaryText,
                showRemainingTime: true
            ) { seconds in
                manager.seek(to: seconds)
            }

            HStack(spacing: 28) {
                Button { manager.previousTrack() } label: {
                    Image(systemName: "backward.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(iconTint)
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(LiqoriaPressButtonStyle())

                Button { manager.playPause() } label: {
                    Image(systemName: manager.track.playbackState.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(primaryText)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 36, height: 32)
                }
                .buttonStyle(LiqoriaPressButtonStyle())

                Button { manager.nextTrack() } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(iconTint)
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(LiqoriaPressButtonStyle())
            }
            .padding(.vertical, 2)

            HStack {
                Button {
                    toggleDrawer(.lyrics)
                } label: {
                    Image(systemName: manager.isLyricsDrawerOpen ? "quote.bubble.fill" : "quote.bubble")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(iconTint)
                        .frame(width: 32, height: 28)
                }
                .buttonStyle(LiqoriaPressButtonStyle())
                .help(L("Synced Lyrics", "同步歌詞"))

                Spacer()

                Button {
                    toggleDrawer(.audioOutput)
                } label: {
                    Image(systemName: "laptopcomputer")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(iconTint)
                        .frame(width: 32, height: 28)
                }
                .buttonStyle(LiqoriaPressButtonStyle())
                .help(L("Audio Output", "音訊輸出"))

                Spacer()

                Button {
                    toggleDrawer(.queue)
                } label: {
                    Image(systemName: "list.bullet")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(iconTint)
                        .frame(width: 32, height: 28)
                }
                .buttonStyle(LiqoriaPressButtonStyle())
                .help(L("Up Next Queue", "待播清單"))
            }
            .frame(height: 32)
            .padding(.horizontal, 12)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private enum DrawerKind {
        case sources, lyrics, queue, audioOutput, search
    }

    private func toggleDrawer(_ kind: DrawerKind) {
        withAnimation(cardAnimation) {
            switch kind {
            case .sources:
                let next = !manager.isSourcesDrawerOpen
                manager.isSourcesDrawerOpen = next
                if next {
                    manager.isLyricsDrawerOpen = false
                    manager.isQueueDrawerOpen = false
                    manager.isAudioOutputDrawerOpen = false
                    manager.isSearchDrawerOpen = false
                }
            case .lyrics:
                let next = !manager.isLyricsDrawerOpen
                manager.isLyricsDrawerOpen = next
                if next {
                    manager.isSourcesDrawerOpen = false
                    manager.isQueueDrawerOpen = false
                    manager.isAudioOutputDrawerOpen = false
                    manager.isSearchDrawerOpen = false
                }
            case .queue:
                let next = !manager.isQueueDrawerOpen
                manager.isQueueDrawerOpen = next
                if next {
                    manager.isSourcesDrawerOpen = false
                    manager.isLyricsDrawerOpen = false
                    manager.isAudioOutputDrawerOpen = false
                    manager.isSearchDrawerOpen = false
                }
            case .audioOutput:
                let next = !manager.isAudioOutputDrawerOpen
                manager.isAudioOutputDrawerOpen = next
                if next {
                    manager.isSourcesDrawerOpen = false
                    manager.isLyricsDrawerOpen = false
                    manager.isQueueDrawerOpen = false
                    manager.isSearchDrawerOpen = false
                }
            case .search:
                let next = !manager.isSearchDrawerOpen
                manager.isSearchDrawerOpen = next
                if next {
                    manager.isSourcesDrawerOpen = false
                    manager.isLyricsDrawerOpen = false
                    manager.isQueueDrawerOpen = false
                    manager.isAudioOutputDrawerOpen = false
                }
            }
        }
    }

    @ViewBuilder
    private var activeDrawerSection: some View {
        if manager.isSourcesDrawerOpen {
            Divider().opacity(0.18)
            FloatingSourcesDrawer(
                manager: manager,
                accentColor: accentColor,
                primaryText: primaryText,
                secondaryText: secondaryText,
                iconTint: iconTint
            )
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(height: 142)
        } else if manager.isQueueDrawerOpen {
            Divider().opacity(0.18)
            FloatingQueueDrawer(
                manager: manager,
                accentColor: accentColor,
                primaryText: primaryText,
                secondaryText: secondaryText
            )
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(height: MusicPlayerWindowCoordinator.floatingDrawerHeight - 4)
        } else if manager.isSearchDrawerOpen {
            Divider().opacity(0.18)
            FloatingSearchDrawer(
                manager: manager,
                accentColor: accentColor,
                primaryText: primaryText,
                secondaryText: secondaryText
            )
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(height: MusicPlayerWindowCoordinator.floatingDrawerHeight - 4)
        }
    }
}

private struct FloatingSourcesDrawer: View {
    @Bindable var manager: MusicPlayerManager
    let accentColor: Color
    let primaryText: Color
    let secondaryText: Color
    let iconTint: Color

    private var displayedSources: [MusicSourceStatus] {
        if !manager.availableSources.isEmpty {
            return manager.availableSources
        }
        return [
            MusicSourceStatus(
                sourceApp: manager.track.hasTrack ? manager.track.sourceApp : .spotify,
                title: manager.track.title,
                artist: manager.track.artist,
                isPlaying: manager.track.playbackState.isPlaying,
                artworkURL: manager.track.artworkURL
            ),
            MusicSourceStatus(sourceApp: manager.track.sourceApp == .appleMusic ? .spotify : .appleMusic)
        ]
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 8) {
                ForEach(displayedSources) { source in
                    let isCurrent = source.sourceApp == manager.activeSourceApp && (manager.track.hasTrack || source.isPlaying)
                    HStack(spacing: 10) {
                        MusicArtworkThumbnail(
                            image: isCurrent ? manager.artworkImage : nil,
                            sourceApp: source.sourceApp,
                            accent: Color(red: source.sourceApp.accentRGB.0, green: source.sourceApp.accentRGB.1, blue: source.sourceApp.accentRGB.2),
                            size: 36,
                            cornerRadius: 8,
                            glowStrength: 0.2,
                            showSourceBadge: true
                        )

                        VStack(alignment: .leading, spacing: 1.5) {
                            Text(source.hasTrack ? source.title : L("Not Playing", "未在播放"))
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(primaryText)
                                .lineLimit(1)
                            Text(source.hasTrack ? (source.artist.isEmpty ? source.sourceApp.displayName : source.artist) : source.sourceApp.displayName)
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(secondaryText)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        HStack(spacing: 10) {
                            Button {
                                manager.sendCommand(.openSourceApp(source.sourceApp), to: source.sourceApp)
                            } label: {
                                Image(systemName: "music.note.list")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(secondaryText)
                            }
                            .buttonStyle(.plain)
                            .help(source.sourceApp.displayName)

                            Button {
                                manager.toggleSourcePlayback(source)
                            } label: {
                                Image(systemName: source.isPlaying ? "pause.fill" : "play.fill")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(primaryText)
                            }
                            .buttonStyle(.plain)

                            Button {
                                manager.sendCommand(.nextTrack, to: source.sourceApp)
                            } label: {
                                Image(systemName: "forward.fill")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(iconTint)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 5)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(primaryText.opacity(isCurrent ? 0.06 : 0.03))
                    )
                }
            }
        }
    }
}

private struct SyncedLyricsContentView: View {
    @Bindable var manager: MusicPlayerManager
    let accentColor: Color
    let primaryText: Color
    let secondaryText: Color
    var largeTypography: Bool = false
    var fontScale: Double = 1.0

    @State private var isHoveringLyrics = false

    var body: some View {
        let scale = min(max(fontScale.isFinite ? fontScale : 1.0, 0.75), 1.50)
        switch manager.lyricsState {
        case .synced(let lines):
            let activeIdx = manager.activeLyricIndex
            ZStack(alignment: .bottomTrailing) {
                ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: (largeTypography ? 20 : 10) * scale) {
                        if activeIdx == nil && !lines.isEmpty {
                            HStack(spacing: 6) {
                                ForEach(0..<3, id: \.self) { dot in
                                    Circle()
                                        .fill(primaryText.opacity(0.62))
                                        .frame(width: largeTypography ? 9 : 6, height: largeTypography ? 9 : 6)
                                        .scaleEffect(manager.track.playbackState.isPlaying ? 1.0 : 0.75)
                                        .animation(
                                            .easeInOut(duration: 0.7).repeatForever(autoreverses: true).delay(Double(dot) * 0.16),
                                            value: manager.track.playbackState.isPlaying
                                        )
                                }
                            }
                            .padding(.vertical, 6)
                            .id(-1)
                        }

                        ForEach(Array(lines.enumerated()), id: \.element.id) { idx, line in
                            let isActive = (idx == activeIdx)
                            let distance = activeIdx.map { abs(idx - $0) } ?? (idx + 1)
                            let isPast = activeIdx.map { idx < $0 } ?? false
                            let opacity: Double = isActive ? 1.0 : (isPast ? 0.24 : max(0.30, 0.54 - Double(min(distance, 4)) * 0.06))
                            let blurRadius: CGFloat = isActive ? 0 : (distance == 1 ? 0.7 : min(2.2, 0.7 + CGFloat(distance - 1) * 0.45))
                            let baseSize: CGFloat = largeTypography ? (isActive ? 25.5 : 22.5) : (isActive ? 15.0 : 13.0)

                            Button {
                                manager.performHaptic(.generic)
                                manager.seek(to: line.time)
                            } label: {
                                Text(line.text)
                                    .font(.system(size: baseSize * scale, weight: isActive ? .bold : .semibold))
                                    .tracking(largeTypography ? -0.35 : -0.15)
                                    .foregroundStyle(isActive ? primaryText : secondaryText)
                                    .opacity(opacity)
                                    .blur(radius: blurRadius)
                                    .shadow(color: isActive && largeTypography ? Color.white.opacity(0.18) : .clear, radius: 10)
                                    .multilineTextAlignment(.leading)
                                    .lineSpacing(largeTypography ? 4 : 1.5)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .scaleEffect(isActive ? 1.02 : 0.96, anchor: .leading)
                                    .padding(.vertical, largeTypography ? 2 : 1)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(LiqoriaPressButtonStyle(pressedScale: 0.98, hoverScale: 1.015))
                            .animation(.spring(response: 0.44, dampingFraction: 0.82), value: activeIdx)
                            .id(idx)
                        }
                    }
                    .padding(.vertical, largeTypography ? 56 : 14)
                    .padding(.horizontal, 6)
                }
                .mask(
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0.0),
                            .init(color: .black, location: 0.12),
                            .init(color: .black, location: 0.86),
                            .init(color: .clear, location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .onChange(of: activeIdx) { _, newIndex in
                    guard let newIndex else { return }
                    withAnimation(.spring(response: 0.48, dampingFraction: 0.86)) {
                        proxy.scrollTo(newIndex, anchor: UnitPoint(x: 0.5, y: 0.34))
                    }
                }
                .onAppear {
                    if let activeIdx {
                        proxy.scrollTo(activeIdx, anchor: UnitPoint(x: 0.5, y: 0.36))
                    }
                }
                }
                if isHoveringLyrics || abs(manager.currentLyricsOffset) >= 0.01 {
                    HStack(spacing: 4) {
                        Button {
                            manager.performHaptic(.alignment)
                            manager.adjustLyricsOffset(by: -0.25)
                        } label: {
                            Image(systemName: "minus")
                                .font(.system(size: 9.5, weight: .bold))
                                .frame(width: 20, height: 20)
                        }
                        .buttonStyle(LiqoriaPressButtonStyle(pressedScale: 0.90))
                        .help(L("Delay Lyrics (-0.25s)", "歌詞延後 (-0.25s)"))

                        Button {
                            manager.performHaptic(.alignment)
                            manager.resetLyricsOffset()
                        } label: {
                            let off = manager.currentLyricsOffset
                            Text(abs(off) < 0.01 ? L("Sync", "同步") : String(format: "%+.2fs", off))
                                .font(.system(size: 10, weight: .semibold).monospacedDigit())
                                .padding(.horizontal, 4)
                        }
                        .buttonStyle(.plain)
                        .help(L("Reset Lyrics Sync Offset", "重設歌詞時間微調"))

                        Button {
                            manager.performHaptic(.alignment)
                            manager.adjustLyricsOffset(by: 0.25)
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 9.5, weight: .bold))
                                .frame(width: 20, height: 20)
                        }
                        .buttonStyle(LiqoriaPressButtonStyle(pressedScale: 0.90))
                        .help(L("Advance Lyrics (+0.25s)", "歌詞提前 (+0.25s)"))
                    }
                    .foregroundStyle(primaryText.opacity(0.88))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(
                        Capsule(style: .continuous)
                            .fill(.ultraThinMaterial)
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(Color.white.opacity(0.20), lineWidth: 0.7)
                    )
                    .padding(6)
                    .transition(.opacity)
                }
            }
            .onHover { hovering in
                withAnimation(.easeOut(duration: 0.18)) {
                    isHoveringLyrics = hovering
                }
            }
        case .plain(let text):
            ScrollView(.vertical, showsIndicators: false) {
                Text(text)
                    .font(.system(size: (largeTypography ? 14 : 12) * scale, weight: .medium))
                    .foregroundStyle(primaryText.opacity(0.82))
                    .lineSpacing(4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 12)
                    .padding(.horizontal, 4)
            }
            .mask(
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.0),
                        .init(color: .black, location: 0.08),
                        .init(color: .black, location: 0.90),
                        .init(color: .clear, location: 1.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
        case .loading:
            VStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(L("Fetching synced lyrics...", "正在搜尋同步歌詞…"))
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(secondaryText)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .idle, .unavailable:
            VStack(spacing: 8) {
                Image(systemName: "quote.bubble")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(secondaryText.opacity(0.85))
                Text(manager.track.hasTrack ? L("No synced lyrics found", "找不到同步歌詞") : L("Play a track to see lyrics", "播放音樂後即可顯示同步歌詞"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(secondaryText)
                if manager.track.hasTrack {
                    Button {
                        manager.refreshLyrics(force: true)
                    } label: {
                        Label(L("Retry", "重新搜尋"), systemImage: "arrow.clockwise")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(primaryText)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(primaryText.opacity(0.12)))
                    }
                    .buttonStyle(LiqoriaPressButtonStyle())
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private struct FloatingLyricsDrawer: View {
    @Bindable var manager: MusicPlayerManager
    let accentColor: Color
    let primaryText: Color
    let secondaryText: Color

    var body: some View {
        VStack(spacing: 4) {
            HStack {
                Text(L("Synced Lyrics", "同步歌詞"))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(secondaryText)
                Spacer()
                Button {
                    manager.refreshLyrics(force: true)
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(secondaryText)
                }
                .buttonStyle(.plain)
                .help(L("Reload Lyrics", "重新載入歌詞"))
            }
            .padding(.horizontal, 4)

            SyncedLyricsContentView(
                manager: manager,
                accentColor: accentColor,
                primaryText: primaryText,
                secondaryText: secondaryText,
                largeTypography: false
            )
        }
    }
}

private struct FloatingQueueDrawer: View {
    @Bindable var manager: MusicPlayerManager
    let accentColor: Color
    let primaryText: Color
    let secondaryText: Color
    @State private var showHistory = false
    @Namespace private var compactQueueTabNS

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.80)) {
                        showHistory = false
                    }
                } label: {
                    Text(L("Playing Next", "接下來播放"))
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(!showHistory ? primaryText : secondaryText)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3.5)
                        .background {
                            if !showHistory {
                                Capsule(style: .continuous)
                                    .fill(primaryText.opacity(0.14))
                                    .matchedGeometryEffect(id: "compactQueuePill", in: compactQueueTabNS)
                            }
                        }
                }
                .buttonStyle(LiqoriaPressButtonStyle(pressedScale: 0.94, hoverScale: 1.02))

                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.80)) {
                        showHistory = true
                    }
                } label: {
                    Text(L("History", "播放記錄"))
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(showHistory ? primaryText : secondaryText)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3.5)
                        .background {
                            if showHistory {
                                Capsule(style: .continuous)
                                    .fill(primaryText.opacity(0.14))
                                    .matchedGeometryEffect(id: "compactQueuePill", in: compactQueueTabNS)
                            }
                        }
                }
                .buttonStyle(LiqoriaPressButtonStyle(pressedScale: 0.94, hoverScale: 1.02))
                Spacer()
            }
            .padding(2)
            .background(Capsule(style: .continuous).fill(primaryText.opacity(0.06)))

            let activeItems = showHistory ? manager.recentlyPlayed : manager.queue
            if activeItems.isEmpty {
                VStack(spacing: 4) {
                    if !showHistory && manager.isQueueLoading {
                        ProgressView()
                            .controlSize(.small)
                        Text(L("Loading Playing Next…", "正在載入接下來播放…"))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(secondaryText)
                    } else {
                        Image(systemName: showHistory ? "clock.arrow.circlepath" : "list.bullet")
                            .font(.system(size: 15))
                            .foregroundStyle(secondaryText)
                        Text(showHistory ? L("No listening history yet", "尚無播放記錄") : L("Queue is empty", "待播清單為空"))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(secondaryText)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 5) {
                        ForEach(activeItems) { item in
                            HStack(spacing: 8) {
                                Button {
                                    manager.playQueueOrHistoryItem(item)
                                } label: {
                                    HStack(spacing: 8) {
                                        Group {
                                            if let urlStr = item.artworkURL, let url = URL(string: urlStr) {
                                                AsyncImage(url: url) { phase in
                                                    switch phase {
                                                    case .success(let image):
                                                        image.resizable().aspectRatio(contentMode: .fill)
                                                    default:
                                                        ZStack {
                                                            primaryText.opacity(0.08)
                                                            Image(systemName: item.sourceApp.symbolName)
                                                                .font(.system(size: 10.5))
                                                                .foregroundStyle(accentColor)
                                                        }
                                                    }
                                                }
                                            } else {
                                                ZStack {
                                                    primaryText.opacity(0.08)
                                                    Image(systemName: item.sourceApp.symbolName)
                                                        .font(.system(size: 10.5))
                                                        .foregroundStyle(accentColor)
                                                }
                                            }
                                        }
                                        .frame(width: 26, height: 26)
                                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(item.title)
                                                .font(.system(size: 11.5, weight: .semibold))
                                                .foregroundStyle(primaryText)
                                                .lineLimit(1)
                                            Text(item.artist)
                                                .font(.system(size: 10))
                                                .foregroundStyle(secondaryText)
                                                .lineLimit(1)
                                        }
                                        .frame(maxWidth: .infinity, alignment: .leading)

                                        if item.duration > 0 {
                                            Text(MusicTimeFormatter.format(item.duration))
                                                .font(.system(size: 9.5, design: .monospaced))
                                                .foregroundStyle(secondaryText)
                                        }
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(LiqoriaPressButtonStyle(pressedScale: 0.97, hoverScale: 1.015))

                                if !showHistory {
                                    Button {
                                        withAnimation(.spring(response: 0.26, dampingFraction: 0.82)) {
                                            manager.removeFromQueue(id: item.id)
                                        }
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.system(size: 12.5))
                                            .foregroundStyle(secondaryText)
                                    }
                                    .buttonStyle(LiqoriaPressButtonStyle(pressedScale: 0.88, hoverScale: 1.08))
                                }
                            }
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4.5)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(primaryText.opacity(0.06))
                            )
                            .contextMenu {
                                if !showHistory {
                                    Button(L("Play Now", "立即播放")) {
                                        manager.playQueueOrHistoryItem(item)
                                    }
                                    Button(L("Move Up", "上移")) {
                                        manager.moveQueueItem(id: item.id, by: -1)
                                    }
                                    Button(L("Move Down", "下移")) {
                                        manager.moveQueueItem(id: item.id, by: 1)
                                    }
                                    Divider()
                                    Button(L("Remove from Queue", "從待播清單移除"), role: .destructive) {
                                        manager.removeFromQueue(id: item.id)
                                    }
                                }
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }
}

private struct FloatingSearchDrawer: View {
    @Bindable var manager: MusicPlayerManager
    let accentColor: Color
    let primaryText: Color
    let secondaryText: Color
    @FocusState private var isSearchFocused: Bool
    @State private var searchDebounceTask: Task<Void, Never>?

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11.5))
                    .foregroundStyle(secondaryText)
                TextField(L("Search tracks, artists...", "搜尋曲目、歌手…"), text: $manager.searchQuery)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(primaryText)
                    .focused($isSearchFocused)
                    .onSubmit {
                        searchDebounceTask?.cancel()
                        manager.performSearch()
                    }
                if manager.isSearching {
                    ProgressView().controlSize(.mini)
                } else if !manager.searchQuery.isEmpty {
                    Button {
                        searchDebounceTask?.cancel()
                        manager.performSearch("")
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(secondaryText.opacity(0.85))
                    }
                    .buttonStyle(.plain)

                    Button {
                        searchDebounceTask?.cancel()
                        manager.performSearch()
                    } label: {
                        Text(L("Go", "搜尋"))
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(accentColor))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(primaryText.opacity(0.09))
            )
            .onTapGesture {
                MusicPlayerWindowCoordinator.shared.activateFloatingPanelForInput()
                isSearchFocused = true
            }

            if manager.searchResults.isEmpty {
                Spacer()
                Text(
                    manager.searchQuery.isEmpty
                        ? L("Search songs, artists, or albums", "搜尋歌曲、歌手或專輯")
                        : (manager.isSearching ? L("Searching...", "搜尋中…") : L("No matching tracks found", "找不到符合的曲目"))
                )
                .font(.system(size: 11))
                .foregroundStyle(secondaryText)
                Spacer()
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 5) {
                        ForEach(manager.searchResults) { result in
                            HStack(spacing: 8) {
                                Button {
                                    manager.playSearchResult(result)
                                } label: {
                                    HStack(spacing: 8) {
                                        searchArtworkView(for: result)
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(result.title)
                                                .font(.system(size: 11.5, weight: .semibold))
                                                .foregroundStyle(primaryText)
                                                .lineLimit(1)
                                            Text(result.artist)
                                                .font(.system(size: 10.5))
                                                .foregroundStyle(secondaryText)
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                        if result.duration > 0 {
                                            Text(MusicTimeFormatter.format(result.duration))
                                                .font(.system(size: 10, design: .monospaced))
                                                .foregroundStyle(secondaryText)
                                        }
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                Button {
                                    manager.enqueue(
                                        MusicQueueItem(
                                            title: result.title,
                                            artist: result.artist,
                                            album: result.album,
                                            duration: result.duration,
                                            sourceApp: result.sourceApp,
                                            artworkURL: result.artworkURL,
                                            persistentID: result.persistentID
                                        )
                                    )
                                } label: {
                                    Image(systemName: "text.badge.plus")
                                        .font(.system(size: 11))
                                        .foregroundStyle(secondaryText)
                                }
                                .buttonStyle(.plain)
                                .help(L("Add to Queue", "加入待播清單"))
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(primaryText.opacity(0.06))
                            )
                        }
                    }
                }
            }
        }
        .onAppear {
            MusicPlayerWindowCoordinator.shared.activateFloatingPanelForInput()
            DispatchQueue.main.async {
                isSearchFocused = true
            }
        }
        .onDisappear {
            searchDebounceTask?.cancel()
        }
        .onChange(of: manager.searchQuery) { _, newValue in
            searchDebounceTask?.cancel()
            let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                manager.performSearch("")
                return
            }
            searchDebounceTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(320))
                guard !Task.isCancelled else { return }
                manager.performSearch(trimmed)
            }
        }
    }

    @ViewBuilder
    private func searchArtworkView(for result: MusicSearchResult) -> some View {
        if let raw = result.artworkURL, let url = URL(string: raw) {
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let img):
                    img.resizable().aspectRatio(contentMode: .fill)
                default:
                    Image(systemName: "music.note")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(accentColor)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(primaryText.opacity(0.08))
                }
            }
            .frame(width: 26, height: 26)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        } else {
            Image(systemName: "play.circle.fill")
                .font(.system(size: 16))
                .foregroundStyle(accentColor)
                .frame(width: 26, height: 26)
        }
    }
}

// MARK: - 6. Full-Screen Lock Screen Music Player

public struct LockScreenMusicPlayerView: View {
    @Bindable public var manager: MusicPlayerManager
    public let isPreview: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showQueueHistory: Bool = false
    @State private var ambientPulse: Bool = false
    @State private var isArtworkHovered: Bool = false
    @Namespace private var lockQueueTabNamespace

    public init(manager: MusicPlayerManager, isPreview: Bool = false) {
        self.manager = manager
        self.isPreview = isPreview
    }

    private var accentColor: Color {
        let rgb = manager.accentColorRGB
        return Color(red: rgb.0, green: rgb.1, blue: rgb.2)
    }

    private var lockScreenBands: [Double] {
        let bands = manager.waveformBands
        guard bands.count >= 6 else { return bands }
        return [bands[2], bands[5], bands[8], bands[11], bands[13], bands[15]]
    }

    public var body: some View {
        GeometryReader { geo in
            let isSplitMode = manager.lockScreenDisplayMode.isSplitMode
            let isNarrowSplit = isSplitMode && geo.size.width < 820
            let baseArtSize = min(330, max(160, min(geo.size.width * 0.25, geo.size.height * 0.37)))
            let splitArtSize: CGFloat = isNarrowSplit ? max(150, min(baseArtSize, geo.size.width * 0.28)) : max(240, baseArtSize)
            let splitSpacing: CGFloat = isNarrowSplit ? 20 : min(72, geo.size.width * 0.055)
            let splitHorizontalPadding: CGFloat = isNarrowSplit ? 22 : max(44, geo.size.width * 0.06)
            let splitPanelMaxWidth: CGFloat = isNarrowSplit
                ? max(220, geo.size.width - splitArtSize - splitSpacing - splitHorizontalPadding * 2)
                : 520
            let isCompactWindow = !isPreview && geo.size.height <= MusicPlayerWindowCoordinator.lockScreenCompactSize.height + 24
            let topSafeInset = max(geo.safeAreaInsets.top, Self.topSafeAreaInset(for: geo.size))
            let compactClockTopPadding = max(48, topSafeInset + 14)

            ZStack {
                if manager.lockScreenDisplayMode == .collapsed {
                    if isPreview {
                        previewWallpaperBackdrop(size: geo.size)
                            .transition(.opacity)
                    }
                } else if !isCompactWindow {
                    lockScreenBackdrop(size: geo.size, isSplitMode: isSplitMode)
                        .transition(.opacity)
                }

                if isCompactWindow {
                    compactNotificationBar(showThumbnail: true, showInlineModeButtons: false)
                        .padding(.bottom, MusicPlayerWindowCoordinator.lockScreenCompactShadowInset)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                        .transition(.opacity)
                } else {
                    VStack(spacing: 0) {
                        if isSplitMode {
                            if manager.settings.lockScreenShowClock {
                                lockScreenCompactClockHeader(pillBackdrop: false)
                                    .padding(.top, compactClockTopPadding)
                                    .transition(.opacity)
                            } else {
                                Spacer().frame(height: compactClockTopPadding)
                            }
                            Spacer(minLength: 16)
                            HStack(alignment: .center, spacing: splitSpacing) {
                                leftSplitPlayerColumn(artSize: splitArtSize)
                                    .frame(width: splitArtSize)
                                    .transition(.opacity)

                                rightSplitPanel(height: min(560, geo.size.height * 0.64))
                                    .frame(maxWidth: splitPanelMaxWidth)
                                    .transition(.opacity)
                            }
                            .padding(.horizontal, splitHorizontalPadding)
                            Spacer(minLength: 42)
                        } else {
                            if manager.settings.lockScreenShowClock {
                                ZStack {
                                    if manager.lockScreenDisplayMode == .collapsed && isPreview {
                                        if manager.settings.lockScreenCompactClock {
                                            lockScreenCompactClockHeader(pillBackdrop: false)
                                                .padding(.top, compactClockTopPadding)
                                                .transition(.opacity)
                                        } else {
                                            lockScreenLargeClockHeader
                                                .padding(.top, max(52, topSafeInset + 20, geo.size.height * 0.08))
                                                .transition(.opacity.combined(with: .scale(scale: 0.96)))
                                        }
                                    } else if manager.lockScreenDisplayMode == .fullArtwork {
                                        lockScreenCompactClockHeader(pillBackdrop: true)
                                            .padding(.top, compactClockTopPadding)
                                            .transition(.opacity)
                                    }
                                }
                            } else {
                                Spacer().frame(height: compactClockTopPadding)
                            }
                            Spacer()
                            compactNotificationBar(
                                showThumbnail: manager.lockScreenDisplayMode == .collapsed,
                                showInlineModeButtons: false
                            )
                            .padding(.bottom, manager.lockScreenDisplayMode == .collapsed ? MusicPlayerWindowCoordinator.lockScreenCollapsedBottomOffset(forScreenHeight: geo.size.height) : max(62, geo.size.height * 0.08))
                            .transition(.opacity)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                // Simulated macOS login avatar safe-zone indicator in preview mode only
                if manager.lockScreenDisplayMode == .collapsed && isPreview {
                    VStack(spacing: 8) {
                        Spacer()
                        Circle()
                            .fill(Color.white.opacity(0.16))
                            .frame(width: 44, height: 44)
                            .overlay(
                                Image(systemName: "person.fill")
                                    .font(.system(size: 19, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.76))
                            )
                            .overlay(Circle().strokeBorder(Color.white.opacity(0.26), lineWidth: 0.9))
                        Text(L("Touch ID or Enter Password", "Touch ID 或輸入密碼"))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.68))
                    }
                    .padding(.bottom, 26)
                    .allowsHitTesting(false)
                    .transition(.opacity)
                }

                // Top-right Exit Preview pill (preview mode only)
                if isPreview {
                    VStack {
                        HStack {
                            Spacer()
                            Button {
                                manager.dismissLockScreenPreview()
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 11, weight: .bold))
                                    Text(L("Exit Preview (Esc)", "結束預覽 (Esc)"))
                                        .font(.system(size: 12, weight: .semibold))
                                }
                                .foregroundStyle(.white.opacity(0.92))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(Capsule(style: .continuous).fill(Color.white.opacity(0.14)))
                                .overlay(Capsule(style: .continuous).strokeBorder(Color.white.opacity(0.26), lineWidth: 0.85))
                            }
                            .buttonStyle(LiqoriaPressButtonStyle())
                            .padding(.top, 26)
                            .padding(.trailing, 28)
                        }
                        Spacer()
                    }
                }

                // Bottom-right floating Liquid Glass double-button pill (preview mode; real Lock Screen uses dedicated overlay panel)
                if isPreview {
                    VStack {
                        Spacer()
                        HStack {
                            Spacer()
                            LockScreenDoubleButtonsView(manager: manager)
                                .padding(.trailing, 28)
                                .padding(.bottom, 26)
                        }
                    }
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .animation(reduceMotion ? .easeOut(duration: 0.16) : .spring(response: 0.38, dampingFraction: 0.88), value: manager.lockScreenDisplayMode)
        }
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
        .onAppear {
            if manager.settings.lockScreenShowLyrics {
                manager.refreshLyrics()
            }
            if !reduceMotion {
                withAnimation(.easeInOut(duration: 8.5).repeatForever(autoreverses: true)) {
                    ambientPulse = true
                }
            }
        }
    }

    // MARK: - Preview Simulated Wallpaper Backdrop (Only in Preview Mode when Collapsed)

    private func previewWallpaperBackdrop(size: CGSize) -> some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.10, green: 0.13, blue: 0.19),
                    Color(red: 0.16, green: 0.19, blue: 0.25),
                    Color(red: 0.08, green: 0.10, blue: 0.14)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            RadialGradient(
                colors: [accentColor.opacity(0.22), .clear],
                center: .top,
                startRadius: 20,
                endRadius: max(size.width, size.height) * 0.65
            )
        }
        .frame(width: size.width, height: size.height)
        .allowsHitTesting(false)
    }

    // MARK: - Backdrop (Full-Bleed Artwork in .fullArtwork, Blurred Ambient in Split Mode)

    @ViewBuilder
    private func lockScreenBackdrop(size: CGSize, isSplitMode: Bool) -> some View {
        ZStack {
            Color.black
            if let artwork = manager.artworkImage {
                Image(nsImage: artwork)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: size.width, height: size.height)
                    .blur(radius: 76)
                    .scaleEffect(isSplitMode ? (ambientPulse ? 1.24 : 1.16) : 1.18)
                    .saturation(isSplitMode ? 1.36 : 1.24)
                    .opacity(isSplitMode ? 0.72 : 0.66)
                    .clipped()
                    .id(ObjectIdentifier(artwork))
                    .transition(.opacity)
            } else {
                LinearGradient(
                    colors: [accentColor.opacity(0.46), Color(red: 0.05, green: 0.06, blue: 0.10)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }

            if !isSplitMode, let artwork = manager.artworkImage {
                let artSide = min(size.width * 0.42, size.height * 0.54)
                Image(nsImage: artwork)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: artSide, maxHeight: artSide)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.85)
                    )
                    .offset(y: -size.height * 0.06)
                    .frame(width: size.width, height: size.height, alignment: .center)
                    .allowsHitTesting(false)
                    .transition(.scale(scale: 0.90, anchor: .center).combined(with: .opacity))
            }

            if manager.soundGlowStrength > 0.01 && isSplitMode {
                RadialGradient(
                    colors: [
                        accentColor.opacity(0.30 * manager.soundGlowStrength),
                        accentColor.opacity(0.10 * manager.soundGlowStrength),
                        .clear
                    ],
                    center: .bottom,
                    startRadius: 30,
                    endRadius: max(size.width, size.height) * 0.52
                )
                .blendMode(.plusLighter)
                .allowsHitTesting(false)
                .animation(.easeOut(duration: 0.22), value: manager.soundGlowStrength)
            }

            LinearGradient(
                colors: isSplitMode
                    ? [Color.black.opacity(0.34), Color.black.opacity(0.22), Color.black.opacity(0.52)]
                    : [Color.black.opacity(0.24), Color.black.opacity(0.06), Color.black.opacity(0.42)],
                startPoint: .top,
                endPoint: .bottom
            )
            .allowsHitTesting(false)

            AudioReactiveLiquidWaveView(
                bands: manager.waveformBands,
                accent: accentColor,
                glowStrength: manager.soundGlowStrength,
                isPlaying: manager.track.playbackState.isPlaying
            )
            .frame(width: size.width, height: min(260, size.height * 0.34))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .opacity(isSplitMode ? 0.92 : 0.72)
            .allowsHitTesting(false)
            .transition(.opacity)
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .contentShape(Rectangle())
        .onTapGesture {
            guard !isSplitMode else { return }
            manager.performHaptic(.alignment)
            manager.lockScreenDisplayMode = .collapsed
        }
    }

    // MARK: - Clock Headers

    public static func formattedClockTime(
        _ date: Date,
        compact: Bool,
        locale: Locale = .autoupdatingCurrent,
        timeZone: TimeZone = .autoupdatingCurrent
    ) -> String {
        let template = DateFormatter.dateFormat(fromTemplate: "jmm", options: 0, locale: locale) ?? ""
        let uses24Hour = template.contains("H") || template.contains("k")
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        if uses24Hour {
            formatter.dateFormat = "HH:mm"
        } else {
            formatter.dateFormat = compact ? "h:mm a" : "h:mm"
        }
        return formatter.string(from: date)
    }

    private static func topSafeAreaInset(for size: CGSize) -> CGFloat {
        if let matched = NSScreen.screens.first(where: {
            abs($0.frame.width - size.width) < 2 && abs($0.frame.height - size.height) < 2
        }) {
            return matched.safeAreaInsets.top
        }
        return NSScreen.main?.safeAreaInsets.top ?? 0
    }

    private func lockScreenCompactClockHeader(pillBackdrop: Bool) -> some View {
        TimelineView(.periodic(from: .now, by: 1.0)) { context in
            HStack(spacing: 8) {
                Text(Self.formattedClockTime(context.date, compact: true))
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(.white.opacity(0.95))
                Text(context.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.78))
            }
            .padding(.horizontal, pillBackdrop ? 14 : 0)
            .padding(.vertical, pillBackdrop ? 6 : 0)
            .background {
                if pillBackdrop {
                    Capsule(style: .continuous)
                        .fill(Color.black.opacity(0.28))
                        .overlay(Capsule(style: .continuous).strokeBorder(Color.white.opacity(0.16), lineWidth: 0.75))
                }
            }
            .shadow(color: Color.black.opacity(0.35), radius: 6, y: 2)
        }
    }

    private var lockScreenLargeClockHeader: some View {
        TimelineView(.periodic(from: .now, by: 1.0)) { context in
            VStack(spacing: 4) {
                Text(context.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.88))
                Text(Self.formattedClockTime(context.date, compact: false))
                    .font(.system(size: 86, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(.white.opacity(0.92))
                    .shadow(color: Color.black.opacity(0.26), radius: 14, y: 4)
            }
        }
    }

    // MARK: - Compact Notification-Style Glass Player Bar (.collapsed & .fullArtwork)

    private func compactNotificationBar(showThumbnail: Bool, showInlineModeButtons: Bool = false) -> some View {
        VStack(spacing: 11) {
            HStack(alignment: .center, spacing: 12) {
                if showThumbnail {
                    Button {
                        manager.performHaptic(.generic)
                        manager.transitionLockScreenDisplayMode(to: .fullArtwork)
                    } label: {
                        ZStack {
                            MusicArtworkThumbnail(
                                image: manager.artworkImage,
                                sourceApp: manager.track.sourceApp,
                                accent: accentColor,
                                size: 46,
                                cornerRadius: 11,
                                glowStrength: manager.soundGlowStrength * 0.5,
                                showSourceBadge: false,
                                isPlaying: manager.track.playbackState.isPlaying
                            )
                            if isArtworkHovered {
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .fill(Color.black.opacity(0.28))
                                    .frame(width: 46, height: 46)
                                    .overlay(
                                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                                            .font(.system(size: 13, weight: .bold))
                                            .foregroundStyle(.white)
                                    )
                                    .transition(.opacity)
                            }
                        }
                    }
                    .buttonStyle(LiqoriaPressButtonStyle(pressedScale: 0.92, hoverScale: 1.05))
                    .onHover { hovering in
                        withAnimation(.easeOut(duration: 0.16)) {
                            isArtworkHovered = hovering
                        }
                    }
                    .help(L("Expand Full-Screen Artwork", "展開全螢幕封面"))
                    .transition(.scale(scale: 0.82).combined(with: .opacity))
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(manager.track.hasTrack ? manager.track.title : L("Not Playing", "目前沒有播放"))
                        .font(.system(size: 14.5, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(manager.track.hasTrack ? (manager.track.artist.isEmpty ? manager.track.sourceApp.displayName : manager.track.artist) : L("Spotify · Apple Music", "Spotify · Apple Music"))
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.72))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture {
                    guard !showThumbnail else { return }
                    manager.performHaptic(.alignment)
                    manager.lockScreenDisplayMode = .collapsed
                }

                if manager.settings.waveformEnabled && manager.track.playbackState.isPlaying {
                    MusicWaveformView(
                        bands: lockScreenBands,
                        accent: .white.opacity(0.88),
                        height: 15,
                        barWidth: 2.2,
                        spacing: 2.0
                    )
                }
            }

            MusicScrubberBar(
                visuals: manager.visuals,
                duration: manager.track.duration,
                accent: .white.opacity(0.92),
                trackBackground: .white.opacity(0.24),
                showTimestamps: true,
                timestampColor: .white.opacity(0.72),
                showRemainingTime: false,
                timestampsAbove: true
            ) { seconds in
                manager.seek(to: seconds)
            }

            HStack(spacing: showInlineModeButtons ? 18 : 30) {
                if showInlineModeButtons {
                    Button {
                        manager.performHaptic(.generic)
                        manager.refreshLyrics()
                        manager.lockScreenDisplayMode = .lyrics
                    } label: {
                        Image(systemName: "quote.bubble")
                            .font(.system(size: 14.5, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.76))
                            .frame(width: 30, height: 30)
                    }
                    .buttonStyle(LiqoriaPressButtonStyle())
                    .help(L("Synced Lyrics", "同步歌詞"))
                }

                Button { manager.previousTrack() } label: {
                    Image(systemName: "backward.fill")
                        .font(.system(size: 19.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.94))
                        .frame(width: 36, height: 32)
                }
                .buttonStyle(LiqoriaPressButtonStyle())

                Button { manager.playPause() } label: {
                    Image(systemName: manager.track.playbackState.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(.white)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 42, height: 34)
                }
                .buttonStyle(LiqoriaPressButtonStyle())

                Button { manager.nextTrack() } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 19.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.94))
                        .frame(width: 36, height: 32)
                }
                .buttonStyle(LiqoriaPressButtonStyle())

                if showInlineModeButtons {
                    Button {
                        manager.performHaptic(.generic)
                        manager.lockScreenDisplayMode = .queue
                    } label: {
                        Image(systemName: "list.bullet")
                            .font(.system(size: 14.5, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.76))
                            .frame(width: 30, height: 30)
                    }
                    .buttonStyle(LiqoriaPressButtonStyle())
                    .help(L("Playing Next", "接下來播放"))
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(width: 344)
        .fixedSize(horizontal: false, vertical: true)
        .liquidGlassSurface(
            style: manager.settings.visualStyle,
            accentRGB: manager.accentColorRGB,
            glowStrength: manager.soundGlowStrength * 0.68,
            cornerRadius: 24,
            interactive: true,
            draggable: false,
            ambientArtwork: nil,
            richArtworkBackdrop: false,
            hostedInNativeGlassPanel: false
        )
        .shadow(color: Color.black.opacity(0.26), radius: 22, y: 10)
        .contextMenu { lockScreenContextMenu }
    }

    // MARK: - Mode .lyrics / .queue: Left Borderless Player Column

    private func leftSplitPlayerColumn(artSize: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            Button {
                manager.performHaptic(.alignment)
                manager.lockScreenDisplayMode = .fullArtwork
            } label: {
                MusicArtworkThumbnail(
                    image: manager.artworkImage,
                    sourceApp: manager.track.sourceApp,
                    accent: accentColor,
                    size: artSize,
                    cornerRadius: 20,
                    glowStrength: manager.soundGlowStrength * 0.55,
                    showSourceBadge: false,
                    isPlaying: manager.track.playbackState.isPlaying
                )
                .shadow(color: Color.black.opacity(0.32), radius: 28, y: 12)
            }
            .buttonStyle(LiqoriaPressButtonStyle(pressedScale: 0.96, hoverScale: 1.02))
            .help(L("Full-Screen Artwork", "全螢幕封面"))

            VStack(spacing: 14) {
                HStack(alignment: .center, spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(manager.track.hasTrack ? manager.track.title : L("Not Playing", "目前沒有播放"))
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(manager.track.hasTrack ? (manager.track.artist.isEmpty ? manager.track.sourceApp.displayName : manager.track.artist) : L("Spotify · Apple Music", "Spotify · Apple Music"))
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.white.opacity(0.70))
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Button {
                        manager.toggleLike()
                    } label: {
                        Image(systemName: manager.track.isLiked ? "star.fill" : "star")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(manager.track.isLiked ? Color.yellow : .white.opacity(0.86))
                            .contentTransition(.symbolEffect(.replace))
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(Color.white.opacity(0.14)))
                            .overlay(Circle().strokeBorder(Color.white.opacity(0.22), lineWidth: 0.7))
                    }
                    .buttonStyle(LiqoriaPressButtonStyle())

                    Menu {
                        lockScreenContextMenu
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundStyle(.white.opacity(0.86))
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(Color.white.opacity(0.14)))
                            .overlay(Circle().strokeBorder(Color.white.opacity(0.22), lineWidth: 0.7))
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .frame(width: 28, height: 28)
                }

                MusicScrubberBar(
                    visuals: manager.visuals,
                    duration: manager.track.duration,
                    accent: .white.opacity(0.92),
                    trackBackground: .white.opacity(0.22),
                    showTimestamps: true,
                    timestampColor: .white.opacity(0.66),
                    showRemainingTime: false
                ) { seconds in
                    manager.seek(to: seconds)
                }

                HStack {
                    Button { manager.toggleShuffle() } label: {
                        Image(systemName: "shuffle")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(manager.track.shuffleEnabled ? .white : .white.opacity(0.54))
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(LiqoriaPressButtonStyle())

                    Spacer()

                    HStack(spacing: 28) {
                        Button { manager.previousTrack() } label: {
                            Image(systemName: "backward.fill")
                                .font(.system(size: 21, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.94))
                                .frame(width: 34, height: 34)
                        }
                        .buttonStyle(LiqoriaPressButtonStyle())

                        Button { manager.playPause() } label: {
                            Image(systemName: manager.track.playbackState.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 28, weight: .bold))
                                .foregroundStyle(.white)
                                .contentTransition(.symbolEffect(.replace))
                                .frame(width: 42, height: 42)
                        }
                        .buttonStyle(LiqoriaPressButtonStyle())

                        Button { manager.nextTrack() } label: {
                            Image(systemName: "forward.fill")
                                .font(.system(size: 21, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.94))
                                .frame(width: 34, height: 34)
                        }
                        .buttonStyle(LiqoriaPressButtonStyle())
                    }

                    Spacer()

                    Button { manager.cycleRepeat() } label: {
                        Image(systemName: manager.track.repeatMode.symbolName)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(manager.track.repeatMode != .off ? .white : .white.opacity(0.54))
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(LiqoriaPressButtonStyle())
                }

                if manager.settings.lockScreenShowVolumeBar {
                    HStack(spacing: 10) {
                        Button {
                            manager.toggleSystemMute()
                        } label: {
                            Image(systemName: (manager.isSystemMuted || manager.systemVolume <= 0.001) ? "speaker.slash.fill" : "speaker.fill")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.68))
                                .contentTransition(.symbolEffect(.replace))
                        }
                        .buttonStyle(.plain)
                        Slider(
                            value: Binding(
                                get: { manager.isSystemMuted ? 0.0 : manager.systemVolume },
                                set: { manager.setSystemVolume($0) }
                            ),
                            in: 0...1
                        )
                        .tint(.white.opacity(0.90))
                        .controlSize(.small)
                        Image(systemName: "speaker.wave.3.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.62))
                    }
                    .padding(.top, 2)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .contextMenu { lockScreenContextMenu }
    }

    // MARK: - Mode .lyrics / .queue: Right Column (Borderless Apple Music Lyrics or Queue)

    @ViewBuilder
    private func rightSplitPanel(height: CGFloat) -> some View {
        if manager.lockScreenDisplayMode == .queue {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 4) {
                    Button {
                        withAnimation(.spring(response: 0.30, dampingFraction: 0.80)) {
                            showQueueHistory = false
                        }
                    } label: {
                        Text(L("Playing Next", "接下來播放"))
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(!showQueueHistory ? Color.black.opacity(0.88) : Color.white.opacity(0.76))
                            .padding(.horizontal, 13)
                            .padding(.vertical, 6)
                            .background {
                                if !showQueueHistory {
                                    Capsule(style: .continuous)
                                        .fill(Color.white.opacity(0.92))
                                        .matchedGeometryEffect(id: "lockQueueTab", in: lockQueueTabNamespace)
                                }
                            }
                    }
                    .buttonStyle(LiqoriaPressButtonStyle(pressedScale: 0.94, hoverScale: 1.03))

                    Button {
                        withAnimation(.spring(response: 0.30, dampingFraction: 0.80)) {
                            showQueueHistory = true
                        }
                    } label: {
                        Text(L("History", "播放記錄"))
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(showQueueHistory ? Color.black.opacity(0.88) : Color.white.opacity(0.76))
                            .padding(.horizontal, 13)
                            .padding(.vertical, 6)
                            .background {
                                if showQueueHistory {
                                    Capsule(style: .continuous)
                                        .fill(Color.white.opacity(0.92))
                                        .matchedGeometryEffect(id: "lockQueueTab", in: lockQueueTabNamespace)
                                }
                            }
                    }
                    .buttonStyle(LiqoriaPressButtonStyle(pressedScale: 0.94, hoverScale: 1.03))
                    Spacer()
                }
                .padding(3)
                .background(Capsule(style: .continuous).fill(Color.white.opacity(0.10)))

                let items = showQueueHistory ? manager.recentlyPlayed : manager.queue
                if items.isEmpty {
                    VStack(spacing: 8) {
                        if !showQueueHistory && manager.isQueueLoading {
                            ProgressView()
                                .controlSize(.small)
                                .tint(.white.opacity(0.85))
                            Text(L("Loading Playing Next…", "正在載入接下來播放…"))
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.72))
                        } else {
                            Image(systemName: showQueueHistory ? "clock.arrow.circlepath" : "music.note.list")
                                .font(.system(size: 26, weight: .medium))
                                .foregroundStyle(.white.opacity(0.45))
                            Text(
                                showQueueHistory
                                    ? L("No listening history yet", "尚無播放記錄")
                                    : L("Queue is empty", "待播清單為空")
                            )
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.72))
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        LazyVStack(spacing: 8) {
                            ForEach(items) { item in
                                HStack(spacing: 8) {
                                    Button {
                                        manager.playQueueOrHistoryItem(item)
                                    } label: {
                                        HStack(spacing: 12) {
                                            Group {
                                                if let urlStr = item.artworkURL, let url = URL(string: urlStr) {
                                                    AsyncImage(url: url) { phase in
                                                        switch phase {
                                                        case .success(let img):
                                                            img.resizable().aspectRatio(contentMode: .fill)
                                                        default:
                                                            ZStack {
                                                                Color.white.opacity(0.14)
                                                                Image(systemName: item.sourceApp.symbolName)
                                                                    .font(.system(size: 14, weight: .semibold))
                                                                    .foregroundStyle(.white.opacity(0.84))
                                                            }
                                                        }
                                                    }
                                                } else {
                                                    ZStack {
                                                        Color.white.opacity(0.14)
                                                        Image(systemName: item.sourceApp.symbolName)
                                                            .font(.system(size: 14, weight: .semibold))
                                                            .foregroundStyle(.white.opacity(0.84))
                                                    }
                                                }
                                            }
                                            .frame(width: 42, height: 42)
                                            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(item.title)
                                                    .font(.system(size: 14.5, weight: .semibold))
                                                    .foregroundStyle(.white)
                                                    .lineLimit(1)
                                                Text(item.artist)
                                                    .font(.system(size: 12.5, weight: .medium))
                                                    .foregroundStyle(.white.opacity(0.68))
                                                    .lineLimit(1)
                                            }
                                            .frame(maxWidth: .infinity, alignment: .leading)

                                            if item.duration > 0 {
                                                Text(MusicTimeFormatter.format(item.duration))
                                                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                                                    .foregroundStyle(.white.opacity(0.56))
                                            }
                                        }
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                        .background(
                                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                                .fill(Color.white.opacity(0.08))
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                                .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.6)
                                        )
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(LiqoriaPressButtonStyle(pressedScale: 0.97, hoverScale: 1.015))

                                    if !showQueueHistory {
                                        Button {
                                            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                                                manager.removeFromQueue(id: item.id)
                                            }
                                        } label: {
                                            Image(systemName: "xmark.circle.fill")
                                                .font(.system(size: 15))
                                                .foregroundStyle(Color.white.opacity(0.55))
                                                .frame(width: 26, height: 26)
                                        }
                                        .buttonStyle(LiqoriaPressButtonStyle(pressedScale: 0.88, hoverScale: 1.08))
                                        .help(L("Remove from Queue", "從待播清單移除"))
                                    }
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .frame(height: height)
        } else {
            SyncedLyricsContentView(
                manager: manager,
                accentColor: accentColor,
                primaryText: .white,
                secondaryText: .white.opacity(0.58),
                largeTypography: true,
                fontScale: max(1.30, manager.settings.lyricsFontScale)
            )
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .mask(
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.0),
                        .init(color: .white, location: 0.12),
                        .init(color: .white, location: 0.86),
                        .init(color: .clear, location: 1.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
        }
    }

    @ViewBuilder
    private var lockScreenContextMenu: some View {
        Button(manager.settings.lockScreenCompactClock ? L("Large Clock", "大型時鐘") : L("Compact Clock", "精簡時鐘")) {
            manager.settings.lockScreenCompactClock.toggle()
        }
        Button(manager.settings.lockScreenShowVolumeBar ? L("Hide Volume Bar", "隱藏音量條") : L("Show Volume Bar", "顯示音量條")) {
            manager.settings.lockScreenShowVolumeBar.toggle()
        }
        Button(L("Refresh Lyrics", "重新整理歌詞")) {
            manager.refreshLyrics(force: true)
        }
        if isPreview {
            Divider()
            Button(L("Exit Preview", "結束預覽")) {
                manager.dismissLockScreenPreview()
            }
        }
    }
}

public struct LockScreenDoubleButtonsView: View {
    @Bindable public var manager: MusicPlayerManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var pillNamespace

    public init(manager: MusicPlayerManager) {
        self.manager = manager
    }

    public var body: some View {
        let isLyrics = manager.lockScreenDisplayMode == .lyrics
        let isQueue = manager.lockScreenDisplayMode == .queue
        let anim: Animation = reduceMotion ? .easeOut(duration: 0.16) : .spring(response: 0.42, dampingFraction: 0.84)

        let pillContent = HStack(spacing: 4) {
            Button {
                manager.performHaptic(.generic)
                let nextMode: LockScreenDisplayMode = isLyrics ? .collapsed : .lyrics
                withAnimation(anim) {
                    manager.transitionLockScreenDisplayMode(to: nextMode)
                    if nextMode == .lyrics {
                        manager.refreshLyrics()
                    }
                }
            } label: {
                Image(systemName: isLyrics ? "quote.bubble.fill" : "quote.bubble")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white.opacity(isLyrics ? 1.0 : 0.88))
                    .frame(width: 44, height: 40)
                    .background {
                        if isLyrics {
                            Circle()
                                .fill(Color.white.opacity(0.28))
                                .overlay(Circle().strokeBorder(Color.white.opacity(0.36), lineWidth: 0.8))
                                .matchedGeometryEffect(id: "lockDoublePillActive", in: pillNamespace)
                        }
                    }
            }
            .buttonStyle(LiqoriaPressButtonStyle(pressedScale: 0.90, hoverScale: 1.05))
            .help(L("Toggle Lyrics", "切換歌詞"))

            Button {
                manager.performHaptic(.generic)
                withAnimation(anim) {
                    manager.transitionLockScreenDisplayMode(to: isQueue ? .collapsed : .queue)
                }
            } label: {
                Image(systemName: "list.bullet")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white.opacity(isQueue ? 1.0 : 0.88))
                    .frame(width: 44, height: 40)
                    .background {
                        if isQueue {
                            Circle()
                                .fill(Color.white.opacity(0.28))
                                .overlay(Circle().strokeBorder(Color.white.opacity(0.36), lineWidth: 0.8))
                                .matchedGeometryEffect(id: "lockDoublePillActive", in: pillNamespace)
                        }
                    }
            }
            .buttonStyle(LiqoriaPressButtonStyle(pressedScale: 0.90, hoverScale: 1.05))
            .help(L("Toggle Playing Next", "切換接下來播放"))
        }
        .padding(4)

        Group {
            if #available(macOS 26.0, *) {
                pillContent
                    .glassEffect(.regular.interactive(), in: Capsule(style: .continuous))
                    .overlay(Capsule(style: .continuous).strokeBorder(Color.white.opacity(0.30), lineWidth: 0.85))
            } else {
                pillContent
                    .background(Capsule(style: .continuous).fill(Color.black.opacity(0.34)))
                    .overlay(Capsule(style: .continuous).strokeBorder(Color.white.opacity(0.28), lineWidth: 0.85))
            }
        }
        .clipShape(Capsule(style: .continuous))
        .preferredColorScheme(.dark)
    }
}

// MARK: - 7. Liquid Glass New-Song Toast Notification

public struct SongChangeToastView: View {
    @Bindable public var manager: MusicPlayerManager
    public let track: TrackSnapshot
    public var hostedInNativeGlassPanel: Bool = false
    public var onDismiss: (() -> Void)?

    @Environment(\.colorScheme) private var colorScheme

    public init(
        manager: MusicPlayerManager,
        track: TrackSnapshot,
        hostedInNativeGlassPanel: Bool = false,
        onDismiss: (() -> Void)? = nil
    ) {
        self.manager = manager
        self.track = track
        self.hostedInNativeGlassPanel = hostedInNativeGlassPanel
        self.onDismiss = onDismiss
    }

    private var accentColor: Color {
        let rgb = manager.accentColorRGB
        return Color(red: rgb.0, green: rgb.1, blue: rgb.2)
    }

    private var isDarkSurface: Bool {
        manager.settings.visualStyle == .midnight || colorScheme == .dark
    }

    private var primaryText: Color {
        isDarkSurface ? .white : Color(white: 0.14)
    }

    private var secondaryText: Color {
        isDarkSurface ? .white.opacity(0.70) : Color(white: 0.42)
    }

    public var body: some View {
        HStack(spacing: 11) {
            MusicArtworkThumbnail(
                image: manager.artworkImage,
                sourceApp: track.sourceApp,
                accent: accentColor,
                size: 42,
                cornerRadius: 10,
                glowStrength: manager.soundGlowStrength,
                showSourceBadge: true,
                isPlaying: track.playbackState.isPlaying
            )
            .allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 2) {
                Text(L("Now Playing", "現正播放"))
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(accentColor)
                    .textCase(.uppercase)
                Text(track.title)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(primaryText)
                    .lineLimit(1)
                Text(track.artist.isEmpty ? track.sourceApp.displayName : track.artist)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(secondaryText)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                onDismiss?()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(secondaryText)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(primaryText.opacity(0.08)))
            }
            .buttonStyle(LiqoriaPressButtonStyle())
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(width: 288, height: 64)
        .liquidGlassSurface(
            style: manager.settings.visualStyle,
            accentRGB: manager.accentColorRGB,
            glowStrength: manager.soundGlowStrength,
            cornerRadius: 20,
            interactive: false,
            draggable: false,
            hostedInNativeGlassPanel: hostedInNativeGlassPanel
        )
        .onTapGesture {
            manager.openActiveSourceApp()
            onDismiss?()
        }
    }
}

// MARK: - Lock Screen Audio-Reactive Liquid Wave

private final class LiquidWavePhysics {
    var phase: Double = 0
    var speedFactor: Double = 0
    var ampFactor: Double = 0.22
    var smoothedGlow: Double = 0
    var smoothedBands: [Double] = Array(repeating: 0.08, count: 16)
    var lastTimestamp: TimeInterval? = nil

    var isSettling: Bool {
        speedFactor > 0.004 || abs(ampFactor - 0.22) > 0.004 || smoothedGlow > 0.004
    }

    func step(now: TimeInterval, isPlaying: Bool, targetBands: [Double], targetGlow: Double) {
        let dt: Double
        if let last = lastTimestamp {
            dt = min(max(now - last, 0.0), 0.05)
        } else {
            dt = 1.0 / 60.0
        }
        lastTimestamp = now

        let targetSpeed: Double = isPlaying ? 1.0 : 0.0
        let targetAmp: Double = isPlaying ? 1.0 : 0.22
        let speedRate: Double = isPlaying ? 5.2 : 2.5
        let ampRate: Double = isPlaying ? 4.8 : 2.3
        let bandRate: Double = isPlaying ? 11.0 : 3.2

        speedFactor += (targetSpeed - speedFactor) * (1.0 - exp(-dt * speedRate))
        ampFactor += (targetAmp - ampFactor) * (1.0 - exp(-dt * ampRate))
        smoothedGlow += ((isPlaying ? targetGlow : 0.0) - smoothedGlow) * (1.0 - exp(-dt * ampRate))

        if !isPlaying && speedFactor < 0.003 {
            speedFactor = 0
        }
        if !isPlaying && abs(ampFactor - 0.22) < 0.003 {
            ampFactor = 0.22
        }
        if !isPlaying && smoothedGlow < 0.003 {
            smoothedGlow = 0
        }

        phase += dt * speedFactor

        let count = max(targetBands.count, smoothedBands.count)
        if smoothedBands.count != count {
            smoothedBands = Array(repeating: 0.08, count: count)
        }
        let bandAlpha = 1.0 - exp(-dt * bandRate)
        for i in 0 ..< count {
            let target = (isPlaying && i < targetBands.count) ? targetBands[i] : 0.08
            smoothedBands[i] += (target - smoothedBands[i]) * bandAlpha
        }
    }
}

private struct AudioReactiveLiquidWaveView: View {
    let bands: [Double]
    let accent: Color
    let glowStrength: Double
    let isPlaying: Bool

    @State private var physics = LiquidWavePhysics()
    @State private var isAnimating = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !isAnimating)) { timeline in
            Canvas { context, size in
                guard size.width > 1, size.height > 1 else { return }
                physics.step(
                    now: timeline.date.timeIntervalSinceReferenceDate,
                    isPlaying: isPlaying,
                    targetBands: bands,
                    targetGlow: glowStrength
                )
                let t = physics.phase
                let liveBands = physics.smoothedBands
                let ampScale = physics.ampFactor
                let energy = max(0.06, min(1.0, averageEnergy(from: liveBands) * 0.85 + physics.smoothedGlow * 0.35))
                let layers: [(speed: Double, phase: Double, baseRatio: Double, ampRatio: Double, alpha: Double, tintMix: Double)] = [
                    (0.65, 0.0, 0.56, 0.16, 0.28, 0.90),
                    (0.95, 1.9, 0.68, 0.14, 0.34, 0.65),
                    (1.25, 3.7, 0.79, 0.11, 0.26, 0.35)
                ]
                let steps = 56

                for layer in layers {
                    var path = Path()
                    path.move(to: CGPoint(x: 0, y: size.height))

                    var crestPoints: [CGPoint] = []
                    crestPoints.reserveCapacity(steps + 1)
                    let calmSink = (1.0 - ampScale) * 0.11
                    for i in 0...steps {
                        let u = Double(i) / Double(steps)
                        let x = size.width * u
                        let bandValue = sampledBand(at: u, from: liveBands)
                        let envelope = sin(u * .pi)
                        let wave1 = sin(u * .pi * 3.0 + t * layer.speed + layer.phase)
                        let wave2 = sin(u * .pi * 5.0 - t * layer.speed * 0.7 + layer.phase * 1.4) * 0.45
                        let localAmp = size.height * layer.ampRatio * ampScale * (0.45 + 0.85 * bandValue + 0.35 * energy) * (0.35 + 0.65 * envelope)
                        let y = size.height * (layer.baseRatio + calmSink) - (wave1 + wave2) * localAmp
                        let pt = CGPoint(x: x, y: y)
                        path.addLine(to: pt)
                        crestPoints.append(pt)
                    }

                    path.addLine(to: CGPoint(x: size.width, y: size.height))
                    path.closeSubpath()

                    let layerAlpha = layer.alpha * (0.55 + 0.45 * ampScale)
                    let gradient = Gradient(colors: [
                        accent.opacity(layerAlpha * (0.8 + 0.4 * energy)),
                        Color.white.opacity(layerAlpha * (1.0 - layer.tintMix) * 0.55),
                        accent.opacity(0.04)
                    ])
                    context.fill(
                        path,
                        with: .linearGradient(
                            gradient,
                            startPoint: CGPoint(x: size.width * 0.5, y: size.height * 0.35),
                            endPoint: CGPoint(x: size.width * 0.5, y: size.height)
                        )
                    )

                    var crest = Path()
                    if let first = crestPoints.first {
                        crest.move(to: first)
                        for pt in crestPoints.dropFirst() {
                            crest.addLine(to: pt)
                        }
                        context.stroke(
                            crest,
                            with: .color(Color.white.opacity((0.10 + 0.26 * energy) * (0.45 + 0.55 * ampScale))),
                            lineWidth: 1.1
                        )
                    }
                }

                if !isPlaying && !physics.isSettling && isAnimating {
                    DispatchQueue.main.async {
                        if !isPlaying && !physics.isSettling {
                            isAnimating = false
                            physics.lastTimestamp = nil
                        }
                    }
                }
            }
        }
        .drawingGroup()
        .onAppear {
            physics.speedFactor = isPlaying ? 1.0 : 0.0
            physics.ampFactor = isPlaying ? 1.0 : 0.22
            isAnimating = isPlaying
        }
        .onChange(of: isPlaying) { _, playing in
            if playing {
                physics.lastTimestamp = nil
                isAnimating = true
            } else {
                // Keep ticking smoothly until speedFactor and ampFactor finish settling
                isAnimating = true
            }
        }
    }

    private func averageEnergy(from values: [Double]) -> Double {
        guard !values.isEmpty else { return 0.1 }
        return values.reduce(0, +) / Double(values.count)
    }

    private func sampledBand(at u: Double, from values: [Double]) -> Double {
        guard !values.isEmpty else { return 0.12 }
        let scaled = max(0, min(1, u)) * Double(values.count - 1)
        let lo = Int(scaled.rounded(.down))
        let hi = min(values.count - 1, lo + 1)
        let frac = scaled - Double(lo)
        return values[lo] * (1.0 - frac) + values[hi] * frac
    }
}
