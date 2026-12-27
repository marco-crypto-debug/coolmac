import AppKit
import Foundation

public struct MusicPollResult: Sendable {
    public let track: TrackSnapshot
    public let artworkData: Data?
    public let queue: [MusicQueueItem]
    public let history: [MusicQueueItem]
    public let availableSources: [MusicSourceStatus]

    public init(
        track: TrackSnapshot,
        artworkData: Data? = nil,
        queue: [MusicQueueItem] = [],
        history: [MusicQueueItem] = [],
        availableSources: [MusicSourceStatus] = []
    ) {
        self.track = track
        self.artworkData = artworkData
        self.queue = queue
        self.history = history
        self.availableSources = availableSources
    }
}

public enum MusicControlCommand: Sendable {
    case play
    case pause
    case playPause
    case nextTrack
    case previousTrack
    case seek(TimeInterval)
    case setVolume(Double)
    case toggleShuffle
    case cycleRepeat(RepeatMode)
    case toggleLike
    case playQueueItem(MusicQueueItem)
    case removeQueueItem(MusicQueueItem)
    case openSourceApp(MusicSourceApp)
}

public protocol MusicPlayerBackend: AnyObject, Sendable {
    func pollNowPlaying() -> MusicPollResult
    func sendCommand(_ command: MusicControlCommand, activeSource: MusicSourceApp)
    func searchTracks(query: String) -> [MusicSearchResult]
    func playSearchResult(_ result: MusicSearchResult)
    func startObservingChanges(_ onChange: @escaping @Sendable () -> Void)
    func stopObservingChanges()
}

public extension MusicPlayerBackend {
    func startObservingChanges(_ onChange: @escaping @Sendable () -> Void) {}
    func stopObservingChanges() {}
}

public final class MacOSMusicPlayerBackend: MusicPlayerBackend, @unchecked Sendable {
    private let lock = NSLock()
    private var distributedObservers: [NSObjectProtocol] = []
    private var cachedAppleMusicQueueTrackID: String? = nil
    private var cachedAppleMusicQueueAt: Date = .distantPast
    private var cachedAppleMusicQueue: [MusicQueueItem] = []
    private var cachedMRQueueTrackID: String? = nil
    private var cachedMRQueueAt: Date = .distantPast
    private var cachedMRQueue: [MusicQueueItem] = []
    private var cachedMRHistory: [MusicQueueItem] = []
    private var pendingAppleMusicRepeatMode: RepeatMode? = nil

    private typealias MRMediaRemoteSendCommandFn = @convention(c) (Int, AnyObject?) -> Void
    private typealias MRMediaRemoteSetElapsedTimeFn = @convention(c) (Double) -> Void
    private typealias MRMediaRemoteGetNowPlayingInfoFn = @convention(c) (DispatchQueue, @escaping @convention(block) (CFDictionary?) -> Void) -> Void
    private typealias MRMediaRemoteGetNowPlayingIsPlayingFn = @convention(c) (DispatchQueue, @escaping @convention(block) (Bool) -> Void) -> Void
    private typealias MRMediaRemoteGetNowPlayingClientFn = @convention(c) (DispatchQueue, @escaping @convention(block) (AnyObject?) -> Void) -> Void
    private typealias MRNowPlayingClientGetBundleIDFn = @convention(c) (AnyObject) -> CFString?
    private typealias MRPlaybackQueueRequestCreateFn = @convention(c) (Int64, Int64) -> AnyObject?
    private typealias MRPlaybackQueueRequestSetBoolFn = @convention(c) (AnyObject, Bool) -> Void
    private typealias MRRequestPlaybackQueueForPlayerFn = @convention(c) (AnyObject, AnyObject?, DispatchQueue, @escaping @convention(block) (AnyObject?, AnyObject?) -> Void) -> Void
    private let mediaRemoteHandle: UnsafeMutableRawPointer?
    private let mrSendCommand: MRMediaRemoteSendCommandFn?
    private let mrSetElapsedTime: MRMediaRemoteSetElapsedTimeFn?
    private let mrGetNowPlayingInfo: MRMediaRemoteGetNowPlayingInfoFn?
    private let mrGetIsPlaying: MRMediaRemoteGetNowPlayingIsPlayingFn?
    private let mrGetNowPlayingClient: MRMediaRemoteGetNowPlayingClientFn?
    private let mrClientBundleID: MRNowPlayingClientGetBundleIDFn?
    private let mrQueueRequestCreate: MRPlaybackQueueRequestCreateFn?
    private let mrQueueRequestSetIncludeMetadata: MRPlaybackQueueRequestSetBoolFn?
    private let mrRequestPlaybackQueue: MRRequestPlaybackQueueForPlayerFn?

