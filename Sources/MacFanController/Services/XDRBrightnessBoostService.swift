import AppKit
import CoreGraphics
import Foundation
import Metal
import QuartzCore

@MainActor
public final class XDRBrightnessBoostService {
    public static let shared = XDRBrightnessBoostService()

    public struct TriggerPlacement: Equatable, Sendable {
        public let origin: NSPoint
        public let alphaValue: CGFloat
        public let isNotchHidden: Bool
    }

    /// Computes a non-intrusive placement for the 1×1 EDR trigger surface:
    /// - On notched MacBook Pro XDR panels, hides dead-center behind the hardware camera notch (`alphaValue = 1.0`).
    /// - On non-notched displays (e.g. external HDR monitors), places at the bottom-right pixel with minimal
    ///   non-zero 8-bit alpha (`0.004` ≈ 1/255) instead of an opaque bright-white dot at the top-left menu bar.
    public static func triggerPlacement(for screen: NSScreen) -> TriggerPlacement {
        if let auxL = screen.auxiliaryTopLeftArea,
           let auxR = screen.auxiliaryTopRightArea,
           auxR.minX - auxL.maxX >= 4.0 {
            let notchCenterX = floor((auxL.maxX + auxR.minX) * 0.5)
            let topY = screen.frame.maxY - 1.0
            return TriggerPlacement(
                origin: NSPoint(x: notchCenterX, y: topY),
                alphaValue: 1.0,
                isNotchHidden: true
            )
        }
        return TriggerPlacement(
            origin: NSPoint(x: screen.frame.maxX - 1.0, y: screen.frame.minY),
            alphaValue: 0.004,
            isNotchHidden: false
        )
    }

    /// Computes a stable Metal EDR pixel value for the 1×1 trigger surface that depends only on
    /// placement and user intensity — NOT on live `maxPotentialEDR` — so continuous hardware
    /// brightness key presses do not force WindowServer to re-animate EDR headroom.
    public static func targetEDRValue(intensity: Double, isNotchHidden: Bool) -> Double {
        let clamped = max(0.0, min(1.0, intensity.isFinite ? intensity : 0.85))
        let maxSpan = isNotchHidden ? 3.0 : 0.5
        return 1.0 + clamped * maxSpan
    }

    /// Retained helper for linear boost factor calculation (`1.0...2.0`).
    public static func overlayMultiplyFactor(intensity: Double) -> Double {
        let clamped = max(0.0, min(1.0, intensity.isFinite ? intensity : 0.85))
        return 1.0 + clamped * 1.0
    }

    /// Returns true only when macOS has genuinely dropped EDR headroom below an active threshold
    /// that is strictly achievable under the display's current `maxPotentialEDR`.
    public static func hasEDRDropped(currentEDR: Double, maxPotentialEDR: Double) -> Bool {
        guard maxPotentialEDR > 1.10 else { return false }
        let baseThreshold = maxPotentialEDR > 1.35 ? 1.25 : 1.05
        let achievableThreshold = min(baseThreshold, 1.0 + (maxPotentialEDR - 1.0) * 0.75)
        return currentEDR < achievableThreshold
    }

    /// Invisible 1×1 Metal EDR trigger window hidden behind the camera notch (or 1/255 alpha at
    /// bottom-right on non-notched displays). Keeps macOS WindowServer's global EDR headroom active
    /// across all windows, Spaces, and full-screen apps via a lightweight 4 Hz 1×1 clear keep-alive.
    @MainActor
    private final class EDRTriggerEntry {
        let displayID: CGDirectDisplayID
        let window: NSWindow
        let metalLayer: CAMetalLayer
        let commandQueue: MTLCommandQueue
        var intensity: Double
        var lastPlacement: TriggerPlacement

