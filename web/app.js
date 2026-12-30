/* ==========================================================================
   CoolMac — Apple Web Design System Interactive Controller
   Zero external dependencies · Bilingual zh-Hant / en · Live version.json
   ========================================================================== */
(() => {
  "use strict";

  const STORAGE_LANG_KEY = "coolmac_lang_v3";
  let currentLang = "en";
  let currentPreset = "balanced";
  let currentSurface = "floatingCompact";
  let currentVersion = "v1.6.6";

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
      "music.title": "桌面懸浮與鎖定畫面，液態玻璃同步歌詞。",
      "music.desc": "原生 macOS 26+ NSGlassEffectView 液態玻璃折射（macOS 14–15 自動優雅降級），支援 Apple Music、Spotify、YouTube Music、YouTube、Cider 與瀏覽器 MediaRemote，零 Spotify OAuth 登入。",
      "music.tabCompact": "懸浮精簡橫條",
      "music.tabCard": "懸浮大封面卡片",
      "music.tabLockArt": "鎖定畫面全封面",
      "music.tabLockLyrics": "鎖定畫面歌詞與佇列",
      "music.silentBadge": "純視覺示範 · 無聲",
      "music.demoSource": "MediaRemote · 系統播放來源",
      "music.demoTrackSlot": "現正播放 · 曲目預留位",
      "music.slotCaption": "3× 原生實機截圖預留位 · 選定示範曲目後即可直接替換",
      "music.scriptToggle": "繁體 → 简体",
      "music.scriptToggleActive": "已轉简体 → 還原繁體",
      "music.glassLiquidNote": "macOS 26+ 原生 NSGlassEffectView 液態玻璃折射（macOS 14–15 自動降級為原生毛玻璃）。",
      "music.glassClearNote": "極致高透明玻璃邊框與通透層次，完整透出桌面桌布光影。",
      "music.glassFrostedNote": "柔和霧面磨砂質感，任何複雜亮暗桌布下文字都保持穩定易讀。",
      "music.glassMidnightNote": "深邃午夜黑高對比模式，專注夜間工作與極暗環境唔刺眼。",
      "music.lyricPreview": "「點擊任意一句同步歌詞即刻跳轉進度，支援繁簡自動轉換、0.75×–1.50× 字體縮放與待播清單管理。」",
      "music.f1Title": "四種玻璃材質與三種文字對比",
      "music.f1Desc": "自由切換液態玻璃、極致透明玻璃、霧面磨砂與午夜深黑，並提供標準、雙層光暈（Crisp Halo）及原廠自適應對比，喺任何桌布都清晰銳利。",
      "music.f2Title": "七大播放來源、內建搜尋與輸出切換",
      "music.f2Desc": "原生整合 Apple Music、Spotify、YouTube Music、YouTube、Cider 與網頁播放器，免 OAuth 登入即可即時搜尋歌曲、檢視 Playing Next 佇列並一鍵切換音訊輸出裝置。",
      "music.f3Title": "即時同步歌詞與繁簡自動轉換",
      "music.f3Desc": "由 LRCLib 自動擷取時間軸歌詞，點擊即跳轉播放位置，內建繁簡中文轉換器與 30Hz 順滑波形光暈，鎖定畫面同樣可展開全封面或分欄歌詞。",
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
      "music.title": "Floating desktop & Lock Screen playback with synced lyrics.",
      "music.desc": "Native macOS 26+ NSGlassEffectView refraction (with graceful VisualEffectView fallback on macOS 14–15) across Apple Music, Spotify, YouTube Music, YouTube, Cider, and browser MediaRemote — zero Spotify OAuth.",
      "music.tabCompact": "Floating Compact Bar",
      "music.tabCard": "Floating Album Card",
      "music.tabLockArt": "Lock Screen Full Artwork",
      "music.tabLockLyrics": "Lock Screen Lyrics & Queue",
      "music.silentBadge": "Silent Visual Demo",
      "music.demoSource": "MediaRemote · Active Source",
      "music.demoTrackSlot": "Now Playing · Track Slot",
      "music.slotCaption": "3× Native Screenshot Slot · Swap in real capture once a track is chosen",
      "music.scriptToggle": "Trad → Simp",
      "music.scriptToggleActive": "Simplified · Reset",
      "music.glassLiquidNote": "Native macOS 26+ NSGlassEffectView liquid refraction (automatic frosted fallback on macOS 14–15).",
      "music.glassClearNote": "Ultra-transparent glass silhouette that lets desktop wallpaper light shine cleanly through.",
      "music.glassFrostedNote": "Soft frosted matte surface for steady legibility over bright or busy wallpapers.",
      "music.glassMidnightNote": "Deep obsidian high-contrast shell tuned for low-light focus sessions.",
      "music.lyricPreview": "“Click any synced lyric line to seek instantly, auto-convert Traditional/Simplified Chinese, scale 0.75×–1.50×, and manage your Playing Next queue.”",
      "music.f1Title": "4 Glass Styles & 3 Text Contrast Modes",
      "music.f1Desc": "Switch between Liquid Glass, Clear Glass, Frosted Matte, and Midnight Ink — paired with Standard, Crisp Halo, or Adaptive Scrim contrast on any wallpaper.",
      "music.f2Title": "7 Media Sources, Search & Output Switcher",
      "music.f2Desc": "Controls Apple Music, Spotify, YouTube Music, YouTube, Cider, and web players with zero OAuth, plus built-in track search, Playing Next queue, and audio output switching.",
      "music.f3Title": "Synced Lyrics & Chinese Script Converter",
      "music.f3Desc": "Fetches time-synced lyrics from LRCLib with click-to-seek, automatic Traditional/Simplified Chinese conversion, and a 30Hz smooth waveform glow on desktop and Lock Screen.",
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

  const MUSIC_SURFACES = {
    floatingCompact: {
      title: "Floating Player · Compact Bar",
      meta: "Liquid Glass · Clear Glass · Frosted Matte · Midnight Ink",
      tag: "30Hz Waveform",
      screenshot: null,
      hintZh: "桌面懸浮精簡橫條 · 即時同步進度與歌詞",
      hintEn: "Compact desktop floating bar · Live progress & synced lyrics",
      lyricZh: "「點擊任意一句同步歌詞即刻跳轉進度，支援繁簡自動轉換、0.75×–1.50× 字體縮放與待播清單管理。」",
      lyricEn: "“Click any synced lyric line to seek instantly, auto-convert Traditional/Simplified Chinese, scale 0.75×–1.50×, and manage your Playing Next queue.”"
    },
    floatingCard: {
      title: "Floating Player · Album Card",
      meta: "7 Sources · Built-In Track Search · Output Device Switcher · Crisp Halo",
      tag: "Album Card",
      screenshot: null,
      hintZh: "展開大封面液態玻璃卡片 · 內建搜尋、佇列與輸出裝置切換",
      hintEn: "Expanded Liquid Glass album card · Search, queue & output switcher",
      lyricZh: "「展開大封面液態玻璃卡片，直接搜尋曲目、管理 Playing Next 佇列並一鍵切換耳機或揚聲器輸出。」",
      lyricEn: "“Expand into a full Liquid Glass album card to search tracks, manage your Playing Next queue, and switch audio outputs in one click.”"
    },
    lockArtwork: {
      title: "Lock Screen · Full Artwork",
      meta: "Notification Bar → Click-to-Expand Full Artwork · Safe Above Login Avatar",
      tag: "Lock Screen",
      screenshot: null,
      hintZh: "鎖定畫面通知列一鍵展開 · 全封面與原生播放控制",
      hintEn: "Lock Screen notification bar expands to full artwork & transport",
      lyricZh: "「鎖定畫面以通知播放列呈現，輕按即時展開全螢幕高解像度專輯封面與順滑播放控制。」",
      lyricEn: "“Appears as a clean notification bar on the Lock Screen and expands with one click into full-bleed album artwork and transport controls.”"
    },
    lockLyrics: {
      title: "Lock Screen · Split Lyrics & Queue",
      meta: "LRCLib Synced Lyrics · Traditional/Simplified Converter · Playing Next",
      tag: "Split View",
      screenshot: null,
      hintZh: "鎖定畫面無邊界分欄歌詞與待播清單 · 安全避開登入頭像",
      hintEn: "Borderless Lock Screen split lyrics & Playing Next queue",
      lyricZh: "「鎖定畫面無需解鎖即可瀏覽無邊界分欄同步歌詞與待播清單，安全避開 macOS 登入頭像與 Touch ID。」",
      lyricEn: "“Browse borderless split synced lyrics and your Playing Next queue right on the Lock Screen — safely positioned above the login avatar.”"
    }
  };

  const MUSIC_GLASS_NOTE_KEYS = {
    liquid: "music.glassLiquidNote",
    clear: "music.glassClearNote",
    frosted: "music.glassFrostedNote",
    midnight: "music.glassMidnightNote"
  };

  const MUSIC_DEMO_DURATION = 225;
  const MUSIC_DEMO_CUES = [
    {
      time: 42,
      zhHant: "時間軸節點 01 · 點擊即時跳轉至 00:42",
      zhHans: "时间轴节点 01 · 点击即时跳转至 00:42",
      en: "Timeline Cue 01 · Click to jump straight to 00:42"
    },
    {
      time: 74,
      zhHant: "時間軸節點 02 · 同步高亮當前播放位置",
      zhHans: "时间轴节点 02 · 同步高亮当前播放位置",
      en: "Timeline Cue 02 · Highlights active playback position live"
    },
    {
      time: 112,
      zhHant: "時間軸節點 03 · 支援繁簡自動轉換與字體縮放",
      zhHans: "时间轴节点 03 · 支持繁简自动转换与字体缩放",
      en: "Timeline Cue 03 · Live Trad/Simp conversion & font scaling"
    },
    {
      time: 158,
      zhHant: "時間軸節點 04 · 鎖定畫面同樣支援點擊跳轉",
      zhHans: "时间轴节点 04 · 锁定画面同样支持点击跳转",
      en: "Timeline Cue 04 · Click-to-seek works on the Lock Screen too"
    }
  ];

  let musicDemoGlass = "liquid";
  let musicDemoPlaying = true;
  let musicDemoTime = 74;
  let musicDemoSimplified = false;
  const MUSIC_SCALE_STEPS = [0.75, 1.0, 1.25];
  let musicDemoScaleIdx = 1;
  let musicDemoTimer = null;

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

  function formatDemoTime(sec) {
    const clamped = Math.max(0, Math.min(MUSIC_DEMO_DURATION, Math.floor(sec)));
    const m = Math.floor(clamped / 60);
    const s = clamped % 60;
    return `${String(m).padStart(2, "0")}:${String(s).padStart(2, "0")}`;
  }

  function getActiveCueIndex(sec) {
    let idx = 0;
    for (let i = 0; i < MUSIC_DEMO_CUES.length; i++) {
      if (sec >= MUSIC_DEMO_CUES[i].time) idx = i;
    }
    return idx;
  }

  function syncMusicDemoTimeline() {
    const scrub = document.getElementById("musicDemoScrub");
    const elapsed = document.getElementById("musicDemoElapsed");
    const cueButtons = document.querySelectorAll("#musicLyricList .music-cue");
    const activeIdx = getActiveCueIndex(musicDemoTime);

    if (scrub) scrub.value = String(musicDemoTime);
    if (elapsed) elapsed.textContent = formatDemoTime(musicDemoTime);

    cueButtons.forEach((btn, idx) => {
      const isActive = idx === activeIdx;
      btn.classList.toggle("is-active", isActive);
      btn.setAttribute("aria-current", isActive ? "true" : "false");
      const textEl = btn.querySelector("[data-cue-index]");
      const cue = MUSIC_DEMO_CUES[idx];
      if (textEl && cue) {
        if (currentLang === "en" && !musicDemoSimplified) {
          textEl.textContent = cue.en;
        } else {
          textEl.textContent = musicDemoSimplified ? cue.zhHans : cue.zhHant;
        }
      }
    });
  }

  function setMusicDemoPlaying(playing) {
    musicDemoPlaying = playing;
    const stage = document.getElementById("musicSurfaceStage");
    const playBtn = document.getElementById("musicDemoPlay");
    if (stage) stage.setAttribute("data-playing", playing ? "true" : "false");
    if (playBtn) {
      playBtn.setAttribute("aria-pressed", playing ? "true" : "false");
      const pauseIcon = playBtn.querySelector(".icon-pause");
      const playIcon = playBtn.querySelector(".icon-play");
      if (pauseIcon) pauseIcon.hidden = !playing;
      if (playIcon) playIcon.hidden = playing;
    }
    if (musicDemoTimer) {
      clearInterval(musicDemoTimer);
      musicDemoTimer = null;
    }
    if (playing) {
      musicDemoTimer = setInterval(() => {
        musicDemoTime = musicDemoTime >= MUSIC_DEMO_DURATION ? 0 : musicDemoTime + 1;
        syncMusicDemoTimeline();
      }, 1000);
    }
  }

  function updateMusicStage() {
    const data = MUSIC_SURFACES[currentSurface] || MUSIC_SURFACES.floatingCompact;
    const dict = I18N[currentLang] || I18N["zh-Hant"];
    const stage = document.getElementById("musicSurfaceStage");
    const title = document.getElementById("musicStageTitle");
    const meta = document.getElementById("musicStageMeta");
    const tag = document.getElementById("musicStageTag");
    const lyric = document.getElementById("musicStageLyric");
    const shotImg = document.getElementById("musicStageShot");
    const placeholder = document.getElementById("musicStagePlaceholder");
    const hint = document.getElementById("musicMockSurfaceHint");
    const glassNote = document.getElementById("musicGlassNote");
    const scriptBtn = document.getElementById("musicScriptToggle");
    const scaleBtn = document.getElementById("musicScaleToggle");

    if (stage) {
      stage.setAttribute("data-surface", currentSurface);
      stage.setAttribute("data-glass", musicDemoGlass);
      stage.style.setProperty("--music-lyric-scale", String(MUSIC_SCALE_STEPS[musicDemoScaleIdx]));
    }
    if (title) title.textContent = data.title;
    if (meta) meta.textContent = data.meta;
    if (tag) tag.textContent = data.tag;
    if (lyric) lyric.textContent = currentLang === "en" ? data.lyricEn : data.lyricZh;
    if (hint) hint.textContent = currentLang === "en" ? data.hintEn : data.hintZh;

    if (shotImg && placeholder) {
      if (data.screenshot) {
        shotImg.src = data.screenshot;
        shotImg.alt = `CoolMac — ${data.title}`;
        shotImg.hidden = false;
        placeholder.hidden = true;
      } else {
        shotImg.removeAttribute("src");
        shotImg.hidden = true;
        placeholder.hidden = false;
      }
    }

    if (glassNote) {
      const noteKey = MUSIC_GLASS_NOTE_KEYS[musicDemoGlass] || MUSIC_GLASS_NOTE_KEYS.liquid;
      glassNote.textContent = dict[noteKey] || "";
    }
    if (scriptBtn) {
      scriptBtn.setAttribute("aria-pressed", musicDemoSimplified ? "true" : "false");
      scriptBtn.textContent = dict[musicDemoSimplified ? "music.scriptToggleActive" : "music.scriptToggle"] || "";
    }
    if (scaleBtn) {
      scaleBtn.textContent = `${MUSIC_SCALE_STEPS[musicDemoScaleIdx].toFixed(2)}×`;
    }
    syncMusicDemoTimeline();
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
    updateMusicStage();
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

    const surfaceTabs = document.getElementById("musicSurfaceTabs");
    if (surfaceTabs) {
      surfaceTabs.querySelectorAll("[data-surface]").forEach((btn) => {
        btn.addEventListener("click", () => {
          currentSurface = btn.getAttribute("data-surface") || "floatingCompact";
          surfaceTabs.querySelectorAll("[data-surface]").forEach((b) => {
            const sel = b === btn;
            b.classList.toggle("is-selected", sel);
            b.setAttribute("aria-selected", sel ? "true" : "false");
          });
          updateMusicStage();
        });
      });
    }

    const glassTabs = document.getElementById("musicGlassTabs");
    if (glassTabs) {
      glassTabs.querySelectorAll("[data-glass]").forEach((btn) => {
        btn.addEventListener("click", () => {
          musicDemoGlass = btn.getAttribute("data-glass") || "liquid";
          glassTabs.querySelectorAll("[data-glass]").forEach((b) => {
            const sel = b === btn;
            b.classList.toggle("is-selected", sel);
            b.setAttribute("aria-checked", sel ? "true" : "false");
          });
          updateMusicStage();
        });
      });
    }

    const playBtn = document.getElementById("musicDemoPlay");
    if (playBtn) {
      playBtn.addEventListener("click", () => {
        setMusicDemoPlaying(!musicDemoPlaying);
      });
    }

    const prevBtn = document.getElementById("musicDemoPrev");
    if (prevBtn) {
      prevBtn.addEventListener("click", () => {
        const idx = getActiveCueIndex(musicDemoTime);
        const targetIdx = idx > 0 ? idx - 1 : MUSIC_DEMO_CUES.length - 1;
        musicDemoTime = MUSIC_DEMO_CUES[targetIdx].time;
        syncMusicDemoTimeline();
      });
    }

    const nextBtn = document.getElementById("musicDemoNext");
    if (nextBtn) {
      nextBtn.addEventListener("click", () => {
        const idx = getActiveCueIndex(musicDemoTime);
        const targetIdx = (idx + 1) % MUSIC_DEMO_CUES.length;
        musicDemoTime = MUSIC_DEMO_CUES[targetIdx].time;
        syncMusicDemoTimeline();
      });
    }

    const scrub = document.getElementById("musicDemoScrub");
    if (scrub) {
      scrub.addEventListener("input", () => {
        musicDemoTime = Number(scrub.value) || 0;
        syncMusicDemoTimeline();
      });
    }

    const lyricList = document.getElementById("musicLyricList");
    if (lyricList) {
      lyricList.querySelectorAll(".music-cue").forEach((btn) => {
        btn.addEventListener("click", () => {
          const t = Number(btn.getAttribute("data-time"));
          if (!Number.isNaN(t)) {
            musicDemoTime = t;
            syncMusicDemoTimeline();
          }
        });
      });
    }

    const scriptBtn = document.getElementById("musicScriptToggle");
    if (scriptBtn) {
      scriptBtn.addEventListener("click", () => {
        musicDemoSimplified = !musicDemoSimplified;
        updateMusicStage();
      });
    }

    const scaleBtn = document.getElementById("musicScaleToggle");
    if (scaleBtn) {
      scaleBtn.addEventListener("click", () => {
        musicDemoScaleIdx = (musicDemoScaleIdx + 1) % MUSIC_SCALE_STEPS.length;
        updateMusicStage();
      });
    }

    const prefersReduced = window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    setMusicDemoPlaying(!prefersReduced);
  }

  const HISTORICAL_RELEASES = [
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

  function initScrollReveal() {
    const tiles = Array.from(document.querySelectorAll("main > .tile"));
    if (!tiles.length) return;

    const reduced = window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    if (reduced || !("IntersectionObserver" in window)) return;

    tiles.forEach((tile, idx) => {
      tile.classList.add("reveal-tile");
      if (idx === 0) {
        tile.classList.add("is-inview");
      }
    });

    const observer = new IntersectionObserver(
      (entries) => {
        entries.forEach((entry) => {
          if (entry.isIntersecting) {
            entry.target.classList.add("is-inview");
            observer.unobserve(entry.target);
          }
        });
      },
      { threshold: 0.12, rootMargin: "0px 0px -40px 0px" }
    );

    tiles.slice(1).forEach((tile) => observer.observe(tile));
  }

  document.addEventListener("DOMContentLoaded", () => {
    initInteractions();
    initMobileMenu();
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
