import AppKit
import Darwin
import Observation
import SwiftUI

// MARK: - Custom Overlay NSPanel

public final class MusicPlayerOverlayPanel: NSPanel {
    private let allowsKeyWindow: Bool

    public init(
        contentRect: NSRect,
        movableByBackground: Bool = true,
        panelLevel: NSWindow.Level = .floating,
        allowsKeyWindow: Bool = true,
        extraStyleMask: NSWindow.StyleMask = []
    ) {
        self.allowsKeyWindow = allowsKeyWindow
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
        self.hasShadow = true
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
}

// MARK: - Native AppKit Continuous-Corner & Liquid Glass Panel Container

@MainActor
private final class RoundedGlassPanelContainerView: NSView {
    private let hostingView: NSView
    private let isDraggable: Bool
    private let supportsNativeGlass: Bool
    private var glassViewStorage: NSView?
    private var currentCornerRadius: CGFloat
    private var currentStyle: PlayerVisualStyle

    init(
        hostingView: NSView,
        cornerRadius: CGFloat,
        style: PlayerVisualStyle,
        tintColor: NSColor?,
        isDraggable: Bool,
        supportsNativeGlass: Bool
    ) {
        self.hostingView = hostingView
        self.currentCornerRadius = cornerRadius
        self.currentStyle = style
        self.isDraggable = isDraggable
        self.supportsNativeGlass = supportsNativeGlass
        super.init(frame: .zero)

        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        layer?.cornerCurve = .continuous
        layer?.cornerRadius = cornerRadius
        layer?.masksToBounds = true

        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = NSColor.clear.cgColor
        hostingView.layer?.cornerCurve = .continuous
        hostingView.layer?.cornerRadius = cornerRadius
        hostingView.layer?.masksToBounds = true
        hostingView.autoresizingMask = [.width, .height]

        applyConfiguration(cornerRadius: cornerRadius, style: style, tintColor: tintColor)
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

    override func layout() {
        super.layout()
        layer?.cornerCurve = .continuous
        layer?.cornerRadius = currentCornerRadius
        layer?.masksToBounds = true

        if let glass = glassViewStorage {
            glass.frame = bounds
            glass.layer?.cornerCurve = .continuous
            glass.layer?.cornerRadius = currentCornerRadius
            glass.layer?.masksToBounds = true
        } else {
            hostingView.frame = bounds
        }
        hostingView.layer?.cornerCurve = .continuous
        hostingView.layer?.cornerRadius = currentCornerRadius
        hostingView.layer?.masksToBounds = true
    }

    func applyConfiguration(cornerRadius: CGFloat, style: PlayerVisualStyle, tintColor: NSColor?) {
        currentCornerRadius = cornerRadius
        currentStyle = style

        layer?.cornerCurve = .continuous
        layer?.cornerRadius = cornerRadius
        layer?.masksToBounds = true

        hostingView.layer?.cornerCurve = .continuous
        hostingView.layer?.cornerRadius = cornerRadius
        hostingView.layer?.masksToBounds = true

        let wantsNativeGlass = supportsNativeGlass && (style == .liquidGlass || style == .clearGlass)

        if #available(macOS 26.0, *), wantsNativeGlass {
            let glass: NSGlassEffectView
            if let existing = glassViewStorage as? NSGlassEffectView {
                glass = existing
            } else {
                hostingView.removeFromSuperview()
                glass = NSGlassEffectView(frame: bounds)
                glass.autoresizingMask = [.width, .height]
                glass.wantsLayer = true
                addSubview(glass)
                glassViewStorage = glass
            }
            glass.style = (style == .clearGlass) ? .clear : .regular
            glass.cornerRadius = cornerRadius
            glass.tintColor = tintColor
            if #available(macOS 27.0, *) {
                glass.effectIsInteractive = true
            }
            glass.layer?.cornerCurve = .continuous
            glass.layer?.cornerRadius = cornerRadius
            glass.layer?.masksToBounds = true
            if glass.contentView !== hostingView {
                glass.contentView = hostingView
            }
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

// MARK: - First-Mouse NSHostingView (Instant Clicks on Lock Screen & Overlay Panels)

private final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

// MARK: - SkyLight Lock Screen Space Bridge

@MainActor
private final class SkyLightLockScreenBridge {
    private typealias MainConnectionFn = @convention(c) () -> Int32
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

    func attachToLockScreen(windowNumbers: [Int]) {
        guard !windowNumbers.isEmpty,
              let mainConnection, let spaceCreate, let spaceSetLevel, let showSpaces else {
            return
        }
        let cid = mainConnection()
        if activeSpaceID == 0 {
            let sid = spaceCreate(cid, 1, 0)
            guard sid != 0 else { return }
            _ = spaceSetLevel(cid, sid, lockScreenSpaceLevel)
            activeSpaceID = sid
        }
        let winArray = windowNumbers.map { NSNumber(value: $0) } as CFArray
        let spaceArray = [NSNumber(value: activeSpaceID)] as CFArray
        if let addWindowsToSpaces {
            addWindowsToSpaces(cid, winArray, spaceArray)
        } else {
            spaceAddWindows?(cid, activeSpaceID, winArray, 7)
        }
        showSpaces(cid, spaceArray)
        attachedWindowNumbers = windowNumbers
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

// MARK: - Dynamic Notch Screen Metrics

@MainActor
@Observable
public final class NotchScreenMetrics {
    public var hardwareNotchWidth: CGFloat
    public var hardwareNotchHeight: CGFloat
    public var collapsedSize: CGSize
    public var hasPhysicalNotch: Bool

    public init(
        hardwareNotchWidth: CGFloat = 185,
        hardwareNotchHeight: CGFloat = 32,
        collapsedSize: CGSize = CGSize(width: 260, height: 32),
        hasPhysicalNotch: Bool = true
    ) {
        self.hardwareNotchWidth = hardwareNotchWidth
        self.hardwareNotchHeight = hardwareNotchHeight
        self.collapsedSize = collapsedSize
        self.hasPhysicalNotch = hasPhysicalNotch
    }

    public func update(for screen: NSScreen?) {
        let hw = MusicPlayerWindowCoordinator.hardwareNotchSize(for: screen)
        self.hardwareNotchWidth = hw.width
        self.hardwareNotchHeight = hw.height
        self.collapsedSize = MusicPlayerWindowCoordinator.notchCollapsedSize(for: screen)
        self.hasPhysicalNotch = (screen?.safeAreaInsets.top ?? 0) > 0
    }
}

// MARK: - Multi-Surface Overlay Window Coordinator

@MainActor
public final class MusicPlayerWindowCoordinator {
    public static let shared = MusicPlayerWindowCoordinator()
    private static let savedOriginsKey = "com.coolmac.musicPlayerOrigins.v1"

    public static let floatingWidth: CGFloat = 296
    public static let floatingCompactHeight: CGFloat = 138
    public static let floatingExpandedHeight: CGFloat = 444
    public static let floatingCombinedLyricsHeight: CGFloat = 468
    public static let floatingBaseHeight: CGFloat = 138
    public static let floatingDrawerHeight: CGFloat = 164
    public static let lyricsWindowSize = CGSize(width: 316, height: 396)
    public static let notchExpandedSize = CGSize(width: 372, height: 190)
    public static let notchWindowSize = CGSize(width: 416, height: 224)
    public static let dockSize = CGSize(width: 256, height: 50)

    public static func hardwareNotchSize(for screen: NSScreen?) -> CGSize {
        guard let screen else { return CGSize(width: 185, height: 32) }
        var width: CGFloat = 185
        if let left = screen.auxiliaryTopLeftArea?.width,
           let right = screen.auxiliaryTopRightArea?.width {
            let computed = screen.frame.width - left - right + 4
            if computed > 80 && computed < screen.frame.width * 0.6 {
                width = computed
            }
        }
        let height: CGFloat
        if screen.safeAreaInsets.top > 0 {
            height = screen.safeAreaInsets.top
        } else {
            let menuBar = screen.frame.maxY - screen.visibleFrame.maxY
            height = max(28, min(menuBar > 0 ? menuBar : 32, 38))
        }
        return CGSize(width: width, height: height)
    }

    public static func notchCollapsedSize(for screen: NSScreen?) -> CGSize {
        let hw = hardwareNotchSize(for: screen)
        let wing = max(30, hw.height)
        return CGSize(width: hw.width + wing * 2 + 24, height: hw.height)
    }

    private let manager: MusicPlayerManager
    private let notchMetrics = NotchScreenMetrics()
    private var panels: [MusicPlayerSurface: MusicPlayerOverlayPanel] = [:]
    private var panelContainers: [MusicPlayerSurface: RoundedGlassPanelContainerView] = [:]
    private var lockScreenPanels: [MusicPlayerOverlayPanel] = []
    private let skyLightBridge = SkyLightLockScreenBridge()
    private var lockPreviewKeyMonitor: Any?
    private var songNotificationPanel: MusicPlayerOverlayPanel?
    private var songNotificationDismissTask: Task<Void, Never>?
    private var savedOrigins: [MusicPlayerSurface: CGPoint] = [:]
    private var moveObservers: [MusicPlayerSurface: NSObjectProtocol] = [:]
    private var snapTasks: [MusicPlayerSurface: Task<Void, Never>] = [:]
    private var isProgrammaticMove = false
    nonisolated(unsafe) private var screenObserver: NSObjectProtocol?

    public init(manager: MusicPlayerManager = .shared) {
        self.manager = manager
        self.savedOrigins = Self.loadSavedOrigins()
        self.manager.onSurfacesChanged = { [weak self] in
            Task { @MainActor [weak self] in
                self?.syncPanels()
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
            }
        }
    }

    deinit {
        if let obs = screenObserver {
            NotificationCenter.default.removeObserver(obs)
        }
    }

    public var activePanelWindows: [NSWindow] {
        panels.values.filter { $0.isVisible } + lockScreenPanels.filter { $0.isVisible }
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
            for surface in [MusicPlayerSurface.floating, .compact, .notch, .dock, .lyrics] {
                closePanel(for: surface)
            }
            return
        }

        let managedSurfaces: [MusicPlayerSurface] = [.floating, .compact, .notch, .dock, .lyrics]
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
            if surface != .notch {
                recordOrigin(panel.frame.origin, for: surface)
            }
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
        if let notchPanel = panels[.notch] {
            positionNotchPanel(notchPanel)
        }
        if let dockPanel = panels[.dock], savedOrigins[.dock] == nil {
            positionDockPanel(dockPanel, animated: false)
        }
        if !lockScreenPanels.isEmpty {
            syncLockScreenPanels()
        }
    }

    // MARK: - Lock Screen Overlay Lifecycle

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

        if lockScreenPanels.count != screens.count {
            closeLockScreenPanels()
            for screen in screens {
                let level: NSWindow.Level = isPreview
                    ? .screenSaver
                    : NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()) + 1)
                let panel = MusicPlayerOverlayPanel(
                    contentRect: screen.frame,
                    movableByBackground: false,
                    panelLevel: level,
                    allowsKeyWindow: true,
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
                hosting.wantsLayer = true
                hosting.layer?.backgroundColor = NSColor.clear.cgColor
                panel.contentView = hosting
                panel.setFrame(screen.frame, display: true)
                panel.orderFrontRegardless()
                if isPreview {
                    panel.makeKeyAndOrderFront(nil)
                }
                lockScreenPanels.append(panel)
            }
        } else {
            for (panel, screen) in zip(lockScreenPanels, screens) {
                if panel.frame != screen.frame {
                    panel.setFrame(screen.frame, display: true)
                }
                if !panel.isVisible {
                    panel.orderFrontRegardless()
                }
            }
        }

        if manager.isScreenLocked {
            let numbers = lockScreenPanels.map { $0.windowNumber }.filter { $0 > 0 }
            skyLightBridge.attachToLockScreen(windowNumbers: numbers)
        } else if isPreview {
            installLockPreviewKeyMonitor()
        }
    }

    private func closeLockScreenPanels() {
        removeLockPreviewKeyMonitor()
        skyLightBridge.detachLockScreenSpace()
        for panel in lockScreenPanels {
            panel.orderOut(nil)
            panel.close()
        }
        lockScreenPanels.removeAll()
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
        if surface == .notch, targetScreen(for: .notch) == nil {
            closePanel(for: .notch)
            return
        }

        if let existing = panels[surface] {
            updatePanelGeometry(existing, for: surface)
            if !existing.isVisible {
                existing.orderFrontRegardless()
            }
            return
        }

        if surface == .notch {
            notchMetrics.update(for: targetScreen(for: .notch))
        }

        let initialRect = initialFrame(for: surface)
        let movable = (surface != .notch)
        let level: NSWindow.Level = (surface == .notch) ? NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3) : .floating
        let panel = MusicPlayerOverlayPanel(
            contentRect: initialRect,
            movableByBackground: movable,
            panelLevel: level,
            allowsKeyWindow: surface != .notch,
            extraStyleMask: surface == .notch ? [.utilityWindow, .hudWindow] : []
        )
        if surface == .notch {
            panel.hasShadow = false
            panel.appearance = NSAppearance(named: .darkAqua)
        }
        panel.contentView = makeHostingView(for: surface)
        panels[surface] = panel
        if movable {
            installMoveObserver(for: panel, surface: surface)
        }
        updatePanelGeometry(panel, for: surface)
        panel.orderFrontRegardless()
    }