        init?(screen: NSScreen, displayID: CGDirectDisplayID, intensity: Double, device: MTLDevice, commandQueue: MTLCommandQueue, orderFront: Bool) {
            self.displayID = displayID
            self.intensity = intensity
            self.commandQueue = commandQueue

            let placement = XDRBrightnessBoostService.triggerPlacement(for: screen)
            self.lastPlacement = placement

            let win = NSWindow(
                contentRect: NSRect(origin: placement.origin, size: NSSize(width: 1, height: 1)),
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            win.isOpaque = false
            win.backgroundColor = .clear
            win.alphaValue = placement.alphaValue
            win.ignoresMouseEvents = true
            win.hasShadow = false
            win.isReleasedWhenClosed = false
            win.isRestorable = false
            win.sharingType = .none
            win.level = .screenSaver
            win.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]

            let hostView = NSView(frame: NSRect(x: 0, y: 0, width: 1, height: 1))
            hostView.wantsLayer = true

            let layer = CAMetalLayer()
            layer.device = device
            layer.pixelFormat = .rgba16Float
            layer.colorspace = CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3)
            layer.wantsExtendedDynamicRangeContent = orderFront
            layer.isOpaque = false
            layer.displaySyncEnabled = false
            layer.presentsWithTransaction = false
            layer.maximumDrawableCount = 2
            layer.drawableSize = CGSize(width: 1, height: 1)
            layer.frame = CGRect(x: 0, y: 0, width: 1, height: 1)
            hostView.layer = layer

            win.contentView = hostView
            if orderFront {
                win.orderFrontRegardless()
            }

            self.window = win
            self.metalLayer = layer
        }

        @discardableResult
        func syncPlacement(for screen: NSScreen) -> Bool {
            let placement = XDRBrightnessBoostService.triggerPlacement(for: screen)
            var changed = false
            if placement.origin != lastPlacement.origin || window.frame.origin != placement.origin {
                window.setFrameOrigin(placement.origin)
                changed = true
            }
            if abs(placement.alphaValue - lastPlacement.alphaValue) > 0.0001 {
                window.alphaValue = placement.alphaValue
                changed = true
            }
            if !metalLayer.wantsExtendedDynamicRangeContent {
                metalLayer.wantsExtendedDynamicRangeContent = true
                changed = true
            }
            if !window.isVisible {
                window.orderFrontRegardless()
                changed = true
            }
            lastPlacement = placement
            return changed
        }

        func renderFrame() {
            guard metalLayer.wantsExtendedDynamicRangeContent,
                  let drawable = metalLayer.nextDrawable() else { return }
            let edrValue = XDRBrightnessBoostService.targetEDRValue(
                intensity: intensity,
                isNotchHidden: lastPlacement.isNotchHidden
            )

            let descriptor = MTLRenderPassDescriptor()
            descriptor.colorAttachments[0].texture = drawable.texture
            descriptor.colorAttachments[0].loadAction = .clear
            descriptor.colorAttachments[0].storeAction = .store
            descriptor.colorAttachments[0].clearColor = MTLClearColor(
                red: edrValue,
                green: edrValue,
                blue: edrValue,
                alpha: 1.0
            )

            guard let cmdBuf = commandQueue.makeCommandBuffer(),
                  let encoder = cmdBuf.makeRenderCommandEncoder(descriptor: descriptor) else {
                return
            }
            encoder.endEncoding()
            cmdBuf.present(drawable)
            cmdBuf.commit()
        }

        func hide() {
            metalLayer.wantsExtendedDynamicRangeContent = false
            window.orderOut(nil)
        }

