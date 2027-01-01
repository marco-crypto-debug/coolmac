import AppKit
import SwiftUI
import XCTest
@testable import MacFanController

private final class MockMusicPlayerBackend: MusicPlayerBackend, @unchecked Sendable {
    private let lock = NSLock()
    var nextPollResult: MusicPollResult = MusicPollResult(track: .empty)
    var recordedCommands: [(MusicControlCommand, MusicSourceApp)] = []
    var searchResultsToReturn: [MusicSearchResult] = []
    var lastSearchProvider: MusicSearchProvider?
    var playedResults: [MusicSearchResult] = []
    var pollCount: Int = 0
    private var changeHandler: (@Sendable () -> Void)?

    func pollNowPlaying() -> MusicPollResult {
        lock.lock()
        defer { lock.unlock() }
        pollCount += 1
        return nextPollResult
    }

    func startObservingChanges(_ onChange: @escaping @Sendable () -> Void) {
        lock.lock()
        changeHandler = onChange
        lock.unlock()
    }

    func stopObservingChanges() {
        lock.lock()
        changeHandler = nil
        lock.unlock()
    }

    func triggerExternalChange() {
        lock.lock()
        let handler = changeHandler
        lock.unlock()
        handler?()
    }

    func sendCommand(_ command: MusicControlCommand, activeSource: MusicSourceApp) {
        lock.lock()
        recordedCommands.append((command, activeSource))
        lock.unlock()
    }

    func searchTracks(query: String, preferredProvider: MusicSearchProvider) -> [MusicSearchResult] {
        lock.lock()
        defer { lock.unlock() }
        lastSearchProvider = preferredProvider
        return searchResultsToReturn
    }

    func playSearchResult(_ result: MusicSearchResult) {
        lock.lock()
        playedResults.append(result)
        lock.unlock()
    }
}

private struct MockLyricsFetcher: MusicLyricsFetching {
    let state: LyricsState

    func fetchLyrics(title: String, artist: String, album: String, duration: TimeInterval) async -> LyricsState {
        state
    }
}

final class MusicPlayerTests: XCTestCase {

    func testLRCParserMultiTimestampOffsetAndBinarySearch() {
        let lrc = """
        [ti:Test Song]
        [offset:500]
        [00:05.00]First line
        [00:12.50][00:30.00]Chorus line
        [00:20.25]Second verse
        """
        let lines = LRCParser.parse(lrc)
        XCTAssertEqual(lines.count, 4)
        XCTAssertEqual(lines[0].time, 5.5, accuracy: 0.01)
        XCTAssertEqual(lines[0].text, "First line")
        XCTAssertEqual(lines[1].time, 13.0, accuracy: 0.01)
        XCTAssertEqual(lines[1].text, "Chorus line")
        XCTAssertEqual(lines[2].time, 20.75, accuracy: 0.01)
        XCTAssertEqual(lines[3].time, 30.5, accuracy: 0.01)

        XCTAssertNil(LRCParser.activeLineIndex(for: 2.0, in: lines))
        XCTAssertEqual(LRCParser.activeLineIndex(for: 5.5, in: lines), 0)
        XCTAssertEqual(LRCParser.activeLineIndex(for: 19.9, in: lines), 1)
        XCTAssertEqual(LRCParser.activeLineIndex(for: 21.0, in: lines), 2)
        XCTAssertEqual(LRCParser.activeLineIndex(for: 99.0, in: lines), 3)
    }

    func testMusicTimeFormatterAndSourceDetection() {
        XCTAssertEqual(MusicTimeFormatter.format(0), "0:00")
        XCTAssertEqual(MusicTimeFormatter.format(-12), "0:00")
        XCTAssertEqual(MusicTimeFormatter.format(65), "1:05")
        XCTAssertEqual(MusicTimeFormatter.format(3661), "1:01:01")

        XCTAssertEqual(MusicSourceApp.from(bundleIdentifier: "com.apple.Music"), .appleMusic)
        XCTAssertEqual(MusicSourceApp.from(bundleIdentifier: "com.spotify.client"), .spotify)
        XCTAssertEqual(MusicSourceApp.from(bundleIdentifier: "sh.cider.Cider"), .cider)
        XCTAssertEqual(MusicSourceApp.from(bundleIdentifier: "com.google.Chrome", windowTitle: "Song - YouTube Music"), .youtubeMusic)
        XCTAssertEqual(MusicSourceApp.from(bundleIdentifier: "com.apple.Safari", windowTitle: "Live - YouTube"), .youtube)
        XCTAssertEqual(MusicSourceApp.from(bundleIdentifier: "com.apple.Safari", windowTitle: "SoundCloud"), .browser)
    }

    func testWaveformSmoothingMath() {
        let smoothed = WaveformSmoothingMath.smooth(current: [0.0, 1.0], target: [1.0, 0.0], attack: 0.5, release: 0.25)
        XCTAssertEqual(smoothed[0], 0.5, accuracy: 0.001)
        XCTAssertEqual(smoothed[1], 0.75, accuracy: 0.001)

        let glow = WaveformSmoothingMath.glowStrength(from: [0.5, 0.9], intensity: 0.8)
        XCTAssertGreaterThan(glow, 0.5)
        XCTAssertLessThanOrEqual(glow, 1.0)

        let pausedBands = WaveformSmoothingMath.reactiveBands(phase: 1.0, barCount: 8, playing: false)
        XCTAssertEqual(pausedBands.count, 8)
        XCTAssertTrue(pausedBands.allSatisfy { $0 <= 0.1 })
    }

    func testMusicPlayerSettingsCodableRoundTripAndClamping() throws {
        var settings = MusicPlayerSettings(
            isEnabled: true,
            enabledSurfaces: [.floating],
            visualStyle: .liquidGlass,
            soundGlowEnabled: true,
            soundGlowIntensity: 2.5,
            waveformEnabled: true,
            syncedLyricsEnabled: true,
            autoHideWhenStopped: true
        )
        XCTAssertEqual(settings.soundGlowIntensity, 1.0, accuracy: 0.001)
        XCTAssertTrue(settings.isSurfaceEnabled(.floating))
        XCTAssertFalse(settings.isSurfaceEnabled(.lockScreen))
        XCTAssertEqual(MusicPlayerSurface.allCases.count, 2)

        settings.setSurface(.lockScreen, enabled: true)
        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(MusicPlayerSettings.self, from: data)
        XCTAssertEqual(decoded, settings)

        // Legacy settings containing removed menuBar/compact/lyrics/notch/dock surfaces decode cleanly
        let legacyWithRemoved = #"{"isEnabled":true,"enabledSurfaces":["floating","menuBar","compact","lyrics","notch","dock"]}"#
        let migrated = try JSONDecoder().decode(MusicPlayerSettings.self, from: Data(legacyWithRemoved.utf8))
        XCTAssertEqual(migrated.enabledSurfaces, [.floating])

        let partial = try JSONDecoder().decode(MusicPlayerSettings.self, from: Data("{}".utf8))
        XCTAssertEqual(partial, .default)
    }

    func testMusicPlayerManagerPollingControlsLyricsAndAdaptiveIntervals() {
        let suiteName = "com.coolmac.tests.music.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let backend = MockMusicPlayerBackend()
        let sampleLines = [LyricLine(time: 0, text: "Opening line"), LyricLine(time: 10, text: "Second line")]
        let manager = MusicPlayerManager(
            backend: backend,
            lyricsFetcher: MockLyricsFetcher(state: .synced(sampleLines)),
            userDefaults: defaults,
            storageKey: "test.music.settings",
            startPolling: false
        )

        let track = TrackSnapshot(
            title: "Midnight City",
            artist: "M83",
            album: "Hurry Up, We're Dreaming",
            duration: 243,
            elapsed: 12,
            playbackState: .playing,
            sourceApp: .appleMusic
        )
        backend.nextPollResult = MusicPollResult(track: track)

        // With no active desktop surfaces and no UI visible => 0 poll interval
        manager.settings.enabledSurfaces = []
        XCTAssertEqual(manager.desiredPollInterval, 0)
        manager.setUIConsumerVisible(true)
        XCTAssertEqual(manager.desiredPollInterval, 8.0)
        manager.applyPollResult(MusicPollResult(track: track))
        XCTAssertEqual(manager.track.title, "Midnight City")
        XCTAssertEqual(manager.desiredPollInterval, 6.0)

        // Wait briefly for async lyrics task
        let exp = expectation(description: "Lyrics loaded")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            exp.fulfill()
        }
        wait(for: [exp], timeout: 1.0)
        XCTAssertEqual(manager.activeLyricLine()?.text, "Second line")
        XCTAssertEqual(manager.activeLyricIndex, 1)

        manager.playPause()
        XCTAssertEqual(manager.track.playbackState, .paused)
        manager.seek(to: 90)
        XCTAssertEqual(manager.liveElapsed, 90, accuracy: 0.1)
        manager.toggleShuffle()
        XCTAssertTrue(manager.track.shuffleEnabled)
        manager.cycleRepeat()
        XCTAssertEqual(manager.track.repeatMode, .all)
        manager.toggleLike()
        XCTAssertTrue(manager.track.isLiked)

