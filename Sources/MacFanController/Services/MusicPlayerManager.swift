import AppKit
import AudioToolbox
import CoreAudio
import CoreImage
import Foundation
import Observation

public enum SystemAudioVolumeControl {
    public static func defaultOutputDeviceID() -> AudioDeviceID {
        var deviceID = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &addr,
            0,
            nil,
            &size,
            &deviceID
        )
        return status == noErr ? deviceID : AudioDeviceID(kAudioObjectUnknown)
    }

    public static func readVolume(deviceID: AudioDeviceID? = nil) -> (volume: Double, isMuted: Bool) {
        let dev = deviceID ?? defaultOutputDeviceID()
        guard dev != kAudioObjectUnknown else { return (0.5, false) }

        var volumeScalar: Float32 = 0.5
        var volSize = UInt32(MemoryLayout<Float32>.size)
        var vmAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(dev, &vmAddr),
           AudioObjectGetPropertyData(dev, &vmAddr, 0, nil, &volSize, &volumeScalar) == noErr {
            // Read virtual main volume
        } else {
            for channel: UInt32 in [0, 1, 2] {
                var chAddr = AudioObjectPropertyAddress(
                    mSelector: kAudioDevicePropertyVolumeScalar,
                    mScope: kAudioDevicePropertyScopeOutput,
                    mElement: channel
                )
                if AudioObjectHasProperty(dev, &chAddr),
                   AudioObjectGetPropertyData(dev, &chAddr, 0, nil, &volSize, &volumeScalar) == noErr {
                    break
                }
            }
        }

        var mutedVal: UInt32 = 0
        var muteSize = UInt32(MemoryLayout<UInt32>.size)
        var muteAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(dev, &muteAddr) {
            _ = AudioObjectGetPropertyData(dev, &muteAddr, 0, nil, &muteSize, &mutedVal)
        } else {
            var ch1Mute = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyMute,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: 1
            )
            if AudioObjectHasProperty(dev, &ch1Mute) {
                _ = AudioObjectGetPropertyData(dev, &ch1Mute, 0, nil, &muteSize, &mutedVal)
            }
        }

        let clamped = min(max(Double(volumeScalar), 0.0), 1.0)
        return (clamped, mutedVal != 0)
    }

    @discardableResult
    public static func setVolume(_ volume: Double, unmuteIfPositive: Bool = true) -> (volume: Double, isMuted: Bool) {
        let dev = defaultOutputDeviceID()
        let clamped = min(max(volume.isFinite ? volume : 0.5, 0.0), 1.0)
        guard dev != kAudioObjectUnknown else { return (clamped, clamped <= 0.001) }

        var scalar = Float32(clamped)
        let volSize = UInt32(MemoryLayout<Float32>.size)
        var vmAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var settable: DarwinBoolean = false
        if AudioObjectHasProperty(dev, &vmAddr),
           AudioObjectIsPropertySettable(dev, &vmAddr, &settable) == noErr,
           settable.boolValue {
            _ = AudioObjectSetPropertyData(dev, &vmAddr, 0, nil, volSize, &scalar)
        } else {
            for channel: UInt32 in [0, 1, 2] {
                var chAddr = AudioObjectPropertyAddress(
                    mSelector: kAudioDevicePropertyVolumeScalar,
                    mScope: kAudioDevicePropertyScopeOutput,
                    mElement: channel
                )
                var chSettable: DarwinBoolean = false
                if AudioObjectHasProperty(dev, &chAddr),
                   AudioObjectIsPropertySettable(dev, &chAddr, &chSettable) == noErr,
                   chSettable.boolValue {
                    _ = AudioObjectSetPropertyData(dev, &chAddr, 0, nil, volSize, &scalar)
                }
            }
        }

        if unmuteIfPositive && clamped > 0.001 {
            setMute(false, on: dev)
        }
        return readVolume(deviceID: dev)
    }

    @discardableResult
    public static func toggleMute() -> (volume: Double, isMuted: Bool) {
        let dev = defaultOutputDeviceID()
        guard dev != kAudioObjectUnknown else { return (0.5, false) }
        let current = readVolume(deviceID: dev)
        setMute(!current.isMuted, on: dev)
        return readVolume(deviceID: dev)
    }

    private static func setMute(_ muted: Bool, on dev: AudioDeviceID) {
        var val: UInt32 = muted ? 1 : 0
        let size = UInt32(MemoryLayout<UInt32>.size)
        for element: UInt32 in [kAudioObjectPropertyElementMain, 1, 2] {
            var muteAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyMute,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: element
            )
            var settable: DarwinBoolean = false
            if AudioObjectHasProperty(dev, &muteAddr),
               AudioObjectIsPropertySettable(dev, &muteAddr, &settable) == noErr,
               settable.boolValue {
                _ = AudioObjectSetPropertyData(dev, &muteAddr, 0, nil, size, &val)
                if element == kAudioObjectPropertyElementMain { break }
            }
        }
    }
}

@Observable
public final class MusicPlaybackVisualState: @unchecked Sendable {
    public var waveformBands: [Double] = Array(repeating: 0.08, count: 16)
    public var soundGlowStrength: Double = 0.0
    public var liveElapsed: TimeInterval = 0

    public init() {}
}

public protocol MusicLyricsFetching: Sendable {
    func fetchLyrics(title: String, artist: String, album: String, duration: TimeInterval) async -> LyricsState
}

public struct LRCLibLyricsFetcher: MusicLyricsFetching {
    public init() {}

    public struct CandidateMetadata: Sendable, Equatable {
        public let trackName: String
        public let artistName: String
        public let albumName: String
        public let duration: Double?
        public let isSynced: Bool
        public let providerBonus: Double

        public init(
            trackName: String,
            artistName: String,
            albumName: String = "",
            duration: Double? = nil,
            isSynced: Bool = true,
            providerBonus: Double = 0
        ) {
            self.trackName = trackName
            self.artistName = artistName
            self.albumName = albumName
            self.duration = duration
            self.isSynced = isSynced
            self.providerBonus = providerBonus
        }
    }

    private struct LRCLibResponse: Decodable {
        let id: Int?
        let trackName: String?
        let artistName: String?
        let albumName: String?
        let duration: Double?
        let syncedLyrics: String?
        let plainLyrics: String?
    }

    private struct KugouSearchResponse: Decodable {
        let candidates: [KugouCandidate]?
    }

    private struct KugouCandidate: Decodable {
        let id: String?
        let accesskey: String?
        let song: String?
        let singer: String?
        let duration: Double?
        let score: Int?
    }

    private struct KugouDownloadResponse: Decodable {
        let content: String?
    }

    public func fetchLyrics(title: String, artist: String, album: String, duration: TimeInterval) async -> LyricsState {
        let rawTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawArtist = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rawTitle.isEmpty else {
            return .unavailable
        }

        let cleanTitle = Self.normalizeQueryString(rawTitle)
        let cleanArtist = Self.isPlaceholderArtist(rawArtist) ? "" : Self.normalizeQueryString(rawArtist)
        let cleanAlbum = Self.isPlaceholderArtist(album) ? "" : album.trimmingCharacters(in: .whitespacesAndNewlines)
        var plainFallback: LyricsState?

        func accept(_ candidate: LyricsState?) -> LyricsState? {
            guard let candidate else { return nil }
            if case .synced = candidate { return candidate }
            if plainFallback == nil, case .plain = candidate { plainFallback = candidate }
            return nil
        }

        // Chinese-titled tracks (Cantopop / Mandopop) frequently have mis-tagged or
        // cross-language (e.g. Mandarin under Cantonese album) entries on LRCLIB.
        // Query Kugou first for Chinese titles and fall back to LRCLIB.
        let preferKugouFirst = Self.isLikelyChineseTrack(title: rawTitle, artist: rawArtist)
        if preferKugouFirst {
            if let synced = accept(await fetchFromKugou(
                rawTitle: rawTitle,
                rawArtist: rawArtist,
                cleanTitle: cleanTitle,
                cleanArtist: cleanArtist,
                cleanAlbum: cleanAlbum,
                duration: duration
            )) {
                return LyricsScriptConverter.apply(synced, title: rawTitle, artist: rawArtist, album: cleanAlbum)
            }
        }

        if let synced = accept(await fetchFromLRCLib(
            rawTitle: rawTitle,
            rawArtist: rawArtist,
            cleanTitle: cleanTitle,
            cleanArtist: cleanArtist,
            cleanAlbum: cleanAlbum,
            duration: duration,
            plainFallback: &plainFallback
        )) {
            return LyricsScriptConverter.apply(synced, title: rawTitle, artist: rawArtist, album: cleanAlbum)
        }

        if !preferKugouFirst {
            if let synced = accept(await fetchFromKugou(
                rawTitle: rawTitle,
                rawArtist: rawArtist,
                cleanTitle: cleanTitle,
                cleanArtist: cleanArtist,
                cleanAlbum: cleanAlbum,
                duration: duration
            )) {
                return LyricsScriptConverter.apply(synced, title: rawTitle, artist: rawArtist, album: cleanAlbum)
            }
        }

        return LyricsScriptConverter.apply(plainFallback ?? .unavailable, title: rawTitle, artist: rawArtist, album: cleanAlbum)
    }

    private func fetchFromLRCLib(
        rawTitle: String,
        rawArtist: String,
        cleanTitle: String,
        cleanArtist: String,
        cleanAlbum: String,
        duration: TimeInterval,
        plainFallback: inout LyricsState?
    ) async -> LyricsState? {
        func accept(_ candidate: LyricsState?) -> LyricsState? {
            guard let candidate else { return nil }
            if case .synced = candidate { return candidate }
            if plainFallback == nil, case .plain = candidate { plainFallback = candidate }
            return nil
        }

        // 1. Exact /api/get when both title and real artist exist
        if !rawArtist.isEmpty && !Self.isPlaceholderArtist(rawArtist) {
            if let synced = accept(await fetchExact(title: rawTitle, artist: rawArtist, album: cleanAlbum, duration: duration)) {
                return synced
            }
            if cleanTitle != rawTitle || cleanArtist != rawArtist {
                if let synced = accept(await fetchExact(title: cleanTitle, artist: cleanArtist, album: cleanAlbum, duration: duration)) {
                    return synced
                }
            }
        }

        // 2. Fallback to /api/search with structured track_name + artist_name
        if !cleanArtist.isEmpty {
            if let synced = accept(await fetchSearch(items: [
                URLQueryItem(name: "track_name", value: cleanTitle),
                URLQueryItem(name: "artist_name", value: cleanArtist)
            ], targetDuration: duration, expectedTitle: rawTitle, expectedArtist: cleanArtist, expectedAlbum: cleanAlbum)) {
                return synced
            }
        }

        // 3. Broad fallback to /api/search?q=...
        let broadQuery = cleanArtist.isEmpty ? cleanTitle : "\(cleanTitle) \(cleanArtist)"
        if let synced = accept(await fetchSearch(items: [
            URLQueryItem(name: "q", value: broadQuery)
        ], targetDuration: duration, expectedTitle: rawTitle, expectedArtist: cleanArtist, expectedAlbum: cleanAlbum)) {
            return synced
        }

        // 4. Traditional-to-Simplified CJK fallback
        let simpTitle = Self.toSimplifiedChinese(cleanTitle)
        let simpArtist = Self.toSimplifiedChinese(cleanArtist)
        let simpAlbum = Self.toSimplifiedChinese(cleanAlbum)
        if simpTitle != cleanTitle || simpArtist != cleanArtist {
            if !simpArtist.isEmpty {
                if let synced = accept(await fetchSearch(items: [
                    URLQueryItem(name: "track_name", value: simpTitle),
                    URLQueryItem(name: "artist_name", value: simpArtist)
                ], targetDuration: duration, expectedTitle: rawTitle, expectedArtist: cleanArtist, expectedAlbum: simpAlbum)) {
                    return synced
                }
            }
            let simpBroad = simpArtist.isEmpty ? simpTitle : "\(simpTitle) \(simpArtist)"
            if let synced = accept(await fetchSearch(items: [
                URLQueryItem(name: "q", value: simpBroad)
            ], targetDuration: duration, expectedTitle: rawTitle, expectedArtist: cleanArtist, expectedAlbum: simpAlbum)) {
                return synced
            }
        }

        // 5. Title-only fallback for CJK/browser titles that embed artist in title
        if !cleanArtist.isEmpty && broadQuery != cleanTitle {
            if let synced = accept(await fetchSearch(items: [
                URLQueryItem(name: "q", value: cleanTitle)
            ], targetDuration: duration, expectedTitle: rawTitle, expectedArtist: cleanArtist, expectedAlbum: cleanAlbum)) {
                return synced
            }
        }

        return nil
    }

