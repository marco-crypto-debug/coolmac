import CoreGraphics
import Foundation

public enum MusicSourceApp: String, Codable, CaseIterable, Identifiable, Sendable {
    case appleMusic
    case spotify
    case youtubeMusic
    case youtube
    case cider
    case browser
    case other

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .appleMusic: return L("Apple Music", "Apple Music")
        case .spotify: return "Spotify"
        case .youtubeMusic: return "YouTube Music"
        case .youtube: return "YouTube"
        case .cider: return "Cider"
        case .browser: return L("Web Player", "網頁播放器")
        case .other: return L("Now Playing", "現正播放")
        }
    }

    public var symbolName: String {
        switch self {
        case .appleMusic: return "music.note"
        case .spotify: return "dot.radiowaves.left.and.right"
        case .youtubeMusic: return "play.circle.fill"
        case .youtube: return "play.rectangle.fill"
        case .cider: return "music.quarternote.3"
        case .browser: return "globe"
        case .other: return "waveform"
        }
    }

    public var bundleIdentifier: String? {
        switch self {
        case .appleMusic: return "com.apple.Music"
        case .spotify: return "com.spotify.client"
        case .cider: return "sh.cider.Cider"
        case .youtubeMusic, .youtube, .browser, .other: return nil
        }
    }

    public var accentRGB: (Double, Double, Double) {
        switch self {
        case .appleMusic: return (0.98, 0.24, 0.36)
        case .spotify: return (0.12, 0.84, 0.38)
        case .youtubeMusic: return (1.0, 0.12, 0.18)
        case .youtube: return (1.0, 0.08, 0.08)
        case .cider: return (0.96, 0.31, 0.45)
        case .browser: return (0.28, 0.58, 0.98)
        case .other: return (0.58, 0.46, 0.98)
        }
    }

    public static func from(bundleIdentifier: String?, windowTitle: String? = nil) -> MusicSourceApp {
        let lowerID = (bundleIdentifier ?? "").lowercased()
        let lowerTitle = (windowTitle ?? "").lowercased()
        if lowerID.contains("com.apple.music") || lowerID.contains("itunes") {
            return .appleMusic
        }
        if lowerID.contains("spotify") {
            return .spotify
        }
        if lowerID.contains("cider") {
            return .cider
        }
        if lowerTitle.contains("youtube music") || lowerID.contains("youtube.music") {
            return .youtubeMusic
        }
        if lowerTitle.contains("youtube") {
            return .youtube
        }
        if lowerID.contains("safari") || lowerID.contains("chrome") || lowerID.contains("arc") || lowerID.contains("brave") || lowerID.contains("firefox") || lowerID.contains("edge") {
            return .browser
        }
        return .other
    }
}

public enum PlaybackState: String, Codable, Equatable, Sendable {
    case stopped
    case paused
    case playing

    public var isPlaying: Bool { self == .playing }
}

public enum RepeatMode: String, Codable, CaseIterable, Equatable, Sendable {
    case off
    case all
    case one

    public var next: RepeatMode {
        switch self {
        case .off: return .all
        case .all: return .one
        case .one: return .off
        }
    }

    public var symbolName: String {
        switch self {
        case .off, .all: return "repeat"
        case .one: return "repeat.1"
        }
    }
}

public enum PlayerVisualStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case liquidGlass
    case clearGlass
    case frosted
    case midnight

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .liquidGlass: return L("Liquid Glass", "液態玻璃")
        case .clearGlass: return L("Clear Glass", "極致透明玻璃")
        case .frosted: return L("Frosted Matte", "霧面磨砂")
        case .midnight: return L("Midnight Ink", "午夜深黑")
        }
    }
}

public enum FloatingPlayerLayout: String, Codable, CaseIterable, Identifiable, Sendable {
    case compact
    case expanded

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .compact: return L("Compact", "精簡橫條")
        case .expanded: return L("Album Card", "大封面卡片")
        }
    }
}

