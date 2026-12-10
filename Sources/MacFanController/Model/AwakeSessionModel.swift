import Foundation

public struct AwakeSession: Codable, Equatable, Sendable {
    public var startedAt: Date
    public var endsAt: Date?
    public var extensions: [TimeInterval]
    public var allowClosedLid: Bool
    public var keepScreenAwake: Bool

    public init(
        startedAt: Date,
        endsAt: Date? = nil,
        extensions: [TimeInterval] = [],
        allowClosedLid: Bool = false,
        keepScreenAwake: Bool = false
    ) {
        self.startedAt = startedAt
        self.endsAt = endsAt
        self.extensions = extensions
        self.allowClosedLid = allowClosedLid
        self.keepScreenAwake = keepScreenAwake
    }

    public var isIndefinite: Bool {
        endsAt == nil
    }

    public func remaining(at now: Date = Date()) -> TimeInterval {
        guard let endsAt else { return .infinity }
        return max(0, endsAt.timeIntervalSince(now))
    }

    public func isExpired(at now: Date = Date()) -> Bool {
        guard let endsAt else { return false }
        return endsAt <= now
    }

    public var totalDuration: TimeInterval {
        guard let endsAt else { return 0 }
        return max(0, endsAt.timeIntervalSince(startedAt))
    }

    public func progress(at now: Date = Date()) -> Double {
        guard let endsAt else { return 0.0 }
        let total = max(0, endsAt.timeIntervalSince(startedAt))
        guard total > 0 else { return 1.0 }
        let elapsed = now.timeIntervalSince(startedAt)
        return min(1.0, max(0.0, elapsed / total))
    }

    public func formattedRemaining(at now: Date = Date()) -> String {
        guard endsAt != nil else { return "∞" }
        return AwakeSessionMath.formatCountdown(remaining(at: now))
    }
}

public enum AwakeSessionPhase: Equatable, Sendable {
    case idle
    case active(AwakeSession)
    case needsRecovery(AwakeRecoverySummary)
}

public enum AwakeLidState: String, Codable, Equatable, Sendable {
    case open
    case closed
    case closedWithExternalDisplay
}

public struct AwakeSessionSettings: Codable, Equatable, Sendable {
    public var defaultDurationSeconds: TimeInterval
    public var allowClosedLid: Bool
    public var keepScreenAwake: Bool
    public var darkenDisplayOnLidClose: Bool
    public var muteAudioOnLidClose: Bool
    public var lockScreenOnLidClose: Bool
    public var lowPowerOnLidClose: Bool
    public var batteryLowPowerFloorPercent: Int
    public var batteryEndFloorPercent: Int
    public var thermalRulesEnabled: Bool
    public var sleepOnTimerEndWithLidClosed: Bool

    public init(
        defaultDurationSeconds: TimeInterval = 3600,
        allowClosedLid: Bool = false,
        keepScreenAwake: Bool = false,
        darkenDisplayOnLidClose: Bool = true,
        muteAudioOnLidClose: Bool = true,
        lockScreenOnLidClose: Bool = false,
        lowPowerOnLidClose: Bool = true,
        batteryLowPowerFloorPercent: Int = 40,
        batteryEndFloorPercent: Int = 10,
        thermalRulesEnabled: Bool = true,
        sleepOnTimerEndWithLidClosed: Bool = true
    ) {
        self.defaultDurationSeconds = AwakeSessionMath.clampDuration(defaultDurationSeconds)
        self.allowClosedLid = allowClosedLid
        self.keepScreenAwake = keepScreenAwake
        self.darkenDisplayOnLidClose = darkenDisplayOnLidClose
        self.muteAudioOnLidClose = muteAudioOnLidClose
        self.lockScreenOnLidClose = lockScreenOnLidClose
        self.lowPowerOnLidClose = lowPowerOnLidClose
        self.batteryLowPowerFloorPercent = min(100, max(0, batteryLowPowerFloorPercent))
        self.batteryEndFloorPercent = min(100, max(0, batteryEndFloorPercent))
        self.thermalRulesEnabled = thermalRulesEnabled
        self.sleepOnTimerEndWithLidClosed = sleepOnTimerEndWithLidClosed
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let rawDuration = try c.decodeIfPresent(TimeInterval.self, forKey: .defaultDurationSeconds) ?? 3600
        self.defaultDurationSeconds = AwakeSessionMath.clampDuration(rawDuration)
        self.allowClosedLid = try c.decodeIfPresent(Bool.self, forKey: .allowClosedLid) ?? false
        self.keepScreenAwake = try c.decodeIfPresent(Bool.self, forKey: .keepScreenAwake) ?? false
        self.darkenDisplayOnLidClose = try c.decodeIfPresent(Bool.self, forKey: .darkenDisplayOnLidClose) ?? true
        self.muteAudioOnLidClose = try c.decodeIfPresent(Bool.self, forKey: .muteAudioOnLidClose) ?? true
        self.lockScreenOnLidClose = try c.decodeIfPresent(Bool.self, forKey: .lockScreenOnLidClose) ?? false
        self.lowPowerOnLidClose = try c.decodeIfPresent(Bool.self, forKey: .lowPowerOnLidClose) ?? true
        let rawLpmFloor = try c.decodeIfPresent(Int.self, forKey: .batteryLowPowerFloorPercent) ?? 40
        self.batteryLowPowerFloorPercent = min(100, max(0, rawLpmFloor))
        let rawEndFloor = try c.decodeIfPresent(Int.self, forKey: .batteryEndFloorPercent) ?? 10
        self.batteryEndFloorPercent = min(100, max(0, rawEndFloor))
        self.thermalRulesEnabled = try c.decodeIfPresent(Bool.self, forKey: .thermalRulesEnabled) ?? true
        self.sleepOnTimerEndWithLidClosed = try c.decodeIfPresent(Bool.self, forKey: .sleepOnTimerEndWithLidClosed) ?? true
    }
}