    private func closePanel(for surface: MusicPlayerSurface) {
        panelContainers.removeValue(forKey: surface)
        guard let panel = panels.removeValue(forKey: surface) else { return }
        if surface != .notch {
            recordOrigin(panel.frame.origin, for: surface)
        }
        if let obs = moveObservers.removeValue(forKey: surface) {
            NotificationCenter.default.removeObserver(obs)
        }
        panel.orderOut(nil)
        panel.close()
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
        case .compact:
            let side = CGFloat(manager.settings.compactSize)
            return min(26, side * 0.16)
        case .dock:
            return 16
        case .lyrics:
            return 34
        case .notch, .lockScreen, .menuBar:
            return 0
        }
    }

    private func desiredNativeGlassTint(for surface: MusicPlayerSurface) -> NSColor? {
        let isRichDark = (surface == .floating) && (
            manager.isLyricsDrawerOpen
                || (manager.isQueueDrawerOpen && manager.settings.floatingLayout == .expanded)
        )
        if isRichDark {
            return NSColor.black.withAlphaComponent(0.24)
        }
        return nil
    }

    private func syncContainerAppearance(for surface: MusicPlayerSurface) {
        guard let container = panelContainers[surface] else { return }
        container.applyConfiguration(
            cornerRadius: desiredCornerRadius(for: surface),
            style: manager.settings.visualStyle,
            tintColor: desiredNativeGlassTint(for: surface)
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
        case .compact:
            rootView = AnyView(
                CompactMusicPlayerView(manager: manager) { [weak self] in
                    self?.updateCompactPanelSize()
                }
            )
        case .notch:
            rootView = AnyView(
                NotchMusicPlayerView(
                    manager: manager,
                    metrics: notchMetrics
                )
            )
        case .dock:
            rootView = AnyView(
                DockMusicPlayerView(manager: manager, hostedInNativeGlassPanel: true)
            )
        case .lyrics:
            rootView = AnyView(
                FloatingLyricsWindowView(manager: manager, hostedInNativeGlassPanel: true)
            )
        case .lockScreen:
            rootView = AnyView(LockScreenMusicPlayerView(manager: manager, isPreview: false))
        case .menuBar:
            rootView = AnyView(EmptyView())
        }

        let hosting = NSHostingView(rootView: rootView)
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor

        switch surface {
        case .floating, .compact, .dock, .lyrics:
            let container = RoundedGlassPanelContainerView(
                hostingView: hosting,
                cornerRadius: desiredCornerRadius(for: surface),
                style: manager.settings.visualStyle,
                tintColor: desiredNativeGlassTint(for: surface),
                isDraggable: true,
                supportsNativeGlass: surface != .compact
            )
            panelContainers[surface] = container
            return container
        case .notch, .lockScreen, .menuBar:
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
        case .compact:
            let side = CGFloat(manager.settings.compactSize)
            let origin = savedOrigins[.compact] ?? CGPoint(
                x: visible.minX + 28,
                y: visible.minY + 28
            )
            return NSRect(origin: origin, size: CGSize(width: side, height: side))
        case .notch:
            return DockGeometryMath.notchPlayerFrame(panelSize: Self.notchWindowSize, screenFrame: full, topInset: 0)
        case .dock:
            if let saved = savedOrigins[.dock] {
                return NSRect(origin: saved, size: Self.dockSize)
            }
            return DockGeometryMath.dockPlayerFrame(
                panelSize: Self.dockSize,
                screenFrame: full,
                visibleFrame: visible,
                margin: 12
            )
        case .lyrics:
            let origin = savedOrigins[.lyrics] ?? CGPoint(
                x: visible.maxX - Self.floatingWidth - Self.lyricsWindowSize.width - 42,
                y: visible.maxY - Self.lyricsWindowSize.height - 28
            )
            return NSRect(origin: origin, size: Self.lyricsWindowSize)
        case .lockScreen:
            return full
        case .menuBar:
            return .zero
        }
    }

    private func updatePanelGeometry(_ panel: MusicPlayerOverlayPanel, for surface: MusicPlayerSurface) {
        switch surface {
        case .floating:
            updateFloatingPanelHeight()
        case .compact:
            updateCompactPanelSize()
        case .notch:
            positionNotchPanel(panel)
        case .dock:
            if savedOrigins[.dock] == nil {
                positionDockPanel(panel, animated: false)
            }
        case .lyrics, .lockScreen, .menuBar:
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
            let drawerHeight: CGFloat = manager.isSourcesDrawerOpen ? 128 : Self.floatingDrawerHeight
            return hasBottomDrawer ? (Self.floatingExpandedHeight + drawerHeight) : Self.floatingExpandedHeight
        }
        let hasDrawer = manager.isSourcesDrawerOpen
            || manager.isQueueDrawerOpen
            || manager.isSearchDrawerOpen
        let drawerHeight: CGFloat = manager.isSourcesDrawerOpen ? 128 : Self.floatingDrawerHeight
        return hasDrawer ? (Self.floatingCompactHeight + drawerHeight) : Self.floatingCompactHeight
    }

    private func updateFloatingPanelHeight() {
        syncContainerAppearance(for: .floating)
        guard let panel = panels[.floating] else { return }
        let targetHeight = desiredFloatingHeight()
        let current = panel.frame
        guard abs(current.height - targetHeight) > 0.5 || abs(current.width - Self.floatingWidth) > 0.5 else {
            panel.invalidateShadow()
            return
        }
        let newY = current.maxY - targetHeight
        let newFrame = NSRect(x: current.origin.x, y: newY, width: Self.floatingWidth, height: targetHeight)
        isProgrammaticMove = true
        NSAnimationContext.runAnimationGroup({
            context in
            context.duration = 0.24
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            panel.animator().setFrame(newFrame, display: true)
        }, completionHandler: { [weak self, weak panel] in
            Task { @MainActor [weak self, weak panel] in
                self?.isProgrammaticMove = false
                self?.recordOrigin(newFrame.origin, for: .floating)
                self?.syncContainerAppearance(for: .floating)
                panel?.invalidateShadow()
            }
        })
    }

    private func updateCompactPanelSize() {
        syncContainerAppearance(for: .compact)
        guard let panel = panels[.compact] else { return }
        let side = CGFloat(manager.settings.compactSize)
        let current = panel.frame
        guard abs(current.width - side) > 0.5 || abs(current.height - side) > 0.5 else {
            panel.invalidateShadow()
            return
        }
        let newFrame = NSRect(x: current.origin.x, y: current.origin.y, width: side, height: side)
        isProgrammaticMove = true
        NSAnimationContext.runAnimationGroup({
            context in
            context.duration = 0.20
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            panel.animator().setFrame(newFrame, display: true)
        }, completionHandler: { [weak self, weak panel] in
            Task { @MainActor [weak self, weak panel] in
                self?.isProgrammaticMove = false
                self?.recordOrigin(newFrame.origin, for: .compact)
                self?.syncContainerAppearance(for: .compact)
                panel?.invalidateShadow()
            }
        })
    }

    private func positionNotchPanel(_ panel: MusicPlayerOverlayPanel) {
        guard let screen = targetScreen(for: .notch) else {
            panel.orderOut(nil)
            return
        }
        notchMetrics.update(for: screen)
        let frame = DockGeometryMath.notchPlayerFrame(panelSize: Self.notchWindowSize, screenFrame: screen.frame, topInset: 0)
        if abs(panel.frame.origin.x - frame.origin.x) > 0.5
            || abs(panel.frame.origin.y - frame.origin.y) > 0.5
            || abs(panel.frame.width - frame.width) > 0.5
            || abs(panel.frame.height - frame.height) > 0.5 {
            isProgrammaticMove = true
            panel.setFrame(frame, display: true, animate: false)
            isProgrammaticMove = false
        }
    }

    private func positionDockPanel(_ panel: MusicPlayerOverlayPanel, animated: Bool) {
        guard let screen = targetScreen(for: .dock) else { return }
        let frame = DockGeometryMath.dockPlayerFrame(
            panelSize: Self.dockSize,
            screenFrame: screen.frame,
            visibleFrame: screen.visibleFrame,
            margin: 12
        )
        isProgrammaticMove = true
        panel.setFrame(frame, display: true, animate: animated)
        isProgrammaticMove = false
    }

    private func targetScreen(for surface: MusicPlayerSurface) -> NSScreen? {
        if surface == .notch {
            if !manager.settings.notchOnExternalDisplays {
                if let notched = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) {
                    return notched
                }
                return nil
            }
            if let notched = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) {
                return notched
            }
            return NSScreen.screens.first ?? NSScreen.main
        }
        return NSScreen.main ?? NSScreen.screens.first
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

private struct LiquidGlassSurfaceModifier: ViewModifier {
    let style: PlayerVisualStyle
    let accentRGB: (Double, Double, Double)
    let glowStrength: Double
    let cornerRadius: CGFloat
    let interactive: Bool
    let draggable: Bool
    let ambientArtwork: NSImage?
    let richArtworkBackdrop: Bool
    let hostedInNativeGlassPanel: Bool

    @Environment(\.colorScheme) private var colorScheme

    private var accentColor: Color {
        Color(red: accentRGB.0, green: accentRGB.1, blue: accentRGB.2)
    }

