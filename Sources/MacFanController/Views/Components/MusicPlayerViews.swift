import AppKit
import SwiftUI

public struct MusicPlayerDashboardView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Bindable public var viewModel: FanViewModel
    @Bindable public var musicManager: MusicPlayerManager

    public init(viewModel: FanViewModel, musicManager: MusicPlayerManager) {
        self.viewModel = viewModel
        self.musicManager = musicManager
    }

    private var accentColor: Color {
        let rgb = musicManager.accentColorRGB
        return Color(red: rgb.0, green: rgb.1, blue: rgb.2)
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TrioMetrics.groupSpacing) {
                headerRow
                nowPlayingHeroCard
                surfacesGroup
                appearanceGroup
                searchAnywhereGroup
                supportedAppsGroup
            }
            .padding(.horizontal, TrioMetrics.pageMargin)
            .padding(.top, 26)
            .padding(.bottom, 28)
        }
        .onAppear {
            musicManager.setUIConsumerVisible(true)
        }
        .onDisappear {
            musicManager.setUIConsumerVisible(false)
        }
    }

    private var headerRow: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(L("Music Player", "音樂播放器"))
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(.primary)
                    statusPill
                }
                Text(L("Liquid Glass player for Apple Music, Spotify, YouTube & Control Center with Floating, Lock Screen, and Synced Lyrics", "支援 Apple Music、Spotify、YouTube 與控制中心的液態玻璃播放器，提供懸浮、鎖定畫面與同步歌詞"))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            HStack(spacing: 8) {
                Text(musicManager.settings.isEnabled ? L("Enabled", "已啟用") : L("Disabled", "已停用"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(musicManager.settings.isEnabled ? accentColor : .secondary)
                Toggle("", isOn: $musicManager.settings.isEnabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
            }
        }
    }

    private var statusPill: some View {
        let playing = musicManager.track.playbackState == .playing
        let activeCount = musicManager.settings.enabledSurfaces.count
        let label: String = {
            if !musicManager.settings.isEnabled {
                return L("Off", "已關閉")
            }
            if playing {
                return "\(musicManager.track.sourceApp.displayName) · " + L("Playing", "播放中")
            }
            return L("\(activeCount) Surface\(activeCount == 1 ? "" : "s") Active", "已啟用 \(activeCount) 個播放器")
        }()
        return HStack(spacing: 5) {
            Circle()
                .fill(playing ? accentColor : Color.secondary.opacity(0.6))
                .frame(width: 6.5, height: 6.5)
            Text(label)
                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                .foregroundStyle(playing ? accentColor : .secondary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background((playing ? accentColor : Color.primary).opacity(playing ? 0.14 : 0.06), in: Capsule())
    }

    private var nowPlayingHeroCard: some View {
        let isDark = colorScheme == .dark
        let track = musicManager.track
        let glowOpacity = musicManager.settings.soundGlowEnabled
            ? (0.14 + musicManager.soundGlowStrength * 0.28)
            : 0.0

        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                artworkThumbnail(size: 74, cornerRadius: 14)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Image(systemName: track.sourceApp.symbolName)
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(track.sourceApp.displayName)
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .foregroundStyle(accentColor)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(accentColor.opacity(0.14), in: Capsule())

                    Text(track.hasTrack ? track.title : L("Nothing Playing", "目前沒有播放中的音樂"))
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Text(track.hasTrack ? (track.displaySubtitle.isEmpty ? track.sourceApp.displayName : track.displaySubtitle) : L("Play music in Apple Music, Spotify, YouTube, or any browser", "在 Apple Music、Spotify、YouTube 或瀏覽器播放音樂即可同步"))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    if let lyric = musicManager.activeLyricLine() {
                        Text(lyric.text)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(accentColor)
                            .lineLimit(1)
                    }
                }
                Spacer()
                if musicManager.settings.waveformEnabled {
                    inlineWaveformBars(count: 10, height: 28)
                }
            }

            if track.duration > 0 {
                VStack(spacing: 4) {
                    Slider(
                        value: Binding(
                            get: { min(musicManager.liveElapsed, track.duration) },
                            set: { musicManager.seek(to: $0) }
                        ),
                        in: 0...max(track.duration, 1)
                    )
                    .tint(accentColor)
                    .controlSize(.small)

                    HStack {
                        Text(MusicTimeFormatter.format(musicManager.liveElapsed))
                        Spacer()
                        Text(MusicTimeFormatter.format(track.duration))
                    }
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 14) {
                Button(action: { musicManager.toggleShuffle() }) {
                    Image(systemName: "shuffle")
                        .foregroundStyle(track.shuffleEnabled ? accentColor : .secondary)
                }
                .buttonStyle(.plain)

                Spacer()

                Button(action: { musicManager.previousTrack() }) {
                    Image(systemName: "backward.fill")
                        .font(.system(size: 16))
                }
                .buttonStyle(.plain)

                Button(action: { musicManager.playPause() }) {
                    Image(systemName: track.playbackState == .playing ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 32))
                        .foregroundStyle(accentColor)
                }
                .buttonStyle(.plain)

                Button(action: { musicManager.nextTrack() }) {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 16))
                }
                .buttonStyle(.plain)

                Spacer()

                Button(action: { musicManager.cycleRepeat() }) {
                    Image(systemName: track.repeatMode.symbolName)
                        .foregroundStyle(track.repeatMode == .off ? .secondary : accentColor)
                }
                .buttonStyle(.plain)

                Button(action: { musicManager.toggleLike() }) {
                    Image(systemName: track.isLiked ? "heart.fill" : "heart")
                        .foregroundStyle(track.isLiked ? .pink : .secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .background {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(isDark ? Color.white.opacity(0.06) : Color.black.opacity(0.035))
                if glowOpacity > 0.01 {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(
                            RadialGradient(
                                colors: [accentColor.opacity(glowOpacity), .clear],
                                center: .topLeading,
                                startRadius: 10,
                                endRadius: 340
                            )
                        )
                }
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(isDark ? 0.24 : 0.6), accentColor.opacity(0.28)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
    }

    private var surfacesGroup: some View {
        TrioSettingsGroup(L("Player Surfaces", "播放器介面")) {
            ForEach(Array(MusicPlayerSurface.allCases.enumerated()), id: \.element.id) { index, surface in
                if index > 0 {
                    TrioSettingsDivider()
                }
                HStack(spacing: 12) {
                    TrioSettingsIcon(symbol: surface.symbolName, tint: surfaceTint(surface))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(surface.title)
                            .font(.system(size: 13, weight: .medium))
                        Text(surface.subtitle)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle(
                        "",
                        isOn: Binding(
                            get: { musicManager.settings.enabledSurfaces.contains(surface) },
                            set: { musicManager.setSurface(surface, enabled: $0) }
                        )
                    )
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .disabled(!musicManager.settings.isEnabled)
                }
                .padding(.horizontal, TrioMetrics.rowPaddingH)
                .padding(.vertical, TrioMetrics.rowPaddingV)
            }
        }
    }

    private var appearanceGroup: some View {
        TrioSettingsGroup(L("Playback & Display", "播放與顯示")) {
            toggleRow(
                icon: "arrow.up.left.and.arrow.down.right",
                tint: .blue,
                title: L("Hide in Full Screen", "全屏幕自動隱藏"),
                subtitle: L("Automatically hide the floating player during full-screen videos and apps, and restore it immediately on exit", "於全屏幕睇劇或全螢幕 App 時自動隱藏懸浮播放器，退出全屏幕即刻恢復顯示"),
                isOn: $musicManager.settings.hideFloatingInFullscreen
            )

            TrioSettingsDivider()

            HStack(spacing: 12) {
                TrioSettingsIcon(symbol: "macwindow.on.rectangle", tint: .purple)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Preview Lock Screen Player", "預覽鎖定畫面播放器"))
                        .font(.system(size: 13, weight: .medium))
                    Text(L("Test the full-screen Lock Screen artwork, clock, and synced lyrics now (press Esc to close)", "立即預覽全螢幕鎖定畫面封面、時鐘與同步歌詞（按 Esc 結束）"))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button(musicManager.isLockScreenPreviewActive ? L("Close Preview", "結束預覽") : L("Preview", "立即預覽")) {
                    musicManager.toggleLockScreenPreview()
                }
                .buttonStyle(.borderedProminent)
                .tint(accentColor)
                .controlSize(.small)
            }
            .padding(.horizontal, TrioMetrics.rowPaddingH)
            .padding(.vertical, TrioMetrics.rowPaddingV)
        }
    }

    private var searchAnywhereGroup: some View {
        TrioSettingsGroup(L("Search Anywhere", "全域音樂搜尋")) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    TrioSettingsIcon(symbol: musicManager.settings.preferredSearchProvider.symbolName, tint: Color(
                        red: musicManager.settings.preferredSearchProvider.sourceApp.accentRGB.0,
                        green: musicManager.settings.preferredSearchProvider.sourceApp.accentRGB.1,
                        blue: musicManager.settings.preferredSearchProvider.sourceApp.accentRGB.2
                    ))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("Default Search & Play App", "預設搜尋及播放程式"))
                            .font(.system(size: 13, weight: .medium))
                        Text(L("Choose whether search results open and play in Apple Music, Spotify, or YouTube Music", "設定搜尋歌曲時預設使用 Apple Music、Spotify 或 YouTube Music 播放"))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Picker("", selection: Binding(
                        get: { musicManager.settings.preferredSearchProvider },
                        set: { musicManager.setPreferredSearchProvider($0) }
                    )) {
                        ForEach(MusicSearchProvider.allCases) { provider in
                            Text(provider.title).tag(provider)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: TrioMetrics.menuPickerWidth)
                }

                Divider()

                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField(L("Search tracks or artists in \(musicManager.settings.preferredSearchProvider.title)…", "在 \(musicManager.settings.preferredSearchProvider.title) 搜尋歌曲或歌手…"), text: $musicManager.searchQuery)
                        .textFieldStyle(.plain)
                        .onSubmit {
                            musicManager.performSearch()
                        }
                    if !musicManager.searchQuery.isEmpty {
                        Button(action: {
                            musicManager.searchQuery = ""
                            musicManager.performSearch("")
                        }) {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                    Button(L("Search", "搜尋")) {
                        musicManager.performSearch()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(accentColor)
                    .controlSize(.small)
                }
                .padding(10)
                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                if !musicManager.searchResults.isEmpty {
                    VStack(spacing: 4) {
                        ForEach(musicManager.searchResults.prefix(6)) { item in
                            Button(action: { musicManager.playSearchResult(item) }) {
                                HStack(spacing: 10) {
                                    Image(systemName: item.sourceApp.symbolName)
                                        .foregroundStyle(Color(red: item.sourceApp.accentRGB.0, green: item.sourceApp.accentRGB.1, blue: item.sourceApp.accentRGB.2))
                                        .frame(width: 18)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(item.title)
                                            .font(.system(size: 12.5, weight: .medium))
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                        Text(item.artist)
                                            .font(.system(size: 11))
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    Image(systemName: "play.fill")
                                        .font(.system(size: 10))
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                                .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(TrioMetrics.rowPaddingH)
        }
    }

    private var supportedAppsGroup: some View {
        let sources: [MusicSourceApp] = [.appleMusic, .spotify, .youtubeMusic, .youtube]
        return TrioSettingsGroup(L("Quick Launch Music Apps", "快速開啟音樂應用程式")) {
            HStack(spacing: 10) {
                ForEach(sources) { source in
                    let tint = Color(red: source.accentRGB.0, green: source.accentRGB.1, blue: source.accentRGB.2)
                    Button(action: {
                        musicManager.playSearchResult(MusicSearchResult(title: "", artist: "", sourceApp: source))
                    }) {
                        HStack(spacing: 6) {
                            Image(systemName: source.symbolName)
                                .foregroundStyle(tint)
                            Text(source.displayName)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.primary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(tint.opacity(0.10), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(tint.opacity(0.22), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(TrioMetrics.rowPaddingH)
        }
    }

    private func toggleRow(icon: String, tint: Color, title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 12) {
            TrioSettingsIcon(symbol: icon, tint: tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
        }
        .padding(.horizontal, TrioMetrics.rowPaddingH)
        .padding(.vertical, TrioMetrics.rowPaddingV)
    }

    private func artworkThumbnail(size: CGFloat, cornerRadius: CGFloat) -> some View {
        Group {
            if let img = musicManager.artworkImage {
                Image(nsImage: img)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    LinearGradient(
                        colors: [accentColor.opacity(0.75), accentColor.opacity(0.28)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    Image(systemName: "music.note")
                        .font(.system(size: size * 0.36, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .shadow(color: accentColor.opacity(musicManager.settings.soundGlowEnabled ? 0.35 : 0.12), radius: 10, y: 4)
    }

    private func inlineWaveformBars(count: Int, height: CGFloat) -> some View {
        HStack(alignment: .center, spacing: 3) {
            ForEach(0..<count, id: \.self) { idx in
                let val = idx < musicManager.waveformBands.count ? musicManager.waveformBands[idx] : 0.12
                Capsule()
                    .fill(accentColor.gradient)
                    .frame(width: 3, height: max(4, height * CGFloat(val)))
            }
        }
        .frame(height: height)
    }

    private func surfaceTint(_ surface: MusicPlayerSurface) -> Color {
        switch surface {
        case .floating: return .pink
        case .lockScreen: return .mint
        }
    }
}

// MARK: - Menu Bar Mini Card (Embedded in MenuBarPopupView summaryPage)

public struct MenuBarMusicMiniCard: View {
    @Environment(\.colorScheme) private var colorScheme
    @Bindable public var musicManager: MusicPlayerManager
    public var onOpenDetail: () -> Void

    public init(musicManager: MusicPlayerManager, onOpenDetail: @escaping () -> Void) {
        self.musicManager = musicManager
        self.onOpenDetail = onOpenDetail
    }

    private var accentColor: Color {
        let rgb = musicManager.accentColorRGB
        return Color(red: rgb.0, green: rgb.1, blue: rgb.2)
    }

    public var body: some View {
        let isDark = colorScheme == .dark
        let track = musicManager.track
        let playing = track.playbackState == .playing

        VStack(spacing: 7) {
            HStack(spacing: 9) {
                Group {
                    if let img = musicManager.artworkImage {
                        Image(nsImage: img)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } else {
                        ZStack {
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(accentColor.opacity(0.22))
                            Image(systemName: track.hasTrack ? track.sourceApp.symbolName : "music.note")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(accentColor)
                        }
                    }
                }
                .frame(width: 32, height: 32)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))

                Button(action: onOpenDetail) {
                    VStack(alignment: .leading, spacing: 1.5) {
                        Text(track.hasTrack ? track.title : L("Music Player", "音樂播放器"))
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Text(track.hasTrack ? (track.artist.isEmpty ? track.sourceApp.displayName : track.artist) : L("Floating · Lock Screen · Lyrics", "懸浮 · 鎖屏 · 同步歌詞"))
                            .font(.system(size: 10, design: .rounded))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                HStack(spacing: 6) {
                    Button(action: { musicManager.previousTrack() }) {
                        Image(systemName: "backward.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)

                    Button(action: { musicManager.playPause() }) {
                        Image(systemName: playing ? "pause.fill" : "play.fill")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(accentColor)
                            .frame(width: 22, height: 22)
                            .background(accentColor.opacity(0.16), in: Circle())
                    }
                    .buttonStyle(.plain)

                    Button(action: { musicManager.nextTrack() }) {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)

                    Button(action: onOpenDetail) {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }

            HStack(spacing: 6) {
                surfaceQuickToggleButton(
                    surface: .floating,
                    title: L("Floating", "懸浮播放器"),
                    tint: .pink
                )
                surfaceQuickToggleButton(
                    surface: .lockScreen,
                    title: L("Lock Screen", "鎖屏顯示"),
                    tint: .mint
                )
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(playing ? accentColor.opacity(isDark ? 0.14 : 0.08) : Color.primary.opacity(isDark ? 0.08 : 0.055))
        }
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(playing ? accentColor.opacity(0.32) : Color.primary.opacity(0.08), lineWidth: 1)
        )
        .onAppear {
            musicManager.setUIConsumerVisible(true)
        }
        .onDisappear {
            musicManager.setUIConsumerVisible(false)
        }
    }

    private func surfaceQuickToggleButton(surface: MusicPlayerSurface, title: String, tint: Color) -> some View {
        let isDark = colorScheme == .dark
        let active = musicManager.settings.isSurfaceEnabled(surface)
        return Button {
            if active {
                musicManager.setSurface(surface, enabled: false)
            } else {
                if !musicManager.settings.isEnabled {
                    musicManager.settings.isEnabled = true
                }
                musicManager.setSurface(surface, enabled: true)
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: surface.symbolName)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(active ? tint : .secondary)
                Text(title)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(active ? .primary : .secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 2)
                Text(active ? L("ON", "開") : L("OFF", "關"))
                    .font(.system(size: 8.5, weight: .bold, design: .rounded))
                    .foregroundStyle(active ? tint : .secondary)
                    .padding(.horizontal, 4.5)
                    .padding(.vertical, 1)
                    .background(
                        (active ? tint.opacity(0.18) : Color.primary.opacity(isDark ? 0.08 : 0.06)),
                        in: Capsule()
                    )
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 4.5)
            .frame(maxWidth: .infinity)
            .background(
                active ? tint.opacity(isDark ? 0.16 : 0.11) : Color.primary.opacity(isDark ? 0.06 : 0.04),
                in: RoundedRectangle(cornerRadius: 6.5, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                    .strokeBorder(active ? tint.opacity(0.35) : Color.primary.opacity(0.08), lineWidth: 0.8)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Menu Bar Popover Detail Page (332pt)

public struct PopoverMusicPlayerPage: View {
    @Environment(\.colorScheme) private var colorScheme
    @Bindable public var musicManager: MusicPlayerManager
    public var onBack: () -> Void
    public var onOpenDashboard: () -> Void

    public init(
        musicManager: MusicPlayerManager,
        onBack: @escaping () -> Void,
        onOpenDashboard: @escaping () -> Void
    ) {
        self.musicManager = musicManager
        self.onBack = onBack
        self.onOpenDashboard = onOpenDashboard
    }

    private var accentColor: Color {
        let rgb = musicManager.accentColorRGB
        return Color(red: rgb.0, green: rgb.1, blue: rgb.2)
    }

    public var body: some View {
        let track = musicManager.track
        let isDark = colorScheme == .dark

        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Button(action: onBack) {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 11, weight: .semibold))
                        Text(L("Back", "返回"))
                            .font(.system(size: 12, weight: .medium))
                    }
                    .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)

                Spacer()

                Text(L("Music Player", "音樂播放器"))
                    .font(.system(size: 12.5, weight: .semibold))

                Spacer()

                Button(action: onOpenDashboard) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 12) {
                Group {
                    if let img = musicManager.artworkImage {
                        Image(nsImage: img)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } else {
                        ZStack {
                            LinearGradient(colors: [accentColor.opacity(0.7), accentColor.opacity(0.25)], startPoint: .topLeading, endPoint: .bottomTrailing)
                            Image(systemName: "music.note")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(.white)
                        }
                    }
                }
                .frame(width: 56, height: 56)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    Text(track.hasTrack ? track.title : L("Nothing Playing", "目前沒有播放"))
                        .font(.system(size: 13.5, weight: .bold))
                        .lineLimit(1)
                    Text(track.hasTrack ? track.displaySubtitle : L("Apple Music · Spotify · YouTube", "Apple Music · Spotify · YouTube"))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    if let lyric = musicManager.activeLyricLine() {
                        Text(lyric.text)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(accentColor)
                            .lineLimit(1)
                    }
                }
                Spacer()
            }

            if track.duration > 0 {
                VStack(spacing: 3) {
                    Slider(
                        value: Binding(
                            get: { min(musicManager.liveElapsed, track.duration) },
                            set: { musicManager.seek(to: $0) }
                        ),
                        in: 0...max(track.duration, 1)
                    )
                    .tint(accentColor)
                    .controlSize(.mini)
                    HStack {
                        Text(MusicTimeFormatter.format(musicManager.liveElapsed))
                        Spacer()
                        Text(MusicTimeFormatter.format(track.duration))
                    }
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 18) {
                Button(action: { musicManager.toggleShuffle() }) {
                    Image(systemName: "shuffle")
                        .font(.system(size: 12))
                        .foregroundStyle(track.shuffleEnabled ? accentColor : .secondary)
                }
                .buttonStyle(.plain)
                Spacer()
                Button(action: { musicManager.previousTrack() }) {
                    Image(systemName: "backward.fill")
                        .font(.system(size: 14))
                }
                .buttonStyle(.plain)
                Button(action: { musicManager.playPause() }) {
                    Image(systemName: track.playbackState == .playing ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 28))
                        .foregroundStyle(accentColor)
                }
                .buttonStyle(.plain)
                Button(action: { musicManager.nextTrack() }) {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 14))
                }
                .buttonStyle(.plain)
                Spacer()
                Button(action: { musicManager.cycleRepeat() }) {
                    Image(systemName: track.repeatMode.symbolName)
                        .font(.system(size: 12))
                        .foregroundStyle(track.repeatMode == .off ? .secondary : accentColor)
                }
                .buttonStyle(.plain)
            }
            .padding(.vertical, 2)

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Text(L("Desktop Players", "桌面播放器"))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                    ForEach([MusicPlayerSurface.floating, .lockScreen]) { surface in
                        let active = musicManager.settings.isSurfaceEnabled(surface)
                        Button {
                            if active {
                                musicManager.setSurface(surface, enabled: false)
                            } else {
                                if !musicManager.settings.isEnabled {
                                    musicManager.settings.isEnabled = true
                                }
                                musicManager.setSurface(surface, enabled: true)
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: surface.symbolName)
                                    .font(.system(size: 11))
                                Text(surface.title)
                                    .font(.system(size: 11, weight: .medium))
                                    .lineLimit(1)
                                Spacer()
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .foregroundStyle(active ? accentColor : .primary)
                            .background(
                                active ? accentColor.opacity(isDark ? 0.18 : 0.12) : Color.primary.opacity(isDark ? 0.07 : 0.045),
                                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(active ? accentColor.opacity(0.35) : Color.clear, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .onAppear {
            musicManager.setUIConsumerVisible(true)
        }
        .onDisappear {
            musicManager.setUIConsumerVisible(false)
        }
    }
}