public struct AudioOutputDeviceInfo: Equatable, Identifiable, Sendable {
    public let id: UInt32
    public let uid: String
    public let name: String
    public let symbolName: String
    public let isDefault: Bool

    public init(
        id: UInt32,
        uid: String,
        name: String,
        symbolName: String = "hifispeaker.fill",
        isDefault: Bool = false
    ) {
        self.id = id
        self.uid = uid
        self.name = name
        self.symbolName = symbolName
        self.isDefault = isDefault
    }
}

public struct MusicSourceStatus: Equatable, Sendable, Identifiable {
    public let sourceApp: MusicSourceApp
    public let title: String
    public let artist: String
    public let isPlaying: Bool
    public let artworkURL: String?

    public var id: String { sourceApp.rawValue }
    public var hasTrack: Bool { !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    public init(
        sourceApp: MusicSourceApp,
        title: String = "",
        artist: String = "",
        isPlaying: Bool = false,
        artworkURL: String? = nil
    ) {
        self.sourceApp = sourceApp
        self.title = title
        self.artist = artist
        self.isPlaying = isPlaying
        self.artworkURL = artworkURL
    }
}

public enum MusicPlayerSurface: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case floating
    case compact
    case notch
    case dock
    case lyrics
    case lockScreen
    case menuBar

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .floating: return L("Floating Player", "懸浮播放器")
        case .compact: return L("Compact Cover", "精簡封面")
        case .notch: return L("Dynamic Island", "動態島瀏海")
        case .dock: return L("Dock Player", "Dock 播放器")
        case .lyrics: return L("Floating Lyrics", "懸浮歌詞視窗")
        case .lockScreen: return L("Lock Screen Player", "鎖定畫面播放器")
        case .menuBar: return L("Menu Bar Player", "選單列播放器")
        }
    }

    public var subtitle: String {
        switch self {
        case .floating: return L("Full Liquid Glass desktop player with lyrics & queue", "完整液態玻璃桌面播放器，含歌詞與待播清單")
        case .compact: return L("Resizable square album cover with hover controls & lyrics", "可調尺寸方形專輯封面，滑鼠移上顯示控制與歌詞")
        case .notch: return L("Notch pill with live waveform, expands on hover", "瀏海膠囊即時波形，懸停展開完整控制")
        case .dock: return L("Draggable Liquid Glass pill anchored near macOS Dock", "可自由拖移的 Dock 液態玻璃播放膠囊")
        case .lyrics: return L("Standalone draggable Liquid Glass synced lyrics window", "獨立可拖移的液態玻璃同步歌詞視窗")
        case .lockScreen: return L("Full-screen album artwork, synced lyrics & controls on Lock Screen", "鎖定畫面顯示全螢幕專輯封面、同步歌詞與播放控制")
        case .menuBar: return L("Now Playing card inside the CoolMac menu bar popover", "顯示於 CoolMac 選單列彈出視窗內的現正播放卡片")
        }
    }

    public var symbolName: String {
        switch self {
        case .floating: return "macwindow"
        case .compact: return "square.fill"
        case .notch: return "capsule.portrait.tophalf.filled"
        case .dock: return "dock.rectangle"
        case .lyrics: return "quote.bubble.fill"
        case .lockScreen: return "lock.rectangle.on.rectangle.fill"
        case .menuBar: return "menubar.rectangle"
        }
    }
}

public enum DockOrientation: String, Codable, Equatable, Sendable {
    case bottom
    case left
    case right
}

