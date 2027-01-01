/* ==========================================================================
   CoolMac — Apple Web Design System Interactive Controller
   Zero external dependencies · Bilingual zh-Hant / en · Live version.json
   ========================================================================== */
(() => {
  "use strict";

  const STORAGE_LANG_KEY = "coolmac_lang_v3";
  let currentLang = "en";
  let currentPreset = "balanced";
  let currentVersion = "v1.6.8";

  const I18N = {
    "zh-Hant": {
      "nav.skip": "跳至主要內容",
      "nav.thermal": "溫控風扇",
      "nav.power": "電源遙測",
      "nav.display": "XDR 顯示",
      "nav.cinema": "劇院音效",
      "nav.trackpad": "觸控板手勢",
      "nav.musicOnly": "音樂播放器",
      "nav.awake": "保持醒覺",
      "nav.menubar": "選單列與感應器",
      "nav.architecture": "安全架構",
      "nav.faq": "常見問題",
      "subnav.overview": "核心功能",
      "subnav.specs": "技術規格",
      "subnav.setup": "安裝步驟",
      "cta.downloadFree": "免費下載 DMG",
      "cta.downloadShort": "下載",
      "hero.eyebrow": "macOS 14+ 原生 Swift 6 系統控制中樞",
      "hero.title": "為 Mac 而設嘅精密硬件控制台。",
      "hero.lead": "集 AppleSMC 風扇曲線、電源遙測、XDR 顯示、影院音訊、觸控板手勢、防休眠同 Liquid Glass 音樂播放器於一身。100% 免費，零常駐背景程式。",
      "hero.ctaDownload": "免費下載 CoolMac",
      "hero.ctaExplore": "瀏覽全部功能",
      "hero.mockBadge": "Balanced · 自動",
      "hero.mockCpu": "SoC 溫度",
      "hero.mockLoad": "系統功耗",
      "hero.mockRow1": "XDR 亮度增亮",
      "hero.mockRow2": "Cinema Sound DSP",
      "hero.mockRow3": "Trackpad Edges",
      "hero.mockRow4": "Liquid Glass 音樂",
      "hero.mockActive": "啟用中",
      "hero.mockReady": "觸覺就緒",
      "hero.mockSync": "同步歌詞",
      "hero.sum1Title": "雙介面架構：332pt 選單列彈窗＋完整儀表板",
      "hero.sum1Desc": "日常喺選單列一按即調風扇、亮度與防休眠；需要深入分析時，一鍵展開全功能 Dashboard 視窗，完美對應淺色與深色模式。",
      "hero.sum2Title": "即時 Trio 狀態列渲染",
      "hero.sum2Desc": "以 120×120 離屏 CoreText 點陣快取繪製溫度、轉速與瓦數，清晰銳利同時將 CPU 佔用壓到最低。",
      "hero.sum3Title": "零 LaunchDaemon，退出即恢復系統自動",
      "hero.sum3Desc": "絕不偷偷安裝背景常駐程式或登入項目。需要寫入 SMC 時先按需呼叫特權工具，關閉 App 即安全交還 macOS 接管。",
      "thermal.eyebrow": "AppleSMC 溫控與風扇引擎",
      "thermal.title": "冷靜，全由你精準掌控。",
      "thermal.lead": "直接讀寫 AppleSMC 核心鍵值，提供 4 點自訂風扇曲線、2,000 → 0 RPM 阻尼滑桿與插電自動模式。",
      "sim.presetBalanced": "Balanced 平衡",
      "sim.presetSilent": "Silent 極靜",
      "sim.presetPerformance": "Performance 效能",
      "sim.presetAuto": "Auto 原廠自動",
      "sim.tempLabel": "模擬 SoC 溫度",
      "sim.rpmLabel": "目標風扇轉速",
      "sim.sliderLabel": "拖曳模擬核心溫度",
      "sim.noteBalanced": "45°C 以下維持極低底噪，55°C 起線性加速，高負載時平順爬升而不突兀。",
      "sim.noteSilent": "嚴守 50°C 以下 ≤ 最低轉速底線，日常文書與串流近乎零噪音，僅於高溫段逐步介入散熱。",
      "sim.notePerformance": "提早於 45°C 啟動積極風量，為剪片、編譯與 3D 算圖提供充沛持續散熱餘裕。",
      "sim.noteAuto": "完全交由 macOS AppleSMC 原廠曲線接管；當硬體已處於 Auto 模式時零寫入、不呼叫特權工具。",
      "thermal.f1Title": "2,000 → 0 RPM 阻尼手動滑桿",
      "thermal.f1Desc": "獨有物理阻尼曲線令低速微調更跟手，Silent 模式於 50°C 以下嚴格守住最低轉速底線，唔會無故拉高風扇噪音。",
      "thermal.f2Title": "Plug-In Auto 插電自動切換",
      "thermal.f2Desc": "接駁電源時自動切換至高散熱或預設模式，拔電後即刻回歸靜音省電；當硬體已處於 Auto 模式時絕不多餘寫入 SMC。",
      "thermal.f3Title": "64+ 晶片與機身感應器",
      "thermal.f3Desc": "即時讀取 Apple Silicon CPU / GPU / Neural Engine / NAND / 電池與散熱片感應器，異常升溫一目了然。",
      "power.eyebrow": "IOKit 電源與電池遙測",
      "power.title": "每一瓦特流向，清清楚楚。",
      "power.lead": "實時監察 USB-C / MagSafe 變壓器輸入、系統即時負載、電池充放電淨功率與 2×2 遙測歷史曲線。",
      "power.adapter": "USB-C / MagSafe 輸入",
      "power.adapterSub": "20.0V · 3.35A PD 協商",
      "power.system": "系統即時功耗",
      "power.systemSub": "CPU 11.2W · GPU 6.8W · 顯示器 4.1W",
      "power.battery": "電池淨充電",
      "power.batterySub": "預計 38 分鐘充滿 · 31.4°C",
      "power.q1": "電池最大容量",
      "power.q2": "循環次數",
      "power.q3": "即時電壓 / 電流",
      "power.q4": "電源歷史追蹤",
      "power.q4Val": "即時 2×2 圖表",
      "power.f1Title": "Sankey 供電軌道視覺化",
      "power.f1Desc": "一眼睇清電源由變壓器分流到主機負載同電池充電嘅比例，插邊條線、充得快唔快即時知。",
      "power.f2Title": "電池健康與溫度監護",
      "power.f2Desc": "直接透過 AppleSmartBattery 讀取設計容量、真實滿電容量、循環次數與電芯溫度。",
      "power.f3Title": "2×2 遙測歷史面板",
      "power.f3Desc": "Dashboard 內建四格實時走勢圖（包含 PowerHistoryChartView），長時間監測待機漏電與高負載峰值。",
      "display.eyebrow": "Display、DDC/CI 與 XDR 顯示控制",
      "display.title": "釋放 1,600 nits，外接螢幕一樣就手。",
      "display.lead": "結合內建螢幕原生亮度、XDR/EDR 超亮增幅、外接螢幕 DDC/CI 硬體控制與休眠鎖屏亮度補償。",
      "display.card1Tag": "內建 Liquid Retina XDR",
      "display.card1Desc": "透過 EDR Headroom 突破系統 500–600 nits 日常上限，戶外強光下依然清晰，絕不裁切淺灰階細節，亦唔會產生閃爍或鎖屏後突然變暗。",
      "display.card2Tag": "外接螢幕 DDC/CI 硬體協議",
      "display.card2Val": "原生鍵盤直控",
      "display.card2Desc": "經 Apple Silicon IOAVService 直傳 DDC/CI 指令，直接調節外接顯示器硬體亮度、對比度、音量、靜音與訊號輸入源，無需再摸螢幕實體按鍵。",
      "display.f1Title": "零閃爍安全伽馬與色溫",
      "display.f1Desc": "支援低於最低背光嘅軟件柔光調暗與色溫調節，連按亮度鍵時絕不觸發中途重設色表閃屏。",
      "display.f2Title": "開蓋與解鎖亮度保護",
      "display.f2Desc": "嚴格單調鎖屏亮度補償機制，與 Keep Awake 闔蓋變暗深度協同，杜絕開蓋喚醒後亮度被拉回近零嘅問題。",
      "display.f3Title": "獨立記憶每部顯示器設定",
      "display.f3Desc": "透過 EDID 識別每一部內建與外接螢幕，插拔切換工作站時自動還原對應亮度與 XDR 狀態。",
      "cinema.eyebrow": "CoreAudio 音訊引擎",
      "cinema.title": "影院級聲場，直接內建於系統核心。",
      "cinema.lead": "以低延遲 CoreAudio Process Tap 驅動 Cinema Sound DSP 與耳機空間音訊，無需安裝虛擬聲卡驅動。",
      "cinema.c1Desc": "專為 MacBook 揚聲器調校嘅動態影院增強與對白清晰度提升，內建嚴格瞬態限幅天花板（≤ 0.95）與零 NaN/Inf 保護，大動態場景一樣純淨唔破音。",
      "cinema.c2Val": "耳機空間聲場",
      "cinema.c2Desc": "為有線與藍牙耳機提供 True-Stereo BRIR 頭外定位與立體聲場擴展，睇戲、剪片同聽歌即時獲得更開闊嘅空間層次。",
      "cinema.f1Title": "四大耳機虛擬空間與自訂 WAV",
      "cinema.f1Desc": "內建錄音室（Studio）、杜比影廳（Cinema Hall）、Live 現場三大 True-Stereo BRIR 空間，更支援匯入 4 聲道 BRIR 或 14 聲道 HeSuVi WAV。",
      "cinema.f2Title": "自動偵測與強制輸出路由",
      "cinema.f2Desc": "自動識別內建揚聲器、有線／藍牙耳機與外接喇叭，亦可一鍵強制切換耳機或揚聲器調音管線。",
      "cinema.f3Title": "內建聲學測試音與零虛擬驅動",
      "cinema.f3Desc": "直接透過系統 CoreAudio Process Tap 即時運算，無需安裝任何第三方虛擬聲卡，並附帶聲學定位測試音。",
      "trackpad.eyebrow": "MultitouchSupport 邊緣手勢",
      "trackpad.title": "觸控板邊緣，從此大有可為。",
      "trackpad.lead": "直接監聽原生多點觸控座標，配合 Force Touch 細膩觸覺回饋，一掃邊緣即刻調節音量、亮度或系統動作。",
      "trackpad.padSub": "左 · 右 · 頂部獨立邊緣感應區",
      "trackpad.g1Title": "左側邊緣上下滑動",
      "trackpad.g1Desc": "順滑微調螢幕亮度（含 XDR 與外接螢幕）",
      "trackpad.g2Title": "右側邊緣上下滑動",
      "trackpad.g2Desc": "精準調節系統音量，每一格附帶即時觸覺回饋",
      "trackpad.g3Title": "頂部邊緣 / 自訂動作",
      "trackpad.g3Desc": "媒體播放控制、靜音、切換視窗或自訂系統捷徑，內建防誤觸安全區",
      "music.eyebrow": "Liquid Glass 音樂播放器",
      "music.title": "桌面懸浮與鎖定畫面，原生液態玻璃打造。",
      "music.desc": "原生 macOS 26+ NSGlassEffectView 液態玻璃折射（macOS 14–15 自動降級為 NSVisualEffectView），結合 SkyLight 鎖定畫面疊層、LRCLib 同步歌詞與 7 大免 OAuth 播放來源。",
      "music.surfaceFloating": "桌面懸浮視窗 (NSPanel)",
      "music.surfaceLock": "鎖定畫面疊層 (SkyLight)",
      "music.toastTag": "288×64pt · 3.5s 切歌浮窗",
      "music.badgeAutoHide": "全螢幕自動隱藏",
      "music.snapLabel": "邊緣磁吸對齊",
      "music.lockSafeZone": "登入頭像與 Touch ID 安全避讓區",
      "music.lockPreviewHint": "Dashboard 預覽快捷鍵：Esc · Space · ← · →",
      "music.mCompact": "精簡橫條 (138pt)",
      "music.mCompactTitle": "桌面懸浮播放器 · 精簡橫條",
      "music.mCompactDesc": "可拖曳 296×138pt 原生 NSPanel，支援螢幕邊緣磁吸對齊、30Hz 順滑波形、全螢幕自動隱藏與 288×64pt（3.5s）切歌浮窗。",
      "music.mExpanded": "大封面卡片 (478pt)",
      "music.mExpandedTitle": "桌面懸浮播放器 · 展開大封面卡片",
      "music.mExpandedDesc": "以 matchedGeometryEffect 順滑展開至 296×478pt 大封面卡片，記憶停靠位置並整合歌詞、佇列、輸出與搜尋抽屜。",
      "music.mLyrics": "同步歌詞",
      "music.mLyricsTitle": "卡片內抽屜 · LRCLib 同步歌詞",
      "music.mLyricsDesc": "點擊任意一句即刻跳轉進度，具備距離景深漸隱、0.75×–1.50× 字體縮放、±0.25s 偏移校正與自動繁簡轉換（自動略過日韓文）。",
      "music.mQueue": "佇列與紀錄",
      "music.mQueueTitle": "卡片內抽屜 · Playing Next 與播放紀錄",
      "music.mQueueDesc": "切換 Playing Next 與最近播放清單，支援點擊播放、拖曳排序、隨機／循環／自動播放，以及免 OAuth 跨來源即時搜尋。",
      "music.mOutput": "音訊輸出",
      "music.mOutputTitle": "卡片內抽屜 · CoreAudio 輸出與多來源切換",
      "music.mOutputDesc": "直接於卡片內切換內建揚聲器、耳機或外接 DAC，並透過多來源切換器獨立控制每個播放中的 App。",
      "music.mLockBar": "精簡通知列 (344pt)",
      "music.mLockBarTitle": "鎖定畫面 · 精簡通知播放列",
      "music.mLockBarDesc": "透過 SkyLight 私有空間覆蓋所有顯示器，344pt 液態玻璃橫條安全避開登入頭像與 Touch ID，右下附歌詞／佇列玻璃膠囊。",
      "music.mLockArt": "全封面模式",
      "music.mLockArtTitle": "鎖定畫面 · 全封面與環境光暈",
      "music.mLockArtDesc": "一鍵展開柔焦環境背景、大尺寸專輯封面、頂部時鐘膠囊與底部音訊響應液態波紋，可於 Dashboard 預覽模式即時操作。",
      "music.mLockLyrics": "無邊界分欄歌詞",
      "music.mLockLyricsTitle": "鎖定畫面 · 無邊界分欄同步歌詞",
      "music.mLockLyricsDesc": "無需解鎖 Mac 即可在鎖定畫面檢視距離漸隱同步歌詞並點擊跳轉進度，維持登入頭像安全間距。",
      "music.mLockQueue": "無邊界分欄佇列",
      "music.mLockQueueTitle": "鎖定畫面 · 無邊界分欄佇列與紀錄",
      "music.mLockQueueDesc": "在鎖定畫面右側直接展開 Playing Next 與最近播放清單，快速瀏覽與切換下一首曲目。",
      "music.labTitle": "光學材質與文字對比實驗室",
      "music.labSub": "同場對比 4 種玻璃材質與 3 種文字對比處理，於不同 macOS 桌布光影下即時檢視通透度與可讀性。",
      "music.contrastLabel": "文字對比",
      "music.contrastStandard": "標準 Standard",
      "music.contrastHalo": "Crisp Halo 雙層光暈",
      "music.contrastScrim": "Adaptive Scrim 自適應遮罩",
      "music.backdropLabel": "桌布光影",
      "music.bgDusk": "Sequoia 暮色",
      "music.bgDaylight": "Sonoma 日光",
      "music.bgObsidian": "Obsidian 深夜",
      "music.matLiquidDesc": "macOS 26+ 原生 NSGlassEffectView 液態玻璃折射，配合三層高光邊框與 3×3 MeshGradient 聲波光暈；macOS 14–15 自動降級為原生毛玻璃。",
      "music.matClearDesc": "極低不透明度與銳利高光邊框（10px 模糊），完整透出桌面桌布光影層次。",
      "music.matFrostedDesc": "高擴散 34px 霧面磨砂與柔緞底層，在明亮或高反差桌布上維持穩定清晰的文字可讀性。",
      "music.matMidnightDesc": "深邃低反光午夜深黑外殼配細緻髮絲邊框，專為夜間專注工作與低光環境調校。",
      "music.sourcesBadge": "7 大播放來源 · 原生 MediaRemote 與 AppleScript · 零 Spotify OAuth",
      "music.shotCaption": "Liquid Glass 音樂播放器 — 桌面懸浮與鎖定畫面、4 種玻璃材質與 LRCLib 同步歌詞",
      "music.f1Title": "LRCLib 同步歌詞引擎",
      "music.f1Desc": "原生解析時間軸 LRC 歌詞，支援點擊任意一句跳轉進度、距離景深漸隱、0.75×–1.50× 字體縮放、±0.25s 偏移校正，以及自動繁簡中文轉換（自動略過日文假名與韓文諺文）。",
      "music.f2Title": "卡片內抽屜與 Search Anywhere",
      "music.f2Desc": "內建 Playing Next 與最近播放雙分頁佇列（點擊播放、排序移除、隨機／循環／自動播放）、CoreAudio 輸出裝置切換、多來源切換器，以及免 OAuth 跨 Apple Music、Spotify、YouTube Music 即時搜尋。",
      "music.f3Title": "桌面、鎖定畫面與選單列原生介面",
      "music.f3Desc": "採用失焦不變暗的 AlwaysActiveGlassEffectView、3×3 MeshGradient SoundGlow、三層 GlassSpecularRimView、30Hz 順滑波形、邊緣磁吸、全螢幕自動隱藏、288×64pt（3.5s）切歌浮窗、選單列迷你卡與 332pt 彈窗播放器。",
      "music.link": "Liquid Glass 音樂",
      "awake.eyebrow": "Keep Awake 保持醒覺",
      "awake.title": "需要長開嗰陣，Mac 唔會中途瞓著。",
      "awake.lead": "透過原生 IOKit 電源斷言與 pmset 深度協調，支援定時與無限期保持清醒、闔蓋安全運行、雙重電量底線與防當機狀態還原日誌。",
      "awake.c1Tag": "定時與無限期工作階段",
      "awake.c1Val": "一鍵保持清醒",
      "awake.c1Desc": "提供 15 分鐘、1 小時、自訂時長、快速加時與無限期模式，可獨立設定是否同時保持螢幕常亮，進行大型編譯、下載、算圖或簡報時穩定不斷線。",
      "awake.c2Tag": "闔蓋（Clamshell）安全守護",
      "awake.c2Val": "自動變暗 · 靜音 · 鎖屏",
      "awake.c2Desc": "支援電池狀態下闔蓋繼續運行，並可自動調暗內建螢幕與鍵盤背光、靜音喇叭、鎖定畫面及切換低耗電模式；開蓋即刻無縫還原原本亮度與音量。",
      "awake.f1Title": "雙重低電量安全底線",
      "awake.f1Desc": "預設電量跌穿 40% 自動啟用低耗電模式，跌穿 10% 自動結束防休眠並安全進入休眠，絕唔會因忘記關閉而耗盡電池。",
      "awake.f2Title": "開蓋亮度與逐裝置靜音還原",
      "awake.f2Desc": "闔蓋前自動記錄螢幕亮度、鍵盤背光與每個音訊裝置靜音狀態，開蓋即刻精準還原，徹底杜絕喚醒後黑屏或無聲。",
      "awake.f3Title": "防意外 Recovery Journal 還原日誌",
      "awake.f3Desc": "內建持久化 AwakeRecoveryJournal，即使遇到系統異常重啟或強制結束，重開 App 亦會自動清理 pmset 並還原硬件設定。",
      "awake.link": "Keep Awake 保持醒覺",
      "menubar.eyebrow": "選單列中樞與全機感應器",
      "menubar.title": "你最關心嘅數據，一眼盡收。",
      "menubar.lead": "高度自訂 Trio 狀態列圖示與 332pt 快速彈窗，同時內建超過 64 個即時晶片與機身感應器檢視器。",
      "menubar.f1Title": "可自訂 Trio 狀態列顯示",
      "menubar.f1Desc": "自由組合即時溫度、風扇轉速、系統功耗與電量指標，以 120×120 離屏 CoreText 點陣快取渲染，低耗電又銳利。",
      "menubar.f2Title": "64+ 晶片與機身感應器列表",
      "menubar.f2Desc": "內建可搜尋、分類篩選嘅全機感應器分頁，涵蓋 CPU、GPU、Neural Engine、SSD、電池電芯與散熱片即時溫度。",
      "menubar.f3Title": "繁體中文／英文即時無縫切換",
      "menubar.f3Desc": "無需重啟應用程式即可於繁體中文與英文之間即時切換，支援開機自動啟動與一鍵檢查 SHA-256 校驗更新。",
      "arch.eyebrow": "工程架構與安全承諾",
      "arch.title": "乾淨、透明，值得信賴嘅系統級工具。",
      "arch.lead": "無需帳戶、無追蹤遙測、無常駐背景守護進程。所有底層行為都可由終端機一行指令公開驗證。",
      "arch.c1Tag": "零常駐背景程式",
      "arch.c1Title": "按需喚醒 MacFanHelper",
      "arch.c1Desc": "唔會安裝任何 LaunchDaemon 或隱形登入項目。僅在需要寫入 AppleSMC 或 pmset 時透過 setuid 工具執行，平時零資源佔用。",
      "arch.c2Tag": "內建自我診斷",
      "arch.c2Title": "CLI --verify 全面核查",
      "arch.c2Desc": "執行 CoolMac --verify 即可即場驗證 SMC 讀寫、電源遙測、預設規則同零背景項目狀態，並通過 120 項自動化單元測試。",
      "arch.c3Tag": "通用二進位檔",
      "arch.c3Title": "Apple Silicon 與 Intel",
      "arch.c3Desc": "原生編譯 arm64 + x86_64 通用執行檔，全面支援 M1、M2、M3、M4 系列 MacBook / Mac mini / Mac Studio 及 Intel Mac。",
      "arch.c4Tag": "安全自動更新",
      "arch.c4Title": "SHA-256 校驗更新",
      "arch.c4Desc": "內建 AutoUpdateService 直接比對官方 version.json 與 SHA-256 雜湊值，確保每次更新完整可信。",
      "setup.eyebrow": "快速開始",
      "setup.title": "三步完成安裝，即刻上手。",
      "setup.s1Title": "下載並拖入應用程式",
      "setup.s1Desc": "打開 CoolMac.dmg，將 CoolMac 拖放至 Applications 資料夾，然後啟動 App。",
      "setup.s2Title": "一次性授權特權工具",
      "setup.s2Desc": "首次手動控制風扇時，依提示授權安裝 com.coolmac.smchelper；亦可隨時於設定一鍵解除安裝。",
      "setup.s3Title": "自訂你的選單列中樞",
      "setup.s3Desc": "自由選擇狀態列顯示項目、開啟 XDR / Cinema Sound / Trackpad Edges 或 Liquid Glass 音樂播放器。",
      "faq.title": "常見問題",
      "faq.q1": "CoolMac 真係 100% 免費同開源？會唔會收集個人資料？",
      "faq.a1": "係，CoolMac 完全免費、無廣告、無需登入帳戶，亦唔會上傳任何遙測資料。所有感應器讀數、風扇曲線同介面設定都只保存在你部 Mac 本機。",
      "faq.q2": "退出 CoolMac 之後，風扇會唔會鎖死喺手動轉速？",
      "faq.a2": "唔會。CoolMac 內建退出安全保護，當你關閉應用程式時會自動將風扇模式恢復為 macOS 原廠 Auto 控制，確保硬件絕對安全。",
      "faq.q3": "點解 macOS 第一次開啟時可能會提示未識別開發者？",
      "faq.a3": "CoolMac 係免費獨立開源軟件，目前採用本地簽署發行。如果 Gatekeeper 攔截，只要前往「系統設定 → 私隱與安全性」按「仍要打開」即可安心使用，你亦可以核對下方 SHA-256 雜湊值。",
      "faq.q4": "Liquid Glass 音樂播放器需要登入 Spotify 帳戶嗎？",
      "faq.a4": "完全唔需要。CoolMac 直接透過原生系統 MediaRemote 與 AppleScript 讀取 Apple Music、Spotify、YouTube 及瀏覽器播放狀態，並由公開 LRCLib 擷取同步歌詞，零 OAuth 授權風險。",
      "dl.eyebrow": "立即體驗",
      "dl.title": "一個工具，統御你嘅 Mac。",
      "dl.lead": "原生 Swift 6 編寫，支援 macOS 14 Sonoma、macOS 15 Sequoia 及更新版本。",
      "dl.ctaMain": "下載 CoolMac DMG",
      "dl.ctaGithub": "查看 GitHub 原始碼",
      "footer.notes": "1. XDR 1,600 nits 亮度增幅需配備 Liquid Retina XDR 顯示器（如 14 吋與 16 吋 MacBook Pro 或 Pro Display XDR）。外接螢幕硬體亮度與音量控制需顯示器支援 DDC/CI 協議。2. 原生液態玻璃折射（NSGlassEffectView）需 macOS 26 或以上版本，macOS 14–15 自動啟用原生 VisualEffectView 毛玻璃介面。3. 測試數據來自本機 XCTest 120/120 驗證與 CoolMac --verify 診斷。",
      "footer.col1": "核心模組",
      "footer.col2": "進階體驗",
      "footer.col3": "技術與資源",
      "footer.col4": "下載與社群",
      "footer.releases": "版本更新記錄",
      "footer.made": "為 macOS 14+ 以純 Swift 6 原生打造",
      "sticky.sub": "100% 免費 · macOS 14+ 通用版",
      "nav.releases": "歷史版本",
      "rel.eyebrow": "完整版本存檔",
      "rel.title": "所有歷史版本與下載連結。",
      "rel.lead": "由最早公開版 v1.3.2 到最新版本嘅全部發行記錄，每個版本均提供官方 DMG 直接下載同 GitHub Release 連結。",
      "rel.latest": "最新",
      "rel.dmg": "下載 DMG",
      "rel.notes": "GitHub 版本頁",
      "rel.searchPlaceholder": "搜尋版本號（例如 1.6、1.5、1.3.4）...",
      "rel.empty": "搵唔到符合條件嘅歷史版本。"
    },
    "en": {
      "nav.skip": "Skip to content",
      "nav.thermal": "Thermal",
      "nav.power": "Power",
      "nav.display": "XDR Display",
      "nav.cinema": "Cinema Sound",
      "nav.trackpad": "Trackpad",
      "nav.musicOnly": "Music Player",
      "nav.awake": "Keep Awake",
      "nav.menubar": "Menu Bar",
      "nav.architecture": "Architecture",
      "nav.faq": "FAQ",
      "subnav.overview": "Overview",
      "subnav.specs": "Specs",
      "subnav.setup": "Setup",
      "cta.downloadFree": "Download DMG",
      "cta.downloadShort": "Download",
      "hero.eyebrow": "Native Swift 6 System Console for macOS 14+",
      "hero.title": "Precision hardware control, built for Mac.",
      "hero.lead": "Direct AppleSMC fan curves, live power telemetry, XDR & DDC displays, Cinema Sound DSP, Force Touch trackpad edges, Keep Awake, and Liquid Glass Music Player — 100% free with zero background daemons.",
      "hero.ctaDownload": "Download CoolMac Free",
      "hero.ctaExplore": "Explore all features",
      "hero.mockBadge": "Balanced · Auto",
      "hero.mockCpu": "SoC Temp",
      "hero.mockLoad": "System Load",
      "hero.mockRow1": "XDR Brightness Boost",
      "hero.mockRow2": "Cinema Sound DSP",
      "hero.mockRow3": "Trackpad Edges",
      "hero.mockRow4": "Liquid Glass Music",
      "hero.mockActive": "Active",
      "hero.mockReady": "Haptics Ready",
      "hero.mockSync": "Synced Lyrics",
      "hero.sum1Title": "Dual Interface: 332pt Menu Bar Popover + Full Dashboard",
      "hero.sum1Desc": "Adjust fans, brightness, and Keep Awake straight from the menu bar, or open the full Settings-style Dashboard window in light or dark mode.",
      "hero.sum2Title": "Live Trio Status Bar Rendering",
      "hero.sum2Desc": "Crisp 120×120 offscreen CoreText bitmap rendering for live temperature, RPM, and wattage with negligible CPU overhead.",
      "hero.sum3Title": "Zero LaunchDaemons. Auto-Restores on Quit.",
      "hero.sum3Desc": "No background items or stealth login agents. Invokes the on-demand helper only when writing SMC keys, and hands fans back to macOS on exit.",
      "thermal.eyebrow": "AppleSMC Thermal & Fan Engine",
      "thermal.title": "Stay cool, on your exact curve.",
      "thermal.lead": "Direct AppleSMC kernel access with 4-point custom fan curves, a 2,000 → 0 RPM damping slider, and Plug-In Auto Mode.",
      "sim.presetBalanced": "Balanced",
      "sim.presetSilent": "Silent",
      "sim.presetPerformance": "Performance",
      "sim.presetAuto": "Auto (System)",
      "sim.tempLabel": "Simulated SoC Temp",
      "sim.rpmLabel": "Target Fan Speed",
      "sim.sliderLabel": "Drag to simulate silicon temperature",
      "sim.noteBalanced": "Whisper-quiet below 45°C, smooth linear ramp from 55°C, and steady thermal headroom under sustained load.",
      "sim.noteSilent": "Strictly honors the ≤ minRPM floor below 50°C for near-silent everyday work, ramping only when thermals demand it.",
      "sim.notePerformance": "Engages proactive airflow early at 45°C for video exports, Xcode builds, and sustained 3D renders.",
      "sim.noteAuto": "Hands control completely back to macOS AppleSMC. Never spawns the privileged helper when hardware is already in Auto.",
      "thermal.f1Title": "2,000 → 0 RPM Damping Slider",
      "thermal.f1Desc": "Custom physical damping makes low-RPM tuning effortless while strictly preserving the Silent <50°C minRPM floor.",
      "thermal.f2Title": "Plug-In Auto Mode",
      "thermal.f2Desc": "Automatically switches thermal profiles when AC power connects or disconnects — without redundant SMC writes.",
      "thermal.f3Title": "64+ Silicon & Chassis Sensors",
      "thermal.f3Desc": "Live readouts across Apple Silicon CPU, GPU, Neural Engine, NAND, battery, and heatsink sensors.",
      "power.eyebrow": "IOKit Power & Battery Telemetry",
      "power.title": "Every watt, accounted for.",
      "power.lead": "Inspect live USB-C / MagSafe adapter negotiation, system load, net battery charge/discharge, and 2×2 power history graphs.",
      "power.adapter": "USB-C / MagSafe Input",
      "power.adapterSub": "20.0V · 3.35A PD Negotiated",
      "power.system": "Live System Load",
      "power.systemSub": "CPU 11.2W · GPU 6.8W · Display 4.1W",
      "power.battery": "Net Battery Charge",
      "power.batterySub": "38 min to full · 31.4°C",
      "power.q1": "Maximum Capacity",
      "power.q2": "Cycle Count",
      "power.q3": "Voltage / Current",
      "power.q4": "Power History",
      "power.q4Val": "Live 2×2 Graphs",
      "power.f1Title": "Sankey Power-Rail Flow",
      "power.f1Desc": "See how adapter wattage splits between live system demand and battery charging at a glance.",
      "power.f2Title": "Battery Health & Thermals",
      "power.f2Desc": "Reads AppleSmartBattery design capacity, true full charge capacity, cycle count, and cell temperature directly.",
      "power.f3Title": "2×2 Telemetry History",
      "power.f3Desc": "Built-in four-panel Dashboard charts including live PowerHistoryChartView to catch idle drain and peak draws.",
      "display.eyebrow": "Display, DDC/CI & XDR Control",
      "display.title": "Unlock 1,600 nits. Control external monitors natively.",
      "display.lead": "Built-in native brightness, non-clipping XDR/EDR boost, hardware DDC/CI for external displays, and monotonic wake brightness protection.",
      "display.card1Tag": "Built-in Liquid Retina XDR",
      "display.card1Desc": "Pushes past the standard 500–600 nit SDR cap via EDR headroom without clipping light greys, flickering, or dropping brightness after wake.",
      "display.card2Tag": "External DDC/CI Hardware Control",
      "display.card2Val": "Native Keyboard Keys",
      "display.card2Desc": "Sends hardware DDC/CI commands via Apple Silicon IOAVService to adjust brightness, contrast, volume, mute, and input source directly.",
      "display.f1Title": "Flicker-Free Gamma & Warmth",
      "display.f1Desc": "Software sub-minimum dimming and color warmth engineered to never flash or reset color tables during brightness key bursts.",
      "display.f2Title": "Lid-Reopen & Unlock Brightness Guard",
      "display.f2Desc": "Strictly monotonic lock-screen compensation coordinated with Keep Awake prevents post-lid-open brightness drops.",
      "display.f3Title": "Per-Display EDID Memory",
      "display.f3Desc": "Identifies each built-in and external monitor by EDID and restores your exact brightness and XDR state automatically.",
      "cinema.eyebrow": "CoreAudio DSP Engine",
      "cinema.title": "Cinema-grade acoustics, straight from the system core.",
      "cinema.lead": "Low-latency CoreAudio process taps power Cinema Sound DSP and Headphone Spatial Audio — with zero virtual audio drivers.",
      "cinema.c1Desc": "Dynamic dialogue clarity and wide acoustic enhancement tuned for MacBook speakers, bounded by a strict ≤ 0.95 transient safety ceiling with zero NaN/Inf output.",
      "cinema.c2Val": "Headphone Spatial Stage",
      "cinema.c2Desc": "True-Stereo BRIR out-of-head stereo staging and natural spatial depth for wired and Bluetooth headphones across movies, editing, and music.",
      "cinema.f1Title": "Four Virtual Rooms + Custom BRIR WAV",
      "cinema.f1Desc": "Includes Studio, Cinema Hall, and Live Stage True-Stereo BRIR profiles — plus custom import of 4-ch True-Stereo BRIR or 14-ch HeSuVi WAV files.",
      "cinema.f2Title": "Smart Output Detection & Override",
      "cinema.f2Desc": "Automatically adapts for Built-in Speakers, Headphones, and External Speakers, with one-click Force Headphones or Force Speakers override.",
      "cinema.f3Title": "Acoustic Calibration & Zero Virtual Drivers",
      "cinema.f3Desc": "Runs directly via CoreAudio Process Tap with zero third-party virtual audio drivers, complete with built-in acoustic calibration tones.",
      "trackpad.eyebrow": "MultitouchSupport Edge Gestures",
      "trackpad.title": "Put every edge of your trackpad to work.",
      "trackpad.lead": "Reads raw multitouch coordinates with crisp Force Touch haptics so edge swipes control volume, brightness, and custom actions.",
      "trackpad.padSub": "Independent Left · Right · Top Edge Zones",
      "trackpad.g1Title": "Left Edge Vertical Slide",
      "trackpad.g1Desc": "Smoothly adjust built-in, XDR, or external display brightness",
      "trackpad.g2Title": "Right Edge Vertical Slide",
      "trackpad.g2Desc": "Precision system volume control with step-by-step haptic ticks",
      "trackpad.g3Title": "Top Edge / Custom Actions",
      "trackpad.g3Desc": "Media transport, mute, window switching, or custom shortcuts with palm-rejection safety zones",
      "music.eyebrow": "Liquid Glass Music Player",
      "music.title": "Floating desktop & Lock Screen playback, crafted in Liquid Glass.",
      "music.desc": "Native macOS 26+ NSGlassEffectView refraction (with automatic NSVisualEffectView fallback on macOS 14–15), SkyLight Lock Screen overlays, LRCLib synced lyrics, and 7 zero-OAuth media sources.",
      "music.surfaceFloating": "Floating Desktop (NSPanel)",
      "music.surfaceLock": "Lock Screen (SkyLight)",
      "music.toastTag": "288×64pt · 3.5s",
      "music.badgeAutoHide": "Full-Screen Auto-Hide",
      "music.snapLabel": "Magnetic Edge Snap",
      "music.lockSafeZone": "Login Avatar & Touch ID Safe Clearance Zone",
      "music.lockPreviewHint": "Dashboard Preview: Esc · Space · ← · →",
      "music.mCompact": "Compact (138pt)",
      "music.mCompactTitle": "Floating Player · Compact Bar",
      "music.mCompactDesc": "Draggable 296×138pt native NSPanel with magnetic screen-edge snapping, 30Hz smooth waveform, automatic hiding in full-screen apps, and an optional 288×64pt (3.5s) Song Change Toast.",
      "music.mExpanded": "Expanded (478pt)",
      "music.mExpandedTitle": "Floating Player · Expanded Album Card",
      "music.mExpandedDesc": "Morphs smoothly via matchedGeometryEffect into a 296×478pt album card with persistent screen placement and direct access to Lyrics, Queue, Output, and Search drawers.",
      "music.mLyrics": "Synced Lyrics",
      "music.mLyricsTitle": "In-Card Drawer · LRCLib Synced Lyrics",
      "music.mLyricsDesc": "Click any line to seek with distance blur and opacity fade, 0.75×–1.50× font scaling, ±0.25s sync calibration, and automatic Traditional/Simplified Chinese conversion (skipping Kana and Hangul).",
      "music.mQueue": "Queue & History",
      "music.mQueueTitle": "In-Card Drawer · Playing Next & History",
      "music.mQueueDesc": "Switch between Playing Next and Recently Played with click-to-play, reorder and remove controls, Shuffle/Repeat/Autoplay, plus zero-OAuth Search Anywhere across providers.",
      "music.mOutput": "Audio Output",
      "music.mOutputTitle": "In-Card Drawer · CoreAudio Output & Multi-Source",
      "music.mOutputDesc": "Pick MacBook speakers, headphones, or external DACs right inside the card and control active media apps individually through the Multi-Source Switcher.",
      "music.mLockBar": "Collapsed Bar (344pt)",
      "music.mLockBarTitle": "Lock Screen · Collapsed Notification Bar",
      "music.mLockBarDesc": "Renders across all displays in a SkyLight private space safely positioned at 344pt above the macOS Login Avatar and Touch ID, paired with a bottom-right Lyrics & Queue glass capsule.",
      "music.mLockArt": "Full Artwork",
      "music.mLockArtTitle": "Lock Screen · Full Artwork & Ambient Glow",
      "music.mLockArtDesc": "Expands with one click into a blurred ambient backdrop, large album artwork, compact clock pill, and audio-reactive liquid wave — testable via Dashboard Preview.",
      "music.mLockLyrics": "Split Lyrics",
      "music.mLockLyricsTitle": "Lock Screen · Borderless Split Lyrics",
      "music.mLockLyricsDesc": "Browse distance-faded, click-to-seek synced lyrics directly on the Lock Screen without unlocking, safely clear of the login avatar zone.",
      "music.mLockQueue": "Split Queue & History",
      "music.mLockQueueTitle": "Lock Screen · Borderless Split Queue & History",
      "music.mLockQueueDesc": "Open Playing Next and Recently Played in the right split column on the Lock Screen to inspect or jump to upcoming tracks immediately.",
      "music.labTitle": "Optical Material & Text Contrast Lab",
      "music.labSub": "Compare all 4 glass styles and 3 contrast treatments live over macOS wallpaper tones.",
      "music.contrastLabel": "Text Contrast",
      "music.contrastStandard": "Standard",
      "music.contrastHalo": "Crisp Halo",
      "music.contrastScrim": "Adaptive Scrim",
      "music.backdropLabel": "Wallpaper",
      "music.bgDusk": "Sequoia Dusk",
      "music.bgDaylight": "Sonoma Daylight",
      "music.bgObsidian": "Obsidian Night",
      "music.matLiquidDesc": "Layered macOS 26+ liquid refraction with 3-layer specular rim and 3×3 MeshGradient SoundGlow; automatic NSVisualEffectView fallback on macOS 14–15.",
      "music.matClearDesc": "Ultra-thin glass silhouette with crisp specular border (10px blur) that lets desktop wallpaper light pass cleanly through.",
      "music.matFrostedDesc": "Heavy 34px matte diffusion tuned for steady typography legibility over bright or high-contrast wallpapers.",
      "music.matMidnightDesc": "Deep opaque-tinted dark shell with subtle hairline rim designed for glare-free low-light focus sessions.",
      "music.sourcesBadge": "7 Media Sources · Native MediaRemote & AppleScript · Zero Spotify OAuth",
      "music.shotCaption": "Liquid Glass Music Player — Floating & Lock Screen Surfaces, 4 Glass Styles & LRCLib Synced Lyrics",
      "music.f1Title": "Synced Lyrics Engine (LRCLib)",
      "music.f1Desc": "Time-synced LRC parsing with click-any-line seek, distance blur and opacity fade, 0.75×–1.50× font scaling, ±0.25s sync offset calibration, and automatic Traditional/Simplified Chinese conversion (skipping Japanese Kana and Korean Hangul).",
      "music.f2Title": "In-Card Drawers & Search Anywhere",
      "music.f2Desc": "Playing Next and Recently Played queue tabs with click-to-play, reorder/remove, and Shuffle/Repeat/Autoplay; in-card CoreAudio Output Switcher; Multi-Source Switcher; and debounced zero-OAuth Search Anywhere across Apple Music, Spotify, and YouTube Music.",
      "music.f3Title": "Desktop, Lock Screen & Menu Bar Surfaces",
      "music.f3Desc": "Powered by AlwaysActiveGlassEffectView that never dims when unfocused, 3×3 MeshGradient SoundGlow, 3-layer GlassSpecularRimView, 30Hz smooth waveform, magnetic edge snap, full-screen auto-hide, 288×64pt (3.5s) Song Change Toast, Menu Bar mini card, and 332pt Popover player.",
      "music.link": "Liquid Glass Music",
      "awake.eyebrow": "Keep Awake",
      "awake.title": "Stay awake whenever your work can’t pause.",
      "awake.lead": "Native IOKit power assertions coordinated with pmset for timed or indefinite sessions, closed-lid clamshell operation, dual battery floors, and crash-safe state recovery.",
      "awake.c1Tag": "Timed & Indefinite Sessions",
      "awake.c1Val": "One-Click Stay Awake",
      "awake.c1Desc": "Start 15-minute, 1-hour, custom, or indefinite sessions with quick extensions and an independent Keep Screen Awake toggle for builds, downloads, renders, or presentations.",
      "awake.c2Tag": "Closed-Lid Clamshell Protection",
      "awake.c2Val": "Darken · Mute · Lock · LPM",
      "awake.c2Desc": "Keep running with the lid closed even on battery while automatically darkening the display and keyboard backlight, muting speakers, locking the screen, and enabling Low Power Mode.",
      "awake.f1Title": "Dual Battery Safety Floors",
      "awake.f1Desc": "Engages Low Power Mode automatically at 40% battery and safely ends the awake session at 10% so your Mac never drains dead.",
      "awake.f2Title": "Lid-Reopen Brightness & Audio Guard",
      "awake.f2Desc": "Snapshots your exact display brightness, keyboard backlight, and per-device mute state before lid close, restoring them cleanly the instant you open the lid.",
      "awake.f3Title": "Crash-Safe Recovery Journal",
      "awake.f3Desc": "Persistent AwakeRecoveryJournal guarantees pmset, display brightness, keyboard backlight, and audio states are cleanly restored even after an unexpected crash or reboot.",
      "awake.link": "Keep Awake",
      "menubar.eyebrow": "Menu Bar Trio & Live Sensors",
      "menubar.title": "Every metric that matters, right in your menu bar.",
      "menubar.lead": "Customize your live Trio status bar and 332pt quick-control popover alongside a searchable 64+ hardware sensor inspector.",
      "menubar.f1Title": "Customizable Trio Status Bar",
      "menubar.f1Desc": "Combine live CPU/SoC temperature, fan RPM, system wattage, and battery stats rendered via 120×120 offscreen CoreText bitmaps for razor-sharp, ultra-low-CPU clarity.",
      "menubar.f2Title": "64+ Live Hardware Sensors",
      "menubar.f2Desc": "Searchable, categorized real-time telemetry across Apple Silicon CPU, GPU, Neural Engine, NAND, battery cells, and heatsink probes.",
      "menubar.f3Title": "Instant Bilingual UI & Auto-Update",
      "menubar.f3Desc": "Switch between English and Traditional Chinese instantaneously without restarting, with Launch at Login and SHA-256 verified updates.",
      "arch.eyebrow": "Architecture & Safety",
      "arch.title": "Clean, transparent, system-grade engineering.",
      "arch.lead": "No accounts, no telemetry, no persistent daemons. Verify every system invariant with a single terminal command.",
      "arch.c1Tag": "Zero Background Daemons",
      "arch.c1Title": "On-Demand MacFanHelper",
      "arch.c1Desc": "Installs zero LaunchDaemons or hidden Login Items. Invokes a minimal setuid helper only when writing SMC or pmset states.",
      "arch.c2Tag": "Built-In Diagnostics",
      "arch.c2Title": "CLI --verify Self-Check",
      "arch.c2Desc": "Run CoolMac --verify to validate SMC telemetry, presets, and zero background items live — backed by 120 automated XCTests.",
      "arch.c3Tag": "Universal Binary",
      "arch.c3Title": "Apple Silicon & Intel",
      "arch.c3Desc": "Native arm64 + x86_64 universal build supporting M1, M2, M3, M4 MacBooks, Mac mini, Mac Studio, and Intel Macs.",
      "arch.c4Tag": "Verified Updates",
      "arch.c4Title": "SHA-256 Auto-Update",
      "arch.c4Desc": "AutoUpdateService verifies official version.json manifests and SHA-256 digests before applying any release.",
      "setup.eyebrow": "Quick Start",
      "setup.title": "Up and running in three steps.",
      "setup.s1Title": "Download & Drag to Applications",
      "setup.s1Desc": "Open CoolMac.dmg, drag CoolMac into your Applications folder, and launch it.",
      "setup.s2Title": "One-Time Helper Authorization",
      "setup.s2Desc": "Authorize com.coolmac.smchelper when you first take manual fan control — uninstallable anytime in Settings.",
      "setup.s3Title": "Customize Your Menu Bar",
      "setup.s3Desc": "Pick your status-bar Trio metrics and toggle XDR, Cinema Sound, Trackpad Edges, or Liquid Glass Music Player.",
      "faq.title": "Frequently Asked Questions",
      "faq.q1": "Is CoolMac really 100% free and private?",
      "faq.a1": "Yes. CoolMac is completely free, open-source, ad-free, requires no account, and sends zero telemetry. All sensor data and preferences stay strictly local on your Mac.",
      "faq.q2": "Will my fans stay locked at manual RPM if I quit CoolMac?",
      "faq.a2": "No. CoolMac registers termination safety handlers that automatically hand fan control back to macOS Auto mode when you quit.",
      "faq.q3": "Why might macOS show an unidentified developer prompt on first launch?",
      "faq.a3": "CoolMac is an independent free open-source release using local signing. Open System Settings → Privacy & Security and click Open Anyway, and optionally verify the SHA-256 hash below.",
      "faq.q4": "Does Liquid Glass Music Player require signing into Spotify?",
      "faq.a4": "Not at all. CoolMac reads Apple Music, Spotify, YouTube, and browser playback via native MediaRemote and AppleScript, with synced lyrics from public LRCLib — zero OAuth required.",
      "dl.eyebrow": "Get Started",
      "dl.title": "One utility. Total command of your Mac.",
      "dl.lead": "Built in pure Swift 6 for macOS 14 Sonoma, macOS 15 Sequoia, and newer.",
      "dl.ctaMain": "Download CoolMac DMG",
      "dl.ctaGithub": "View Source on GitHub",
      "footer.notes": "1. 1,600-nit XDR brightness boost requires a Liquid Retina XDR display (such as 14-inch and 16-inch MacBook Pro or Pro Display XDR). External monitor hardware brightness and volume control require DDC/CI support. 2. Native NSGlassEffectView refraction requires macOS 26+; macOS 14–15 automatically use native VisualEffectView. 3. Verified locally via 120/120 XCTests and CoolMac --verify.",
      "footer.col1": "Core Modules",
      "footer.col2": "Everyday Experience",
      "footer.col3": "Architecture & Help",
      "footer.col4": "Download & Community",
      "footer.releases": "Release Notes",
      "footer.made": "Crafted natively in Swift 6 for macOS 14+",
      "sticky.sub": "100% Free · Universal macOS 14+",
      "nav.releases": "Releases",
      "rel.eyebrow": "Release Archive",
      "rel.title": "All Historical Versions.",
      "rel.lead": "Every public CoolMac release from v1.3.2 to the latest build, with direct DMG downloads and GitHub release links.",
      "rel.latest": "Latest",
      "rel.dmg": "Download DMG",
      "rel.notes": "GitHub Release",
      "rel.searchPlaceholder": "Filter version (e.g. 1.6, 1.5, 1.3.4)...",
      "rel.empty": "No matching historical releases found."
    }
  };

  const PRESETS = {
    balanced: {
      label: "Balanced",
      points: [[30, 0], [50, 1200], [72, 3400], [90, 5600]],
      noteKey: "sim.noteBalanced"
    },
    silent: {
      label: "Silent",
      points: [[30, 0], [50, 0], [72, 2100], [92, 4600]],
      noteKey: "sim.noteSilent"
    },
    performance: {
      label: "Performance",
      points: [[30, 1400], [48, 2800], [68, 4600], [86, 6000]],
      noteKey: "sim.notePerformance"
    },
    auto: {
      label: "Auto (macOS)",
      points: [[30, 0], [58, 0], [76, 2400], [94, 5200]],
      noteKey: "sim.noteAuto"
    }
  };

  const MUSIC_SHOWCASE_SPEC = Object.freeze({
    surfaces: Object.freeze({
      floating: Object.freeze({
        defaultMode: "compact",
        modes: Object.freeze({
          compact: Object.freeze({
            dims: "296 × 138 pt · NSPanel",
            labelKey: "music.mCompact",
            titleKey: "music.mCompactTitle",
            descKey: "music.mCompactDesc"
          }),
          expanded: Object.freeze({
            dims: "296 × 478 pt · NSPanel",
            labelKey: "music.mExpanded",
            titleKey: "music.mExpandedTitle",
            descKey: "music.mExpandedDesc"
          }),
          lyrics: Object.freeze({
            dims: "LRCLib · 0.75×–1.50× · ±0.25s",
            labelKey: "music.mLyrics",
            titleKey: "music.mLyricsTitle",
            descKey: "music.mLyricsDesc"
          }),
          queue: Object.freeze({
            dims: "Playing Next · History · Search",
            labelKey: "music.mQueue",
            titleKey: "music.mQueueTitle",
            descKey: "music.mQueueDesc"
          }),
          output: Object.freeze({
            dims: "CoreAudio · Multi-Source",
            labelKey: "music.mOutput",
            titleKey: "music.mOutputTitle",
            descKey: "music.mOutputDesc"
          })
        })
      }),
      lockScreen: Object.freeze({
        defaultMode: "collapsed",
        modes: Object.freeze({
          collapsed: Object.freeze({
            dims: "344 pt · SkyLight Above Avatar",
            labelKey: "music.mLockBar",
            titleKey: "music.mLockBarTitle",
            descKey: "music.mLockBarDesc"
          }),
          fullArtwork: Object.freeze({
            dims: "Full Bleed · Clock Pill · Liquid Wave",
            labelKey: "music.mLockArt",
            titleKey: "music.mLockArtTitle",
            descKey: "music.mLockArtDesc"
          }),
          splitLyrics: Object.freeze({
            dims: "Borderless Split · Click-to-Seek",
            labelKey: "music.mLockLyrics",
            titleKey: "music.mLockLyricsTitle",
            descKey: "music.mLockLyricsDesc"
          }),
          splitQueue: Object.freeze({
            dims: "Borderless Split · Playing Next",
            labelKey: "music.mLockQueue",
            titleKey: "music.mLockQueueTitle",
            descKey: "music.mLockQueueDesc"
          })
        })
      })
    }),
    contrasts: Object.freeze(["standard", "crispHalo", "adaptiveScrim"]),
    backdrops: Object.freeze(["dusk", "daylight", "obsidian"])
  });

  function createMusicShowcase(spec, getDict) {
    const state = {
      surface: "floating",
      mode: spec.surfaces.floating.defaultMode,
      contrast: "standard",
      backdrop: "dusk"
    };
    let mounted = false;
    let renderedSurface = null;

    function setSurface(nextSurface) {
      if (!Object.prototype.hasOwnProperty.call(spec.surfaces, nextSurface)) return false;
      if (state.surface === nextSurface) return false;
      state.surface = nextSurface;
      state.mode = spec.surfaces[nextSurface].defaultMode;
      return true;
    }

    function setMode(nextMode) {
      const modes = spec.surfaces[state.surface].modes;
      if (!Object.prototype.hasOwnProperty.call(modes, nextMode)) return false;
      if (state.mode === nextMode) return false;
      state.mode = nextMode;
      return true;
    }

    function setContrast(nextContrast) {
      if (!spec.contrasts.includes(nextContrast) || state.contrast === nextContrast) return false;
      state.contrast = nextContrast;
      return true;
    }

    function setBackdrop(nextBackdrop) {
      if (!spec.backdrops.includes(nextBackdrop) || state.backdrop === nextBackdrop) return false;
      state.backdrop = nextBackdrop;
      return true;
    }

    function handleArrowNav(e, containerSelector, itemSelector) {
      if (e.key !== "ArrowLeft" && e.key !== "ArrowRight") return;
      const group = e.target.closest(containerSelector);
      if (!group) return;
      const items = Array.from(group.querySelectorAll(itemSelector));
      const idx = items.indexOf(e.target);
      if (idx === -1 || items.length < 2) return;
      e.preventDefault();
      const delta = e.key === "ArrowRight" ? 1 : -1;
      const next = items[(idx + delta + items.length) % items.length];
      next.focus();
      next.click();
    }

    function render(lang) {
      const dict = getDict(lang);
      const blueprint = document.getElementById("musicBlueprint");
      const lab = document.getElementById("musicMaterialLab");

      if (blueprint) {
        const surfaceSpec = spec.surfaces[state.surface];
        const modeSpec = surfaceSpec.modes[state.mode];
        blueprint.setAttribute("data-surface", state.surface);
        blueprint.setAttribute("data-mode", state.mode);

        blueprint.querySelectorAll("[data-music-surface]").forEach((btn) => {
          const sel = btn.getAttribute("data-music-surface") === state.surface;
          btn.classList.toggle("is-selected", sel);
          btn.setAttribute("aria-selected", sel ? "true" : "false");
        });

        const modeGroup = blueprint.querySelector("[data-music-mode-group]");
        if (modeGroup) {
          if (renderedSurface !== state.surface) {
            modeGroup.textContent = "";
            Object.keys(surfaceSpec.modes).forEach((modeId) => {
              const btn = document.createElement("button");
              btn.type = "button";
              btn.className = "music-mode-btn";
              btn.setAttribute("role", "radio");
              btn.setAttribute("data-music-mode", modeId);
              modeGroup.appendChild(btn);
            });
            renderedSurface = state.surface;
          }
          modeGroup.querySelectorAll("[data-music-mode]").forEach((btn) => {
            const modeId = btn.getAttribute("data-music-mode");
            const m = surfaceSpec.modes[modeId];
            const sel = modeId === state.mode;
            btn.classList.toggle("is-selected", sel);
            btn.setAttribute("aria-checked", sel ? "true" : "false");
            if (m && dict[m.labelKey] !== undefined) {
              btn.textContent = dict[m.labelKey];
            }
          });
        }

        const titleEl = blueprint.querySelector("[data-music-readout-title]");
        const dimsEl = blueprint.querySelector("[data-music-readout-dims]");
        const descEl = blueprint.querySelector("[data-music-readout-desc]");
        if (titleEl && dict[modeSpec.titleKey] !== undefined) titleEl.textContent = dict[modeSpec.titleKey];
        if (dimsEl) dimsEl.textContent = modeSpec.dims;
        if (descEl && dict[modeSpec.descKey] !== undefined) descEl.textContent = dict[modeSpec.descKey];
      }

      if (lab) {
        lab.setAttribute("data-contrast", state.contrast);
        lab.setAttribute("data-backdrop", state.backdrop);
        lab.querySelectorAll("[data-music-contrast]").forEach((btn) => {
          const sel = btn.getAttribute("data-music-contrast") === state.contrast;
          btn.classList.toggle("is-selected", sel);
          btn.setAttribute("aria-checked", sel ? "true" : "false");
        });
        lab.querySelectorAll("[data-music-backdrop]").forEach((btn) => {
          const sel = btn.getAttribute("data-music-backdrop") === state.backdrop;
          btn.classList.toggle("is-selected", sel);
          btn.setAttribute("aria-checked", sel ? "true" : "false");
        });
      }
    }

    function mount() {
      if (mounted) return;
      mounted = true;
      const blueprint = document.getElementById("musicBlueprint");
      const lab = document.getElementById("musicMaterialLab");

      if (blueprint) {
        blueprint.addEventListener("click", (e) => {
          const surfaceBtn = e.target.closest("[data-music-surface]");
          if (surfaceBtn && setSurface(surfaceBtn.getAttribute("data-music-surface"))) {
            render(currentLang);
            return;
          }
          const modeBtn = e.target.closest("[data-music-mode]");
          if (modeBtn && setMode(modeBtn.getAttribute("data-music-mode"))) {
            render(currentLang);
          }
        });
        blueprint.addEventListener("keydown", (e) => {
          handleArrowNav(e, "[data-music-surface-tabs]", "[data-music-surface]");
          handleArrowNav(e, "[data-music-mode-group]", "[data-music-mode]");
        });
      }

      if (lab) {
        lab.addEventListener("click", (e) => {
          const contrastBtn = e.target.closest("[data-music-contrast]");
          if (contrastBtn && setContrast(contrastBtn.getAttribute("data-music-contrast"))) {
            render(currentLang);
            return;
          }
          const backdropBtn = e.target.closest("[data-music-backdrop]");
          if (backdropBtn && setBackdrop(backdropBtn.getAttribute("data-music-backdrop"))) {
            render(currentLang);
          }
        });
        lab.addEventListener("keydown", (e) => {
          handleArrowNav(e, "[data-music-contrast-group]", "[data-music-contrast]");
          handleArrowNav(e, "[data-music-backdrop-group]", "[data-music-backdrop]");
        });
      }
    }

    return Object.freeze({ mount, render });
  }

  const musicShowcase = createMusicShowcase(MUSIC_SHOWCASE_SPEC, (lang) => I18N[lang] || I18N.en);

  function mapTempToX(temp) {
    const minT = 30;
    const maxT = 95;
    return 48 + ((temp - minT) / (maxT - minT)) * (436 - 48);
  }

  function mapRpmToY(rpm) {
    const maxR = 6000;
    const clamped = Math.max(0, Math.min(maxR, rpm));
    return 215 - (clamped / maxR) * (215 - 30);
  }

  function interpolateRPM(points, temp) {
    if (temp <= points[0][0]) return points[0][1];
    const last = points[points.length - 1];
    if (temp >= last[0]) return last[1];
    for (let i = 0; i < points.length - 1; i++) {
      const [t0, r0] = points[i];
      const [t1, r1] = points[i + 1];
      if (temp >= t0 && temp <= t1) {
        const ratio = (temp - t0) / (t1 - t0);
        return Math.round(r0 + ratio * (r1 - r0));
      }
    }
    return 0;
  }

  function updateSimulator() {
    const slider = document.getElementById("simTempRange");
    const line = document.getElementById("simCurveLine");
    const nodesGroup = document.getElementById("simCurveNodes");
    const guide = document.getElementById("simTempGuide");
    const dot = document.getElementById("simActiveDot");
    const tempVal = document.getElementById("simTempVal");
    const rpmVal = document.getElementById("simRpmVal");
    const badge = document.getElementById("simStateBadge");
    const note = document.getElementById("simPresetNote");
    if (!slider || !line || !nodesGroup || !guide || !dot) return;

    const preset = PRESETS[currentPreset] || PRESETS.balanced;
    const temp = Number(slider.value);
    const rpm = interpolateRPM(preset.points, temp);

    const polyStr = preset.points
      .map(([t, r]) => `${mapTempToX(t).toFixed(1)},${mapRpmToY(r).toFixed(1)}`)
      .join(" ");
    line.setAttribute("points", polyStr);

    nodesGroup.innerHTML = preset.points
      .map(([t, r]) => {
        const cx = mapTempToX(t).toFixed(1);
        const cy = mapRpmToY(r).toFixed(1);
        return `<circle cx="${cx}" cy="${cy}" r="4.5" fill="#2997ff" stroke="#000000" stroke-width="1.5"/>`;
      })
      .join("");

    const activeX = mapTempToX(temp).toFixed(1);
    const activeY = mapRpmToY(rpm).toFixed(1);
    guide.setAttribute("x1", activeX);
    guide.setAttribute("x2", activeX);
    dot.setAttribute("cx", activeX);
    dot.setAttribute("cy", activeY);

    if (tempVal) tempVal.textContent = `${temp}°C`;
    if (rpmVal) rpmVal.textContent = `${rpm.toLocaleString("en-US")} RPM`;
    if (badge) badge.textContent = preset.label;
    if (note) {
      note.setAttribute("data-i18n", preset.noteKey);
      const dict = I18N[currentLang] || I18N["zh-Hant"];
      note.textContent = dict[preset.noteKey] || "";
    }
  }

  function updateHeroMeta() {
    const metaEl = document.querySelector("[data-i18n='hero.meta']");
    if (!metaEl) return;
    if (currentLang === "en") {
      metaEl.innerHTML = `Apple Silicon (M1–M4) &amp; Intel · macOS 14 Sonoma or later · Latest <span data-version-label>${currentVersion}</span>`;
    } else {
      metaEl.innerHTML = `支援 Apple Silicon (M1–M4) 與 Intel · macOS 14 Sonoma 或以上 · 最新版本 <span data-version-label>${currentVersion}</span>`;
    }
  }

  function applyLanguage(lang) {
    currentLang = I18N[lang] ? lang : "zh-Hant";
    document.documentElement.lang = currentLang;
    const dict = I18N[currentLang];

    document.querySelectorAll("[data-i18n]").forEach((el) => {
      const key = el.getAttribute("data-i18n");
      if (key === "hero.meta") return;
      if (dict[key] !== undefined) {
        el.textContent = dict[key];
      }
    });

    updateHeroMeta();
    updateSimulator();
    musicShowcase.render(currentLang);
    renderReleaseHistory();

    document.querySelectorAll("[data-lang]").forEach((btn) => {
      const active = btn.getAttribute("data-lang") === currentLang;
      btn.classList.toggle("is-active", active);
      btn.setAttribute("aria-pressed", active ? "true" : "false");
    });

    try {
      localStorage.setItem(STORAGE_LANG_KEY, currentLang);
    } catch (_) {
      // Ignore storage failures in restricted browsing modes
    }
  }

  async function hydrateVersionManifest() {
    try {
      const res = await fetch("./version.json", { cache: "no-cache" });
      if (!res.ok) return;
      const data = await res.json();
      if (data && typeof data.version === "string" && data.version.trim()) {
        currentVersion = data.version.startsWith("v") ? data.version : `v${data.version}`;
        document.querySelectorAll("[data-version-label]").forEach((el) => {
          el.textContent = currentVersion;
        });
      }
      if (data && typeof data.sha256 === "string" && data.sha256.trim()) {
        document.querySelectorAll("[data-sha-label]").forEach((el) => {
          el.textContent = data.sha256.trim();
        });
      }
    } catch (_) {
      // Keep static v1.6.6 fallback cleanly when opened offline
    }
  }

  function initMobileMenu() {
    const btn = document.getElementById("mobileNavToggle");
    const drawer = document.getElementById("mobileDrawer");
    if (!btn || !drawer) return;

    const setOpen = (open) => {
      drawer.hidden = !open;
      btn.setAttribute("aria-expanded", open ? "true" : "false");
      document.body.style.overflow = open ? "hidden" : "";
    };

    btn.addEventListener("click", () => setOpen(drawer.hidden));
    drawer.querySelectorAll("a").forEach((a) => {
      a.addEventListener("click", () => setOpen(false));
    });
    document.addEventListener("keydown", (e) => {
      if (e.key === "Escape" && !drawer.hidden) setOpen(false);
    });
  }

  function initStickyBar() {
    const bar = document.getElementById("floatingStickyBar");
    const dlSection = document.getElementById("download");
    if (!bar) return;

    let ticking = false;
    const onScroll = () => {
      if (ticking) return;
      ticking = true;
      window.requestAnimationFrame(() => {
        const pastHero = window.scrollY > 560;
        let nearDownload = false;
        if (dlSection) {
          const rect = dlSection.getBoundingClientRect();
          nearDownload = rect.top < window.innerHeight * 0.85;
        }
        bar.classList.toggle("is-visible", pastHero && !nearDownload);
        ticking = false;
      });
    };

    window.addEventListener("scroll", onScroll, { passive: true });
    onScroll();
  }

  function initInteractions() {
    document.querySelectorAll("[data-lang]").forEach((btn) => {
      btn.addEventListener("click", () => {
        applyLanguage(btn.getAttribute("data-lang"));
      });
    });

    const presetGroup = document.getElementById("simPresetGroup");
    if (presetGroup) {
      presetGroup.querySelectorAll("[data-preset]").forEach((btn) => {
        btn.addEventListener("click", () => {
          currentPreset = btn.getAttribute("data-preset") || "balanced";
          presetGroup.querySelectorAll("[data-preset]").forEach((b) => {
            const sel = b === btn;
            b.classList.toggle("is-selected", sel);
            b.setAttribute("aria-checked", sel ? "true" : "false");
          });
          updateSimulator();
        });
      });
    }

    const slider = document.getElementById("simTempRange");
    if (slider) {
      slider.addEventListener("input", updateSimulator);
    }

    musicShowcase.mount();
  }

  const HISTORICAL_RELEASES = [
    { tag: "v1.6.8", name: "CoolMac v1.6.8 (Build 28)", date: "2027-01-02", sizeMB: "10.2 MB", dmg: "https://github.com/marco-crypto-debug/coolmac/releases/download/v1.6.8/CoolMac.dmg", url: "https://github.com/marco-crypto-debug/coolmac/releases/tag/v1.6.8", noteEn: "Production release (Build 28) — Chinese synced lyrics now follow CoolMac and macOS Chinese script preferences across script-neutral, Simplified-titled, and English-titled Chinese tracks while keeping Japanese, Korean, and non-Han lyrics untouched.", noteZh: "正式發行版（Build 28）— 中文同步歌詞改為優先跟隨 CoolMac 與 macOS 的繁簡中文偏好（涵蓋繁簡同形、簡體歌名及英文歌名中文詞曲目），同時保留日文、韓文與非漢字原歌詞。" },
    { tag: "v1.6.7", name: "CoolMac v1.6.7 (Build 27)", date: "2026-12-30", sizeMB: "10.2 MB", dmg: "https://github.com/marco-crypto-debug/coolmac/releases/download/v1.6.7/CoolMac.dmg", url: "https://github.com/marco-crypto-debug/coolmac/releases/tag/v1.6.7", noteEn: "Production release (Build 27) — 1:1 full-width Trackpad bottom-edge playback scrubbing with configurable Skip Tracks mode, live 20Hz seek streaming, YouTube/browser MediaRemote fixes, and automatic Traditional/Simplified Chinese lyrics matching.", noteZh: "正式發行版（Build 27）— 觸控板底邊 1:1 全寬播放進度拖動（保留切換曲目選項）、20Hz 即時拖動回饋、YouTube 瀏覽器播放整合修正與中文字幕繁簡自動匹配。" },
    { tag: "v1.6.6", name: "CoolMac v1.6.6 (Build 26)", date: "2026-12-28", sizeMB: "9.6 MB", dmg: "https://github.com/marco-crypto-debug/coolmac/releases/download/v1.6.6/CoolMac.dmg", url: "https://github.com/marco-crypto-debug/coolmac/releases/tag/v1.6.6", noteEn: "Production release (Build 26) — Liquid Glass Music Player refinements, macOS 14+ universal binary.", noteZh: "正式發行版（Build 26）— Liquid Glass 音樂播放器優化，macOS 14+ 通用二進位檔。" },
    { tag: "v1.6.5", name: "CoolMac v1.6.5 (Build 25)", date: "2026-12-28", sizeMB: "9.6 MB", dmg: "https://github.com/marco-crypto-debug/coolmac/releases/download/v1.6.5/CoolMac.dmg", url: "https://github.com/marco-crypto-debug/coolmac/releases/tag/v1.6.5", noteEn: "Production release (Build 25) — Lock Screen & Dynamic Notch music surface polish.", noteZh: "正式發行版（Build 25）— 鎖定畫面與瀏海動態島音樂介面微調。" },
    { tag: "v1.6.4", name: "CoolMac v1.6.4 (Build 24)", date: "2026-12-27", sizeMB: "9.5 MB", dmg: "https://github.com/marco-crypto-debug/coolmac/releases/download/v1.6.4/CoolMac.dmg", url: "https://github.com/marco-crypto-debug/coolmac/releases/tag/v1.6.4", noteEn: "Production release (Build 24) — Synced lyrics & multi-surface stability improvements.", noteZh: "正式發行版（Build 24）— 同步歌詞與多介面穩定度改善。" },
    { tag: "v1.6.3", name: "CoolMac v1.6.3 (Build 23)", date: "2026-12-27", sizeMB: "9.4 MB", dmg: "https://github.com/marco-crypto-debug/coolmac/releases/download/v1.6.3/CoolMac.dmg", url: "https://github.com/marco-crypto-debug/coolmac/releases/tag/v1.6.3", noteEn: "Production release (Build 23) — Music player playback & gesture refinements.", noteZh: "正式發行版（Build 23）— 音樂播放控制與手勢優化。" },
    { tag: "v1.6.2", name: "CoolMac v1.6.2 (Build 22)", date: "2026-12-27", sizeMB: "9.4 MB", dmg: "https://github.com/marco-crypto-debug/coolmac/releases/download/v1.6.2/CoolMac.dmg", url: "https://github.com/marco-crypto-debug/coolmac/releases/tag/v1.6.2", noteEn: "Production release (Build 22) — Expanded Liquid Glass UI & media source handling.", noteZh: "正式發行版（Build 22）— 擴展 Liquid Glass 介面與多媒體來源處理。" },
    { tag: "v1.6.1", name: "CoolMac v1.6.1 (Build 21)", date: "2026-12-27", sizeMB: "9.3 MB", dmg: "https://github.com/marco-crypto-debug/coolmac/releases/download/v1.6.1/CoolMac.dmg", url: "https://github.com/marco-crypto-debug/coolmac/releases/tag/v1.6.1", noteEn: "Production release (Build 21) — Post-v1.6.0 fixes and performance improvements.", noteZh: "正式發行版（Build 21）— v1.6.0 後續修正與效能優化。" },
    { tag: "v1.6.0", name: "CoolMac v1.6.0 (Build 20)", date: "2026-12-27", sizeMB: "9.4 MB", dmg: "https://github.com/marco-crypto-debug/coolmac/releases/download/v1.6.0/CoolMac.dmg", url: "https://github.com/marco-crypto-debug/coolmac/releases/tag/v1.6.0", noteEn: "Major release (Build 20) — Introduced 5-surface Liquid Glass Music Player & synced lyrics.", noteZh: "重大更新（Build 20）— 正式推出五介面 Liquid Glass 音樂播放器與同步歌詞。" },
    { tag: "v1.5.3", name: "CoolMac v1.5.3 (Build 19)", date: "2026-12-24", sizeMB: "9.2 MB", dmg: "https://github.com/marco-crypto-debug/coolmac/releases/download/v1.5.3/CoolMac.dmg", url: "https://github.com/marco-crypto-debug/coolmac/releases/tag/v1.5.3", noteEn: "Production release (Build 19) — Cinema Sound & Headphone Spatial DSP refinements.", noteZh: "正式發行版（Build 19）— Cinema Sound 與耳機空間音訊 DSP 強化。" },
    { tag: "v1.5.2", name: "CoolMac v1.5.2 (Build 18)", date: "2026-12-11", sizeMB: "6.8 MB", dmg: "https://github.com/marco-crypto-debug/coolmac/releases/download/v1.5.2/CoolMac.dmg", url: "https://github.com/marco-crypto-debug/coolmac/releases/tag/v1.5.2", noteEn: "Production release (Build 18) — Display brightness, XDR & DDC/CI reliability updates.", noteZh: "正式發行版（Build 18）— 螢幕亮度、XDR 與外接 DDC/CI 穩定度更新。" },
    { tag: "v1.5.1", name: "CoolMac v1.5.1 (Build 17)", date: "2026-12-11", sizeMB: "6.7 MB", dmg: "https://github.com/marco-crypto-debug/coolmac/releases/download/v1.5.1/CoolMac.dmg", url: "https://github.com/marco-crypto-debug/coolmac/releases/tag/v1.5.1", noteEn: "Production release (Build 17) — CoreAudio Sound Enhancer & popover polish.", noteZh: "正式發行版（Build 17）— CoreAudio 音效增強與選單列彈窗細節微調。" },
    { tag: "v1.5.0", name: "CoolMac v1.5.0 (Build 16)", date: "2026-12-10", sizeMB: "6.7 MB", dmg: "https://github.com/marco-crypto-debug/coolmac/releases/download/v1.5.0/CoolMac.dmg", url: "https://github.com/marco-crypto-debug/coolmac/releases/tag/v1.5.0", noteEn: "Feature release (Build 16) — Expanded display controls, Cinema Sound & power telemetry.", noteZh: "功能更新（Build 16）— 強化顯示控制、影院音效與電源遙測。" },
    { tag: "v1.4.0", name: "CoolMac v1.4.0 (Build 15)", date: "2026-12-10", sizeMB: "6.8 MB", dmg: "https://github.com/marco-crypto-debug/coolmac/releases/download/v1.4.0/CoolMac.dmg", url: "https://github.com/marco-crypto-debug/coolmac/releases/tag/v1.4.0", noteEn: "Feature release (Build 15) — Keep Awake session controls & lid-reopen brightness guard.", noteZh: "功能更新（Build 15）— 新增 Keep Awake 防休眠管理與開蓋亮度守護。" },
    { tag: "v1.3.5", name: "CoolMac v1.3.5 (Build 14)", date: "2026-12-10", sizeMB: "6.8 MB", dmg: "https://github.com/marco-crypto-debug/coolmac/releases/download/v1.3.5/CoolMac.dmg", url: "https://github.com/marco-crypto-debug/coolmac/releases/tag/v1.3.5", noteEn: "Production release (Build 14) — Trackpad edge gesture tuning & telemetry updates.", noteZh: "正式發行版（Build 14）— 觸控板邊緣手勢調校與遙測更新。" },
    { tag: "v1.3.4", name: "CoolMac v1.3.4 (Build 13)", date: "2026-12-06", sizeMB: "6.1 MB", dmg: "https://github.com/marco-crypto-debug/coolmac/releases/download/v1.3.4/CoolMac.dmg", url: "https://github.com/marco-crypto-debug/coolmac/releases/tag/v1.3.4", noteEn: "Introduced Force Touch Trackpad Edges for volume, display brightness, and keyboard backlight.", noteZh: "首次加入 Force Touch 觸控板邊緣滑動控制音量、螢幕亮度與鍵盤背光。" },
    { tag: "v1.3.3", name: "CoolMac v1.3.3 (Build 12)", date: "2026-11-17", sizeMB: "2.6 MB", dmg: "https://github.com/marco-crypto-debug/coolmac/releases/download/v1.3.3/CoolMac.dmg", url: "https://github.com/marco-crypto-debug/coolmac/releases/tag/v1.3.3", noteEn: "Production release (Build 12) — Universal binary & fan curve stability refinements.", noteZh: "正式發行版（Build 12）— 通用二進位檔與風扇曲線穩定度改善。" },
    { tag: "v1.3.2", name: "CoolMac v1.3.2", date: "2026-11-17", sizeMB: "1.9 MB", dmg: "https://github.com/marco-crypto-debug/coolmac/releases/download/v1.3.2/CoolMac.dmg", url: "https://github.com/marco-crypto-debug/coolmac/releases/tag/v1.3.2", noteEn: "Initial public release of CoolMac — native Swift 6 macOS fan controller & battery telemetry.", noteZh: "CoolMac 首次公開發行 — 純 Swift 6 原生 macOS 風扇控制與電池遙測工具。" }
  ];

  let activeReleases = HISTORICAL_RELEASES.slice();
  let releaseFilterQuery = "";

  function escapeHtml(str) {
    return String(str || "")
      .replace(/&/g, "&amp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;")
      .replace(/"/g, "&quot;");
  }

  function renderReleaseHistory() {
    const listEl = document.getElementById("releaseHistoryList");
    const countEl = document.getElementById("releaseCountLabel");
    const searchEl = document.getElementById("releaseSearchInput");
    if (!listEl) return;

    const dict = I18N[currentLang] || I18N.en;
    if (searchEl && dict["rel.searchPlaceholder"]) {
      searchEl.placeholder = dict["rel.searchPlaceholder"];
    }

    const q = releaseFilterQuery.trim().toLowerCase();
    const filtered = activeReleases.filter((r) => {
      if (!q) return true;
      const hay = `${r.tag} ${r.name} ${r.date} ${r.noteEn || ""} ${r.noteZh || ""}`.toLowerCase();
      return hay.includes(q);
    });

    if (countEl && activeReleases.length) {
      const newest = activeReleases[0].tag;
      const oldest = activeReleases[activeReleases.length - 1].tag;
      countEl.textContent = currentLang === "zh-Hant"
        ? `共 ${filtered.length} / ${activeReleases.length} 個歷史版本 · ${oldest} – ${newest}`
        : `${filtered.length} of ${activeReleases.length} Releases · ${oldest} – ${newest}`;
    }

    if (!filtered.length) {
      listEl.innerHTML = `<div class="release-empty">${escapeHtml(dict["rel.empty"] || "No matching releases.")}</div>`;
      return;
    }

    const latestTag = activeReleases[0] ? activeReleases[0].tag : "";
    listEl.innerHTML = filtered.map((r) => {
      const isLatest = r.tag === latestTag;
      const note = currentLang === "zh-Hant" ? (r.noteZh || r.noteEn) : (r.noteEn || r.noteZh);
      const dmgHref = r.dmg || r.url;
      return `
        <article class="release-row" role="listitem">
          <div class="release-row__ver">
            <div class="release-row__tag-wrap">
              <span class="release-row__tag num-tabular">${escapeHtml(r.tag)}</span>
              ${isLatest ? `<span class="release-row__badge">${escapeHtml(dict["rel.latest"] || "Latest")}</span>` : ""}
            </div>
            <span class="release-row__meta num-tabular">${escapeHtml(r.date)}${r.sizeMB ? ` · ${escapeHtml(r.sizeMB)}` : ""}</span>
          </div>
          <div class="release-row__info">
            <h3 class="release-row__name">${escapeHtml(r.name)}</h3>
            <p class="release-row__note">${escapeHtml(note)}</p>
          </div>
          <div class="release-row__links">
            <a class="release-btn-dmg" href="${escapeHtml(dmgHref)}" target="_blank" rel="noopener">${escapeHtml(dict["rel.dmg"] || "Download DMG")}</a>
            <a class="release-link-gh" href="${escapeHtml(r.url)}" target="_blank" rel="noopener">${escapeHtml(dict["rel.notes"] || "GitHub Release")} ↗</a>
          </div>
        </article>
      `;
    }).join("");
  }

  async function hydrateReleaseHistory() {
    try {
      const res = await fetch("https://api.github.com/repos/marco-crypto-debug/coolmac/releases?per_page=100", {
        headers: { Accept: "application/vnd.github+json" }
      });
      if (!res.ok) return;
      const rows = await res.json();
      if (!Array.isArray(rows) || !rows.length) return;
      const byTag = new Map(HISTORICAL_RELEASES.map((item) => [item.tag, item]));
      const merged = rows.map((rel) => {
        const tag = rel.tag_name || "";
        const fallback = byTag.get(tag);
        const dmgAsset = Array.isArray(rel.assets)
          ? rel.assets.find((a) => a && typeof a.name === "string" && a.name.toLowerCase().endsWith(".dmg"))
          : null;
        const sizeMB = dmgAsset && dmgAsset.size
          ? `${(dmgAsset.size / (1024 * 1024)).toFixed(1)} MB`
          : (fallback ? fallback.sizeMB : "");
        const cleanBody = (rel.body || "").replace(/\s+/g, " ").trim().slice(0, 150);
        return {
          tag,
          name: rel.name || (fallback ? fallback.name : `CoolMac ${tag}`),
          date: (rel.published_at || "").slice(0, 10) || (fallback ? fallback.date : ""),
          sizeMB,
          dmg: (dmgAsset && dmgAsset.browser_download_url) || (fallback ? fallback.dmg : rel.html_url),
          url: rel.html_url || (fallback ? fallback.url : `https://github.com/marco-crypto-debug/coolmac/releases/tag/${tag}`),
          noteEn: (fallback && fallback.noteEn) || cleanBody || `CoolMac ${tag} release.`,
          noteZh: (fallback && fallback.noteZh) || cleanBody || `CoolMac ${tag} 正式版本。`
        };
      });
      activeReleases = merged;
      renderReleaseHistory();
    } catch (_) {
      // Keep complete built-in 16-release archive if offline or rate-limited
    }
  }

  function initFloatingNav() {
    let ticking = false;
    const onScroll = () => {
      if (ticking) return;
      ticking = true;
      window.requestAnimationFrame(() => {
        document.body.classList.toggle("is-scrolled", window.scrollY > 24);
        ticking = false;
      });
    };
    window.addEventListener("scroll", onScroll, { passive: true });
    onScroll();

    const navLinks = Array.from(document.querySelectorAll(".global-nav__links a[href^='#']"));
    const sections = navLinks
      .map((a) => ({ link: a, el: document.querySelector(a.getAttribute("href")) }))
      .filter((item) => item.el);

    if (!sections.length || !("IntersectionObserver" in window)) return;

    const setCurrent = (id) => {
      sections.forEach(({ link, el }) => {
        link.classList.toggle("is-current", el.id === id);
      });
    };

    const spy = new IntersectionObserver(
      (entries) => {
        const visible = entries
          .filter((e) => e.isIntersecting)
          .sort((a, b) => b.intersectionRatio - a.intersectionRatio);
        if (visible.length) {
          setCurrent(visible[0].target.id);
        }
      },
      { threshold: [0.15, 0.4], rootMargin: "-20% 0px -55% 0px" }
    );

    sections.forEach(({ el }) => spy.observe(el));
  }

  function initScrollReveal() {
    const reduced = window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    if (reduced || !("IntersectionObserver" in window)) return;

    const tiles = Array.from(document.querySelectorAll("main > .tile"));
    const targets = [];

    tiles.slice(1).forEach((tile) => {
      const header = tile.querySelector(".tile__header");
      if (header) {
        header.setAttribute("data-mood-reveal", "header");
        header.style.setProperty("--reveal-delay", "0ms");
        targets.push(header);
      }

      const singleSelectors = [
        ".chip-row",
        ".product-pedestal",
        ".shot-pair",
        ".music-blueprint",
        ".music-material-lab",
        ".music-sources-strip",
        ".release-toolbar",
        ".download-box"
      ];
      tile.querySelectorAll(singleSelectors.join(", ")).forEach((el, idx) => {
        if (el.closest(".music-blueprint") && el.classList.contains("chip-row")) return;
        el.setAttribute("data-mood-reveal", "block");
        el.style.setProperty("--reveal-delay", `${Math.min(idx * 90, 240)}ms`);
        targets.push(el);
      });

      const staggeredGroups = [
        ".spec-strip__item",
        ".utility-card",
        ".faq-item"
      ];
      staggeredGroups.forEach((sel) => {
        tile.querySelectorAll(sel).forEach((el, idx) => {
          el.setAttribute("data-mood-reveal", "card");
          el.style.setProperty("--reveal-delay", `${idx * 100}ms`);
          targets.push(el);
        });
      });
    });

    if (!targets.length) return;

    const observer = new IntersectionObserver(
      (entries) => {
        entries.forEach((entry) => {
          if (entry.isIntersecting) {
            entry.target.classList.add("is-revealed");
            observer.unobserve(entry.target);
          }
        });
      },
      { threshold: 0.08, rootMargin: "0px 0px -36px 0px" }
    );

    targets.forEach((el) => observer.observe(el));
  }

  document.addEventListener("DOMContentLoaded", () => {
    initInteractions();
    initMobileMenu();
    initFloatingNav();
    initStickyBar();
    initScrollReveal();

    let savedLang = "en";
    try {
      const stored = localStorage.getItem(STORAGE_LANG_KEY);
      if (stored && I18N[stored]) savedLang = stored;
    } catch (_) {
      // Default to English
    }

    const releaseSearch = document.getElementById("releaseSearchInput");
    if (releaseSearch) {
      releaseSearch.addEventListener("input", () => {
        releaseFilterQuery = releaseSearch.value || "";
        renderReleaseHistory();
      });
    }

    applyLanguage(savedLang);
    hydrateVersionManifest();
    hydrateReleaseHistory();
  });
})();
