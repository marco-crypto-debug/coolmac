(() => {
  'use strict';

  const $ = (sel, root = document) => root.querySelector(sel);
  const $$ = (sel, root = document) => Array.from(root.querySelectorAll(sel));
  const clamp = (v, min, max) => Math.min(max, Math.max(min, v));
  const reduceMotionQuery = window.matchMedia('(prefers-reduced-motion: reduce)');

  /* ============================================================
     1. BILINGUAL I18N (EN + 繁體中文)
  ============================================================ */
  const defaultStrings = {};
  $$('[data-i18n]').forEach((el) => {
    defaultStrings[el.dataset.i18n] = el.innerHTML;
  });
  $$('[data-i18n-placeholder]').forEach((el) => {
    defaultStrings[el.dataset.i18nPlaceholder] = el.getAttribute('placeholder') || '';
  });

  const DICT = {
    'zh-Hant': {
      'nav.skip': '跳至主要內容',
      'nav.brandSub': 'Mac 風扇與電源監測',
      'nav.simulator': '即時模擬器',
      'nav.powerTelemetry': '電源監測與機型',
      'nav.capabilities': '核心工藝',
      'nav.trackpad': '觸控板邊緣',
      'nav.musicPlayer': '音樂播放器',
      'nav.architecture': '安全與 SMC',
      'nav.install': '安裝步驟',
      'nav.faq': '常見問題',
      'nav.download': '免費下載',
      'hero.dlShort': '下載 DMG',
      'hero.title': '精準散熱與即時電源透視，<span class="accent-word">常駐你的選單列。</span>',
      'hero.lede': 'CoolMac 結合底層 AppleSMC 4 點風扇曲線、2,000 → 0 RPM 磁吸阻尼滑桿、插電自動切換模式、Force Touch 觸控板邊緣手勢，以及即時 Sankey 瓦數流向與 2×2 電池歷史圖表 —— 純 Swift 6 打造、零 Dock 干擾且 100% 永久免費。',
      'hero.ctaDownload': '下載 CoolMac',
      'hero.ctaSim': '開啟控制台模擬器',
      'hero.spec1': '100% 免費 · 免帳號、零雲端',
      'hero.spec2': '支援 macOS 14 Sonoma 與 15 Sequoia',
      'hero.spec3': '原生支援 Apple 晶片 (M1–M4) 與 Intel',
      'hero.stageNote': '上方為即時互動模擬 —— 點擊風扇預設、拖曳 0 RPM 阻尼滑桿，或點開電池檢視 AppleSMC 供電軌道。',
      'pop.chargingSub': '充電中 · 約 26 分鐘充飽',
      'pop.watchdogMsg': '已觸發 95°C 安全看門狗 —— 自動恢復 Apple 原生溫控',
      'pop.manualLabel': '手動轉速覆寫',
      'pop.scaleZero': '0 轉 (完全不開風扇)',
      'pop.scaleDetent': '2,000 RPM',
      'pop.autoSwitchTitle': '插電自動切換模式',
      'pop.autoSwitchSub': '插上電源自動切換至指定風扇模式',
      'pop.whenPlugged': '插電時 (AC)',
      'pop.whenBattery': '電池供電',
      'pop.openDash': '開啟完整控制台',
      'pop.back': '返回散熱總覽',
      'preset.autoShort': '自動',
      'preset.auto': 'Auto (系統原生)',
      'preset.silent': '靜音',
      'preset.balanced': '平衡',
      'preset.turbo': '疾速',
      'preset.maxShort': '全速',
      'preset.max': 'Max (全速運轉)',
      'preset.custom': '自訂曲線',
      'rail.adapter': 'USB-C 電源轉接器輸入',
      'rail.system': '系統總負載功率',
      'rail.soc': 'Apple Silicon 晶片封裝',
      'rail.display': 'Liquid Retina XDR 背光',
      'rail.pack': '電池健康度 · 94% 最大容量',
      'rail.adapterShort': '轉接器輸入',
      'rail.systemShort': '系統總功耗',
      'rail.socShort': 'SoC 封裝功耗',
      'rail.batteryShort': '電池軌道',
      'sim.title': '在瀏覽器中即時操作每一條曲線、供電軌與感測器。',
      'sim.sub': '切換下方晶片負載、拖曳 4 個溫控節點、檢視 64 通道感測器矩陣，或即時自訂 status-trio 選單列圖示 —— 完整模擬真實熱慣性物理。',
      'sim.workloadLabel': '模擬晶片負載情境：',
      'sim.loadIdle': '待機桌面 (8 W)',
      'sim.loadXcode': 'Xcode Swift 6 編譯 (38 W)',
      'sim.loadLlm': '本地 LLM + GPU 推論 (64 W)',
      'sim.loadSpike': '模擬 95°C 看門狗觸發',
      'sim.badge': '互動模擬環境',
      'sim.tabCooling': '散熱與風扇',
      'sim.tabPower': '電池與功耗流向',
      'sim.tabSensors': '感測器矩陣',
      'sim.tabMenubar': '選單列與圖示',
      'sim.hwCpu': 'CPU 平均',
      'sim.hwPower': '系統 PSTR',
      'sim.hwWatchdog': '安全看門狗',
      'sim.leftFanTitle': '左側排氣風扇',
      'sim.rightFanTitle': '右側排氣風扇',
      'sim.curveTitle': '4 點分段線性風扇曲線（可直接拖曳節點）',
      'sensor.cpu': 'CPU 平均溫度',
      'sensor.gpu': 'GPU 峰值溫度',
      'sensor.ane': '神經網路引擎 (ANE)',
      'sim.sankeyTitle': '免 Root 即時 AppleSMC 電源 Sankey 流向圖',
      'quad.batteryLevel': '電池電量',
      'quad.timeToFull': '充飽剩餘時間',
      'quad.batteryTemp': '電池溫度',
      'quad.powerConsumption': '功耗消耗',
      'quad.timeRemaining': '預估可用時間',
      'quad.maxCapacity': '最大容量',
      'cat.all': '全部通道 (顯示 14 / 共 64)',
      'cat.cpu': 'CPU 核心',
      'cat.gpu': 'GPU 叢集',
      'cat.ane': 'ANE 神經引擎',
      'cat.power': '供電與電池',
      'sim.searchPlaceholder': '搜尋 SMC 鍵值或感測器名稱...',
      'sim.trioDesc': '2x 超採樣 120×120 CoreGraphics 向量幾何。在此調整的樣式會同步更新本頁最上方的即時選單列圖示。',
      'trio.topLabel': '外圈電池環頂部開口',
      'trio.topSmart': '智慧閃電 / 插頭',
      'trio.topPct': '電池百分比 %',
      'trio.topRing': '完整閉合圓環',
      'trio.centerLabel': '中央資訊欄位',
      'trio.centerFan': '渦輪扇葉',
      'trio.centerWatts': '即時瓦數 (W)',
      'trio.centerBat': '電量 %',
      'trio.centerDuty': '風扇 %',
      'trio.bottomLabel': '底部風扇轉速指示',
      'trio.botDots': '4 段轉速圓點',
      'trio.botArc': '比例圓弧',
      'trio.botHidden': '隱藏',
      'trio.darkBar': '深色桌布 (NSAppearance.darkAqua)',
      'trio.lightBar': '淺色桌布 (NSAppearance.aqua)',
      'sim.logTitle': 'SMC 與 Helper 即時事件紀錄',
      'sim.reset': '重設模擬器',
      'sim.footnote': '瀏覽器端熱力學與供電模型模擬，完整對應 CoolMac v1.3.4 之 SMCService、PowerBatteryService、FanPreset 與 TrioMenuBarIconRenderer。',
      'pwr.title': '不干預系統原生充電，精準透視每一瓦功耗與插電自動切換。',
      'pwr.sub': 'CoolMac 100% 保留 macOS 原生充電管理、零韌體衝突 —— 即時校準 AppleSMC 電池實際瓦數 (B0AV × B0AC) 與 IOPowerSources 狀態，並在接上 MagSafe 或 USB-C 瞬間自動切換散熱模式。',
      'pwr.sankeyTitle': '唯讀 AppleSMC 供電軌道，消除系統充電狀態延遲。',
      'pwr.sankeyBody': 'macOS 的 IOPowerSources 狀態有時會延遲 10–30 秒。CoolMac 直接比對底層電池正負電流 (B0AV × B0AC)、PDTR 轉接器輸入與 PSTR 系統功耗，確保 Sankey 流向與充電狀態永遠精準一致。',
      'pwr.autoTitle': '插電自動切換模式，隨電源狀態無縫切換風扇曲線。',
      'pwr.autoBody': '可分別指定插電時（如 Gaming Performance 或全速）與電池供電時（如 Auto 或靜音）的專屬模式；當手動將滑桿拉至 0 RPM 關閉風扇時，亦會自動暫停規則避免衝突。',
      'pwr.aRow1': '1. 接上 MagSafe 或 USB-C 電源',
      'pwr.aRow2': '2. 拔除電源改由內建電池供電',
      'pwr.aRow3': '3. 手動拉至 0 RPM 完全停止風扇',
      'pwr.dampTitle': '2,000 → 0 RPM 磁吸阻尼滑桿，兼顧靜音與防誤觸。',
      'pwr.dampBody': '滑桿於 2,000 RPM 設有明確阻尼停頓點，避免日常微調時意外停轉；明確拉過阻尼區即可將風扇徹底設為 0 RPM 完全靜音（95°C 硬體看門狗全程守護）。',
      'pwr.dampZero': '0 RPM (完全關閉)',
      'pwr.dampDetent': '2,000 RPM 阻尼點',
      'pwr.dampMax': '6,800 RPM 全速',
      'pwr.quadTitle': '2×2 四宮格歷史圖表與零衝突原生充電。',
      'pwr.quadBody': '支援 15m、1h、6h、24h 時間軸檢視電池電量、電池溫度、系統功耗（含 ø 平均值）與最大容量健康度，且完全不改寫系統充電韌體，與 macOS 最佳化電池充電完美共存。',
      'pwr.op1Title': '15m – 24h 四宮格圖表',
      'pwr.op1Body': '於「電池與功耗流向」頁面同步繪製電量百分比、溫度、瓦數與最大容量趨勢。',
      'pwr.op2Title': '100% 原生充電零衝突',
      'pwr.op2Body': '絕不寫入充電抑制或強制放電 SMC 鍵值，徹底杜絕權限衝突與狀態不一致問題。',
      'care.compatTitle': '支援的 Mac 硬體機型矩陣。',
      'care.compatSub': '原生通用執行檔，全面支援 Apple Silicon M1–M4 筆記型電腦、無風扇 MacBook Air、Mac 桌上型電腦與 Intel Mac（macOS 14 Sonoma 以上）。',
      'compat.all': '全部 Mac',
      'compat.mbp': 'MacBook Pro',
      'compat.mba': 'MacBook Air',
      'compat.desktop': 'Mac 桌機',
      'compat.intel': 'Intel 機型',
      'compat.c1Title': 'MacBook Pro 14" & 16" / 13"',
      'compat.c2Title': 'MacBook Air 13" & 15"',
      'compat.c3Title': 'Mac mini、Mac Studio、iMac 與 Mac Pro',
      'compat.c4Title': 'Intel MacBook Pro 與 MacBook Air',
      'compat.capFans': '雙/單風扇 4 點溫控曲線與 0 RPM 阻尼',
      'compat.capAutoSwitch': '插電自動切換風扇模式 (AC vs 電池)',
      'compat.capQuad': 'Sankey 供電軌道與 2×2 四宮格圖表',
      'compat.capLpm': '一鍵低耗電模式與電池健康度監測',
      'compat.capAirSim': '即時 64 通道溫度與虛擬風扇模擬',
      'compat.capDeskFans': '多風扇 4 點溫控曲線與 0 RPM 阻尼',
      'compat.capDeskPower': 'AC 系統功耗 Sankey 與 USB-C 監測',
      'compat.capWatchdog': '95°C 安全看門狗與退出自動復原',
      'compat.capIntelFs': 'FS! 位元遮罩風扇曲線與轉速計',
      'cap.title': '深入 80-byte SMC 結構體的原生工程。',
      'cap.sub': '每一個視覺指標皆直接對應 AppleSMC 暫存器、IOHID 溫度通道與 AppKit 能效優化 —— 零盲目輪詢、零多餘重繪。',
      'cap.trioTitle': '在單一 22pt 選單列圖示中融合三組硬體訊號。',
      'cap.trioBody': 'TrioMenuBarIconRenderer 將電量進度、即時瓦數或扇葉狀態、以及 4 段風速濃縮為自動適應深淺桌布的 CoreGraphics 向量圖，並內建 96 組 LRU 快取。',
      'cap.bp1Title': '242.6° 分段電池外環',
      'cap.bp1Sub': '頂部開口精準嵌入充電閃電、電源插頭或電量數字。',
      'cap.bp2Title': '可自訂中央讀數槽',
      'cap.bp2Sub': '自由切換渦輪扇葉、系統總瓦數、電池 % 或風扇輸出比例。',
      'cap.bp3Title': '電光青手動覆寫指示',
      'cap.bp3Sub': '當手動轉速或自訂曲線接管系統溫控時，自動點亮高對比電光青色。',
      'cap.wdTitle': '95°C 硬體看門狗與退出自動復原。',
      'cap.wdBody': '即使在重度算圖時誤設低轉速靜音模式，只要 CPU 達 95°C 即刻強制切回 Apple 原生 Auto 散熱；結束程式前亦會同步還原系統溫控。',
      'cap.wdIdle': '35°C 待機',
      'cap.wdLoad': '75°C 負載',
      'cap.wdTrip': '95°C 觸發',
      'cap.wdStatus': '68°C · 自訂曲線運作中',
      'cap.wdBtn': '測試 95°C 保護觸發',
      'cap.energyTitle': '零 Dock 圖示，近乎零背景耗電。',
      'cap.energyBody': '採用 AppKit LSUIElement 常駐架構，收起彈出視窗時自動卸載 SwiftUI 視圖樹、略過 150 組電池鍵值掃描並快取 SMC KeyInfo，待機功耗低於 0.05 W。',
      'cap.energyCoolmac': 'CoolMac v1.3.4（收起選單列時）',
      'cap.energyHeavy': '未快取之 120Hz 狀態列工具',
      'cap.smcTitle': 'Apple Silicon 位元序精準解碼與無風扇模擬。',
      'cap.smcBody': '完整支援 IEEE-754 flt 浮點數、fpe2、sp78、Big-Endian 風扇控制位元，以及 arm64 Little-Endian 電池電壓電流 (B0AV / B0AC)；在 MacBook Air (FNum == 0) 上自動啟用虛擬熱物理模式。',
      'cap.k1': '即時風扇轉速計 RPM',
      'cap.k2': 'Apple 晶片與 Intel 控制位元',
      'cap.k3': '系統總負載與轉接器瓦數',
      'cap.k4': 'SoC 封裝與 XDR 背光軌道',
      'cap.k5': '各 USB-C 連接埠供電監測',
      'cap.k6': '64 通道晶片與 ANE 溫度',
      'cap.tpTitle': '全新功能：內建觸控板邊緣滑動與四角快捷手勢。',
      'cap.tpBody': '沿著 MacBook 或巧控板四條邊緣滑動，即可調整音量、螢幕亮度、鍵盤背光或切換音樂曲目，搭配原生 macOS HUD 顯示、每格清脆 Force Touch 觸覺震動、滑動時自動定格鼠標指標，以及可自訂的四角雙擊快捷動作。',
      'cap.tp1': '音量與螢幕亮度（支援左右互換）',
      'cap.tp2': '鍵盤背光與底部媒體切歌條',
      'cap.tp3': '雙擊靜音、鎖定螢幕、指揮中心',
      'cap.tp4': '每格皆有清脆 Taptic 觸覺震動',
      'cap.tp5': '邊緣滑動時自動凍結鼠標指標',
      'cap.tp6': '四分之一格精細微調與 Fn/⌥ 門檻',
      'cap.mpTitle': 'v1.6 全新功能：原生液態玻璃音樂播放器。',
      'cap.mpBody': '在常駐啟用的液態玻璃懸浮卡片、Dock 伴隨條、鎖定畫面播放器或選單列即時控制 Spotify、Apple Music、YouTube Music 與所有 macOS MediaRemote 來源。無需任何 OAuth 登入，即可本地檢視與排序真實待播清單及播放記錄。',
      'cap.mp1': '懸浮卡片、Dock、鎖定畫面與選單列',
      'cap.mp2': 'macOS 26+ 常駐折射與專輯光暈',
      'cap.mp3': '真實 Spotify CLI 與 MediaRemote 隊列',
      'cap.mp4': 'LRCLIB 即時捲動與單曲時間微調',
      'cap.mp5': '一鍵切換 AirPods、喇叭與 DAC',
      'cap.mp6': '100% 本地控制，免任何雲端登入',
      'arch.title': '免權限即時觀測，按需安全輔助程式寫入。',
      'arch.sub': 'macOS 核心嚴格保護風扇目標轉速暫存器 (<code>kIOReturnNotPrivileged</code>)。CoolMac 將免權限感測器讀取與 Root 寫入徹底分離，讓你先看清每一項數據再決定是否授權。',
      'arch.unprivTitle': '一般使用者權限階段',
      'arch.u1': '<strong>完整 64+ 溫度感測器：</strong>CPU 核心、GPU 叢集、神經引擎、SSD 與電池溫度在首次啟動瞬間即可讀取。',
      'arch.u2': '<strong>即時轉速與功耗 Sankey 圖：</strong>無需輸入管理員密碼，即可檢視風扇 RPM、轉接器瓦數與 USB-C 供電細節。',
      'arch.u3': '<strong>零風險硬體模擬模式：</strong>在任何 Mac 上皆可安全測試自訂溫控曲線與介面互動，不改動底層 SMC 暫存器。',
      'arch.privTitle': '按需執行 MacFanHelper（零常駐程序）',
      'arch.p1': '<strong>單次 Touch ID / 管理員授權：</strong>一次安裝 <code>com.coolmac.smchelper</code>，無任何背景常駐 LaunchDaemon 或登入項目干擾，日常切換風扇曲線與低耗電模式免重複輸入密碼。',
      'arch.p2': '<strong>硬體轉速邊界保護：</strong>嚴格遵循 <code>F0Mn</code>–<code>F0Mx</code> 轉速上下限（及明確 0 RPM 手動停止），電池充電則維持 100% 唯讀不干預。',
      'arch.p3': '<strong>絕不靜默吞噬錯誤：</strong>任何權限或 SMC 寫入異常皆會即時顯示於選單列橫幅，並提供一鍵修復。',
      'inst.title': '一分鐘內完成安裝並啟動精準散熱。',
      'inst.sub': '無背景常駐垃圾程式、免註冊帳號、不載入任何第三方核心擴充 (kext)。',
      'inst.s1Title': '掛載並拖曳至「應用程式」。',
      'tp.title': '滑動邊緣。直覺掌控你的 Mac。',
      'tp.lede': '沿著 MacBook 或巧控板四條邊緣滑動，即可即時調整音量、螢幕亮度、鍵盤背光或切換曲目。滑動時鼠標於第一幀即完全定格，每格皆搭配清脆的 Force Touch 觸覺震動。',
      'tp.dirLabel': '滑動方向',
      'tp.dirUp': '↑ 向上 (+1)',
      'tp.dirDown': '↓ 向下 (−1)',
      'tp.dirLeft': '← 向左 (−1)',
      'tp.dirRight': '→ 向右 (+1)',
      'tp.dragLabel': '拖曳方向',
      'tp.dragStd': '標準',
      'tp.dragRev': '反轉',
      'tp.zoneTop': '頂部邊緣 · 鍵盤背光',
      'tp.zoneLeft': '螢幕亮度',
      'tp.zoneRight': '系統音量',
      'tp.zoneBottom': '底部邊緣 · 左右滑動切歌',
      'tp.hudDefault': '系統音量',
      'tp.hudHint': '沿著發光邊緣拖曳或點擊體驗',
      'tp.spec1Title': '5% 精準邊緣感應區',
      'tp.spec1Body': '預設 5% 寬度避開日常打字與移動軌跡，也可在設定中於 4% 至 24% 之間自由微調。',
      'tp.spec2Title': '零漂移鼠標鎖定',
      'tp.spec2Body': '獨立 HID 事件攔截器在第一幀觸碰即釘住鼠標原位，滑動邊緣絕不誤拖視窗或文字。',
      'tp.spec3Title': 'Force Touch 觸覺刻度',
      'tp.spec3Body': '直驅 Apple MTActuator，讓原生 macOS HUD 每增減一格都伴隨一次清脆震動，按住 Shift+Option 更支援四分之一格微調。',
      'mp.title': '為音樂換上原生液態玻璃。',
      'mp.lede': '專為 Spotify、Apple Music 與 YouTube Music 打造的原生 macOS 音樂夥伴。自由切換精簡橫條與大封面卡片、同步捲動歌詞、管理真實「接下來播放」與播放記錄，或一鍵切換音訊輸出，全程不打斷你的工作節奏。',
      'mp.modeExpanded': '大封面卡片',
      'mp.modeCompact': '精簡橫條',
      'mp.modeLyrics': '同步歌詞',
      'mp.modeQueue': '接下來播放',
      'mp.modeOutput': '音訊輸出',
      'mp.queueHead': '接下來播放',
      'mp.queueSub': '即時 Spotify CLI 與 MediaRemote',
      'mp.outHead': '音訊輸出',
      'mp.outSub': 'CoreAudio 一鍵即時切換',
      'mp.outMac': 'MacBook Pro 揚聲器',
      'mp.spec1Title': '4 種原生介面自由搭配',
      'mp.spec1Body': '支援懸浮卡片（精簡／展開）、Dock 伴隨條、鎖定畫面播放器（可選精簡時鐘）與選單列即時跑馬燈，每項皆可獨立開關。',
      'mp.spec2Title': '真實接下來播放與播放記錄',
      'mp.spec2Body': '透過 Spotify 本地 CLI 直接讀取真實待播隊列與近期播放記錄，支援專輯封面、點擊即播、移除與上下排序，同時支援 Apple Music 原生 MediaRemote 隊列。',
      'mp.spec3Title': '常駐啟用的原生液態玻璃',
      'mp.spec3Body': '採用真正 macOS 26+ NSGlassEffectView 折射材質，未點擊視窗時依然保持完整玻璃模糊效果，搭配專輯取色光暈與 60fps 即時音波。',
      'mp.spec4Title': '同步歌詞與音訊輸出切換',
      'mp.spec4Body': '自動透過 LRCLIB 抓取時間軸同步歌詞，支援單曲時間偏移與字體縮放，並內建 CoreAudio 輸出切換器，秒切 AirPods、喇叭與外接 DAC。',
      'inst.s1Body': '打開下載完成的 <code>CoolMac.dmg</code> (9.9 MB)，將 <code>CoolMac.app</code> 移至 <code>/Applications</code> 資料夾。',
      'inst.s2Title': '首次啟動請按右鍵 →「打開」。',
      'inst.s2Body': 'CoolMac 為獨立免費發行，首次啟動請於 Finder 對 App 按右鍵選「打開」以通過 macOS Gatekeeper 驗證。',
      'inst.s3Title': '需要改寫轉速時再透過 Touch ID 授權。',
      'inst.s3Body': '選單列溫度與功耗圖會立即開始運作；透過 Touch ID 或管理員密碼授權一次，即可解鎖自訂風扇曲線與插電自動切換模式。',
      'dl.title': '下載 CoolMac (macOS 原生版)。',
      'dl.sub': '100% 永久免費。純 Swift 6 原生編譯執行檔，內建觸控板邊緣手勢、零常駐 MacFanHelper 風扇曲線、插電自動切換與即時 AppleSMC 功耗監測。',
      'dl.latestBadge': 'v1.6.0 (Build 20) · 最新正式版',
      'dl.cardSub': 'v1.6.0 穩定版 · 支援 macOS 14.0 Sonoma、15.0 Sequoia 及更新版本',
      'dl.f1': '5 組模式 + 4 點風扇曲線與 0 RPM 阻尼',
      'dl.f2': '插電自動切換模式 (AC vs 電池規則)',
      'dl.f3': '即時 AppleSMC 電源 Sankey 流向軌道',
      'dl.fTrackpad': 'Force Touch 觸控板邊緣手勢與原生 HUD（零漂移鼠標鎖定）',
      'dl.fMusic': '液態玻璃音樂播放器（Spotify/MediaRemote 真實待播清單與同步歌詞）',
      'dl.f4': '2×2 四宮格電池與功耗歷史圖表',
      'dl.f5': '95°C CPU 看門狗與 64+ 晶片溫度感測',
      'dl.f6': '零 Dock 圖示與零背景常駐程序 (LSUIElement)',
      'dl.btn': '下載 CoolMac.dmg',
      'dl.githubRelease': 'GitHub Release v1.6.0 ↗',
      'dl.freeBadge': '永久免費',
      'dl.copy': '複製',
      'dl.termTitle1': '終端機 · 驗證 SHA-256 雜湊值',
      'dl.termComment1': '# 驗證下載完成的安裝檔',
      'footer.dlDmg': '下載 CoolMac v1.6.0 (DMG)',
      'footer.ghRelease': 'GitHub Release v1.6.0',
      'faq.title': '安裝前常見問題。',
      'faq.sub': '關於 Apple 晶片安全性、權限分離、無風扇 MacBook Air 以及首次開啟步驟的完整說明。',
      'faq.contact': '聯絡 @marco.tsk_smile',
      'faq.q1': '在 Apple Silicon Mac 上覆寫風扇曲線安全嗎？',
      'faq.a1': '完全安全。CoolMac 會將所有目標 RPM 嚴格限制在該台 Mac SMC 回報的硬體安全區間（<code>F0Mn</code> 至 <code>F0Mx</code>），內建 95°C 硬體看門狗會在高溫時立即恢復 Apple 原生 Auto 溫控，且結束 App 時會同步將 <code>FS! </code> / <code>F0Md</code> 歸還給系統管理。',
      'faq.q2': '為什麼調整風扇轉速需要管理員權限？',
      'faq.a2': 'macOS 允許一般應用程式讀取溫度與功耗，但核心將寫入 <code>AppleSMC</code> 風扇控制鍵值鎖定為 <code>root</code> (<code>euid == 0</code>) 專屬。CoolMac 透過單次授權安裝極輕量的按需執行檔 <code>com.coolmac.smchelper</code>（零背景常駐 Daemon），避免反覆要求輸入密碼。',
      'faq.q6': 'CoolMac 會改寫電池充電上限或與 macOS 電池健康度衝突嗎？',
      'faq.a6': '完全不會。CoolMac v1.3.4 對電池採 100% 唯讀監測 —— 絕不寫入充電抑制或強制放電 SMC 暫存器，因此與 macOS 系統內建「最佳化電池充電」或其他電源工具完全零衝突；同時透過即時比對 <code>B0AV × B0AC</code> 瓦數消除系統狀態延遲，並支援插電自動切換風扇模式。',
      'faq.q3': '在沒有風扇的 MacBook Air 上執行會怎樣？',
      'faq.a3': '所有即時晶片溫度、電池健康指標與 AppleSMC 功耗 Sankey 圖皆可在 MacBook Air 上原生運作！當偵測到 <code>FNum == 0</code> 時，風扇控制區會自動切換為虛擬硬體物理模擬模式。',
      'faq.q4': '首次開啟時 macOS 顯示「無法驗證 CoolMac」該怎麼辦？',
      'faq.a4': 'CoolMac 完全免費提供，採用標準 Ad-hoc 簽署而非付費 Apple Developer ID。請在 Finder 的 <code>/Applications</code> 中對 App 按下右鍵 → 選擇<strong>「打開」</strong>並確認一次，或至「系統設定 → 隱私權與安全性」點擊「強制打開」即可。',
      'faq.q5': '為什麼打開 CoolMac 後 Dock 上沒有出現圖示？',
      'faq.a5': '這是刻意設計的原生體驗！CoolMac 設定了 <code>LSUIElement = true</code> 並常駐於選單列右上角；即使開啟完整控制台視窗（支援 <code>⌘W</code> 關閉視窗、<code>⌘Q</code> 結束程式），你的 Dock 依然保持乾淨俐落。',
      'footer.ctaHeadline': '讓你的 Mac 時刻保持冷靜、安靜且透明可控。',
      'footer.ctaBtn': '免費下載 CoolMac (DMG)',
      'footer.brandDesc': '專為 macOS 14 Sonoma 與 15 Sequoia 打造的原生 Swift 6 風扇曲線、插電自動切換與 AppleSMC 熱功耗監測工具。',
      'footer.colProduct': '產品導覽',
      'footer.colSister': 'Marco TSK 作品',
      'footer.colContact': '聯絡與下載',
      'footer.legal': '獨立開發專案，與 Apple Inc. 無關聯。macOS 與 Apple Silicon 為 Apple Inc. 之註冊商標。'
    }
  };

  let currentLang = 'en';
  try {
    const saved = localStorage.getItem('coolmac-lang');
    if (saved === 'zh-Hant' || saved === 'en') currentLang = saved;
  } catch (_) {}

  function tDynamic(enText, zhText) {
    return currentLang === 'zh-Hant' ? zhText : enText;
  }

  /* ============================================================
     2. TOAST & NAVIGATION INTERACTIONS
  ============================================================ */
  const toastEl = $('#toast');
  let toastTimer = 0;
  function showToast(msg) {
    if (!toastEl) return;
    toastEl.textContent = msg;
    toastEl.classList.add('is-visible');
    window.clearTimeout(toastTimer);
    toastTimer = window.setTimeout(() => {
      toastEl.classList.remove('is-visible');
    }, 2400);
  }

  const siteHeader = $('#siteHeader');
  const onScroll = () => {
    if (siteHeader) {
      siteHeader.classList.toggle('is-scrolled', window.scrollY > 12);
    }
  };
  window.addEventListener('scroll', onScroll, { passive: true });
  onScroll();

  const menuToggle = $('#menuToggle');
  const mobileDrawer = $('#mobileDrawer');
  function closeMobileDrawer() {
    if (!menuToggle || !mobileDrawer) return;
    menuToggle.setAttribute('aria-expanded', 'false');
    mobileDrawer.classList.remove('is-open');
    mobileDrawer.hidden = true;
  }
  menuToggle?.addEventListener('click', () => {
    const open = menuToggle.getAttribute('aria-expanded') !== 'true';
    menuToggle.setAttribute('aria-expanded', String(open));
    mobileDrawer.hidden = !open;
    mobileDrawer.classList.toggle('is-open', open);
  });
  $$('#mobileDrawer a').forEach((link) => {
    link.addEventListener('click', closeMobileDrawer);
  });

  /* Copy CLI commands */
  $$('.copy-cmd-btn').forEach((btn) => {
    btn.addEventListener('click', () => {
      const cmd = btn.dataset.copy || '';
      const labelSpan = $('span', btn);
      navigator.clipboard?.writeText(cmd).then(() => {
        if (labelSpan) labelSpan.textContent = tDynamic('Copied', '已複製');
        showToast(tDynamic('Copied command to clipboard', '已複製終端機指令'));
        window.setTimeout(() => {
          if (labelSpan) labelSpan.textContent = tDynamic('Copy', '複製');
        }, 1800);
      }).catch(() => {
        showToast(cmd);
      });
    });
  });

  /* FAQ Accordion */
  $$('#faqAccordion .faq-q').forEach((btn) => {
    btn.addEventListener('click', () => {
      const item = btn.closest('.faq-item');
      if (!item) return;
      const isOpen = item.classList.contains('is-open');
      $$('#faqAccordion .faq-item').forEach((other) => {
        other.classList.remove('is-open');
        $('.faq-q', other)?.setAttribute('aria-expanded', 'false');
      });
      if (!isOpen) {
        item.classList.add('is-open');
        btn.setAttribute('aria-expanded', 'true');
      }
    });
  });

  /* ============================================================
     3. PORTED SWIFT TrioMenuBarIconRenderer (120x120 CANVAS)
  ============================================================ */
  const TRIO_GEOM = {
    size: 120,
    cx: 60,
    cy: 60.8,
    r: 53.2,
    start: (148.69 * Math.PI) / 180,
    sweep: (242.62 * Math.PI) / 180,
    lineW: 10.8,
    dots: [
      { x: 32.5, y: 105.2 },
      { x: 50.6, y: 112.4 },
      { x: 69.4, y: 112.4 },
      { x: 87.5, y: 105.2 }
    ],
    dotR: 6.2,
    botArcStart: (121.82 * Math.PI) / 180,
    botArcEnd: (59.12 * Math.PI) / 180
  };

  function drawTrioArcSegments(ctx, fromFrac, toFrac, hasGap, gapWidth) {
    const s = clamp(fromFrac, 0, 1);
    const e = clamp(toFrac, 0, 1);
    if (e <= s) return;
    ctx.beginPath();
    if (!hasGap || gapWidth <= 0) {
      ctx.arc(TRIO_GEOM.cx, TRIO_GEOM.cy, TRIO_GEOM.r, TRIO_GEOM.start + TRIO_GEOM.sweep * s, TRIO_GEOM.start + TRIO_GEOM.sweep * e, false);
      ctx.stroke();
      return;
    }
    const arcLen = TRIO_GEOM.r * TRIO_GEOM.sweep;
    const gapFrac = clamp(gapWidth / arcLen, 0, 0.85);
    const gapStart = (1 - gapFrac) / 2;
    const gapEnd = gapStart + gapFrac;

    const firstEnd = Math.min(e, gapStart);
    if (firstEnd > s) {
      ctx.beginPath();
      ctx.arc(TRIO_GEOM.cx, TRIO_GEOM.cy, TRIO_GEOM.r, TRIO_GEOM.start + TRIO_GEOM.sweep * s, TRIO_GEOM.start + TRIO_GEOM.sweep * firstEnd, false);
      ctx.stroke();
    }
    const secondStart = Math.max(s, gapEnd);
    if (e > secondStart) {
      ctx.beginPath();
      ctx.arc(TRIO_GEOM.cx, TRIO_GEOM.cy, TRIO_GEOM.r, TRIO_GEOM.start + TRIO_GEOM.sweep * secondStart, TRIO_GEOM.start + TRIO_GEOM.sweep * e, false);
      ctx.stroke();
    }
  }

  function renderTrioCanvas(canvas, opts) {
    if (!canvas) return;
    const ctx = canvas.getContext('2d');
    if (!ctx) return;
    const w = canvas.width;
    const h = canvas.height;
    ctx.clearRect(0, 0, w, h);

    ctx.save();
    const scale = w / TRIO_GEOM.size;
    ctx.scale(scale, scale);
    ctx.lineCap = 'round';
    ctx.lineJoin = 'round';

    const fg = opts.dark ? 'rgba(244, 249, 255, 0.96)' : 'rgba(11, 21, 38, 0.92)';
    const track = opts.dark ? 'rgba(244, 249, 255, 0.24)' : 'rgba(11, 21, 38, 0.22)';
    const green = opts.dark ? '#38d96c' : '#15803d';
    const cyan = opts.dark ? '#22d3ee' : '#0956d6';

    const hasGap = opts.topStyle !== 'ringOnly';
    const gapW = opts.topStyle === 'percentage' ? 66 : 52;

    /* 1. Outer Battery Ring */
    ctx.lineWidth = TRIO_GEOM.lineW;
    ctx.strokeStyle = track;
    drawTrioArcSegments(ctx, 0, 1, hasGap, gapW);

    const rawProg = clamp(opts.batteryPct / 100, 0, 1);
    const arcLen = TRIO_GEOM.r * TRIO_GEOM.sweep;
    const gap = hasGap ? clamp(gapW / arcLen, 0, 0.85) : 0;
    const visLen = 1 - gap;
    const visCoord = Math.min(visLen, rawProg * visLen);
    const mappedProg = hasGap ? (visCoord <= visLen / 2 ? visCoord : visCoord + gap) : rawProg;

    ctx.strokeStyle = opts.charging ? green : fg;
    drawTrioArcSegments(ctx, 0, mappedProg, hasGap, gapW);

    if (opts.topStyle === 'smart') {
      ctx.fillStyle = opts.charging ? green : fg;
      ctx.beginPath();
      ctx.moveTo(63, 2.5);
      ctx.lineTo(52.5, 14.5);
      ctx.lineTo(59.2, 14.5);
      ctx.lineTo(56.5, 24.5);
      ctx.lineTo(68, 11.8);
      ctx.lineTo(61.2, 11.8);
      ctx.closePath();
      ctx.fill();
    } else if (opts.topStyle === 'percentage') {
      ctx.fillStyle = opts.charging ? green : fg;
      ctx.font = '700 26px "JetBrains Mono", monospace';
      ctx.textAlign = 'center';
      ctx.textBaseline = 'middle';
      ctx.fillText(String(opts.batteryPct), TRIO_GEOM.cx, 13.5);
    }

    /* 2. Center Slot */
    const activeTint = opts.manualOverride ? cyan : fg;
    if (opts.centerSlot === 'fanGlyph') {
      ctx.save();
      ctx.translate(TRIO_GEOM.cx, TRIO_GEOM.cy + 1);
      ctx.fillStyle = activeTint;
      for (let i = 0; i < 7; i++) {
        ctx.save();
        ctx.rotate((i * 2 * Math.PI) / 7);
        ctx.beginPath();
        ctx.moveTo(0, -6);
        ctx.quadraticCurveTo(9, -18, 3, -24);
        ctx.quadraticCurveTo(-4, -24, -4, -9);
        ctx.closePath();
        ctx.fill();
        ctx.restore();
      }
      ctx.beginPath();
      ctx.arc(0, 0, 6.2, 0, Math.PI * 2);
      ctx.fillStyle = opts.dark ? '#0a101c' : '#f4f8fc';
      ctx.fill();
      ctx.lineWidth = 2.6;
      ctx.strokeStyle = activeTint;
      ctx.stroke();
      ctx.restore();
    } else {
      let centerText = `${Math.round(opts.watts)}W`;
      if (opts.centerSlot === 'batteryPercent') centerText = `${opts.batteryPct}`;
      if (opts.centerSlot === 'fanPercent') centerText = `${Math.round(opts.fanPct)}`;
      const fSize = centerText.length >= 3 ? 31 : 38;
      ctx.fillStyle = opts.centerSlot === 'fanPercent' ? activeTint : fg;
      ctx.font = `700 ${fSize}px "JetBrains Mono", monospace`;
      ctx.textAlign = 'center';
      ctx.textBaseline = 'middle';
      ctx.fillText(centerText, TRIO_GEOM.cx, TRIO_GEOM.cy + 2);
    }

    /* 3. Bottom Fan Indicator */
    if (opts.bottomStyle === 'dots') {
      const lit = opts.fanPct <= 2 ? 0 : opts.fanPct <= 28 ? 1 : opts.fanPct <= 56 ? 2 : opts.fanPct <= 84 ? 3 : 4;
      TRIO_GEOM.dots.forEach((pt, idx) => {
        ctx.beginPath();
        ctx.arc(pt.x, pt.y, TRIO_GEOM.dotR, 0, Math.PI * 2);
        ctx.fillStyle = idx < lit ? activeTint : track;
        ctx.fill();
      });
    } else if (opts.bottomStyle === 'arc') {
      ctx.lineWidth = TRIO_GEOM.lineW;
      ctx.strokeStyle = track;
      ctx.beginPath();
      ctx.arc(TRIO_GEOM.cx, TRIO_GEOM.cy, TRIO_GEOM.r, TRIO_GEOM.botArcEnd, TRIO_GEOM.botArcStart, false);
      ctx.stroke();

      const p = clamp(opts.fanPct / 100, 0, 1);
      if (p > 0.02) {
        const span = TRIO_GEOM.botArcStart - TRIO_GEOM.botArcEnd;
        ctx.strokeStyle = activeTint;
        ctx.beginPath();
        ctx.arc(TRIO_GEOM.cx, TRIO_GEOM.cy, TRIO_GEOM.r, TRIO_GEOM.botArcStart - span * p, TRIO_GEOM.botArcStart, false);
        ctx.stroke();
      }
    }

    ctx.restore();
  }

  /* ============================================================
     4. SHARED THERMAL, CURVE & SANKEY SIMULATION ENGINE
  ============================================================ */
  const WORKLOADS = {
    idle: { heatTarget: 37.5, socW: 3.4, dispW: 4.2, usbW: 0.8, adapterW: 65.0 },
    xcode: { heatTarget: 68.0, socW: 27.6, dispW: 6.4, usbW: 4.4, adapterW: 65.0 },
    llm: { heatTarget: 85.5, socW: 51.2, dispW: 6.8, usbW: 6.2, adapterW: 96.0 },
    spike: { heatTarget: 101.5, socW: 76.0, dispW: 7.4, usbW: 8.6, adapterW: 96.0 }
  };

  const DEFAULT_POINTS = [
    { temp: 38, pct: 15 },
    { temp: 55, pct: 40 },
    { temp: 75, pct: 75 },
    { temp: 90, pct: 100 }
  ];

  const state = {
    workload: 'xcode',
    preset: 'balanced', // auto | silent | balanced | turbo | max | custom | manual
    manualPct: 46,
    sensorBinding: 'cpu', // cpu | gpu | ane
    points: DEFAULT_POINTS.map((p) => ({ ...p })),
    cpuTemp: 54.2,
    gpuTemp: 49.4,
    aneTemp: 44.8,
    batTemp: 31.8,
    fanPct: 46,
    leftRpm: 2810,
    rightRpm: 2870,
    batteryFloat: 84.0,
    batteryPct: 84,
    connectedToPower: true,
    autoSwitchEnabled: false,
    pluggedPreset: 'max',
    batteryPreset: 'auto',
    watchdogTripped: false,
    sensorCat: 'all',
    sensorQuery: '',
    trio: {
      topStyle: 'smart',
      centerSlot: 'fanGlyph',
      bottomStyle: 'dots'
    }
  };

  /* 2,000 RPM -> 0 RPM magnetic damping (阻尼) helper:
     Slider 0% = 0 RPM (completely off / 完全不開風扇)
     Slider 20% = 2,000 RPM detent (阻尼點)
     Slider 20%..100% = 2,000 RPM..6,200 RPM linear */
  const DETENT_PCT = 20;
  function resolveDampedSliderPct(rawPct, prevPct) {
    const val = clamp(Number(rawPct) || 0, 0, 100);
    if (val >= DETENT_PCT) return Math.round(val);
    if (val <= 1) return 0;
    const wasOff = prevPct <= 0;
    if (wasOff) {
      // Dragging up from 0 RPM (Off): stay at 0% until crossing 12%, then snap to 20% (2,000 RPM)
      return val >= 12 ? DETENT_PCT : 0;
    }
    // Dragging down from >=2,000 RPM: resist in the [8%..20%] damping zone (hold 2,000 RPM), snap to 0 RPM below 8%
    return val <= 7 ? 0 : DETENT_PCT;
  }

  function targetRpmFromPct(pct, maxRpm) {
    if (pct <= 0) return 0;
    if (pct <= DETENT_PCT) return 2000;
    const ratio = (pct - DETENT_PCT) / (100 - DETENT_PCT);
    return Math.round(2000 + ratio * (maxRpm - 2000));
  }

  function evaluateCurvePct(temp, pts) {
    const sorted = [...pts].sort((a, b) => a.temp - b.temp);
    if (temp <= sorted[0].temp) return sorted[0].pct;
    if (temp >= sorted[sorted.length - 1].temp) return sorted[sorted.length - 1].pct;
    for (let i = 0; i < sorted.length - 1; i++) {
      const a = sorted[i];
      const b = sorted[i + 1];
      if (temp >= a.temp && temp <= b.temp) {
        const t = (temp - a.temp) / Math.max(0.5, b.temp - a.temp);
        return a.pct + t * (b.pct - a.pct);
      }
    }
    return 50;
  }

  function boundSensorTemp() {
    if (state.sensorBinding === 'gpu') return state.gpuTemp;
    if (state.sensorBinding === 'ane') return state.aneTemp;
    return state.cpuTemp;
  }

  function dutyForPresetAtTemp(preset, t) {
    switch (preset) {
      case 'auto':
        return clamp(((t - 42) / 48) * 85 + 12, 12, 100);
      case 'silent':
        return t < 72 ? clamp(15 + (t - 35) * 0.45, 12, 34) : clamp(34 + (t - 72) * 2.6, 34, 100);
      case 'balanced':
        return clamp(((t - 38) / 46) * 78 + 18, 15, 100);
      case 'turbo':
        return clamp(((t - 34) / 34) * 80 + 28, 28, 100);
      case 'max':
        return 100;
      case 'manual':
        return state.manualPct;
      case 'custom':
        return clamp(evaluateCurvePct(t, state.points), 10, 100);
      default:
        return 45;
    }
  }

  function activeCurveSensorTemp() {
    return state.preset === 'custom' ? boundSensorTemp() : state.cpuTemp;
  }

  function evaluatePowerState(wl, systemW) {
    const pct = clamp(Math.round(state.batteryPct), 5, 100);
    if (!state.connectedToPower) {
      return {
        phase: 'onBattery',
        adapterW: 0.0,
        batWatts: -systemW,
        activelyCharging: false,
        smcCode: `B0AV × B0AC · ${tDynamic('Discharging', '放電中')}`,
        subText: tDynamic('On battery power · Discharging', '電池供電中 · 放電中')
      };
    }

    if (pct >= 100) {
      return {
        phase: 'full',
        adapterW: systemW,
        batWatts: 0.0,
        activelyCharging: false,
        smcCode: `B0AV × B0AC · ${tDynamic('Fully Charged', '已充飽')}`,
        subText: tDynamic('Connected to power · Fully charged', '已接電源 · 電池已充飽')
      };
    }

    const taper = pct > 88 ? Math.max(0.22, (100 - pct) / 12) : 1.0;
    const chgW = Math.max(4.5, Math.min(wl.adapterW - systemW, 24.0 * taper));
    const remMins = Math.max(4, Math.round(((72.0 * ((100 - pct) / 100)) / chgW) * 60));
    const remStr = remMins >= 60 ? `${Math.floor(remMins / 60)}h ${remMins % 60}m` : `${remMins}m`;
    return {
      phase: 'charging',
      adapterW: systemW + chgW,
      batWatts: chgW,
      activelyCharging: true,
      smcCode: `B0AV × B0AC · ${tDynamic('Charging', '充電中')}`,
      subText: tDynamic(`Charging · ${remStr} until full`, `充電中 · 約 ${remStr} 充飽`)
    };
  }

  function computeTargetDuty() {
    return dutyForPresetAtTemp(state.preset, activeCurveSensorTemp());
  }

  const simLogList = $('#simLogList');
  function appendLog(msg, kind = '') {
    if (!simLogList) return;
    const li = document.createElement('li');
    if (kind) li.className = `is-${kind}`;
    const timeEl = document.createElement('time');
    const now = new Date();
    timeEl.textContent = now.toTimeString().slice(0, 8);
    const span = document.createElement('span');
    span.textContent = msg;
    li.append(timeEl, span);
    simLogList.appendChild(li);
    while (simLogList.children.length > 18) {
      simLogList.firstElementChild.remove();
    }
    simLogList.scrollTop = simLogList.scrollHeight;
  }

  /* ============================================================
     5. INTERACTIVE SVG 4-POINT CURVE EDITOR (OSCILLOSCOPE BENCH)
  ============================================================ */
  const curveSvg = $('#curveSvg');
  const curveMinorTicks = $('#curveMinorTicks');
  const curveNodesGroup = $('#curveNodesGroup');
  const curveRefPath = $('#curveRefPath');
  const curveLinePath = $('#curveLinePath');
  const curveAreaPath = $('#curveAreaPath');
  const curveOpLine = $('#curveOpLine');
  const curveOpDot = $('#curveOpDot');
  const curveCursorBg = $('#curveCursorBg');
  const curveCursorText = $('#curveCursorText');

  const PLOT = { xMin: 44, xMax: 404, yMin: 20, yMax: 170, tMin: 25, tMax: 100 };
  const tempToX = (temp) => PLOT.xMin + ((clamp(temp, PLOT.tMin, PLOT.tMax) - PLOT.tMin) / (PLOT.tMax - PLOT.tMin)) * (PLOT.xMax - PLOT.xMin);
  const pctToY = (pct) => PLOT.yMax - (clamp(pct, 0, 100) / 100) * (PLOT.yMax - PLOT.yMin);
  const xToTemp = (x) => Math.round(PLOT.tMin + (clamp(x - PLOT.xMin, 0, PLOT.xMax - PLOT.xMin) / (PLOT.xMax - PLOT.xMin)) * (PLOT.tMax - PLOT.tMin));
  const yToPct = (y) => Math.round((1 - clamp(y - PLOT.yMin, 0, PLOT.yMax - PLOT.yMin) / (PLOT.yMax - PLOT.yMin)) * 100);

  // Build oscilloscope minor graticule ticks once
  if (curveMinorTicks) {
    const tickMarkup = [];
    for (let t = 25; t <= 100; t += 5) {
      const x = tempToX(t).toFixed(1);
      const len = t % 10 === 5 ? 5 : 3;
      tickMarkup.push(`<line x1="${x}" y1="${PLOT.yMax - len}" x2="${x}" y2="${PLOT.yMax}"/>`);
    }
    for (let p = 0; p <= 100; p += 10) {
      const y = pctToY(p).toFixed(1);
      const len = p % 50 === 0 ? 5 : 3;
      tickMarkup.push(`<line x1="${PLOT.xMin}" y1="${y}" x2="${PLOT.xMin + len}" y2="${y}"/>`);
    }
    curveMinorTicks.innerHTML = tickMarkup.join('');
  }

  let draggingIdx = -1;

  function renderCurveSvg() {
    if (!curveSvg || !curveNodesGroup) return;
    const sorted = [...state.points].sort((a, b) => a.temp - b.temp);
    const coords = sorted.map((p) => ({ x: tempToX(p.temp), y: pctToY(p.pct), temp: p.temp, pct: p.pct }));

    const customLineD = [
      `M ${PLOT.xMin} ${coords[0].y.toFixed(1)}`,
      ...coords.map((c) => `L ${c.x.toFixed(1)} ${c.y.toFixed(1)}`),
      `L ${PLOT.xMax} ${coords[coords.length - 1].y.toFixed(1)}`
    ].join(' ');

    let activeLineD = customLineD;
    if (state.preset !== 'custom') {
      const samples = [];
      for (let t = PLOT.tMin; t <= PLOT.tMax; t += 2) {
        samples.push({ x: tempToX(t), y: pctToY(dutyForPresetAtTemp(state.preset, t)) });
      }
      samples.push({ x: tempToX(PLOT.tMax), y: pctToY(dutyForPresetAtTemp(state.preset, PLOT.tMax)) });
      activeLineD = samples.map((pt, idx) => `${idx === 0 ? 'M' : 'L'} ${pt.x.toFixed(1)} ${pt.y.toFixed(1)}`).join(' ');
      curveRefPath?.setAttribute('d', customLineD);
    } else {
      curveRefPath?.setAttribute('d', '');
    }

    const areaD = `${activeLineD} L ${PLOT.xMax} ${PLOT.yMax} L ${PLOT.xMin} ${PLOT.yMax} Z`;
    curveLinePath?.setAttribute('d', activeLineD);
    curveAreaPath?.setAttribute('d', areaD);

    const sTemp = activeCurveSensorTemp();
    const opDuty = dutyForPresetAtTemp(state.preset, sTemp);
    const opX = tempToX(sTemp);
    const opY = pctToY(opDuty);
    curveOpLine?.setAttribute('x1', opX.toFixed(1));
    curveOpLine?.setAttribute('x2', opX.toFixed(1));
    curveOpDot?.setAttribute('cx', opX.toFixed(1));
    curveOpDot?.setAttribute('cy', opY.toFixed(1));

    if (curveCursorBg && curveCursorText) {
      const tagText = `${Math.round(sTemp)}°C · ${Math.round(opDuty)}%`;
      const tagW = 82;
      const tagX = clamp(opX - tagW / 2, PLOT.xMin + 2, PLOT.xMax - tagW - 2);
      const tagY = opY > 52 ? opY - 28 : opY + 10;
      curveCursorBg.setAttribute('x', tagX.toFixed(1));
      curveCursorBg.setAttribute('y', tagY.toFixed(1));
      curveCursorBg.setAttribute('width', String(tagW));
      curveCursorText.setAttribute('x', (tagX + tagW / 2).toFixed(1));
      curveCursorText.setAttribute('y', (tagY + 14).toFixed(1));
      curveCursorText.textContent = tagText;
    }

    if (curveNodesGroup.children.length !== state.points.length) {
      curveNodesGroup.innerHTML = '';
      state.points.forEach((_, idx) => {
        const circle = document.createElementNS('http://www.w3.org/2000/svg', 'circle');
        circle.setAttribute('class', 'curve-node');
        circle.setAttribute('r', '6.5');
        circle.setAttribute('tabindex', '0');
        circle.setAttribute('role', 'slider');
        circle.dataset.idx = String(idx);
        circle.addEventListener('keydown', (ev) => {
          const pt = state.points[idx];
          if (!pt) return;
          if (ev.key === 'ArrowUp') { pt.pct = clamp(pt.pct + 5, 0, 100); ev.preventDefault(); }
          else if (ev.key === 'ArrowDown') { pt.pct = clamp(pt.pct - 5, 0, 100); ev.preventDefault(); }
          else if (ev.key === 'ArrowRight') { pt.temp = clamp(pt.temp + 2, 25, 96); ev.preventDefault(); }
          else if (ev.key === 'ArrowLeft') { pt.temp = clamp(pt.temp - 2, 25, 96); ev.preventDefault(); }
          else return;
          state.preset = 'custom';
          syncUI();
        });
        curveNodesGroup.appendChild(circle);
      });
    }

    state.points.forEach((pt, idx) => {
      const node = curveNodesGroup.children[idx];
      if (!node) return;
      node.setAttribute('cx', tempToX(pt.temp).toFixed(1));
      node.setAttribute('cy', pctToY(pt.pct).toFixed(1));
      node.setAttribute('aria-label', `Point ${idx + 1}: ${pt.temp} degrees Celsius, ${pt.pct} percent fan speed`);
      node.setAttribute('aria-valuenow', String(pt.pct));
      node.classList.toggle('is-dragging', draggingIdx === idx);
    });

    const liveLabel = $('#curveLivePoint');
    const summaryLabel = $('#curvePointsSummary');
    if (liveLabel) {
      const sensorCode = state.preset === 'custom' ? state.sensorBinding.toUpperCase() : 'CPU';
      liveLabel.textContent = `${sensorCode}: ${sTemp.toFixed(1)}°C → ${Math.round(opDuty)}% (${presetDisplayName(state.preset)})`;
    }
    if (summaryLabel) {
      summaryLabel.textContent = sorted.map((p, i) => `P${i + 1} ${p.temp}°C/${p.pct}%`).join(' · ');
    }
  }

  function svgPointFromEvent(ev) {
    const rect = curveSvg.getBoundingClientRect();
    const scaleX = 420 / Math.max(1, rect.width);
    const scaleY = 205 / Math.max(1, rect.height);
    return {
      x: (ev.clientX - rect.left) * scaleX,
      y: (ev.clientY - rect.top) * scaleY
    };
  }

  curveSvg?.addEventListener('pointerdown', (ev) => {
    const target = ev.target.closest('.curve-node');
    if (!target) return;
    draggingIdx = Number(target.dataset.idx);
    curveSvg.setPointerCapture?.(ev.pointerId);
    state.preset = 'custom';
    appendLog('Activated Custom 4-Point Curve via CurveEditorView', 'ok');
    syncUI();
  });

  curveSvg?.addEventListener('pointermove', (ev) => {
    if (draggingIdx < 0) return;
    const pt = svgPointFromEvent(ev);
    const minT = draggingIdx > 0 ? state.points[draggingIdx - 1].temp + 4 : 26;
    const maxT = draggingIdx < state.points.length - 1 ? state.points[draggingIdx + 1].temp - 4 : 96;
    state.points[draggingIdx].temp = clamp(xToTemp(pt.x), minT, maxT);
    state.points[draggingIdx].pct = clamp(yToPct(pt.y), 5, 100);
    syncUI();
  });

  const endCurveDrag = () => {
    if (draggingIdx >= 0) {
      const p = state.points[draggingIdx];
      appendLog(`Updated curve node P${draggingIdx + 1} → ${p.temp}°C @ ${p.pct}% duty`, '');
      draggingIdx = -1;
      renderCurveSvg();
    }
  };
  curveSvg?.addEventListener('pointerup', endCurveDrag);
  curveSvg?.addEventListener('pointercancel', endCurveDrag);

  $('#curveSensorSelect')?.addEventListener('change', (ev) => {
    state.sensorBinding = ev.target.value;
    state.preset = 'custom';
    appendLog(`Bound Custom Curve to ${state.sensorBinding.toUpperCase()} sensor channel`, 'ok');
    syncUI();
  });

  /* ============================================================
     6. SANKEY POWER RAIL & 64-SENSOR MATRIX RENDERERS
  ============================================================ */
  function renderSankey(wl, systemW, ce) {
    const svg = $('#sankeySvg');
    if (!svg) return;
    const evalState = ce || evaluatePowerState(wl, systemW);
    const isDrainingOrBat = evalState.batWatts < -0.2;
    const isFull = Math.abs(evalState.batWatts) <= 0.2;
    const chargeW = evalState.activelyCharging ? Math.max(2.0, evalState.batWatts) : 0.0;
    const inputW = isDrainingOrBat ? systemW : evalState.adapterW;
    const total = Math.max(1, inputW);
    const isMobile = window.innerWidth <= 640;

    const srcColor = isDrainingOrBat ? '#f59e0b' : '#3b82f6';
    const srcTitle = isDrainingOrBat
      ? `BAT ${systemW.toFixed(1)}W`
      : `PDTR ${inputW.toFixed(1)}W`;

    const batNodeColor = isDrainingOrBat ? '#f59e0b' : (isFull ? '#22d3ee' : '#22c55e');
    const batLabel = isDrainingOrBat
      ? tDynamic(`${evalState.batWatts.toFixed(1)}W Battery`, `${evalState.batWatts.toFixed(1)}W 電池供電`)
      : isFull
        ? tDynamic('0.0W Full (100%)', '0.0W 已充飽 (100%)')
        : `+${chargeW.toFixed(1)}W ${tDynamic('Charging', '充電中')}`;

    const metaEl = $('#sankeyMeta');
    if (metaEl) {
      metaEl.textContent = tDynamic(
        `Pack ${state.batteryPct}% · ${state.batTemp.toFixed(1)}°C · 12.62 V · Cycle Count 64`,
        `電量 ${state.batteryPct}% · ${state.batTemp.toFixed(1)}°C · 12.62 V · 循環 64 次`
      );
    }

    if (isMobile) {
      svg.setAttribute('viewBox', '0 0 360 222');
      svg.style.height = '222px';
      const hAdapter = 112;
      const hSystem = isFull || isDrainingOrBat ? 92 : Math.max(28, (systemW / total) * hAdapter);
      const hCharge = isFull || isDrainingOrBat ? 14 : Math.max(18, hAdapter - hSystem);
      const hSoc = Math.max(14, (wl.socW / Math.max(1, systemW)) * hSystem);
      const hDisp = Math.max(10, (wl.dispW / Math.max(1, systemW)) * hSystem);
      const hUsb = Math.max(8, hSystem - hSoc - hDisp);

      const batFlowPath = isFull || isDrainingOrBat
        ? `<line x1="20" y1="196" x2="130" y2="196" stroke="${batNodeColor}" stroke-width="2" stroke-dasharray="5 4" opacity="0.75"/>`
        : `<path d="M 20 ${48 + hSystem + hCharge / 2} C 68 ${48 + hSystem + hCharge / 2}, 82 ${204 - hCharge / 2}, 130 ${204 - hCharge / 2}" fill="none" stroke="url(#skBatM)" stroke-width="${hCharge}"/>`;

      svg.innerHTML = `
        <defs>
          <linearGradient id="skSysM" x1="0" y1="0" x2="1" y2="0">
            <stop offset="0%" stop-color="${srcColor}" stop-opacity="0.55"/>
            <stop offset="100%" stop-color="#22d3ee" stop-opacity="0.55"/>
          </linearGradient>
          <linearGradient id="skBatM" x1="0" y1="0" x2="1" y2="0">
            <stop offset="0%" stop-color="#3b82f6" stop-opacity="0.45"/>
            <stop offset="100%" stop-color="#22c55e" stop-opacity="0.55"/>
          </linearGradient>
        </defs>
        <rect x="8" y="48" width="12" height="${hAdapter}" rx="3" fill="${srcColor}"/>
        <text x="8" y="34" fill="#f0f6ff" font-family="JetBrains Mono, monospace" font-size="12" font-weight="700">${srcTitle}</text>

        <path d="M 20 ${48 + hSystem / 2} C 68 ${48 + hSystem / 2}, 82 ${44 + hSystem / 2}, 130 ${44 + hSystem / 2}" fill="none" stroke="url(#skSysM)" stroke-width="${hSystem}"/>
        ${batFlowPath}

        <rect x="130" y="44" width="12" height="${hSystem}" rx="3" fill="#22d3ee"/>
        <text x="130" y="34" fill="#f0f6ff" font-family="JetBrains Mono, monospace" font-size="12" font-weight="700">PSTR ${systemW.toFixed(1)}W</text>

        <rect x="130" y="${204 - hCharge}" width="12" height="${hCharge}" rx="3" fill="${batNodeColor}"/>
        <text x="148" y="201" fill="#cbd8ec" font-family="JetBrains Mono, monospace" font-size="11.5" font-weight="600">${batLabel}</text>

        <path d="M 142 ${44 + hSoc / 2} C 185 ${44 + hSoc / 2}, 198 50, 232 50" fill="none" stroke="rgba(34,211,238,0.45)" stroke-width="${hSoc}"/>
        <rect x="232" y="${50 - hSoc / 2}" width="10" height="${hSoc}" rx="3" fill="#38bdf8"/>
        <text x="248" y="54" fill="#f0f6ff" font-family="JetBrains Mono, monospace" font-size="12">SoC ${wl.socW.toFixed(1)}W</text>

        <path d="M 142 ${44 + hSoc + hDisp / 2} C 185 ${44 + hSoc + hDisp / 2}, 198 104, 232 104" fill="none" stroke="rgba(96,165,250,0.42)" stroke-width="${hDisp}"/>
        <rect x="232" y="${104 - hDisp / 2}" width="10" height="${hDisp}" rx="3" fill="#60a5fa"/>
        <text x="248" y="108" fill="#b7cae4" font-family="JetBrains Mono, monospace" font-size="12">XDR ${wl.dispW.toFixed(1)}W</text>

        <path d="M 142 ${44 + hSoc + hDisp + hUsb / 2} C 185 ${44 + hSoc + hDisp + hUsb / 2}, 198 152, 232 152" fill="none" stroke="rgba(148,163,184,0.38)" stroke-width="${hUsb}"/>
        <rect x="232" y="${152 - hUsb / 2}" width="10" height="${hUsb}" rx="3" fill="#93c5fd"/>
        <text x="248" y="156" fill="#b7cae4" font-family="JetBrains Mono, monospace" font-size="12">USB ${wl.usbW.toFixed(1)}W</text>
      `;
      return;
    }

    svg.setAttribute('viewBox', '0 0 720 215');
    svg.style.height = '215px';
    const hAdapter = 112;
    const hSystem = isFull || isDrainingOrBat ? 92 : Math.max(26, (systemW / total) * hAdapter);
    const hCharge = isFull || isDrainingOrBat ? 14 : Math.max(18, hAdapter - hSystem);

    const hSoc = Math.max(14, (wl.socW / Math.max(1, systemW)) * hSystem);
    const hDisp = Math.max(10, (wl.dispW / Math.max(1, systemW)) * hSystem);
    const hUsb = Math.max(8, hSystem - hSoc - hDisp);

    const desktopBatFlow = isFull || isDrainingOrBat
      ? `<line x1="34" y1="170" x2="296" y2="170" stroke="${batNodeColor}" stroke-width="2" stroke-dasharray="6 5" opacity="0.72"/>`
      : `<path d="M 34 ${46 + hSystem + hCharge / 2} C 150 ${46 + hSystem + hCharge / 2}, 180 ${176 - hCharge / 2}, 296 ${176 - hCharge / 2}" fill="none" stroke="url(#skBat)" stroke-width="${hCharge}"/>`;

    svg.innerHTML = `
      <defs>
        <linearGradient id="skSys" x1="0" y1="0" x2="1" y2="0">
          <stop offset="0%" stop-color="${srcColor}" stop-opacity="0.55"/>
          <stop offset="100%" stop-color="#22d3ee" stop-opacity="0.55"/>
        </linearGradient>
        <linearGradient id="skBat" x1="0" y1="0" x2="1" y2="0">
          <stop offset="0%" stop-color="#3b82f6" stop-opacity="0.45"/>
          <stop offset="100%" stop-color="#22c55e" stop-opacity="0.55"/>
        </linearGradient>
      </defs>

      <!-- Stage 1: Power Source -->
      <rect x="18" y="46" width="16" height="${hAdapter}" rx="4" fill="${srcColor}"/>
      <text x="42" y="36" fill="#f0f6ff" font-family="JetBrains Mono, monospace" font-size="13" font-weight="700">${isDrainingOrBat ? `B0AV/B0AC ${systemW.toFixed(1)}W Battery` : `PDTR ${inputW.toFixed(1)}W USB-C`}</text>

      <!-- Flow Source -> System & Battery -->
      <path d="M 34 ${46 + hSystem / 2} C 150 ${46 + hSystem / 2}, 180 ${40 + hSystem / 2}, 296 ${40 + hSystem / 2}" fill="none" stroke="url(#skSys)" stroke-width="${hSystem}"/>
      ${desktopBatFlow}

      <!-- Stage 2: System PSTR & Battery State -->
      <rect x="296" y="40" width="16" height="${hSystem}" rx="4" fill="#22d3ee"/>
      <text x="320" y="34" fill="#f0f6ff" font-family="JetBrains Mono, monospace" font-size="13" font-weight="700">PSTR ${systemW.toFixed(1)}W</text>

      <rect x="296" y="${176 - hCharge}" width="16" height="${hCharge}" rx="4" fill="${batNodeColor}"/>
      <text x="320" y="196" fill="#cbd8ec" font-family="JetBrains Mono, monospace" font-size="13" font-weight="600">B0AC · ${batLabel}</text>

      <!-- Stage 3: SoC, Display, USB-C Rails -->
      <path d="M 312 ${40 + hSoc / 2} C 425 ${40 + hSoc / 2}, 455 44, 548 44" fill="none" stroke="rgba(34,211,238,0.45)" stroke-width="${hSoc}"/>
      <rect x="548" y="${44 - hSoc / 2}" width="14" height="${hSoc}" rx="3" fill="#38bdf8"/>
      <text x="570" y="48" fill="#f0f6ff" font-family="JetBrains Mono, monospace" font-size="13">PHPC SoC · ${wl.socW.toFixed(1)}W</text>

      <path d="M 312 ${40 + hSoc + hDisp / 2} C 425 ${40 + hSoc + hDisp / 2}, 455 106, 548 106" fill="none" stroke="rgba(96,165,250,0.42)" stroke-width="${hDisp}"/>
      <rect x="548" y="${106 - hDisp / 2}" width="14" height="${hDisp}" rx="3" fill="#60a5fa"/>
      <text x="570" y="110" fill="#b7cae4" font-family="JetBrains Mono, monospace" font-size="13">PDBR XDR · ${wl.dispW.toFixed(1)}W</text>

      <path d="M 312 ${40 + hSoc + hDisp + hUsb / 2} C 425 ${40 + hSoc + hDisp + hUsb / 2}, 455 160, 548 160" fill="none" stroke="rgba(148,163,184,0.38)" stroke-width="${hUsb}"/>
      <rect x="548" y="${160 - hUsb / 2}" width="14" height="${hUsb}" rx="3" fill="#93c5fd"/>
      <text x="570" y="164" fill="#b7cae4" font-family="JetBrains Mono, monospace" font-size="13">D1J..D4J USB-C · ${wl.usbW.toFixed(1)}W</text>
    `;
  }

  function buildSensorRows(wl, systemW, ce) {
    const pwrBadge = tDynamic('Power', '供電');
    const evalState = ce || evaluatePowerState(wl, systemW);
    return [
      { key: 'Tp01', name: tDynamic('P-Cluster Die Core 1', 'P-Cluster 效能核心 1'), cat: 'CPU', catLabel: 'CPU', val: `${(state.cpuTemp + 1.8).toFixed(1)}°C`, pct: clamp(state.cpuTemp, 20, 100) },
      { key: 'Tp05', name: tDynamic('P-Cluster Die Core 5', 'P-Cluster 效能核心 5'), cat: 'CPU', catLabel: 'CPU', val: `${(state.cpuTemp + 0.6).toFixed(1)}°C`, pct: clamp(state.cpuTemp, 20, 100) },
      { key: 'Tp09', name: tDynamic('E-Cluster Efficiency Die', 'E-Cluster 節能核心叢集'), cat: 'CPU', catLabel: 'CPU', val: `${(state.cpuTemp - 6.4).toFixed(1)}°C`, pct: clamp(state.cpuTemp - 6, 20, 100) },
      { key: 'Tg05', name: tDynamic('GPU Shader Core Peak', 'GPU 著色核心峰值'), cat: 'GPU', catLabel: 'GPU', val: `${(state.gpuTemp + 1.4).toFixed(1)}°C`, pct: clamp(state.gpuTemp, 20, 100) },
      { key: 'Tg0D', name: tDynamic('GPU Memory Controller', 'GPU 記憶體控制器'), cat: 'GPU', catLabel: 'GPU', val: `${(state.gpuTemp - 2.1).toFixed(1)}°C`, pct: clamp(state.gpuTemp - 2, 20, 100) },
      { key: 'TH0x', name: tDynamic('Apple Neural Engine (16-core)', 'Apple 神經網路引擎 (16 核心)'), cat: 'ANE', catLabel: 'ANE', val: `${state.aneTemp.toFixed(1)}°C`, pct: clamp(state.aneTemp, 20, 100) },
      { key: 'TW0P', name: tDynamic('Wi-Fi 6E / Logic Board Proximity', 'Wi-Fi 6E 與主機板周邊'), cat: 'CPU', catLabel: 'CPU', val: `${(state.cpuTemp * 0.68 + 9).toFixed(1)}°C`, pct: 44 },
      { key: 'TN0D', name: tDynamic('Internal Apple SSD Controller', '內建 Apple SSD 控制器'), cat: 'Power', catLabel: pwrBadge, val: `${(33.5 + wl.usbW * 0.6).toFixed(1)}°C`, pct: 38 },
      { key: 'TB0T', name: tDynamic('SmartBattery Pack Thermistor', '電池模組溫度感測器'), cat: 'Power', catLabel: pwrBadge, val: `${state.batTemp.toFixed(1)}°C`, pct: clamp(state.batTemp * 2.1, 20, 100) },
      { key: 'PDBR', name: tDynamic('Liquid Retina XDR Backlight', 'Liquid Retina XDR 螢幕背光'), cat: 'Power', catLabel: pwrBadge, val: `${wl.dispW.toFixed(1)} W`, pct: clamp(wl.dispW * 8, 12, 100) },
      { key: 'PSTR', name: tDynamic('Total System Power Load', '系統總負載功率'), cat: 'Power', catLabel: pwrBadge, val: `${systemW.toFixed(1)} W`, pct: clamp(systemW, 5, 100) },
      { key: 'PDTR', name: tDynamic('USB-C PD Adapter Input', 'USB-C 電源轉接器輸入'), cat: 'Power', catLabel: pwrBadge, val: `${evalState.adapterW.toFixed(1)} W`, pct: clamp(evalState.adapterW, 2, 100) },
      { key: 'PHPC', name: tDynamic('Apple Silicon SoC Package', 'Apple Silicon 晶片封裝功耗'), cat: 'Power', catLabel: pwrBadge, val: `${wl.socW.toFixed(1)} W`, pct: clamp(wl.socW, 5, 100) },
      { key: 'B0AV', name: tDynamic('Pack Voltage (Little-Endian ui16)', '電池組電壓 (Little-Endian ui16)'), cat: 'Power', catLabel: pwrBadge, val: '12.62 V', pct: 76 }
    ];
  }

  function renderSensors(wl, systemW, ce) {
    const wrap = $('#sensorTableWrap');
    if (!wrap) return;
    const q = state.sensorQuery.trim().toLowerCase();
    const rows = buildSensorRows(wl, systemW, ce).filter((r) => {
      if (state.sensorCat !== 'all' && r.cat !== state.sensorCat) return false;
      if (q && !r.key.toLowerCase().includes(q) && !r.name.toLowerCase().includes(q)) return false;
      return true;
    });
    wrap.innerHTML = rows.map((r) => `
      <div class="sensor-row">
        <span class="sensor-key">${r.key}</span>
        <span class="sensor-name">${r.name}</span>
        <span class="sensor-cat">${r.catLabel}</span>
        <div class="sensor-meter"><span style="width:${Math.round(r.pct)}%"></span></div>
        <span class="sensor-val">${r.val}</span>
      </div>
    `).join('');
  }

  /* ============================================================
     7. MASTER UI SYNCHRONIZATION & THERMAL TICK
  ============================================================ */
  function presetDisplayName(p) {
    const names = {
      auto: tDynamic('Auto (System)', 'Auto (系統原生)'),
      silent: tDynamic('Silent', '靜音模式'),
      balanced: tDynamic('Balanced', '平衡模式'),
      turbo: tDynamic('Turbo', '疾速散熱'),
      max: tDynamic('Max (Full Blast)', 'Max (全速)'),
      custom: tDynamic('Custom Curve', '自訂 4 點曲線'),
      manual: tDynamic('Manual Override', '手動轉速覆寫')
    };
    return names[p] || p;
  }

  function syncUI() {
    const wl = WORKLOADS[state.workload] || WORKLOADS.xcode;
    const systemW = wl.socW + wl.dispW + wl.usbW;
    const powerEval = evaluatePowerState(wl, systemW);
    const targetPct = Math.round(computeTargetDuty());
    state.fanPct = targetPct;

    const targetLeft = targetRpmFromPct(targetPct, 6100);
    const targetRight = targetRpmFromPct(targetPct, 6200);
    if (targetPct <= 0) {
      state.leftRpm = Math.max(0, Math.round(state.leftRpm * 0.35));
      if (state.leftRpm < 60) state.leftRpm = 0;
      state.rightRpm = Math.max(0, Math.round(state.rightRpm * 0.35));
      if (state.rightRpm < 60) state.rightRpm = 0;
    } else {
      state.leftRpm = Math.round(state.leftRpm + (targetLeft - state.leftRpm) * 0.48);
      state.rightRpm = Math.round(state.rightRpm + (targetRight - state.rightRpm) * 0.48);
    }
    const avgRpm = targetPct <= 0 ? 0 : Math.round((state.leftRpm + state.rightRpm) / 2);

    const isOverride = state.preset !== 'auto';

    /* Render all TrioMenuBarIconRenderer canvases */
    const baseTrioOpts = {
      batteryPct: state.batteryPct,
      charging: powerEval.activelyCharging,
      watts: systemW,
      fanPct: state.fanPct,
      manualOverride: isOverride,
      topStyle: state.trio.topStyle,
      centerSlot: state.trio.centerSlot,
      bottomStyle: state.trio.bottomStyle
    };
    renderTrioCanvas($('#heroTrioCanvas'), { ...baseTrioOpts, dark: true });
    renderTrioCanvas($('#studioDarkBarCanvas'), { ...baseTrioOpts, dark: true });
    renderTrioCanvas($('#studioLightBarCanvas'), { ...baseTrioOpts, dark: false });
    renderTrioCanvas($('#studioZoomCanvas'), { ...baseTrioOpts, dark: true });

    const simAcBtn = $('#simAcPlugBtn');
    const simAcLbl = $('#simAcPlugLabel');
    if (simAcBtn) simAcBtn.classList.toggle('is-active', state.connectedToPower);
    if (simAcLbl) {
      simAcLbl.textContent = state.connectedToPower
        ? tDynamic('AC Plugged', '已接電源')
        : tDynamic('On Battery', '電池供電');
    }

    /* Hero Menu Bar & Popover updates */
    const heroReadout = $('#heroMenubarReadout');
    if (heroReadout) {
      heroReadout.textContent = avgRpm <= 0
        ? `OFF · ${Math.round(state.cpuTemp)}°C`
        : `${avgRpm.toLocaleString()} RPM · ${Math.round(state.cpuTemp)}°C`;
    }

    const popBatTitle = $('#popBatteryTitle');
    if (popBatTitle) popBatTitle.textContent = tDynamic(`Battery · ${state.batteryPct}%`, `電池 · ${state.batteryPct}%`);

    const popBatSub = $('#popBatterySub');
    if (popBatSub) popBatSub.textContent = powerEval.subText;

    const popWatts = $('#popSystemWatts');
    if (popWatts) popWatts.textContent = `${systemW.toFixed(1)} W`;

    const popMode = $('#popActiveModeLabel');
    if (popMode) {
      popMode.textContent = presetDisplayName(state.preset);
    }

    const popAvg = $('#popAvgRpmText');
    if (popAvg) {
      popAvg.textContent = avgRpm <= 0
        ? tDynamic('0 RPM · Fan Off', '0 RPM · 完全停止')
        : tDynamic(`${avgRpm.toLocaleString()} RPM avg`, `平均 ${avgRpm.toLocaleString()} RPM`);
    }

    const cpuChip = $('#popCpuChip');
    const gpuChip = $('#popGpuChip');
    if (cpuChip) {
      cpuChip.textContent = `CPU ${Math.round(state.cpuTemp)}°C`;
      cpuChip.classList.toggle('is-hot', state.cpuTemp >= 76 && state.cpuTemp < 90);
      cpuChip.classList.toggle('is-critical', state.cpuTemp >= 90);
    }
    if (gpuChip) {
      gpuChip.textContent = `GPU ${Math.round(state.gpuTemp)}°C`;
      gpuChip.classList.toggle('is-hot', state.gpuTemp >= 76);
    }

    const wdBanner = $('#popWatchdogBanner');
    if (wdBanner) {
      wdBanner.hidden = !state.watchdogTripped;
    }

    $$('#popPresetGrid .pop-preset-btn').forEach((btn) => {
      btn.classList.toggle('is-active', btn.dataset.preset === state.preset);
    });
    $$('#simPresetBar .sim-preset-pill').forEach((btn) => {
      btn.classList.toggle('is-active', btn.dataset.preset === state.preset);
    });

    const popRange = $('#popManualRange');
    if (popRange) {
      const min = Number(popRange.min) || 0;
      const max = Number(popRange.max) || 100;
      const clampedVal = clamp(state.fanPct, min, max);
      const fillPct = clamp(((clampedVal - min) / (max - min)) * 100, 0, 100);
      popRange.value = String(clampedVal);
      popRange.style.setProperty('--fill', `${fillPct.toFixed(2)}%`);
      popRange.classList.toggle('is-off', clampedVal <= 0);
    }
    const popSliderVal = $('#popSliderValue');
    if (popSliderVal) {
      popSliderVal.textContent = avgRpm <= 0
        ? tDynamic('OFF · 0 RPM (完全不開)', 'OFF · 0 RPM (完全不開)')
        : `${state.fanPct}% · ${avgRpm.toLocaleString()} RPM`;
    }

    /* Plug-in Auto Mode UI sync */
    const autoBox = $('#popAutoSwitchBox');
    const autoToggle = $('#popAutoSwitchToggle');
    const autoStatus = $('#popAutoSwitchStatus');
    const acBtn = $('#popAcSourceBtn');
    const acLabel = $('#popAcSourceLabel');
    const pluggedSel = $('#popPluggedPresetSelect');
    const batSel = $('#popBatteryPresetSelect');
    if (autoBox) autoBox.classList.toggle('is-enabled', state.autoSwitchEnabled);
    if (autoToggle) autoToggle.setAttribute('aria-checked', String(state.autoSwitchEnabled));
    if (acBtn) acBtn.classList.toggle('is-plugged', state.connectedToPower);
    if (acLabel) {
      acLabel.textContent = state.connectedToPower
        ? tDynamic('AC Plugged', '已插電 AC')
        : tDynamic('On Battery', '電池供電');
    }
    if (pluggedSel && pluggedSel.value !== state.pluggedPreset) pluggedSel.value = state.pluggedPreset;
    if (batSel && batSel.value !== state.batteryPreset) batSel.value = state.batteryPreset;
    if (autoStatus) {
      if (state.autoSwitchEnabled) {
        const activeRule = state.connectedToPower ? state.pluggedPreset : state.batteryPreset;
        autoStatus.textContent = tDynamic(
          `Active: ${ state.connectedToPower ? 'AC Plugged' : 'Battery' } → ${presetDisplayName(activeRule)}`,
          `已啟用：${ state.connectedToPower ? '插電中' : '電池模式' } → ${presetDisplayName(activeRule)}`
        );
      } else {
        autoStatus.textContent = tDynamic(
          'Switch preset automatically on AC plug-in',
          '插上電源自動切換至指定風扇模式'
        );
      }
    }

    const popL = $('#popLeftFan');
    const popR = $('#popRightFan');
    if (popL) popL.textContent = tDynamic(`F0Ac Left: ${state.leftRpm.toLocaleString()} RPM`, `F0Ac 左風扇：${state.leftRpm.toLocaleString()} RPM`);
    if (popR) popR.textContent = tDynamic(`F1Ac Right: ${state.rightRpm.toLocaleString()} RPM`, `F1Ac 右風扇：${state.rightRpm.toLocaleString()} RPM`);

    const simTopReadout = $('#simTopReadout');
    if (simTopReadout) {
      simTopReadout.textContent = tDynamic(
        'M3 Max · 2 Fans · Zero-Daemon Helper',
        'M3 Max · 雙風扇 · 按需安全輔助程式'
      );
    }

    /* Popover Route 2 Rails */
    const rAd = $('#popRailAdapter');
    const rSy = $('#popRailSystem');
    const rBa = $('#popRailBattery');
    const rSo = $('#popRailSoc');
    const rDp = $('#popRailDisplay');
    const rPk = $('#popRailPack');
    if (rAd) rAd.textContent = `${powerEval.adapterW.toFixed(1)} W`;
    if (rSy) rSy.textContent = `${systemW.toFixed(1)} W`;
    if (rBa) {
      if (Math.abs(powerEval.batWatts) <= 0.2) rBa.textContent = '0.0 W';
      else rBa.textContent = `${powerEval.batWatts > 0 ? '+' : ''}${powerEval.batWatts.toFixed(1)} W`;
    }
    if (rSo) rSo.textContent = `${wl.socW.toFixed(1)} W`;
    if (rDp) rDp.textContent = `${wl.dispW.toFixed(1)} W`;
    if (rPk) rPk.textContent = `12.62 V · ${state.batTemp.toFixed(1)}°C`;

    /* Simulator Dashboard updates */
    const simSideCpu = $('#simSideCpu');
    const simSideWatts = $('#simSideWatts');
    const simSideWd = $('#simSideWatchdog');
    if (simSideCpu) simSideCpu.textContent = `${state.cpuTemp.toFixed(1)}°C`;
    if (simSideWatts) simSideWatts.textContent = `${systemW.toFixed(1)} W`;
    if (simSideWd) {
      simSideWd.textContent = state.watchdogTripped
        ? tDynamic('Tripped → Auto', '已觸發保護 → Auto')
        : tDynamic('Armed (95°C)', '待命保護中 (95°C)');
    }

    const simTargetSum = $('#simTargetSummary');
    if (simTargetSum) {
      simTargetSum.textContent = `${presetDisplayName(state.preset)} · ${state.fanPct}%`;
    }

    const simLRpm = $('#simLeftRpm');
    const simRRpm = $('#simRightRpm');
    const simLTg = $('#simLeftTarget');
    const simRTg = $('#simRightTarget');
    const simLBar = $('#simLeftBar');
    const simRBar = $('#simRightBar');
    if (simLRpm) simLRpm.textContent = `${state.leftRpm.toLocaleString()} RPM`;
    if (simRRpm) simRRpm.textContent = `${state.rightRpm.toLocaleString()} RPM`;
    if (simLTg) simLTg.textContent = `F0Tg: ${targetLeft.toLocaleString()} · Max 6,100`;
    if (simRTg) simRTg.textContent = `F1Tg: ${targetRight.toLocaleString()} · Max 6,200`;
    if (simLBar) simLBar.style.width = `${state.fanPct}%`;
    if (simRBar) simRBar.style.width = `${state.fanPct}%`;

    const spinDur = `${clamp(2.4 - (state.fanPct / 100) * 2.05, 0.28, 2.4).toFixed(2)}s`;
    ['#rotorLeft', '#rotorRight'].forEach((sel) => {
      const rotor = $(sel);
      if (!rotor) return;
      rotor.style.setProperty('--spin-dur', spinDur);
      rotor.classList.toggle('is-paused', reduceMotionQuery.matches || state.fanPct <= 0);
    });

    /* Power KPIs */
    const kAd = $('#kpiAdapter');
    const kSy = $('#kpiSystem');
    const kSo = $('#kpiSoc');
    const kBa = $('#kpiBattery');
    const kBaSub = $('#kpiBatterySub');
    if (kAd) kAd.textContent = `${powerEval.adapterW.toFixed(1)} W`;
    if (kSy) kSy.textContent = `${systemW.toFixed(1)} W`;
    if (kSo) kSo.textContent = `${wl.socW.toFixed(1)} W`;
    if (kBa) {
      if (Math.abs(powerEval.batWatts) <= 0.2) kBa.textContent = '0.0 W';
      else kBa.textContent = `${powerEval.batWatts > 0 ? '+' : ''}${powerEval.batWatts.toFixed(1)} W`;
    }
    if (kBaSub) kBaSub.textContent = powerEval.smcCode;

    renderCurveSvg();
    renderSankey(wl, systemW, powerEval);
    renderQuadGraphs(wl, systemW, powerEval);
    renderSensors(wl, systemW, powerEval);
  }

  const QUAD_RANGES = ['15 m', '1 h', '6 h', '24 h'];
  let quadRangeIdx = 0;
  $('#quadRangeBtn')?.addEventListener('click', () => {
    quadRangeIdx = (quadRangeIdx + 1) % QUAD_RANGES.length;
    const btn = $('#quadRangeBtn');
    if (btn) btn.textContent = QUAD_RANGES[quadRangeIdx];
    syncUI();
  });

  function renderQuadGraphs(wl, systemW, pe) {
    const svgLevel = $('#quadSvgLevel');
    const svgTemp = $('#quadSvgTemp');
    const svgPower = $('#quadSvgPower');
    const svgCap = $('#quadSvgCap');
    if (!svgLevel || !svgTemp || !svgPower || !svgCap) return;

    const evalState = pe || evaluatePowerState(wl, systemW);
    const livePct = clamp(state.batteryPct, 10, 100);
    const liveTemp = clamp(state.batTemp, 27.5, 43.0);
    const avgWatts = Math.max(4.5, systemW * 0.92);
    const liveMaxCap = 94;

    const batValEl = $('#quadBatLevelVal');
    if (batValEl) batValEl.textContent = `${livePct} %`;

    const ttfEl = $('#quadTimeToFullVal');
    if (ttfEl) {
      if (evalState.batWatts < -0.2) {
        ttfEl.textContent = tDynamic('On Battery', '電池供電');
      } else if (livePct >= 100) {
        ttfEl.textContent = tDynamic('Full', '已充飽');
      } else {
        const chgW = Math.max(4.0, evalState.batWatts || 12.0);
        const missingWh = Math.max(1.0, 72.0 * Math.max(0.01, (100 - livePct) / 100));
        const fullMins = Math.max(5, Math.round((missingWh / chgW) * 60));
        const fh = Math.floor(fullMins / 60);
        const fm = fullMins % 60;
        ttfEl.textContent = fh > 0 ? `${fh}h ${fm}m` : `${fm}m`;
      }
    }

    const tempValEl = $('#quadBatTempVal');
    if (tempValEl) tempValEl.textContent = `${liveTemp.toFixed(1)}°C`;

    const pwrValEl = $('#quadPowerAvgVal');
    if (pwrValEl) pwrValEl.textContent = `${avgWatts.toFixed(2)} W`;

    const remMins = Math.max(15, Math.round(((72.0 * (livePct / 100)) / Math.max(3.0, avgWatts)) * 60));
    const rh = Math.floor(remMins / 60);
    const rm = remMins % 60;
    const remEl = $('#quadTimeRemVal');
    if (remEl) remEl.textContent = rh > 0 ? `${rh}h ${rm}m` : `${rm}m`;

    const capValEl = $('#quadMaxCapVal');
    if (capValEl) capValEl.textContent = `${liveMaxCap} %`;

    const N = 64;
    const levelPts = [];
    const tempPts = [];
    const powerPts = [];
    const capPts = [];

    const powerKnots = [
      [0.0, 0.34], [0.03, 0.56], [0.09, 0.62], [0.17, 1.24], [0.24, 0.82],
      [0.32, 1.13], [0.39, 0.85], [0.47, 0.71], [0.55, 0.74], [0.63, 0.86],
      [0.70, 1.16], [0.78, 1.38], [0.85, 1.19], [0.93, 1.42], [1.0, 1.0]
    ];
    function interpKnot(t) {
      for (let i = 0; i < powerKnots.length - 1; i++) {
        const [t0, v0] = powerKnots[i];
        const [t1, v1] = powerKnots[i + 1];
        if (t >= t0 && t <= t1) {
          return v0 + ((t - t0) / Math.max(0.0001, t1 - t0)) * (v1 - v0);
        }
      }
      return 1.0;
    }

    const baseHold = 84;
    for (let i = 0; i < N; i++) {
      const t = i / (N - 1);
      // 1. Level
      let lvl = baseHold;
      if (t >= 0.03 && t < 0.07) lvl = baseHold - 16 * Math.sin(((t - 0.03) / 0.04) * Math.PI * 0.5);
      else if (t >= 0.07 && t < 0.10) lvl = (baseHold - 16) + 16 * ((t - 0.07) / 0.03);
      else if (t >= 0.54 && t < 0.57) lvl = baseHold - 7 * ((t - 0.54) / 0.03);
      else if (t >= 0.57 && t < 0.69) lvl = baseHold - 7;
      else if (t >= 0.69 && t < 0.71) lvl = (baseHold - 7) + 7 * ((t - 0.69) / 0.02);
      else if (t >= 0.88) lvl = baseHold + (livePct - baseHold) * ((t - 0.88) / 0.12);
      levelPts.push(i === N - 1 ? livePct : clamp(lvl, 10, 100));

      // 2. Temp
      const floorT = liveTemp - 4.4;
      let env = 0.04;
      if (t >= 0.02 && t < 0.33) {
        const p1 = t < 0.05 ? ((t - 0.02) / 0.03) * 0.95 : 0.95 * Math.exp(-Math.max(0, t - 0.05) * 18);
        const s1 = t >= 0.09 && t < 0.28 ? 0.36 * Math.exp(-Math.max(0, t - 0.11) * 19) : 0;
        env = Math.max(env, p1 + s1);
      }
      if (t >= 0.34 && t < 0.44) env = Math.max(env, 0.22 * Math.exp(-Math.max(0, t - 0.35) * 32));
      if (t >= 0.64 && t < 0.87) {
        const p2 = t < 0.67 ? ((t - 0.64) / 0.03) * 0.82 : 0.82 * Math.exp(-Math.max(0, t - 0.67) * 22);
        const s2 = t >= 0.72 && t < 0.85 ? 0.34 * Math.exp(-Math.max(0, t - 0.74) * 24) : 0;
        env = Math.max(env, p2 + s2);
      }
      if (t >= 0.87) {
        const u = (t - 0.87) / 0.13;
        env = Math.max(env, Math.min(1, 0.1 + 0.82 * Math.pow(u, 0.65) + Math.sin(u * Math.PI * 7) * 0.065));
      }
      tempPts.push(i === N - 1 ? liveTemp : floorT + 4.4 * env);

      // 3. Power
      powerPts.push(i === N - 1 ? systemW : avgWatts * interpKnot(t));

      // 4. Max Cap
      const rip = Math.sin(i * 1.9) * 0.48 + Math.cos(i * 3.1) * 0.34 + Math.sin(t * Math.PI * 2.4 + 0.4) * 0.55;
      const d1 = Math.abs(t - 0.79) < 0.045 ? -2.45 * Math.pow(1 - Math.abs(t - 0.79) / 0.045, 1.6) : 0;
      const d2 = Math.abs(t - 0.26) < 0.03 ? -1.15 * (1 - Math.abs(t - 0.26) / 0.03) : 0;
      capPts.push(i === N - 1 ? liveMaxCap : liveMaxCap + rip + d1 + d2);
    }

    function buildPath(vals, minV, maxV, leftX, rightX, topY, botY) {
      const span = Math.max(0.0001, maxV - minV);
      const w = rightX - leftX;
      const h = botY - topY;
      return vals.map((v, idx) => {
        const x = leftX + (idx / (vals.length - 1)) * w;
        const r = clamp((v - minV) / span, 0, 1);
        const y = botY - r * h;
        return `${idx === 0 ? 'M' : 'L'}${x.toFixed(1)},${y.toFixed(1)}`;
      }).join(' ');
    }

    const now = new Date();
    const spanMins = [15, 60, 360, 1440][quadRangeIdx] || 15;
    const fmtClock = (minsAgo) => {
      const d = new Date(now.getTime() - minsAgo * 60000);
      return `${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}`;
    };
    const tStart = fmtClock(spanMins);
    const tMid = fmtClock(spanMins / 2);
    const tEnd = fmtClock(0);

    // 1. Level SVG
    const lvlLine = buildPath(levelPts, 0, 100, 48, 354, 24, 142);
    const lvlArea = `${lvlLine} L354,142 L48,142 Z`;
    const lastLvlY = (142 - (livePct / 100) * (142 - 24)).toFixed(1);
    svgLevel.innerHTML = `
      <defs>
        <linearGradient id="qgGreen" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0%" stop-color="#6bd980" stop-opacity="0.38"/>
          <stop offset="100%" stop-color="#6bd980" stop-opacity="0.04"/>
        </linearGradient>
      </defs>
      <line x1="48" y1="24" x2="360" y2="24" stroke="rgba(255,255,255,0.09)" stroke-width="1"/>
      <line x1="48" y1="83" x2="360" y2="83" stroke="rgba(255,255,255,0.09)" stroke-width="1"/>
      <line x1="48" y1="142" x2="360" y2="142" stroke="rgba(255,255,255,0.09)" stroke-width="1"/>
      <line x1="201" y1="142" x2="201" y2="150" stroke="rgba(255,255,255,0.12)" stroke-width="1"/>
      <text x="40" y="28" text-anchor="end" fill="#9fb0c8" font-family="JetBrains Mono, monospace" font-size="11">100 %</text>
      <text x="40" y="87" text-anchor="end" fill="#9fb0c8" font-family="JetBrains Mono, monospace" font-size="11">50 %</text>
      <text x="40" y="146" text-anchor="end" fill="#9fb0c8" font-family="JetBrains Mono, monospace" font-size="11">0 %</text>
      <path d="${lvlArea}" fill="url(#qgGreen)"/>
      <path d="${lvlLine}" fill="none" stroke="#6bd980" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/>
      <circle cx="354" cy="${lastLvlY}" r="7.5" fill="rgba(107,217,128,0.28)"/>
      <circle cx="354" cy="${lastLvlY}" r="4.8" fill="#6bd980"/>
      <text x="334" y="42" text-anchor="end" fill="#f0f6ff" font-family="JetBrains Mono, monospace" font-size="17" font-weight="700">${livePct} %</text>
      <text x="334" y="57" text-anchor="end" fill="#cbd8ec" font-family="JetBrains Mono, monospace" font-size="11.5" font-weight="700">${tEnd}</text>
      <text x="48" y="164" fill="#9fb0c8" font-family="JetBrains Mono, monospace" font-size="11">${tStart}</text>
      <text x="201" y="164" text-anchor="middle" fill="#9fb0c8" font-family="JetBrains Mono, monospace" font-size="11">${tMid}</text>
      <text x="352" y="164" text-anchor="end" fill="#9fb0c8" font-family="JetBrains Mono, monospace" font-size="11">${tEnd}</text>
    `;

    // 2. Temp SVG
    const minT = Math.min(...tempPts) - 0.6;
    const maxT = Math.max(...tempPts) + 1.0;
    const tmpLine = buildPath(tempPts, minT, maxT, 0, 360, 24, 156);
    const tmpArea = `${tmpLine} L360,176 L0,176 Z`;
    svgTemp.innerHTML = `
      <defs>
        <linearGradient id="qgBlue" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0%" stop-color="#409efa" stop-opacity="0.36"/>
          <stop offset="100%" stop-color="#409efa" stop-opacity="0.02"/>
        </linearGradient>
      </defs>
      <line x1="0" y1="24" x2="360" y2="24" stroke="rgba(255,255,255,0.09)" stroke-width="1"/>
      <line x1="0" y1="90" x2="360" y2="90" stroke="rgba(255,255,255,0.09)" stroke-width="1"/>
      <line x1="0" y1="156" x2="360" y2="156" stroke="rgba(255,255,255,0.09)" stroke-width="1"/>
      <path d="${tmpArea}" fill="url(#qgBlue)"/>
      <path d="${tmpLine}" fill="none" stroke="#409efa" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"/>
    `;

    // 3. Power SVG
    const minP = Math.min(...powerPts) * 0.72;
    const maxP = Math.max(...powerPts) * 1.15;
    const pwrLine = buildPath(powerPts, minP, maxP, 0, 360, 24, 156);
    const pwrArea = `${pwrLine} L360,176 L0,176 Z`;
    const avgRatio = clamp((avgWatts - minP) / Math.max(0.01, maxP - minP), 0.08, 0.92);
    const avgY = (156 - avgRatio * (156 - 24)).toFixed(1);
    svgPower.innerHTML = `
      <defs>
        <linearGradient id="qgPurple" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0%" stop-color="#a34ff7" stop-opacity="0.36"/>
          <stop offset="100%" stop-color="#a34ff7" stop-opacity="0.05"/>
        </linearGradient>
      </defs>
      <line x1="0" y1="24" x2="360" y2="24" stroke="rgba(255,255,255,0.09)" stroke-width="1"/>
      <line x1="0" y1="90" x2="360" y2="90" stroke="rgba(255,255,255,0.09)" stroke-width="1"/>
      <line x1="0" y1="156" x2="360" y2="156" stroke="rgba(255,255,255,0.09)" stroke-width="1"/>
      <path d="${pwrArea}" fill="url(#qgPurple)"/>
      <line x1="0" y1="${avgY}" x2="360" y2="${avgY}" stroke="#eb8533" stroke-width="1.5" stroke-dasharray="6 5"/>
      <path d="${pwrLine}" fill="none" stroke="#a34ff7" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/>
    `;

    // 4. Max Cap SVG
    const minC = Math.min(...capPts) - 0.6;
    const maxC = Math.max(...capPts) + 1.0;
    const capLine = buildPath(capPts, minC, maxC, 0, 360, 24, 156);
    const capArea = `${capLine} L360,176 L0,176 Z`;
    svgCap.innerHTML = `
      <defs>
        <linearGradient id="qgOrange" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0%" stop-color="#f7a62e" stop-opacity="0.35"/>
          <stop offset="100%" stop-color="#f7a62e" stop-opacity="0.02"/>
        </linearGradient>
      </defs>
      <line x1="0" y1="24" x2="360" y2="24" stroke="rgba(255,255,255,0.09)" stroke-width="1"/>
      <line x1="0" y1="90" x2="360" y2="90" stroke="rgba(255,255,255,0.09)" stroke-width="1"/>
      <line x1="0" y1="156" x2="360" y2="156" stroke="rgba(255,255,255,0.09)" stroke-width="1"/>
      <path d="${capArea}" fill="url(#qgOrange)"/>
      <path d="${capLine}" fill="none" stroke="#f7a62e" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/>
    `;
  }

  function stepThermalPhysics() {
    if (document.hidden) return;
    const wl = WORKLOADS[state.workload] || WORKLOADS.xcode;
    const systemW = wl.socW + wl.dispW + wl.usbW;
    const coolingEffect = (state.fanPct / 100) * 21.5;
    const equilibriumCpu = clamp(wl.heatTarget - coolingEffect * (state.workload === 'spike' ? 0.22 : 0.72), 31, 98.5);

    state.cpuTemp += (equilibriumCpu - state.cpuTemp) * 0.28;
    state.gpuTemp += (equilibriumCpu - 4.5 - state.gpuTemp) * 0.26;
    state.aneTemp += (equilibriumCpu - 8.2 - state.aneTemp) * 0.24;

    /* Battery pack thermal & state-of-charge physics */
    const powerBefore = evaluatePowerState(wl, systemW);
    const chgHeating = powerBefore.activelyCharging ? 1.8 : (powerBefore.batWatts < -0.5 ? 0.9 : -0.4);
    const fanPackCooling = (state.fanPct / 100) * 3.1;
    const targetBatTemp = clamp(29.2 + (state.cpuTemp - 42) * 0.145 + chgHeating - fanPackCooling, 28.0, 41.5);
    state.batTemp += (targetBatTemp - state.batTemp) * 0.24;

    if (powerBefore.activelyCharging) {
      state.batteryFloat = Math.min(100, state.batteryFloat + 0.35);
      state.batteryPct = Math.round(state.batteryFloat);
    } else if (powerBefore.batWatts < -0.2) {
      state.batteryFloat = Math.max(15, state.batteryFloat - 0.35);
      state.batteryPct = Math.round(state.batteryFloat);
    }

    if (state.cpuTemp >= 95.0) {
      state.watchdogTripped = true;
      state.preset = 'auto';
      state.workload = 'xcode';
      $$('#workloadGroup .workload-btn').forEach((b) => {
        b.classList.toggle('is-active', b.dataset.workload === 'xcode');
      });
      const banner = $('#popWatchdogBanner');
      if (banner) {
        banner.hidden = false;
        banner.classList.remove('animate__animated', 'animate__headShake');
        void banner.offsetWidth;
        banner.classList.add('animate__animated', 'animate__headShake');
      }
      appendLog('WATCHDOG TRIPPED at 95.1°C — MacFanHelper restored native Apple Auto SMC cooling!', 'alert');
      showToast(tDynamic('95°C Safety Watchdog tripped — restored Auto SMC', '已觸發 95°C 安全看門狗 —— 自動恢復系統溫控'));
    }

    syncUI();
  }

  window.setInterval(stepThermalPhysics, 1100);

  /* ============================================================
     8. EVENT WIRING FOR POPOVER, SIMULATOR & WORKBENCH
  ============================================================ */
  const togglePopoverRoute = (showPower) => {
    const sum = $('#popRouteSummary');
    const pwr = $('#popRoutePower');
    if (!sum || !pwr) return;
    sum.hidden = showPower;
    pwr.hidden = !showPower;
  };
  $('#popOpenPowerBtn')?.addEventListener('click', () => togglePopoverRoute(true));
  $('#popBackBtn')?.addEventListener('click', () => togglePopoverRoute(false));
  $('#heroTrioTrigger')?.addEventListener('click', () => {
    const pwr = $('#popRoutePower');
    togglePopoverRoute(Boolean(pwr?.hidden));
  });

  function selectPreset(preset) {
    state.preset = preset;
    state.watchdogTripped = false;
    if (state.autoSwitchEnabled && preset !== 'manual') {
      if (state.connectedToPower) state.pluggedPreset = preset;
      else state.batteryPreset = preset;
    }
    appendLog(`XPC MacFanHelper → set preset ${preset} (FS! / F0Tg updated)`, 'ok');
    syncUI();
  }

  $('#popPresetGrid')?.addEventListener('click', (ev) => {
    const btn = ev.target.closest('button[data-preset]');
    if (btn) selectPreset(btn.dataset.preset);
  });

  $('#simPresetBar')?.addEventListener('click', (ev) => {
    const btn = ev.target.closest('button[data-preset]');
    if (btn) selectPreset(btn.dataset.preset);
  });

  $('#popManualRange')?.addEventListener('input', (ev) => {
    const rawPct = Number(ev.target.value);
    const dampedPct = resolveDampedSliderPct(rawPct, state.manualPct);
    state.manualPct = dampedPct;
    state.preset = 'manual';
    if (state.autoSwitchEnabled) {
      state.autoSwitchEnabled = false;
    }
    state.watchdogTripped = false;
    syncUI();
  });

  $('#popManualRange')?.addEventListener('change', () => {
    if (state.manualPct <= 0) {
      appendLog('XPC write F0Tg/F1Tg → 0 RPM (Fan completely OFF / 2,000 RPM detent crossed)', 'alert');
      showToast(tDynamic('Fans set to 0 RPM (Completely Off)', '風扇已設為 0 RPM（完全關閉）'));
    } else {
      appendLog(`XPC write F0Tg/F1Tg manual override → ${state.manualPct}% duty`, '');
    }
  });

  function applyAutoPowerSwitchIfNeeded() {
    if (!state.autoSwitchEnabled) return;
    const targetPreset = state.connectedToPower ? state.pluggedPreset : state.batteryPreset;
    if (state.preset !== targetPreset) {
      state.preset = targetPreset;
      state.watchdogTripped = false;
      appendLog(
        `PowerSourceAutomation: ${state.connectedToPower ? 'AC Plugged In' : 'On Battery'} → auto-switched to ${presetDisplayName(targetPreset)}`,
        'ok'
      );
      showToast(
        tDynamic(
          `${state.connectedToPower ? 'AC Plugged In' : 'On Battery'} → ${presetDisplayName(targetPreset)}`,
          `${state.connectedToPower ? '偵測到插上電源' : '切換至電池供電'} → 自動切換為 ${presetDisplayName(targetPreset)}`
        )
      );
    }
  }

  $('#popAutoSwitchToggle')?.addEventListener('click', () => {
    state.autoSwitchEnabled = !state.autoSwitchEnabled;
    if (state.autoSwitchEnabled) {
      applyAutoPowerSwitchIfNeeded();
    } else {
      appendLog('PowerSourceAutomation disabled', '');
    }
    syncUI();
  });

  $('#popAcSourceBtn')?.addEventListener('click', () => {
    state.connectedToPower = !state.connectedToPower;
    if (!state.autoSwitchEnabled) {
      state.autoSwitchEnabled = true;
    }
    applyAutoPowerSwitchIfNeeded();
    syncUI();
  });

  $('#simAcPlugBtn')?.addEventListener('click', () => {
    state.connectedToPower = !state.connectedToPower;
    appendLog(
      state.connectedToPower
        ? 'IOPowerSources → AC Adapter connected (PDTR active)'
        : 'IOPowerSources → Running on internal battery pack',
      'ok'
    );
    applyAutoPowerSwitchIfNeeded();
    syncUI();
  });

  /* Supported Mac Hardware Matrix Family Filter */
  $('#macCompatFilter')?.addEventListener('click', (ev) => {
    const btn = ev.target.closest('button[data-family]');
    if (!btn) return;
    const family = btn.dataset.family;
    $$('#macCompatFilter .mac-filter-btn').forEach((b) => {
      b.classList.toggle('is-active', b === btn);
    });
    $$('#macCompatGrid .mac-compat-card').forEach((card) => {
      card.hidden = family !== 'all' && card.dataset.family !== family;
    });
  });

  $('#popPluggedPresetSelect')?.addEventListener('change', (ev) => {
    state.pluggedPreset = ev.target.value;
    state.autoSwitchEnabled = true;
    applyAutoPowerSwitchIfNeeded();
    syncUI();
  });

  $('#popBatteryPresetSelect')?.addEventListener('change', (ev) => {
    state.batteryPreset = ev.target.value;
    state.autoSwitchEnabled = true;
    applyAutoPowerSwitchIfNeeded();
    syncUI();
  });

  $('#workloadGroup')?.addEventListener('click', (ev) => {
    const btn = ev.target.closest('button[data-workload]');
    if (!btn) return;
    state.workload = btn.dataset.workload;
    if (state.workload !== 'spike') state.watchdogTripped = false;
    $$('#workloadGroup .workload-btn').forEach((b) => {
      b.classList.toggle('is-active', b === btn);
    });
    appendLog(`Workload changed → ${btn.textContent.trim()}`, state.workload === 'spike' ? 'alert' : '');
    if (state.workload === 'spike') {
      state.cpuTemp = 93.2;
    }
    syncUI();
  });

  /* Simulator Sidebar Tabs */
  $$('.sim-nav-btn').forEach((btn) => {
    btn.addEventListener('click', () => {
      const tab = btn.dataset.tab;
      $$('.sim-nav-btn').forEach((b) => b.classList.toggle('is-active', b === btn));
      ['cooling', 'power', 'sensors', 'menubar'].forEach((id) => {
        const pane = $(`#pane-${id}`);
        if (pane) pane.hidden = id !== tab;
      });
    });
  });

  /* Sensor Filters & Search */
  $('#sensorFilterGroup')?.addEventListener('click', (ev) => {
    const btn = ev.target.closest('button[data-cat]');
    if (!btn) return;
    state.sensorCat = btn.dataset.cat;
    $$('#sensorFilterGroup .sensor-filter-btn').forEach((b) => b.classList.toggle('is-active', b === btn));
    syncUI();
  });

  $('#sensorSearchInput')?.addEventListener('input', (ev) => {
    state.sensorQuery = ev.target.value;
    syncUI();
  });

  /* Trio Studio Customizer */
  $$('[data-trio-group]').forEach((group) => {
    group.addEventListener('click', (ev) => {
      const btn = ev.target.closest('button[data-val]');
      if (!btn) return;
      const key = group.dataset.trioGroup;
      state.trio[key] = btn.dataset.val;
      $$('button', group).forEach((b) => b.classList.toggle('is-active', b === btn));
      appendLog(`TrioMenuBarIconRenderer.${key} = .${btn.dataset.val}`, 'ok');
      syncUI();
    });
  });

  /* Reset Simulator */
  $('#simResetBtn')?.addEventListener('click', () => {
    state.workload = 'xcode';
    state.preset = 'balanced';
    state.manualPct = 46;
    state.sensorBinding = 'cpu';
    state.points = DEFAULT_POINTS.map((p) => ({ ...p }));
    state.cpuTemp = 54.2;
    state.gpuTemp = 49.4;
    state.aneTemp = 44.8;
    state.batTemp = 31.8;
    state.batteryFloat = 84.0;
    state.batteryPct = 84;
    state.connectedToPower = true;
    state.watchdogTripped = false;
    state.trio = { topStyle: 'smart', centerSlot: 'fanGlyph', bottomStyle: 'dots' };
    $$('#workloadGroup .workload-btn').forEach((b) => b.classList.toggle('is-active', b.dataset.workload === 'xcode'));
    $$('[data-trio-group]').forEach((g) => {
      const k = g.dataset.trioGroup;
      $$('button', g).forEach((b) => b.classList.toggle('is-active', b.dataset.val === state.trio[k]));
    });
    if (simLogList) simLogList.innerHTML = '';
    appendLog('SMCService connected · FNum = 2 · 64 IOHID channels cached', 'ok');
    appendLog('Simulator reset to Balanced preset (54.2°C) · AppleSMC power rails active', '');
    showToast(tDynamic('Simulation reset', '已重設模擬狀態'));
    syncUI();
  });

  /* Capabilities Workbench 95C Trip Demo */
  $('#wbTestTripBtn')?.addEventListener('click', () => {
    const fill = $('#wbWatchdogFill');
    const txt = $('#wbWatchdogText');
    if (!fill || !txt) return;
    fill.style.width = '98%';
    txt.textContent = tDynamic('95.4°C — Watchdog Tripped → Auto SMC!', '95.4°C — 看門狗觸發 → 已恢復 Auto 原生散熱！');
    window.setTimeout(() => {
      fill.style.width = '56%';
      txt.textContent = tDynamic('64.0°C · Cooled safely under Apple Auto', '64.0°C · Apple Auto 原生溫控已安全降溫');
    }, 1900);
  });

  /* Language Switching */
  function applyLanguage(lang) {
    currentLang = lang === 'zh-Hant' ? 'zh-Hant' : 'en';
    document.documentElement.lang = currentLang;
    try { localStorage.setItem('coolmac-lang', currentLang); } catch (_) {}

    $$('.lang-btn').forEach((btn) => {
      btn.classList.toggle('is-active', btn.dataset.lang === currentLang);
    });

    $$('[data-i18n]').forEach((el) => {
      const k = el.dataset.i18n;
      if (currentLang === 'en') {
        if (defaultStrings[k] !== undefined) el.innerHTML = defaultStrings[k];
      } else if (DICT['zh-Hant'][k] !== undefined) {
        el.innerHTML = DICT['zh-Hant'][k];
      }
    });

    $$('[data-i18n-placeholder]').forEach((el) => {
      const k = el.dataset.i18nPlaceholder;
      if (currentLang === 'en') {
        if (defaultStrings[k] !== undefined) el.setAttribute('placeholder', defaultStrings[k]);
      } else if (DICT['zh-Hant'][k] !== undefined) {
        el.setAttribute('placeholder', DICT['zh-Hant'][k]);
      }
    });

    syncUI();
  }

  $$('.lang-btn').forEach((btn) => {
    btn.addEventListener('click', () => applyLanguage(btn.dataset.lang));
  });

  window.addEventListener('resize', () => {
    const wl = WORKLOADS[state.workload] || WORKLOADS.xcode;
    const systemW = wl.socW + wl.dispW + wl.usbW;
    renderSankey(wl, systemW, evaluatePowerState(wl, systemW));
  }, { passive: true });

  /* ==========================================================================
     TRACKPAD EDGES INTERACTIVE SHOWCASE
     ========================================================================== */
  (() => {
    const tpHud = $('#tpHud');
    const tpHudIcon = $('#tpHudIcon');
    const tpHudLabel = $('#tpHudLabel');
    const tpHudBars = $('#tpHudBars');
    const tpHudSub = $('#tpHudSub');
    if (!tpHud) return;

    const reducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    const HUD_ICONS = {
      volume: '<svg viewBox="0 0 24 24" width="34" height="34" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><polygon points="11 5 6 9 2 9 2 15 6 15 11 19 11 5"/><path d="M15.54 8.46a5 5 0 0 1 0 7.07"/><path d="M19.07 4.93a10 10 0 0 1 0 14.14"/></svg>',
      brightness: '<svg viewBox="0 0 24 24" width="34" height="34" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="4"/><path d="M12 2v2m0 16v2M4.93 4.93l1.41 1.41m11.32 11.32 1.41 1.41M2 12h2m16 0h2M4.93 19.07l1.41-1.41m11.32-11.32 1.41-1.41"/></svg>',
      kbd: '<svg viewBox="0 0 24 24" width="34" height="34" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="2" y="6" width="20" height="12" rx="2"/><path d="M6 10h.01M10 10h.01M14 10h.01M18 10h.01M8 14h8"/></svg>',
      media: '<svg viewBox="0 0 24 24" width="34" height="34" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><polygon points="5 4 15 12 5 20 5 4"/><line x1="19" y1="5" x2="19" y2="19"/></svg>'
    };

    const tpLevels = { volume: 10, brightness: 12, kbd: 8 };
    let activeZone = null;
    let lastPos = 0;
    let didDrag = false;
    let tpShowcaseDir = 'up';
    let tpInvertDrag = false;

    function renderHudBars(level) {
      if (!tpHudBars) return;
      tpHudBars.innerHTML = '';
      if (level === null) return;
      for (let i = 0; i < 16; i++) {
        const seg = document.createElement('span');
        seg.className = 'hud-seg' + (i < level ? ' is-on' : '');
        tpHudBars.appendChild(seg);
      }
    }
    renderHudBars(tpLevels.volume);

    function pulseHud() {
      if (reducedMotion) return;
      tpHud.classList.remove('animate__animated', 'animate__pulse', 'animate__faster');
      void tpHud.offsetWidth;
      tpHud.classList.add('animate__animated', 'animate__pulse', 'animate__faster');
    }

    function showHud(iconKey, labelEn, labelZh, level, subText) {
      if (tpHudIcon) tpHudIcon.innerHTML = HUD_ICONS[iconKey] || HUD_ICONS.volume;
      if (tpHudLabel) tpHudLabel.textContent = currentLang === 'zh-Hant' ? labelZh : labelEn;
      renderHudBars(level);
      if (tpHudSub) tpHudSub.textContent = subText;
      pulseHud();
    }

    function applyZoneStep(zone, step) {
      const unit = step >= 0 ? 1 : -1;
      if (zone === 'right') {
        tpLevels.volume = clamp(tpLevels.volume + unit, 0, 16);
        showHud('volume', 'Volume', '系統音量', tpLevels.volume, `Step ${tpLevels.volume}/16 · Taptic Click`);
      } else if (zone === 'left') {
        tpLevels.brightness = clamp(tpLevels.brightness + unit, 0, 16);
        showHud('brightness', 'Display Brightness', '螢幕亮度', tpLevels.brightness, `Step ${tpLevels.brightness}/16 · Taptic Click`);
      } else if (zone === 'top') {
        tpLevels.kbd = clamp(tpLevels.kbd + unit, 0, 16);
        showHud('kbd', 'Keyboard Backlight', '鍵盤背光', tpLevels.kbd, `Step ${tpLevels.kbd}/16 · Taptic Click`);
      } else if (zone === 'bottom') {
        showHud('media', unit > 0 ? 'Next Track' : 'Previous Track', unit > 0 ? '下一首曲目' : '上一首曲目', null, 'Bottom Edge Media Strip');
      }
    }

    function handleZoneMove(zone, clientX, clientY) {
      const isVertical = zone === 'left' || zone === 'right';
      const pos = isVertical ? clientY : clientX;
      const delta = lastPos - pos;
      if (Math.abs(delta) < 18) return false;
      lastPos = pos;

      let step = isVertical ? (delta > 0 ? 1 : -1) : (delta < 0 ? 1 : -1);
      if (tpInvertDrag) step = -step;
      applyZoneStep(zone, step);
      return true;
    }

    $$('[data-tp-dir]').forEach((btn) => {
      btn.addEventListener('click', () => {
        tpShowcaseDir = btn.dataset.tpDir || 'up';
        $$('[data-tp-dir]').forEach((b) => b.classList.toggle('is-active', b === btn));
      });
    });

    $$('[data-tp-invert]').forEach((btn) => {
      btn.addEventListener('click', () => {
        tpInvertDrag = btn.dataset.tpInvert === 'true';
        $$('[data-tp-invert]').forEach((b) => b.classList.toggle('is-active', b === btn));
      });
    });

    $$('.tp-zone').forEach((zoneEl) => {
      const zone = zoneEl.dataset.tpZone;
      zoneEl.addEventListener('pointerdown', (e) => {
        activeZone = zone;
        didDrag = false;
        lastPos = (zone === 'left' || zone === 'right') ? e.clientY : e.clientX;
        zoneEl.classList.add('is-active');
        zoneEl.setPointerCapture(e.pointerId);
      });
      zoneEl.addEventListener('pointermove', (e) => {
        if (activeZone !== zone) return;
        if (handleZoneMove(zone, e.clientX, e.clientY)) {
          didDrag = true;
        }
      });
      const endDrag = () => {
        activeZone = null;
        zoneEl.classList.remove('is-active');
      };
      zoneEl.addEventListener('pointerup', endDrag);
      zoneEl.addEventListener('pointercancel', endDrag);
      zoneEl.addEventListener('click', () => {
        if (didDrag) {
          didDrag = false;
          return;
        }
        let step = (tpShowcaseDir === 'up' || tpShowcaseDir === 'right') ? 1 : -1;
        if (tpInvertDrag) step = -step;
        applyZoneStep(zone, step);
      });
    });
  })();

  /* Music Player Showcase Mode Switcher */
  (() => {
    const card = document.getElementById('mpGlassCard');
    if (!card) return;
    const buttons = document.querySelectorAll('.mp-mode-btn[data-mp-mode]');
    buttons.forEach((btn) => {
      btn.addEventListener('click', () => {
        const mode = btn.getAttribute('data-mp-mode') || 'expanded';
        card.setAttribute('data-mode', mode);
        buttons.forEach((b) => {
          const active = b === btn;
          b.classList.toggle('is-active', active);
          b.setAttribute('aria-selected', active ? 'true' : 'false');
        });
      });
    });
  })();

  /* Boot */
  appendLog('SMCService initialized · IOConnectCallStructMethod selector 2 ready', 'ok');
  appendLog('Monitoring 64 silicon thermal & AppleSMC power channels (0.04 W idle)', '');
  applyLanguage(currentLang);
})();