public struct TrackSnapshot: Codable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var artist: String
    public var album: String
    public var duration: TimeInterval
    public var elapsed: TimeInterval
    public var playbackState: PlaybackState
    public var sourceApp: MusicSourceApp
    public var artworkURL: String?
    public var isLiked: Bool
    public var shuffleEnabled: Bool
    public var repeatMode: RepeatMode
    public var volume: Double
    public var capturedAt: Date

    public init(
        id: String = "",
        title: String = "",
        artist: String = "",
        album: String = "",
        duration: TimeInterval = 0,
        elapsed: TimeInterval = 0,
        playbackState: PlaybackState = .stopped,
        sourceApp: MusicSourceApp = .other,
        artworkURL: String? = nil,
        isLiked: Bool = false,
        shuffleEnabled: Bool = false,
        repeatMode: RepeatMode = .off,
        volume: Double = 0.7,
        capturedAt: Date = Date()
    ) {
        self.id = id.isEmpty ? Self.makeID(title: title, artist: artist, album: album, source: sourceApp) : id
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = max(0, duration.isFinite ? duration : 0)
        self.elapsed = max(0, elapsed.isFinite ? elapsed : 0)
        self.playbackState = playbackState
        self.sourceApp = sourceApp
        self.artworkURL = artworkURL
        self.isLiked = isLiked
        self.shuffleEnabled = shuffleEnabled
        self.repeatMode = repeatMode
        self.volume = min(max(volume.isFinite ? volume : 0.7, 0.0), 1.0)
        self.capturedAt = capturedAt
    }

    public static let empty = TrackSnapshot()

    public var hasTrack: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var displaySubtitle: String {
        let parts = [artist, album].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        return parts.joined(separator: " — ")
    }

    public func estimatedElapsed(at now: Date = Date()) -> TimeInterval {
        guard hasTrack else { return 0 }
        let base = max(0, elapsed)
        let value: TimeInterval
        if playbackState == .playing {
            value = base + max(0, now.timeIntervalSince(capturedAt))
        } else {
            value = base
        }
        if duration > 0 {
            return min(value, duration)
        }
        return value
    }

    public func progress(at now: Date = Date()) -> Double {
        guard duration > 0 else { return 0 }
        return min(max(estimatedElapsed(at: now) / duration, 0), 1)
    }

    public static func makeID(title: String, artist: String, album: String, source: MusicSourceApp) -> String {
        "\(source.rawValue)|\(artist.lowercased())|\(title.lowercased())|\(album.lowercased())"
    }
}

public struct LyricLine: Equatable, Sendable, Identifiable {
    public let id: String
    public let time: TimeInterval
    public let text: String

    public init(time: TimeInterval, text: String) {
        self.time = max(0, time)
        self.text = text
        self.id = "\(Int((max(0, time) * 1000).rounded()))-\(text)"
    }
}

public enum LyricsState: Equatable, Sendable {
    case idle
    case loading(trackID: String)
    case synced([LyricLine])
    case plain(String)
    case unavailable

    public var hasContent: Bool {
        switch self {
        case .synced(let lines): return !lines.isEmpty
        case .plain(let text): return !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .idle, .loading, .unavailable: return false
        }
    }
}

public struct MusicQueueItem: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public let title: String
    public let artist: String
    public let album: String
    public let duration: TimeInterval
    public let sourceApp: MusicSourceApp
    public let artworkURL: String?
    public let persistentID: String?

    public init(
        id: String = UUID().uuidString,
        title: String,
        artist: String,
        album: String = "",
        duration: TimeInterval = 0,
        sourceApp: MusicSourceApp = .appleMusic,
        artworkURL: String? = nil,
        persistentID: String? = nil
    ) {
        self.id = id
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = max(0, duration)
        self.sourceApp = sourceApp
        self.artworkURL = artworkURL
        self.persistentID = persistentID
    }
}

public struct MusicSearchResult: Equatable, Sendable, Identifiable {
    public let id: String
    public let title: String
    public let artist: String
    public let album: String
    public let duration: TimeInterval
    public let sourceApp: MusicSourceApp
    public let persistentID: String?

    public init(
        id: String = UUID().uuidString,
        title: String,
        artist: String,
        album: String = "",
        duration: TimeInterval = 0,
        sourceApp: MusicSourceApp,
        persistentID: String? = nil
    ) {
        self.id = id
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = max(0, duration)
        self.sourceApp = sourceApp
        self.persistentID = persistentID
    }
}