    private func fetchFromKugou(
        rawTitle: String,
        rawArtist: String,
        cleanTitle: String,
        cleanArtist: String,
        cleanAlbum: String,
        duration: TimeInterval
    ) async -> LyricsState? {
        let simpTitle = Self.toSimplifiedChinese(cleanTitle)
        let simpArtist = Self.toSimplifiedChinese(cleanArtist)
        let scriptTarget = LyricsScriptConverter.detectTrackScript(title: rawTitle, artist: rawArtist, album: cleanAlbum)

        var keywords: [String] = []
        func appendKeyword(_ value: String) {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, !keywords.contains(trimmed) else { return }
            keywords.append(trimmed)
        }

        if !cleanArtist.isEmpty {
            appendKeyword("\(cleanArtist) - \(cleanTitle)")
            if simpTitle != cleanTitle || simpArtist != cleanArtist {
                appendKeyword("\(simpArtist) - \(simpTitle)")
            }
            let cjkOnlyArtist = Self.extractHanOnly(from: simpArtist)
            if !cjkOnlyArtist.isEmpty && cjkOnlyArtist != simpArtist {
                appendKeyword("\(cjkOnlyArtist) - \(simpTitle)")
            }
        } else {
            appendKeyword(cleanTitle)
            if simpTitle != cleanTitle {
                appendKeyword(simpTitle)
            }
        }

        var bestScored: [(candidate: KugouCandidate, score: Double)] = []
        var seenKeys = Set<String>()

        for keyword in keywords {
            let candidates = await searchKugou(keyword: keyword, duration: duration)
            for item in candidates {
                guard let id = item.id, !id.isEmpty,
                      let accesskey = item.accesskey, !accesskey.isEmpty else { continue }
                let dedupeKey = "\(id):\(accesskey)"
                guard seenKeys.insert(dedupeKey).inserted else { continue }

                let itemSong = item.song ?? ""
                let itemSinger = item.singer ?? ""
                let durationSeconds = item.duration.map { $0 / 1000.0 }
                var bonus = Double(item.score ?? 0) * 0.25
                switch scriptTarget {
                case .traditionalChinese:
                    let isTrad = Self.toSimplifiedChinese(itemSong) != itemSong || Self.toSimplifiedChinese(itemSinger) != itemSinger
                    if isTrad { bonus += 12.0 }
                case .simplifiedChinese:
                    let isSimp = Self.toSimplifiedChinese(itemSong) == itemSong && Self.toSimplifiedChinese(itemSinger) == itemSinger
                    if isSimp { bonus += 12.0 }
                case .original:
                    break
                }
                let meta = CandidateMetadata(
                    trackName: itemSong,
                    artistName: itemSinger,
                    albumName: "",
                    duration: durationSeconds,
                    isSynced: true,
                    providerBonus: bonus
                )
                if let score = Self.scoreCandidate(
                    meta,
                    targetDuration: duration,
                    expectedTitle: rawTitle,
                    expectedArtist: cleanArtist,
                    expectedAlbum: cleanAlbum
                ) {
                    bestScored.append((item, score))
                }
            }
            // Stop early if we already found a high-confidence studio match (exact title/artist + close duration)
            if let top = bestScored.max(by: { $0.score < $1.score }), top.score >= 220.0 {
                break
            }
        }

        let ordered = bestScored.sorted { $0.score > $1.score }
        for entry in ordered.prefix(3) {
            guard let id = entry.candidate.id, let accesskey = entry.candidate.accesskey else { continue }
            if let lrc = await downloadKugouLRC(id: id, accesskey: accesskey) {
                let lines = LRCParser.parse(lrc)
                if !lines.isEmpty {
                    return .synced(lines)
                }
            }
        }
        return nil
    }