    private var clampedGlow: Double {
        min(max(glowStrength.isFinite ? glowStrength : 0, 0), 1)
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
                            if clampedGlow > 0.01 {
                                soundGlowAnimationLayer(shape: shape, isDark: isDark || richArtworkBackdrop, multiplier: style == .clearGlass ? 0.84 : 1.05)
                            }
                        }
                    }
                    .overlay {
                        glassSpecularRim(shape: shape, isDark: isDark || richArtworkBackdrop)
                    }
                    .clipShape(shape)
                    .animation(.spring(response: 0.30, dampingFraction: 0.84), value: cornerRadius)
            } else {
                let baseGlass: Glass = (style == .clearGlass ? .clear : .regular)
                let glassTint: Color? = {
                    if richArtworkBackdrop {
                        return Color.black.opacity(isDark ? 0.18 : 0.24)
                    }
                    let tintOpacity: Double = style == .clearGlass
                        ? (clampedGlow > 0.03 ? 0.13 * clampedGlow : 0.0)
                        : (clampedGlow > 0.02 ? (isDark ? 0.22 : 0.14) * clampedGlow : 0.0)
                    return tintOpacity > 0.005 ? accentColor.opacity(tintOpacity) : nil
                }()
                let tintedGlass: Glass = glassTint.map { baseGlass.tint($0) } ?? baseGlass
                let finalGlass: Glass = interactive ? tintedGlass.interactive() : tintedGlass

                content
                    .background {
                        ZStack {
                            ambientBackdropLayer(shape: shape, isDark: isDark, nativeGlass: true)
                            if clampedGlow > 0.01 {
                                soundGlowAnimationLayer(shape: shape, isDark: isDark || richArtworkBackdrop, multiplier: style == .clearGlass ? 0.84 : 1.05)
                            }
                        }
                    }
                    .glassEffect(finalGlass, in: shape)
                    .overlay {
                        glassSpecularRim(shape: shape, isDark: isDark || richArtworkBackdrop)
                    }
                    .clipShape(shape)
                    .animation(.spring(response: 0.30, dampingFraction: 0.84), value: cornerRadius)
            }
        } else {
            content
                .background {
                    ZStack {
                        LiquidGlassBackground(
                            style: style,
                            accentRGB: accentRGB,
                            glowStrength: glowStrength,
                            cornerRadius: cornerRadius,
                            interactive: interactive
                        )
                        if draggable && !hostedInNativeGlassPanel {
                            WindowDragHandleView()
                                .clipShape(shape)
                        }
                        ambientBackdropLayer(shape: shape, isDark: isDark || style == .midnight, nativeGlass: false)
                        if clampedGlow > 0.01 {
                            soundGlowAnimationLayer(shape: shape, isDark: isDark || richArtworkBackdrop || style == .midnight, multiplier: 0.95)
                        }
                    }
                }
                .overlay {
                    glassSpecularRim(shape: shape, isDark: isDark || richArtworkBackdrop || style == .midnight)
                }
                .clipShape(shape)
                .animation(.spring(response: 0.30, dampingFraction: 0.84), value: cornerRadius)
        }
    }

    @ViewBuilder
    private func ambientBackdropLayer(shape: RoundedRectangle, isDark: Bool, nativeGlass: Bool) -> some View {
        if richArtworkBackdrop {
            GeometryReader { geo in
                ZStack {
                    if let artwork = ambientArtwork {
                        Image(nsImage: artwork)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: geo.size.width, height: geo.size.height)
                            .blur(radius: nativeGlass ? 54 : 46)
                            .scaleEffect(1.38)
                            .saturation(1.32)
                            .opacity(nativeGlass ? (isDark ? 0.20 : 0.16) : (isDark ? 0.44 : 0.50))
                    } else {
                        LinearGradient(
                            colors: [accentColor.opacity(nativeGlass ? 0.16 : 0.36), Color.black.opacity(nativeGlass ? 0.14 : 0.46)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    }
                    LinearGradient(
                        colors: [
                            Color.black.opacity(nativeGlass ? 0.08 : 0.24),
                            Color.black.opacity(nativeGlass ? 0.06 : 0.18),
                            Color.black.opacity(nativeGlass ? 0.18 : 0.40)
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
        } else if let artwork = ambientArtwork {
            GeometryReader { geo in
                Image(nsImage: artwork)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .blur(radius: 48)
                    .scaleEffect(1.28)
                    .saturation(1.2)
                    .opacity(nativeGlass ? (isDark ? 0.18 : 0.11) : (isDark ? 0.24 : 0.14))
                    .clipped()
            }
            .clipShape(shape)
            .allowsHitTesting(false)
        }
    }

    @ViewBuilder
    private func soundGlowAnimationLayer(shape: RoundedRectangle, isDark: Bool, multiplier: Double) -> some View {
        let strength = min(1.0, clampedGlow * multiplier)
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
                        [0.0, 0.5], [Float(0.46 + 0.08 * strength), Float(0.54 - 0.06 * strength)], [1.0, 0.5],
                        [0.0, 1.0], [0.5, 1.0], [1.0, 1.0]
                    ],
                    colors: [
                        .clear, warmHighlight.opacity((isDark ? 0.16 : 0.10) * strength), accentColor.opacity((isDark ? 0.24 : 0.14) * strength),
                        deepAccent.opacity((isDark ? 0.18 : 0.10) * strength), accentColor.opacity((isDark ? 0.34 : 0.20) * strength), .clear,
                        accentColor.opacity((isDark ? 0.38 : 0.22) * strength), warmHighlight.opacity((isDark ? 0.42 : 0.24) * strength), deepAccent.opacity((isDark ? 0.22 : 0.12) * strength)
                    ]
                )
            } else {
                RadialGradient(
                    colors: [
                        accentColor.opacity((isDark ? 0.44 : 0.28) * strength),
                        accentColor.opacity((isDark ? 0.18 : 0.10) * strength),
                        .clear
                    ],
                    center: .bottom,
                    startRadius: 2,
                    endRadius: 230
                )
            }
            RadialGradient(
                colors: [
                    warmHighlight.opacity((isDark ? 0.26 : 0.16) * strength),
                    .clear
                ],
                center: .topTrailing,
                startRadius: 4,
                endRadius: 190
            )
        }
        .blendMode(isDark ? .plusLighter : .normal)
        .clipShape(shape)
        .allowsHitTesting(false)
        .animation(.easeOut(duration: 0.22), value: clampedGlow)
    }

    @ViewBuilder
    private func glassSpecularRim(shape: RoundedRectangle, isDark: Bool) -> some View {
        ZStack {
            // Outer refractive specular edge (top-leading bright catchlight + chromatic accent edge)
            shape.strokeBorder(
                LinearGradient(
                    colors: [
                        Color.white.opacity(isDark ? (0.42 + 0.18 * clampedGlow) : (0.78 + 0.16 * clampedGlow)),
                        accentColor.opacity(0.18 + 0.38 * clampedGlow),
                        Color.white.opacity(isDark ? 0.10 : 0.24),
                        Color.white.opacity(isDark ? (0.24 + 0.12 * clampedGlow) : (0.50 + 0.14 * clampedGlow))
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1.0
            )
            // Ultra-fine inner crystal bevel
            shape.inset(by: 1.0)
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(isDark ? 0.16 : 0.34),
                            .clear,
                            accentColor.opacity(0.08 + 0.16 * clampedGlow)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.5
                )
        }
        .allowsHitTesting(false)
        .animation(.easeOut(duration: 0.22), value: clampedGlow)
    }
}

private extension View {
    func liquidGlassSurface(
        style: PlayerVisualStyle,
        accentRGB: (Double, Double, Double),
        glowStrength: Double,
        cornerRadius: CGFloat = 24,
        interactive: Bool = true,
        draggable: Bool = true,
        ambientArtwork: NSImage? = nil,
        richArtworkBackdrop: Bool = false,
        hostedInNativeGlassPanel: Bool = false
    ) -> some View {
        modifier(
            LiquidGlassSurfaceModifier(
                style: style,
                accentRGB: accentRGB,
                glowStrength: glowStrength,
                cornerRadius: cornerRadius,
                interactive: interactive,
                draggable: draggable,
                ambientArtwork: ambientArtwork,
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
    public let accent: Color
    public let height: CGFloat
    public let barWidth: CGFloat
    public let spacing: CGFloat

    public init(
        bands: [Double],
        accent: Color,
        height: CGFloat = 22,
        barWidth: CGFloat = 3,
        spacing: CGFloat = 2.5
    ) {
        self.bands = bands
        self.accent = accent
        self.height = height
        self.barWidth = barWidth
        self.spacing = spacing
    }

    public var body: some View {
        HStack(alignment: .center, spacing: spacing) {
            ForEach(Array(bands.enumerated()), id: \.offset) { _, level in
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
                        .id(ObjectIdentifier(image))
                        .transition(.asymmetric(
                            insertion: .scale(scale: 1.05).combined(with: .opacity),
                            removal: .scale(scale: 0.95).combined(with: .opacity)
                        ))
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
            .animation(.spring(response: 0.44, dampingFraction: 0.84), value: image.map { ObjectIdentifier($0) })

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
        .scaleEffect(isPlaying ? 1.0 : (size >= 140 ? 0.88 : 0.94))
        .animation(.spring(response: 0.48, dampingFraction: 0.78), value: isPlaying)
        .shadow(color: accent.opacity((isPlaying ? 0.26 : 0.10) * max(0.15, bloomStrength)), radius: isPlaying ? size * 0.14 : size * 0.06, y: isPlaying ? size * 0.05 : size * 0.02)
        .shadow(color: Color.black.opacity(isPlaying ? 0.24 : 0.14), radius: isPlaying ? size * 0.09 : size * 0.04, y: isPlaying ? 6 : 2)
    }
}

private struct MusicScrubberBar: View {
    let elapsed: TimeInterval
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

    private var currentFraction: Double {
        if isDragging { return dragFraction }
        guard duration > 0 else { return 0 }
        return min(max(elapsed / duration, 0), 1)
    }

    private var displayedElapsed: TimeInterval {
        if isDragging, duration > 0 { return dragFraction * duration }
        return elapsed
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

public struct FloatingMusicPlayerView: View {
    @Bindable public var manager: MusicPlayerManager
    public var hostedInNativeGlassPanel: Bool = false
    public var onLayoutChange: (() -> Void)?

    @Environment(\.colorScheme) private var colorScheme
    @State private var showQueueHistory = false
    @Namespace private var queueTabNamespace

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
        isDarkSurface ? .white : Color(white: 0.14)
    }

    private var secondaryText: Color {
        isDarkSurface ? .white.opacity(0.65) : Color(white: 0.45)
    }

    private var iconTint: Color {
        isDarkSurface ? .white.opacity(0.82) : Color(white: 0.36)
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

    public var body: some View {
        VStack(spacing: 0) {
            if isCombinedLyricsActive {
                combinedLyricsCardBody
                    .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.97)), removal: .opacity))
            } else if isCombinedQueueActive {
                combinedQueueCardBody
                    .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.97)), removal: .opacity))
            } else if isAudioOutputActive {
                audioOutputCardBody
                    .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.97)), removal: .opacity))
            } else if manager.settings.floatingLayout == .expanded {
                expandedCardBody
                    .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.97)), removal: .opacity))
            } else {
                compactCardBody
                    .transition(.opacity)
            }
            if !isCombinedLyricsActive && !isCombinedQueueActive && !isAudioOutputActive {
                activeDrawerSection
            }
        }
        .frame(width: MusicPlayerWindowCoordinator.floatingWidth)
        .liquidGlassSurface(
            style: manager.settings.visualStyle,
            accentRGB: manager.accentColorRGB,
            glowStrength: manager.soundGlowStrength,
            cornerRadius: cardCornerRadius,
            interactive: true,
            draggable: true,
            ambientArtwork: isTallCardActive ? manager.artworkImage : nil,
            richArtworkBackdrop: usesRichDarkGlass,
            hostedInNativeGlassPanel: hostedInNativeGlassPanel
        )
        .contextMenu {
            Button(manager.settings.floatingLayout == .expanded ? L("Compact Mini Player", "切換為精簡橫條") : L("Expanded Album Card", "展開大封面卡片")) {
                manager.performHaptic()
                withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
                    manager.toggleFloatingLayout()
                }
            }
            Button(L("Switch to Compact Cover", "切換為方形封面模式")) {
                manager.performHaptic()
                manager.setSurface(.compact, enabled: true)
                manager.setSurface(.floating, enabled: false)
            }
            Button(manager.settings.isSurfaceEnabled(.lyrics) ? L("Close Floating Lyrics Window", "關閉獨立歌詞視窗") : L("Open Floating Lyrics Window", "開啟獨立歌詞視窗")) {
                manager.toggleSurface(.lyrics)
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
            Divider()
            Button(L("Reset Window Positions", "重設視窗位置")) {
                MusicPlayerWindowCoordinator.shared.resetSavedPositions()
            }
        }
        .animation(.spring(response: 0.34, dampingFraction: 0.84), value: manager.settings.floatingLayout)
        .animation(.spring(response: 0.32, dampingFraction: 0.86), value: manager.isSourcesDrawerOpen)
        .animation(.spring(response: 0.32, dampingFraction: 0.86), value: manager.isLyricsDrawerOpen)
        .animation(.spring(response: 0.32, dampingFraction: 0.86), value: manager.isQueueDrawerOpen)
        .animation(.spring(response: 0.32, dampingFraction: 0.86), value: manager.isAudioOutputDrawerOpen)
        .animation(.spring(response: 0.32, dampingFraction: 0.86), value: manager.isSearchDrawerOpen)
        .onChange(of: manager.settings.floatingLayout) { _, _ in onLayoutChange?() }
        .onChange(of: manager.isSourcesDrawerOpen) { _, _ in onLayoutChange?() }
        .onChange(of: manager.isLyricsDrawerOpen) { _, _ in onLayoutChange?() }
        .onChange(of: manager.isQueueDrawerOpen) { _, _ in onLayoutChange?() }
        .onChange(of: manager.isAudioOutputDrawerOpen) { _, _ in onLayoutChange?() }
        .onChange(of: manager.isSearchDrawerOpen) { _, _ in onLayoutChange?() }
    }

    private var compactCardBody: some View {
        VStack(spacing: 10) {
            HStack(spacing: 11) {
                Button {
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
                        manager.toggleFloatingLayout()
                    }
                } label: {
                    MusicArtworkThumbnail(
                        image: manager.artworkImage,
                        sourceApp: manager.track.sourceApp,
                        accent: accentColor,
                        size: 48,
                        cornerRadius: 11,
                        glowStrength: manager.soundGlowStrength,
                        showSourceBadge: true,
                        isPlaying: manager.track.playbackState.isPlaying
                    )
                }
                .buttonStyle(LiqoriaPressButtonStyle(pressedScale: 0.94))
                .help(L("Expand Album View", "展開大封面卡片"))

                VStack(alignment: .leading, spacing: 2) {
                    Text(manager.track.hasTrack ? manager.track.title : L("Not Playing", "目前沒有播放"))
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(primaryText)
                        .lineLimit(1)
                        .contentTransition(.opacity)
                    Text(manager.track.hasTrack ? (manager.track.artist.isEmpty ? manager.track.sourceApp.displayName : manager.track.artist) : L("Spotify · Apple Music", "Spotify · Apple Music"))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(secondaryText)
                        .lineLimit(1)
                        .contentTransition(.opacity)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .animation(.easeInOut(duration: 0.22), value: manager.track.id)

                if manager.settings.waveformEnabled {
                    MusicWaveformView(
                        bands: compactWaveBands,
                        accent: accentColor.opacity(0.92),
                        height: 15,
                        barWidth: 2,
                        spacing: 1.8
                    )
                }
            }

            MusicScrubberBar(
                elapsed: manager.liveElapsed,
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
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                            toggleDrawer(.sources)
                        }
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
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                            toggleDrawer(.lyrics)
                        }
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
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                            toggleDrawer(.queue)
                        }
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
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                            toggleDrawer(.search)
                        }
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
                withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
                    toggleDrawer(.lyrics)
                }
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
                manager.toggleSurface(.lyrics)
            } label: {
                Label(
                    manager.settings.isSurfaceEnabled(.lyrics) ? L("Close Standalone Lyrics", "關閉獨立歌詞視窗") : L("Pop Out Lyrics Window", "彈出獨立歌詞視窗"),
                    systemImage: "arrow.up.left.and.arrow.down.right"
                )
            }

            Button {
                withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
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
                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                        manager.isLyricsDrawerOpen = false
                    }
                } label: {
                    MusicArtworkThumbnail(
                        image: manager.artworkImage,
                        sourceApp: manager.track.sourceApp,
                        accent: accentColor,
                        size: 44,
                        cornerRadius: 11,
                        glowStrength: manager.soundGlowStrength,
                        showSourceBadge: true,
                        isPlaying: manager.track.playbackState.isPlaying
                    )
                }
                .buttonStyle(LiqoriaPressButtonStyle(pressedScale: 0.94))
                .help(L("Back to Player", "返回播放器"))

                VStack(alignment: .leading, spacing: 2) {
                    Text(manager.track.hasTrack ? manager.track.title : L("Not Playing", "目前沒有播放"))
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Color.white)
                        .lineLimit(1)
                        .contentTransition(.opacity)
                    Text(manager.track.hasTrack ? (manager.track.artist.isEmpty ? manager.track.sourceApp.displayName : manager.track.artist) : manager.track.sourceApp.displayName)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.72))
                        .lineLimit(1)
                        .contentTransition(.opacity)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .animation(.easeInOut(duration: 0.22), value: manager.track.id)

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
            .frame(height: 254)

            MusicScrubberBar(
                elapsed: manager.liveElapsed,
                duration: manager.track.duration,
                accent: .white.opacity(0.92),
                trackBackground: .white.opacity(0.20),
                showTimestamps: true,
                timestampColor: .white.opacity(0.68),
                showRemainingTime: true
            ) { seconds in
                manager.seek(to: seconds)
            }

            HStack(spacing: 30) {
                Button { manager.previousTrack() } label: {
                    Image(systemName: "backward.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.92))
                        .frame(width: 30, height: 30)
                }
                .buttonStyle(LiqoriaPressButtonStyle())

                Button { manager.playPause() } label: {
                    Image(systemName: manager.track.playbackState.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(Color.white)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 38, height: 34)
                }
                .buttonStyle(LiqoriaPressButtonStyle())

                Button { manager.nextTrack() } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.92))
                        .frame(width: 30, height: 30)
                }
                .buttonStyle(LiqoriaPressButtonStyle())
            }
            .padding(.vertical, 1)

            HStack(spacing: 8) {
                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                        toggleDrawer(.lyrics)
                    }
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
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                        if manager.settings.floatingLayout != .expanded {
                            manager.setFloatingLayout(.expanded)
                        }
                        toggleDrawer(.queue)
                    }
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
            .padding(.horizontal, 8)
        }
        .padding(16)
    }

    private var combinedQueueCardBody: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                        manager.isQueueDrawerOpen = false
                    }
                } label: {
                    MusicArtworkThumbnail(
                        image: manager.artworkImage,
                        sourceApp: manager.track.sourceApp,
                        accent: accentColor,
                        size: 44,
                        cornerRadius: 11,
                        glowStrength: manager.soundGlowStrength,
                        showSourceBadge: true,
                        isPlaying: manager.track.playbackState.isPlaying
                    )
                }
                .buttonStyle(LiqoriaPressButtonStyle(pressedScale: 0.94))
                .help(L("Back to Player", "返回播放器"))

                VStack(alignment: .leading, spacing: 2) {
                    Text(manager.track.hasTrack ? manager.track.title : L("Not Playing", "目前沒有播放"))
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Color.white)
                        .lineLimit(1)
                    Text(manager.track.hasTrack ? (manager.track.artist.isEmpty ? manager.track.sourceApp.displayName : manager.track.artist) : manager.track.sourceApp.displayName)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.72))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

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
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                        toggleDrawer(.sources)
                    }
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
                        Image(systemName: showQueueHistory ? "clock.arrow.circlepath" : "list.bullet")
                            .font(.system(size: 20, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.45))
                        Text(showQueueHistory ? L("No listening history yet", "尚無播放記錄") : L("Queue is empty", "待播清單為空"))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.58))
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
                            }
                        }
                    }
                    .transition(.opacity)
                }
            }
            .frame(height: 214)

            MusicScrubberBar(
                elapsed: manager.liveElapsed,
                duration: manager.track.duration,
                accent: .white.opacity(0.92),
                trackBackground: .white.opacity(0.20),
                showTimestamps: true,
                timestampColor: .white.opacity(0.68),
                showRemainingTime: true
            ) { seconds in
                manager.seek(to: seconds)
            }

            HStack(spacing: 30) {
                Button { manager.previousTrack() } label: {
                    Image(systemName: "backward.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.92))
                        .frame(width: 30, height: 30)
                }
                .buttonStyle(LiqoriaPressButtonStyle())

                Button { manager.playPause() } label: {
                    Image(systemName: manager.track.playbackState.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(Color.white)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 38, height: 34)
                }
                .buttonStyle(LiqoriaPressButtonStyle())

                Button { manager.nextTrack() } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.92))
                        .frame(width: 30, height: 30)
                }
                .buttonStyle(LiqoriaPressButtonStyle())
            }
            .padding(.vertical, 1)

            HStack {
                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                        toggleDrawer(.lyrics)
                    }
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
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                        toggleDrawer(.audioOutput)
                    }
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
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                        toggleDrawer(.queue)
                    }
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
            .padding(.horizontal, 10)
        }
        .padding(16)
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
        VStack(spacing: 12) {
            ZStack(alignment: .bottom) {
                MusicArtworkThumbnail(
                    image: manager.artworkImage,
                    sourceApp: manager.track.sourceApp,
                    accent: accentColor,
                    size: 262,
                    cornerRadius: 22,
                    glowStrength: manager.soundGlowStrength,
                    showSourceBadge: false,
                    isPlaying: manager.track.playbackState.isPlaying
                )
                .blur(radius: 16)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .opacity(0.82)

                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        MusicArtworkThumbnail(
                            image: manager.artworkImage,
                            sourceApp: manager.track.sourceApp,
                            accent: accentColor,
                            size: 40,
                            cornerRadius: 10,
                            glowStrength: 0.2,
                            showSourceBadge: true,
                            isPlaying: manager.track.playbackState.isPlaying
                        )
                        VStack(alignment: .leading, spacing: 2) {
                            Text(manager.track.hasTrack ? manager.track.title : L("Audio Output", "音訊輸出"))
                                .font(.system(size: 13.5, weight: .bold))
                                .foregroundStyle(primaryText)
                                .lineLimit(1)
                            Text(manager.track.hasTrack ? (manager.track.artist.isEmpty ? manager.track.sourceApp.displayName : manager.track.artist) : L("Select Device", "選擇輸出裝置"))
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(secondaryText)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 6) {
                            let devices = manager.audioOutputDevices
                            if devices.isEmpty {
                                Text(L("No output devices detected", "未偵測到音訊輸出裝置"))
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(secondaryText)
                                    .frame(maxWidth: .infinity, alignment: .center)
                                    .padding(.vertical, 16)
                            } else {
                                ForEach(devices) { device in
                                    Button {
                                        withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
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
                                                .fill(device.isDefault ? Color.black.opacity(0.56) : primaryText.opacity(0.08))
                                        )
                                    }
                                    .buttonStyle(LiqoriaPressButtonStyle(pressedScale: 0.97))
                                }
                            }
                        }
                    }
                    .frame(height: 158)
                }
                .padding(14)
                .background(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(.ultraThinMaterial)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(Color.white.opacity(isDarkSurface ? 0.22 : 0.65), lineWidth: 0.9)
                )
                .shadow(color: Color.black.opacity(0.14), radius: 12, y: 4)
            }
            .frame(height: 356)

            HStack {
                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                        toggleDrawer(.lyrics)
                    }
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
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                        manager.isAudioOutputDrawerOpen = false
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(primaryText)
                        .frame(width: 32, height: 32)
                        .background(
                            Circle()
                                .fill(primaryText.opacity(0.10))
                        )
                }
                .buttonStyle(LiqoriaPressButtonStyle())
                .help(L("Close Audio Output", "關閉音訊輸出"))

                Spacer()

                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                        if manager.settings.floatingLayout != .expanded {
                            manager.setFloatingLayout(.expanded)
                        }
                        toggleDrawer(.queue)
                    }
                } label: {
                    Image(systemName: "list.bullet")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(iconTint)
                        .frame(width: 32, height: 28)
                }
                .buttonStyle(LiqoriaPressButtonStyle())
                .help(L("Up Next Queue", "待播清單"))
            }
            .padding(.horizontal, 12)
        }
        .padding(16)
        .onAppear {
            manager.refreshAudioOutputDevices()
        }
    }

    private var expandedCardBody: some View {
        VStack(spacing: 12) {
            Button {
                withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
                    manager.toggleFloatingLayout()
                }
            } label: {
                MusicArtworkThumbnail(
                    image: manager.artworkImage,
                    sourceApp: manager.track.sourceApp,
                    accent: accentColor,
                    size: 262,
                    cornerRadius: 20,
                    glowStrength: manager.soundGlowStrength,
                    showSourceBadge: true,
                    isPlaying: manager.track.playbackState.isPlaying
                )
            }
            .buttonStyle(LiqoriaPressButtonStyle(pressedScale: 0.96))
            .help(L("Switch to Compact Player", "切換回精簡橫條"))

            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(manager.track.hasTrack ? manager.track.title : L("Not Playing", "目前沒有播放"))
                        .font(.system(size: 14.5, weight: .bold))
                        .foregroundStyle(primaryText)
                        .lineLimit(1)
                        .contentTransition(.opacity)
                    Text(manager.track.hasTrack ? (manager.track.artist.isEmpty ? manager.track.sourceApp.displayName : manager.track.artist) : manager.track.sourceApp.displayName)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(secondaryText)
                        .lineLimit(1)
                        .contentTransition(.opacity)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .animation(.easeInOut(duration: 0.22), value: manager.track.id)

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

            MusicScrubberBar(
                elapsed: manager.liveElapsed,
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
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                        toggleDrawer(.lyrics)
                    }
                } label: {
                    Image(systemName: manager.isLyricsDrawerOpen ? "quote.bubble.fill" : "quote.bubble")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(iconTint)
                        .frame(width: 30, height: 28)
                }
                .buttonStyle(LiqoriaPressButtonStyle())
                .help(L("Synced Lyrics", "同步歌詞"))

                Spacer()

                Button {
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
                        toggleDrawer(.audioOutput)
                    }
                } label: {
                    Image(systemName: "laptopcomputer")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(iconTint)
                        .frame(width: 30, height: 28)
                }
                .buttonStyle(LiqoriaPressButtonStyle())
                .help(L("Audio Output", "音訊輸出"))

                Spacer()

                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                        toggleDrawer(.queue)
                    }
                } label: {
                    Image(systemName: "list.bullet")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(iconTint)
                        .frame(width: 30, height: 28)
                }
                .buttonStyle(LiqoriaPressButtonStyle())
                .help(L("Up Next Queue", "待播清單"))
            }
            .padding(.horizontal, 14)
        }
        .padding(16)
    }

    private enum DrawerKind {
        case sources, lyrics, queue, audioOutput, search
    }

    private func toggleDrawer(_ kind: DrawerKind) {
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
            .frame(height: 124)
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
                    let isCurrent = source.sourceApp == manager.track.sourceApp && manager.track.hasTrack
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
                                manager.sendCommand(.playPause, to: source.sourceApp)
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

    var body: some View {
        let scale = min(max(fontScale.isFinite ? fontScale : 1.0, 0.75), 1.50)
        switch manager.lyricsState {
        case .synced(let lines):
            let activeIdx = LRCParser.activeLineIndex(for: manager.liveElapsed, in: lines)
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

                Button {
                    manager.toggleSurface(.lyrics)
                } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(secondaryText)
                }
                .buttonStyle(.plain)
                .help(L("Open Floating Lyrics Window", "開啟獨立歌詞視窗"))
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

    var body: some View {
        if manager.queue.isEmpty {
            VStack(spacing: 4) {
                Image(systemName: "list.bullet")
                    .font(.system(size: 16))
                    .foregroundStyle(secondaryText)
                Text(L("Queue is empty", "待播清單為空"))
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(secondaryText)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 6) {
                    ForEach(manager.queue) { item in
                        HStack(spacing: 8) {
                            Image(systemName: item.sourceApp.symbolName)
                                .font(.system(size: 11))
                                .foregroundStyle(accentColor)
                                .frame(width: 18)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(item.title)
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(primaryText)
                                    .lineLimit(1)
                                Text(item.artist)
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(secondaryText)
                                    .lineLimit(1)
                            }
                            Spacer()
                            if item.duration > 0 {
                                Text(MusicTimeFormatter.format(item.duration))
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(secondaryText)
                            }
                            Button {
                                manager.removeFromQueue(id: item.id)
                            } label: {
                                Image(systemName: "minus.circle")
                                    .font(.system(size: 12))
                                    .foregroundStyle(secondaryText)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(primaryText.opacity(0.06))
                        )
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }
}

private struct FloatingSearchDrawer: View {
    @Bindable var manager: MusicPlayerManager
    let accentColor: Color
    let primaryText: Color
    let secondaryText: Color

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
                    .onSubmit {
                        manager.performSearch()
                    }
                if manager.isSearching {
                    ProgressView().controlSize(.mini)
                } else if !manager.searchQuery.isEmpty {
                    Button {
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

            if manager.searchResults.isEmpty {
                Spacer()
                Text(
                    manager.searchQuery.isEmpty
                        ? L("Search Apple Music or Spotify library", "搜尋 Apple Music 或 Spotify 音樂庫")
                        : L("No matching tracks found", "找不到符合的曲目")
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
                                        Image(systemName: "play.circle.fill")
                                            .font(.system(size: 14))
                                            .foregroundStyle(accentColor)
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
                                            sourceApp: result.sourceApp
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
    }
}

// MARK: - 2. Compact Square Cover Music Player

public struct CompactMusicPlayerView: View {
    @Bindable public var manager: MusicPlayerManager
    public var onSizeChanged: (() -> Void)?

    @State private var isHovered = false

    public init(manager: MusicPlayerManager, onSizeChanged: (() -> Void)? = nil) {
        self.manager = manager
        self.onSizeChanged = onSizeChanged
    }

    private var accentColor: Color {
        let rgb = manager.accentColorRGB
        return Color(red: rgb.0, green: rgb.1, blue: rgb.2)
    }

    public var body: some View {
        let side = CGFloat(manager.settings.compactSize)
        let corner: CGFloat = min(26, side * 0.16)
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)

        ZStack {
            if let image = manager.artworkImage {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: side, height: side)
                    .blur(radius: manager.isCompactLyricsVisible ? 26 : 0)
                    .scaleEffect(manager.isCompactLyricsVisible ? 1.16 : (isHovered ? 1.045 : 1.0))
                    .id(ObjectIdentifier(image))
                    .transition(.opacity)
                    .animation(.spring(response: 0.36, dampingFraction: 0.82), value: isHovered)
                    .animation(.easeInOut(duration: 0.25), value: manager.isCompactLyricsVisible)
                    .allowsHitTesting(false)
            } else {
                ZStack {
                    LiquidGlassBackground(
                        style: manager.settings.visualStyle,
                        accentRGB: manager.accentColorRGB,
                        glowStrength: manager.soundGlowStrength,
                        cornerRadius: corner
                    )
                    Image(systemName: manager.track.sourceApp.symbolName)
                        .font(.system(size: side * 0.30, weight: .semibold))
                        .foregroundStyle(accentColor)
                }
                .allowsHitTesting(false)
            }

            if manager.isCompactLyricsVisible {
                compactLyricsOverlay(corner: corner)
                    .transition(.opacity)
            } else if isHovered {
                compactHoverOverlay(corner: corner)
                    .transition(.opacity)
            }
        }
        .frame(width: side, height: side)
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(
                LinearGradient(
                    colors: [
                        Color.white.opacity(0.42),
                        accentColor.opacity(0.24 + 0.45 * manager.soundGlowStrength),
                        Color.white.opacity(0.14)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1.2
            )
            .allowsHitTesting(false)
        }
        .onHover { hovering in
            withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                isHovered = hovering
            }
        }
        .onTapGesture(count: 2) {
            manager.performHaptic()
            manager.setSurface(.floating, enabled: true)
            manager.setSurface(.compact, enabled: false)
        }
        .contextMenu {
            Button(L("Expand to Floating Player", "展開為懸浮播放器")) {
                manager.setSurface(.floating, enabled: true)
                manager.setSurface(.compact, enabled: false)
            }
            Button(manager.isCompactLyricsVisible ? L("Hide Lyrics", "隱藏歌詞") : L("Show Lyrics", "顯示歌詞")) {
                manager.isCompactLyricsVisible.toggle()
            }
            Divider()
            Button(L("Reset Window Positions", "重設視窗位置")) {
                MusicPlayerWindowCoordinator.shared.resetSavedPositions()
            }
        }
        .onChange(of: manager.settings.compactSize) { _, _ in
            onSizeChanged?()
        }
    }

    private func compactHoverOverlay(corner: CGFloat) -> some View {
        let compactBands: [Double] = {
            let b = manager.waveformBands
            return b.count >= 5 ? [b[2], b[5], b[8], b[11], b[14]] : b
        }()
        return ZStack {
            Color.black.opacity(0.46)
                .allowsHitTesting(false)

            VStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: manager.track.sourceApp.symbolName)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(accentColor)
                    if manager.settings.waveformEnabled && manager.track.playbackState.isPlaying {
                        MusicWaveformView(
                            bands: compactBands,
                            accent: .white.opacity(0.86),
                            height: 11,
                            barWidth: 1.8,
                            spacing: 1.4
                        )
                    }
                    Spacer()
                    Button {
                        manager.performHaptic()
                        manager.toggleLike()
                    } label: {
                        Image(systemName: manager.track.isLiked ? "heart.fill" : "heart")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(manager.track.isLiked ? Color.pink : .white.opacity(0.92))
                            .contentTransition(.symbolEffect(.replace))
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(Color.white.opacity(0.20)))
                    }
                    .buttonStyle(LiqoriaPressButtonStyle())
                    .help(L("Like Track", "喜愛曲目"))

                    Button {
                        manager.performHaptic()
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                            manager.isCompactLyricsVisible.toggle()
                        }
                    } label: {
                        Image(systemName: "quote.bubble.fill")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.white.opacity(0.95))
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(Color.white.opacity(0.20)))
                    }
                    .buttonStyle(LiqoriaPressButtonStyle())
                    .help(L("Show Lyrics", "顯示歌詞"))
                }

                Spacer(minLength: 0)

                VStack(spacing: 2) {
                    Text(manager.track.hasTrack ? manager.track.title : L("Nothing Playing", "目前沒有播放"))
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(manager.track.artist)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.76))
                        .lineLimit(1)
                }
                .allowsHitTesting(false)

                HStack(spacing: 12) {
                    Button { manager.previousTrack() } label: {
                        Image(systemName: "backward.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(LiqoriaPressButtonStyle())

                    Button { manager.playPause() } label: {
                        Image(systemName: manager.track.playbackState.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                            .contentTransition(.symbolEffect(.replace))
                            .frame(width: 32, height: 32)
                            .background(Circle().fill(accentColor.gradient))
                    }
                    .buttonStyle(LiqoriaPressButtonStyle())

                    Button { manager.nextTrack() } label: {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(LiqoriaPressButtonStyle())
                }

                MusicScrubberBar(
                    elapsed: manager.liveElapsed,
                    duration: manager.track.duration,
                    accent: accentColor,
                    trackBackground: Color.white.opacity(0.24),
                    showTimestamps: false,
                    timestampColor: .white.opacity(0.7)
                ) { seconds in
                    manager.seek(to: seconds)
                }
            }
            .padding(11)
        }
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
    }

    private func compactLyricsOverlay(corner: CGFloat) -> some View {
        ZStack {
            WindowDragHandleView()
            Color.black.opacity(0.46)
                .allowsHitTesting(false)

            VStack(spacing: 4) {
                if isHovered {
                    HStack {
                        Text(L("Lyrics", "歌詞"))
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(accentColor)
                        Spacer()
                        Button {
                            manager.refreshLyrics(force: true)
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(.white.opacity(0.85))
                                .frame(width: 20, height: 20)
                                .background(Circle().fill(Color.white.opacity(0.16)))
                        }
                        .buttonStyle(.plain)
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                manager.isCompactLyricsVisible = false
                            }
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(.white.opacity(0.85))
                                .frame(width: 20, height: 20)
                                .background(Circle().fill(Color.white.opacity(0.16)))
                        }
                        .buttonStyle(.plain)
                    }
                    .transition(.opacity)
                }

                SyncedLyricsContentView(
                    manager: manager,
                    accentColor: accentColor,
                    primaryText: .white,
                    secondaryText: .white.opacity(0.76),
                    largeTypography: false
                )
            }
            .padding(10)
        }
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
    }
}