public struct MusicPlayerSettings: Codable, Equatable, Sendable {
    public var isEnabled: Bool
    public var enabledSurfaces: Set<MusicPlayerSurface>
    public var visualStyle: PlayerVisualStyle
    public var floatingLayout: FloatingPlayerLayout
    public var soundGlowEnabled: Bool
    public var soundGlowIntensity: Double
    public var waveformEnabled: Bool
    public var syncedLyricsEnabled: Bool
    public var lyricsFontScale: Double
    public var compactSize: Double
    public var notchOnExternalDisplays: Bool
    public var notchOpenOnHover: Bool
    public var notchShowOutline: Bool
    public var autoHideWhenStopped: Bool
    public var liveAudioTapEnabled: Bool
    public var lockScreenShowLyrics: Bool
    public var lockScreenShowClock: Bool
    public var lockScreenCompactClock: Bool
    public var lockScreenShowVolumeBar: Bool
    public var lockScreenShowOnlyWhenPlaying: Bool
    public var songChangeNotificationsEnabled: Bool
    public var hapticFeedbackEnabled: Bool
    public var snapToScreenEdges: Bool

    public static let `default` = MusicPlayerSettings(
        isEnabled: true,
        enabledSurfaces: [.menuBar],
        visualStyle: .liquidGlass,
        floatingLayout: .compact,
        soundGlowEnabled: true,
        soundGlowIntensity: 0.78,
        waveformEnabled: true,
        syncedLyricsEnabled: true,
        lyricsFontScale: 1.0,
        compactSize: 168,
        notchOnExternalDisplays: true,
        notchOpenOnHover: true,
        notchShowOutline: true,
        autoHideWhenStopped: false,
        liveAudioTapEnabled: false,
        lockScreenShowLyrics: true,
        lockScreenShowClock: true,
        lockScreenCompactClock: false,
        lockScreenShowVolumeBar: true,
        lockScreenShowOnlyWhenPlaying: false,
        songChangeNotificationsEnabled: false,
        hapticFeedbackEnabled: true,
        snapToScreenEdges: true
    )

    public init(
        isEnabled: Bool = true,
        enabledSurfaces: Set<MusicPlayerSurface> = [.menuBar],
        visualStyle: PlayerVisualStyle = .liquidGlass,
        floatingLayout: FloatingPlayerLayout = .compact,
        soundGlowEnabled: Bool = true,
        soundGlowIntensity: Double = 0.78,
        waveformEnabled: Bool = true,
        syncedLyricsEnabled: Bool = true,
        lyricsFontScale: Double = 1.0,
        compactSize: Double = 168,
        notchOnExternalDisplays: Bool = true,
        notchOpenOnHover: Bool = true,
        notchShowOutline: Bool = true,
        autoHideWhenStopped: Bool = false,
        liveAudioTapEnabled: Bool = false,
        lockScreenShowLyrics: Bool = true,
        lockScreenShowClock: Bool = true,
        lockScreenCompactClock: Bool = false,
        lockScreenShowVolumeBar: Bool = true,
        lockScreenShowOnlyWhenPlaying: Bool = false,
        songChangeNotificationsEnabled: Bool = false,
        hapticFeedbackEnabled: Bool = true,
        snapToScreenEdges: Bool = true
    ) {
        self.isEnabled = isEnabled
        self.enabledSurfaces = enabledSurfaces
        self.visualStyle = visualStyle
        self.floatingLayout = floatingLayout
        self.soundGlowEnabled = soundGlowEnabled
        self.soundGlowIntensity = min(max(soundGlowIntensity.isFinite ? soundGlowIntensity : 0.78, 0.0), 1.0)
        self.waveformEnabled = waveformEnabled
        self.syncedLyricsEnabled = syncedLyricsEnabled
        self.lyricsFontScale = min(max(lyricsFontScale.isFinite ? lyricsFontScale : 1.0, 0.75), 1.50)
        self.compactSize = min(max(compactSize.isFinite ? compactSize : 168, 120), 260)
        self.notchOnExternalDisplays = notchOnExternalDisplays
        self.notchOpenOnHover = notchOpenOnHover
        self.notchShowOutline = notchShowOutline
        self.autoHideWhenStopped = autoHideWhenStopped
        self.liveAudioTapEnabled = liveAudioTapEnabled
        self.lockScreenShowLyrics = lockScreenShowLyrics
        self.lockScreenShowClock = lockScreenShowClock
        self.lockScreenCompactClock = lockScreenCompactClock
        self.lockScreenShowVolumeBar = lockScreenShowVolumeBar
        self.lockScreenShowOnlyWhenPlaying = lockScreenShowOnlyWhenPlaying
        self.songChangeNotificationsEnabled = songChangeNotificationsEnabled
        self.hapticFeedbackEnabled = hapticFeedbackEnabled
        self.snapToScreenEdges = snapToScreenEdges
    }

