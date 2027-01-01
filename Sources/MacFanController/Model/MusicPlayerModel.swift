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
        if lowerID.contains("safari") || lowerID.contains("chrome") || lowerID.contains("arc") || lowerID.contains("brave") || lowerID.contains("firefox") || lowerID.contains("edge") || lowerID.contains("zen") || lowerID.contains("vivaldi") || lowerID.contains("opera") {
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

public enum GlassTextContrastMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case standard
    case crispHalo
    case adaptiveScrim

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .standard: return L("Standard", "標準")
        case .crispHalo: return L("Crisp Halo (Clear Glass)", "雙層光暈（清透玻璃）")
        case .adaptiveScrim: return L("Adaptive Scrim (Native)", "原廠自適應對比")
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
    case lockScreen

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .floating: return L("Floating Player", "懸浮播放器")
        case .lockScreen: return L("Lock Screen Player", "鎖定畫面播放器")
        }
    }

    public var subtitle: String {
        switch self {
        case .floating: return L("Full Liquid Glass desktop player with lyrics & queue", "完整液態玻璃桌面播放器，含歌詞與待播清單")
        case .lockScreen: return L("Notification-style bar, click-to-expand artwork, lyrics & queue on Lock Screen", "鎖定畫面顯示通知播放列，可點擊展開全螢幕封面、同步歌詞與待播清單")
        }
    }

    public var symbolName: String {
        switch self {
        case .floating: return "macwindow"
        case .lockScreen: return "lock.rectangle.on.rectangle.fill"
        }
    }
}

public enum LockScreenDisplayMode: String, Equatable, Sendable {
    case collapsed
    case fullArtwork
    case lyrics
    case queue

    public var isSplitMode: Bool {
        self == .lyrics || self == .queue
    }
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
    public let artworkURL: String?

    public init(
        id: String = UUID().uuidString,
        title: String,
        artist: String,
        album: String = "",
        duration: TimeInterval = 0,
        sourceApp: MusicSourceApp,
        persistentID: String? = nil,
        artworkURL: String? = nil
    ) {
        self.id = id
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = max(0, duration)
        self.sourceApp = sourceApp
        self.persistentID = persistentID
        self.artworkURL = artworkURL
    }
}

public enum MusicSearchProvider: String, Codable, CaseIterable, Identifiable, Sendable {
    case appleMusic
    case spotify
    case youtubeMusic

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .appleMusic: return "Apple Music"
        case .spotify: return "Spotify"
        case .youtubeMusic: return "YouTube Music"
        }
    }

    public var symbolName: String {
        sourceApp.symbolName
    }

    public var sourceApp: MusicSourceApp {
        switch self {
        case .appleMusic: return .appleMusic
        case .spotify: return .spotify
        case .youtubeMusic: return .youtubeMusic
        }
    }
}