    private func searchKugou(keyword: String, duration: TimeInterval) async -> [KugouCandidate] {
        var components = URLComponents(string: "https://krcs.kugou.com/search")
        var items = [
            URLQueryItem(name: "ver", value: "1"),
            URLQueryItem(name: "man", value: "yes"),
            URLQueryItem(name: "client", value: "mobi"),
            URLQueryItem(name: "keyword", value: keyword)
        ]
        if duration > 1 {
            items.append(URLQueryItem(name: "duration", value: String(Int((duration * 1000.0).rounded()))))
        }
        components?.queryItems = items
        guard let url = components?.url else { return [] }

        var request = URLRequest(url: url)
        request.timeoutInterval = 5
        request.setValue("CoolMac/1.6 (https://coolmac.pages.dev)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                return []
            }
            let decoded = try JSONDecoder().decode(KugouSearchResponse.self, from: data)
            return decoded.candidates ?? []
        } catch {
            return []
        }
    }

    private func downloadKugouLRC(id: String, accesskey: String) async -> String? {
        var components = URLComponents(string: "https://lyrics.kugou.com/download")
        components?.queryItems = [
            URLQueryItem(name: "ver", value: "1"),
            URLQueryItem(name: "client", value: "pc"),
            URLQueryItem(name: "id", value: id),
            URLQueryItem(name: "accesskey", value: accesskey),
            URLQueryItem(name: "fmt", value: "lrc"),
            URLQueryItem(name: "charset", value: "utf8")
        ]
        guard let url = components?.url else { return nil }

        var request = URLRequest(url: url)
        request.timeoutInterval = 5
        request.setValue("CoolMac/1.6 (https://coolmac.pages.dev)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                return nil
            }
            let decoded = try JSONDecoder().decode(KugouDownloadResponse.self, from: data)
            guard let encoded = decoded.content, !encoded.isEmpty,
                  let rawData = Data(base64Encoded: encoded, options: .ignoreUnknownCharacters),
                  let text = String(data: rawData, encoding: .utf8) else {
                return nil
            }
            return text
        } catch {
            return nil
        }
    }

    private func fetchExact(title: String, artist: String, album: String, duration: TimeInterval) async -> LyricsState? {
        var components = URLComponents(string: "https://lrclib.net/api/get")
        var items = [
            URLQueryItem(name: "track_name", value: title),
            URLQueryItem(name: "artist_name", value: artist)
        ]
        if !album.isEmpty {
            items.append(URLQueryItem(name: "album_name", value: album))
        }
        if duration > 1 {
            items.append(URLQueryItem(name: "duration", value: String(Int(duration.rounded()))))
        }
        components?.queryItems = items
        guard let url = components?.url else { return nil }

        var request = URLRequest(url: url)
        request.timeoutInterval = 6
        request.setValue("CoolMac/1.6 (https://coolmac.pages.dev)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                return nil
            }
            let decoded = try JSONDecoder().decode(LRCLibResponse.self, from: data)
            guard let state = Self.extractLyricsState(from: decoded) else { return nil }
            let isSynced: Bool
            if case .synced = state { isSynced = true } else { isSynced = false }
            let meta = CandidateMetadata(
                trackName: decoded.trackName ?? title,
                artistName: decoded.artistName ?? artist,
                albumName: decoded.albumName ?? "",
                duration: decoded.duration,
                isSynced: isSynced
            )
            guard Self.scoreCandidate(
                meta,
                targetDuration: duration,
                expectedTitle: title,
                expectedArtist: artist,
                expectedAlbum: album
            ) != nil else {
                return nil
            }
            return state
        } catch {
            return nil
        }
    }

    private func fetchSearch(
        items: [URLQueryItem],
        targetDuration: TimeInterval,
        expectedTitle: String = "",
        expectedArtist: String = "",
        expectedAlbum: String = ""
    ) async -> LyricsState? {
        var components = URLComponents(string: "https://lrclib.net/api/search")
        components?.queryItems = items
        guard let url = components?.url else { return nil }

        var request = URLRequest(url: url)
        request.timeoutInterval = 6
        request.setValue("CoolMac/1.6 (https://coolmac.pages.dev)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                return nil
            }
            let candidates = try JSONDecoder().decode([LRCLibResponse].self, from: data)
            return Self.selectBestMatch(
                from: candidates,
                targetDuration: targetDuration,
                expectedTitle: expectedTitle,
                expectedArtist: expectedArtist,
                expectedAlbum: expectedAlbum
            )
        } catch {
            return nil
        }
    }

    private static func selectBestMatch(
        from candidates: [LRCLibResponse],
        targetDuration: TimeInterval,
        expectedTitle: String = "",
        expectedArtist: String = "",
        expectedAlbum: String = ""
    ) -> LyricsState? {
        guard !candidates.isEmpty else { return nil }
        let scored: [(LyricsState, Double)] = candidates.compactMap { item in
            guard let state = extractLyricsState(from: item) else { return nil }
            let isSynced: Bool
            if case .synced = state { isSynced = true } else { isSynced = false }
            let meta = CandidateMetadata(
                trackName: item.trackName ?? "",
                artistName: item.artistName ?? "",
                albumName: item.albumName ?? "",
                duration: item.duration,
                isSynced: isSynced
            )
            guard let score = scoreCandidate(
                meta,
                targetDuration: targetDuration,
                expectedTitle: expectedTitle,
                expectedArtist: expectedArtist,
                expectedAlbum: expectedAlbum
            ) else {
                return nil
            }
            return (state, score)
        }
        return scored.max(by: { $0.1 < $1.1 })?.0
    }

    /// Scores a candidate lyrics entry against the expected track metadata.
    /// Returns `nil` when the candidate fails mandatory title, artist, duration, or version guards.
    public static func scoreCandidate(
        _ candidate: CandidateMetadata,
        targetDuration: TimeInterval,
        expectedTitle: String,
        expectedArtist: String,
        expectedAlbum: String = ""
    ) -> Double? {
        let rawExpectedTitle = toSimplifiedChinese(expectedTitle.lowercased().trimmingCharacters(in: .whitespacesAndNewlines))
        let rawCandidateTitle = toSimplifiedChinese(candidate.trackName.lowercased().trimmingCharacters(in: .whitespacesAndNewlines))
        let rawCandidateAlbum = toSimplifiedChinese(candidate.albumName.lowercased().trimmingCharacters(in: .whitespacesAndNewlines))

        // Reject instrumental / karaoke / DJ edits unless explicitly requested
        let forbiddenWhenNotRequested = ["伴奏", "纯音乐", "instrumental", "karaoke", "off vocal"]
        let expectedWantsInstrumental = forbiddenWhenNotRequested.contains { rawExpectedTitle.contains($0) }
        if !expectedWantsInstrumental && forbiddenWhenNotRequested.contains(where: { rawCandidateTitle.contains($0) }) {
            return nil
        }

        let normTitle = normalizeComparisonKey(expectedTitle)
        let itemTitle = normalizeComparisonKey(candidate.trackName)
        let normArtist = normalizeComparisonKey(expectedArtist)
        let itemArtist = normalizeComparisonKey(candidate.artistName)
        let normAlbum = normalizeComparisonKey(expectedAlbum)
        let itemAlbum = normalizeComparisonKey(candidate.albumName)

        var score = candidate.providerBonus
        if candidate.isSynced { score += 100.0 }

        // 1. Mandatory title match
        let exactTitleMatch: Bool
        if !normTitle.isEmpty {
            guard !itemTitle.isEmpty else { return nil }
            if itemTitle == normTitle {
                exactTitleMatch = true
                score += 60.0
            } else if (itemTitle.count >= 2 && normTitle.contains(itemTitle)) || (normTitle.count >= 2 && itemTitle.contains(normTitle)) {
                exactTitleMatch = false
                score += 22.0
            } else {
                return nil
            }
        } else {
            exactTitleMatch = false
        }

        // 2. Duration guard (reject >10s mismatch so live/remix/wrong-song timings never attach)
        let durationDiff: Double?
        if targetDuration > 1, let dur = candidate.duration, dur > 1 {
            let diff = abs(dur - targetDuration)
            durationDiff = diff
            if diff <= 1.5 {
                score += 65.0
            } else if diff <= 3.5 {
                score += 45.0
            } else if diff <= 6.0 {
                score += 15.0
            } else if diff <= 10.0 {
                score -= 15.0
            } else {
                return nil
            }
        } else {
            durationDiff = nil
        }

        // 3. Album match bonus
        let albumMatches: Bool
        if !normAlbum.isEmpty && !itemAlbum.isEmpty {
            if itemAlbum == normAlbum {
                albumMatches = true
                score += 26.0
            } else if itemAlbum.contains(normAlbum) || normAlbum.contains(itemAlbum) {
                albumMatches = true
                score += 12.0
            } else {
                albumMatches = false
            }
        } else {
            albumMatches = false
        }

        // 4. Mandatory artist match (with tight cross-script alias exception, e.g. 許廷鏗 <-> Alfred Hui)
        if !normArtist.isEmpty {
            if itemArtist == normArtist {
                score += 40.0
            } else if artistMatches(expected: expectedArtist, candidate: candidate.artistName) {
                score += 24.0
            } else {
                let crossScriptAlias = containsHanCharacters(expectedArtist) != containsHanCharacters(candidate.artistName)
                let closeDuration = (durationDiff ?? 99.0) <= 3.0
                if exactTitleMatch && closeDuration && (albumMatches || crossScriptAlias) {
                    score -= 10.0
                } else {
                    return nil
                }
            }
        }

        // 5. Version / language mismatch penalties
        let liveMarkers = ["live", "现场", "演唱会"]
        let expectedIsLive = liveMarkers.contains { rawExpectedTitle.contains($0) }
        let candidateIsLive = liveMarkers.contains { rawCandidateTitle.contains($0) || rawCandidateAlbum.contains($0) }
        if expectedIsLive != candidateIsLive {
            score -= 45.0
        }

        let mandarinMarkers = ["国语", "mandarin", "普通话"]
        let cantoneseMarkers = ["粤语", "cantonese"]
        let expectedIsMandarin = mandarinMarkers.contains { rawExpectedTitle.contains($0) }
        let candidateIsMandarin = mandarinMarkers.contains { rawCandidateTitle.contains($0) || rawCandidateAlbum.contains($0) }
        let candidateIsCantonese = cantoneseMarkers.contains { rawCandidateTitle.contains($0) || rawCandidateAlbum.contains($0) }
        if expectedIsMandarin && candidateIsCantonese {
            score -= 60.0
        } else if !expectedIsMandarin && candidateIsMandarin {
            score -= 60.0
        }

        return score >= 45.0 ? score : nil
    }

    public static func isLikelyChineseTrack(title: String, artist: String) -> Bool {
        let combined = "\(title) \(artist)"
        guard containsHanCharacters(title) else { return false }
        if containsJapaneseKana(combined) || containsKoreanHangul(combined) {
            return false
        }
        return true
    }

    public static func containsHanCharacters(_ text: String) -> Bool {
        for scalar in text.unicodeScalars {
            let v = scalar.value
            if (0x4E00...0x9FFF).contains(v) || (0x3400...0x4DBF).contains(v) || (0x20000...0x2A6DF).contains(v) {
                return true
            }
        }
        return false
    }

    private static func containsJapaneseKana(_ text: String) -> Bool {
        for scalar in text.unicodeScalars {
            let v = scalar.value
            if (0x3040...0x309F).contains(v) || (0x30A0...0x30FF).contains(v) {
                return true
            }
        }
        return false
    }

    private static func containsKoreanHangul(_ text: String) -> Bool {
        for scalar in text.unicodeScalars {
            let v = scalar.value
            if (0xAC00...0xD7AF).contains(v) || (0x1100...0x11FF).contains(v) {
                return true
            }
        }
        return false
    }

    private static func extractHanOnly(from text: String) -> String {
        String(text.unicodeScalars.filter { scalar in
            let v = scalar.value
            return (0x4E00...0x9FFF).contains(v) || (0x3400...0x4DBF).contains(v)
        })
    }

    private static func normalizeComparisonKey(_ raw: String) -> String {
        let cleaned = toSimplifiedChinese(normalizeQueryString(raw).lowercased())
        let filtered = cleaned.unicodeScalars.filter { scalar in
            CharacterSet.alphanumerics.contains(scalar) || (0x4E00...0x9FFF).contains(scalar.value) || (0x3400...0x4DBF).contains(scalar.value)
        }
        return String(String.UnicodeScalarView(filtered))
    }

    private static func artistMatches(expected: String, candidate: String) -> Bool {
        let expKey = normalizeComparisonKey(expected)
        let candKey = normalizeComparisonKey(candidate)
        guard !expKey.isEmpty, !candKey.isEmpty else { return false }
        if expKey == candKey || expKey.contains(candKey) || candKey.contains(expKey) {
            return true
        }
        let separators = CharacterSet(charactersIn: ",/&、×|;·")
        let expTokens = expected.components(separatedBy: separators).map { normalizeComparisonKey($0) }.filter { $0.count >= 2 }
        let candTokens = candidate.components(separatedBy: separators).map { normalizeComparisonKey($0) }.filter { $0.count >= 2 }
        for e in expTokens {
            for c in candTokens {
                if e == c || e.contains(c) || c.contains(e) {
                    return true
                }
            }
        }
        let expHan = extractHanOnly(from: toSimplifiedChinese(expected))
        let candHan = extractHanOnly(from: toSimplifiedChinese(candidate))
        if expHan.count >= 2 && candHan.count >= 2 && (expHan == candHan || expHan.contains(candHan) || candHan.contains(expHan)) {
            return true
        }
        return false
    }

    public static func toSimplifiedChinese(_ text: String) -> String {
        guard !text.isEmpty else { return text }
        return text.applyingTransform(StringTransform("Traditional-Simplified"), reverse: false) ?? text
    }

    private static func extractLyricsState(from response: LRCLibResponse) -> LyricsState? {
        if let synced = response.syncedLyrics, !synced.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let lines = LRCParser.parse(synced)
            if !lines.isEmpty {
                return .synced(lines)
            }
        }
        if let plain = response.plainLyrics, !plain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return .plain(plain)
        }
        return nil
    }

    public static func normalizeQueryString(_ raw: String) -> String {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let patterns = [
            #"\s*[\(\[][^\)\]]*(remaster|live|feat\.?|ft\.?|version|edit|official|mv|music video|lyric|audio|deluxe|single)[^\)\]]*[\)\]]"#,
            #"\s+-\s+(remaster|live|single|official|radio edit|acoustic).*$"#
        ]
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) {
                let range = NSRange(value.startIndex..., in: value)
                value = regex.stringByReplacingMatches(in: value, options: [], range: range, withTemplate: "")
            }
        }
        let collapsed = value.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return collapsed.isEmpty ? raw.trimmingCharacters(in: .whitespacesAndNewlines) : collapsed
    }

    private static func isPlaceholderArtist(_ artist: String) -> Bool {
        let lower = artist.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return lower.isEmpty
            || lower == "youtube"
            || lower == "youtube music"
            || lower == "web player"
            || lower == "now playing"
            || lower == "google chrome"
            || lower == "safari"
            || lower == "arc"
            || lower == "zen"
            || lower == "zen browser"
            || lower == "firefox"
            || lower == "brave browser"
            || lower == "microsoft edge"
    }
}

@Observable
public final class MusicPlayerManager: @unchecked Sendable {
    public static let shared = MusicPlayerManager()
    public static let settingsStorageKey = "com.coolmac.musicPlayerSettings.v1"

    public var settings: MusicPlayerSettings {
        didSet {
            guard oldValue != settings else { return }
            persistSettings()
            reconfigureTimers()
            if settings.isEnabled && (hasActiveDesktopSurface || isUIConsumerVisible) {
                pollNow()
            }
            let surfacesChanged = oldValue.isEnabled != settings.isEnabled
                || oldValue.enabledSurfaces != settings.enabledSurfaces
                || oldValue.visualStyle != settings.visualStyle
                || oldValue.glassTextContrast != settings.glassTextContrast
                || oldValue.floatingLayout != settings.floatingLayout
                || oldValue.autoHideWhenStopped != settings.autoHideWhenStopped
                || oldValue.hideFloatingInFullscreen != settings.hideFloatingInFullscreen
                || oldValue.lockScreenShowOnlyWhenPlaying != settings.lockScreenShowOnlyWhenPlaying
            if surfacesChanged {
                DispatchQueue.main.async { [weak self] in
                    self?.onSurfacesChanged?()
                }
            }
            if settings.syncedLyricsEnabled && track.hasTrack && (lyricsState == .idle || lyricsState == .unavailable) {
                refreshLyrics()
            }
        }
    }

    public private(set) var track: TrackSnapshot = .empty
    public private(set) var artworkImage: NSImage? {
        didSet {
            if oldValue !== artworkImage {
                rebuildBlurredAmbientArtwork(from: artworkImage)
            }
        }
    }
    public private(set) var blurredAmbientArtwork: NSImage?
    public private(set) var accentColorRGB: (Double, Double, Double) = (0.58, 0.46, 0.98)
    public private(set) var lyricsState: LyricsState = .idle {
        didSet {
            refreshActiveLyricIndex()
        }
    }
    public private(set) var activeLyricIndex: Int? = nil
    public private(set) var queue: [MusicQueueItem] = []
    public private(set) var recentlyPlayed: [MusicQueueItem] = []
    public private(set) var isQueueLoading: Bool = false
    public private(set) var availableSources: [MusicSourceStatus] = []
    public let visuals = MusicPlaybackVisualState()
    public var waveformBands: [Double] { visuals.waveformBands }
    public var soundGlowStrength: Double { visuals.soundGlowStrength }
    public var liveElapsed: TimeInterval { visuals.liveElapsed }
    public private(set) var systemVolume: Double = 0.5
    public private(set) var isSystemMuted: Bool = false
    public private(set) var lyricsOffsetsByTrackID: [String: TimeInterval] = [:]

    public var searchQuery: String = ""
    public private(set) var searchResults: [MusicSearchResult] = []
    public private(set) var isSearching: Bool = false

