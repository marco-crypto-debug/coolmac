import AppKit
import Observation
import SwiftUI

private final class KeyableDashboardWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

@MainActor
public final class DashboardWindowController: NSObject, NSWindowDelegate {
    private let viewModel: FanViewModel
    public private(set) var window: NSWindow?

    public init(viewModel: FanViewModel) {
        self.viewModel = viewModel
        super.init()
    }

    public func show(section: DashboardSection? = nil) {
        // Strictly preserve .accessory policy so no Dock icon ever appears
        if NSApplication.shared.activationPolicy() != .accessory {
            NSApplication.shared.setActivationPolicy(.accessory)
        }

        if let section {
            viewModel.selectedDashboardSection = section
        }

        let win = window ?? makeWindow()
        self.window = win

        if win.contentViewController == nil {
            let hosting = NSHostingController(rootView: DashboardView(viewModel: viewModel))
            win.contentViewController = hosting
        }

        if win.isMiniaturized {
            win.deminiaturize(nil)
        }

        viewModel.setDashboardVisible(true)
        NSApplication.shared.activate()
        win.makeKeyAndOrderFront(nil)
        win.orderFrontRegardless()
    }

    private func makeWindow() -> NSWindow {
        let contentRect = NSRect(x: 0, y: 0, width: 960, height: 740)
        let styleMask: NSWindow.StyleMask = [
            .titled,
            .closable,
            .miniaturizable,
            .resizable,
            .fullSizeContentView
        ]
        let win = KeyableDashboardWindow(
            contentRect: contentRect,
            styleMask: styleMask,
            backing: .buffered,
            defer: false
        )
        win.title = "CoolMac"
        win.isOpaque = false
        win.backgroundColor = .clear
        win.titlebarAppearsTransparent = true
        win.titleVisibility = .hidden
        win.isMovableByWindowBackground = false
        win.isReleasedWhenClosed = false
        win.isRestorable = false
        win.minSize = NSSize(width: 880, height: 650)
        win.delegate = self
        win.center()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleWindowOcclusionChange(_:)),
            name: NSWindow.didChangeOcclusionStateNotification,
            object: win
        )

        return win
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    public func windowWillClose(_ notification: Notification) {
        viewModel.setDashboardVisible(false)
        let closingWindow = self.window
        DispatchQueue.main.async {
            if closingWindow?.isVisible == false {
                closingWindow?.contentViewController = nil
            }
        }
    }

    public func windowDidMiniaturize(_ notification: Notification) {
        viewModel.setDashboardVisible(false)
    }

    public func windowDidDeminiaturize(_ notification: Notification) {
        viewModel.setDashboardVisible(true)
    }

    public func windowDidChangeOcclusionState(_ notification: Notification) {
        handleWindowOcclusionChange(notification)
    }

    @objc private func handleWindowOcclusionChange(_ notification: Notification) {
        guard let win = (notification.object as? NSWindow) ?? window else { return }
        let isVisibleAndUnoccluded = win.isVisible && win.occlusionState.contains(.visible)
        viewModel.setDashboardVisible(isVisibleAndUnoccluded)
    }
}

private struct MenuBarButtonPresentationState: Equatable {
    var showIcon: Bool
    var iconStyle: MenuBarIconStyle
    var trioKey: TrioIconRenderKey?
    var labelText: String
    var classicFanDegreesPerSecond: Int
    var backingScaleFactor: CGFloat
}

@MainActor
public final class StatusBarController: NSObject, NSPopoverDelegate {
    private static let spinFrameCount = 36
    private static var cachedSpinFrames: [NSImage] = []

    private let viewModel: FanViewModel
    private let onOpenDashboard: @MainActor (DashboardSection?) -> Void
    private let statusItem: NSStatusItem
    private let popover: NSPopover

    public var statusItemButton: NSStatusBarButton? {
        statusItem.button
    }

    public var isPopoverShown: Bool {
        popover.isShown || viewModel.isPopoverVisible
    }