// MARK: - 3. Dynamic Island / Notch Music Player

private struct CoolMacNotchShape: Shape {
    var topCornerRadius: CGFloat
    var bottomCornerRadius: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(topCornerRadius, bottomCornerRadius) }
        set {
            topCornerRadius = newValue.first
            bottomCornerRadius = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let topR = min(topCornerRadius, rect.width * 0.2, rect.height * 0.45)
        let botR = min(bottomCornerRadius, rect.width * 0.25, rect.height * 0.5)

        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + topR, y: rect.minY + topR),
            control: CGPoint(x: rect.minX + topR, y: rect.minY)
        )
        path.addLine(to: CGPoint(x: rect.minX + topR, y: rect.maxY - botR))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + topR + botR, y: rect.maxY),
            control: CGPoint(x: rect.minX + topR, y: rect.maxY)
        )
        path.addLine(to: CGPoint(x: rect.maxX - topR - botR, y: rect.maxY))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX - topR, y: rect.maxY - botR),
            control: CGPoint(x: rect.maxX - topR, y: rect.maxY)
        )
        path.addLine(to: CGPoint(x: rect.maxX - topR, y: rect.minY + topR))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY),
            control: CGPoint(x: rect.maxX - topR, y: rect.minY)
        )
        path.closeSubpath()
        return path
    }
}

