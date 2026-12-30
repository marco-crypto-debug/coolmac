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
    case enqueueItem(MusicQueueItem)
    case removeQueueItem(MusicQueueItem)
    case moveQueueItem(from: Int, to: Int)
    case openSourceApp(MusicSourceApp)
}

public struct SpotifyCLITrackMetadata: Sendable, Equatable {
    public let uri: String
    public let title: String
    public let artist: String
    public let album: String
    public let artworkURL: String?
    public let duration: TimeInterval

    public init(
        uri: String,
        title: String,
        artist: String,
        album: String,
        artworkURL: String?,
        duration: TimeInterval
    ) {
        self.uri = uri
        self.title = title
        self.artist = artist
        self.album = album
        self.artworkURL = artworkURL
        self.duration = duration
    }
}

public protocol MusicPlayerBackend: AnyObject, Sendable {
    func pollNowPlaying() -> MusicPollResult
    func sendCommand(_ command: MusicControlCommand, activeSource: MusicSourceApp)
    func searchTracks(query: String, preferredProvider: MusicSearchProvider) -> [MusicSearchResult]
    func playSearchResult(_ result: MusicSearchResult)
    func startObservingChanges(_ onChange: @escaping @Sendable () -> Void)
    func stopObservingChanges()
    func requestFullSourceScan()
}

public extension MusicPlayerBackend {
    func startObservingChanges(_ onChange: @escaping @Sendable () -> Void) {}
    func stopObservingChanges() {}
    func requestFullSourceScan() {}
}

public final class MacOSMusicPlayerBackend: MusicPlayerBackend, @unchecked Sendable {
    private let lock = NSLock()
    private var distributedObservers: [NSObjectProtocol] = []
    private var compiledAppleScriptCache: [String: NSAppleScript] = [:]
    private var lastFullSourceScanTimestamp: CFAbsoluteTime = 0
    private var lastCachedSources: [MusicSourceStatus] = []
    private var lastActiveNativeSource: MusicSourceApp? = nil
    private var cachedAppleMusicQueueTrackID: String? = nil
    private var cachedAppleMusicQueueAt: Date = .distantPast
    private var cachedAppleMusicQueue: [MusicQueueItem] = []
    private var cachedMRQueueTrackID: String? = nil
    private var cachedMRQueueAt: Date = .distantPast
    private var cachedMRQueue: [MusicQueueItem] = []
    private var cachedMRHistory: [MusicQueueItem] = []
    private var cachedSpotifyQueueTrackID: String? = nil
    private var cachedSpotifyQueueAt: Date = .distantPast
    private var cachedSpotifyQueue: [MusicQueueItem] = []
    private var cachedSpotifyHistoryTrackID: String? = nil
    private var cachedSpotifyHistoryAt: Date = .distantPast
    private var cachedSpotifyHistory: [MusicQueueItem] = []
    private var spotifyTrackMetadataCache: [String: SpotifyCLITrackMetadata] = [:]
    private var pendingAppleMusicRepeatMode: RepeatMode? = nil

    private static let spotifyCLIPath = "/Applications/Spotify.app/Contents/MacOS/spotify_cli"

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

    public func requestFullSourceScan() {
        lock.lock()
        lastFullSourceScanTimestamp = 0
        lock.unlock()
    }

    // MARK: - Polling