public struct SavedAudioMuteEntry: Codable, Equatable, Sendable {
    public var deviceUID: String
    public var name: String
    public var wasMuted: Bool

    public init(deviceUID: String, name: String, wasMuted: Bool) {
        self.deviceUID = deviceUID
        self.name = name
        self.wasMuted = wasMuted
    }
}

public struct AwakeRecoveryJournal: Codable, Equatable, Sendable {
    public var sleepDisabledByUs: Bool
    public var lowPowerSetByUs: Bool
    public var savedDisplayBrightness: Float?
    public var savedKeyboardBrightness: Float?
    public var savedAudioOutputs: [SavedAudioMuteEntry]
    public var sessionEndsAt: Date?

    public init(
        sleepDisabledByUs: Bool = false,
        lowPowerSetByUs: Bool = false,
        savedDisplayBrightness: Float? = nil,
        savedKeyboardBrightness: Float? = nil,
        savedAudioOutputs: [SavedAudioMuteEntry] = [],
        sessionEndsAt: Date? = nil
    ) {
        self.sleepDisabledByUs = sleepDisabledByUs
        self.lowPowerSetByUs = lowPowerSetByUs
        self.savedDisplayBrightness = savedDisplayBrightness
        self.savedKeyboardBrightness = savedKeyboardBrightness
        self.savedAudioOutputs = savedAudioOutputs
        self.sessionEndsAt = sessionEndsAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.sleepDisabledByUs = try c.decodeIfPresent(Bool.self, forKey: .sleepDisabledByUs) ?? false
        self.lowPowerSetByUs = try c.decodeIfPresent(Bool.self, forKey: .lowPowerSetByUs) ?? false
        self.savedDisplayBrightness = try c.decodeIfPresent(Float.self, forKey: .savedDisplayBrightness)
        self.savedKeyboardBrightness = try c.decodeIfPresent(Float.self, forKey: .savedKeyboardBrightness)
        self.savedAudioOutputs = try c.decodeIfPresent([SavedAudioMuteEntry].self, forKey: .savedAudioOutputs) ?? []
        self.sessionEndsAt = try c.decodeIfPresent(Date.self, forKey: .sessionEndsAt)
    }

    public var hasLidActions: Bool {
        savedDisplayBrightness != nil || savedKeyboardBrightness != nil || !savedAudioOutputs.isEmpty
    }

    public var isDirty: Bool {
        sleepDisabledByUs || lowPowerSetByUs || hasLidActions
    }
}

public struct AwakeRecoverySummary: Equatable, Sendable {
    public var pendingItems: [String]
    public var lastError: String?

    public init(pendingItems: [String], lastError: String? = nil) {
        self.pendingItems = pendingItems
        self.lastError = lastError
    }

    public var description: String {
        let joined = pendingItems.joined(separator: L(", ", "、"))
        if let lastError, !lastError.isEmpty {
            return L("Pending restore: \(joined) (\(lastError))", "待還原項目：\(joined)（\(lastError)）")
        }
        return L("Pending restore: \(joined)", "待還原項目：\(joined)")
    }

