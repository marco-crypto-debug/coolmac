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
                Text(L("Liquid Glass player for Apple Music, Spotify, YouTube & Control Center with Floating, Notch, Dock, and Synced Lyrics", "支援 Apple Music、Spotify、YouTube 與控制中心的液態玻璃播放器，提供懸浮、動態島、Dock 與同步歌詞"))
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
        TrioSettingsGroup(L("Liquid Glass & Effects", "液態玻璃與視覺效果")) {
            HStack(spacing: 12) {
                TrioSettingsIcon(symbol: "sparkles", tint: .purple)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Player Visual Style", "播放器外觀風格"))
                        .font(.system(size: 13, weight: .medium))
                    Text(L("Switch between Liquid Glass, Clear Glass, Frosted Matte, or Midnight Ink", "隨時切換液態玻璃、極致透明玻璃、霧面磨砂或午夜深黑風格"))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Picker("", selection: $musicManager.settings.visualStyle) {
                    ForEach(PlayerVisualStyle.allCases) { style in
                        Text(style.title).tag(style)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(width: TrioMetrics.menuPickerWidth)
            }
            .padding(.horizontal, TrioMetrics.rowPaddingH)
            .padding(.vertical, TrioMetrics.rowPaddingV)

            TrioSettingsDivider()

            toggleRow(
                icon: "sun.max.fill",
                tint: .pink,
                title: L("Sound Glow", "律動光暈"),
                subtitle: L("Real-time ambient glow reacting to album color and music energy", "依專輯色彩與音樂能量即時律動的環境光暈"),
                isOn: $musicManager.settings.soundGlowEnabled
            )

            if musicManager.settings.soundGlowEnabled {
                TrioSettingsDivider()
                HStack(spacing: 12) {
                    Text(L("Glow Intensity", "光暈強度"))
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .padding(.leading, 38)
                    Slider(value: $musicManager.settings.soundGlowIntensity, in: 0.1...1.0)
                        .tint(accentColor)
                    Text("\(Int((musicManager.settings.soundGlowIntensity * 100).rounded()))%")
                        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .frame(width: 40, alignment: .trailing)
                }
                .padding(.horizontal, TrioMetrics.rowPaddingH)
                .padding(.vertical, 8)
            }

            TrioSettingsDivider()

            toggleRow(
                icon: "waveform",
                tint: .cyan,
                title: L("Real-Time Waveform", "即時音訊波形"),
                subtitle: L("Animated equalizer bars in Floating, Notch, and Dock players", "於懸浮、動態島與 Dock 播放器顯示即時律動波形"),
                isOn: $musicManager.settings.waveformEnabled
            )

            TrioSettingsDivider()

            toggleRow(
                icon: "quote.bubble.fill",
                tint: .indigo,
                title: L("Synced Lyrics", "同步滾動歌詞"),
                subtitle: L("Automatically fetch time-synced LRC lyrics for the current track", "自動取得並同步捲動目前曲目的時間軸歌詞"),
                isOn: $musicManager.settings.syncedLyricsEnabled
            )

            TrioSettingsDivider()

            HStack(spacing: 12) {
                TrioSettingsIcon(symbol: "arrow.up.left.and.arrow.down.right", tint: .teal)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Compact Cover Size", "精簡封面尺寸"))
                        .font(.system(size: 13, weight: .medium))
                    Text(L("Resize the square floating album cover", "調整方形懸浮專輯封面的尺寸"))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Slider(value: $musicManager.settings.compactSize, in: 120...260, step: 4)
                    .frame(width: 120)
                    .tint(accentColor)
                Text("\(Int(musicManager.settings.compactSize))pt")
                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .frame(width: 44, alignment: .trailing)
            }
            .padding(.horizontal, TrioMetrics.rowPaddingH)
            .padding(.vertical, TrioMetrics.rowPaddingV)

            TrioSettingsDivider()

            toggleRow(
                icon: "cursorarrow.motionlines",
                tint: .indigo,
                title: L("Open Notch on Hover", "滑鼠懸停展開動態島"),
                subtitle: L("Automatically expand the Dynamic Island notch player on hover (click always toggles)", "滑鼠移上瀏海時自動展開播放器（點擊始終可切換）"),
                isOn: $musicManager.settings.notchOpenOnHover
            )

            TrioSettingsDivider()

            toggleRow(
                icon: "display",
                tint: .blue,
                title: L("Notch on External Displays", "外接顯示器顯示動態島"),
                subtitle: L("Show the Dynamic Island pill even on screens without a hardware notch", "在沒有實體瀏海的外接螢幕上也顯示動態島"),
                isOn: $musicManager.settings.notchOnExternalDisplays
            )

            TrioSettingsDivider()

            toggleRow(
                icon: "square.dashed",
                tint: .indigo,
                title: L("Notch Border Outline", "動態島外框線"),
                subtitle: L("Show or hide the subtle luminous border around the expanded Dynamic Island", "顯示或隱藏展開動態島周圍的微光邊框"),
                isOn: $musicManager.settings.notchShowOutline
            )

            TrioSettingsDivider()

            toggleRow(
                icon: "lock.rectangle.on.rectangle.fill",
                tint: .mint,
                title: L("Lock Screen Lyrics", "鎖定畫面同步歌詞"),
                subtitle: L("Display large synced lyrics alongside album artwork on Lock Screen", "於鎖定畫面專輯封面旁顯示大型同步歌詞"),
                isOn: $musicManager.settings.lockScreenShowLyrics
            )

            TrioSettingsDivider()

            toggleRow(
                icon: "clock.fill",
                tint: .orange,
                title: L("Lock Screen Clock", "鎖定畫面時鐘"),
                subtitle: L("Show date and large rounded clock above the Lock Screen player", "在鎖定畫面播放器上方顯示日期與大型圓體時鐘"),
                isOn: $musicManager.settings.lockScreenShowClock
            )

            TrioSettingsDivider()

            toggleRow(
                icon: "clock.badge.checkmark",
                tint: .yellow,
                title: L("Compact Lock Screen Clock", "鎖定畫面精簡時鐘"),
                subtitle: L("Use a compact pill clock & date bar to give more room to artwork and lyrics", "改用精簡膠囊日期時鐘列，保留更多空間給專輯封面與歌詞"),
                isOn: $musicManager.settings.lockScreenCompactClock
            )

            TrioSettingsDivider()

            toggleRow(
                icon: "speaker.wave.2.fill",
                tint: .cyan,
                title: L("Lock Screen Volume Bar", "鎖定畫面音量條"),
                subtitle: L("Include an interactive volume slider inside the Lock Screen player card", "在鎖定畫面播放器卡片內顯示互動式音量拉桿"),
                isOn: $musicManager.settings.lockScreenShowVolumeBar
            )

            TrioSettingsDivider()

            toggleRow(
                icon: "play.circle.fill",
                tint: .green,
                title: L("Lock Screen Only When Playing", "僅在播放音樂時顯示鎖定畫面"),
                subtitle: L("Keep the default macOS Lock Screen when playback is paused or stopped", "音樂暫停或停止時保留原本的 macOS 鎖定畫面"),
                isOn: $musicManager.settings.lockScreenShowOnlyWhenPlaying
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

            TrioSettingsDivider()

            toggleRow(
                icon: "bell.badge.fill",
                tint: .pink,
                title: L("New Song Glass Notification", "換歌液態玻璃通知"),
                subtitle: L("Show a brief Liquid Glass banner in the top-right corner whenever the track changes", "切換歌曲時於螢幕右上角短暫顯示液態玻璃曲目通知"),
                isOn: $musicManager.settings.songChangeNotificationsEnabled
            )

            TrioSettingsDivider()

            toggleRow(
                icon: "magnet",
                tint: .teal,
                title: L("Snap Windows to Screen Edges", "視窗自動吸附螢幕邊緣"),
                subtitle: L("Magnetically align floating player and lyrics windows near screen borders", "拖曳懸浮播放器或歌詞視窗靠近邊緣時自動磁吸對齊"),
                isOn: $musicManager.settings.snapToScreenEdges
            )

            TrioSettingsDivider()

            toggleRow(
                icon: "hand.tap.fill",
                tint: .purple,
                title: L("Haptic Feedback", "觸控板震動回饋"),
                subtitle: L("Subtle Force Touch tactile feedback when clicking playback and layout controls", "點擊播放與切換按鈕時提供細緻觸控板回饋"),
                isOn: $musicManager.settings.hapticFeedbackEnabled
            )

            TrioSettingsDivider()

            toggleRow(
                icon: "eye.slash",
                tint: .gray,
                title: L("Auto-Hide When Stopped", "停止播放時自動隱藏"),
                subtitle: L("Hide Floating, Compact, Notch, and Dock players when nothing is playing", "未播放音樂時自動隱藏懸浮、精簡、動態島與 Dock 播放器"),
                isOn: $musicManager.settings.autoHideWhenStopped
            )
        }
    }

    private var searchAnywhereGroup: some View {
        TrioSettingsGroup(L("Search Anywhere", "全域音樂搜尋")) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField(L("Search Apple Music library, Spotify, or YouTube Music…", "搜尋 Apple Music 資料庫、Spotify 或 YouTube Music…"), text: $musicManager.searchQuery)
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
        case .compact: return .purple
        case .notch: return .indigo
        case .dock: return .cyan
        case .lyrics: return .orange
        case .lockScreen: return .mint
        case .menuBar: return .blue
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

        HStack(spacing: 10) {
            Group {
                if let img = musicManager.artworkImage {
                    Image(nsImage: img)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(accentColor.opacity(0.22))
                        Image(systemName: track.hasTrack ? track.sourceApp.symbolName : "music.note")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(accentColor)
                    }
                }
            }
            .frame(width: 36, height: 36)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            Button(action: onOpenDetail) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(track.hasTrack ? track.title : L("Music Player", "音樂播放器"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(track.hasTrack ? (track.artist.isEmpty ? track.sourceApp.displayName : track.artist) : L("Floating · Notch · Dock · Lyrics", "懸浮 · 動態島 · Dock · 同步歌詞"))
                        .font(.system(size: 10.5))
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
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)

                Button(action: { musicManager.playPause() }) {
                    Image(systemName: playing ? "pause.fill" : "play.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(accentColor)
                        .frame(width: 24, height: 24)
                        .background(accentColor.opacity(0.15), in: Circle())
                }
                .buttonStyle(.plain)

                Button(action: { musicManager.nextTrack() }) {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)

                Button(action: onOpenDetail) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(playing ? accentColor.opacity(isDark ? 0.14 : 0.08) : Color.primary.opacity(isDark ? 0.08 : 0.055))
        }
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(playing ? accentColor.opacity(0.32) : Color.primary.opacity(isDark ? 0.12 : 0.08), lineWidth: 1)
        )
        .onAppear {
            musicManager.setUIConsumerVisible(true)
        }
        .onDisappear {
            musicManager.setUIConsumerVisible(false)
        }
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
                    ForEach([MusicPlayerSurface.floating, .compact, .notch, .dock, .lyrics, .lockScreen]) { surface in
                        let active = musicManager.settings.isSurfaceEnabled(surface)
                        Button(action: { musicManager.toggleSurface(surface) }) {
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