public struct NotchMusicPlayerView: View {
    @Bindable public var manager: MusicPlayerManager
    @Bindable public var metrics: NotchScreenMetrics

    @State private var isHoveringNotch = false
    @State private var hoverTask: Task<Void, Never>?

    public init(
        manager: MusicPlayerManager,
        metrics: NotchScreenMetrics = NotchScreenMetrics()
    ) {
        self.manager = manager
        self.metrics = metrics
    }

    private var accentColor: Color {
        let rgb = manager.accentColorRGB
        return Color(red: rgb.0, green: rgb.1, blue: rgb.2)
    }

    private var compactBands: [Double] {
        let bands = manager.waveformBands
        guard bands.count >= 5 else { return bands }
        return [bands[2], bands[5], bands[8], bands[11], bands[14]]
    }

    private var openSpring: Animation {
        .spring(response: 0.40, dampingFraction: 0.80)
    }

    private var closeSpring: Animation {
        .spring(response: 0.42, dampingFraction: 1.0)
    }

    public var body: some View {
        let expanded = manager.isNotchExpanded
        let collapsedSize = metrics.collapsedSize
        let targetSize = expanded ? MusicPlayerWindowCoordinator.notchExpandedSize : collapsedSize
        let topR: CGFloat = expanded ? 18 : 6
        let botR: CGFloat = expanded ? 24 : 12
        let shape = CoolMacNotchShape(topCornerRadius: topR, bottomCornerRadius: botR)

        ZStack(alignment: .top) {
            VStack(spacing: 0) {
                ZStack(alignment: .top) {
                    shape.fill(Color.black)

                    if expanded {
                        if let artwork = manager.artworkImage {
                            Image(nsImage: artwork)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .blur(radius: 44)
                                .scaleEffect(1.3)
                                .opacity(0.20 + 0.14 * manager.soundGlowStrength)
                                .clipShape(shape)
                                .allowsHitTesting(false)
                        }
                        if manager.soundGlowStrength > 0.01 {
                            RadialGradient(
                                colors: [accentColor.opacity(0.32 * manager.soundGlowStrength), .clear],
                                center: .bottom,
                                startRadius: 8,
                                endRadius: 210
                            )
                            .clipShape(shape)
                            .allowsHitTesting(false)
                        }
                    }

                    if expanded {
                        expandedContent
                            .padding(.horizontal, topR)
                            .transition(.opacity)
                    } else {
                        collapsedContent
                            .padding(.horizontal, topR)
                            .transition(.opacity)
                    }
                }
                .frame(width: targetSize.width, height: targetSize.height, alignment: .top)
                .clipShape(shape)
                .overlay(alignment: .top) {
                    Rectangle()
                        .fill(Color.black)
                        .frame(height: 1)
                        .padding(.horizontal, topR)
                        .allowsHitTesting(false)
                }
                .overlay {
                    if expanded && manager.settings.notchShowOutline {
                        shape.stroke(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(0.18),
                                    accentColor.opacity(0.22 + 0.30 * manager.soundGlowStrength),
                                    Color.white.opacity(0.06)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 0.9
                        )
                        .allowsHitTesting(false)
                    }
                }
                .shadow(
                    color: Color.black.opacity(expanded ? 0.50 : 0.0),
                    radius: expanded ? 14 : 0,
                    y: expanded ? 6 : 0
                )
                .animation(expanded ? openSpring : closeSpring, value: expanded)
                .contentShape(shape)
                .onHover { hovering in
                    handleHover(hovering)
                }

                if !expanded {
                    Color.black.opacity(0.001)
                        .frame(width: collapsedSize.width, height: 6)
                        .onHover { hovering in
                            if hovering { handleHover(true) }
                        }
                }
            }
        }
        .frame(
            width: MusicPlayerWindowCoordinator.notchWindowSize.width,
            height: MusicPlayerWindowCoordinator.notchWindowSize.height,
            alignment: .top
        )
    }