        func close() {
            metalLayer.wantsExtendedDynamicRangeContent = false
            window.orderOut(nil)
            window.close()
        }
    }

    private var entries: [CGDirectDisplayID: EDRTriggerEntry] = [:]
    private var isPausedForSleep = false
    private var pauseGeneration: Int = 0
    private var lastScreenParamsActivityTime: CFAbsoluteTime = 0
    private var keepAliveTimer: Timer?
    private var spaceObserver: NSObjectProtocol?
    private lazy var metalDevice: MTLDevice? = MTLCreateSystemDefaultDevice()
    private lazy var commandQueue: MTLCommandQueue? = metalDevice?.makeCommandQueue()

    public init() {}

    public var isPaused: Bool {
        isPausedForSleep
    }

    public var activeDisplayIDs: Set<CGDirectDisplayID> {
        Set(entries.keys)
    }

    public func isBoostActive(for displayID: CGDirectDisplayID) -> Bool {
        !isPausedForSleep && entries[displayID] != nil
    }

    public func noteScreenParametersActivity() {
        lastScreenParamsActivityTime = CFAbsoluteTimeGetCurrent()
    }

    public func setBoost(enabled: Bool, intensity: Double, for displayID: CGDirectDisplayID) {
        guard enabled else {
            entries.removeValue(forKey: displayID)?.close()
            updateMonitors()
            return
        }

        guard let screen = DisplayModeService.shared.screen(for: displayID),
              screen.maximumPotentialExtendedDynamicRangeColorComponentValue > 1.05,
              let device = metalDevice,
              let queue = commandQueue else {
            entries.removeValue(forKey: displayID)?.close()
            updateMonitors()
            return
        }

        let clampedIntensity = max(0.0, min(1.0, intensity.isFinite ? intensity : 0.85))
        if let existing = entries[displayID] {
            let intensityChanged = abs(existing.intensity - clampedIntensity) > 0.001
            existing.intensity = clampedIntensity
            if !isPausedForSleep && CGDisplayIsAsleep(displayID) == 0 {
                let placementChanged = existing.syncPlacement(for: screen)
                if placementChanged || intensityChanged {
                    existing.renderFrame()
                }
            }
        } else if let entry = EDRTriggerEntry(
            screen: screen,
            displayID: displayID,
            intensity: clampedIntensity,
            device: device,
            commandQueue: queue,
            orderFront: !isPausedForSleep && CGDisplayIsAsleep(displayID) == 0
        ) {
            entries[displayID] = entry
            if !isPausedForSleep && CGDisplayIsAsleep(displayID) == 0 {
                entry.renderFrame()
            }
        }
        updateMonitors()
    }

    public func setSleepPaused(_ paused: Bool) {
        guard isPausedForSleep != paused else { return }
        isPausedForSleep = paused
        pauseGeneration &+= 1
        if paused {
            stopMonitors()
            for entry in entries.values {
                entry.hide()
            }
        } else {
            let gen = pauseGeneration
            renderAllActive()
            updateMonitors()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.30) { [weak self] in
                guard let self, self.pauseGeneration == gen, !self.isPausedForSleep else { return }
                self.renderAllActive()
            }
        }
    }

    public func disableAll() {
        stopMonitors()
        for entry in entries.values {
            entry.close()
        }
        entries.removeAll()
    }

    public func syncOnlineDisplays(_ onlineIDs: Set<CGDirectDisplayID>) {
        var removed = false
        for displayID in Array(entries.keys) {
            let screen = DisplayModeService.shared.screen(for: displayID)
            let maxEDR = Double(screen?.maximumPotentialExtendedDynamicRangeColorComponentValue ?? 1.0)
            let supportsEDR = maxEDR > 1.05
            if !onlineIDs.contains(displayID) || (screen != nil && !supportsEDR) {
                entries.removeValue(forKey: displayID)?.close()
                removed = true
            } else if !isPausedForSleep, CGDisplayIsAsleep(displayID) == 0, let screen, let entry = entries[displayID] {
                if entry.syncPlacement(for: screen) {
                    entry.renderFrame()
                }
            }
        }
        if removed {
            updateMonitors()
        }
    }

    private func updateMonitors() {
        if entries.isEmpty || isPausedForSleep {
            stopMonitors()
            return
        }
        if spaceObserver == nil {
            spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.activeSpaceDidChangeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.renderAllActive()
                }
            }
        }
        // Presenting a 1×1 clear frame at 0.5 Hz (skipping during active brightness-key bursts)
        // keeps macOS WindowServer from collapsing global EDR headroom across window/Space switches
        // without fighting live brightness transitions.
        if keepAliveTimer == nil {
            let timer = Timer(timeInterval: 2.0, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    let sinceActivity = CFAbsoluteTimeGetCurrent() - self.lastScreenParamsActivityTime
                    guard self.lastScreenParamsActivityTime == 0 || sinceActivity >= 0.55 else { return }
                    self.renderAllActive()
                }
            }
            timer.tolerance = 0.4
            RunLoop.main.add(timer, forMode: .common)
            keepAliveTimer = timer
        }
    }

    private func stopMonitors() {
        keepAliveTimer?.invalidate()
        keepAliveTimer = nil
        if let obs = spaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(obs)
            spaceObserver = nil
        }
    }

    private func renderAllActive() {
        guard !isPausedForSleep, !entries.isEmpty else { return }
        for (displayID, entry) in entries {
            if let screen = DisplayModeService.shared.screen(for: displayID) {
                entry.syncPlacement(for: screen)
            }
            entry.renderFrame()
        }
    }
}