    public func isSurfaceEnabled(_ surface: MusicPlayerSurface) -> Bool {
        isEnabled && enabledSurfaces.contains(surface)
    }

    public mutating func setSurface(_ surface: MusicPlayerSurface, enabled: Bool) {
        if enabled {
            enabledSurfaces.insert(surface)
        } else {
            enabledSurfaces.remove(surface)
        }
    }

    enum CodingKeys: String, CodingKey {
        case isEnabled, enabledSurfaces, visualStyle, floatingLayout, soundGlowEnabled, soundGlowIntensity
        case waveformEnabled, syncedLyricsEnabled, lyricsFontScale, compactSize, notchOnExternalDisplays, notchOpenOnHover, notchShowOutline
        case autoHideWhenStopped, liveAudioTapEnabled
        case lockScreenShowLyrics, lockScreenShowClock, lockScreenCompactClock, lockScreenShowVolumeBar, lockScreenShowOnlyWhenPlaying
        case songChangeNotificationsEnabled, hapticFeedbackEnabled, snapToScreenEdges
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = MusicPlayerSettings.default
        self.init(
            isEnabled: (try? c.decode(Bool.self, forKey: .isEnabled)) ?? defaults.isEnabled,
            enabledSurfaces: (try? c.decode(Set<MusicPlayerSurface>.self, forKey: .enabledSurfaces)) ?? defaults.enabledSurfaces,
            visualStyle: (try? c.decode(PlayerVisualStyle.self, forKey: .visualStyle)) ?? defaults.visualStyle,
            floatingLayout: (try? c.decode(FloatingPlayerLayout.self, forKey: .floatingLayout)) ?? defaults.floatingLayout,
            soundGlowEnabled: (try? c.decode(Bool.self, forKey: .soundGlowEnabled)) ?? defaults.soundGlowEnabled,
            soundGlowIntensity: (try? c.decode(Double.self, forKey: .soundGlowIntensity)) ?? defaults.soundGlowIntensity,
            waveformEnabled: (try? c.decode(Bool.self, forKey: .waveformEnabled)) ?? defaults.waveformEnabled,
            syncedLyricsEnabled: (try? c.decode(Bool.self, forKey: .syncedLyricsEnabled)) ?? defaults.syncedLyricsEnabled,
            lyricsFontScale: (try? c.decode(Double.self, forKey: .lyricsFontScale)) ?? defaults.lyricsFontScale,
            compactSize: (try? c.decode(Double.self, forKey: .compactSize)) ?? defaults.compactSize,
            notchOnExternalDisplays: (try? c.decode(Bool.self, forKey: .notchOnExternalDisplays)) ?? defaults.notchOnExternalDisplays,
            notchOpenOnHover: (try? c.decode(Bool.self, forKey: .notchOpenOnHover)) ?? defaults.notchOpenOnHover,
            notchShowOutline: (try? c.decode(Bool.self, forKey: .notchShowOutline)) ?? defaults.notchShowOutline,
            autoHideWhenStopped: (try? c.decode(Bool.self, forKey: .autoHideWhenStopped)) ?? defaults.autoHideWhenStopped,
            liveAudioTapEnabled: (try? c.decode(Bool.self, forKey: .liveAudioTapEnabled)) ?? defaults.liveAudioTapEnabled,
            lockScreenShowLyrics: (try? c.decode(Bool.self, forKey: .lockScreenShowLyrics)) ?? defaults.lockScreenShowLyrics,
            lockScreenShowClock: (try? c.decode(Bool.self, forKey: .lockScreenShowClock)) ?? defaults.lockScreenShowClock,
            lockScreenCompactClock: (try? c.decode(Bool.self, forKey: .lockScreenCompactClock)) ?? defaults.lockScreenCompactClock,
            lockScreenShowVolumeBar: (try? c.decode(Bool.self, forKey: .lockScreenShowVolumeBar)) ?? defaults.lockScreenShowVolumeBar,
            lockScreenShowOnlyWhenPlaying: (try? c.decode(Bool.self, forKey: .lockScreenShowOnlyWhenPlaying)) ?? defaults.lockScreenShowOnlyWhenPlaying,
            songChangeNotificationsEnabled: (try? c.decode(Bool.self, forKey: .songChangeNotificationsEnabled)) ?? defaults.songChangeNotificationsEnabled,
            hapticFeedbackEnabled: (try? c.decode(Bool.self, forKey: .hapticFeedbackEnabled)) ?? defaults.hapticFeedbackEnabled,
            snapToScreenEdges: (try? c.decode(Bool.self, forKey: .snapToScreenEdges)) ?? defaults.snapToScreenEdges
        )
    }
}