    public var isLyricsDrawerOpen: Bool = false {
        didSet {
            if isLyricsDrawerOpen {
                refreshLyrics()
            }
        }
    }
    public var isQueueDrawerOpen: Bool = false {
        didSet {
            if isQueueDrawerOpen && track.hasTrack && queue.isEmpty {
                triggerFallbackQueueFetchIfNeeded(for: track)
            }
        }
    }
    public var isAudioOutputDrawerOpen: Bool = false {
        didSet {
            if isAudioOutputDrawerOpen {
                refreshAudioOutputDevices()
            }
        }
    }
    public var isSourcesDrawerOpen: Bool = false {
        didSet {
            if isSourcesDrawerOpen && !oldValue {
                backend.requestFullSourceScan()
                pollNow()
            }
        }
    }
    public var isSearchDrawerOpen: Bool = false
    public private(set) var audioOutputDevices: [AudioOutputDeviceInfo] = []
    public var isScreenLocked: Bool = false {
        didSet {
            guard oldValue != isScreenLocked else { return }
            if !isScreenLocked {
                lockScreenDisplayMode = .collapsed
                isLockScreenExpanded = false
            } else if allowAutomaticTimers {
                refreshSystemVolume()
            }
            if isScreenLocked && settings.isSurfaceEnabled(.lockScreen) && settings.lockScreenShowLyrics {
                refreshLyrics()
            }
            reconfigureTimers()
            DispatchQueue.main.async { [weak self] in
                self?.onSurfacesChanged?()
            }
        }
    }
    public var isLockScreenPreviewActive: Bool = false {
        didSet {
            guard oldValue != isLockScreenPreviewActive else { return }
            if !isLockScreenPreviewActive {
                lockScreenDisplayMode = .collapsed
                isLockScreenExpanded = false
            } else if allowAutomaticTimers {
                refreshSystemVolume()
            }
            if isLockScreenPreviewActive && settings.lockScreenShowLyrics {
                refreshLyrics()
            }
            reconfigureTimers()
            DispatchQueue.main.async { [weak self] in
                self?.onSurfacesChanged?()
            }
        }
    }
    public var lockScreenDisplayMode: LockScreenDisplayMode = .collapsed {
        didSet {
            guard oldValue != lockScreenDisplayMode else { return }
            let expanded = lockScreenDisplayMode != .collapsed
            if isLockScreenExpanded != expanded {
                isLockScreenExpanded = expanded
            }
            if lockScreenDisplayMode == .queue && track.hasTrack && queue.isEmpty {
                triggerFallbackQueueFetchIfNeeded(for: track)
            } else if lockScreenDisplayMode == .lyrics && track.hasTrack {
                refreshLyrics()
            }
        }
    }
    public var isLockScreenExpanded: Bool = false {
        didSet {
            guard oldValue != isLockScreenExpanded else { return }
            if !isLockScreenExpanded && lockScreenDisplayMode != .collapsed {
                lockScreenDisplayMode = .collapsed
            }
            if isLockScreenExpanded && Thread.isMainThread {
                onLockScreenExpansionChanged?()
            } else {
                DispatchQueue.main.async { [weak self] in
                    self?.onLockScreenExpansionChanged?()
                }
            }
        }
    }

    public var onSurfacesChanged: (() -> Void)?
    public var onLockScreenWillExpand: (() -> Void)?
    public var onLockScreenExpansionChanged: (() -> Void)?
    public var onTrackChangedNotification: ((TrackSnapshot) -> Void)?

    public func transitionLockScreenDisplayMode(to targetMode: LockScreenDisplayMode) {
        guard lockScreenDisplayMode != targetMode else { return }
        let isExpandingFromCollapsed = (lockScreenDisplayMode == .collapsed && targetMode != .collapsed)
        if isExpandingFromCollapsed, let onLockScreenWillExpand {
            onLockScreenWillExpand()
            DispatchQueue.main.async { [weak self] in
                guard let self, (self.isScreenLocked || self.isLockScreenPreviewActive) else { return }
                self.lockScreenDisplayMode = targetMode
            }
            return
        }
        lockScreenDisplayMode = targetMode
    }

    private let backend: MusicPlayerBackend
    private let lyricsFetcher: MusicLyricsFetching
    private let userDefaults: UserDefaults
    private let storageKey: String
    private let pollQueue = DispatchQueue(label: "com.coolmac.music.poll", qos: .utility)
    private let cacheLock = NSLock()

    private var pollTimer: Timer?
    private var visualTimer: Timer?
    private var visualPhase: Double = 0
    private var isPollingInFlight = false
    private var needsRescheduledPoll = false
    private var commandGeneration: UInt64 = 0
    private var isUIConsumerVisible = false
    private var isDisplayAsleep = false
    private var lastArtworkURL: String?
    private var lastArtworkDataSignature: (count: Int, hash: UInt64)?
    private var lastLyricsTrackID: String?
    private var lastQueueFetchTrackID: String?
    private var lyricsCache: [String: LyricsState] = [:]
    private var artworkCache: [String: NSImage] = [:]
    private var queueCache: [String: [MusicQueueItem]] = [:]
    private var removedQueueItemIDsByContext: [String: Set<String>] = [:]
    private var lyricsTask: Task<Void, Never>?
    private var artworkTask: Task<Void, Never>?
    private var queueTask: Task<Void, Never>?
    private var seekColdWorkItem: DispatchWorkItem?
    private var seekThrottleWorkItem: DispatchWorkItem?
    private var lastSeekDispatchTime: TimeInterval = 0
    private var pendingThrottleSeek: (target: TimeInterval, source: MusicSourceApp)? = nil
    private var pendingColdSeekFraction: Double = 0
    private var pendingColdSeekFallbackSeconds: TimeInterval = 0
    private var lastHoverHapticAt: TimeInterval = 0
    private var lastStepHapticAt: TimeInterval = 0
    private var screenObservers: [NSObjectProtocol] = []
    private var lockObservers: [NSObjectProtocol] = []
    private var observedVolumeDeviceID: AudioDeviceID = AudioDeviceID(kAudioObjectUnknown)
    private var defaultOutputListenerBlock: AudioObjectPropertyListenerBlock?
    private var deviceVolumeListenerBlock: AudioObjectPropertyListenerBlock?
    private var deviceMuteListenerBlock: AudioObjectPropertyListenerBlock?
    private let allowAutomaticTimers: Bool

    public init(
        backend: MusicPlayerBackend = MacOSMusicPlayerBackend(),
        lyricsFetcher: MusicLyricsFetching = LRCLibLyricsFetcher(),
        userDefaults: UserDefaults = .standard,
        storageKey: String = MusicPlayerManager.settingsStorageKey,
        startPolling: Bool = true
    ) {
        self.backend = backend
        self.lyricsFetcher = lyricsFetcher
        self.userDefaults = userDefaults
        self.storageKey = storageKey
        self.allowAutomaticTimers = startPolling
        self.settings = Self.loadSettings(from: userDefaults, key: storageKey)
        if startPolling {
            self.recentlyPlayed = Self.loadHistory(from: userDefaults, key: "\(storageKey).history")
        }
        self.lyricsOffsetsByTrackID = Self.loadLyricsOffsets(from: userDefaults, key: "\(storageKey).lyricsOffsets")

        if startPolling {
            installScreenSleepObservers()
            installSystemVolumeObservers()
            backend.startObservingChanges { [weak self] in
                DispatchQueue.main.async { [weak self] in
                    self?.pollNow()
                }
            }
            reconfigureTimers()
            if settings.isEnabled {
                pollNow()
            }
        }
    }

    deinit {
        shutdown()
    }

    // MARK: - Public Controls

    public func setUIConsumerVisible(_ visible: Bool) {
        guard isUIConsumerVisible != visible else { return }
        isUIConsumerVisible = visible
        if visible && settings.isEnabled {
            pollNow()
        }
        reconfigureTimers()
    }

    public func setSurface(_ surface: MusicPlayerSurface, enabled: Bool) {
        var updated = settings
        updated.setSurface(surface, enabled: enabled)
        settings = updated
    }

    public func toggleSurface(_ surface: MusicPlayerSurface) {
        let currentlyOn = settings.enabledSurfaces.contains(surface)
        setSurface(surface, enabled: !currentlyOn)
    }

    public func setVisualStyle(_ style: PlayerVisualStyle) {
        var updated = settings
        updated.visualStyle = style
        settings = updated
    }

    public func setGlassTextContrast(_ mode: GlassTextContrastMode) {
        var updated = settings
        updated.glassTextContrast = mode
        settings = updated
    }

    public func setHideFloatingInFullscreen(_ hidden: Bool) {
        var updated = settings
        updated.hideFloatingInFullscreen = hidden
        settings = updated
    }