    private var lastPresentedState: MenuBarButtonPresentationState?
    private var screenSleepObserver: NSObjectProtocol?
    private var screenWakeObserver: NSObjectProtocol?
    private var systemSleepObserver: NSObjectProtocol?
    private var systemWakeObserver: NSObjectProtocol?
    private var screenParametersObserver: NSObjectProtocol?
    private var backingPropertiesObserver: NSObjectProtocol?
    private var windowOcclusionObserver: NSObjectProtocol?
    private var secondaryClickRecognizer: NSClickGestureRecognizer?
    private var trackingArea: NSTrackingArea?
    private var isClosingFromStatusItemClick = false
    private var lastCloseFromStatusButtonClickUptime: TimeInterval = 0
    private var isScreenSleeping = false
    private var isObserving = true
    private var isObservationRegistered = false
    private var isMouseHovered = false

    private var fanSpinTimer: Timer?
    private var fanSpinInterval: TimeInterval = 0
    private var currentSpinDegreesPerSecond: Double = 0
    private var currentSpinAngle: Double = 0
    private var lastSpinTickTime: TimeInterval = 0
    private var lastRenderedSpinBucket: Int = 0

    public init(
        viewModel: FanViewModel,
        onOpenDashboard: @escaping @MainActor (DashboardSection?) -> Void
    ) {
        self.viewModel = viewModel
        self.onOpenDashboard = onOpenDashboard
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.popover = NSPopover()
        super.init()

        popover.behavior = .transient
        popover.animates = false
        popover.delegate = self

        configureStatusButton()
        setupScreenSleepObservers()
        setupDisplayObservers()
        observeAndRenderMenuBarButton()
    }

    public func invalidate() {
        isObserving = false
        isObservationRegistered = false
        stopFanSpinTimer()
        removeScreenSleepObservers()
        removeDisplayObservers()
        if let gr = secondaryClickRecognizer, let button = statusItem.button {
            button.removeGestureRecognizer(gr)
            secondaryClickRecognizer = nil
        }
        if let ta = trackingArea, let button = statusItem.button {
            button.removeTrackingArea(ta)
            trackingArea = nil
        }
        popover.contentViewController = nil
        NSStatusBar.system.removeStatusItem(statusItem)
    }

    private static let menuBarFont = NSFont.monospacedDigitSystemFont(ofSize: 12.5, weight: .medium)