        manager.stepVisuals()
        XCTAssertEqual(manager.waveformBands.count, 16)
    }

    @MainActor
    func testMusicPlayerViewsRenderInLightAndDarkModes() {
        let suiteName = "com.coolmac.tests.musicui.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let backend = MockMusicPlayerBackend()
        let manager = MusicPlayerManager(
            backend: backend,
            lyricsFetcher: MockLyricsFetcher(state: .synced([LyricLine(time: 0, text: "Synced lyric line")])),
            userDefaults: defaults,
            storageKey: "test.musicui.settings",
            startPolling: false
        )
        manager.applyPollResult(MusicPollResult(track: TrackSnapshot(
            title: "Great Expectation",
            artist: "SIENNA SPIRO",
            album: "Single",
            duration: 174,
            elapsed: 42,
            playbackState: .playing,
            sourceApp: .appleMusic
        )))
        let viewModel = FanViewModel(autoStartTelemetry: false, musicManager: manager)

        let appearances: [NSAppearance.Name] = [.aqua, .darkAqua]
        for name in appearances {
            let views: [(AnyView, NSSize)] = [
                (AnyView(MusicPlayerDashboardView(viewModel: viewModel, musicManager: manager)), NSSize(width: 680, height: 700)),
                (AnyView(FloatingMusicPlayerView(manager: manager)), NSSize(width: 340, height: 280))
            ]
            for (root, size) in views {
                let host = NSHostingView(rootView: root)
                host.appearance = NSAppearance(named: name)
                host.frame = NSRect(origin: .zero, size: size)
                host.layoutSubtreeIfNeeded()
                XCTAssertGreaterThan(host.frame.width, 0)
                XCTAssertGreaterThan(host.frame.height, 0)
            }
        }
    }

    @MainActor
    func testWindowCoordinatorSurfaceSyncAndDistributedObserverRefresh() {
        let suiteName = "com.coolmac.tests.musiccoord.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let backend = MockMusicPlayerBackend()
        let manager = MusicPlayerManager(
            backend: backend,
            lyricsFetcher: MockLyricsFetcher(state: .idle),
            userDefaults: defaults,
            storageKey: "test.musiccoord.settings",
            startPolling: true
        )
        defer { manager.shutdown() }

        let coordinator = MusicPlayerWindowCoordinator(manager: manager)
        defer { coordinator.closeAllPanels() }

        XCTAssertNotNil(manager.onSurfacesChanged)

        let legacyJSON = #"{"isEnabled":true,"enabledSurfaces":["menuBar","notch"]}"#
        let decoded = try? JSONDecoder().decode(MusicPlayerSettings.self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(decoded?.enabledSurfaces, [])

        backend.nextPollResult = MusicPollResult(track: TrackSnapshot(
            title: "十面埋伏",
            artist: "陳奕迅",
            album: "Live For Today",
            duration: 231,
            elapsed: 12,
            playbackState: .playing,
            sourceApp: .spotify
        ))
        backend.triggerExternalChange()

        let exp = expectation(description: "distributed observer triggers poll")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            exp.fulfill()
        }
        wait(for: [exp], timeout: 1.5)

        XCTAssertEqual(manager.track.title, "十面埋伏")
        XCTAssertEqual(manager.track.sourceApp, MusicSourceApp.spotify)
        XCTAssertGreaterThanOrEqual(backend.pollCount, 1)
    }

    @MainActor
    func testClearGlassFloatingLayoutAndMultiSourceSwitcher() {
        let suiteName = "com.coolmac.tests.musicglass.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let backend = MockMusicPlayerBackend()
        let manager = MusicPlayerManager(
            backend: backend,
            lyricsFetcher: MockLyricsFetcher(state: .idle),
            userDefaults: defaults,
            storageKey: "test.musicglass.settings",
            startPolling: false
        )

        manager.setVisualStyle(.clearGlass)
        XCTAssertEqual(manager.settings.visualStyle, .clearGlass)
        XCTAssertEqual(manager.settings.floatingLayout, .compact)

        manager.toggleFloatingLayout()
        XCTAssertEqual(manager.settings.floatingLayout, .expanded)

        let sources = [
            MusicSourceStatus(sourceApp: .appleMusic, title: "Track A", artist: "Artist A", isPlaying: true),
            MusicSourceStatus(sourceApp: .spotify, title: "Track B", artist: "Artist B", isPlaying: false)
        ]
        manager.applyPollResult(MusicPollResult(
            track: TrackSnapshot(title: "Track A", artist: "Artist A", duration: 180, elapsed: 30, playbackState: .playing, sourceApp: .appleMusic),
            availableSources: sources
        ))
        XCTAssertEqual(manager.availableSources.count, 2)

        manager.sendCommand(.playPause, to: .spotify)
        let exp = expectation(description: "targeted source command dispatched")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            exp.fulfill()
        }
        wait(for: [exp], timeout: 1.0)
        XCTAssertEqual(backend.recordedCommands.last?.1, .spotify)

        for style in PlayerVisualStyle.allCases {
            manager.setVisualStyle(style)
            let floatingHost = NSHostingView(rootView: FloatingMusicPlayerView(manager: manager))
            floatingHost.frame = NSRect(x: 0, y: 0, width: 264, height: 386)
            floatingHost.layoutSubtreeIfNeeded()
            XCTAssertGreaterThan(floatingHost.frame.height, 0)
        }
    }

    @MainActor
    func testLyricsNormalizationRetryAndDraggableSurfaces() {
        XCTAssertEqual(
            LRCLibLyricsFetcher.normalizeQueryString("Bohemian Rhapsody (Remastered 2011)"),
            "Bohemian Rhapsody"
        )
        XCTAssertEqual(
            LRCLibLyricsFetcher.normalizeQueryString("Midnight Rain (feat. Someone) [Official MV]"),
            "Midnight Rain"
        )
        XCTAssertEqual(
            LRCLibLyricsFetcher.normalizeQueryString("Hotel California - Live 1994"),
            "Hotel California"
        )

        final class FlakyLyricsFetcher: MusicLyricsFetching, @unchecked Sendable {
            private let lock = NSLock()
            private var attempts = 0
            func fetchLyrics(title: String, artist: String, album: String, duration: TimeInterval) async -> LyricsState {
                let count = lock.withLock {
                    attempts += 1
                    return attempts
                }
                if count == 1 { return .unavailable }
                return .synced([LyricLine(time: 0, text: "Recovered Line")])
            }
        }

        let suiteName = "com.coolmac.test.music.lyricsretry.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let backend = MockMusicPlayerBackend()
        let testTrack = TrackSnapshot(title: "Retry Song", artist: "Artist", duration: 200, elapsed: 10, playbackState: .playing, sourceApp: .spotify)
        backend.nextPollResult = MusicPollResult(track: testTrack)
        let fetcher = FlakyLyricsFetcher()
        let manager = MusicPlayerManager(
            backend: backend,
            lyricsFetcher: fetcher,
            userDefaults: defaults,
            storageKey: "test.musiclyricsretry.settings",
            startPolling: false
        )
        manager.settings.isEnabled = true
        manager.settings.syncedLyricsEnabled = true
        manager.applyPollResult(MusicPollResult(track: testTrack))

        let firstDone = expectation(description: "first lyrics attempt")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { firstDone.fulfill() }
        wait(for: [firstDone], timeout: 1.0)
        XCTAssertEqual(manager.lyricsState, LyricsState.unavailable)

        // Opening lyrics drawer retries because .unavailable is not permanently cached
        manager.isLyricsDrawerOpen = true
        let retryDone = expectation(description: "retry lyrics attempt")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { retryDone.fulfill() }
        wait(for: [retryDone], timeout: 1.0)
        if case .synced(let lines) = manager.lyricsState {
            XCTAssertEqual(lines.first?.text, "Recovered Line")
        } else {
            XCTFail("Expected synced lyrics on retry, got \(manager.lyricsState)")
        }

        // Verify lyrics font scale clamps cleanly and resets to 1.00x
        XCTAssertEqual(manager.settings.lyricsFontScale, 1.0, accuracy: 0.001)
        manager.adjustLyricsFontScale(by: 0.20)
        XCTAssertEqual(manager.settings.lyricsFontScale, 1.20, accuracy: 0.001)
        manager.adjustLyricsFontScale(by: 2.0)
        XCTAssertEqual(manager.settings.lyricsFontScale, 1.50, accuracy: 0.001)
        manager.adjustLyricsFontScale(by: -5.0)
        XCTAssertEqual(manager.settings.lyricsFontScale, 0.75, accuracy: 0.001)
        manager.resetLyricsFontScale()
        XCTAssertEqual(manager.settings.lyricsFontScale, 1.0, accuracy: 0.001)

        // Verify single-window combined lyrics view renders cleanly in floating window
        let combinedLyricsHost = NSHostingView(rootView: FloatingMusicPlayerView(manager: manager))
        combinedLyricsHost.frame = NSRect(x: 0, y: 0, width: MusicPlayerWindowCoordinator.floatingWidth, height: MusicPlayerWindowCoordinator.floatingCombinedLyricsHeight)
        combinedLyricsHost.layoutSubtreeIfNeeded()
        XCTAssertEqual(combinedLyricsHost.frame.height, MusicPlayerWindowCoordinator.floatingCombinedLyricsHeight)

        // Verify coordinator creates draggable panel for floating
        let coordinator = MusicPlayerWindowCoordinator(manager: manager)
        manager.settings.hideFloatingInFullscreen = false
        manager.setSurface(.floating, enabled: true)
        coordinator.syncPanels()
        XCTAssertGreaterThanOrEqual(coordinator.activePanelWindows.count, 1)
        for window in coordinator.activePanelWindows {
            XCTAssertTrue(window.isMovableByWindowBackground)
        }
        coordinator.closeAllPanels()

        // Verify MenuBarMusicMiniCard and PopoverMusicPlayerPage render cleanly
        let miniCardHost = NSHostingView(rootView: MenuBarMusicMiniCard(musicManager: manager, onOpenDetail: {}))
        miniCardHost.frame = NSRect(x: 0, y: 0, width: 304, height: 84)
        miniCardHost.layoutSubtreeIfNeeded()
        XCTAssertEqual(miniCardHost.frame.width, 304)

        let popoverPageHost = NSHostingView(rootView: PopoverMusicPlayerPage(musicManager: manager, onBack: {}, onOpenDashboard: {}))
        popoverPageHost.frame = NSRect(x: 0, y: 0, width: 304, height: 320)
        popoverPageHost.layoutSubtreeIfNeeded()
        XCTAssertEqual(popoverPageHost.frame.width, 304)
    }

    @MainActor
    func testCombinedQueueAudioOutputAndTrackActions() {
        let suiteName = "com.coolmac.test.music.liqoria.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let backend = MockMusicPlayerBackend()
        let testTrack = TrackSnapshot(
            title: "Test Anthem",
            artist: "Glass Artist",
            album: "Liquid Album",
            duration: 215,
            elapsed: 42,
            playbackState: .playing,
            sourceApp: .spotify
        )
        let queueItems = [
            MusicQueueItem(title: "Next Song", artist: "Artist B", duration: 190, sourceApp: .spotify)
        ]
        let manager = MusicPlayerManager(
            backend: backend,
            userDefaults: defaults,
            storageKey: "test.music.liqoria.settings",
            startPolling: false
        )
        manager.settings.isEnabled = true
        manager.setFloatingLayout(.expanded)
        manager.applyPollResult(MusicPollResult(track: testTrack, queue: queueItems))

        // Render combined queue card
        manager.isQueueDrawerOpen = true
        let queueHost = NSHostingView(rootView: FloatingMusicPlayerView(manager: manager))
        queueHost.frame = NSRect(x: 0, y: 0, width: MusicPlayerWindowCoordinator.floatingWidth, height: MusicPlayerWindowCoordinator.floatingCombinedLyricsHeight)
        queueHost.layoutSubtreeIfNeeded()
        XCTAssertEqual(queueHost.frame.height, MusicPlayerWindowCoordinator.floatingCombinedLyricsHeight)

        // Render audio output picker card
        manager.isQueueDrawerOpen = false
        manager.isAudioOutputDrawerOpen = true
        let outputHost = NSHostingView(rootView: FloatingMusicPlayerView(manager: manager))
        outputHost.frame = NSRect(x: 0, y: 0, width: MusicPlayerWindowCoordinator.floatingWidth, height: MusicPlayerWindowCoordinator.floatingExpandedHeight)
        outputHost.layoutSubtreeIfNeeded()
        XCTAssertEqual(outputHost.frame.height, MusicPlayerWindowCoordinator.floatingExpandedHeight)

        // Verify copyTrackLink formats a valid Spotify search link
        manager.copyTrackLink()
        let copied = NSPasteboard.general.string(forType: .string) ?? ""
        XCTAssertTrue(copied.hasPrefix("https://open.spotify.com/search/"))
    }

    @MainActor
    func testLockScreenSurfaceAndRoundedPanelContainerClipping() {
        let suiteName = "com.coolmac.test.music.lockscreen.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let backend = MockMusicPlayerBackend()
        let playingTrack = TrackSnapshot(
            title: "Midnight City",
            artist: "M83",
            album: "Hurry Up, We're Dreaming",
            duration: 243,
            elapsed: 55,
            playbackState: .playing,
            sourceApp: .appleMusic
        )
        let manager = MusicPlayerManager(
            backend: backend,
            lyricsFetcher: MockLyricsFetcher(state: .synced([LyricLine(time: 0, text: "Waiting in a car")])),
            userDefaults: defaults,
            storageKey: "test.music.lockscreen.settings",
            startPolling: false
        )
        manager.settings.isEnabled = true
        manager.applyPollResult(MusicPollResult(track: playingTrack))

        // Lock screen visibility logic
        XCTAssertFalse(manager.shouldShowLockScreenPlayer)
        manager.setSurface(.lockScreen, enabled: true)
        XCTAssertFalse(manager.shouldShowLockScreenPlayer)
        manager.isScreenLocked = true
        XCTAssertTrue(manager.shouldShowLockScreenPlayer)

        manager.settings.lockScreenShowOnlyWhenPlaying = true
        var pausedTrack = playingTrack
        pausedTrack.playbackState = .paused
        manager.applyPollResult(MusicPollResult(track: pausedTrack))
        XCTAssertTrue(manager.shouldShowLockScreenPlayer)

        let queuedItem = MusicQueueItem(
            title: "Hotel California",
            artist: "Eagles",
            sourceApp: .spotify,
            persistentID: "spotify:track:2GpBrAoCwt48fxjgjlzMd4"
        )
        manager.enqueue(queuedItem)
        let enqueueExp = expectation(description: "enqueue command dispatched")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { enqueueExp.fulfill() }
        wait(for: [enqueueExp], timeout: 1.0)
        XCTAssertTrue(backend.recordedCommands.contains { cmd, src in
            if case .enqueueItem(let item) = cmd {
                return item.persistentID == queuedItem.persistentID && src == .spotify
            }
            return false
        })

        manager.isScreenLocked = false
        manager.toggleLockScreenPreview()
        XCTAssertTrue(manager.isLockScreenPreviewActive)
        XCTAssertTrue(manager.shouldShowLockScreenPlayer)
        manager.dismissLockScreenPreview()
        XCTAssertFalse(manager.shouldShowLockScreenPlayer)

        // Render LockScreenMusicPlayerView
        let lockHost = NSHostingView(rootView: LockScreenMusicPlayerView(manager: manager, isPreview: true))
        lockHost.frame = NSRect(x: 0, y: 0, width: 1280, height: 800)
        lockHost.layoutSubtreeIfNeeded()
        XCTAssertEqual(lockHost.frame.width, 1280)

        // Verify AppKit RoundedGlassPanelContainerView enforces continuous rounded clipping on floating panel
        let coordinator = MusicPlayerWindowCoordinator(manager: manager)
        manager.setSurface(.floating, enabled: true)
        manager.setFloatingLayout(.compact)
        coordinator.syncPanels()
        for window in coordinator.activePanelWindows {
            guard let contentView = window.contentView else {
                XCTFail("Expected contentView on music player panel")
                continue
            }
            XCTAssertTrue(contentView.wantsLayer)
            if #available(macOS 26.0, *), let glassView = contentView.subviews.first(where: { $0 is NSGlassEffectView }) as? NSGlassEffectView {
                XCTAssertEqual(contentView.layer?.masksToBounds, false)
                XCTAssertGreaterThanOrEqual(glassView.cornerRadius, 16)
            } else {
                XCTAssertEqual(contentView.layer?.masksToBounds, true)
                XCTAssertEqual(contentView.layer?.cornerCurve, .continuous)
                XCTAssertGreaterThanOrEqual(contentView.layer?.cornerRadius ?? 0, 16)
            }
        }
        coordinator.closeAllPanels()
    }

    @MainActor
    func testLiqoria24ParityHistoryNotificationsAndSettings() {
        let suiteName = "com.coolmac.test.music.liqoria24.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let backend = MockMusicPlayerBackend()
        let manager = MusicPlayerManager(
            backend: backend,
            lyricsFetcher: MockLyricsFetcher(state: .idle),
            userDefaults: defaults,
            storageKey: "test.music.liqoria24.settings",
            startPolling: false
        )

        manager.settings.lockScreenCompactClock = true
        manager.settings.lockScreenShowVolumeBar = true
        manager.settings.songChangeNotificationsEnabled = true
        manager.settings.hapticFeedbackEnabled = false
        manager.settings.snapToScreenEdges = true

        let track1 = TrackSnapshot(
            title: "Track One",
            artist: "Artist A",
            album: "Album A",
            duration: 210,
            elapsed: 12,
            playbackState: .playing,
            sourceApp: .spotify
        )
        let track2 = TrackSnapshot(
            title: "Track Two",
            artist: "Artist B",
            album: "Album B",
            duration: 185,
            elapsed: 4,
            playbackState: .playing,
            sourceApp: .spotify
        )
        manager.applyPollResult(MusicPollResult(track: track1))
        XCTAssertTrue(manager.recentlyPlayed.isEmpty)
        manager.applyPollResult(MusicPollResult(track: track2))
        XCTAssertEqual(manager.recentlyPlayed.first?.title, "Track One")

        // Render SongChangeToastView and LockScreenMusicPlayerView with compact clock + volume bar
        let toastHost = NSHostingView(rootView: SongChangeToastView(manager: manager, track: track2))
        toastHost.frame = NSRect(x: 0, y: 0, width: 288, height: 64)
        toastHost.layoutSubtreeIfNeeded()
        XCTAssertEqual(toastHost.frame.width, 288)

        let lockHost = NSHostingView(rootView: LockScreenMusicPlayerView(manager: manager, isPreview: true))
        lockHost.frame = NSRect(x: 0, y: 0, width: 1280, height: 800)
        lockHost.layoutSubtreeIfNeeded()
        XCTAssertEqual(lockHost.frame.height, 800)

        // Verify persistence round-trip
        let reloaded = MusicPlayerManager(
            backend: backend,
            lyricsFetcher: MockLyricsFetcher(state: .idle),
            userDefaults: defaults,
            storageKey: "test.music.liqoria24.settings",
            startPolling: false
        )
        XCTAssertTrue(reloaded.settings.lockScreenCompactClock)
        XCTAssertTrue(reloaded.settings.lockScreenShowVolumeBar)
        XCTAssertTrue(reloaded.settings.songChangeNotificationsEnabled)
        XCTAssertFalse(reloaded.settings.hapticFeedbackEnabled)
        XCTAssertTrue(reloaded.settings.snapToScreenEdges)
    }

    @MainActor
    func testITunesQueueParsingAndHapticThrottle() {
        let payload: [String: Any] = [
            "results": [
                ["wrapperType": "collection", "collectionId": 999, "collectionName": "Justin"],
                ["wrapperType": "track", "trackId": 101, "trackName": "命硬", "artistName": "側田", "collectionName": "Justin", "trackTimeMillis": 225000, "artworkUrl100": "https://example.com/1.jpg"],
                ["wrapperType": "track", "trackId": 102, "trackName": "情歌", "artistName": "側田", "collectionName": "Justin", "trackTimeMillis": 240000, "artworkUrl100": "https://example.com/2.jpg"],
                ["wrapperType": "track", "trackId": 103, "trackName": "好人", "artistName": "側田", "collectionName": "Justin", "trackTimeMillis": 210000, "artworkUrl100": "https://example.com/3.jpg"],
                ["wrapperType": "track", "trackId": 104, "trackName": "我有今日", "artistName": "側田", "collectionName": "Justin", "trackTimeMillis": 232000, "artworkUrl100": "https://example.com/4.jpg"],
                ["wrapperType": "track", "trackId": 105, "trackName": "好人", "artistName": "側田", "collectionName": "Justin", "trackTimeMillis": 210000, "artworkUrl100": "https://example.com/3.jpg"]
            ]
        ]
        let data = try! JSONSerialization.data(withJSONObject: payload)
        let parsed = MusicPlayerManager.parseITunesQueueResponse(data: data, currentTitle: "情歌", sourceApp: .spotify)
        XCTAssertEqual(parsed.map(\.title), ["好人", "我有今日"])
        XCTAssertEqual(parsed.first?.artworkURL, "https://example.com/3.jpg")
        XCTAssertEqual(parsed.first?.duration ?? 0, 210, accuracy: 0.1)
        XCTAssertEqual(parsed.first?.sourceApp, .spotify)

        // Verify haptic helpers execute cleanly without crashing when enabled/disabled
        let suiteName = "com.coolmac.test.music.haptic.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let manager = MusicPlayerManager(
            backend: MockMusicPlayerBackend(),
            lyricsFetcher: MockLyricsFetcher(state: .idle),
            userDefaults: defaults,
            storageKey: "test.music.haptic.settings",
            startPolling: false
        )
        manager.settings.hapticFeedbackEnabled = true
        manager.performHaptic(.generic)
        manager.performHoverHaptic()
        manager.performHoverHaptic()
        manager.performStepHaptic()
    }

    @MainActor
    func testArtworkIdentityStabilityAndLockScreenExpansionReset() {
        let suiteName = "com.coolmac.test.music.artworkstable.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let manager = MusicPlayerManager(
            backend: MockMusicPlayerBackend(),
            lyricsFetcher: MockLyricsFetcher(state: .idle),
            userDefaults: defaults,
            storageKey: "test.music.artworkstable.settings",
            startPolling: false
        )

        func makePNGData(color: NSColor) -> Data {
            let image = NSImage(size: NSSize(width: 16, height: 16))
            image.lockFocus()
            color.setFill()
            NSRect(x: 0, y: 0, width: 16, height: 16).fill()
            image.unlockFocus()
            let tiff = image.tiffRepresentation!
            let rep = NSBitmapImageRep(data: tiff)!
            return rep.representation(using: .png, properties: [:])!
        }

        let pngA = makePNGData(color: .systemPink)
        let pngB = makePNGData(color: .systemTeal)
        let track = TrackSnapshot(
            title: "Stable Cover",
            artist: "Artist",
            album: "Album",
            duration: 200,
            elapsed: 10,
            playbackState: .playing,
            sourceApp: .appleMusic
        )

        manager.applyPollResult(MusicPollResult(track: track, artworkData: pngA))
        guard let firstImage = manager.artworkImage else {
            XCTFail("Expected decoded artworkImage")
            return
        }

        // Second poll with identical artworkData must preserve the exact same NSImage instance
        manager.applyPollResult(MusicPollResult(track: track, artworkData: pngA))
        guard let secondImage = manager.artworkImage else {
            XCTFail("Expected artworkImage after identical poll")
            return
        }
        XCTAssertEqual(ObjectIdentifier(firstImage), ObjectIdentifier(secondImage))

        // Poll with new artworkData updates artworkImage
        manager.applyPollResult(MusicPollResult(track: track, artworkData: pngB))
        guard let thirdImage = manager.artworkImage else {
            XCTFail("Expected updated artworkImage")
            return
        }
        XCTAssertNotEqual(ObjectIdentifier(firstImage), ObjectIdentifier(thirdImage))

        // Lock screen expansion resets on unlock and preview dismiss
        XCTAssertFalse(manager.isLockScreenExpanded)
        manager.isScreenLocked = true
        manager.isLockScreenExpanded = true
        manager.isScreenLocked = false
        XCTAssertFalse(manager.isLockScreenExpanded)

        manager.isLockScreenPreviewActive = true
        manager.isLockScreenExpanded = true
        manager.dismissLockScreenPreview()
        XCTAssertFalse(manager.isLockScreenExpanded)
    }

    @MainActor
    func testGlassTextContrastModesAndNativeFullscreenCollectionBehavior() throws {
        let defaults = MusicPlayerSettings.default
        XCTAssertEqual(defaults.glassTextContrast, .crispHalo)
        XCTAssertTrue(defaults.hideFloatingInFullscreen)

        let custom = MusicPlayerSettings(
            glassTextContrast: .adaptiveScrim,
            hideFloatingInFullscreen: false
        )
        let encoded = try JSONEncoder().encode(custom)
        let decoded = try JSONDecoder().decode(MusicPlayerSettings.self, from: encoded)
        XCTAssertEqual(decoded.glassTextContrast, .adaptiveScrim)
        XCTAssertFalse(decoded.hideFloatingInFullscreen)

        let legacyData = Data("{\"isEnabled\":true}".utf8)
        let legacyDecoded = try JSONDecoder().decode(MusicPlayerSettings.self, from: legacyData)
        XCTAssertEqual(legacyDecoded.glassTextContrast, .crispHalo)
        XCTAssertTrue(legacyDecoded.hideFloatingInFullscreen)

        let hiddenBehavior = MusicPlayerWindowCoordinator.desiredFloatingCollectionBehavior(hideInFullscreen: true)
        XCTAssertFalse(hiddenBehavior.contains(.fullScreenAuxiliary))
        XCTAssertTrue(hiddenBehavior.contains(.canJoinAllSpaces))

        let shownBehavior = MusicPlayerWindowCoordinator.desiredFloatingCollectionBehavior(hideInFullscreen: false)
        XCTAssertTrue(shownBehavior.contains(.fullScreenAuxiliary))
        XCTAssertTrue(shownBehavior.contains(.canJoinAllSpaces))
    }

    @MainActor
    func testPreferredSearchProviderAndLockScreenWhenStopped() throws {
        let defaults = MusicPlayerSettings.default
        XCTAssertEqual(defaults.preferredSearchProvider, .appleMusic)
        XCTAssertFalse(defaults.lockScreenShowOnlyWhenPlaying)

        let custom = MusicPlayerSettings(preferredSearchProvider: .youtubeMusic)
        let encoded = try JSONEncoder().encode(custom)
        let decoded = try JSONDecoder().decode(MusicPlayerSettings.self, from: encoded)
        XCTAssertEqual(decoded.preferredSearchProvider, .youtubeMusic)

        let suiteName = "com.coolmac.tests.music.searchprovider.\(UUID().uuidString)"
        let store = UserDefaults(suiteName: suiteName)!
        defer { store.removePersistentDomain(forName: suiteName) }

        let backend = MockMusicPlayerBackend()
        let manager = MusicPlayerManager(
            backend: backend,
            lyricsFetcher: MockLyricsFetcher(state: .idle),
            userDefaults: store,
            storageKey: "test.music.searchprovider.settings",
            startPolling: false
        )
        manager.isScreenLocked = true
        XCTAssertTrue(manager.shouldShowLockScreenPlayer)

        manager.setPreferredSearchProvider(.spotify)
        manager.performSearch("Daft Punk")
        let exp = expectation(description: "Search dispatched with preferred provider")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { exp.fulfill() }
        wait(for: [exp], timeout: 1.0)
        XCTAssertEqual(backend.lastSearchProvider, .spotify)
    }

    @MainActor
    func testQueueItemActionsRepeatModesAndActiveSourceResolution() {
        let suiteName = "com.coolmac.tests.music.queueactions.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let backend = MockMusicPlayerBackend()
        let manager = MusicPlayerManager(
            backend: backend,
            lyricsFetcher: MockLyricsFetcher(state: .idle),
            userDefaults: defaults,
            storageKey: "test.music.queueactions.settings",
            startPolling: false
        )
        manager.settings.isEnabled = true

        let track = TrackSnapshot(
            title: "Current",
            artist: "Artist A",
            album: "Album A",
            duration: 200,
            elapsed: 10,
            playbackState: .playing,
            sourceApp: .appleMusic
        )
        let next = MusicQueueItem(
            id: "am-q-PID1",
            title: "Next",
            artist: "Artist A",
            album: "Album A",
            duration: 180,
            sourceApp: .appleMusic,
            persistentID: "PID1"
        )
        manager.applyPollResult(MusicPollResult(track: track, queue: [next]))
        XCTAssertEqual(manager.queue, [next])

        // Removing queues a backend removal AND locally dismisses the item so the next
        // poll cannot repopulate it from an unchanged system queue.
        manager.removeFromQueue(id: next.id)
        XCTAssertTrue(manager.queue.isEmpty)
        manager.applyPollResult(MusicPollResult(track: track, queue: [next]))
        XCTAssertTrue(manager.queue.isEmpty)

        let removeExp = expectation(description: "remove command dispatched")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { removeExp.fulfill() }
        wait(for: [removeExp], timeout: 1.0)
        XCTAssertTrue(backend.recordedCommands.contains { command, source in
            if case .removeQueueItem(let item) = command {
                return item.id == next.id && source == .appleMusic
            }
            return false
        })

        // Re-enqueue clears the local dismissal and playback targets the queue item directly.
        manager.enqueue(next)
        XCTAssertEqual(manager.queue, [next])
        manager.playQueueOrHistoryItem(next)
        let playExp = expectation(description: "queue play command dispatched")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { playExp.fulfill() }
        wait(for: [playExp], timeout: 1.0)
        XCTAssertTrue(backend.recordedCommands.contains { command, source in
            if case .playQueueItem(let item) = command {
                return item == next && source == .appleMusic
            }
            return false
        })

        // Apple Music cycles through all three repeat modes.
        manager.applyPollResult(MusicPollResult(track: track))
        manager.cycleRepeat()
        XCTAssertEqual(manager.track.repeatMode, .all)
        manager.cycleRepeat()
        XCTAssertEqual(manager.track.repeatMode, .one)
        manager.cycleRepeat()
        XCTAssertEqual(manager.track.repeatMode, .off)
        let repeatExp = expectation(description: "repeat command dispatched")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { repeatExp.fulfill() }
        wait(for: [repeatExp], timeout: 1.0)
        XCTAssertTrue(backend.recordedCommands.contains { command, source in
            if case .cycleRepeat(.one) = command {
                return source == .appleMusic
            }
            return false
        })

        // Spotify AppleScript only supports boolean repeat (off <-> all), never repeat-one.
        let spotifyTrack = TrackSnapshot(
            title: "Spotify Song",
            artist: "Artist B",
            duration: 180,
            elapsed: 0,
            playbackState: .playing,
            sourceApp: .spotify,
            repeatMode: .off
        )
        manager.applyPollResult(MusicPollResult(track: spotifyTrack))
        manager.cycleRepeat()
        XCTAssertEqual(manager.track.repeatMode, .all)
        manager.cycleRepeat()
        XCTAssertEqual(manager.track.repeatMode, .off)

        // Unknown `.other` now-playing resolves to the playing/known source instead of no-op.
        let otherTrack = TrackSnapshot(
            title: "Browser Song",
            artist: "Artist C",
            duration: 180,
            elapsed: 5,
            playbackState: .playing,
            sourceApp: .other
        )
        manager.applyPollResult(MusicPollResult(
            track: otherTrack,
            availableSources: [
                MusicSourceStatus(sourceApp: .spotify, title: "Spotify Song", artist: "Artist B", isPlaying: true),
                MusicSourceStatus(sourceApp: .appleMusic)
            ]
        ))
        XCTAssertEqual(manager.activeSourceApp, .spotify)
        manager.cycleRepeat()
        let otherExp = expectation(description: "resolved source command dispatched")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { otherExp.fulfill() }
        wait(for: [otherExp], timeout: 1.0)
        XCTAssertEqual(backend.recordedCommands.last?.1, .spotify)

        // Lock screen display mode drives full-screen expansion and collapses cleanly.
        XCTAssertFalse(manager.isLockScreenExpanded)
        manager.lockScreenDisplayMode = .lyrics
        XCTAssertTrue(manager.isLockScreenExpanded)
        manager.lockScreenDisplayMode = .collapsed
        XCTAssertFalse(manager.isLockScreenExpanded)
    }

    @MainActor
    func testFloatingActiveGlassAndQueueReorderHistory() {
        let suiteName = "com.coolmac.tests.music.floatingqueue.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        // Verify MusicPlayerOverlayPanel reports active/key appearance before being clicked
        let panel = MusicPlayerOverlayPanel(
            contentRect: NSRect(x: 100, y: 100, width: 296, height: 138),
            movableByBackground: true,
            panelLevel: .floating,
            allowsKeyWindow: true
        )
        defer { panel.close() }
        XCTAssertTrue(panel.alwaysActiveAppearance)
        XCTAssertEqual((panel.value(forKey: "_hasActiveAppearance") as? Bool), true)
        XCTAssertEqual((panel.value(forKey: "_hasKeyAppearance") as? Bool), true)

        let manager = MusicPlayerManager(
            backend: MockMusicPlayerBackend(),
            lyricsFetcher: MockLyricsFetcher(state: .idle),
            userDefaults: defaults,
            storageKey: "test.music.floatingqueue.settings",
            startPolling: false
        )
        let q1 = MusicQueueItem(id: "q1", title: "First Next", artist: "Artist 1", duration: 180, sourceApp: .spotify)
        let q2 = MusicQueueItem(id: "q2", title: "Second Next", artist: "Artist 2", duration: 195, sourceApp: .spotify)
        let q3 = MusicQueueItem(id: "q3", title: "Third Next", artist: "Artist 3", duration: 210, sourceApp: .spotify)
        manager.applyPollResult(MusicPollResult(
            track: TrackSnapshot(
                title: "Now Song",
                artist: "Artist 0",
                duration: 200,
                elapsed: 15,
                playbackState: .playing,
                sourceApp: .spotify
            ),
            queue: [q1, q2, q3]
        ))
        XCTAssertEqual(manager.queue.map(\.id), ["q1", "q2", "q3"])

        manager.moveQueueItem(id: "q3", by: -1)
        XCTAssertEqual(manager.queue.map(\.id), ["q1", "q3", "q2"])
        manager.moveQueueItem(id: "q1", by: 1)
        XCTAssertEqual(manager.queue.map(\.id), ["q3", "q1", "q2"])
        manager.removeFromQueue(id: "q1")
        XCTAssertEqual(manager.queue.map(\.id), ["q3", "q2"])

        // Verify Compact & Expanded Floating queue drawers render cleanly
        manager.settings.floatingLayout = .compact
        manager.isQueueDrawerOpen = true
        let compactHost = NSHostingView(rootView: FloatingMusicPlayerView(manager: manager))
        compactHost.frame = NSRect(x: 0, y: 0, width: MusicPlayerWindowCoordinator.floatingWidth, height: MusicPlayerWindowCoordinator.floatingCompactHeight + MusicPlayerWindowCoordinator.floatingDrawerHeight)
        compactHost.layoutSubtreeIfNeeded()
        XCTAssertGreaterThan(compactHost.frame.height, MusicPlayerWindowCoordinator.floatingCompactHeight)

        manager.settings.floatingLayout = .expanded
        let expandedHost = NSHostingView(rootView: FloatingMusicPlayerView(manager: manager))
        expandedHost.frame = NSRect(x: 0, y: 0, width: MusicPlayerWindowCoordinator.floatingWidth, height: MusicPlayerWindowCoordinator.floatingCombinedLyricsHeight)
        expandedHost.layoutSubtreeIfNeeded()
        XCTAssertEqual(expandedHost.frame.height, MusicPlayerWindowCoordinator.floatingCombinedLyricsHeight)

        manager.isQueueDrawerOpen = false
        manager.isAudioOutputDrawerOpen = true
        let audioOutputHost = NSHostingView(rootView: FloatingMusicPlayerView(manager: manager))
        audioOutputHost.frame = NSRect(x: 0, y: 0, width: MusicPlayerWindowCoordinator.floatingWidth, height: MusicPlayerWindowCoordinator.floatingExpandedHeight)
        audioOutputHost.layoutSubtreeIfNeeded()
        XCTAssertEqual(audioOutputHost.frame.height, MusicPlayerWindowCoordinator.floatingExpandedHeight)
    }

    func testSpotifyCLIQueueLookupAndHistoryParsing() {
        let lookupJSON = """
        {"entities":[{"uri":"spotify:track:0bYg9bo50gSsH3LtXe2SQn","name":"All I Want for Christmas Is You","parent":{"name":"Merry Christmas"},"contributors":[{"name":"Mariah Carey"}],"image_url":"https://i.scdn.co/image/abc123","metadata":[{"field":"duration","value":"241562"}]}]}
        """
        let metadata = MacOSMusicPlayerBackend.parseSpotifyCLILookupJSON(Data(lookupJSON.utf8))
        let meta = metadata["spotify:track:0bYg9bo50gSsH3LtXe2SQn"]
        XCTAssertEqual(meta?.title, "All I Want for Christmas Is You")
        XCTAssertEqual(meta?.artist, "Mariah Carey")
        XCTAssertEqual(meta?.album, "Merry Christmas")
        XCTAssertEqual(meta?.artworkURL, "https://i.scdn.co/image/abc123")
        XCTAssertEqual(meta?.duration ?? 0, 241.562, accuracy: 0.01)

        let queueJSON = """
        {"currently_playing":{"uri":"spotify:track:now","name":"Now"},"next_tracks":[{"uri":"spotify:track:0bYg9bo50gSsH3LtXe2SQn","uid":"uid1","name":"All I Want for Christmas Is You","artist":"Mariah Carey"},{"uri":"spotify:track:second","uid":"uid2","name":"Second Track","artist":"Artist B"}]}
        """
        let queue = MacOSMusicPlayerBackend.parseSpotifyCLIQueueJSON(Data(queueJSON.utf8), metadata: metadata)
        XCTAssertEqual(queue.count, 2)
        XCTAssertEqual(queue[0].id, "sp:uid1")
        XCTAssertEqual(queue[0].persistentID, "spotify:track:0bYg9bo50gSsH3LtXe2SQn")
        XCTAssertEqual(queue[0].album, "Merry Christmas")
        XCTAssertEqual(queue[0].artworkURL, "https://i.scdn.co/image/abc123")
        XCTAssertEqual(queue[0].duration, 241.562, accuracy: 0.01)
        XCTAssertEqual(queue[1].id, "sp:uid2")
        XCTAssertEqual(queue[1].title, "Second Track")

        let historyJSON = """
        {"items":[{"uri":"spotify:track:3p4UTiSIIpP4LFn0KEyEOj","name":"raw"},{"uri":"spotify:episode:skipme","name":"ep"},{"uri":"spotify:track:0lGPu3bW9BfqVdLgmsyhS7","name":"raw2"}]}
        """
        let historyURIs = MacOSMusicPlayerBackend.parseSpotifyCLIHistoryURIs(Data(historyJSON.utf8))
        XCTAssertEqual(historyURIs, ["spotify:track:3p4UTiSIIpP4LFn0KEyEOj", "spotify:track:0lGPu3bW9BfqVdLgmsyhS7"])
    }

    @MainActor
    func testLockScreenModePersistenceCompactClockAndAllModesRender() {
        let suiteName = "com.coolmac.tests.music.lockmodes.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let manager = MusicPlayerManager(
            backend: MockMusicPlayerBackend(),
            lyricsFetcher: MockLyricsFetcher(state: .synced([LyricLine(time: 0, text: "Lock screen lyric")])),
            userDefaults: defaults,
            storageKey: "test.music.lockmodes.settings",
            startPolling: false
        )
        manager.settings.isEnabled = true
        manager.settings.lockScreenShowClock = true
        manager.settings.lockScreenCompactClock = true
        manager.applyPollResult(MusicPollResult(
            track: TrackSnapshot(
                title: "Lock Screen Song",
                artist: "Lock Artist",
                duration: 240,
                elapsed: 30,
                playbackState: .playing,
                sourceApp: .spotify
            ),
            queue: [MusicQueueItem(title: "Queue Track", artist: "Artist Q", duration: 195, sourceApp: .spotify)]
        ))

        // Verify LockScreenMusicPlayerView.onAppear does NOT reset lockScreenDisplayMode
        manager.isLockScreenPreviewActive = true
        manager.lockScreenDisplayMode = .lyrics
        let lockModes: [(LockScreenDisplayMode, NSSize, Bool)] = [
            (.collapsed, CGSize(width: 416, height: 248), false),
            (.collapsed, CGSize(width: 1280, height: 800), true),
            (.fullArtwork, CGSize(width: 1280, height: 800), true),
            (.lyrics, CGSize(width: 1280, height: 800), true),
            (.queue, CGSize(width: 1280, height: 800), true),
            (.lyrics, CGSize(width: 720, height: 640), true)
        ]
        for (mode, size, isPreview) in lockModes {
            manager.lockScreenDisplayMode = mode
            let host = NSHostingView(rootView: LockScreenMusicPlayerView(manager: manager, isPreview: isPreview))
            host.frame = NSRect(origin: .zero, size: size)
            host.layoutSubtreeIfNeeded()
            XCTAssertEqual(manager.lockScreenDisplayMode, mode)
            XCTAssertEqual(host.frame.size, size)
        }

        // Exiting preview cleanly resets lockScreenDisplayMode to .collapsed
        manager.lockScreenDisplayMode = .queue
        manager.dismissLockScreenPreview()
        XCTAssertEqual(manager.lockScreenDisplayMode, .collapsed)
        XCTAssertFalse(manager.isLockScreenExpanded)

        // Exiting lock screen cleanly resets lockScreenDisplayMode to .collapsed
        manager.isScreenLocked = true
        manager.lockScreenDisplayMode = .fullArtwork
        manager.isScreenLocked = false
        XCTAssertEqual(manager.lockScreenDisplayMode, .collapsed)
        XCTAssertFalse(manager.isLockScreenExpanded)

        // Pre-expansion hook fires while still collapsed so the panel snaps to full screen before SwiftUI animates
        manager.isScreenLocked = true
        var modeDuringWillExpand: LockScreenDisplayMode?
        manager.onLockScreenWillExpand = {
            modeDuringWillExpand = manager.lockScreenDisplayMode
        }
        manager.transitionLockScreenDisplayMode(to: .fullArtwork)
        XCTAssertEqual(modeDuringWillExpand, .collapsed)
        XCTAssertEqual(manager.lockScreenDisplayMode, .collapsed)
        let expandExp = expectation(description: "lock screen expand")
        DispatchQueue.main.async { expandExp.fulfill() }
        wait(for: [expandExp], timeout: 1.0)
        XCTAssertEqual(manager.lockScreenDisplayMode, .fullArtwork)
        XCTAssertTrue(manager.isLockScreenExpanded)
        manager.onLockScreenWillExpand = nil
        manager.isScreenLocked = false

        // Floating island states render cleanly
        let floatingSizes: [(FloatingPlayerLayout, Bool, Bool, Bool, CGFloat)] = [
            (.compact, false, false, false, MusicPlayerWindowCoordinator.floatingCompactHeight),
            (.expanded, false, false, false, MusicPlayerWindowCoordinator.floatingExpandedHeight),
            (.expanded, true, false, false, MusicPlayerWindowCoordinator.floatingCombinedLyricsHeight),
            (.expanded, false, true, false, MusicPlayerWindowCoordinator.floatingCombinedLyricsHeight),
            (.expanded, false, false, true, MusicPlayerWindowCoordinator.floatingExpandedHeight)
        ]
        for (layout, lyricsOpen, queueOpen, audioOpen, expectedHeight) in floatingSizes {
            manager.setFloatingLayout(layout)
            manager.isLyricsDrawerOpen = lyricsOpen
            manager.isQueueDrawerOpen = queueOpen
            manager.isAudioOutputDrawerOpen = audioOpen
            let host = NSHostingView(rootView: FloatingMusicPlayerView(manager: manager))
            host.frame = NSRect(x: 0, y: 0, width: MusicPlayerWindowCoordinator.floatingWidth, height: expectedHeight)
            host.layoutSubtreeIfNeeded()
            XCTAssertEqual(host.frame.height, expectedHeight)
        }
    }

    @MainActor
    func testLockScreenClockFormattingNotchMetricsAndOverlayKeyWindow() {
        var comps = DateComponents()
        comps.year = 2026
        comps.month = 12
        comps.day = 26
        comps.hour = 19
        comps.minute = 18
        comps.second = 0
        let utc = TimeZone(secondsFromGMT: 0)!
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = utc
        let eveningDate = calendar.date(from: comps)!

        // 12-hour locale (e.g. en_US) must show AM/PM in compact mode and never leading-zero "07:18"
        let usLocale = Locale(identifier: "en_US")
        let compact12h = LockScreenMusicPlayerView.formattedClockTime(eveningDate, compact: true, locale: usLocale, timeZone: utc)
        let large12h = LockScreenMusicPlayerView.formattedClockTime(eveningDate, compact: false, locale: usLocale, timeZone: utc)
        XCTAssertTrue(compact12h.contains("7:18") && compact12h.uppercased().contains("PM"), "Expected 7:18 PM, got \(compact12h)")
        XCTAssertFalse(compact12h.hasPrefix("07:"), "12-hour compact clock must not show ambiguous leading zero: \(compact12h)")
        XCTAssertEqual(large12h, "7:18")

        // 24-hour locale (e.g. en_GB / de_DE) must show 19:18
        let deLocale = Locale(identifier: "de_DE")
        let compact24h = LockScreenMusicPlayerView.formattedClockTime(eveningDate, compact: true, locale: deLocale, timeZone: utc)
        let large24h = LockScreenMusicPlayerView.formattedClockTime(eveningDate, compact: false, locale: deLocale, timeZone: utc)
        XCTAssertEqual(compact24h, "19:18")
        XCTAssertEqual(large24h, "19:18")

        // MusicPlayerOverlayPanel allowsKeyWindow toggles dynamically for Lock Screen collapsed vs expanded
        let panel = MusicPlayerOverlayPanel(contentRect: NSRect(x: 0, y: 0, width: 320, height: 180), allowsKeyWindow: false)
        XCTAssertFalse(panel.canBecomeKey)
        panel.allowsKeyWindow = true
        XCTAssertTrue(panel.canBecomeKey)

        // Notch overlay panel must allow unconstrained frame so macOS never pushes it below the menu bar (causing a top/middle gap)
        let notchPanel = MusicPlayerOverlayPanel(
            contentRect: NSRect(x: 500, y: 800, width: 448, height: 396),
            allowsKeyWindow: false,
            allowsUnconstrainedFrame: true
        )
        let topPinnedRect = NSRect(x: 500, y: 900, width: 448, height: 396)
        XCTAssertEqual(notchPanel.constrainFrameRect(topPinnedRect, to: NSScreen.main), topPinnedRect)

        // Floating Expanded / Lyrics / Queue share identical height so toggling tabs triggers zero window resize or text re-scroll
        XCTAssertEqual(MusicPlayerWindowCoordinator.floatingExpandedHeight, MusicPlayerWindowCoordinator.floatingCombinedLyricsHeight)

        // Lock Screen bottom-right double-button pill renders cleanly and toggles .lyrics / .queue in all states
        let pillSuite = "com.coolmac.tests.music.lockpill.\(UUID().uuidString)"
        let pillDefaults = UserDefaults(suiteName: pillSuite)!
        defer { pillDefaults.removePersistentDomain(forName: pillSuite) }
        let pillManager = MusicPlayerManager(
            backend: MockMusicPlayerBackend(),
            lyricsFetcher: MockLyricsFetcher(state: .synced([LyricLine(time: 0, text: "Line 1")])),
            userDefaults: pillDefaults,
            storageKey: "test.music.lockpill.settings",
            startPolling: false
        )
        let pillHost = NSHostingView(rootView: LockScreenDoubleButtonsView(manager: pillManager))
        pillHost.frame = NSRect(origin: .zero, size: MusicPlayerWindowCoordinator.lockScreenDoubleButtonsSize)
        pillHost.layoutSubtreeIfNeeded()
        XCTAssertEqual(pillHost.frame.size, MusicPlayerWindowCoordinator.lockScreenDoubleButtonsSize)
    }

    @MainActor
    func testMediaRemoteQueueHistoryMergingAndDeduplication() {
        let suiteName = "com.coolmac.test.music.mrhistory.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let backend = MockMusicPlayerBackend()
        let prevTrack = TrackSnapshot(
            title: "Prev Song",
            artist: "Artist C",
            album: "Album C",
            duration: 210,
            elapsed: 120,
            playbackState: .playing,
            sourceApp: .appleMusic
        )
        let currentTrack = TrackSnapshot(
            title: "Current Track",
            artist: "Artist A",
            album: "Album A",
            duration: 200,
            elapsed: 30,
            playbackState: .playing,
            sourceApp: .appleMusic
        )
        let upNext = [
            MusicQueueItem(id: "mr:next-1", title: "Next Song", artist: "Artist B", album: "Album B", duration: 180, sourceApp: .appleMusic, persistentID: "mr:next-1")
        ]
        let mrHistory = [
            MusicQueueItem(id: "mr:prev-1", title: "Prev Song", artist: "Artist C", album: "Album C", duration: 210, sourceApp: .appleMusic, persistentID: "mr:prev-1")
        ]

        let manager = MusicPlayerManager(
            backend: backend,
            lyricsFetcher: MockLyricsFetcher(state: .idle),
            userDefaults: defaults,
            storageKey: "test.music.mrhistory.settings",
            startPolling: false
        )
        manager.applyPollResult(MusicPollResult(track: prevTrack))
        manager.applyPollResult(MusicPollResult(track: currentTrack, queue: upNext, history: mrHistory))

        XCTAssertEqual(manager.queue.count, 1)
        XCTAssertEqual(manager.queue.first?.title, "Next Song")
        XCTAssertEqual(manager.recentlyPlayed.count, 1)
        XCTAssertEqual(manager.recentlyPlayed.first?.title, "Prev Song")
    }

    @MainActor
    func testLyricsOffsetPersistenceAndSmoothPauseDecay() {
        let suiteName = "com.coolmac.test.music.lyricsync.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let backend = MockMusicPlayerBackend()
        let playingTrack = TrackSnapshot(
            title: "十面埋伏",
            artist: "陳奕迅",
            album: "Live For Today",
            duration: 232,
            elapsed: 10.0,
            playbackState: .playing,
            sourceApp: .spotify
        )
        let manager = MusicPlayerManager(
            backend: backend,
            lyricsFetcher: MockLyricsFetcher(state: .idle),
            userDefaults: defaults,
            storageKey: "test.music.lyricsync.settings",
            startPolling: false
        )
        manager.applyPollResult(MusicPollResult(track: playingTrack))
        XCTAssertEqual(manager.effectiveLyricsElapsed, 10.0 + MusicPlayerManager.naturalLyricsLeadSeconds, accuracy: 0.05)

        manager.adjustLyricsOffset(by: 0.50)
        XCTAssertEqual(manager.currentLyricsOffset, 0.50, accuracy: 0.001)
        XCTAssertEqual(manager.effectiveLyricsElapsed, 10.5 + MusicPlayerManager.naturalLyricsLeadSeconds, accuracy: 0.05)

        let reloaded = MusicPlayerManager(
            backend: backend,
            lyricsFetcher: MockLyricsFetcher(state: .idle),
            userDefaults: defaults,
            storageKey: "test.music.lyricsync.settings",
            startPolling: false
        )
        reloaded.applyPollResult(MusicPollResult(track: playingTrack))
        XCTAssertEqual(reloaded.currentLyricsOffset, 0.50, accuracy: 0.001)

        // Step visuals while playing, then pause and verify smooth decay (not an abrupt 1-frame snap to 0.08)
        for _ in 0 ..< 8 { manager.stepVisuals() }
        let peakBeforePause = manager.waveformBands.max() ?? 0
        XCTAssertGreaterThan(peakBeforePause, 0.25)
        let pausedTrack = TrackSnapshot(
            title: "十面埋伏",
            artist: "陳奕迅",
            album: "Live For Today",
            duration: 232,
            elapsed: 10.5,
            playbackState: .paused,
            sourceApp: .spotify
        )
        manager.applyPollResult(MusicPollResult(track: pausedTrack))
        manager.stepVisuals()
        let afterOnePauseStep = manager.waveformBands.max() ?? 0
        XCTAssertLessThan(afterOnePauseStep, peakBeforePause)
        XCTAssertGreaterThan(afterOnePauseStep, 0.12)
    }

    func testLyricsCandidateScoringRejectsWrongSongAndRoutesChineseTracks() {
        // Chinese-titled Cantopop/Mandopop tracks route to Kugou first; English/JP/KR stay LRCLIB-first
        XCTAssertTrue(LRCLibLyricsFetcher.isLikelyChineseTrack(title: "青春頌", artist: "許廷鏗"))
        XCTAssertTrue(LRCLibLyricsFetcher.isLikelyChineseTrack(title: "K歌之王", artist: "陳奕迅"))
        XCTAssertFalse(LRCLibLyricsFetcher.isLikelyChineseTrack(title: "Bohemian Rhapsody", artist: "Queen"))
        XCTAssertFalse(LRCLibLyricsFetcher.isLikelyChineseTrack(title: "Lemon", artist: "米津玄師"))
        XCTAssertFalse(LRCLibLyricsFetcher.isLikelyChineseTrack(title: "ひまわりの約束", artist: "秦基博"))
        XCTAssertFalse(LRCLibLyricsFetcher.isLikelyChineseTrack(title: "강남스타일", artist: "PSY"))

        // Wrong title, wrong artist, >10s duration mismatch, or instrumental must be rejected (nil)
        let wrongSong = LRCLibLyricsFetcher.CandidateMetadata(
            trackName: "完全不同的歌",
            artistName: "許廷鏗",
            duration: 280,
            isSynced: true
        )
        XCTAssertNil(LRCLibLyricsFetcher.scoreCandidate(
            wrongSong,
            targetDuration: 280,
            expectedTitle: "青春頌",
            expectedArtist: "許廷鏗"
        ))

        let wrongArtist = LRCLibLyricsFetcher.CandidateMetadata(
            trackName: "青春頌",
            artistName: "陳奕迅",
            duration: 280,
            isSynced: true
        )
        XCTAssertNil(LRCLibLyricsFetcher.scoreCandidate(
            wrongArtist,
            targetDuration: 280,
            expectedTitle: "青春頌",
            expectedArtist: "許廷鏗"
        ))

        let wrongDuration = LRCLibLyricsFetcher.CandidateMetadata(
            trackName: "青春頌",
            artistName: "許廷鏗",
            duration: 259,
            isSynced: true
        )
        XCTAssertNil(LRCLibLyricsFetcher.scoreCandidate(
            wrongDuration,
            targetDuration: 280,
            expectedTitle: "青春頌",
            expectedArtist: "許廷鏗"
        ))

        let instrumental = LRCLibLyricsFetcher.CandidateMetadata(
            trackName: "青春頌 (伴奏)",
            artistName: "許廷鏗",
            duration: 280,
            isSynced: true
        )
        XCTAssertNil(LRCLibLyricsFetcher.scoreCandidate(
            instrumental,
            targetDuration: 280,
            expectedTitle: "青春頌",
            expectedArtist: "許廷鏗"
        ))

        // Exact studio match must strongly outscore Live or Mandarin-labeled variants
        let studioMatch = LRCLibLyricsFetcher.CandidateMetadata(
            trackName: "青春颂",
            artistName: "许廷铿",
            duration: 280.6,
            isSynced: true
        )
        let mandarinVariant = LRCLibLyricsFetcher.CandidateMetadata(
            trackName: "青春颂 (国语版)",
            artistName: "许廷铿",
            duration: 280.6,
            isSynced: true
        )
        let studioScore = LRCLibLyricsFetcher.scoreCandidate(
            studioMatch,
            targetDuration: 280,
            expectedTitle: "青春頌",
            expectedArtist: "許廷鏗"
        )
        let mandarinScore = LRCLibLyricsFetcher.scoreCandidate(
            mandarinVariant,
            targetDuration: 280,
            expectedTitle: "青春頌",
            expectedArtist: "許廷鏗"
        )
        XCTAssertNotNil(studioScore)
        XCTAssertGreaterThan(studioScore ?? 0, mandarinScore ?? 0)

        // Multi-script / prefix artist match (MC 張天賦 <-> 张天赋) and cross-script alias (許廷鏗 <-> Alfred Hui)
        let mcMatch = LRCLibLyricsFetcher.CandidateMetadata(
            trackName: "记忆棉",
            artistName: "张天赋",
            duration: 273.4,
            isSynced: true
        )
        XCTAssertNotNil(LRCLibLyricsFetcher.scoreCandidate(
            mcMatch,
            targetDuration: 274,
            expectedTitle: "記憶棉",
            expectedArtist: "MC 張天賦"
        ))

        let aliasMatch = LRCLibLyricsFetcher.CandidateMetadata(
            trackName: "青春頌",
            artistName: "Alfred Hui",
            duration: 280.5,
            isSynced: true
        )
        XCTAssertNotNil(LRCLibLyricsFetcher.scoreCandidate(
            aliasMatch,
            targetDuration: 280,
            expectedTitle: "青春頌",
            expectedArtist: "許廷鏗"
        ))
    }

    func testLyricsScriptConverterMatchesTrackMetadataScript() {
        XCTAssertEqual(
            LyricsScriptConverter.detectTrackScript(title: "記憶棉", artist: "MC 張天賦"),
            .traditionalChinese
        )
        XCTAssertEqual(
            LyricsScriptConverter.detectTrackScript(title: "青春頌", artist: "許廷鏗"),
            .traditionalChinese
        )
        XCTAssertEqual(
            LyricsScriptConverter.detectTrackScript(title: "晴天", artist: "周杰倫"),
            .traditionalChinese
        )

        let simplifiedSynced = LyricsState.synced([
            LyricLine(time: 10, text: "人抱着一张被")
        ])
        if case .synced(let convertedTrad) = LyricsScriptConverter.apply(
            simplifiedSynced,
            title: "記憶棉",
            artist: "MC 張天賦"
        ) {
            XCTAssertEqual(convertedTrad.map(\.text), ["人抱著一張被"])
        } else {
            XCTFail("Expected synced Traditional lyrics")
        }

        XCTAssertEqual(
            LyricsScriptConverter.detectTrackScript(
                title: "记忆棉",
                artist: "张天赋",
                appLanguage: .english,
                preferredLanguages: ["en-US"]
            ),
            .simplifiedChinese
        )
        let traditionalSynced = LyricsState.synced([
            LyricLine(time: 15, text: "若然現時士氣高昂")
        ])
        if case .synced(let convertedSimp) = LyricsScriptConverter.apply(
            traditionalSynced,
            title: "记忆棉",
            artist: "张天赋",
            appLanguage: .english,
            preferredLanguages: ["en-US"]
        ) {
            XCTAssertEqual(convertedSimp.map(\.text), ["若然现时士气高昂"])
        } else {
            XCTFail("Expected synced Simplified lyrics when no Chinese preference is set")
        }

        XCTAssertEqual(
            LyricsScriptConverter.detectTrackScript(
                title: "最好的安排",
                artist: "曲婉婷",
                album: "LLL",
                appLanguage: .english,
                preferredLanguages: ["en-US", "zh-Hant-HK"]
            ),
            .traditionalChinese
        )
        let neutralTrackLyrics = LyricsState.synced([
            LyricLine(time: 109, text: "冲刷干净这些年所有委屈"),
            LyricLine(time: 114, text: "他们说一切都是最好的安排")
        ])
        if case .synced(let convertedNeutral) = LyricsScriptConverter.apply(
            neutralTrackLyrics,
            title: "最好的安排",
            artist: "曲婉婷",
            album: "LLL",
            appLanguage: .english,
            preferredLanguages: ["en-US", "zh-Hant-HK"]
        ) {
            XCTAssertEqual(convertedNeutral.map(\.text), ["衝刷乾淨這些年所有委屈", "他們說一切都是最好的安排"])
        } else {
            XCTFail("Expected synced Traditional lyrics for script-neutral track with zh-Hant system fallback")
        }
        XCTAssertEqual(
            LyricsScriptConverter.detectTrackScript(
                title: "最好的安排",
                artist: "曲婉婷",
                appLanguage: .traditionalChinese,
                preferredLanguages: ["en-US"]
            ),
            .traditionalChinese
        )
        XCTAssertEqual(
            LyricsScriptConverter.detectTrackScript(
                title: "最好的安排",
                artist: "曲婉婷",
                appLanguage: .english,
                preferredLanguages: ["en-US", "zh-Hans-CN"]
            ),
            .simplifiedChinese
        )
        XCTAssertEqual(
            LyricsScriptConverter.detectTrackScript(
                title: "记忆棉",
                artist: "张天赋",
                appLanguage: .traditionalChinese,
                preferredLanguages: ["zh-Hant-HK"]
            ),
            .traditionalChinese
        )
        if case .synced(let convertedFromSimpTitle) = LyricsScriptConverter.apply(
            simplifiedSynced,
            title: "记忆棉",
            artist: "张天赋",
            appLanguage: .english,
            preferredLanguages: ["en-US", "zh-Hant-HK"]
        ) {
            XCTAssertEqual(convertedFromSimpTitle.map(\.text), ["人抱著一張被"])
        } else {
            XCTFail("Expected synced Traditional lyrics when macOS preferred language is zh-Hant even for Simplified title")
        }
        if case .synced(let convertedEnglishTitleChineseLyrics) = LyricsScriptConverter.apply(
            simplifiedSynced,
            title: "Love Song",
            artist: "Mandopop Artist",
            appLanguage: .english,
            preferredLanguages: ["en-US", "zh-Hant-HK"]
        ) {
            XCTAssertEqual(convertedEnglishTitleChineseLyrics.map(\.text), ["人抱著一張被"])
        } else {
            XCTFail("Expected Chinese lyrics under English title to follow zh-Hant preference")
        }
        XCTAssertEqual(
            LyricsScriptConverter.detectTrackScript(
                title: "晴天",
                artist: "",
                appLanguage: .english,
                preferredLanguages: ["en-US"]
            ),
            .original
        )
        XCTAssertEqual(
            LyricsScriptConverter.detectTrackScript(
                title: "一人之境",
                artist: "",
                appLanguage: .english,
                preferredLanguages: ["en-US"]
            ),
            .original
        )
        XCTAssertEqual(
            LyricsScriptConverter.detectTrackScript(
                title: "Bohemian Rhapsody",
                artist: "Queen",
                appLanguage: .traditionalChinese,
                preferredLanguages: ["zh-Hant-HK"]
            ),
            .original
        )
        XCTAssertEqual(
            LyricsScriptConverter.detectTrackScript(
                title: "ひまわりの約束",
                artist: "秦基博",
                appLanguage: .traditionalChinese,
                preferredLanguages: ["zh-Hant-HK"]
            ),
            .original
        )
        XCTAssertEqual(
            LyricsScriptConverter.detectTrackScript(
                title: "강남스타일",
                artist: "PSY",
                appLanguage: .traditionalChinese,
                preferredLanguages: ["zh-Hant-HK"]
            ),
            .original
        )

        let japaneseLine = "夢ならばどれほどよかったでしょう"
        XCTAssertEqual(
            LyricsScriptConverter.convertText(japaneseLine, target: .traditionalChinese),
            japaneseLine
        )
        XCTAssertEqual(
            LyricsScriptConverter.convertText(japaneseLine, target: .simplifiedChinese),
            japaneseLine
        )
        XCTAssertEqual(
            LyricsScriptConverter.apply(
                .plain("人抱着一张被"),
                title: "一人之境",
                artist: "",
                appLanguage: .english,
                preferredLanguages: ["en-US"]
            ),
            .plain("人抱着一张被")
        )
    }

    func testYouTubeBrowserAndMediaRemoteResolution() {
        XCTAssertEqual(
            MacOSMusicPlayerBackend.cleanBrowserYouTubeTitle("(163) 【HDR10】你的设备能撑住吗？影视飓风年度样片 - YouTube"),
            "【HDR10】你的设备能撑住吗？影视飓风年度样片"
        )
        XCTAssertEqual(
            MacOSMusicPlayerBackend.cleanBrowserYouTubeTitle("(4) Midnight City - YouTube Music"),
            "Midnight City"
        )
        XCTAssertEqual(
            MacOSMusicPlayerBackend.cleanBrowserYouTubeTitle("Normal Video (2026) - YouTube"),
            "Normal Video (2026)"
        )

        XCTAssertEqual(MusicSourceApp.from(bundleIdentifier: "app.zen-browser.zen"), .browser)
        XCTAssertEqual(MacOSMusicPlayerBackend.sourceApp(forBundleID: "app.zen-browser.zen"), .browser)
        XCTAssertEqual(MacOSMusicPlayerBackend.sourceApp(forBundleID: "com.vivaldi.Vivaldi"), .browser)
        XCTAssertEqual(MacOSMusicPlayerBackend.sourceApp(forBundleID: "com.operasoftware.Opera"), .browser)

        let artwork = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        let browserHit = MusicPollResult(track: TrackSnapshot(
            title: "(163) 【HDR10】你的设备能撑住吗？影视飓风年度样片 - YouTube",
            artist: "YouTube",
            album: "Google Chrome",
            duration: 0,
            elapsed: 0,
            playbackState: .paused,
            sourceApp: .youtube
        ))

        for state in [PlaybackState.paused, PlaybackState.playing] {
            let mediaRemoteHit = MusicPollResult(
                track: TrackSnapshot(
                    title: "【HDR10】你的设备能撑住吗？影视飓风年度样片",
                    artist: "Mediastorm影视飓风",
                    album: "",
                    duration: 259.66,
                    elapsed: 7.98,
                    playbackState: state,
                    sourceApp: .browser
                ),
                artworkData: artwork
            )
            let resolved = MacOSMusicPlayerBackend.resolveBrowserAndMediaRemote(
                browserResult: browserHit,
                mediaRemoteResult: mediaRemoteHit
            )
            XCTAssertNil(resolved.browser)
            XCTAssertEqual(resolved.mediaRemote?.track.sourceApp, .youtube)
            XCTAssertEqual(resolved.mediaRemote?.track.title, "【HDR10】你的设备能撑住吗？影视飓风年度样片")
            XCTAssertEqual(resolved.mediaRemote?.track.artist, "Mediastorm影视飓风")
            XCTAssertEqual(resolved.mediaRemote?.track.duration ?? 0, 259.66, accuracy: 0.01)
            XCTAssertEqual(resolved.mediaRemote?.track.elapsed ?? 0, 7.98, accuracy: 0.01)
            XCTAssertEqual(resolved.mediaRemote?.track.playbackState, state)
            XCTAssertEqual(resolved.mediaRemote?.artworkData, artwork)

            let primary = MacOSMusicPlayerBackend.selectPrimaryResult(
                spotify: nil,
                appleMusic: nil,
                mediaRemote: resolved.mediaRemote,
                browser: resolved.browser
            )
            XCTAssertEqual(primary.track.sourceApp, .youtube)
            XCTAssertEqual(primary.track.playbackState, state)
            XCTAssertEqual(primary.artworkData, artwork)
        }

        let soloSynthetic = MacOSMusicPlayerBackend.resolveBrowserAndMediaRemote(
            browserResult: MusicPollResult(track: TrackSnapshot(
                title: "(12) Solo Tab - YouTube",
                artist: "YouTube",
                duration: 0,
                elapsed: 0,
                playbackState: .playing,
                sourceApp: .youtube
            )),
            mediaRemoteResult: nil
        )
        XCTAssertNil(soloSynthetic.mediaRemote)
        XCTAssertEqual(soloSynthetic.browser?.track.title, "Solo Tab")
        XCTAssertEqual(soloSynthetic.browser?.track.playbackState, .paused)

        let realMediaRemote = MusicPollResult(
            track: TrackSnapshot(
                title: "Real Native Track",
                artist: "Real Artist",
                duration: 210,
                elapsed: 45,
                playbackState: .paused,
                sourceApp: .other
            ),
            artworkData: artwork
        )
        let primaryWithSynthetic = MacOSMusicPlayerBackend.selectPrimaryResult(
            spotify: nil,
            appleMusic: nil,
            mediaRemote: realMediaRemote,
            browser: soloSynthetic.browser
        )
        XCTAssertEqual(primaryWithSynthetic.track.title, "Real Native Track")
        XCTAssertEqual(primaryWithSynthetic.track.duration, 210, accuracy: 0.01)
    }

    @MainActor
    func testMusicPlayerSeekByRelativeDeltaClampsAndCoalesces() {
        let suiteName = "com.coolmac.tests.music.seekby.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let backend = MockMusicPlayerBackend()
        let manager = MusicPlayerManager(
            backend: backend,
            lyricsFetcher: MockLyricsFetcher(state: .idle),
            userDefaults: defaults,
            storageKey: "test.music.seekby.settings",
            startPolling: false
        )
        defer { manager.shutdown() }

        let videoTrack = TrackSnapshot(
            title: "Demo Video",
            artist: "Channel",
            duration: 100,
            elapsed: 40,
            playbackState: .paused,
            sourceApp: .youtube
        )
        manager.applyPollResult(MusicPollResult(track: videoTrack))

        manager.seekBy(deltaSeconds: 5)
        let leadingExp = expectation(description: "leading-edge seek dispatched immediately")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.015) { leadingExp.fulfill() }
        wait(for: [leadingExp], timeout: 1.0)
        let leadingCommands = backend.recordedCommands.compactMap { cmd, src -> (TimeInterval, MusicSourceApp)? in
            if case let .seek(seconds) = cmd { return (seconds, src) }
            return nil
        }
        XCTAssertEqual(leadingCommands.count, 1)
        XCTAssertEqual(leadingCommands.first?.0 ?? -1, 45, accuracy: 0.1)
        XCTAssertEqual(leadingCommands.first?.1, .youtube)

        manager.seekBy(deltaSeconds: 5)
        manager.seekBy(deltaSeconds: 5)
        XCTAssertEqual(manager.liveElapsed, 55, accuracy: 0.1)
        XCTAssertEqual(manager.track.elapsed, 55, accuracy: 0.1)

        let coalesceExp = expectation(description: "trailing flush seek dispatched")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { coalesceExp.fulfill() }
        wait(for: [coalesceExp], timeout: 1.0)

        let seekCommands = backend.recordedCommands.compactMap { cmd, src -> (TimeInterval, MusicSourceApp)? in
            if case let .seek(seconds) = cmd { return (seconds, src) }
            return nil
        }
        XCTAssertGreaterThanOrEqual(seekCommands.count, 2)
        XCTAssertLessThanOrEqual(seekCommands.count, 3)
        XCTAssertEqual(seekCommands.last?.0 ?? -1, 55, accuracy: 0.1)
        XCTAssertEqual(seekCommands.last?.1, .youtube)

        manager.seekBy(deltaSeconds: 80)
        XCTAssertEqual(manager.liveElapsed, 100, accuracy: 0.1)
        let upperExp = expectation(description: "upper clamped seek dispatched")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { upperExp.fulfill() }
        wait(for: [upperExp], timeout: 1.0)
        if case let .seek(upperSeconds)? = backend.recordedCommands.last?.0 {
            XCTAssertEqual(upperSeconds, 100, accuracy: 0.1)
        } else {
            XCTFail("Expected upper-clamped seek command")
        }

        manager.seekBy(deltaSeconds: -150)
        XCTAssertEqual(manager.liveElapsed, 0, accuracy: 0.1)
        let lowerExp = expectation(description: "lower clamped seek dispatched")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { lowerExp.fulfill() }
        wait(for: [lowerExp], timeout: 1.0)
        if case let .seek(lowerSeconds)? = backend.recordedCommands.last?.0 {
            XCTAssertEqual(lowerSeconds, 0, accuracy: 0.1)
        } else {
            XCTFail("Expected lower-clamped seek command")
        }

        let coldBackend = MockMusicPlayerBackend()
        coldBackend.nextPollResult = MusicPollResult(track: TrackSnapshot(
            title: "Cold Track",
            artist: "Artist",
            duration: 120,
            elapsed: 20,
            playbackState: .paused,
            sourceApp: .spotify
        ))
        let coldManager = MusicPlayerManager(
            backend: coldBackend,
            lyricsFetcher: MockLyricsFetcher(state: .idle),
            userDefaults: defaults,
            storageKey: "test.music.seekby.cold",
            startPolling: false
        )
        defer { coldManager.shutdown() }
        XCTAssertFalse(coldManager.track.hasTrack)

        coldManager.seekBy(deltaSeconds: 5)
        coldManager.seekBy(deltaSeconds: 5)
        let coldExp = expectation(description: "cold seek polls and dispatches")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { coldExp.fulfill() }
        wait(for: [coldExp], timeout: 1.0)

        if case let .seek(coldTarget)? = coldBackend.recordedCommands.last?.0 {
            XCTAssertEqual(coldTarget, 30, accuracy: 0.1)
            XCTAssertEqual(coldBackend.recordedCommands.last?.1, .spotify)
        } else {
            XCTFail("Expected cold-path seek command after polling")
        }
    }

    func testMusicPlayerSeekByFractionScalesWithDurationAndFallsBack() {
        let suiteName = "com.coolmac.tests.music.seekfraction.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let backend = MockMusicPlayerBackend()
        let manager = MusicPlayerManager(
            backend: backend,
            lyricsFetcher: MockLyricsFetcher(state: .idle),
            userDefaults: defaults,
            storageKey: "test.music.seekfraction.settings",
            startPolling: false
        )
        defer { manager.shutdown() }

        manager.applyPollResult(MusicPollResult(track: TrackSnapshot(
            title: "Song",
            artist: "Artist",
            duration: 200,
            elapsed: 40,
            playbackState: .paused,
            sourceApp: .appleMusic
        )))

        manager.seekBy(fraction: 0.006, fallbackSeconds: 2.0)
        manager.seekBy(fraction: 0.006, fallbackSeconds: 2.0)
        manager.seekBy(fraction: 0.006, fallbackSeconds: 2.0)
        XCTAssertEqual(manager.liveElapsed, 43.6, accuracy: 0.05)
        XCTAssertEqual(manager.track.elapsed, 43.6, accuracy: 0.05)

        let warmExp = expectation(description: "coalesced proportional seek dispatched")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { warmExp.fulfill() }
        wait(for: [warmExp], timeout: 1.0)

        let seekCommands = backend.recordedCommands.compactMap { cmd, src -> (TimeInterval, MusicSourceApp)? in
            if case let .seek(seconds) = cmd { return (seconds, src) }
            return nil
        }
        XCTAssertEqual(seekCommands.count, 2)
        XCTAssertEqual(seekCommands.first?.0 ?? -1, 41.2, accuracy: 0.05)
        XCTAssertEqual(seekCommands.last?.0 ?? -1, 43.6, accuracy: 0.05)
        XCTAssertEqual(seekCommands.last?.1, .appleMusic)

        manager.seekBy(fraction: 0.9, fallbackSeconds: 2.0)
        XCTAssertEqual(manager.liveElapsed, 200, accuracy: 0.05)
        manager.seekBy(fraction: -1.5, fallbackSeconds: -2.0)
        XCTAssertEqual(manager.liveElapsed, 0, accuracy: 0.05)

        manager.applyPollResult(MusicPollResult(track: TrackSnapshot(
            title: "Live Stream",
            artist: "Channel",
            duration: 0,
            elapsed: 10,
            playbackState: .paused,
            sourceApp: .youtube
        )))
        manager.seekBy(fraction: 0.006, fallbackSeconds: 2.0)
        XCTAssertEqual(manager.liveElapsed, 12.0, accuracy: 0.05)

        let coldBackend = MockMusicPlayerBackend()
        coldBackend.nextPollResult = MusicPollResult(track: TrackSnapshot(
            title: "Long Video",
            artist: "Creator",
            duration: 1000,
            elapsed: 100,
            playbackState: .paused,
            sourceApp: .youtube
        ))
        let coldManager = MusicPlayerManager(
            backend: coldBackend,
            lyricsFetcher: MockLyricsFetcher(state: .idle),
            userDefaults: defaults,
            storageKey: "test.music.seekfraction.cold",
            startPolling: false
        )
        defer { coldManager.shutdown() }

        coldManager.seekBy(fraction: 0.006, fallbackSeconds: 2.0)
        coldManager.seekBy(fraction: 0.006, fallbackSeconds: 2.0)
        let coldExp = expectation(description: "cold proportional seek dispatched")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.30) { coldExp.fulfill() }
        wait(for: [coldExp], timeout: 1.0)

        if case let .seek(coldTarget)? = coldBackend.recordedCommands.last?.0 {
            XCTAssertEqual(coldTarget, 112.0, accuracy: 0.05)
            XCTAssertEqual(coldBackend.recordedCommands.last?.1, .youtube)
        } else {
            XCTFail("Expected cold-path proportional seek command")
        }

        let coldUnknownBackend = MockMusicPlayerBackend()
        coldUnknownBackend.nextPollResult = MusicPollResult(track: TrackSnapshot(
            title: "Unknown Duration",
            artist: "Creator",
            duration: 0,
            elapsed: 10,
            playbackState: .paused,
            sourceApp: .spotify
        ))
        let coldUnknownManager = MusicPlayerManager(
            backend: coldUnknownBackend,
            lyricsFetcher: MockLyricsFetcher(state: .idle),
            userDefaults: defaults,
            storageKey: "test.music.seekfraction.cold.unknown",
            startPolling: false
        )
        defer { coldUnknownManager.shutdown() }

        coldUnknownManager.seekBy(fraction: 0.006, fallbackSeconds: 2.0)
        coldUnknownManager.seekBy(fraction: 0.006, fallbackSeconds: 2.0)
        let coldUnknownExp = expectation(description: "cold fallback seek dispatched")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.30) { coldUnknownExp.fulfill() }
        wait(for: [coldUnknownExp], timeout: 1.0)

        if case let .seek(coldFallbackTarget)? = coldUnknownBackend.recordedCommands.last?.0 {
            XCTAssertEqual(coldFallbackTarget, 14.0, accuracy: 0.05)
            XCTAssertEqual(coldUnknownBackend.recordedCommands.last?.1, .spotify)
        } else {
            XCTFail("Expected cold-path fallback seek command")
        }
    }

    @MainActor
    func testMusicPlayerSeekByContinuousDragStreamsLiveThrottledUpdates() {
        let suiteName = "com.coolmac.tests.music.seekdrag.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let backend = MockMusicPlayerBackend()
        let manager = MusicPlayerManager(
            backend: backend,
            lyricsFetcher: MockLyricsFetcher(state: .idle),
            userDefaults: defaults,
            storageKey: "test.music.seekdrag.settings",
            startPolling: false
        )
        defer { manager.shutdown() }

        manager.applyPollResult(MusicPollResult(track: TrackSnapshot(
            title: "Long Video",
            artist: "Channel",
            duration: 300,
            elapsed: 30,
            playbackState: .playing,
            sourceApp: .youtube
        )))

        let dragDone = expectation(description: "continuous drag finished")
        let stepCount = 9
        for i in 0..<stepCount {
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(i * 15)) {
                manager.seekBy(fraction: 0.01, fallbackSeconds: 1.8)
                if i == stepCount - 1 {
                    dragDone.fulfill()
                }
            }
        }
        wait(for: [dragDone], timeout: 1.0)

        let midDragSeeks = backend.recordedCommands.compactMap { cmd, _ -> TimeInterval? in
            if case let .seek(seconds) = cmd { return seconds }
            return nil
        }
        XCTAssertGreaterThanOrEqual(midDragSeeks.count, 2, "Expected live throttled seeks during continuous 120ms drag")

        let flushDone = expectation(description: "trailing flush completed")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { flushDone.fulfill() }
        wait(for: [flushDone], timeout: 1.0)

        let allSeeks = backend.recordedCommands.compactMap { cmd, _ -> TimeInterval? in
            if case let .seek(seconds) = cmd { return seconds }
            return nil
        }
        XCTAssertGreaterThanOrEqual(allSeeks.count, 3)
        XCTAssertEqual(allSeeks.last ?? -1, 57.0, accuracy: 0.1)
    }
}