    private func handleHover(_ hovering: Bool) {
        isHoveringNotch = hovering
        hoverTask?.cancel()
        hoverTask = nil

        if hovering {
            guard manager.settings.notchOpenOnHover, !manager.isNotchExpanded else { return }
            hoverTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(140))
                guard !Task.isCancelled, isHoveringNotch, !manager.isNotchExpanded else { return }
                withAnimation(openSpring) {
                    manager.isNotchExpanded = true
                }
            }
        } else {
            guard manager.isNotchExpanded else { return }
            hoverTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(220))
                guard !Task.isCancelled, !isHoveringNotch, manager.isNotchExpanded else { return }
                withAnimation(closeSpring) {
                    manager.isNotchExpanded = false
                }
            }
        }
    }

    private var collapsedContent: some View {
        let artSide = max(18, min(22, metrics.collapsedSize.height - 10))
        return HStack(spacing: 0) {
            MusicArtworkThumbnail(
                image: manager.artworkImage,
                sourceApp: manager.track.sourceApp,
                accent: accentColor,
                size: artSide,
                cornerRadius: 5,
                glowStrength: manager.soundGlowStrength,
                isPlaying: manager.track.playbackState.isPlaying
            )
            .padding(.leading, 8)

            Spacer(minLength: max(120, metrics.hardwareNotchWidth - 6))

            Group {
                if manager.settings.waveformEnabled {
                    MusicWaveformView(
                        bands: compactBands,
                        accent: accentColor.opacity(0.95),
                        height: 13,
                        barWidth: 2.0,
                        spacing: 1.8
                    )
                } else {
                    Image(systemName: manager.track.playbackState.isPlaying ? "waveform" : "music.note")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.88))
                }
            }
            .padding(.trailing, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture {
            hoverTask?.cancel()
            withAnimation(openSpring) {
                manager.isNotchExpanded = true
            }
        }
    }

    private var expandedContent: some View {
        let topClearance = max(metrics.hardwareNotchHeight, 32) + 6
        return VStack(spacing: 10) {
            HStack(spacing: 12) {
                MusicArtworkThumbnail(
                    image: manager.artworkImage,
                    sourceApp: manager.track.sourceApp,
                    accent: accentColor,
                    size: 52,
                    cornerRadius: 12,
                    glowStrength: manager.soundGlowStrength,
                    showSourceBadge: true,
                    isPlaying: manager.track.playbackState.isPlaying
                )

                VStack(alignment: .leading, spacing: 2) {
                    Text(manager.track.hasTrack ? manager.track.title : L("Not Playing", "目前沒有播放"))
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .contentTransition(.opacity)
                    Text(manager.track.hasTrack ? (manager.track.artist.isEmpty ? manager.track.sourceApp.displayName : manager.track.artist) : manager.track.sourceApp.displayName)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.68))
                        .lineLimit(1)
                        .contentTransition(.opacity)
                    if let upNext = manager.queue.first,
                       manager.track.duration > 20,
                       (manager.track.duration - manager.liveElapsed) <= 15,
                       (manager.track.duration - manager.liveElapsed) > 0 {
                        HStack(spacing: 4) {
                            Text(L("Up Next:", "下一首：")).foregroundStyle(accentColor)
                            Text(upNext.title).foregroundStyle(.white.opacity(0.92))
                        }
                        .font(.system(size: 10.5, weight: .semibold))
                        .lineLimit(1)
                        .transition(.opacity)
                    } else if let lyric = manager.activeLyricLine() {
                        Text(lyric.text)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.92))
                            .lineLimit(1)
                            .contentTransition(.opacity)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .animation(.easeInOut(duration: 0.22), value: manager.track.id)

                VStack(alignment: .trailing, spacing: 6) {
                    Button {
                        hoverTask?.cancel()
                        withAnimation(closeSpring) {
                            manager.isNotchExpanded = false
                        }
                    } label: {
                        Image(systemName: "chevron.up")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(.white.opacity(0.55))
                            .frame(width: 20, height: 18)
                            .background(Capsule().fill(Color.white.opacity(0.10)))
                    }
                    .buttonStyle(LiqoriaPressButtonStyle())
                    .help(L("Collapse Notch", "收合動態島"))

                    if manager.settings.waveformEnabled {
                        MusicWaveformView(
                            bands: compactBands,
                            accent: accentColor.opacity(0.95),
                            height: 15,
                            barWidth: 2.2,
                            spacing: 1.8
                        )
                    }
                }
            }

            MusicScrubberBar(
                elapsed: manager.liveElapsed,
                duration: manager.track.duration,
                accent: .white.opacity(0.92),
                trackBackground: Color.white.opacity(0.22),
                showTimestamps: true,
                timestampColor: .white.opacity(0.62),
                showRemainingTime: true,
                timestampsAbove: true
            ) { seconds in
                manager.seek(to: seconds)
            }

            HStack(spacing: 22) {
                Button { manager.toggleLike() } label: {
                    Image(systemName: manager.track.isLiked ? "heart.fill" : "heart")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(manager.track.isLiked ? Color.pink : .white.opacity(0.74))
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 26, height: 26)
                }
                .buttonStyle(LiqoriaPressButtonStyle())

                Button { manager.previousTrack() } label: {
                    Image(systemName: "backward.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.92))
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(LiqoriaPressButtonStyle())

                Button { manager.playPause() } label: {
                    Image(systemName: manager.track.playbackState.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(.white)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 36, height: 30)
                }
                .buttonStyle(LiqoriaPressButtonStyle())

                Button { manager.nextTrack() } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.92))
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(LiqoriaPressButtonStyle())

                Button {
                    manager.toggleSurface(.lyrics)
                } label: {
                    Image(systemName: manager.settings.isSurfaceEnabled(.lyrics) ? "quote.bubble.fill" : "quote.bubble")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(manager.settings.isSurfaceEnabled(.lyrics) ? accentColor : .white.opacity(0.78))
                        .frame(width: 26, height: 26)
                }
                .buttonStyle(LiqoriaPressButtonStyle())
                .help(L("Floating Lyrics", "獨立浮動歌詞"))
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, topClearance)
        .padding(.bottom, 12)
    }
}

