import AppKit
import CoreGraphics
import Foundation

public struct DisplayModeDimensions: Equatable, Sendable {
    public let logicalWidth: Int
    public let logicalHeight: Int
    public let pixelWidth: Int
    public let pixelHeight: Int
    public let refreshRate: Double

    public init(
        logicalWidth: Int,
        logicalHeight: Int,
        pixelWidth: Int,
        pixelHeight: Int,
        refreshRate: Double
    ) {
        self.logicalWidth = max(1, logicalWidth)
        self.logicalHeight = max(1, logicalHeight)
        self.pixelWidth = max(1, pixelWidth)
        self.pixelHeight = max(1, pixelHeight)
        self.refreshRate = refreshRate.isFinite && refreshRate > 0 ? refreshRate : 60.0
    }
}

public final class DisplayModeService: @unchecked Sendable {
    public static let shared = DisplayModeService()

    public init() {}

    public func onlineDisplayIDs() -> [CGDirectDisplayID] {
        var count: UInt32 = 0
        var ids = [CGDirectDisplayID](repeating: 0, count: 32)
        let err = CGGetOnlineDisplayList(32, &ids, &count)
        guard err == .success else { return [] }
        return Array(ids.prefix(Int(count)))
    }

    public func screen(for displayID: CGDirectDisplayID) -> NSScreen? {
        NSScreen.screens.first { screen in
            (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == displayID
        }
    }

    public func currentModeDimensions(for displayID: CGDirectDisplayID) -> DisplayModeDimensions? {
        guard let mode = CGDisplayCopyDisplayMode(displayID) else { return nil }
        return DisplayModeDimensions(
            logicalWidth: mode.width,
            logicalHeight: mode.height,
            pixelWidth: mode.pixelWidth,
            pixelHeight: mode.pixelHeight,
            refreshRate: mode.refreshRate > 0 ? mode.refreshRate : 60.0
        )
    }

    @discardableResult
    public func applyGammaSettings(_ settings: DisplayPerScreenSettings, to displayID: CGDirectDisplayID) -> Bool {
        if settings.isColorTableNeutral {
            let tables = DisplayGammaMath.makeTables(
                softwareBrightness: 1.0,
                colorWarmth: 0.0,
                xdrCompensation: 1.0
            )
            return tables.red.withUnsafeBufferPointer { rBuf in
                tables.green.withUnsafeBufferPointer { gBuf in
                    tables.blue.withUnsafeBufferPointer { bBuf in
                        CGSetDisplayTransferByTable(
                            displayID,
                            UInt32(tables.red.count),
                            rBuf.baseAddress!,
                            gBuf.baseAddress!,
                            bBuf.baseAddress!
                        ) == .success
                    }
                }
            }
        }

        let xdrGain: Double = settings.xdrBoostGain
        let tables = DisplayGammaMath.makeTables(
            softwareBrightness: settings.softwareBrightness,
            colorWarmth: settings.colorWarmth,
            xdrCompensation: xdrGain
        )
        return tables.red.withUnsafeBufferPointer { rBuf in
            tables.green.withUnsafeBufferPointer { gBuf in
                tables.blue.withUnsafeBufferPointer { bBuf in
                    CGSetDisplayTransferByTable(
                        displayID,
                        UInt32(tables.red.count),
                        rBuf.baseAddress!,
                        gBuf.baseAddress!,
                        bBuf.baseAddress!
                    ) == .success
                }
            }
        }
    }

    public func restoreAllColorSyncTables() {
        CGDisplayRestoreColorSyncSettings()
    }

    public func currentGammaTableTopRed(for displayID: CGDirectDisplayID) -> Float? {
        var r = [CGGammaValue](repeating: 0, count: 256)
        var g = [CGGammaValue](repeating: 0, count: 256)
        var b = [CGGammaValue](repeating: 0, count: 256)
        var count: UInt32 = 0
        guard CGGetDisplayTransferByTable(displayID, 256, &r, &g, &b, &count) == .success,
              count > 0 else {
            return nil
        }
        return r[Int(count) - 1]
    }
}