    public static func from(journal: AwakeRecoveryJournal, lastError: String? = nil) -> AwakeRecoverySummary {
        var items: [String] = []
        if journal.sleepDisabledByUs {
            items.append(L("system sleep re-enable (pmset disablesleep 0)", "恢復系統休眠（pmset disablesleep 0）"))
        }
        if journal.lowPowerSetByUs {
            items.append(L("Low Power Mode restore", "還原低耗電模式"))
        }
        if journal.savedDisplayBrightness != nil {
            items.append(L("built-in display brightness", "內建顯示器亮度"))
        }
        if journal.savedKeyboardBrightness != nil {
            items.append(L("keyboard backlight brightness", "鍵盤背光亮度"))
        }
        if !journal.savedAudioOutputs.isEmpty {
            let names = journal.savedAudioOutputs.map { $0.name.isEmpty ? $0.deviceUID : $0.name }.joined(separator: ", ")
            items.append(L("audio mute state (\(names))", "音訊靜音狀態（\(names)）"))
        }
        return AwakeRecoverySummary(pendingItems: items, lastError: lastError)
    }
}

public enum AwakeSessionEndReason: String, Codable, Equatable, Sendable {
    case user
    case timerExpired
    case batteryFloor
    case thermalCritical
    case appTerminating
    case recovery
}

public enum AwakeSessionMath {
    public static let minDurationSeconds: TimeInterval = 60
    public static let maxDurationSeconds: TimeInterval = 7 * 24 * 3600

    public static let presets: [(label: String, seconds: TimeInterval)] = [
        ("30m", 30 * 60),
        ("1h", 60 * 60),
        ("2h", 2 * 60 * 60),
        ("4h", 4 * 60 * 60),
        ("8h", 8 * 60 * 60)
    ]

    public static func clampDuration(_ seconds: TimeInterval) -> TimeInterval {
        guard seconds.isFinite else { return 3600 }
        return min(maxDurationSeconds, max(minDurationSeconds, seconds))
    }

    public static func formatCountdown(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.up))) 
        let days = total / 86400
        let hours = (total % 86400) / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60

        if days > 0 {
            return hours > 0 ? "\(days)d \(hours)h" : "\(days)d"
        }
        if hours > 0 {
            return String(format: "%dh %02dm", hours, minutes)
        }
        if minutes > 0 {
            return String(format: "%dm %02ds", minutes, secs)
        }
        return "\(secs)s"
    }
}

public struct AwakeFloorDecision: Equatable, Sendable {
    public var shouldEndReason: AwakeSessionEndReason?
    public var shouldEnableLowPower: Bool
    public var lowPowerCause: String?

    public init(
        shouldEndReason: AwakeSessionEndReason? = nil,
        shouldEnableLowPower: Bool = false,
        lowPowerCause: String? = nil
    ) {
        self.shouldEndReason = shouldEndReason
        self.shouldEnableLowPower = shouldEnableLowPower
        self.lowPowerCause = lowPowerCause
    }
}

public enum AwakeFloorRules {
    public static func evaluate(
        onBattery: Bool,
        batteryPercent: Int?,
        thermalState: ProcessInfo.ThermalState,
        lidState: AwakeLidState,
        settings: AwakeSessionSettings
    ) -> AwakeFloorDecision {
        var endReason: AwakeSessionEndReason? = nil
        if settings.thermalRulesEnabled && thermalState == .critical {
            endReason = .thermalCritical
        } else if onBattery, settings.batteryEndFloorPercent > 0, let pct = batteryPercent, pct <= settings.batteryEndFloorPercent {
            endReason = .batteryFloor
        }

        var shouldEnableLPM = false
        var cause: String? = nil
        if settings.thermalRulesEnabled && (thermalState == .serious || thermalState == .critical) {
            shouldEnableLPM = true
            cause = "thermal"
        } else if onBattery, settings.batteryLowPowerFloorPercent > 0, let pct = batteryPercent, pct <= settings.batteryLowPowerFloorPercent {
            shouldEnableLPM = true
            cause = "battery"
        } else if lidState == .closed && settings.lowPowerOnLidClose {
            shouldEnableLPM = true
            cause = "lidClosed"
        }

        return AwakeFloorDecision(
            shouldEndReason: endReason,
            shouldEnableLowPower: shouldEnableLPM,
            lowPowerCause: cause
        )
    }
}