    public func setPreferredSearchProvider(_ provider: MusicSearchProvider) {
        var updated = settings
        updated.preferredSearchProvider = provider
        settings = updated
        if !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            performSearch()
        }
    }

    public func setFloatingLayout(_ layout: FloatingPlayerLayout) {
        var updated = settings
        updated.floatingLayout = layout
        settings = updated
    }

    public func toggleFloatingLayout() {
        let next: FloatingPlayerLayout = settings.floatingLayout == .compact ? .expanded : .compact
        isSourcesDrawerOpen = false
        isLyricsDrawerOpen = false
        isQueueDrawerOpen = false
        isSearchDrawerOpen = false
        setFloatingLayout(next)
    }

    public func adjustLyricsFontScale(by delta: Double) {
        var updated = settings
        let next = ((updated.lyricsFontScale + delta) * 20.0).rounded() / 20.0
        updated.lyricsFontScale = min(max(next, 0.75), 1.50)
        settings = updated
    }

    public func resetLyricsFontScale() {
        var updated = settings
        updated.lyricsFontScale = 1.0
        settings = updated
    }

    private func beginCommandGeneration() {
        cacheLock.lock()
        commandGeneration &+= 1
        cacheLock.unlock()
    }

    public var activeSourceApp: MusicSourceApp {
        resolvedActiveSource()
    }

    private func resolvedActiveSource() -> MusicSourceApp {
        if track.hasTrack, track.sourceApp != .other {
            return track.sourceApp
        }
        if let playing = availableSources.first(where: { $0.isPlaying && $0.hasTrack }) {
            return playing.sourceApp
        }
        if let known = availableSources.first(where: { $0.hasTrack }) {
            return known.sourceApp
        }
        if let first = availableSources.first {
            return first.sourceApp
        }
        return track.sourceApp
    }

    private func queueContextKey(for snapshot: TrackSnapshot) -> String {
        let album = snapshot.album.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let artist = snapshot.artist.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let title = snapshot.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let anchor = album.isEmpty ? title : album
        return "\(snapshot.sourceApp.rawValue)|\(anchor)|\(artist)"
    }

    public func sendCommand(_ command: MusicControlCommand, to source: MusicSourceApp) {
        beginCommandGeneration()
        pollQueue.async { [weak self] in
            self?.backend.sendCommand(command, activeSource: source)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                self?.pollNow()
            }
        }
    }

    public func playPause() {
        let nextState: PlaybackState = track.playbackState == .playing ? .paused : .playing
        let source = resolvedActiveSource()
        beginCommandGeneration()
        if track.hasTrack {
            var optimistic = track
            optimistic.elapsed = track.estimatedElapsed()
            optimistic.playbackState = nextState
            optimistic.capturedAt = Date()
            track = optimistic
        }
        pollQueue.async { [weak self] in
            self?.backend.sendCommand(.playPause, activeSource: source)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                self?.pollNow()
            }
        }
        reconfigureTimers()
    }

    public func nextTrack() {
        let source = resolvedActiveSource()
        beginCommandGeneration()
        pollQueue.async { [weak self] in
            self?.backend.sendCommand(.nextTrack, activeSource: source)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
                self?.pollNow()
            }
        }
    }

    public func previousTrack() {
        let source = resolvedActiveSource()
        beginCommandGeneration()
        pollQueue.async { [weak self] in
            self?.backend.sendCommand(.previousTrack, activeSource: source)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
                self?.pollNow()
            }
        }
    }

    public func seek(to seconds: TimeInterval) {
        seekColdWorkItem?.cancel()
        seekColdWorkItem = nil
        seekThrottleWorkItem?.cancel()
        seekThrottleWorkItem = nil
        pendingThrottleSeek = nil
        lastSeekDispatchTime = 0
        pendingColdSeekFraction = 0
        pendingColdSeekFallbackSeconds = 0
        let clamped = track.duration > 0 ? min(max(seconds, 0), track.duration) : max(0, seconds)
        beginCommandGeneration()
        var optimistic = track
        optimistic.elapsed = clamped
        optimistic.capturedAt = Date()
        track = optimistic
        visuals.liveElapsed = clamped
        refreshActiveLyricIndex()
        let source = resolvedActiveSource()
        pollQueue.async { [weak self] in
            self?.backend.sendCommand(.seek(clamped), activeSource: source)
        }
    }

    public func seekBy(deltaSeconds: TimeInterval) {
        seekBy(fraction: 0, fallbackSeconds: deltaSeconds)
    }

    public func seekBy(fraction: Double, fallbackSeconds: TimeInterval) {
        guard fraction.isFinite, fallbackSeconds.isFinite, (fraction != 0 || fallbackSeconds != 0) else { return }

        if track.hasTrack {
            seekColdWorkItem?.cancel()
            seekColdWorkItem = nil
            pendingColdSeekFraction = 0
            pendingColdSeekFallbackSeconds = 0
            let deltaSeconds = (track.duration > 0 && fraction != 0)
                ? track.duration * fraction
                : fallbackSeconds
            guard deltaSeconds.isFinite, deltaSeconds != 0 else { return }
            let base: TimeInterval
            if visuals.liveElapsed == 0 && track.elapsed > 0 {
                base = max(0, track.estimatedElapsed())
            } else {
                base = max(0, visuals.liveElapsed)
            }
            let target = track.duration > 0
                ? min(max(base + deltaSeconds, 0), track.duration)
                : max(0, base + deltaSeconds)
            beginCommandGeneration()
            var optimistic = track
            optimistic.elapsed = target
            optimistic.capturedAt = Date()
            track = optimistic
            visuals.liveElapsed = target
            refreshActiveLyricIndex()
            let source = resolvedActiveSource()
            let now = Date.timeIntervalSinceReferenceDate
            let interval: TimeInterval = 0.05
            if now - lastSeekDispatchTime >= interval {
                seekThrottleWorkItem?.cancel()
                seekThrottleWorkItem = nil
                pendingThrottleSeek = nil
                lastSeekDispatchTime = now
                pollQueue.async { [weak self] in
                    self?.backend.sendCommand(.seek(target), activeSource: source)
                }
            } else {
                pendingThrottleSeek = (target, source)
                if seekThrottleWorkItem == nil {
                    let remaining = max(0.005, interval - (now - lastSeekDispatchTime))
                    let workItem = DispatchWorkItem { [weak self] in
                        guard let self else { return }
                        self.seekThrottleWorkItem = nil
                        guard let pending = self.pendingThrottleSeek else { return }
                        self.pendingThrottleSeek = nil
                        self.lastSeekDispatchTime = Date.timeIntervalSinceReferenceDate
                        self.pollQueue.async { [weak self] in
                            self?.backend.sendCommand(.seek(pending.target), activeSource: pending.source)
                        }
                    }
                    seekThrottleWorkItem = workItem
                    DispatchQueue.main.asyncAfter(deadline: .now() + remaining, execute: workItem)
                }
            }
            return
        }

        pendingColdSeekFraction += fraction
        pendingColdSeekFallbackSeconds += fallbackSeconds
        seekColdWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            guard let self else { return }
            let accFraction = self.pendingColdSeekFraction
            let accFallback = self.pendingColdSeekFallbackSeconds
            self.pendingColdSeekFraction = 0
            self.pendingColdSeekFallbackSeconds = 0
            self.seekColdWorkItem = nil
            guard accFraction != 0 || accFallback != 0 else { return }
            self.pollQueue.async { [weak self] in
                guard let self else { return }
                let polled = self.backend.pollNowPlaying()
                guard polled.track.hasTrack else { return }
                let delta = (polled.track.duration > 0 && accFraction != 0)
                    ? polled.track.duration * accFraction
                    : accFallback
                guard delta.isFinite, delta != 0 else { return }
                let base = max(0, polled.track.estimatedElapsed())
                let target = polled.track.duration > 0
                    ? min(max(base + delta, 0), polled.track.duration)
                    : max(0, base + delta)
                self.backend.sendCommand(.seek(target), activeSource: polled.track.sourceApp)
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    var updatedTrack = polled.track
                    updatedTrack.elapsed = target
                    updatedTrack.capturedAt = Date()
                    self.applyPollResult(MusicPollResult(
                        track: updatedTrack,
                        artworkData: polled.artworkData,
                        queue: polled.queue,
                        history: polled.history,
                        availableSources: polled.availableSources
                    ))
                }
            }
        }
        seekColdWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.04, execute: workItem)
    }

    public func setVolume(_ volume: Double) {
        let clamped = min(max(volume, 0), 1)
        let source = resolvedActiveSource()
        beginCommandGeneration()
        var optimistic = track
        optimistic.volume = clamped
        track = optimistic
        pollQueue.async { [weak self] in
            self?.backend.sendCommand(.setVolume(clamped), activeSource: source)
        }
    }

    public func setSystemVolume(_ volume: Double) {
        let clamped = min(max(volume.isFinite ? volume : 0.5, 0.0), 1.0)
        systemVolume = clamped
        if clamped > 0.001 && isSystemMuted {
            isSystemMuted = false
        }
        let applied = SystemAudioVolumeControl.setVolume(clamped, unmuteIfPositive: true)
        systemVolume = applied.volume
        isSystemMuted = applied.isMuted
    }

    public func toggleSystemMute() {
        let applied = SystemAudioVolumeControl.toggleMute()
        systemVolume = applied.volume
        isSystemMuted = applied.isMuted
    }

    public func refreshSystemVolume() {
        let current = SystemAudioVolumeControl.readVolume()
        systemVolume = current.volume
        isSystemMuted = current.isMuted
    }

    private func installSystemVolumeObservers() {
        removeSystemVolumeObservers()
        refreshSystemVolume()

        var defaultAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let defaultBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.attachDeviceVolumeListeners(for: SystemAudioVolumeControl.defaultOutputDeviceID())
                self.refreshSystemVolume()
            }
        }
        defaultOutputListenerBlock = defaultBlock
        _ = AudioObjectAddPropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject),
            &defaultAddr,
            DispatchQueue.main,
            defaultBlock
        )
        attachDeviceVolumeListeners(for: SystemAudioVolumeControl.defaultOutputDeviceID())
    }

    private func attachDeviceVolumeListeners(for deviceID: AudioDeviceID) {
        removeDeviceVolumeListeners()
        guard deviceID != kAudioObjectUnknown else { return }
        observedVolumeDeviceID = deviceID

        var volAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        let volBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            self?.refreshSystemVolume()
        }
        deviceVolumeListenerBlock = volBlock
        if AudioObjectHasProperty(deviceID, &volAddr) {
            _ = AudioObjectAddPropertyListenerBlock(deviceID, &volAddr, DispatchQueue.main, volBlock)
        }

        var muteAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        let muteBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            self?.refreshSystemVolume()
        }
        deviceMuteListenerBlock = muteBlock
        if AudioObjectHasProperty(deviceID, &muteAddr) {
            _ = AudioObjectAddPropertyListenerBlock(deviceID, &muteAddr, DispatchQueue.main, muteBlock)
        }
    }

    private func removeDeviceVolumeListeners() {
        let dev = observedVolumeDeviceID
        observedVolumeDeviceID = AudioDeviceID(kAudioObjectUnknown)
        guard dev != kAudioObjectUnknown else {
            deviceVolumeListenerBlock = nil
            deviceMuteListenerBlock = nil
            return
        }
        if let volBlock = deviceVolumeListenerBlock {
            var volAddr = AudioObjectPropertyAddress(
                mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: kAudioObjectPropertyElementMain
            )
            _ = AudioObjectRemovePropertyListenerBlock(dev, &volAddr, DispatchQueue.main, volBlock)
            deviceVolumeListenerBlock = nil
        }
        if let muteBlock = deviceMuteListenerBlock {
            var muteAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyMute,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: kAudioObjectPropertyElementMain
            )
            _ = AudioObjectRemovePropertyListenerBlock(dev, &muteAddr, DispatchQueue.main, muteBlock)
            deviceMuteListenerBlock = nil
        }
    }

    private func removeSystemVolumeObservers() {
        removeDeviceVolumeListeners()
        if let defaultBlock = defaultOutputListenerBlock {
            var defaultAddr = AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            _ = AudioObjectRemovePropertyListenerBlock(
                AudioObjectID(kAudioObjectSystemObject),
                &defaultAddr,
                DispatchQueue.main,
                defaultBlock
            )
            defaultOutputListenerBlock = nil
        }
    }

    public func toggleShuffle() {
        let source = resolvedActiveSource()
        beginCommandGeneration()
        var optimistic = track
        optimistic.shuffleEnabled.toggle()
        track = optimistic
        pollQueue.async { [weak self] in
            self?.backend.sendCommand(.toggleShuffle, activeSource: source)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                self?.pollNow()
            }
        }
    }

    public func cycleRepeat() {
        let source = resolvedActiveSource()
        let nextMode: RepeatMode
        if source == .spotify {
            // Spotify AppleScript exposes repeat off/all only (repeat-one requires Web API OAuth).
            nextMode = track.repeatMode == .off ? .all : .off
        } else {
            nextMode = track.repeatMode.next
        }
        beginCommandGeneration()
        var optimistic = track
        optimistic.repeatMode = nextMode
        track = optimistic
        pollQueue.async { [weak self] in
            self?.backend.sendCommand(.cycleRepeat(nextMode), activeSource: source)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                self?.pollNow()
            }
        }
    }

    public func toggleLike() {
        let source = resolvedActiveSource()
        beginCommandGeneration()
        var optimistic = track
        optimistic.isLiked.toggle()
        track = optimistic
        pollQueue.async { [weak self] in
            self?.backend.sendCommand(.toggleLike, activeSource: source)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                self?.pollNow()
            }
        }
    }

    public func openActiveSourceApp() {
        let source = track.hasTrack && track.sourceApp != .other ? track.sourceApp : resolvedActiveSource()
        beginCommandGeneration()
        pollQueue.async { [weak self] in
            self?.backend.sendCommand(.openSourceApp(source), activeSource: source)
        }
    }

    public func selectSource(_ source: MusicSourceStatus) {
        performHaptic(.alignment)
        if track.hasTrack, track.sourceApp != source.sourceApp, track.playbackState == .playing {
            sendCommand(.pause, to: track.sourceApp)
        }
        sendCommand(.play, to: source.sourceApp)
        isSourcesDrawerOpen = false
    }

    public func toggleSourcePlayback(_ source: MusicSourceStatus) {
        performHaptic(.generic)
        if source.isPlaying {
            sendCommand(.pause, to: source.sourceApp)
        } else {
            if track.hasTrack, track.sourceApp != source.sourceApp, track.playbackState == .playing {
                sendCommand(.pause, to: track.sourceApp)
            }
            sendCommand(.play, to: source.sourceApp)
        }
    }

    public func copyTrackLink() {
        guard track.hasTrack else { return }
        let query = [track.title, track.artist]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
        let urlString: String
        switch track.sourceApp {
        case .spotify:
            urlString = "https://open.spotify.com/search/\(encoded)"
        case .appleMusic:
            urlString = "https://music.apple.com/search?term=\(encoded)"
        case .youtubeMusic:
            urlString = "https://music.youtube.com/search?q=\(encoded)"
        case .youtube:
            urlString = "https://www.youtube.com/results?search_query=\(encoded)"
        default:
            urlString = query
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(urlString, forType: .string)
    }

    public func showArtistInSourceApp() {
        let artistName = track.artist.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !artistName.isEmpty else {
            openActiveSourceApp()
            return
        }
        let encoded = artistName.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? artistName
        let targetURL: URL?
        switch track.sourceApp {
        case .spotify:
            targetURL = URL(string: "spotify:search:\(encoded)")
        case .appleMusic:
            targetURL = URL(string: "https://music.apple.com/search?term=\(encoded)")
        case .youtubeMusic:
            targetURL = URL(string: "https://music.youtube.com/search?q=\(encoded)")
        case .youtube:
            targetURL = URL(string: "https://www.youtube.com/results?search_query=\(encoded)")
        default:
            targetURL = nil
        }
        if let targetURL {
            NSWorkspace.shared.open(targetURL)
        } else {
            openActiveSourceApp()
        }
    }

    public func refreshAudioOutputDevices() {
        let devices = Self.enumerateAudioOutputDevices()
        audioOutputDevices = devices
    }

    public func selectAudioOutputDevice(_ deviceID: UInt32) {
        var target = AudioDeviceID(deviceID)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let size = UInt32(MemoryLayout<AudioDeviceID>.size)
        _ = AudioObjectSetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &addr,
            0,
            nil,
            size,
            &target
        )
        refreshAudioOutputDevices()
    }

    public static func enumerateAudioOutputDevices() -> [AudioOutputDeviceInfo] {
        var defaultID = AudioDeviceID(kAudioObjectUnknown)
        var defaultAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var defaultSize = UInt32(MemoryLayout<AudioDeviceID>.size)
        _ = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &defaultAddr,
            0,
            nil,
            &defaultSize,
            &defaultID
        )

        var devicesAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(
            AudioObjectID(kAudioObjectSystemObject),
            &devicesAddr,
            0,
            nil,
            &dataSize
        ) == noErr, dataSize > 0 else {
            return []
        }
        let count = Int(dataSize) / MemoryLayout<AudioDeviceID>.size
        var deviceIDs = [AudioDeviceID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &devicesAddr,
            0,
            nil,
            &dataSize,
            &deviceIDs
        ) == noErr else {
            return []
        }

        var results: [AudioOutputDeviceInfo] = []
        for devID in deviceIDs {
            var streamAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyStreams,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: kAudioObjectPropertyElementMain
            )
            var streamSize: UInt32 = 0
            let streamStatus = AudioObjectGetPropertyDataSize(devID, &streamAddr, 0, nil, &streamSize)
            guard streamStatus == noErr, streamSize > 0 else { continue }

            let name = audioStringProperty(kAudioObjectPropertyName, device: devID) ?? L("Audio Output", "音訊輸出")
            if name.contains("CoolMac") { continue }
            let uid = audioStringProperty(kAudioDevicePropertyDeviceUID, device: devID) ?? "\(devID)"
            let symbol = audioSymbolName(for: devID, name: name)
            results.append(AudioOutputDeviceInfo(
                id: UInt32(devID),
                uid: uid,
                name: name,
                symbolName: symbol,
                isDefault: devID == defaultID
            ))
        }
        return results.sorted { lhs, rhs in
            if lhs.isDefault != rhs.isDefault { return lhs.isDefault }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    private static func audioStringProperty(_ selector: AudioObjectPropertySelector, device: AudioDeviceID) -> String? {
        var addr = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var value: Unmanaged<CFString>? = nil
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let status = withUnsafeMutablePointer(to: &value) { ptr in
            AudioObjectGetPropertyData(device, &addr, 0, nil, &size, UnsafeMutableRawPointer(ptr))
        }
        guard status == noErr, let cfStr = value?.takeRetainedValue() else { return nil }
        return cfStr as String
    }

    private static func audioSymbolName(for device: AudioDeviceID, name: String) -> String {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyTransportType,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var transport: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        let status = AudioObjectGetPropertyData(device, &addr, 0, nil, &size, &transport)
        let lower = name.lowercased()
        if lower.contains("airpods") { return "airpodspro" }
        if lower.contains("headphone") || lower.contains("earbuds") { return "headphones" }
        if lower.contains("macbook") || lower.contains("built-in") { return "laptopcomputer" }
        if status == noErr {
            switch transport {
            case kAudioDeviceTransportTypeBuiltIn: return "laptopcomputer"
            case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: return "headphones"
            case kAudioDeviceTransportTypeAirPlay: return "airplayaudio"
            case kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort: return "display"
            case kAudioDeviceTransportTypeUSB: return "cable.connector"
            default: break
            }
        }
        return "hifispeaker.fill"
    }

    public func performSearch(_ query: String? = nil) {
        let activeQuery = (query ?? searchQuery).trimmingCharacters(in: .whitespacesAndNewlines)
        searchQuery = activeQuery
        guard !activeQuery.isEmpty else {
            searchResults = []
            isSearching = false
            return
        }
        let provider = settings.preferredSearchProvider
        isSearching = true
        pollQueue.async { [weak self] in
            guard let self else { return }
            let found = self.backend.searchTracks(query: activeQuery, preferredProvider: provider)
            DispatchQueue.main.async { [weak self] in
                guard let self, self.searchQuery == activeQuery else { return }
                self.searchResults = found
                self.isSearching = false
            }
        }
    }

    public func playSearchResult(_ result: MusicSearchResult) {
        beginCommandGeneration()
        pollQueue.async { [weak self] in
            self?.backend.playSearchResult(result)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                self?.pollNow()
            }
        }
    }

    public func performHaptic(_ pattern: NSHapticFeedbackManager.FeedbackPattern = .generic) {
        guard settings.hapticFeedbackEnabled else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
    }

    public func performHoverHaptic() {
        guard settings.hapticFeedbackEnabled else { return }
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastHoverHapticAt >= 0.038 else { return }
        lastHoverHapticAt = now
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }

    public func performStepHaptic() {
        guard settings.hapticFeedbackEnabled else { return }
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastStepHapticAt >= 0.045 else { return }
        lastStepHapticAt = now
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
    }

    public func playQueueOrHistoryItem(_ item: MusicQueueItem) {
        performHaptic(.generic)
        let source = item.sourceApp == .other ? resolvedActiveSource() : item.sourceApp
        beginCommandGeneration()
        pollQueue.async { [weak self] in
            self?.backend.sendCommand(.playQueueItem(item), activeSource: source)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.pollNow()
            }
        }
    }

    public func enqueue(_ item: MusicQueueItem) {
        performHaptic(.alignment)
        let context = queueContextKey(for: track)
        if var removed = removedQueueItemIDsByContext[context] {
            removed.remove(item.id)
            removedQueueItemIDsByContext[context] = removed
        }
        if !queue.contains(where: { $0.id == item.id }) {
            queue.append(item)
        }
        if var cached = queueCache[track.id], !cached.contains(where: { $0.id == item.id }) {
            cached.append(item)
            queueCache[track.id] = cached
        }
        let source = item.sourceApp == .other ? resolvedActiveSource() : item.sourceApp
        beginCommandGeneration()
        pollQueue.async { [weak self] in
            self?.backend.sendCommand(.enqueueItem(item), activeSource: source)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                self?.pollNow()
            }
        }
    }

    public func removeFromQueue(id: String) {
        guard let item = queue.first(where: { $0.id == id }) else { return }
        performHaptic(.alignment)
        queue.removeAll { $0.id == id }
        if var cached = queueCache[track.id] {
            cached.removeAll { $0.id == id }
            queueCache[track.id] = cached
        }
        let context = queueContextKey(for: track)
        removedQueueItemIDsByContext[context, default: []].insert(id)
        let source = item.sourceApp == .other ? resolvedActiveSource() : item.sourceApp
        pollQueue.async { [weak self] in
            self?.backend.sendCommand(.removeQueueItem(item), activeSource: source)
        }
    }

    public func moveQueueItem(id: String, by delta: Int) {
        guard delta != 0, let idx = queue.firstIndex(where: { $0.id == id }) else { return }
        let target = min(max(idx + delta, 0), queue.count - 1)
        guard target != idx else { return }
        performHaptic(.alignment)
        let item = queue.remove(at: idx)
        queue.insert(item, at: target)
        queueCache[track.id] = queue
        let source = item.sourceApp == .other ? resolvedActiveSource() : item.sourceApp
        pollQueue.async { [weak self] in
            self?.backend.sendCommand(.moveQueueItem(from: idx, to: target), activeSource: source)
        }
    }

    public static let naturalLyricsLeadSeconds: TimeInterval = 0.18

    public var currentLyricsOffset: TimeInterval {
        guard track.hasTrack else { return 0 }
        return lyricsOffsetsByTrackID[track.id] ?? 0
    }

    public var effectiveLyricsElapsed: TimeInterval {
        let lead = track.playbackState.isPlaying ? Self.naturalLyricsLeadSeconds : 0
        return max(0, liveElapsed + currentLyricsOffset + lead)
    }

    public func adjustLyricsOffset(by delta: TimeInterval) {
        guard track.hasTrack, delta.isFinite else { return }
        let updated = min(max(currentLyricsOffset + delta, -10.0), 10.0)
        let rounded = (updated * 20.0).rounded() / 20.0
        if abs(rounded) < 0.01 {
            lyricsOffsetsByTrackID.removeValue(forKey: track.id)
        } else {
            lyricsOffsetsByTrackID[track.id] = rounded
        }
        Self.saveLyricsOffsets(lyricsOffsetsByTrackID, to: userDefaults, key: "\(storageKey).lyricsOffsets")
        refreshActiveLyricIndex()
    }

    public func resetLyricsOffset() {
        guard track.hasTrack else { return }
        lyricsOffsetsByTrackID.removeValue(forKey: track.id)
        Self.saveLyricsOffsets(lyricsOffsetsByTrackID, to: userDefaults, key: "\(storageKey).lyricsOffsets")
        refreshActiveLyricIndex()
    }

    public func activeLyricLine(at date: Date = Date()) -> LyricLine? {
        guard case .synced(let lines) = lyricsState else { return nil }
        let lead = track.playbackState.isPlaying ? Self.naturalLyricsLeadSeconds : 0
        let elapsed = max(0, track.estimatedElapsed(at: date) + currentLyricsOffset + lead)
        guard let idx = LRCParser.activeLineIndex(for: elapsed, in: lines) else { return nil }
        return lines[idx]
    }

    public func pollNow() {
        guard settings.isEnabled, !isDisplayAsleep else { return }
        cacheLock.lock()
        if isPollingInFlight {
            needsRescheduledPoll = true
            cacheLock.unlock()
            return
        }
        isPollingInFlight = true
        let generation = commandGeneration
        cacheLock.unlock()

        pollQueue.async { [weak self] in
            guard let self else { return }
            let result = self.backend.pollNowPlaying()
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.cacheLock.lock()
                self.isPollingInFlight = false
                let shouldRepoll = self.needsRescheduledPoll
                self.needsRescheduledPoll = false
                let isCurrentGeneration = generation == self.commandGeneration
                self.cacheLock.unlock()
                // Drop stale results from polls started before a user command so optimistic
                // repeat/shuffle/play state is never reverted by an older readback.
                if isCurrentGeneration {
                    self.applyPollResult(result)
                }
                if shouldRepoll {
                    self.pollNow()
                }
            }
        }
    }

    public func applyPollResult(_ result: MusicPollResult) {
        let previousTrack = track
        let previousID = previousTrack.id
        let trackChanged = previousID != result.track.id
        let playbackChanged = previousTrack.playbackState != result.track.playbackState

        var historyMutated = false
        if trackChanged && previousTrack.hasTrack {
            let historyItem = MusicQueueItem(
                id: "history:\(previousTrack.sourceApp.rawValue):\(previousTrack.title):\(previousTrack.artist)",
                title: previousTrack.title,
                artist: previousTrack.artist,
                album: previousTrack.album,
                duration: previousTrack.duration,
                sourceApp: previousTrack.sourceApp,
                artworkURL: previousTrack.artworkURL
            )
            recentlyPlayed.removeAll {
                $0.id == historyItem.id || ($0.title == historyItem.title && $0.artist == historyItem.artist && $0.sourceApp == historyItem.sourceApp)
            }
            recentlyPlayed.insert(historyItem, at: 0)
            historyMutated = true
        }
        if !result.history.isEmpty {
            var merged = result.history
            for existing in recentlyPlayed {
                let dup = merged.contains {
                    $0.id == existing.id || ($0.title == existing.title && $0.artist == existing.artist && $0.sourceApp == existing.sourceApp)
                }
                if !dup {
                    merged.append(existing)
                }
            }
            let capped = Array(merged.prefix(30))
            if capped != recentlyPlayed {
                recentlyPlayed = capped
                historyMutated = true
            }
        }
        if recentlyPlayed.count > 30 {
            recentlyPlayed = Array(recentlyPlayed.prefix(30))
            historyMutated = true
        }
        if historyMutated && allowAutomaticTimers {
            Self.saveHistory(recentlyPlayed, to: userDefaults, key: "\(storageKey).history")
        }

        let incomingElapsed = result.track.estimatedElapsed()
        if !trackChanged && !playbackChanged && result.track.playbackState == .playing && abs(incomingElapsed - liveElapsed) < 0.35 {
            let smoothedElapsed = liveElapsed + (incomingElapsed - liveElapsed) * 0.35
            track = TrackSnapshot(
                title: result.track.title,
                artist: result.track.artist,
                album: result.track.album,
                duration: result.track.duration,
                elapsed: smoothedElapsed,
                playbackState: result.track.playbackState,
                sourceApp: result.track.sourceApp,
                artworkURL: result.track.artworkURL,
                isLiked: result.track.isLiked,
                shuffleEnabled: result.track.shuffleEnabled,
                repeatMode: result.track.repeatMode,
                volume: result.track.volume,
                capturedAt: Date()
            )
            visuals.liveElapsed = smoothedElapsed
        } else {
            track = result.track
            visuals.liveElapsed = incomingElapsed
        }
        refreshActiveLyricIndex()

        let removedQueueIDs = removedQueueItemIDsByContext[queueContextKey(for: result.track)] ?? []
        let filteredQueue = result.queue.filter { !removedQueueIDs.contains($0.id) }
        if !result.queue.isEmpty {
            queue = filteredQueue
            queueCache[result.track.id] = filteredQueue
            lastQueueFetchTrackID = result.track.id
        } else if !result.track.hasTrack {
            queue = []
            lastQueueFetchTrackID = nil
        } else if allowAutomaticTimers && (trackChanged || (queue.isEmpty && lastQueueFetchTrackID != result.track.id)) {
            if trackChanged {
                queue = []
            }
            triggerFallbackQueueFetchIfNeeded(for: result.track)
        }
        if !result.availableSources.isEmpty {
            availableSources = result.availableSources
        }

        if let data = result.artworkData {
            let signature = Self.artworkDataSignature(data)
            let unchanged = artworkImage != nil
                && lastArtworkDataSignature?.count == signature.count
                && lastArtworkDataSignature?.hash == signature.hash
            if !unchanged, let img = NSImage(data: data) {
                lastArtworkDataSignature = signature
                lastArtworkURL = nil
                artworkImage = img
                accentColorRGB = Self.extractAccentRGB(from: img) ?? result.track.sourceApp.accentRGB
            }
        } else if let urlStr = result.track.artworkURL, !urlStr.isEmpty {
            lastArtworkDataSignature = nil
            loadArtworkFromURLIfNeeded(urlStr, fallbackRGB: result.track.sourceApp.accentRGB)
        } else if trackChanged || !result.track.hasTrack {
            artworkImage = nil
            lastArtworkURL = nil
            lastArtworkDataSignature = nil
            accentColorRGB = result.track.sourceApp.accentRGB
        }

        if trackChanged {
            let wantsLyrics = settings.syncedLyricsEnabled
                || isLyricsDrawerOpen
            if result.track.hasTrack && wantsLyrics {
                triggerLyricsFetchIfNeeded(for: result.track)
            } else {
                lyricsState = .idle
                lastLyricsTrackID = nil
            }
            if settings.songChangeNotificationsEnabled && result.track.hasTrack && result.track.playbackState == .playing {
                let snapshot = result.track
                DispatchQueue.main.async { [weak self] in
                    self?.onTrackChangedNotification?(snapshot)
                }
            }
        }

        if playbackChanged || trackChanged {
            reconfigureTimers()
            if settings.autoHideWhenStopped || (isScreenLocked && settings.enabledSurfaces.contains(.lockScreen)) {
                DispatchQueue.main.async { [weak self] in
                    self?.onSurfacesChanged?()
                }
            }
        }
    }

    public func toggleLockScreenPreview() {
        isLockScreenPreviewActive.toggle()
    }

    public func dismissLockScreenPreview() {
        isLockScreenPreviewActive = false
    }

    public var shouldShowLockScreenPlayer: Bool {
        guard settings.isEnabled else { return false }
        if isLockScreenPreviewActive {
            return true
        }
        return isScreenLocked && settings.enabledSurfaces.contains(.lockScreen)
    }

    public func shutdown() {
        backend.stopObservingChanges()
        removeSystemVolumeObservers()
        pollTimer?.invalidate()
        pollTimer = nil
        visualTimer?.invalidate()
        visualTimer = nil
        lyricsTask?.cancel()
        lyricsTask = nil
        artworkTask?.cancel()
        artworkTask = nil
        queueTask?.cancel()
        queueTask = nil
        seekColdWorkItem?.cancel()
        seekColdWorkItem = nil
        seekThrottleWorkItem?.cancel()
        seekThrottleWorkItem = nil
        pendingThrottleSeek = nil
        lastSeekDispatchTime = 0
        pendingColdSeekFraction = 0
        pendingColdSeekFallbackSeconds = 0
        for obs in screenObservers {
            NSWorkspace.shared.notificationCenter.removeObserver(obs)
        }
        screenObservers.removeAll()
        for obs in lockObservers {
            DistributedNotificationCenter.default().removeObserver(obs)
        }
        lockObservers.removeAll()
    }

    // MARK: - Timers & Energy Efficiency

    public var hasActiveDesktopSurface: Bool {
        guard settings.isEnabled else { return false }
        return settings.enabledSurfaces.contains(.floating)
            || shouldShowLockScreenPlayer
    }

    public var shouldPoll: Bool {
        guard settings.isEnabled, !isDisplayAsleep else { return false }
        return hasActiveDesktopSurface || isUIConsumerVisible
    }

    private var visualTickCounter: Int = 0

    public var desiredPollInterval: TimeInterval {
        if !shouldPoll { return 0 }
        return track.playbackState == .playing ? 6.0 : 8.0
    }

    private func reconfigureTimers() {
        guard allowAutomaticTimers else { return }

        pollTimer?.invalidate()
        pollTimer = nil

        let interval = desiredPollInterval
        if interval > 0 {
            let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
                self?.pollNow()
            }
            timer.tolerance = interval * 0.25
            RunLoop.main.add(timer, forMode: .common)
            pollTimer = timer
        }

        visualTimer?.invalidate()
        visualTimer = nil

        let isPlaying = track.playbackState == .playing
        let wantsVisuals = shouldPoll && (settings.waveformEnabled || settings.soundGlowEnabled || settings.syncedLyricsEnabled)
        let needsDecayTail = shouldPoll && !isPlaying && (visuals.waveformBands.contains(where: { $0 > 0.085 }) || visuals.soundGlowStrength > 0.008)
        if (wantsVisuals && isPlaying) || needsDecayTail {
            let timer = Timer(timeInterval: 1.0 / 20.0, repeats: true) { [weak self] _ in
                self?.stepVisuals()
            }
            timer.tolerance = 0.012
            RunLoop.main.add(timer, forMode: .common)
            visualTimer = timer
        } else if !shouldPoll {
            visuals.waveformBands = Array(repeating: 0.08, count: 16)
            visuals.soundGlowStrength = 0.0
        }
    }

    public func stepVisuals() {
        let isPlaying = track.playbackState == .playing
        visualTickCounter &+= 1
        if isPlaying {
            visualPhase += 0.1125
            let est = track.estimatedElapsed()
            if visualTickCounter % 4 == 0 || abs(est - visuals.liveElapsed) >= 0.4 {
                visuals.liveElapsed = est
            }
            refreshActiveLyricIndex(elapsedOverride: est)
        }
        let target = isPlaying
            ? WaveformSmoothingMath.reactiveBands(phase: visualPhase, barCount: 16, playing: true)
            : Array(repeating: 0.08, count: 16)
        let releaseCoeff = isPlaying ? 0.16 : 0.10
        let nextBands = WaveformSmoothingMath.smooth(current: visuals.waveformBands, target: target, attack: 0.34, release: releaseCoeff)
        if settings.waveformEnabled || settings.soundGlowEnabled || !isPlaying {
            visuals.waveformBands = nextBands
        }
        let targetGlow = (settings.soundGlowEnabled && isPlaying)
            ? WaveformSmoothingMath.glowStrength(from: nextBands, intensity: settings.soundGlowIntensity)
            : 0.0
        if isPlaying {
            if abs(targetGlow - visuals.soundGlowStrength) > 0.002 {
                visuals.soundGlowStrength = targetGlow
            }
        } else {
            let decayed = visuals.soundGlowStrength * 0.86
            visuals.soundGlowStrength = decayed < 0.004 ? 0.0 : decayed
            let settled = !visuals.waveformBands.contains(where: { $0 > 0.084 }) && visuals.soundGlowStrength == 0.0
            if settled {
                visuals.waveformBands = Array(repeating: 0.08, count: 16)
                visualTimer?.invalidate()
                visualTimer = nil
            }
        }
    }

    private func refreshActiveLyricIndex(elapsedOverride: TimeInterval? = nil) {
        guard case .synced(let lines) = lyricsState else {
            if activeLyricIndex != nil {
                activeLyricIndex = nil
            }
            return
        }
        let baseElapsed = elapsedOverride ?? visuals.liveElapsed
        let lead: TimeInterval = (track.playbackState == .playing) ? Self.naturalLyricsLeadSeconds : 0.0
        let effective = max(0, baseElapsed + currentLyricsOffset + lead)
        let nextIdx = LRCParser.activeLineIndex(for: effective, in: lines)
        if activeLyricIndex != nextIdx {
            activeLyricIndex = nextIdx
        }
    }

    private static let blurCIContext = CIContext(options: [.useSoftwareRenderer: false])

    private func rebuildBlurredAmbientArtwork(from image: NSImage?) {
        guard let image else {
            blurredAmbientArtwork = nil
            return
        }
        guard let tiff = image.tiffRepresentation, let ciInput = CIImage(data: tiff) else {
            blurredAmbientArtwork = image
            return
        }
        let targetSide: CGFloat = 140
        let scaleX = targetSide / max(1, ciInput.extent.width)
        let scaleY = targetSide / max(1, ciInput.extent.height)
        let scaled = ciInput.transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))
        let clamped = scaled.clampedToExtent()
        guard let blurFilter = CIFilter(name: "CIGaussianBlur") else {
            blurredAmbientArtwork = image
            return
        }
        blurFilter.setValue(clamped, forKey: kCIInputImageKey)
        blurFilter.setValue(18.0, forKey: kCIInputRadiusKey)
        guard let blurred = blurFilter.outputImage?.cropped(to: scaled.extent) else {
            blurredAmbientArtwork = image
            return
        }
        let satFilter = CIFilter(name: "CIColorControls")
        satFilter?.setValue(blurred, forKey: kCIInputImageKey)
        satFilter?.setValue(1.22, forKey: kCIInputSaturationKey)
        let finalCI = satFilter?.outputImage ?? blurred
        if let cgImage = Self.blurCIContext.createCGImage(finalCI, from: scaled.extent) {
            blurredAmbientArtwork = NSImage(cgImage: cgImage, size: NSSize(width: targetSide, height: targetSide))
        } else {
            blurredAmbientArtwork = image
        }
    }

    // MARK: - Lyrics & Artwork

    public func refreshLyrics(force: Bool = false) {
        guard track.hasTrack else {
            lyricsState = .idle
            return
        }
        if force {
            cacheLock.lock()
            lyricsCache.removeValue(forKey: track.id)
            cacheLock.unlock()
            lastLyricsTrackID = nil
            triggerLyricsFetchIfNeeded(for: track, force: true)
            return
        }
        switch lyricsState {
        case .synced, .plain, .loading:
            if lastLyricsTrackID == track.id { return }
        case .idle, .unavailable:
            break
        }
        triggerLyricsFetchIfNeeded(for: track, force: true)
    }

    private func triggerLyricsFetchIfNeeded(for snapshot: TrackSnapshot, force: Bool = false) {
        guard snapshot.hasTrack else {
            lyricsState = .idle
            return
        }
        if !force && lastLyricsTrackID == snapshot.id {
            return
        }
        lastLyricsTrackID = snapshot.id

        cacheLock.lock()
        if !force, let cached = lyricsCache[snapshot.id] {
            cacheLock.unlock()
            lyricsState = cached
            return
        }
        cacheLock.unlock()

        lyricsTask?.cancel()
        lyricsState = .loading(trackID: snapshot.id)
        let fetcher = lyricsFetcher
        lyricsTask = Task { [weak self] in
            let state = await fetcher.fetchLyrics(
                title: snapshot.title,
                artist: snapshot.artist,
                album: snapshot.album,
                duration: snapshot.duration
            )
            guard !Task.isCancelled else { return }
            await MainActor.run { [weak self] in
                guard let self else { return }
                if case .synced = state {
                    self.cacheLock.lock()
                    if self.lyricsCache.count > 64 {
                        self.lyricsCache.removeAll()
                    }
                    self.lyricsCache[snapshot.id] = state
                    self.cacheLock.unlock()
                } else if case .plain = state {
                    self.cacheLock.lock()
                    if self.lyricsCache.count > 64 {
                        self.lyricsCache.removeAll()
                    }
                    self.lyricsCache[snapshot.id] = state
                    self.cacheLock.unlock()
                }
                if self.track.id == snapshot.id {
                    self.lyricsState = state
                }
            }
        }
    }

    private static func artworkDataSignature(_ data: Data) -> (count: Int, hash: UInt64) {
        var hash: UInt64 = 14695981039346656037
        let prime: UInt64 = 1099511628211
        let count = data.count
        guard count > 0 else { return (0, hash) }
        data.withUnsafeBytes { raw in
            let bytes = raw.bindMemory(to: UInt8.self)
            let step = max(1, count / 192)
            var index = 0
            while index < count {
                hash ^= UInt64(bytes[index])
                hash = hash &* prime
                index += step
            }
            hash ^= UInt64(bytes[count - 1])
            hash = hash &* prime
        }
        return (count, hash)
    }

    private func loadArtworkFromURLIfNeeded(_ urlString: String, fallbackRGB: (Double, Double, Double)) {
        if lastArtworkURL == urlString, artworkImage != nil { return }
        lastArtworkURL = urlString

        cacheLock.lock()
        if let cached = artworkCache[urlString] {
            cacheLock.unlock()
            artworkImage = cached
            accentColorRGB = Self.extractAccentRGB(from: cached) ?? fallbackRGB
            return
        }
        cacheLock.unlock()

        guard let url = URL(string: urlString) else { return }
        artworkTask?.cancel()
        artworkTask = Task { [weak self] in
            do {
                let (data, _) = try await URLSession.shared.data(from: url)
                guard !Task.isCancelled, let img = NSImage(data: data) else { return }
                let accent = Self.extractAccentRGB(from: img) ?? fallbackRGB
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    self.cacheLock.lock()
                    if self.artworkCache.count > 32 {
                        self.artworkCache.removeAll()
                    }
                    self.artworkCache[urlString] = img
                    self.cacheLock.unlock()
                    if self.lastArtworkURL == urlString {
                        self.artworkImage = img
                        self.accentColorRGB = accent
                    }
                }
            } catch {
                // Keep fallback artwork state silently on transient network error.
            }
        }
    }

    private func triggerFallbackQueueFetchIfNeeded(for snapshot: TrackSnapshot) {
        guard snapshot.hasTrack else { return }
        lastQueueFetchTrackID = snapshot.id
        let context = queueContextKey(for: snapshot)
        let removedIDs = removedQueueItemIDsByContext[context] ?? []

        cacheLock.lock()
        if let cached = queueCache[snapshot.id], !cached.isEmpty {
            let filtered = cached.filter { !removedIDs.contains($0.id) }
            cacheLock.unlock()
            queue = filtered
            return
        }
        cacheLock.unlock()

        queueTask?.cancel()
        isQueueLoading = true
        queueTask = Task { [weak self] in
            let resolved = await Self.fetchITunesUpNextQueue(for: snapshot)
            guard !Task.isCancelled else {
                await MainActor.run { [weak self] in
                    self?.isQueueLoading = false
                }
                return
            }
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.isQueueLoading = false
                let latestRemoved = self.removedQueueItemIDsByContext[context] ?? []
                let finalItems = resolved.filter { !latestRemoved.contains($0.id) }
                if !finalItems.isEmpty {
                    self.cacheLock.lock()
                    if self.queueCache.count > 48 {
                        self.queueCache.removeAll()
                    }
                    self.queueCache[snapshot.id] = finalItems
                    self.cacheLock.unlock()
                }
                if self.track.id == snapshot.id && (self.queue.isEmpty || self.queue != finalItems) {
                    self.queue = finalItems
                }
            }
        }
    }

    private static func fetchITunesUpNextQueue(for snapshot: TrackSnapshot) async -> [MusicQueueItem] {
        let artist = snapshot.artist.trimmingCharacters(in: .whitespacesAndNewlines)
        let album = snapshot.album.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = snapshot.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !artist.isEmpty || !title.isEmpty else { return [] }

        var items: [MusicQueueItem] = []

        // 1. Try album tracklist lookup so Playing Next mirrors the album's real upcoming order.
        if !album.isEmpty {
            let query = [artist, album].filter { !$0.isEmpty }.joined(separator: " ")
            if let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
               let searchURL = URL(string: "https://itunes.apple.com/search?term=\(encoded)&entity=album&limit=4") {
                if let (data, _) = try? await URLSession.shared.data(from: searchURL),
                   let collectionID = extractCollectionID(from: data, preferredAlbum: album) {
                    if let lookupURL = URL(string: "https://itunes.apple.com/lookup?id=\(collectionID)&entity=song"),
                       let (lookupData, _) = try? await URLSession.shared.data(from: lookupURL) {
                        items = parseITunesQueueResponse(data: lookupData, currentTitle: title, sourceApp: snapshot.sourceApp)
                    }
                }
            }
        }

        // 2. Fallback or top-up with top songs by the same artist (e.g., singles or last track of album).
        if items.count < 2, !artist.isEmpty {
            if let encoded = artist.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
               let artistURL = URL(string: "https://itunes.apple.com/search?term=\(encoded)&entity=song&limit=14") {
                if let (data, _) = try? await URLSession.shared.data(from: artistURL) {
                    let artistTracks = parseITunesQueueResponse(data: data, currentTitle: title, sourceApp: snapshot.sourceApp)
                    var seen = Set(items.map { $0.title.lowercased() })
                    for track in artistTracks {
                        let key = track.title.lowercased()
                        if !seen.contains(key) {
                            seen.insert(key)
                            items.append(track)
                        }
                        if items.count >= 12 { break }
                    }
                }
            }
        }

        return Array(items.prefix(12))
    }

    private static func extractCollectionID(from data: Data, preferredAlbum: String) -> Int? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = json["results"] as? [[String: Any]] else {
            return nil
        }
        let needle = preferredAlbum.lowercased()
        if let exact = results.first(where: { ($0["collectionName"] as? String)?.lowercased() == needle }),
           let cid = exact["collectionId"] as? Int {
            return cid
        }
        if let partial = results.first(where: { ($0["collectionName"] as? String)?.lowercased().contains(needle) == true }),
           let cid = partial["collectionId"] as? Int {
            return cid
        }
        return results.first?["collectionId"] as? Int
    }

    public static func parseITunesQueueResponse(
        data: Data,
        currentTitle: String,
        sourceApp: MusicSourceApp
    ) -> [MusicQueueItem] {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = json["results"] as? [[String: Any]] else {
            return []
        }
        let normalizedCurrent = currentTitle.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var allSongs: [MusicQueueItem] = []
        var currentIndex: Int? = nil
        var seenTitles = Set<String>()

        for (idx, row) in results.enumerated() {
            guard (row["wrapperType"] as? String) == "track",
                  let name = row["trackName"] as? String else {
                continue
            }
            let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleanName.isEmpty else { continue }
            let lower = cleanName.lowercased()
            if lower == normalizedCurrent {
                currentIndex = allSongs.count
                continue
            }
            guard !seenTitles.contains(lower) else { continue }
            seenTitles.insert(lower)

            let artist = (row["artistName"] as? String) ?? ""
            let album = (row["collectionName"] as? String) ?? ""
            let millis = (row["trackTimeMillis"] as? Double) ?? 0
            let artwork = (row["artworkUrl100"] as? String) ?? (row["artworkUrl60"] as? String)
            let trackID = (row["trackId"] as? Int).map { "itunes-\($0)" } ?? "itunes-\(idx)-\(lower)"

            allSongs.append(MusicQueueItem(
                id: trackID,
                title: cleanName,
                artist: artist,
                album: album,
                duration: millis > 0 ? millis / 1000.0 : 0,
                sourceApp: sourceApp,
                artworkURL: artwork,
                persistentID: nil
            ))
        }

        if let currentIndex, currentIndex < allSongs.count {
            let upcoming = Array(allSongs[currentIndex...])
            if !upcoming.isEmpty {
                return Array(upcoming.prefix(12))
            }
        }
        return Array(allSongs.prefix(12))
    }

    public static func extractAccentRGB(from image: NSImage) -> (Double, Double, Double)? {
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return nil
        }
        let width = 8
        let height = 8
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        guard let ctx = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }
        ctx.interpolationQuality = .low
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        var bestScore = -1.0
        var bestRGB: (Double, Double, Double)?
        for i in 0..<(width * height) {
            let r = Double(pixels[i * 4]) / 255.0
            let g = Double(pixels[i * 4 + 1]) / 255.0
            let b = Double(pixels[i * 4 + 2]) / 255.0
            let maxC = max(r, max(g, b))
            let minC = min(r, min(g, b))
            let sat = maxC > 0 ? (maxC - minC) / maxC : 0
            let lum = 0.299 * r + 0.587 * g + 0.114 * b
            if lum < 0.15 || lum > 0.92 { continue }
            let score = sat * 1.4 + (1.0 - abs(lum - 0.55))
            if score > bestScore {
                bestScore = score
                bestRGB = (r, g, b)
            }
        }
        return bestRGB
    }

    private func installScreenSleepObservers() {
        let nc = NSWorkspace.shared.notificationCenter
        let sleepObs = nc.addObserver(
            forName: NSWorkspace.screensDidSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.isDisplayAsleep = true
            self?.reconfigureTimers()
        }
        let wakeObs = nc.addObserver(
            forName: NSWorkspace.screensDidWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.isDisplayAsleep = false
            self?.reconfigureTimers()
            self?.pollNow()
        }
        screenObservers = [sleepObs, wakeObs]

        let dnc = DistributedNotificationCenter.default()
        let lockedObs = dnc.addObserver(
            forName: Notification.Name("com.apple.screenIsLocked"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.isScreenLocked = true
        }
        let unlockedObs = dnc.addObserver(
            forName: Notification.Name("com.apple.screenIsUnlocked"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.isScreenLocked = false
        }
        lockObservers = [lockedObs, unlockedObs]
    }

    // MARK: - Persistence

    private static func loadSettings(from defaults: UserDefaults, key: String) -> MusicPlayerSettings {
        guard let data = defaults.data(forKey: key),
              let decoded = try? JSONDecoder().decode(MusicPlayerSettings.self, from: data) else {
            return .default
        }
        return decoded
    }

    private func persistSettings() {
        if let encoded = try? JSONEncoder().encode(settings) {
            userDefaults.set(encoded, forKey: storageKey)
        }
    }

    private static func loadHistory(from defaults: UserDefaults, key: String) -> [MusicQueueItem] {
        guard let data = defaults.data(forKey: key),
              let decoded = try? JSONDecoder().decode([MusicQueueItem].self, from: data) else {
            return []
        }
        return Array(decoded.prefix(30))
    }

    private static func saveHistory(_ items: [MusicQueueItem], to defaults: UserDefaults, key: String) {
        if let encoded = try? JSONEncoder().encode(Array(items.prefix(30))) {
            defaults.set(encoded, forKey: key)
        }
    }

    private static func loadLyricsOffsets(from defaults: UserDefaults, key: String) -> [String: TimeInterval] {
        guard let data = defaults.data(forKey: key),
              let decoded = try? JSONDecoder().decode([String: TimeInterval].self, from: data) else {
            return [:]
        }
        return decoded
    }

    private static func saveLyricsOffsets(_ map: [String: TimeInterval], to defaults: UserDefaults, key: String) {
        if let encoded = try? JSONEncoder().encode(map) {
            defaults.set(encoded, forKey: key)
        }
    }
}