// MARK: - 4. Dock-Anchored Music Player Pill

public struct DockMusicPlayerView: View {
    @Bindable public var manager: MusicPlayerManager
    public var hostedInNativeGlassPanel: Bool = false

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered = false

    public init(manager: MusicPlayerManager, hostedInNativeGlassPanel: Bool = false) {
        self.manager = manager
        self.hostedInNativeGlassPanel = hostedInNativeGlassPanel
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
        isDarkSurface ? .white.opacity(0.68) : Color(white: 0.42)
    }

    private var miniBands: [Double] {
        let bands = manager.waveformBands
        guard bands.count >= 5 else { return bands }
        return [bands[2], bands[5], bands[8], bands[11], bands[13]]
    }

    private var progressFraction: Double {
        guard manager.track.duration > 0 else { return 0 }
        return min(max(manager.liveElapsed / manager.track.duration, 0), 1)
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            HStack(spacing: 10) {
                Button {
                    manager.openActiveSourceApp()
                } label: {
                    MusicArtworkThumbnail(
                        image: manager.artworkImage,
                        sourceApp: manager.track.sourceApp,
                        accent: accentColor,
                        size: 32,
                        cornerRadius: 8,
                        glowStrength: manager.soundGlowStrength,
                        isPlaying: manager.track.playbackState.isPlaying
                    )
                }
                .buttonStyle(LiqoriaPressButtonStyle(pressedScale: 0.92))
                .help(L("Open Source App", "開啟音樂應用程式"))

                if isHovered {
                    HStack(spacing: 10) {
                        Button { manager.performHaptic(); manager.previousTrack() } label: {
                            Image(systemName: "backward.fill")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(primaryText.opacity(0.86))
                                .frame(width: 24, height: 24)
                        }
                        .buttonStyle(LiqoriaPressButtonStyle())

                        Button { manager.performHaptic(); manager.playPause() } label: {
                            Image(systemName: manager.track.playbackState.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(primaryText)
                                .contentTransition(.symbolEffect(.replace))
                                .frame(width: 28, height: 28)
                                .background(Circle().fill(primaryText.opacity(0.10)))
                        }
                        .buttonStyle(LiqoriaPressButtonStyle())

                        Button { manager.performHaptic(); manager.nextTrack() } label: {
                            Image(systemName: "forward.fill")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(primaryText.opacity(0.86))
                                .frame(width: 24, height: 24)
                        }
                        .buttonStyle(LiqoriaPressButtonStyle())
                    }
                    .frame(maxWidth: .infinity)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))

                    Button {
                        manager.performHaptic()
                        manager.toggleLike()
                    } label: {
                        Image(systemName: manager.track.isLiked ? "heart.fill" : "heart")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(manager.track.isLiked ? Color.pink : secondaryText)
                            .contentTransition(.symbolEffect(.replace))
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(primaryText.opacity(0.08)))
                    }
                    .buttonStyle(LiqoriaPressButtonStyle())
                    .help(L("Like Track", "喜愛曲目"))

                    Button {
                        manager.performHaptic()
                        manager.toggleSurface(.lyrics)
                    } label: {
                        Image(systemName: manager.settings.isSurfaceEnabled(.lyrics) ? "quote.bubble.fill" : "quote.bubble")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(manager.settings.isSurfaceEnabled(.lyrics) ? accentColor : secondaryText)
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(primaryText.opacity(0.08)))
                    }
                    .buttonStyle(LiqoriaPressButtonStyle())
                    .help(L("Floating Lyrics", "獨立浮動歌詞"))
                } else {
                    VStack(alignment: .leading, spacing: 1.5) {
                        Text(manager.track.hasTrack ? manager.track.title : L("Not Playing", "目前沒有播放"))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(primaryText)
                            .lineLimit(1)
                            .contentTransition(.opacity)
                        Text(manager.track.hasTrack ? (manager.track.artist.isEmpty ? manager.track.sourceApp.displayName : manager.track.artist) : manager.track.sourceApp.displayName)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(secondaryText)
                            .lineLimit(1)
                            .contentTransition(.opacity)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .animation(.easeInOut(duration: 0.22), value: manager.track.id)
                    .transition(.opacity)
                    .allowsHitTesting(false)

                    Group {
                        if manager.settings.waveformEnabled && manager.track.playbackState.isPlaying {
                            MusicWaveformView(
                                bands: miniBands,
                                accent: accentColor.opacity(0.92),
                                height: 14,
                                barWidth: 2,
                                spacing: 1.8
                            )
                        } else {
                            Image(systemName: "waveform")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(secondaryText.opacity(0.75))
                        }
                    }
                    .padding(.trailing, 2)
                    .allowsHitTesting(false)
                }
            }
            .padding(.horizontal, 10)
            .frame(width: MusicPlayerWindowCoordinator.dockSize.width, height: MusicPlayerWindowCoordinator.dockSize.height)

            if manager.track.duration > 0 {
                GeometryReader { geo in
                    let w = max(0, geo.size.width * progressFraction)
                    Capsule(style: .continuous)
                        .fill(accentColor.opacity(isHovered ? 0.85 : 0.55))
                        .frame(width: w, height: 2)
                        .animation(.linear(duration: 0.1), value: progressFraction)
                }
                .frame(height: 2)
                .padding(.horizontal, 16)
                .padding(.bottom, 1.5)
                .allowsHitTesting(false)
            }
        }
        .frame(width: MusicPlayerWindowCoordinator.dockSize.width, height: MusicPlayerWindowCoordinator.dockSize.height)
        .liquidGlassSurface(
            style: manager.settings.visualStyle,
            accentRGB: manager.accentColorRGB,
            glowStrength: manager.soundGlowStrength,
            cornerRadius: 16,
            interactive: true,
            draggable: true,
            hostedInNativeGlassPanel: hostedInNativeGlassPanel
        )
        .contextMenu {
            Button(L("Reset Window Positions", "重設視窗位置")) {
                MusicPlayerWindowCoordinator.shared.resetSavedPositions()
            }
        }
        .onHover { hovering in
            withAnimation(.spring(response: 0.26, dampingFraction: 0.82)) {
                isHovered = hovering
            }
        }
    }
}

// MARK: - 5. Standalone Draggable Floating Lyrics Window

public struct FloatingLyricsWindowView: View {
    @Bindable public var manager: MusicPlayerManager
    public var hostedInNativeGlassPanel: Bool = false
    @Environment(\.colorScheme) private var colorScheme

    public init(manager: MusicPlayerManager, hostedInNativeGlassPanel: Bool = false) {
        self.manager = manager
        self.hostedInNativeGlassPanel = hostedInNativeGlassPanel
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
        isDarkSurface ? .white.opacity(0.65) : Color(white: 0.44)
    }

    public var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                MusicArtworkThumbnail(
                    image: manager.artworkImage,
                    sourceApp: manager.track.sourceApp,
                    accent: accentColor,
                    size: 38,
                    cornerRadius: 9,
                    glowStrength: manager.soundGlowStrength,
                    showSourceBadge: true,
                    isPlaying: manager.track.playbackState.isPlaying
                )
                .allowsHitTesting(false)

                VStack(alignment: .leading, spacing: 1.5) {
                    Text(manager.track.hasTrack ? manager.track.title : L("Synced Lyrics", "同步歌詞"))
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(primaryText)
                        .lineLimit(1)
                    Text(manager.track.hasTrack ? (manager.track.artist.isEmpty ? manager.track.sourceApp.displayName : manager.track.artist) : L("Waiting for playback…", "等待音樂播放…"))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(secondaryText)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .allowsHitTesting(false)

                Button {
                    manager.refreshLyrics(force: true)
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(secondaryText)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(primaryText.opacity(0.08)))
                }
                .buttonStyle(LiqoriaPressButtonStyle())
                .help(L("Reload Lyrics", "重新載入歌詞"))