    private func configureStatusButton() {
        guard let button = statusItem.button else { return }
        statusItem.length = NSStatusItem.variableLength
        button.wantsLayer = false
        if let layer = button.layer {
            layer.removeAllAnimations()
            layer.transform = CATransform3DIdentity
        }
        button.target = self
        button.action = #selector(handleStatusBarClick(_:))
        button.sendAction(on: [.leftMouseUp])
        button.imageHugsTitle = true
        button.imageScaling = .scaleNone
        button.lineBreakMode = .byClipping
        button.font = Self.menuBarFont
        button.toolTip = "CoolMac"

        if let cell = button.cell as? NSButtonCell {
            cell.wraps = false
            cell.isScrollable = true
            cell.lineBreakMode = .byClipping
            cell.truncatesLastVisibleLine = false
            cell.font = Self.menuBarFont
        }

        button.setContentCompressionResistancePriority(.required, for: .horizontal)
        button.setContentCompressionResistancePriority(.required, for: .vertical)
        button.setContentHuggingPriority(.defaultLow, for: .horizontal)
        button.setContentHuggingPriority(.defaultLow, for: .vertical)

        let gr = NSClickGestureRecognizer(target: self, action: #selector(handleSecondaryClick(_:)))
        gr.buttonMask = 0x2
        button.addGestureRecognizer(gr)
        self.secondaryClickRecognizer = gr

        let ta = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        button.addTrackingArea(ta)
        self.trackingArea = ta
    }

    @objc public func mouseEntered(with event: NSEvent) {
        isMouseHovered = true
        if let state = lastPresentedState, state.showIcon, state.iconStyle == .fanBlades {
            updateFanSpinTimer(degreesPerSecond: Double(state.classicFanDegreesPerSecond))
        }
    }

    @objc public func mouseExited(with event: NSEvent) {
        isMouseHovered = false
        if !isPopoverShown && !viewModel.isAnyUIVisible {
            stopFanSpinTimer()
        }
    }

    @objc private func handleSecondaryClick(_ recognizer: NSClickGestureRecognizer) {
        guard recognizer.state == .ended, let button = statusItem.button else { return }
        closePopover()
        presentContextMenu(from: button)
    }

    func isClickOnStatusButton(event: NSEvent? = nil) -> Bool {
        guard let button = statusItem.button, let window = button.window else { return false }
        let effEvent = event ?? NSApplication.shared.currentEvent
        if let effEvent {
            let isSameWindow = (effEvent.window === window) || (effEvent.windowNumber != 0 && effEvent.windowNumber == window.windowNumber)
            if isSameWindow {
                return true
            }
        }
        let mouseLoc = NSEvent.mouseLocation
        let buttonScreenRect = window.convertToScreen(button.convert(button.bounds, to: nil))
        if buttonScreenRect.insetBy(dx: -6, dy: -6).contains(mouseLoc) {
            return true
        }
        if window.frame.insetBy(dx: -4, dy: -4).contains(mouseLoc) {
            return true
        }
        return false
    }

    private func buildCurrentMenuBarButtonState() -> MenuBarButtonPresentationState {
        let currentScale = statusItem.button?.window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
        let settings = viewModel.menuBarSettings
        let label = viewModel.menuBarLabelText
        let trioPointSize = CGFloat(min(MenuBarDisplaySettings.maxTrioIconPointSize, max(MenuBarDisplaySettings.minTrioIconPointSize, settings.trioIconPointSize)))
        let trioKey: TrioIconRenderKey? = (settings.showIcon && settings.iconStyle == .trioRing)
            ? TrioMenuBarIconRenderer.makeKey(
                pointSize: trioPointSize,
                isDarkAppearance: false,
                settings: settings,
                battery: viewModel.batteryState,
                power: viewModel.powerTelemetry,
                fanPercentage: viewModel.averageFanPercentage,
                isManualOverride: viewModel.isManualOrCurveOverride,
                isChargeHeldByLimiter: false
            )
            : nil
        let degPerSec: Int = (settings.showIcon && settings.iconStyle == .fanBlades)
            ? Int(round(FanSpinPhysics.degreesPerSecond(
                rpm: viewModel.averageRPM,
                minRPM: viewModel.averageMinRPM,
                maxRPM: viewModel.averageMaxRPM
            )))
            : 0
        return MenuBarButtonPresentationState(
            showIcon: settings.showIcon,
            iconStyle: settings.iconStyle,
            trioKey: trioKey,
            labelText: label,
            classicFanDegreesPerSecond: degPerSec,
            backingScaleFactor: currentScale
        )
    }

    private func observeAndRenderMenuBarButton() {
        guard isObserving, !isScreenSleeping else { return }

        // Prevent duplicate withObservationTracking chains from stacking on wake/display notifications.
        if isObservationRegistered {
            applyButtonStateIfChanged(buildCurrentMenuBarButtonState())
            return
        }

        isObservationRegistered = true
        let state: MenuBarButtonPresentationState = withObservationTracking {
            buildCurrentMenuBarButtonState()
        } onChange: { [weak self] in
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.isObservationRegistered = false
                self.observeAndRenderMenuBarButton()
            }
        }

        applyButtonStateIfChanged(state)
    }