    public func pollNowPlaying() -> MusicPollResult {
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        let now = CFAbsoluteTimeGetCurrent()

        lock.lock()
        let preferredActive = lastActiveNativeSource
        let needsFullScan = (now - lastFullSourceScanTimestamp) >= 20.0 || lastCachedSources.isEmpty
        let cachedSources = lastCachedSources
        lock.unlock()

        var spotifyResult: MusicPollResult?
        var appleMusicResult: MusicPollResult?
        var browserResult: MusicPollResult?
        var mediaRemoteResult: MusicPollResult?
        var didShortCircuit = false

        if !needsFullScan, preferredActive == .spotify, running.contains("com.spotify.client") {
            spotifyResult = pollSpotify()
            if spotifyResult?.track.playbackState == .playing {
                didShortCircuit = true
            }
        } else if !needsFullScan, preferredActive == .appleMusic, running.contains("com.apple.Music") {
            appleMusicResult = pollAppleMusic()
            if appleMusicResult?.track.playbackState == .playing {
                didShortCircuit = true
            }
        }

        if !didShortCircuit {
            if spotifyResult == nil && running.contains("com.spotify.client") {
                spotifyResult = pollSpotify()
            }
            if appleMusicResult == nil && running.contains("com.apple.Music") {
                appleMusicResult = pollAppleMusic()
            }
            browserResult = pollBrowserMedia(running: running)
            mediaRemoteResult = pollMediaRemote()
            let resolvedBrowserAndMR = Self.resolveBrowserAndMediaRemote(
                browserResult: browserResult,
                mediaRemoteResult: mediaRemoteResult
            )
            browserResult = resolvedBrowserAndMR.browser
            mediaRemoteResult = resolvedBrowserAndMR.mediaRemote
        }

        var sources: [MusicSourceStatus] = []
        if didShortCircuit {
            sources = cachedSources
            if let sr = spotifyResult, sr.track.hasTrack {
                let updated = MusicSourceStatus(
                    sourceApp: .spotify,
                    title: sr.track.title,
                    artist: sr.track.artist,
                    isPlaying: sr.track.playbackState == .playing,
                    artworkURL: sr.track.artworkURL
                )
                if let idx = sources.firstIndex(where: { $0.sourceApp == .spotify }) {
                    sources[idx] = updated
                } else {
                    sources.insert(updated, at: 0)
                }
            } else if let am = appleMusicResult, am.track.hasTrack {
                let updated = MusicSourceStatus(
                    sourceApp: .appleMusic,
                    title: am.track.title,
                    artist: am.track.artist,
                    isPlaying: am.track.playbackState == .playing,
                    artworkURL: am.track.artworkURL
                )
                if let idx = sources.firstIndex(where: { $0.sourceApp == .appleMusic }) {
                    sources[idx] = updated
                } else {
                    sources.insert(updated, at: 0)
                }
            }
        } else {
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

        let primary = Self.selectPrimaryResult(
            spotify: spotifyResult,
            appleMusic: appleMusicResult,
            mediaRemote: mediaRemoteResult,
            browser: browserResult
        )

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

        lock.lock()
        lastCachedSources = sources
        if !didShortCircuit {
            lastFullSourceScanTimestamp = now
        }
        if resolvedTrack.playbackState == .playing, (resolvedTrack.sourceApp == .spotify || resolvedTrack.sourceApp == .appleMusic) {
            lastActiveNativeSource = resolvedTrack.sourceApp
        } else if resolvedTrack.playbackState != .playing {
            lastActiveNativeSource = nil
        }
        lock.unlock()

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
                invalidateSpotifyQueueCache()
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
                invalidateSpotifyQueueCache()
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
        case .enqueueItem(let item):
            enqueueItem(item, activeSource: activeSource)
        case .removeQueueItem(let item):
            removeQueueItem(item, activeSource: activeSource)
        case .moveQueueItem(let fromIndex, let toIndex):
            moveQueueItem(from: fromIndex, to: toIndex, activeSource: activeSource)
        }
    }

    // MARK: - Queue Actions

    private func invalidateSpotifyQueueCache() {
        lock.lock()
        cachedSpotifyQueueAt = .distantPast
        cachedSpotifyQueueTrackID = nil
        lock.unlock()
    }

    private func enqueueItem(_ item: MusicQueueItem, activeSource: MusicSourceApp) {
        let source = item.sourceApp == .other ? activeSource : item.sourceApp
        guard source == .spotify else { return }
        var targetURI: String?
        if let pid = item.persistentID, !pid.isEmpty {
            if pid.hasPrefix("spotify:track:") {
                targetURI = pid
            } else if pid.count == 22, !pid.contains(":") {
                targetURI = "spotify:track:\(pid)"
            }
        }
        if targetURI == nil {
            let query = [item.title, item.artist]
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .joined(separator: " ")
            if !query.isEmpty,
               let first = searchSpotifyTracksCLI(query: query, limit: 1).first,
               let uri = first.persistentID {
                targetURI = uri
            }
        }
        guard let uri = targetURI else { return }
        _ = runSpotifyCLI(["queue", "add", uri])
        invalidateSpotifyQueueCache()
    }