public enum LRCParser {
    public static func parse(_ lrc: String) -> [LyricLine] {
        var offsetSeconds: TimeInterval = 0
        var parsed: [LyricLine] = []

        let lines = lrc.components(separatedBy: .newlines)
        for rawLine in lines {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }

            if line.lowercased().hasPrefix("[offset:"), line.hasSuffix("]") {
                let inner = line.dropFirst(8).dropLast()
                if let ms = Double(inner.trimmingCharacters(in: .whitespaces)) {
                    offsetSeconds = ms / 1000.0
                }
                continue
            }

            var timestamps: [TimeInterval] = []
            var cursor = line.startIndex
            while cursor < line.endIndex, line[cursor] == "[" {
                guard let close = line[cursor...].firstIndex(of: "]") else { break }
                let token = String(line[line.index(after: cursor)..<close])
                if let seconds = parseTimestamp(token) {
                    timestamps.append(seconds)
                    cursor = line.index(after: close)
                } else {
                    break
                }
            }

            guard !timestamps.isEmpty else { continue }
            let text = String(line[cursor...]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }

            for ts in timestamps {
                parsed.append(LyricLine(time: max(0, ts + offsetSeconds), text: text))
            }
        }

        return parsed.sorted { lhs, rhs in
            if lhs.time != rhs.time { return lhs.time < rhs.time }
            return lhs.text < rhs.text
        }
    }

    public static func parseTimestamp(_ token: String) -> TimeInterval? {
        let parts = token.split(separator: ":", maxSplits: 1)
        guard parts.count == 2,
              let minutes = Double(parts[0]),
              let seconds = Double(parts[1]),
              minutes >= 0, seconds >= 0, minutes.isFinite, seconds.isFinite else {
            return nil
        }
        return minutes * 60.0 + seconds
    }

    public static func activeLineIndex(for elapsed: TimeInterval, in lines: [LyricLine]) -> Int? {
        guard !lines.isEmpty else { return nil }
        if elapsed < lines[0].time { return nil }
        var low = 0
        var high = lines.count - 1
        var result = 0
        while low <= high {
            let mid = (low + high) / 2
            if lines[mid].time <= elapsed {
                result = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }
        return result
    }
}