public struct MusicPlayerSettings: Codable, Equatable, Sendable {
    public var isEnabled: Bool
    public var enabledSurfaces: Set<MusicPlayerSurface>
    public var visualStyle: PlayerVisualStyle
    public var glassTextContrast: GlassTextContrastMode
    public var floatingLayout: FloatingPlayerLayout
    public var preferredSearchProvider: MusicSearchProvider
    public var soundGlowEnabled: Bool
    public var soundGlowIntensity: Double
    public var waveformEnabled: Bool
    public var syncedLyricsEnabled: Bool
    public var lyricsFontScale: Double
    public var autoHideWhenStopped: Bool
    public var hideFloatingInFullscreen: Bool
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
        enabledSurfaces: [.floating, .lockScreen],
        visualStyle: .liquidGlass,
        glassTextContrast: .crispHalo,
        floatingLayout: .compact,
        preferredSearchProvider: .appleMusic,
        soundGlowEnabled: true,
        soundGlowIntensity: 0.80,
        waveformEnabled: true,
        syncedLyricsEnabled: true,
        lyricsFontScale: 1.0,
        autoHideWhenStopped: false,
        hideFloatingInFullscreen: true,
        liveAudioTapEnabled: false,
        lockScreenShowLyrics: true,
        lockScreenShowClock: true,
        lockScreenCompactClock: true,
        lockScreenShowVolumeBar: true,
        lockScreenShowOnlyWhenPlaying: false,
        songChangeNotificationsEnabled: false,
        hapticFeedbackEnabled: true,
        snapToScreenEdges: true
    )

    public init(
        isEnabled: Bool = true,
        enabledSurfaces: Set<MusicPlayerSurface> = [.floating, .lockScreen],
        visualStyle: PlayerVisualStyle = .liquidGlass,
        glassTextContrast: GlassTextContrastMode = .crispHalo,
        floatingLayout: FloatingPlayerLayout = .compact,
        preferredSearchProvider: MusicSearchProvider = .appleMusic,
        soundGlowEnabled: Bool = true,
        soundGlowIntensity: Double = 0.80,
        waveformEnabled: Bool = true,
        syncedLyricsEnabled: Bool = true,
        lyricsFontScale: Double = 1.0,
        autoHideWhenStopped: Bool = false,
        hideFloatingInFullscreen: Bool = true,
        liveAudioTapEnabled: Bool = false,
        lockScreenShowLyrics: Bool = true,
        lockScreenShowClock: Bool = true,
        lockScreenCompactClock: Bool = true,
        lockScreenShowVolumeBar: Bool = true,
        lockScreenShowOnlyWhenPlaying: Bool = false,
        songChangeNotificationsEnabled: Bool = false,
        hapticFeedbackEnabled: Bool = true,
        snapToScreenEdges: Bool = true
    ) {
        self.isEnabled = isEnabled
        self.enabledSurfaces = enabledSurfaces
        self.visualStyle = visualStyle
        self.glassTextContrast = glassTextContrast
        self.floatingLayout = floatingLayout
        self.preferredSearchProvider = preferredSearchProvider
        self.soundGlowEnabled = soundGlowEnabled
        self.soundGlowIntensity = min(max(soundGlowIntensity.isFinite ? soundGlowIntensity : 0.78, 0.0), 1.0)
        self.waveformEnabled = waveformEnabled
        self.syncedLyricsEnabled = syncedLyricsEnabled
        self.lyricsFontScale = min(max(lyricsFontScale.isFinite ? lyricsFontScale : 1.0, 0.75), 1.50)
        self.autoHideWhenStopped = autoHideWhenStopped
        self.hideFloatingInFullscreen = hideFloatingInFullscreen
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
        case isEnabled, enabledSurfaces, visualStyle, glassTextContrast, floatingLayout, preferredSearchProvider, soundGlowEnabled, soundGlowIntensity
        case waveformEnabled, syncedLyricsEnabled, lyricsFontScale
        case autoHideWhenStopped, hideFloatingInFullscreen, liveAudioTapEnabled
        case lockScreenShowLyrics, lockScreenShowClock, lockScreenCompactClock, lockScreenShowVolumeBar, lockScreenShowOnlyWhenPlaying
        case songChangeNotificationsEnabled, hapticFeedbackEnabled, snapToScreenEdges
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = MusicPlayerSettings.default
        let decodedSurfaces: Set<MusicPlayerSurface>
        if let rawSurfaces = try? c.decode([String].self, forKey: .enabledSurfaces) {
            decodedSurfaces = Set(rawSurfaces.compactMap(MusicPlayerSurface.init(rawValue:)))
        } else {
            decodedSurfaces = defaults.enabledSurfaces
        }
        self.init(
            isEnabled: (try? c.decode(Bool.self, forKey: .isEnabled)) ?? defaults.isEnabled,
            enabledSurfaces: decodedSurfaces,
            visualStyle: (try? c.decode(PlayerVisualStyle.self, forKey: .visualStyle)) ?? defaults.visualStyle,
            glassTextContrast: (try? c.decode(GlassTextContrastMode.self, forKey: .glassTextContrast)) ?? defaults.glassTextContrast,
            floatingLayout: (try? c.decode(FloatingPlayerLayout.self, forKey: .floatingLayout)) ?? defaults.floatingLayout,
            preferredSearchProvider: (try? c.decode(MusicSearchProvider.self, forKey: .preferredSearchProvider)) ?? defaults.preferredSearchProvider,
            soundGlowEnabled: (try? c.decode(Bool.self, forKey: .soundGlowEnabled)) ?? defaults.soundGlowEnabled,
            soundGlowIntensity: (try? c.decode(Double.self, forKey: .soundGlowIntensity)) ?? defaults.soundGlowIntensity,
            waveformEnabled: (try? c.decode(Bool.self, forKey: .waveformEnabled)) ?? defaults.waveformEnabled,
            syncedLyricsEnabled: (try? c.decode(Bool.self, forKey: .syncedLyricsEnabled)) ?? defaults.syncedLyricsEnabled,
            lyricsFontScale: (try? c.decode(Double.self, forKey: .lyricsFontScale)) ?? defaults.lyricsFontScale,
            autoHideWhenStopped: (try? c.decode(Bool.self, forKey: .autoHideWhenStopped)) ?? defaults.autoHideWhenStopped,
            hideFloatingInFullscreen: (try? c.decode(Bool.self, forKey: .hideFloatingInFullscreen)) ?? defaults.hideFloatingInFullscreen,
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

public enum LyricsScriptTarget: Equatable, Sendable {
    case original
    case traditionalChinese
    case simplifiedChinese
}

public enum LyricsScriptConverter {
    public static func detectTrackScript(
        title: String,
        artist: String,
        album: String = "",
        appLanguage: AppLanguage = AppLanguageManager.shared.current,
        preferredLanguages: [String] = Locale.preferredLanguages
    ) -> LyricsScriptTarget {
        let combined = "\(title) \(artist) \(album)"
        if containsJapaneseKana(combined) || containsKoreanHangul(combined) || !containsHan(combined) {
            return .original
        }
        let preferred = fallbackScriptTarget(appLanguage: appLanguage, preferredLanguages: preferredLanguages)
        if preferred != .original {
            return preferred
        }
        for field in [title, artist, album] {
            let (tradCount, simpCount) = scriptDiffCounts(in: field)
            if tradCount > 0 && tradCount >= simpCount {
                return .traditionalChinese
            }
            if simpCount > tradCount {
                return .simplifiedChinese
            }
        }
        return .original
    }

    public static func convertText(_ text: String, target: LyricsScriptTarget) -> String {
        guard target != .original, !text.isEmpty else { return text }
        if containsJapaneseKana(text) || containsKoreanHangul(text) || !containsHan(text) {
            return text
        }
        let transform: StringTransform
        switch target {
        case .traditionalChinese:
            transform = StringTransform("Simplified-Traditional")
        case .simplifiedChinese:
            transform = StringTransform("Traditional-Simplified")
        case .original:
            return text
        }
        return text.applyingTransform(transform, reverse: false) ?? text
    }

    public static func apply(
        _ state: LyricsState,
        title: String,
        artist: String,
        album: String = "",
        appLanguage: AppLanguage = AppLanguageManager.shared.current,
        preferredLanguages: [String] = Locale.preferredLanguages
    ) -> LyricsState {
        let fullText: String
        switch state {
        case .synced(let lines):
            fullText = lines.map(\.text).joined(separator: "\n")
        case .plain(let text):
            fullText = text
        case .idle, .loading, .unavailable:
            return state
        }
        if containsJapaneseKana(fullText) || containsKoreanHangul(fullText) || !containsHan(fullText) {
            return state
        }
        var target = detectTrackScript(
            title: title,
            artist: artist,
            album: album,
            appLanguage: appLanguage,
            preferredLanguages: preferredLanguages
        )
        if target == .original {
            let combined = "\(title) \(artist) \(album)"
            if !containsJapaneseKana(combined) && !containsKoreanHangul(combined) {
                target = fallbackScriptTarget(appLanguage: appLanguage, preferredLanguages: preferredLanguages)
            }
        }
        guard target != .original else { return state }
        switch state {
        case .synced(let lines):
            return .synced(lines.map { LyricLine(time: $0.time, text: convertText($0.text, target: target)) })
        case .plain(let text):
            return .plain(convertText(text, target: target))
        case .idle, .loading, .unavailable:
            return state
        }
    }

    private static func fallbackScriptTarget(
        appLanguage: AppLanguage,
        preferredLanguages: [String]
    ) -> LyricsScriptTarget {
        if appLanguage == .traditionalChinese {
            return .traditionalChinese
        }
        for language in preferredLanguages {
            let normalized = language.lowercased().replacingOccurrences(of: "_", with: "-")
            if normalized.hasPrefix("zh-hant") || normalized.hasPrefix("zh-tw") || normalized.hasPrefix("zh-hk") || normalized.hasPrefix("zh-mo") {
                return .traditionalChinese
            }
            if normalized.hasPrefix("zh-hans") || normalized.hasPrefix("zh-cn") || normalized.hasPrefix("zh-sg") {
                return .simplifiedChinese
            }
        }
        return .original
    }

    private static func scriptDiffCounts(in text: String) -> (traditional: Int, simplified: Int) {
        guard !text.isEmpty else { return (0, 0) }
        let origScalars = Array(text.unicodeScalars.filter { isHanScalar($0.value) })
        guard !origScalars.isEmpty else { return (0, 0) }
        let simpText = text.applyingTransform(StringTransform("Traditional-Simplified"), reverse: false) ?? text
        let tradText = text.applyingTransform(StringTransform("Simplified-Traditional"), reverse: false) ?? text
        let simpScalars = Array(simpText.unicodeScalars.filter { isHanScalar($0.value) })
        let tradScalars = Array(tradText.unicodeScalars.filter { isHanScalar($0.value) })
        var tradCount = 0
        var simpCount = 0
        for idx in origScalars.indices {
            let orig = origScalars[idx]
            let simp = idx < simpScalars.count ? simpScalars[idx] : orig
            let trad = idx < tradScalars.count ? tradScalars[idx] : orig
            if simp != orig && trad == orig {
                tradCount += 1
            } else if trad != orig && simp == orig {
                simpCount += 1
            }
        }
        return (tradCount, simpCount)
    }

    private static func isHanScalar(_ value: UInt32) -> Bool {
        (0x4E00...0x9FFF).contains(value) || (0x3400...0x4DBF).contains(value) || (0x20000...0x2A6DF).contains(value)
    }

    private static func containsHan(_ text: String) -> Bool {
        text.unicodeScalars.contains { isHanScalar($0.value) }
    }

    private static func containsJapaneseKana(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0x3040...0x30FF).contains($0.value) }
    }

    private static func containsKoreanHangul(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0xAC00...0xD7AF).contains($0.value) || (0x1100...0x11FF).contains($0.value) }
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