    private func moveQueueItem(from fromIndex: Int, to toIndex: Int, activeSource: MusicSourceApp) {
        guard fromIndex >= 0, toIndex >= 0, fromIndex != toIndex else { return }
        guard activeSource == .spotify else { return }
        _ = runSpotifyCLI(["queue", "move", String(fromIndex), String(toIndex)])
        invalidateSpotifyQueueCache()
    }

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
            if let pid = item.persistentID,
               !pid.isEmpty,
               pid.hasPrefix("spotify:") || pid.count == 22 {
                let uri = pid.hasPrefix("spotify:") ? pid : "spotify:track:\(pid)"
                if runSpotifyCLI(["play", uri]) == nil {
                    _ = executeAppleScript("tell application \"Spotify\" to play track \"\(Self.escapeAppleScriptString(uri))\"")
                }
                invalidateSpotifyQueueCache()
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
        if source == .spotify {
            removeSpotifyQueueItem(item)
            return
        }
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

    public func searchTracks(query: String, preferredProvider: MusicSearchProvider) -> [MusicSearchResult] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let escaped = Self.escapeAppleScriptString(trimmed)
        var results: [MusicSearchResult] = []
        var seenKeys = Set<String>()

        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        if preferredProvider == .spotify {
            for item in searchSpotifyTracksCLI(query: trimmed, limit: 10) {
                let key = "\(item.title.lowercased())|\(item.artist.lowercased())"
                if seenKeys.insert(key).inserted {
                    results.append(item)
                }
            }
        }
        if preferredProvider == .appleMusic, running.contains("com.apple.Music") {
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

        let preferredSource = preferredProvider.sourceApp
        for item in Self.fetchITunesSearchResults(query: trimmed, limit: 12, preferredSource: preferredSource) {
            let key = "\(item.title.lowercased())|\(item.artist.lowercased())"
            if seenKeys.insert(key).inserted {
                results.append(item)
            }
        }

        if results.isEmpty {
            let subtitle: String
            switch preferredProvider {
            case .appleMusic:
                subtitle = L("Search in Apple Music", "在 Apple Music 搜尋")
            case .spotify:
                subtitle = L("Search in Spotify", "在 Spotify 搜尋")
            case .youtubeMusic:
                subtitle = L("Search in YouTube Music", "在 YouTube Music 搜尋")
            }
            results.append(MusicSearchResult(
                id: "search-\(preferredProvider.rawValue)-\(trimmed.lowercased())",
                title: trimmed,
                artist: subtitle,
                album: preferredProvider.title,
                duration: 0,
                sourceApp: preferredSource,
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

    private func searchSpotifyTracksCLI(query: String, limit: Int) -> [MusicSearchResult] {
        guard let data = runSpotifyCLI(["search", query, "--type", "track", "--limit", String(max(1, limit)), "--format", "json"], timeout: 4.5),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tracks = json["tracks"] as? [[String: Any]] else {
            return []
        }
        var out: [MusicSearchResult] = []
        out.reserveCapacity(tracks.count)
        for entry in tracks {
            guard let title = entry["name"] as? String, !title.isEmpty,
                  let uri = entry["uri"] as? String, !uri.isEmpty else {
                continue
            }
            let artists = (entry["artists"] as? [String])?.joined(separator: ", ") ?? ""
            var artURL: String? = nil
            if let rawImg = entry["image"] as? String, !rawImg.isEmpty {
                if rawImg.hasPrefix("spotify:image:") {
                    artURL = "https://i.scdn.co/image/" + rawImg.dropFirst("spotify:image:".count)
                } else if rawImg.hasPrefix("http") {
                    artURL = rawImg
                }
            }
            out.append(MusicSearchResult(
                id: "sp-search-\(uri)",
                title: title,
                artist: artists,
                album: "",
                duration: 0,
                sourceApp: .spotify,
                persistentID: uri,
                artworkURL: artURL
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
        if result.sourceApp == .spotify, let pid = result.persistentID, !pid.isEmpty,
           pid.hasPrefix("spotify:") || pid.count == 22 {
            let uri = pid.hasPrefix("spotify:") ? pid : "spotify:track:\(pid)"
            if runSpotifyCLI(["play", uri]) == nil {
                _ = executeAppleScript("tell application \"Spotify\" to play track \"\(Self.escapeAppleScriptString(uri))\"")
            }
            invalidateSpotifyQueueCache()
            return
        }
        let isPlaceholderArtist = result.artist == L("Search in Apple Music", "在 Apple Music 搜尋")
            || result.artist == L("Search in Spotify", "在 Spotify 搜尋")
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
        let queue = fetchSpotifyQueueCached(trackID: track.id)
        let history = fetchSpotifyHistoryCached(trackID: track.id)
        return MusicPollResult(track: track, artworkData: nil, queue: queue, history: history)
    }

    // MARK: - Spotify Local CLI Queue & History

    private func runSpotifyCLI(_ arguments: [String], timeout: TimeInterval = 4.0) -> Data? {
        guard FileManager.default.isExecutableFile(atPath: Self.spotifyCLIPath) else {
            return nil
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: Self.spotifyCLIPath)
        process.arguments = arguments
        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        let sema = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in
            sema.signal()
        }

        do {
            try process.run()
        } catch {
            return nil
        }

        final class DataBox: @unchecked Sendable {
            var data = Data()
        }
        let box = DataBox()
        let readGroup = DispatchGroup()
        readGroup.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            box.data = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
            readGroup.leave()
        }
        DispatchQueue.global(qos: .userInitiated).async {
            _ = stderrPipe.fileHandleForReading.readDataToEndOfFile()
        }

        if sema.wait(timeout: .now() + timeout) == .timedOut {
            process.terminate()
            return nil
        }
        _ = readGroup.wait(timeout: .now() + 0.5)
        guard process.terminationStatus == 0 else {
            return nil
        }
        return box.data
    }

    private func removeSpotifyQueueItem(_ item: MusicQueueItem) {
        guard let data = runSpotifyCLI(["queue", "list", "--format", "json"]),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let nextTracks = json["next_tracks"] as? [[String: Any]] else {
            return
        }
        let targetUID = item.id.hasPrefix("sp:") ? String(item.id.dropFirst(3)) : nil
        let targetURI = item.persistentID
        var matchedIndex: Int?
        if let targetUID, !targetUID.isEmpty {
            matchedIndex = nextTracks.firstIndex { ($0["uid"] as? String) == targetUID }
        }
        if matchedIndex == nil, let targetURI, !targetURI.isEmpty {
            matchedIndex = nextTracks.firstIndex { ($0["uri"] as? String) == targetURI }
        }
        if matchedIndex == nil {
            matchedIndex = nextTracks.firstIndex {
                let name = ($0["name"] as? String) ?? ""
                let artist = ($0["artist"] as? String) ?? ""
                return name == item.title && (item.artist.isEmpty || artist == item.artist)
            }
        }
        guard let index = matchedIndex else { return }
        _ = runSpotifyCLI(["queue", "remove", String(index)])
        invalidateSpotifyQueueCache()
    }

    private func resolveSpotifyMetadata(uris: [String]) -> [String: SpotifyCLITrackMetadata] {
        let uniqueURIs = Array(NSOrderedSet(array: uris.filter { $0.hasPrefix("spotify:track:") })) as? [String] ?? []
        guard !uniqueURIs.isEmpty else { return [:] }

        lock.lock()
        var resolved: [String: SpotifyCLITrackMetadata] = [:]
        var missing: [String] = []
        for uri in uniqueURIs {
            if let cached = spotifyTrackMetadataCache[uri] {
                resolved[uri] = cached
            } else {
                missing.append(uri)
            }
        }
        lock.unlock()

        if !missing.isEmpty {
            let batch = Array(missing.prefix(20))
            var args = ["lookup"]
            args.append(contentsOf: batch)
            args.append(contentsOf: ["--fields", "duration", "--format", "json"])
            if let data = runSpotifyCLI(args, timeout: 4.5) {
                let parsed = Self.parseSpotifyCLILookupJSON(data)
                lock.lock()
                for (uri, meta) in parsed {
                    spotifyTrackMetadataCache[uri] = meta
                    resolved[uri] = meta
                }
                if spotifyTrackMetadataCache.count > 240 {
                    spotifyTrackMetadataCache.removeAll()
                    for (uri, meta) in parsed {
                        spotifyTrackMetadataCache[uri] = meta
                    }
                }
                lock.unlock()
            }
        }
        return resolved
    }

    private func fetchSpotifyQueueCached(trackID: String) -> [MusicQueueItem] {
        let now = Date()
        lock.lock()
        if cachedSpotifyQueueTrackID == trackID,
           now.timeIntervalSince(cachedSpotifyQueueAt) < 6.0 {
            let cached = cachedSpotifyQueue
            lock.unlock()
            return cached
        }
        lock.unlock()

        guard let data = runSpotifyCLI(["queue", "list", "--format", "json"]) else {
            lock.lock()
            let fallback = cachedSpotifyQueueTrackID == trackID ? cachedSpotifyQueue : []
            lock.unlock()
            return fallback
        }

        let uris = Self.extractSpotifyQueueURIs(from: data, limit: 20)
        let metadata = resolveSpotifyMetadata(uris: uris)
        let items = Self.parseSpotifyCLIQueueJSON(data, metadata: metadata, limit: 20)

        lock.lock()
        cachedSpotifyQueueTrackID = trackID
        cachedSpotifyQueueAt = now
        cachedSpotifyQueue = items
        lock.unlock()
        return items
    }

    private func fetchSpotifyHistoryCached(trackID: String) -> [MusicQueueItem] {
        let now = Date()
        lock.lock()
        if cachedSpotifyHistoryTrackID == trackID,
           now.timeIntervalSince(cachedSpotifyHistoryAt) < 30.0 {
            let cached = cachedSpotifyHistory
            lock.unlock()
            return cached
        }
        lock.unlock()

        guard let data = runSpotifyCLI(["history", "recent", "--limit", "15", "--format", "json"]) else {
            lock.lock()
            let fallback = cachedSpotifyHistory
            lock.unlock()
            return fallback
        }

        let uris = Self.parseSpotifyCLIHistoryURIs(data, limit: 15)
        let metadata = resolveSpotifyMetadata(uris: uris)
        var items: [MusicQueueItem] = []
        var seen = Set<String>()
        for uri in uris {
            guard seen.insert(uri).inserted, let meta = metadata[uri], !meta.title.isEmpty else { continue }
            items.append(MusicQueueItem(
                id: "sp-hist:\(uri)",
                title: meta.title,
                artist: meta.artist,
                album: meta.album,
                duration: meta.duration,
                sourceApp: .spotify,
                artworkURL: meta.artworkURL,
                persistentID: uri
            ))
        }

        lock.lock()
        cachedSpotifyHistoryTrackID = trackID
        cachedSpotifyHistoryAt = now
        cachedSpotifyHistory = items
        lock.unlock()
        return items
    }

    public static func extractSpotifyQueueURIs(from data: Data, limit: Int = 20) -> [String] {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let nextTracks = json["next_tracks"] as? [[String: Any]] else {
            return []
        }
        var uris: [String] = []
        for entry in nextTracks.prefix(limit) {
            if let uri = entry["uri"] as? String, !uri.isEmpty {
                uris.append(uri)
            }
        }
        return uris
    }

    public static func parseSpotifyCLIQueueJSON(
        _ data: Data,
        metadata: [String: SpotifyCLITrackMetadata] = [:],
        limit: Int = 20
    ) -> [MusicQueueItem] {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let nextTracks = json["next_tracks"] as? [[String: Any]] else {
            return []
        }
        var items: [MusicQueueItem] = []
        items.reserveCapacity(min(nextTracks.count, limit))
        for (index, entry) in nextTracks.prefix(limit).enumerated() {
            let uri = (entry["uri"] as? String) ?? ""
            let uid = (entry["uid"] as? String) ?? ""
            let rawTitle = ((entry["name"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let rawArtist = ((entry["artist"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let meta = metadata[uri]
            let title = rawTitle.isEmpty ? (meta?.title ?? "") : rawTitle
            guard !title.isEmpty else { continue }
            let artist = rawArtist.isEmpty ? (meta?.artist ?? "") : rawArtist
            let album = meta?.album ?? ""
            let duration = meta?.duration ?? 0
            let itemID = uid.isEmpty ? "sp:\(uri):\(index)" : "sp:\(uid)"
            items.append(MusicQueueItem(
                id: itemID,
                title: title,
                artist: artist,
                album: album,
                duration: duration,
                sourceApp: .spotify,
                artworkURL: meta?.artworkURL,
                persistentID: uri.isEmpty ? nil : uri
            ))
        }
        return items
    }

    public static func parseSpotifyCLILookupJSON(_ data: Data) -> [String: SpotifyCLITrackMetadata] {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let entities = json["entities"] as? [[String: Any]] else {
            return [:]
        }
        var result: [String: SpotifyCLITrackMetadata] = [:]
        for entity in entities {
            guard let uri = entity["uri"] as? String, !uri.isEmpty else { continue }
            let title = ((entity["name"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let contributors = (entity["contributors"] as? [[String: Any]]) ?? []
            let artistNames = contributors.compactMap { ($0["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            let artist = artistNames.joined(separator: ", ")
            let album = ((entity["parent"] as? [String: Any])?["name"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let imageURL = (entity["image_url"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            var durationSeconds: TimeInterval = 0
            if let metadataList = entity["metadata"] as? [[String: Any]] {
                for field in metadataList where (field["field"] as? String) == "duration" {
                    if let valStr = field["value"] as? String, let ms = Double(valStr) {
                        durationSeconds = ms > 10_000 ? (ms / 1000.0) : ms
                    } else if let ms = field["value"] as? Double {
                        durationSeconds = ms > 10_000 ? (ms / 1000.0) : ms
                    }
                }
            }
            result[uri] = SpotifyCLITrackMetadata(
                uri: uri,
                title: title,
                artist: artist,
                album: album,
                artworkURL: (imageURL?.isEmpty == false) ? imageURL : nil,
                duration: durationSeconds
            )
        }
        return result
    }

    public static func parseSpotifyCLIHistoryURIs(_ data: Data, limit: Int = 15) -> [String] {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let items = json["items"] as? [[String: Any]] else {
            return []
        }
        var uris: [String] = []
        for entry in items {
            if let uri = entry["uri"] as? String, uri.hasPrefix("spotify:track:") {
                uris.append(uri)
                if uris.count >= limit { break }
            }
        }
        return uris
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
                    let cleanTitle = Self.cleanBrowserYouTubeTitle(title)
                    let source: MusicSourceApp = url.contains("music.youtube.com") ? .youtubeMusic : .youtube
                    let track = TrackSnapshot(
                        title: cleanTitle,
                        artist: source.displayName,
                        album: browser.appName,
                        duration: 0,
                        elapsed: 0,
                        playbackState: .paused,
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

    public static func cleanBrowserYouTubeTitle(_ rawTitle: String) -> String {
        var cleaned = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        cleaned = cleaned.replacingOccurrences(
            of: #"^\(\d+\)\s*"#,
            with: "",
            options: .regularExpression
        )
        if cleaned.hasSuffix(" - YouTube Music") {
            cleaned = String(cleaned.dropLast(" - YouTube Music".count))
        } else if cleaned.hasSuffix(" - YouTube") {
            cleaned = String(cleaned.dropLast(" - YouTube".count))
        }
        return cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func sourceApp(forBundleID bundleID: String) -> MusicSourceApp {
        MusicSourceApp.from(bundleIdentifier: bundleID)
    }

    public static func resolveBrowserAndMediaRemote(
        browserResult: MusicPollResult?,
        mediaRemoteResult: MusicPollResult?
    ) -> (browser: MusicPollResult?, mediaRemote: MusicPollResult?) {
        let normalizedBrowser: MusicPollResult? = browserResult.map { br in
            guard br.track.duration == 0,
                  br.track.sourceApp == .youtube || br.track.sourceApp == .youtubeMusic else {
                return br
            }
            let cleanedTitle = cleanBrowserYouTubeTitle(br.track.title)
            if cleanedTitle == br.track.title && br.track.playbackState == .paused {
                return br
            }
            let track = TrackSnapshot(
                title: cleanedTitle,
                artist: br.track.artist,
                album: br.track.album,
                duration: br.track.duration,
                elapsed: br.track.elapsed,
                playbackState: .paused,
                sourceApp: br.track.sourceApp,
                artworkURL: br.track.artworkURL,
                isLiked: br.track.isLiked,
                shuffleEnabled: br.track.shuffleEnabled,
                repeatMode: br.track.repeatMode,
                volume: br.track.volume,
                capturedAt: br.track.capturedAt
            )
            return MusicPollResult(
                track: track,
                artworkData: br.artworkData,
                queue: br.queue,
                history: br.history,
                availableSources: br.availableSources
            )
        }

        guard let br = normalizedBrowser,
              br.track.hasTrack,
              br.track.sourceApp == .youtube || br.track.sourceApp == .youtubeMusic,
              let mr = mediaRemoteResult,
              mr.track.hasTrack else {
            return (normalizedBrowser, mediaRemoteResult)
        }

        let mrSource = mr.track.sourceApp
        let mrEligible = mrSource == .browser || mrSource == .other || mrSource == .youtube || mrSource == .youtubeMusic
        guard mrEligible else {
            return (normalizedBrowser, mediaRemoteResult)
        }

        let mrIsBrowser = mrSource == .browser || mrSource == .youtube || mrSource == .youtubeMusic
        let normalizedBRTitle = cleanBrowserYouTubeTitle(br.track.title).lowercased()
        let normalizedMRTitle = cleanBrowserYouTubeTitle(mr.track.title).lowercased()
        let titlesMatch = !normalizedBRTitle.isEmpty && !normalizedMRTitle.isEmpty && (
            normalizedBRTitle == normalizedMRTitle ||
            normalizedBRTitle.contains(normalizedMRTitle) ||
            normalizedMRTitle.contains(normalizedBRTitle)
        )

        guard mrIsBrowser || titlesMatch else {
            return (normalizedBrowser, mediaRemoteResult)
        }

        let upgradedTrack = TrackSnapshot(
            title: mr.track.title,
            artist: mr.track.artist,
            album: mr.track.album,
            duration: mr.track.duration,
            elapsed: mr.track.elapsed,
            playbackState: mr.track.playbackState,
            sourceApp: br.track.sourceApp,
            artworkURL: mr.track.artworkURL,
            isLiked: mr.track.isLiked,
            shuffleEnabled: mr.track.shuffleEnabled,
            repeatMode: mr.track.repeatMode,
            volume: mr.track.volume,
            capturedAt: mr.track.capturedAt
        )
        let upgradedMR = MusicPollResult(
            track: upgradedTrack,
            artworkData: mr.artworkData,
            queue: mr.queue,
            history: mr.history,
            availableSources: mr.availableSources
        )
        return (nil, upgradedMR)
    }

    public static func selectPrimaryResult(
        spotify: MusicPollResult?,
        appleMusic: MusicPollResult?,
        mediaRemote: MusicPollResult?,
        browser: MusicPollResult?
    ) -> MusicPollResult {
        if let sr = spotify, sr.track.playbackState == .playing {
            return sr
        }
        if let am = appleMusic, am.track.playbackState == .playing {
            return am
        }
        if let mr = mediaRemote, mr.track.playbackState == .playing {
            return mr
        }
        if let br = browser, br.track.playbackState == .playing, br.track.duration > 0 {
            return br
        }
        if let sr = spotify, sr.track.hasTrack {
            return sr
        }
        if let am = appleMusic, am.track.hasTrack {
            return am
        }
        if let mr = mediaRemote, mr.track.hasTrack {
            return mr
        }
        if let br = browser, br.track.hasTrack {
            return br
        }
        return MusicPollResult(track: .empty)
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
        let run: () -> NSAppleEventDescriptor? = { [weak self] in
            guard let self else { return nil }
            let script: NSAppleScript
            if let cached = self.compiledAppleScriptCache[source] {
                script = cached
            } else {
                guard let fresh = NSAppleScript(source: source) else { return nil }
                var compileError: NSDictionary?
                if fresh.compileAndReturnError(&compileError) {
                    if self.compiledAppleScriptCache.count >= 48 {
                        self.compiledAppleScriptCache.removeAll(keepingCapacity: true)
                    }
                    self.compiledAppleScriptCache[source] = fresh
                }
                script = fresh
            }
            var errorInfo: NSDictionary?
            let result = script.executeAndReturnError(&errorInfo)
            if errorInfo != nil {
                self.compiledAppleScriptCache.removeValue(forKey: source)
                return nil
            }
            return result
        }
        if Thread.isMainThread {
            return run()
        }
        return DispatchQueue.main.sync(execute: run)
    }

    public static func escapeAppleScriptString(_ input: String) -> String {
        input
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
    }
}