                Button {
                    manager.setSurface(.lyrics, enabled: false)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(secondaryText)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(primaryText.opacity(0.08)))
                }
                .buttonStyle(LiqoriaPressButtonStyle())
                .help(L("Close Lyrics Window", "關閉歌詞視窗"))
            }

            Divider().opacity(0.16)

            SyncedLyricsContentView(
                manager: manager,
                accentColor: accentColor,
                primaryText: primaryText,
                secondaryText: secondaryText,
                largeTypography: true,
                fontScale: manager.settings.lyricsFontScale
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(16)
        .frame(
            width: MusicPlayerWindowCoordinator.lyricsWindowSize.width,
            height: MusicPlayerWindowCoordinator.lyricsWindowSize.height
        )
        .liquidGlassSurface(
            style: manager.settings.visualStyle,
            accentRGB: manager.accentColorRGB,
            glowStrength: manager.soundGlowStrength,
            cornerRadius: 34,
            interactive: true,
            draggable: true,
            ambientArtwork: manager.artworkImage,
            hostedInNativeGlassPanel: hostedInNativeGlassPanel
        )
        .onAppear {
            manager.refreshLyrics()
        }
    }
}

// MARK: - 6. Full-Screen Lock Screen Music Player

private enum LockScreenDisplayMode: Equatable {
    case collapsed
    case fullArtwork
    case lyrics
    case queue

    var isSplitMode: Bool {
        self == .lyrics || self == .queue
    }
}

public struct LockScreenMusicPlayerView: View {
    @Bindable public var manager: MusicPlayerManager
    public let isPreview: Bool

    @State private var displayMode: LockScreenDisplayMode = .collapsed
    @State private var showQueueHistory: Bool = false
    @State private var ambientPulse: Bool = false
    @State private var isArtworkHovered: Bool = false
    @Namespace private var lockPillNamespace
    @Namespace private var lockQueueTabNamespace
    @Namespace private var lockCardNamespace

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
            let isSplitMode = displayMode.isSplitMode && geo.size.width >= 820
            let splitArtSize: CGFloat = min(330, max(240, min(geo.size.width * 0.25, geo.size.height * 0.37)))

            ZStack {
                if displayMode == .collapsed {
                    if isPreview {
                        previewWallpaperBackdrop(size: geo.size)
                            .transition(.opacity)
                    }
                } else {
                    lockScreenBackdrop(size: geo.size, isSplitMode: isSplitMode)
                        .transition(.opacity)
                }

                VStack(spacing: 0) {
                    if displayMode == .collapsed {
                        if isPreview && manager.settings.lockScreenShowClock {
                            lockScreenLargeClockHeader
                                .padding(.top, max(52, geo.size.height * 0.08))
                                .transition(.opacity.combined(with: .scale(scale: 0.96)))
                        }
                        Spacer()
                        compactNotificationBar(showThumbnail: true)
                            .padding(.bottom, max(62, geo.size.height * 0.085))
                            .transition(.asymmetric(
                                insertion: .move(edge: .bottom).combined(with: .scale(scale: 0.95)).combined(with: .opacity),
                                removal: .scale(scale: 0.96).combined(with: .opacity)
                            ))
                        if isPreview {
                            Text(L("Touch ID or Enter Password", "Touch ID 或輸入密碼"))
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.white.opacity(0.68))
                                .padding(.bottom, 22)
                        }
                    } else if isSplitMode {
                        if manager.settings.lockScreenShowClock {
                            lockScreenCompactClockHeader
                                .padding(.top, 34)
                                .transition(.opacity)
                        } else {
                            Spacer().frame(height: 34)
                        }
                        Spacer(minLength: 16)
                        HStack(alignment: .center, spacing: min(72, geo.size.width * 0.055)) {
                            leftSplitPlayerColumn(artSize: splitArtSize)
                                .frame(width: splitArtSize)
                                .transition(.asymmetric(
                                    insertion: .move(edge: .leading).combined(with: .opacity),
                                    removal: .opacity
                                ))

                            rightSplitPanel(height: min(560, geo.size.height * 0.64))
                                .frame(maxWidth: 520)
                                .transition(.asymmetric(
                                    insertion: .move(edge: .trailing).combined(with: .opacity),
                                    removal: .opacity
                                ))
                        }
                        .padding(.horizontal, max(44, geo.size.width * 0.06))
                        Spacer(minLength: 42)
                    } else {
                        if manager.settings.lockScreenShowClock {
                            if manager.settings.lockScreenCompactClock {
                                lockScreenCompactClockHeader
                                    .padding(.top, 34)
                            } else {
                                lockScreenCompactClockHeader
                                    .padding(.top, 34)
                            }
                        } else {
                            Spacer().frame(height: 34)
                        }
                        Spacer()
                        compactNotificationBar(showThumbnail: false)
                            .padding(.bottom, max(54, geo.size.height * 0.075))
                            .transition(.asymmetric(
                                insertion: .scale(scale: 0.95).combined(with: .opacity),
                                removal: .scale(scale: 0.95).combined(with: .opacity)
                            ))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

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

                // Bottom-right floating Liquid Glass double-button pill (Lyrics + Queue)
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        lockScreenDoubleButtons
                            .padding(.trailing, 28)
                            .padding(.bottom, 26)
                    }
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .animation(.spring(response: 0.44, dampingFraction: 0.84), value: displayMode)
        }
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
        .onAppear {
            displayMode = .collapsed
            if manager.settings.lockScreenShowLyrics {
                manager.refreshLyrics()
            }
            withAnimation(.easeInOut(duration: 8.5).repeatForever(autoreverses: true)) {
                ambientPulse = true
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
                if isSplitMode {
                    Image(nsImage: artwork)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: size.width, height: size.height)
                        .blur(radius: 78)
                        .scaleEffect(ambientPulse ? 1.24 : 1.16)
                        .saturation(1.36)
                        .opacity(0.72)
                        .clipped()
                        .id("blur_\(ObjectIdentifier(artwork))")
                        .transition(.opacity)
                } else {
                    Image(nsImage: artwork)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: size.width, height: size.height)
                        .scaleEffect(ambientPulse ? 1.035 : 1.0)
                        .clipped()
                        .id("full_\(ObjectIdentifier(artwork))")
                        .transition(.opacity)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            manager.performHaptic(.alignment)
                            withAnimation(.spring(response: 0.44, dampingFraction: 0.84)) {
                                displayMode = .collapsed
                            }
                        }
                }
            } else {
                LinearGradient(
                    colors: [accentColor.opacity(0.46), Color(red: 0.05, green: 0.06, blue: 0.10)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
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
                    : [Color.black.opacity(0.28), Color.black.opacity(0.05), Color.black.opacity(0.36)],
                startPoint: .top,
                endPoint: .bottom
            )
            .allowsHitTesting(false)
        }
        .animation(.easeInOut(duration: 0.45), value: isSplitMode)
    }

    // MARK: - Clock Headers

    private var lockScreenCompactClockHeader: some View {
        TimelineView(.periodic(from: .now, by: 1.0)) { context in
            HStack(spacing: 8) {
                Text(context.date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits)))
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(.white.opacity(0.95))
                Text(context.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.76))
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
                Text(context.date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits)))
                    .font(.system(size: 86, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(.white.opacity(0.92))
                    .shadow(color: Color.black.opacity(0.26), radius: 14, y: 4)
            }
        }
    }

    // MARK: - Compact Notification-Style Glass Player Bar (.collapsed & .fullArtwork)

    private func compactNotificationBar(showThumbnail: Bool) -> some View {
        VStack(spacing: 11) {
            HStack(alignment: .center, spacing: 12) {
                if showThumbnail {
                    Button {
                        manager.performHaptic(.generic)
                        withAnimation(.spring(response: 0.44, dampingFraction: 0.84)) {
                            displayMode = .fullArtwork
                        }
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
                    withAnimation(.spring(response: 0.44, dampingFraction: 0.84)) {
                        displayMode = .collapsed
                    }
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
                elapsed: manager.liveElapsed,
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

            HStack(spacing: 30) {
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
        .matchedGeometryEffect(id: "lockCompactCard", in: lockCardNamespace)
        .contextMenu { lockScreenContextMenu }
    }

    // MARK: - Mode .lyrics / .queue: Left Borderless Player Column

    private func leftSplitPlayerColumn(artSize: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 20) {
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
                    elapsed: manager.liveElapsed,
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
                        Image(systemName: "speaker.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.62))
                        Slider(
                            value: Binding(
                                get: { manager.track.volume },
                                set: { manager.setVolume($0) }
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
        if displayMode == .queue {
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
                        Image(systemName: showQueueHistory ? "clock.arrow.circlepath" : "music.note.list")
                            .font(.system(size: 26, weight: .medium))
                            .foregroundStyle(.white.opacity(0.45))
                        Text(showQueueHistory ? L("No listening history yet", "尚無播放記錄") : L("Queue is empty", "待播清單為空"))
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.white.opacity(0.62))
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        LazyVStack(spacing: 8) {
                            ForEach(items) { item in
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
                                }
                                .buttonStyle(LiqoriaPressButtonStyle(pressedScale: 0.97, hoverScale: 1.015))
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

    // MARK: - Bottom-Right Floating Liquid Glass Double-Button Pill (Liqoria LockScreenDoubleButtons)

    private var lockScreenDoubleButtons: some View {
        let pillContent = HStack(spacing: 4) {
            Button {
                withAnimation(.spring(response: 0.44, dampingFraction: 0.84)) {
                    displayMode = (displayMode == .lyrics) ? .collapsed : .lyrics
                    if displayMode == .lyrics {
                        manager.refreshLyrics()
                    }
                }
            } label: {
                Image(systemName: "quote.bubble")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(displayMode == .lyrics ? Color.black.opacity(0.88) : .white.opacity(0.90))
                    .frame(width: 36, height: 32)
                    .background {
                        if displayMode == .lyrics {
                            Circle()
                                .fill(Color.white.opacity(0.92))
                                .matchedGeometryEffect(id: "lockDoublePillActive", in: lockPillNamespace)
                        }
                    }
            }
            .buttonStyle(LiqoriaPressButtonStyle(pressedScale: 0.90, hoverScale: 1.05))
            .help(L("Toggle Lyrics", "切換歌詞"))

            Button {
                withAnimation(.spring(response: 0.44, dampingFraction: 0.84)) {
                    displayMode = (displayMode == .queue) ? .collapsed : .queue
                }
            } label: {
                Image(systemName: "list.bullet")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(displayMode == .queue ? Color.black.opacity(0.88) : .white.opacity(0.90))
                    .frame(width: 36, height: 32)
                    .background {
                        if displayMode == .queue {
                            Circle()
                                .fill(Color.white.opacity(0.92))
                                .matchedGeometryEffect(id: "lockDoublePillActive", in: lockPillNamespace)
                        }
                    }
            }
            .buttonStyle(LiqoriaPressButtonStyle(pressedScale: 0.90, hoverScale: 1.05))
            .help(L("Toggle Playing Next", "切換接下來播放"))
        }
        .padding(5)

        return Group {
            if #available(macOS 26.0, *) {
                pillContent
                    .glassEffect(.regular.interactive(), in: Capsule(style: .continuous))
                    .overlay(Capsule(style: .continuous).strokeBorder(Color.white.opacity(0.32), lineWidth: 0.85))
            } else {
                pillContent
                    .background(Capsule(style: .continuous).fill(Color.white.opacity(0.16)))
                    .overlay(Capsule(style: .continuous).strokeBorder(Color.white.opacity(0.30), lineWidth: 0.85))
            }
        }
        .shadow(color: Color.black.opacity(0.28), radius: 14, y: 6)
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