    private func updateButtonTitle(text: String, hasIcon: Bool) {
        guard let button = statusItem.button else { return }
        button.lineBreakMode = .byClipping
        if text.isEmpty {
            button.attributedTitle = NSAttributedString()
            button.title = ""
            button.imagePosition = hasIcon ? .imageOnly : .noImage
            button.alignment = .center
            statusItem.length = NSStatusItem.variableLength
            button.needsLayout = true
            button.needsDisplay = true
            return
        }

        let fullText = hasIcon ? " " + text : text
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = hasIcon ? .natural : .center
        paragraphStyle.lineBreakMode = .byClipping
        paragraphStyle.allowsDefaultTighteningForTruncation = false
        paragraphStyle.minimumLineHeight = Self.menuBarFont.pointSize
        paragraphStyle.maximumLineHeight = Self.menuBarFont.pointSize
        paragraphStyle.lineSpacing = 0
        paragraphStyle.paragraphSpacing = 0

        let attrTitle = NSAttributedString(
            string: fullText,
            attributes: [
                .font: Self.menuBarFont,
                .paragraphStyle: paragraphStyle,
                .baselineOffset: 0
            ]
        )
        button.attributedTitle = attrTitle
        button.font = Self.menuBarFont
        button.alignment = hasIcon ? .natural : .center
        if let cell = button.cell as? NSButtonCell {
            cell.wraps = false
            cell.isScrollable = true
            cell.lineBreakMode = .byClipping
            cell.truncatesLastVisibleLine = false
            cell.font = Self.menuBarFont
        }
        button.imagePosition = hasIcon ? .imageLeading : .noImage

        // Explicitly size statusItem.length from the measured monospaced-digit attributed title
        // (+ icon width + symmetric horizontal pill padding) so the macOS menu bar selection pill
        // never clips or lets trailing characters like "%" overflow past the right edge.
        let textWidth = ceil(attrTitle.size().width)
        let iconWidth: CGFloat = hasIcon ? ceil(button.image?.size.width ?? 22.0) : 0.0
        let horizontalPadding: CGFloat = hasIcon ? 20.0 : 18.0
        let desiredLength = ceil(iconWidth + textWidth + horizontalPadding)
        if abs(statusItem.length - desiredLength) > 0.5 {
            statusItem.length = desiredLength
        }

        button.needsLayout = true
        button.needsDisplay = true
    }

    private func applyButtonStateIfChanged(_ state: MenuBarButtonPresentationState) {
        guard state != lastPresentedState, let button = statusItem.button else { return }
        lastPresentedState = state

        let scale = state.backingScaleFactor

        if state.showIcon {
            let iconImage: NSImage?
            switch state.iconStyle {
            case .trioRing:
                stopFanSpinTimer()
                if let key = state.trioKey {
                    iconImage = TrioMenuBarIconRenderer.renderDynamicMenuBarImage(baseKey: key, scaleFactor: scale)
                } else {
                    iconImage = classicFanSymbolImage(bucket: 0)
                }
            case .fanBlades:
                iconImage = classicFanSymbolImage(bucket: lastRenderedSpinBucket)
                updateFanSpinTimer(degreesPerSecond: Double(state.classicFanDegreesPerSecond))
            }

            button.image = iconImage
            updateButtonTitle(text: state.labelText, hasIcon: true)
        } else {
            stopFanSpinTimer()
            button.image = nil
            let text = state.labelText.isEmpty ? "Fan" : state.labelText
            updateButtonTitle(text: text, hasIcon: false)
        }

        if let layer = button.layer {
            layer.removeAllAnimations()
            layer.transform = CATransform3DIdentity
        }

        if isPopoverShown {
            button.isHighlighted = true
        }
    }