public enum MusicTimeFormatter {
    public static func format(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite, seconds > 0 else { return "0:00" }
        let total = Int(seconds.rounded(.down))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%d:%02d", minutes, secs)
    }
}

public enum WaveformSmoothingMath {
    public static func smooth(
        current: [Double],
        target: [Double],
        attack: Double = 0.42,
        release: Double = 0.18
    ) -> [Double] {
        let count = target.count
        guard count > 0 else { return [] }
        let a = min(max(attack, 0.01), 1.0)
        let r = min(max(release, 0.01), 1.0)
        return (0..<count).map { idx in
            let prev = idx < current.count ? current[idx] : 0
            let raw = target[idx].isFinite ? min(max(target[idx], 0.0), 1.0) : 0
            let coeff = raw >= prev ? a : r
            return min(max(prev + (raw - prev) * coeff, 0.0), 1.0)
        }
    }

    public static func glowStrength(from bands: [Double], intensity: Double) -> Double {
        guard !bands.isEmpty else { return 0 }
        let clampedIntensity = min(max(intensity.isFinite ? intensity : 0, 0), 1)
        let mean = bands.reduce(0, +) / Double(bands.count)
        let peak = bands.max() ?? 0
        return min(max((mean * 0.55 + peak * 0.45) * clampedIntensity, 0), 1)
    }

    public static func reactiveBands(phase: Double, barCount: Int = 16, playing: Bool) -> [Double] {
        guard barCount > 0 else { return [] }
        guard playing else { return Array(repeating: 0.08, count: barCount) }
        return (0..<barCount).map { i in
            let norm = Double(i) / Double(max(1, barCount - 1))
            let centerWeight = 1.0 - abs(norm - 0.5) * 0.85
            let waveA = sin(phase * 3.1 + Double(i) * 0.72)
            let waveB = cos(phase * 5.3 - Double(i) * 0.48)
            let combined = 0.42 + 0.34 * waveA + 0.20 * waveB
            return min(max(combined * centerWeight, 0.10), 0.98)
        }
    }
}

public enum DockGeometryMath {
    public static func detectOrientation(screenFrame: CGRect, visibleFrame: CGRect) -> DockOrientation {
        let leftInset = max(0, visibleFrame.minX - screenFrame.minX)
        let rightInset = max(0, screenFrame.maxX - visibleFrame.maxX)
        let bottomInset = max(0, visibleFrame.minY - screenFrame.minY)
        if leftInset > bottomInset && leftInset > rightInset && leftInset >= 24 {
            return .left
        }
        if rightInset > bottomInset && rightInset > leftInset && rightInset >= 24 {
            return .right
        }
        return .bottom
    }

    public static func dockPlayerFrame(
        panelSize: CGSize,
        screenFrame: CGRect,
        visibleFrame: CGRect,
        margin: CGFloat = 12
    ) -> CGRect {
        let orientation = detectOrientation(screenFrame: screenFrame, visibleFrame: visibleFrame)
        switch orientation {
        case .bottom:
            let x = visibleFrame.midX - panelSize.width / 2
            let y = visibleFrame.minY + margin
            return CGRect(x: x, y: y, width: panelSize.width, height: panelSize.height)
        case .left:
            let x = visibleFrame.minX + margin
            let y = visibleFrame.midY - panelSize.height / 2
            return CGRect(x: x, y: y, width: panelSize.width, height: panelSize.height)
        case .right:
            let x = visibleFrame.maxX - panelSize.width - margin
            let y = visibleFrame.midY - panelSize.height / 2
            return CGRect(x: x, y: y, width: panelSize.width, height: panelSize.height)
        }
    }

    public static func notchPlayerFrame(
        panelSize: CGSize,
        screenFrame: CGRect,
        topInset: CGFloat = 0
    ) -> CGRect {
        let x = screenFrame.midX - panelSize.width / 2
        let y = screenFrame.maxY - panelSize.height - max(0, topInset)
        return CGRect(x: x, y: y, width: panelSize.width, height: panelSize.height)
    }
}