    public init() {
        let handle = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY)
        self.mediaRemoteHandle = handle
        if let handle,
           let sendSym = dlsym(handle, "MRMediaRemoteSendCommand") {
            self.mrSendCommand = unsafeBitCast(sendSym, to: MRMediaRemoteSendCommandFn.self)
        } else {
            self.mrSendCommand = nil
        }
        if let handle,
           let seekSym = dlsym(handle, "MRMediaRemoteSetElapsedTime") {
            self.mrSetElapsedTime = unsafeBitCast(seekSym, to: MRMediaRemoteSetElapsedTimeFn.self)
        } else {
            self.mrSetElapsedTime = nil
        }
        if let handle,
           let infoSym = dlsym(handle, "MRMediaRemoteGetNowPlayingInfo") {
            self.mrGetNowPlayingInfo = unsafeBitCast(infoSym, to: MRMediaRemoteGetNowPlayingInfoFn.self)
        } else {
            self.mrGetNowPlayingInfo = nil
        }
        if let handle,
           let playingSym = dlsym(handle, "MRMediaRemoteGetNowPlayingApplicationIsPlaying") {
            self.mrGetIsPlaying = unsafeBitCast(playingSym, to: MRMediaRemoteGetNowPlayingIsPlayingFn.self)
        } else {
            self.mrGetIsPlaying = nil
        }
        if let handle,
           let clientSym = dlsym(handle, "MRMediaRemoteGetNowPlayingClient") {
            self.mrGetNowPlayingClient = unsafeBitCast(clientSym, to: MRMediaRemoteGetNowPlayingClientFn.self)
        } else {
            self.mrGetNowPlayingClient = nil
        }
        if let handle,
           let bundleSym = dlsym(handle, "MRNowPlayingClientGetBundleIdentifier") {
            self.mrClientBundleID = unsafeBitCast(bundleSym, to: MRNowPlayingClientGetBundleIDFn.self)
        } else {
            self.mrClientBundleID = nil
        }
        if let handle,
           let createSym = dlsym(handle, "MRPlaybackQueueRequestCreate") {
            self.mrQueueRequestCreate = unsafeBitCast(createSym, to: MRPlaybackQueueRequestCreateFn.self)
        } else {
            self.mrQueueRequestCreate = nil
        }
        if let handle,
           let metaSym = dlsym(handle, "MRPlaybackQueueRequestSetIncludeMetadata") {
            self.mrQueueRequestSetIncludeMetadata = unsafeBitCast(metaSym, to: MRPlaybackQueueRequestSetBoolFn.self)
        } else {
            self.mrQueueRequestSetIncludeMetadata = nil
        }
        if let handle,
           let reqSym = dlsym(handle, "MRMediaRemoteRequestNowPlayingPlaybackQueueForPlayerSync") {
            self.mrRequestPlaybackQueue = unsafeBitCast(reqSym, to: MRRequestPlaybackQueueForPlayerFn.self)
        } else {
            self.mrRequestPlaybackQueue = nil
        }
    }

    deinit {
        stopObservingChanges()
    }

    // MARK: - Distributed Notifications (Instant Sync from Spotify & Apple Music)

    public func startObservingChanges(_ onChange: @escaping @Sendable () -> Void) {
        stopObservingChanges()
        let dnc = DistributedNotificationCenter.default()
        let names: [NSNotification.Name] = [
            NSNotification.Name("com.spotify.client.PlaybackStateChanged"),
            NSNotification.Name("com.apple.Music.playerInfo")
        ]
        var observers: [NSObjectProtocol] = []
        for name in names {
            let token = dnc.addObserver(forName: name, object: nil, queue: nil) { _ in
                onChange()
            }
            observers.append(token)
        }
        lock.lock()
        distributedObservers = observers
        lock.unlock()
    }

    public func stopObservingChanges() {
        lock.lock()
        let existing = distributedObservers
        distributedObservers.removeAll()
        lock.unlock()
        let dnc = DistributedNotificationCenter.default()
        for token in existing {
            dnc.removeObserver(token)
        }
    }

    // MARK: - Polling

    public func pollNowPlaying() -> MusicPollResult {
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))

        var spotifyResult: MusicPollResult?
        if running.contains("com.spotify.client") {
            spotifyResult = pollSpotify()
        }

        var appleMusicResult: MusicPollResult?
        if running.contains("com.apple.Music") {
            appleMusicResult = pollAppleMusic()
        }

        let browserResult = pollBrowserMedia(running: running)
        let mediaRemoteResult = pollMediaRemote()

        var sources: [MusicSourceStatus] = []
        if let sr = spotifyResult, sr.track.hasTrack {
            sources.append(MusicSourceStatus(
                sourceApp: .spotify,
                title: sr.track.title,
                artist: sr.track.artist,
                isPlaying: sr.track.playbackState == .playing,
                artworkURL: sr.track.artworkURL
            ))
        } else if running.contains("com.spotify.client") {
            sources.append(MusicSourceStatus(sourceApp: .spotify))
        }

        if let am = appleMusicResult, am.track.hasTrack {
            sources.append(MusicSourceStatus(
                sourceApp: .appleMusic,
                title: am.track.title,
                artist: am.track.artist,
                isPlaying: am.track.playbackState == .playing,
                artworkURL: am.track.artworkURL
            ))
        } else if running.contains("com.apple.Music") {
            sources.append(MusicSourceStatus(sourceApp: .appleMusic))
        }

        if let br = browserResult, br.track.hasTrack {
            sources.append(MusicSourceStatus(
                sourceApp: br.track.sourceApp,
                title: br.track.title,
                artist: br.track.artist,
                isPlaying: br.track.playbackState == .playing,
                artworkURL: br.track.artworkURL
            ))
        }

        if let mr = mediaRemoteResult, mr.track.hasTrack,
           !sources.contains(where: { $0.sourceApp == mr.track.sourceApp && $0.hasTrack }) {
            sources.append(MusicSourceStatus(
                sourceApp: mr.track.sourceApp,
                title: mr.track.title,
                artist: mr.track.artist,
                isPlaying: mr.track.playbackState == .playing,
                artworkURL: mr.track.artworkURL
            ))
        }

        if sources.isEmpty {
            sources = [
                MusicSourceStatus(sourceApp: .spotify),
                MusicSourceStatus(sourceApp: .appleMusic)
            ]
        } else if sources.count == 1 {
            let fallback: MusicSourceApp = sources[0].sourceApp == .spotify ? .appleMusic : .spotify
            sources.append(MusicSourceStatus(sourceApp: fallback))
        }

        let primary: MusicPollResult
        if let sr = spotifyResult, sr.track.playbackState == .playing {
            primary = sr
        } else if let am = appleMusicResult, am.track.playbackState == .playing {
            primary = am
        } else if let mr = mediaRemoteResult, mr.track.playbackState == .playing {
            primary = mr
        } else if let br = browserResult, br.track.hasTrack {
            primary = br
        } else if let sr = spotifyResult, sr.track.hasTrack {
            primary = sr
        } else if let am = appleMusicResult, am.track.hasTrack {
            primary = am
        } else if let mr = mediaRemoteResult, mr.track.hasTrack {
            primary = mr
        } else {
            primary = MusicPollResult(track: .empty)
        }

        var resolvedTrack = primary.track
        if let mr = mediaRemoteResult,
           mr.track.hasTrack,
           mr.track.sourceApp == resolvedTrack.sourceApp,
           mr.track.title == resolvedTrack.title,
           mr.track.playbackState == resolvedTrack.playbackState,
           mr.track.duration > 0 {
            resolvedTrack = TrackSnapshot(
                title: resolvedTrack.title,
                artist: resolvedTrack.artist,
                album: resolvedTrack.album,
                duration: resolvedTrack.duration > 0 ? resolvedTrack.duration : mr.track.duration,
                elapsed: mr.track.elapsed,
                playbackState: resolvedTrack.playbackState,
                sourceApp: resolvedTrack.sourceApp,
                artworkURL: resolvedTrack.artworkURL,
                isLiked: resolvedTrack.isLiked,
                shuffleEnabled: resolvedTrack.shuffleEnabled,
                repeatMode: resolvedTrack.repeatMode,
                volume: resolvedTrack.volume,
                capturedAt: mr.track.capturedAt
            )
        }

        var resolvedQueue = primary.queue
        var resolvedHistory = primary.history
        if resolvedTrack.hasTrack {
            let mrQueue = fetchMediaRemotePlaybackQueueCached(trackID: resolvedTrack.id, sourceApp: resolvedTrack.sourceApp)
            if !mrQueue.upNext.isEmpty {
                resolvedQueue = mrQueue.upNext
            }
            if resolvedHistory.isEmpty && !mrQueue.history.isEmpty {
                resolvedHistory = mrQueue.history
            }
        }

        return MusicPollResult(
            track: resolvedTrack,
            artworkData: primary.artworkData,
            queue: resolvedQueue,
            history: resolvedHistory,
            availableSources: sources
        )
    }

    // MARK: - Playback Commands

    public func sendCommand(_ command: MusicControlCommand, activeSource: MusicSourceApp) {
        switch command {
        case .openSourceApp(let source):
            openApp(source)
        case .play:
            if activeSource == .appleMusic {
                _ = executeAppleScript("tell application \"Music\" to play")
            } else if activeSource == .spotify {
                _ = executeAppleScript("tell application \"Spotify\" to play")
            } else if let mrSendCommand {
                mrSendCommand(0, nil)
            }
        case .pause:
            if activeSource == .appleMusic {
                _ = executeAppleScript("tell application \"Music\" to pause")
            } else if activeSource == .spotify {
                _ = executeAppleScript("tell application \"Spotify\" to pause")
            } else if let mrSendCommand {
                mrSendCommand(1, nil)
            }
        case .playPause:
            if activeSource == .appleMusic {
                _ = executeAppleScript("tell application \"Music\" to playpause")
            } else if activeSource == .spotify {
                _ = executeAppleScript("tell application \"Spotify\" to playpause")
            } else if let mrSendCommand {
                mrSendCommand(2, nil)
            } else {
                postHIDMediaKey(16)
            }
        case .nextTrack:
            if activeSource == .appleMusic {
                _ = executeAppleScript("tell application \"Music\" to next track")
            } else if activeSource == .spotify {
                _ = executeAppleScript("tell application \"Spotify\" to next track")
            } else if let mrSendCommand {
                mrSendCommand(4, nil)
            } else {
                postHIDMediaKey(17)
            }
        case .previousTrack:
            if activeSource == .appleMusic {
                _ = executeAppleScript("tell application \"Music\" to previous track")
            } else if activeSource == .spotify {
                _ = executeAppleScript("tell application \"Spotify\" to previous track")
            } else if let mrSendCommand {
                mrSendCommand(5, nil)
            } else {
                postHIDMediaKey(18)
            }
        case .seek(let seconds):
            let clamped = max(0, seconds)
            if activeSource == .appleMusic {
                _ = executeAppleScript("tell application \"Music\" to set player position to \(String(format: "%.2f", clamped))")
            } else if activeSource == .spotify {
                _ = executeAppleScript("tell application \"Spotify\" to set player position to \(String(format: "%.2f", clamped))")
            } else if let mrSetElapsedTime {
                mrSetElapsedTime(clamped)
            }
        case .setVolume(let vol):
            let pct = Int((min(max(vol, 0), 1) * 100).rounded())
            if activeSource == .appleMusic {
                _ = executeAppleScript("tell application \"Music\" to set sound volume to \(pct)")
            } else if activeSource == .spotify {
                _ = executeAppleScript("tell application \"Spotify\" to set sound volume to \(pct)")
            }
        case .toggleShuffle:
            if activeSource == .appleMusic {
                _ = executeAppleScript("tell application \"Music\" to set shuffle enabled to (not shuffle enabled)")
            } else if activeSource == .spotify {
                _ = executeAppleScript("tell application \"Spotify\" to set shuffling to (not shuffling)")
            }
        case .cycleRepeat(let nextMode):
            if activeSource == .appleMusic {
                applyAppleMusicRepeatMode(nextMode)
            } else if activeSource == .spotify {
                // Spotify AppleScript exposes only boolean context repeat (off / all).
                let flag = nextMode == .off ? "false" : "true"
                _ = executeAppleScript("tell application \"Spotify\" to set repeating to \(flag)")
            } else if let mrSendCommand {
                // MediaRemote command 7 cycles repeat for players that honor system now-playing commands.
                mrSendCommand(7, nil)
            }
        case .toggleLike:
            if activeSource == .appleMusic {
                _ = executeAppleScript("""
                tell application "Music"
                    if player state is not stopped then
                        try
                            set favorited of current track to (not favorited of current track)
                        end try
                    end if
                end tell
                """)
            }
        case .playQueueItem(let item):
            playQueueItem(item, activeSource: activeSource)
        case .removeQueueItem(let item):
            removeQueueItem(item, activeSource: activeSource)
        }
    }

    // MARK: - Queue Actions

    private func playQueueItem(_ item: MusicQueueItem, activeSource: MusicSourceApp) {
        if let pid = item.persistentID, pid.hasPrefix("mr:"), let mrSendCommand {
            let contentItemID = String(pid.dropFirst(3))
            if !contentItemID.isEmpty {
                let options: NSDictionary = ["kMRMediaRemoteOptionContentItemID": contentItemID]
                mrSendCommand(131, options)
                lock.lock()
                cachedMRQueueAt = .distantPast
                cachedMRQueueTrackID = nil
                lock.unlock()
                return
            }
        }
        let source = item.sourceApp == .other ? activeSource : item.sourceApp
        switch source {
        case .appleMusic:
            playAppleMusicQueueItem(item)
        case .spotify:
            // Without Spotify Web API OAuth we cannot resolve an arbitrary track URI from iTunes metadata;
            // open the closest Spotify search when there is no direct track ID.
            if let pid = item.persistentID,
               !pid.isEmpty,
               pid.hasPrefix("spotify:") || pid.count == 22 {
                let uri = pid.hasPrefix("spotify:") ? pid : "spotify:track:\(pid)"
                _ = executeAppleScript("tell application \"Spotify\" to play track \"\(Self.escapeAppleScriptString(uri))\"")
            } else {
                let query = [item.title, item.artist]
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                    .joined(separator: " ")
                if let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
                   let url = URL(string: "spotify:search:\(encoded)") {
                    NSWorkspace.shared.open(url)
                }
            }
        case .youtubeMusic:
            let query = [item.title, item.artist].filter { !$0.isEmpty }.joined(separator: " ")
            if let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
               let url = URL(string: "https://music.youtube.com/search?q=\(encoded)") {
                NSWorkspace.shared.open(url)
            }
        case .youtube:
            let query = [item.title, item.artist].filter { !$0.isEmpty }.joined(separator: " ")
            if let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
               let url = URL(string: "https://www.youtube.com/results?search_query=\(encoded)") {
                NSWorkspace.shared.open(url)
            }
        case .cider, .browser, .other:
            openApp(source)
        }
    }

    private func removeQueueItem(_ item: MusicQueueItem, activeSource: MusicSourceApp) {
        if let pid = item.persistentID, pid.hasPrefix("mr:"), let mrSendCommand {
            let contentItemID = String(pid.dropFirst(3))
            if !contentItemID.isEmpty {
                let options: NSDictionary = ["kMRMediaRemoteOptionContentItemID": contentItemID]
                mrSendCommand(129, options)
                lock.lock()
                cachedMRQueueAt = .distantPast
                cachedMRQueueTrackID = nil
                lock.unlock()
                return
            }
        }
        let source = item.sourceApp == .other ? activeSource : item.sourceApp
        guard source == .appleMusic else { return }
        let pid = Self.escapeAppleScriptString(item.persistentID ?? "")
        let title = Self.escapeAppleScriptString(item.title)
        let artist = Self.escapeAppleScriptString(item.artist)
        let nameMatch = artist.isEmpty
            ? "name is \"\(title)\""
            : "name is \"\(title)\" and artist is \"\(artist)\""

        var blocks: [String] = []
        if !pid.isEmpty {
            blocks.append("""
            try
                set t to first track of pl whose persistent ID is "\(pid)"
                if (persistent ID of t) is not curPID then
                    delete t
                    return true
                end if
            end try
            """)
        }
        blocks.append("""
        try
            set t to first track of pl whose \(nameMatch)
            if (persistent ID of t) is not curPID then
                delete t
                return true
            end if
        end try
        """)

        let script = """
        tell application "Music"
            try
                set pl to current playlist
                set curPID to ""
                try
                    set curPID to persistent ID of current track
                end try
                \(blocks.joined(separator: "\n"))
            end try
            return false
        end tell
        """
        _ = executeAppleScript(script)
        lock.lock()
        cachedAppleMusicQueueAt = .distantPast
        cachedAppleMusicQueueTrackID = nil
        cachedAppleMusicQueue = []
        lock.unlock()
    }

    private func playAppleMusicQueueItem(_ item: MusicQueueItem) {
        let title = Self.escapeAppleScriptString(item.title)
        let artist = Self.escapeAppleScriptString(item.artist)
        let pid = Self.escapeAppleScriptString(item.persistentID ?? "")
        let nameMatch = artist.isEmpty
            ? "name is \"\(title)\""
            : "name is \"\(title)\" and artist is \"\(artist)\""

        var blocks: [String] = []
        if !pid.isEmpty {
            blocks.append("""
            try
                set t to first track of current playlist whose persistent ID is "\(pid)"
                play t
                return true
            end try
            """)
            blocks.append("""
            try
                set t to first track of library playlist 1 whose persistent ID is "\(pid)"
                play t
                return true
            end try
            """)
        }
        blocks.append("""
        try
            set t to first track of current playlist whose \(nameMatch)
            play t
            return true
        end try
        """)
        blocks.append("""
        try
            set t to first track of library playlist 1 whose \(nameMatch)
            play t
            return true
        end try
        """)

        let script = """
        tell application "Music"
            \(blocks.joined(separator: "\n"))
            return false
        end tell
        """
        _ = executeAppleScript(script)
        lock.lock()
        cachedAppleMusicQueueAt = .distantPast
        cachedAppleMusicQueueTrackID = nil
        cachedAppleMusicQueue = []
        lock.unlock()
    }

    private func applyAppleMusicRepeatMode(_ nextMode: RepeatMode) {
        let token: String
        switch nextMode {
        case .off: token = "off"
        case .all: token = "all"
        case .one: token = "one"
        }
        let script = """
        tell application "Music"
            if player state is stopped then
                return "stopped"
            end if
            try
                set song repeat to \(token)
            end try
            return (song repeat as text)
        end tell
        """
        let readback = executeAppleScript(script)?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        lock.lock()
        if readback == token {
            pendingAppleMusicRepeatMode = nil
        } else {
            // Music rejects repeat changes while stopped / without an active track; re-apply once active.
            pendingAppleMusicRepeatMode = nextMode
        }
        lock.unlock()
    }

    // MARK: - Search Anywhere

    public func searchTracks(query: String) -> [MusicSearchResult] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let escaped = Self.escapeAppleScriptString(trimmed)
        var results: [MusicSearchResult] = []
        var seenKeys = Set<String>()

        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        if running.contains("com.apple.Music") {
            let script = """
            tell application "Music"
                set matches to (every track of library playlist 1 whose name contains "\(escaped)" or artist contains "\(escaped)")
                set outLines to {}
                set lim to count of matches
                if lim > 8 then set lim to 8
                repeat with i from 1 to lim
                    set t to item i of matches
                    set pid to persistent ID of t
                    set tn to name of t
                    set ta to artist of t
                    set tal to album of t
                    set td to duration of t
                    set end of outLines to pid & tab & tn & tab & ta & tab & tal & tab & td
                end repeat
                set AppleScript's text item delimiters to linefeed
                return outLines as text
            end tell
            """
            if let output = executeAppleScript(script)?.stringValue, !output.isEmpty {
                for line in output.components(separatedBy: .newlines) {
                    let parts = line.components(separatedBy: "\t")
                    guard parts.count >= 5 else { continue }
                    let key = "\(parts[1].lowercased())|\(parts[2].lowercased())"
                    if seenKeys.insert(key).inserted {
                        results.append(MusicSearchResult(
                            id: "am-\(parts[0])",
                            title: parts[1],
                            artist: parts[2],
                            album: parts[3],
                            duration: Double(parts[4]) ?? 0,
                            sourceApp: .appleMusic,
                            persistentID: parts[0],
                            artworkURL: nil
                        ))
                    }
                }
            }
        }

        let preferredSource: MusicSourceApp = {
            if running.contains("com.spotify.client") { return .spotify }
            if running.contains("com.apple.Music") { return .appleMusic }
            return .youtubeMusic
        }()

        for item in Self.fetchITunesSearchResults(query: trimmed, limit: 12, preferredSource: preferredSource) {
            let key = "\(item.title.lowercased())|\(item.artist.lowercased())"
            if seenKeys.insert(key).inserted {
                results.append(item)
            }
        }

        if results.isEmpty {
            results.append(MusicSearchResult(
                id: "search-spotify-\(trimmed.lowercased())",
                title: trimmed,
                artist: L("Search in Spotify", "在 Spotify 搜尋"),
                album: "Spotify",
                duration: 0,
                sourceApp: .spotify,
                persistentID: nil,
                artworkURL: nil
            ))
            results.append(MusicSearchResult(
                id: "search-ytm-\(trimmed.lowercased())",
                title: trimmed,
                artist: L("Search in YouTube Music", "在 YouTube Music 搜尋"),
                album: "YouTube Music",
                duration: 0,
                sourceApp: .youtubeMusic,
                persistentID: nil,
                artworkURL: nil
            ))
        }
        return results
    }

    private static func fetchITunesSearchResults(query: String, limit: Int, preferredSource: MusicSourceApp) -> [MusicSearchResult] {
        var components = URLComponents(string: "https://itunes.apple.com/search")
        components?.queryItems = [
            URLQueryItem(name: "term", value: query),
            URLQueryItem(name: "media", value: "music"),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "limit", value: String(limit))
        ]
        guard let url = components?.url else { return [] }
        var request = URLRequest(url: url, timeoutInterval: 4.5)
        request.setValue("CoolMac/1.5", forHTTPHeaderField: "User-Agent")

        let sem = DispatchSemaphore(value: 0)
        final class Box: @unchecked Sendable {
            var data: Data?
        }
        let box = Box()
        let task = URLSession.shared.dataTask(with: request) { data, response, _ in
            if let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) {
                box.data = data
            }
            sem.signal()
        }
        task.resume()
        _ = sem.wait(timeout: .now() + 5.0)
        guard let data = box.data,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let rawResults = json["results"] as? [[String: Any]] else {
            return []
        }
        var out: [MusicSearchResult] = []
        out.reserveCapacity(rawResults.count)
        for entry in rawResults {
            guard let title = entry["trackName"] as? String, !title.isEmpty else { continue }
            let artist = (entry["artistName"] as? String) ?? ""
            let album = (entry["collectionName"] as? String) ?? ""
            let millis = (entry["trackTimeMillis"] as? Double) ?? 0
            let trackID = (entry["trackId"] as? NSNumber)?.stringValue ?? UUID().uuidString
            let art = (entry["artworkUrl100"] as? String) ?? (entry["artworkUrl60"] as? String)
            out.append(MusicSearchResult(
                id: "itunes-\(trackID)",
                title: title,
                artist: artist,
                album: album,
                duration: millis / 1000.0,
                sourceApp: preferredSource,
                persistentID: nil,
                artworkURL: art
            ))
        }
        return out
    }

    public func playSearchResult(_ result: MusicSearchResult) {
        if result.sourceApp == .appleMusic, let pid = result.persistentID, !pid.isEmpty {
            let escaped = Self.escapeAppleScriptString(pid)
            _ = executeAppleScript("""
            tell application "Music"
                set t to (first track of library playlist 1 whose persistent ID is "\(escaped)")
                play t
            end tell
            """)
            return
        }
        let isPlaceholderArtist = result.artist == L("Search in Spotify", "在 Spotify 搜尋")
            || result.artist == L("Search in YouTube Music", "在 YouTube Music 搜尋")
        let combinedQuery = (result.artist.isEmpty || isPlaceholderArtist) ? result.title : "\(result.title) \(result.artist)"
        let encoded = combinedQuery.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? result.title
        switch result.sourceApp {
        case .spotify:
            if let url = URL(string: "spotify:search:\(encoded)") {
                NSWorkspace.shared.open(url)
            }
        case .appleMusic:
            if let url = URL(string: "music://music.apple.com/search?term=\(encoded)") {
                NSWorkspace.shared.open(url)
            }
        case .youtubeMusic:
            if let url = URL(string: "https://music.youtube.com/search?q=\(encoded)") {
                NSWorkspace.shared.open(url)
            }
        case .youtube:
            if let url = URL(string: "https://www.youtube.com/results?search_query=\(encoded)") {
                NSWorkspace.shared.open(url)
            }
        default:
            openApp(result.sourceApp)
        }
    }

    // MARK: - Apple Music (NSAppleScript list descriptor, inspired by boring.notch)

    private func pollAppleMusic() -> MusicPollResult? {
        lock.lock()
        let pendingRepeat = pendingAppleMusicRepeatMode
        lock.unlock()
        let pendingRepeatLines: String
        if let pendingRepeat {
            let token: String
            switch pendingRepeat {
            case .off: token = "off"
            case .all: token = "all"
            case .one: token = "one"
            }
            pendingRepeatLines = """
                try
                    set song repeat to \(token)
                end try
            """
        } else {
            pendingRepeatLines = ""
        }
        let script = """
        tell application "Music"
            try
                if player state is stopped then
                    return {false, "", "", "", 0, 0, false, 0, 50, "", false}
                end if
                \(pendingRepeatLines)
                set isPlayingFlag to (player state is playing)
                set trackName to name of current track
                set trackArtist to ""
                try
                    set trackArtist to artist of current track
                end try
                set trackAlbum to ""
                try
                    set trackAlbum to album of current track
                end try
                set trackPos to 0
                try
                    set trackPos to player position
                end try
                set trackDur to 0
                try
                    set trackDur to duration of current track
                end try
                set shufState to shuffle enabled
                set repState to song repeat
                set repVal to 0
                if repState is all then
                    set repVal to 1
                else if repState is one then
                    set repVal to 2
                end if
                set volVal to sound volume
                set artData to ""
                try
                    set artData to data of artwork 1 of current track
                end try
                set favState to false
                try
                    set favState to favorited of current track
                end try
                return {isPlayingFlag, trackName, trackArtist, trackAlbum, trackPos, trackDur, shufState, repVal, volVal, artData, favState}
            on error
                return {false, "", "", "", 0, 0, false, 0, 50, "", false}
            end try
        end tell
        """
        guard let descriptor = executeAppleScript(script), descriptor.numberOfItems >= 11 else {
            return nil
        }
        let title = descriptor.atIndex(2)?.stringValue ?? ""
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        let isPlaying = descriptor.atIndex(1)?.booleanValue ?? false
        let artist = descriptor.atIndex(3)?.stringValue ?? ""
        let album = descriptor.atIndex(4)?.stringValue ?? ""
        let elapsed = descriptor.atIndex(5)?.doubleValue ?? 0
        let duration = descriptor.atIndex(6)?.doubleValue ?? 0
        let shuffle = descriptor.atIndex(7)?.booleanValue ?? false
        let repVal = descriptor.atIndex(8)?.int32Value ?? 0
        let repeatMode: RepeatMode = repVal == 2 ? .one : (repVal == 1 ? .all : .off)
        if let pendingRepeat, repeatMode == pendingRepeat {
            lock.lock()
            if pendingAppleMusicRepeatMode == pendingRepeat {
                pendingAppleMusicRepeatMode = nil
            }
            lock.unlock()
        }
        let volumePct = Double(descriptor.atIndex(9)?.int32Value ?? 70)
        let artDesc = descriptor.atIndex(10)
        let artworkData: Data? = (artDesc != nil && artDesc?.descriptorType != typeUnicodeText && (artDesc?.data.count ?? 0) > 64) ? artDesc?.data : nil
        let isLiked = descriptor.atIndex(11)?.booleanValue ?? false

        let track = TrackSnapshot(
            title: title,
            artist: artist,
            album: album,
            duration: duration,
            elapsed: elapsed,
            playbackState: isPlaying ? .playing : .paused,
            sourceApp: .appleMusic,
            artworkURL: nil,
            isLiked: isLiked,
            shuffleEnabled: shuffle,
            repeatMode: repeatMode,
            volume: volumePct / 100.0,
            capturedAt: Date()
        )
        let queue = fetchAppleMusicQueueCached(trackID: track.id)
        return MusicPollResult(track: track, artworkData: artworkData, queue: queue)
    }

    private func fetchAppleMusicQueueCached(trackID: String) -> [MusicQueueItem] {
        let now = Date()
        lock.lock()
        if cachedAppleMusicQueueTrackID == trackID,
           now.timeIntervalSince(cachedAppleMusicQueueAt) < 12.0 {
            let cached = cachedAppleMusicQueue
            lock.unlock()
            return cached
        }
        lock.unlock()

        let script = """
        tell application "Music"
            try
                set pl to current playlist
                set curIdx to index of current track
                set totalCount to count of tracks of pl
                set outLines to {}
                set maxIdx to curIdx + 15
                if maxIdx > totalCount then set maxIdx to totalCount
                if curIdx < maxIdx then
                    repeat with i from (curIdx + 1) to maxIdx
                        set t to track i of pl
                        set pid to persistent ID of t
                        set tn to name of t
                        set ta to ""
                        try
                            set ta to artist of t
                        end try
                        set tal to ""
                        try
                            set tal to album of t
                        end try
                        set td to 0
                        try
                            set td to duration of t
                        end try
                        set end of outLines to pid & tab & tn & tab & ta & tab & tal & tab & td
                    end repeat
                end if
                set AppleScript's text item delimiters to linefeed
                return outLines as text
            on error
                return ""
            end try
        end tell
        """
        var items: [MusicQueueItem] = []
        if let output = executeAppleScript(script)?.stringValue, !output.isEmpty {
            for (offset, line) in output.components(separatedBy: .newlines).enumerated() {
                let parts = line.components(separatedBy: "\t")
                guard parts.count >= 5 else { continue }
                let pid = parts[0].trimmingCharacters(in: .whitespacesAndNewlines)
                let tTitle = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
                guard !tTitle.isEmpty else { continue }
                items.append(MusicQueueItem(
                    id: pid.isEmpty ? "am-q-\(offset)-\(tTitle)" : "am-q-\(pid)",
                    title: tTitle,
                    artist: parts[2],
                    album: parts[3],
                    duration: Double(parts[4]) ?? 0,
                    sourceApp: .appleMusic,
                    artworkURL: nil,
                    persistentID: pid.isEmpty ? nil : pid
                ))
            }
        }

        lock.lock()
        cachedAppleMusicQueueTrackID = trackID
        cachedAppleMusicQueueAt = now
        cachedAppleMusicQueue = items
        lock.unlock()
        return items
    }

    // MARK: - Spotify (NSAppleScript list descriptor, inspired by boring.notch)

    private func pollSpotify() -> MusicPollResult? {
        let script = """
        tell application "Spotify"
            try
                if player state is stopped then
                    return {false, "", "", "", 0, 0, false, false, 50, ""}
                end if
                set isPlayingFlag to (player state is playing)
                set trackName to name of current track
                set trackArtist to ""
                try
                    set trackArtist to artist of current track
                end try
                set trackAlbum to ""
                try
                    set trackAlbum to album of current track
                end try
                set trackPos to 0
                try
                    set trackPos to player position
                end try
                set trackDur to 0
                try
                    set trackDur to duration of current track
                end try
                set shufState to false
                try
                    set shufState to shuffling
                end try
                set repState to false
                try
                    set repState to repeating
                end try
                set volVal to sound volume
                set artURL to ""
                try
                    set artURL to artwork url of current track
                end try
                return {isPlayingFlag, trackName, trackArtist, trackAlbum, trackPos, trackDur, shufState, repState, volVal, artURL}
            on error
                return {false, "", "", "", 0, 0, false, false, 50, ""}
            end try
        end tell
        """
        guard let descriptor = executeAppleScript(script), descriptor.numberOfItems >= 10 else {
            return nil
        }
        let title = descriptor.atIndex(2)?.stringValue ?? ""
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        let isPlaying = descriptor.atIndex(1)?.booleanValue ?? false
        let artist = descriptor.atIndex(3)?.stringValue ?? ""
        let album = descriptor.atIndex(4)?.stringValue ?? ""
        let elapsed = descriptor.atIndex(5)?.doubleValue ?? 0
        let rawDuration = descriptor.atIndex(6)?.doubleValue ?? 0
        let durationSeconds = rawDuration > 10_000 ? (rawDuration / 1000.0) : rawDuration
        let shuffle = descriptor.atIndex(7)?.booleanValue ?? false
        let repeating = descriptor.atIndex(8)?.booleanValue ?? false
        let volumePct = Double(descriptor.atIndex(9)?.int32Value ?? 70)
        let artURL = descriptor.atIndex(10)?.stringValue ?? ""

        let track = TrackSnapshot(
            title: title,
            artist: artist,
            album: album,
            duration: durationSeconds,
            elapsed: elapsed,
            playbackState: isPlaying ? .playing : .paused,
            sourceApp: .spotify,
            artworkURL: artURL.isEmpty ? nil : artURL,
            isLiked: false,
            shuffleEnabled: shuffle,
            repeatMode: repeating ? .all : .off,
            volume: volumePct / 100.0,
            capturedAt: Date()
        )
        return MusicPollResult(track: track, artworkData: nil)
    }

    // MARK: - Browser YouTube / YouTube Music Fallback

    private func pollBrowserMedia(running: Set<String>) -> MusicPollResult? {
        let chromiumBrowsers: [(bundleID: String, appName: String)] = [
            ("com.google.Chrome", "Google Chrome"),
            ("company.thebrowser.Browser", "Arc"),
            ("com.brave.Browser", "Brave Browser")
        ]
        for browser in chromiumBrowsers where running.contains(browser.bundleID) {
            let script = """
            tell application "\(browser.appName)"
                try
                    if (count of windows) > 0 then
                        set t to title of active tab of front window
                        set u to URL of active tab of front window
                        return {t, u}
                    end if
                end try
                return {"", ""}
            end tell
            """
            if let desc = executeAppleScript(script), desc.numberOfItems >= 2 {
                let title = desc.atIndex(1)?.stringValue ?? ""
                let url = (desc.atIndex(2)?.stringValue ?? "").lowercased()
                if !title.isEmpty && (url.contains("music.youtube.com") || url.contains("youtube.com/watch")) {
                    let cleanTitle = title
                        .replacingOccurrences(of: " - YouTube Music", with: "")
                        .replacingOccurrences(of: " - YouTube", with: "")
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    let source: MusicSourceApp = url.contains("music.youtube.com") ? .youtubeMusic : .youtube
                    let track = TrackSnapshot(
                        title: cleanTitle,
                        artist: source.displayName,
                        album: browser.appName,
                        duration: 0,
                        elapsed: 0,
                        playbackState: .playing,
                        sourceApp: source,
                        capturedAt: Date()
                    )
                    return MusicPollResult(track: track)
                }
            }
        }
        return nil
    }

    // MARK: - Universal MediaRemote Now Playing Fallback

    private func pollMediaRemote() -> MusicPollResult? {
        guard let mrGetNowPlayingInfo else { return nil }
        let sema = DispatchSemaphore(value: 0)
        let box = MediaRemoteSnapshotBox()

        mrGetNowPlayingInfo(.global(qos: .userInitiated)) { dict in
            if let info = dict as? [String: Any] {
                box.info = info
            }
            sema.signal()
        }
        guard sema.wait(timeout: .now() + 0.35) == .success, let info = box.info else {
            return nil
        }

        let title = (info["kMRMediaRemoteNowPlayingInfoTitle"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }

        let artist = (info["kMRMediaRemoteNowPlayingInfoArtist"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let album = (info["kMRMediaRemoteNowPlayingInfoAlbum"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let duration = (info["kMRMediaRemoteNowPlayingInfoDuration"] as? NSNumber)?.doubleValue ?? 0
        let rawElapsed = (info["kMRMediaRemoteNowPlayingInfoElapsedTime"] as? NSNumber)?.doubleValue ?? 0
        let rate = (info["kMRMediaRemoteNowPlayingInfoPlaybackRate"] as? NSNumber)?.doubleValue ?? 0
        let timestamp = info["kMRMediaRemoteNowPlayingInfoTimestamp"] as? Date
        let artworkData = info["kMRMediaRemoteNowPlayingInfoArtworkData"] as? Data

        var isPlaying = rate > 0.01
        if let mrGetIsPlaying {
            let playSema = DispatchSemaphore(value: 0)
            mrGetIsPlaying(.global(qos: .userInitiated)) { playing in
                box.isPlaying = playing
                playSema.signal()
            }
            if playSema.wait(timeout: .now() + 0.15) == .success, let playing = box.isPlaying {
                isPlaying = playing
            }
        }

        var elapsed = rawElapsed
        if isPlaying, let timestamp {
            let delta = Date().timeIntervalSince(timestamp)
            if delta > 0 && delta < 3600 {
                elapsed += delta * max(rate, 1.0)
            }
        }
        if duration > 0 {
            elapsed = min(max(elapsed, 0), duration)
        } else {
            elapsed = max(elapsed, 0)
        }

        var clientBundleID = ""
        if let mrGetNowPlayingClient, let mrClientBundleID {
            let clientSema = DispatchSemaphore(value: 0)
            mrGetNowPlayingClient(.global(qos: .userInitiated)) { client in
                if let client {
                    box.bundleID = mrClientBundleID(client) as String?
                }
                clientSema.signal()
            }
            if clientSema.wait(timeout: .now() + 0.15) == .success {
                clientBundleID = box.bundleID ?? ""
            }
        }

        let sourceApp = Self.sourceApp(forBundleID: clientBundleID)
        let track = TrackSnapshot(
            title: title,
            artist: artist,
            album: album,
            duration: duration,
            elapsed: elapsed,
            playbackState: isPlaying ? .playing : .paused,
            sourceApp: sourceApp,
            capturedAt: Date()
        )
        return MusicPollResult(track: track, artworkData: artworkData)
    }

    private static func sourceApp(forBundleID bundleID: String) -> MusicSourceApp {
        let lower = bundleID.lowercased()
        if lower == "com.apple.music" { return .appleMusic }
        if lower == "com.spotify.client" { return .spotify }
        if lower.contains("cider") { return .cider }
        if lower.contains("safari") || lower.contains("chrome") || lower.contains("arc") || lower.contains("brave") || lower.contains("firefox") || lower.contains("edge") {
            return .browser
        }
        return .other
    }

    private func fetchMediaRemotePlaybackQueueCached(
        trackID: String,
        sourceApp: MusicSourceApp
    ) -> (upNext: [MusicQueueItem], history: [MusicQueueItem]) {
        guard let mrQueueRequestCreate,
              let mrQueueRequestSetIncludeMetadata,
              let mrRequestPlaybackQueue else {
            return ([], [])
        }
        let now = Date()
        lock.lock()
        if cachedMRQueueTrackID == trackID, now.timeIntervalSince(cachedMRQueueAt) < 8.0 {
            let q = cachedMRQueue
            let h = cachedMRHistory
            lock.unlock()
            return (q, h)
        }
        lock.unlock()

        guard let req = mrQueueRequestCreate(-12, 32) else {
            return ([], [])
        }
        mrQueueRequestSetIncludeMetadata(req, true)

        let sema = DispatchSemaphore(value: 0)
        final class QueueBox: @unchecked Sendable {
            var upNext: [MusicQueueItem] = []
            var history: [MusicQueueItem] = []
        }
        let box = QueueBox()
        mrRequestPlaybackQueue(req, nil, .global(qos: .userInitiated)) { queueObj, _ in
            defer { sema.signal() }
            guard let queue = queueObj as? NSObject,
                  queue.responds(to: NSSelectorFromString("contentItems")),
                  let rawItems = queue.value(forKey: "contentItems") as? [NSObject],
                  rawItems.count > 1 else {
                return
            }
            let baseLocation = (queue.responds(to: NSSelectorFromString("location"))
                ? (queue.value(forKey: "location") as? NSNumber)?.intValue
                : nil) ?? 0
            var parsedUpNext: [MusicQueueItem] = []
            var parsedHistory: [MusicQueueItem] = []
            for (idx, item) in rawItems.enumerated() {
                let offset = baseLocation + idx
                if offset == 0 { continue }
                guard item.responds(to: NSSelectorFromString("metadata")),
                      let md = item.value(forKey: "metadata") as? NSObject else {
                    continue
                }
                let title = ((md.responds(to: NSSelectorFromString("title")) ? md.value(forKey: "title") as? String : nil) ?? "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                guard !title.isEmpty else { continue }
                let artist = ((md.responds(to: NSSelectorFromString("trackArtistName")) ? md.value(forKey: "trackArtistName") as? String : nil) ?? "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let album = ((md.responds(to: NSSelectorFromString("albumName")) ? md.value(forKey: "albumName") as? String : nil) ?? "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let duration = (md.responds(to: NSSelectorFromString("duration")) ? (md.value(forKey: "duration") as? NSNumber)?.doubleValue : nil) ?? 0
                let artworkURL = md.responds(to: NSSelectorFromString("artworkURL")) ? (md.value(forKey: "artworkURL") as? String) : nil
                let identifier = item.responds(to: NSSelectorFromString("identifier")) ? (item.value(forKey: "identifier") as? String) : nil
                let pid = identifier.flatMap { $0.isEmpty ? nil : "mr:\($0)" }
                let qItem = MusicQueueItem(
                    id: identifier ?? "mr-\(offset)-\(title)-\(artist)",
                    title: title,
                    artist: artist,
                    album: album,
                    duration: duration,
                    sourceApp: sourceApp,
                    artworkURL: (artworkURL?.isEmpty == false) ? artworkURL : nil,
                    persistentID: pid
                )
                if offset > 0 {
                    parsedUpNext.append(qItem)
                } else {
                    parsedHistory.append(qItem)
                }
            }
            box.upNext = parsedUpNext
            box.history = parsedHistory.reversed()
        }
        _ = sema.wait(timeout: .now() + 0.45)

        lock.lock()
        cachedMRQueueTrackID = trackID
        cachedMRQueueAt = now
        cachedMRQueue = box.upNext
        cachedMRHistory = box.history
        lock.unlock()
        return (box.upNext, box.history)
    }

    private final class MediaRemoteSnapshotBox: @unchecked Sendable {
        var info: [String: Any]?
        var isPlaying: Bool?
        var bundleID: String?
    }

    // MARK: - Helpers

    private func openApp(_ source: MusicSourceApp) {
        if let bundleID = source.bundleIdentifier,
           let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        } else if source == .youtubeMusic, let url = URL(string: "https://music.youtube.com") {
            NSWorkspace.shared.open(url)
        } else if source == .youtube, let url = URL(string: "https://www.youtube.com") {
            NSWorkspace.shared.open(url)
        }
    }

    private func postHIDMediaKey(_ keyCode: Int32) {
        func send(down: Bool) {
            let flags = NSEvent.ModifierFlags(rawValue: down ? 0xa00 : 0xb00)
            let data1 = Int((keyCode << 16) | (down ? 0xa00 : 0xb00))
            guard let event = NSEvent.otherEvent(
                with: .systemDefined,
                location: .zero,
                modifierFlags: flags,
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                subtype: 8,
                data1: data1,
                data2: -1
            )?.cgEvent else {
                return
            }
            event.post(tap: .cghidEventTap)
        }
        send(down: true)
        send(down: false)
    }

    private func executeAppleScript(_ source: String) -> NSAppleEventDescriptor? {
        guard let script = NSAppleScript(source: source) else { return nil }
        var errorInfo: NSDictionary?
        let result = script.executeAndReturnError(&errorInfo)
        if errorInfo != nil {
            return nil
        }
        return result
    }

    public static func escapeAppleScriptString(_ input: String) -> String {
        input
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
    }
}