    private func setupScreenSleepObservers() {
        screenSleepObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.screensDidSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self = self else { return }
                self.isScreenSleeping = true
                self.stopFanSpinTimer()
            }
        }

        screenWakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.screensDidWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self = self else { return }
                self.isScreenSleeping = false
                self.observeAndRenderMenuBarButton()
            }
        }

        systemSleepObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self = self else { return }
                self.isScreenSleeping = true
                self.stopFanSpinTimer()
            }
        }

        systemWakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self = self else { return }
                self.isScreenSleeping = false
                self.observeAndRenderMenuBarButton()
            }
        }
    }

    private func removeScreenSleepObservers() {
        if let observer = screenSleepObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            screenSleepObserver = nil
        }
        if let observer = screenWakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            screenWakeObserver = nil
        }
        if let observer = systemSleepObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            systemSleepObserver = nil
        }
        if let observer = systemWakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            systemWakeObserver = nil
        }
    }

    private func setupDisplayObservers() {
        screenParametersObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self = self, self.isObserving else { return }
                self.observeAndRenderMenuBarButton()
            }
        }

        if let win = statusItem.button?.window {
            backingPropertiesObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.didChangeBackingPropertiesNotification,
                object: win,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self = self, self.isObserving else { return }
                    self.observeAndRenderMenuBarButton()
                }
            }

            windowOcclusionObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.didChangeOcclusionStateNotification,
                object: win,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self = self, self.isObserving else { return }
                    let isVisible = win.isVisible && win.occlusionState.contains(.visible)
                    if !isVisible {
                        self.stopFanSpinTimer()
                    } else if let state = self.lastPresentedState, state.showIcon, state.iconStyle == .fanBlades {
                        self.updateFanSpinTimer(degreesPerSecond: Double(state.classicFanDegreesPerSecond))
                    }
                }
            }
        }
    }

    private func removeDisplayObservers() {
        if let obs = screenParametersObserver {
            NotificationCenter.default.removeObserver(obs)
            screenParametersObserver = nil
        }
        if let obs = backingPropertiesObserver {
            NotificationCenter.default.removeObserver(obs)
            backingPropertiesObserver = nil
        }
        if let obs = windowOcclusionObserver {
            NotificationCenter.default.removeObserver(obs)
            windowOcclusionObserver = nil
        }
    }

    private func updateFanSpinTimer(degreesPerSecond: Double) {
        guard !isScreenSleeping else {
            stopFanSpinTimer()
            return
        }
        if let win = statusItem.button?.window, !win.isVisible || !win.occlusionState.contains(.visible) {
            stopFanSpinTimer()
            return
        }
        let safeDegrees = max(0.0, degreesPerSecond)
        currentSpinDegreesPerSecond = safeDegrees
        guard currentSpinDegreesPerSecond > 0.0 else {
            stopFanSpinTimer()
            return
        }

        let isUserActive = isPopoverShown || isMouseHovered || viewModel.isAnyUIVisible
        guard isUserActive else {
            stopFanSpinTimer()
            return
        }

        let targetInterval: TimeInterval = currentSpinDegreesPerSecond < 160.0 ? 0.125 : 0.083
        if fanSpinTimer != nil && abs(fanSpinInterval - targetInterval) < 0.005 {
            return
        }

        fanSpinTimer?.invalidate()
        fanSpinInterval = targetInterval
        lastSpinTickTime = ProcessInfo.processInfo.systemUptime

        let timer = Timer(timeInterval: targetInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.stepFanSpinAnimation()
            }
        }
        timer.tolerance = targetInterval * 0.4
        RunLoop.main.add(timer, forMode: .common)
        fanSpinTimer = timer
    }

    private func stopFanSpinTimer() {
        fanSpinTimer?.invalidate()
        fanSpinTimer = nil
        fanSpinInterval = 0
        currentSpinDegreesPerSecond = 0
    }

    private func stepFanSpinAnimation() {
        guard currentSpinDegreesPerSecond > 0.0,
              let state = lastPresentedState,
              state.showIcon,
              state.iconStyle == .fanBlades,
              let button = statusItem.button else {
            stopFanSpinTimer()
            return
        }

        if let win = button.window, !win.isVisible || !win.occlusionState.contains(.visible) {
            stopFanSpinTimer()
            return
        }

        let isUserActive = isPopoverShown || isMouseHovered || viewModel.isAnyUIVisible
        guard isUserActive else {
            stopFanSpinTimer()
            return
        }

        let now = ProcessInfo.processInfo.systemUptime
        let dt = min(0.25, max(0.0, now - lastSpinTickTime))
        lastSpinTickTime = now
        currentSpinAngle = (currentSpinAngle + dt * currentSpinDegreesPerSecond).truncatingRemainder(dividingBy: 360.0)
        let bucket = Int((currentSpinAngle / 10.0).rounded()) % Self.spinFrameCount
        if bucket != lastRenderedSpinBucket {
            lastRenderedSpinBucket = bucket
            button.image = classicFanSymbolImage(bucket: bucket)
        }
    }

    private func classicFanSymbolImage(bucket: Int = 0) -> NSImage? {
        if Self.cachedSpinFrames.isEmpty {
            Self.cachedSpinFrames = Self.buildSpinFrames()
        }
        guard !Self.cachedSpinFrames.isEmpty else { return nil }
        let safeIdx = ((bucket % Self.cachedSpinFrames.count) + Self.cachedSpinFrames.count) % Self.cachedSpinFrames.count
        return Self.cachedSpinFrames[safeIdx]
    }

    private static func buildSpinFrames() -> [NSImage] {
        let config = NSImage.SymbolConfiguration(pointSize: 16.0, weight: .semibold)
        guard let baseSymbol = NSImage(systemSymbolName: "fanblades.fill", accessibilityDescription: "CoolMac")?
            .withSymbolConfiguration(config) else {
            return []
        }

        let boxSize: CGFloat = 18.0
        let canvasRect = NSRect(x: 0, y: 0, width: boxSize, height: boxSize)
        var frames: [NSImage] = []
        frames.reserveCapacity(spinFrameCount)

        for idx in 0..<spinFrameCount {
            let degrees = CGFloat(idx) * (360.0 / CGFloat(spinFrameCount))
            let radians = -degrees * .pi / 180.0 // clockwise rotation
            let frame = NSImage(size: canvasRect.size, flipped: false) { rect in
                guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
                ctx.saveGState()
                ctx.translateBy(x: rect.midX, y: rect.midY)
                ctx.rotate(by: radians)
                let symbolSize = baseSymbol.size
                let drawRect = NSRect(
                    x: -symbolSize.width / 2.0,
                    y: -symbolSize.height / 2.0,
                    width: symbolSize.width,
                    height: symbolSize.height
                )
                baseSymbol.draw(in: drawRect)
                ctx.restoreGState()
                return true
            }
            frame.isTemplate = true
            frames.append(frame)
        }
        return frames
    }

    @objc private func handleStatusBarClick(_ sender: NSStatusBarButton) {
        if let layer = sender.layer {
            layer.removeAllAnimations()
            layer.transform = CATransform3DIdentity
        }

        if let event = NSApplication.shared.currentEvent,
            event.type == .rightMouseUp || (event.type == .leftMouseUp && event.modifierFlags.contains(.control)) {
            closePopover()
            presentContextMenu(from: sender)
            return
        }

        let wasClosedByThisClick = isClosingFromStatusItemClick
        isClosingFromStatusItemClick = false
        lastCloseFromStatusButtonClickUptime = 0

        if wasClosedByThisClick {
            closePopover()
            return
        }

        togglePopover()
    }

    public func togglePopover() {
        if isPopoverShown {
            closePopover()
        } else {
            showPopover()
        }
    }

    public func showPopover() {
        guard let button = statusItem.button else { return }

        if let layer = button.layer {
            layer.removeAllAnimations()
            layer.transform = CATransform3DIdentity
        }

        if let state = lastPresentedState, state.showIcon, state.iconStyle == .fanBlades {
            updateFanSpinTimer(degreesPerSecond: Double(state.classicFanDegreesPerSecond))
        }

        isClosingFromStatusItemClick = false
        lastCloseFromStatusButtonClickUptime = 0

        viewModel.setPopoverVisible(true)

        if popover.contentViewController == nil {
            let rootView = MenuBarPopupView(
                viewModel: viewModel,
                initialRoute: .summary,
                showsStandaloneBackground: false,
                onDismissPopover: { [weak self] in
                    self?.closePopover()
                },
                onOpenDashboard: { [weak self] in
                    self?.onOpenDashboard(nil)
                }
            )
            let hosting = NSHostingController(rootView: rootView)
            hosting.safeAreaRegions = []
            popover.contentViewController = hosting
        }

        button.isHighlighted = true
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }

    public func closePopover() {
        if let layer = statusItem.button?.layer {
            layer.removeAllAnimations()
            layer.transform = CATransform3DIdentity
        }
        guard isPopoverShown else {
            statusItem.button?.isHighlighted = false
            viewModel.setPopoverVisible(false)
            if !isMouseHovered && !viewModel.isAnyUIVisible {
                stopFanSpinTimer()
            }
            return
        }
        statusItem.button?.isHighlighted = false
        viewModel.setPopoverVisible(false)
        popover.close()
        popover.contentViewController = nil
        if !isMouseHovered && !viewModel.isAnyUIVisible {
            stopFanSpinTimer()
        }
    }

    @discardableResult
    func notifyPopoverShouldClose(event: NSEvent? = nil) -> Bool {
        let effEvent = event ?? NSApplication.shared.currentEvent
        if isClickOnStatusButton(event: effEvent) {
            isClosingFromStatusItemClick = true
            lastCloseFromStatusButtonClickUptime = ProcessInfo.processInfo.systemUptime
        }
        return true
    }

    public func popoverShouldClose(_ popover: NSPopover) -> Bool {
        notifyPopoverShouldClose()
    }

    public func popoverWillClose(_ notification: Notification) {
        // Intentionally do not call notifyPopoverShouldClose here:
        // popoverWillClose runs on all closures (including programmatic closePopover).
        // Only popoverShouldClose denotes an outside user click event.
    }

    public func popoverDidClose(_ notification: Notification) {
        if let layer = statusItem.button?.layer {
            layer.removeAllAnimations()
            layer.transform = CATransform3DIdentity
        }
        statusItem.button?.isHighlighted = false
        viewModel.setPopoverVisible(false)
        popover.contentViewController = nil
        if !isMouseHovered && !viewModel.isAnyUIVisible {
            stopFanSpinTimer()
        }
    }

    private func presentContextMenu(from button: NSStatusBarButton) {
        closePopover()
        let menu = NSMenu()

        let dashItem = NSMenuItem(title: L("Open Dashboard…", "開啟控制台…"), action: #selector(menuOpenCooling), keyEquivalent: "")
        dashItem.target = self
        menu.addItem(dashItem)

        let powerItem = NSMenuItem(title: L("Battery & Power…", "電池與功耗…"), action: #selector(menuOpenPower), keyEquivalent: "")
        powerItem.target = self
        menu.addItem(powerItem)

        let keepAwakeTitle = viewModel.awakeManager.isSessionActive
            ? L("Keep Awake (\(viewModel.awakeManager.shortCountdownText))…", "防休眠（\(viewModel.awakeManager.shortCountdownText)）…")
            : L("Keep Awake…", "防休眠…")
        let keepAwakeItem = NSMenuItem(title: keepAwakeTitle, action: #selector(menuOpenKeepAwake), keyEquivalent: "")
        keepAwakeItem.target = self
        menu.addItem(keepAwakeItem)

        if viewModel.awakeManager.isSessionActive {
            let endAwakeItem = NSMenuItem(title: L("End Keep Awake Session", "結束防休眠工作階段"), action: #selector(menuEndKeepAwake), keyEquivalent: "")
            endAwakeItem.target = self
            menu.addItem(endAwakeItem)
        }

        let displaysItem = NSMenuItem(title: L("Displays & HiDPI…", "顯示器與 HiDPI…"), action: #selector(menuOpenDisplays), keyEquivalent: "")
        displaysItem.target = self
        menu.addItem(displaysItem)

        let iconItem = NSMenuItem(title: L("Menu Bar & Icon Settings…", "選單列與圖示設定…"), action: #selector(menuOpenMenuBarSettings), keyEquivalent: "")
        iconItem.target = self
        menu.addItem(iconItem)

        menu.addItem(.separator())

        let cinemaItem = NSMenuItem(title: L("Cinema Mode", "劇院模式"), action: #selector(menuToggleCinemaMode), keyEquivalent: "")
        cinemaItem.target = self
        cinemaItem.state = viewModel.cinemaSoundManager.isEnabled ? .on : .off
        menu.addItem(cinemaItem)

        let lpmItem = NSMenuItem(title: L("Low Power Mode", "低耗電模式"), action: #selector(menuToggleLowPowerMode), keyEquivalent: "")
        lpmItem.target = self
        lpmItem.state = viewModel.batteryState.isLowPowerMode ? .on : .off
        menu.addItem(lpmItem)

        menu.addItem(.separator())

        for preset in BuiltinPresetType.allCases {
            let item = NSMenuItem(title: preset.localizedTitle, action: #selector(menuSelectBuiltinPreset(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = preset.rawValue
            item.state = (viewModel.activeSelection == .builtin(preset)) ? .on : .off
            menu.addItem(item)
        }

        menu.addItem(.separator())

        let loginItem = NSMenuItem(title: L("Open at Login", "登入時開啟"), action: #selector(menuToggleLaunchAtLogin), keyEquivalent: "")
        loginItem.target = self
        loginItem.state = LaunchAtLoginService.shared.isEnabled ? .on : .off
        menu.addItem(loginItem)

        let updater = AutoUpdateService.shared
        let updateTitle: String
        if updater.overallProgressPercent != nil {
            updateTitle = updater.statusSummaryText
        } else if let manifest = updater.availableManifest {
            updateTitle = L("Install Update (v\(manifest.version))…", "安裝更新 (v\(manifest.version))…")
        } else {
            updateTitle = L("Check for Updates…", "檢查更新…")
        }
        let updateItem = NSMenuItem(title: updateTitle, action: #selector(menuCheckForUpdates), keyEquivalent: "")
        updateItem.target = self
        updateItem.isEnabled = !updater.isBusy
        menu.addItem(updateItem)

        if !viewModel.isSimulatedMode && viewModel.isAuthorized && !PrivilegedSMCWriter.shared.isRunningAsRoot {
            let revokeItem = NSMenuItem(title: L("Revoke Root Access (Read-Only Mode)", "撤銷 Root 權限（唯讀模式）"), action: #selector(menuRevokeAuthorization), keyEquivalent: "")
            revokeItem.target = self
            menu.addItem(revokeItem)
        }

        menu.addItem(.separator())

        let quitTitle = L("Quit CoolMac", "結束 CoolMac")
        let quitItem = NSMenuItem(title: quitTitle, action: #selector(menuQuit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 4), in: button)
    }

    @objc private func menuRevokeAuthorization() {
        viewModel.revokeAuthorization()
    }

    @objc private func menuOpenCooling() {
        onOpenDashboard(.cooling)
    }

    @objc private func menuOpenPower() {
        onOpenDashboard(.batteryPower)
    }

    @objc private func menuOpenKeepAwake() {
        onOpenDashboard(.keepAwake)
    }

    @objc private func menuEndKeepAwake() {
        let manager = viewModel.awakeManager
        Task { @MainActor in
            await manager.endSession(reason: .user)
        }
    }

    @objc private func menuOpenDisplays() {
        onOpenDashboard(.displays)
    }

    @objc private func menuOpenMenuBarSettings() {
        onOpenDashboard(.menuBar)
    }

    @objc private func menuToggleCinemaMode() {
        viewModel.cinemaSoundManager.toggle()
    }

    @objc private func menuToggleLowPowerMode() {
        viewModel.toggleLowPowerMode()
    }

    @objc private func menuSelectBuiltinPreset(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let preset = BuiltinPresetType(rawValue: raw) else { return }
        viewModel.selectPreset(.builtin(preset))
    }

    @objc private func menuToggleLaunchAtLogin() {
        LaunchAtLoginService.shared.toggle()
    }

    @objc private func menuCheckForUpdates() {
        let updater = AutoUpdateService.shared
        if let manifest = updater.availableManifest {
            updater.presentUpdateAvailableAlert(manifest: manifest)
        } else {
            updater.checkForUpdates(userInitiated: true)
        }
    }

    @objc private func menuQuit() {
        NSApplication.shared.terminate(nil)
    }
}
