/* Earprint Bilingual Dictionary & Controller (English <-> Simplified Chinese) */

const STORAGE_KEY = 'earprint.lang';

export const MESSAGES = {
  en: {
    'meta.title': 'Earprint v1.1 — 3D Headphone Cards, Wrapped & Custom Foils',
    'meta.description': 'Earprint v1.1 gives supported AirPods & Beats interactive 3D cards with six Series 4 tiers, Retire to Vault, four custom foils, 2026 Wrapped reels, archive exports, and Dynamic Island sessions — 100% free and 0 bytes sent.',
    'nav.cards': '3D Cards',
    'nav.rings': 'Rings Lab',
    'nav.dossier': 'Dossier',
    'nav.widgets': 'Widgets',
    'nav.pro': 'Wrapped & Studio',
    'nav.support': 'Support',
    'nav.privacy': 'Privacy',
    'nav.cta': 'App Store',
    'controls.langToggle': '中文',
    'controls.langAria': '中文 · Switch language to Simplified Chinese',
    'controls.themeLight': 'Ceramic',
    'controls.themeDark': 'Obsidian',
    'controls.themeLightAria': 'Ceramic · Switch to Light Museum appearance',
    'controls.themeDarkAria': 'Obsidian · Switch to Dark Studio appearance',

    'hero.eyebrow': '01 / EARPRINT v1.1 · READ-ONLY HEALTHKIT',
    'hero.title': 'Your listening history, cast in 3D.',
    'hero.lead': 'Supported AirPods and Beats mint interactive 3D collectible cards across six Series 4 tiers, while all headphones logged in Apple Health populate 28-day Earprint Rings and multi-year exports. Relive 2026 in Wrapped and follow Live Listening Sessions on Dynamic Island — processed on your iPhone.',
    'hero.ctaPrimary': 'Download on App Store · Free',
    'hero.ctaSecondary': 'View Source on GitHub',
    'hero.spec1Val': '6 SERIES 4 TIERS',
    'hero.spec1Lbl': 'Plus 4 custom foil finishes',
    'hero.spec2Val': '2026 WRAPPED',
    'hero.spec2Lbl': '3D reel and summary export',
    'hero.spec3Val': '0 BYTES SENT',
    'hero.spec3Lbl': 'On-device processing · No tracking',
    'hero.deviceLabel': 'Headphone pair',
    'hero.cardLabel': 'Interactive 3D Earprint collectible card',
    'hero.foilLabel': 'Custom Foil Finish',
    'hero.foil.none': 'Default Tier',
    'hero.foil.goldBullion': 'Gold Bullion',
    'hero.foil.obsidianPrism': 'Obsidian Prism',
    'hero.foil.sakuraPearl': 'Sakura Pearl',
    'hero.foil.rawTitanium': 'Raw Titanium',
    'hero.engravingLabel': 'Custom Slab Engraving',
    'hero.customTitle': 'Engraved Title',
    'hero.customTitlePlaceholder': 'Late Night Studio',
    'hero.customSerial': 'Custom Serial',
    'hero.customSerialPlaceholder': 'EDITION 01',

    'hero.flipFront': 'Inspect Rear Provenance',
    'hero.flipBack': 'Return to Front Slab',
    'hero.hoursLabel': 'Lifetime Listening Hours',
    'hero.tierQuickLabel': 'Jump to Collector Tier',
    'hero.dragHint': 'Drag or tilt card to inspect specular grain',

    'showcase.eyebrow': '02 / REALITYKIT MOTION & METALLURGY',
    'showcase.title': 'Sculpted in RealityKit. Tempered by hours.',
    'showcase.lead': 'Supported AirPods and Beats pairs render in real-time 3D above a sculpted collector plate — drag with momentum, pinch to zoom, long-press to twirl, and level across 6 Series 4 foil finishes.',
    'showcase.video1Title': 'DARK STUDIO · AIRPODS PRO 2',
    'showcase.video2Title': 'MUSEUM LIGHT · AIRPODS MAX',
    'showcase.pauseVideos': 'Pause 3D Loops',
    'showcase.playVideos': 'Play 3D Loops',
    'showcase.binderHeading': 'Collector Binder · 6 Rarity Thresholds',

    'rings.eyebrow': '03 / ACOUSTIC CHRONOMETER · WHO / ITU H.870',
    'rings.title': '28 days × 24 hours, plotted by loudness.',
    'rings.lead': 'Concentric rings map the past four weeks by local hour, energy-averaged loudness (Leq in dB(A)), listening persona, and your weekly safe-listening budget.',
    'rings.deviceFilterLabel': 'Filter Listening History',
    'rings.personaFilterLabel': 'Explore Listening Personas',
    'rings.deviceAll': 'All Pairs',
    'rings.personaNight': 'Night Owl',
    'rings.personaCommute': 'Commute',
    'rings.personaEarly': 'Early Bird',
    'rings.personaAllDay': 'All-Day',
    'rings.readoutIdle': 'Hover, tap, or arrow across the dial to inspect any hour sector.',
    'rings.scaleQuiet': '<60 dB(A) Glacier Mint',
    'rings.scaleMod': '70 dB(A) Champagne Gold',
    'rings.scaleLoud': '82+ dB(A) Rose Crimson',
    'rings.whoHeading': 'WHO / ITU H.870 Weekly Sound Budget',
    'rings.whoFormula': 'Reference ceiling: 80 dB(A) for 40 hours/week, halving every +3 dB.',
    'rings.whoDbLabel': 'Weekly Average Loudness (Leq)',
    'rings.whoHoursLabel': 'Weekly Listening Duration',
    'rings.whoPctLbl': 'Budget Used',
    'rings.whoAllowLbl': 'Safe Weekly Ceiling',
    'rings.whoExposedLbl': 'Exposed Time',
    'rings.whoRemainLbl': 'Remaining Budget',
    'rings.posterHeading': '3:4 & 9:16 Share Poster Preview',

    'dossier.eyebrow': '04 / PSA-STYLE DEVICE DOSSIER · EAR GRADE',
    'dossier.title': 'Every collectible, acoustically graded.',
    'dossier.lead': 'Behind every collectible sits a transparent Ear Grade (1.0–10.0), 30-day loudness trend, 24-hour Day Clock, monthly ledger, milestones, and guilloché provenance certificate.',
    'dossier.simHeading': 'Simulate Ear Grade Formula',
    'dossier.simLead': 'Live mirror of DeviceDossier.swift: starts at 10.0 and deducts four transparent acoustic penalties.',
    'dossier.dbLabel': '30-Day Avg Loudness',
    'dossier.doseLabel': 'Weekly WHO Dose',
    'dossier.loudLabel': 'Sessions ≥ 80 dB(A)',
    'dossier.nightLabel': 'Late-Night Share (00–05h)',
    'dossier.slabFlipFront': 'Inspect Guilloché Certificate',
    'dossier.slabFlipBack': 'Show Grading Front',
    'dossier.galleryTitle': 'App Exhibition · Dark Studio & Museum Light',
    'dossier.tabDark': 'Dark Studio',
    'dossier.tabLight': 'Museum Light',

    'widgets.eyebrow': '05 / WIDGETKIT · DYNAMIC ISLAND · 41 ICONS',
    'widgets.title': 'Ambient across Home & Lock Screen.',
    'widgets.lead': 'Interactive Today card cycler, 3-slot Card Shelf deep links, Large 28-day Earprint Ring widget, Lock Screen WHO gauges, Live Activity ear-break timer, and 41 custom App Icons.',
    'widgets.studioEyebrow': 'App Icon Studio · 1 Emblem + 10 Finishes × 4 Surfaces = 41 Icons',
    'widgets.studioTitle': 'Pair your Home Screen with your hardware.',
    'widgets.bgLabel': 'Surface Backing',
    'widgets.finishLabel': 'AirPods Max Finish (USB-C & Lightning)',
    'widgets.defaultEmblemBtn': 'Earprint Studio Emblem (Default)',
    'v11.eyebrow': '06 / EARPRINT v1.1 · WRAPPED, VAULT & CUSTOM STUDIO',
    'v11.title': 'Your year in headphones.',
    'v11.price': '100% Free · No Subscriptions or Paywalls',
    'v11.access': 'Every v1.1 studio feature, Vault archive, 3D video export, custom foil, and summary tool is included free.',
    'v11.wrappedTitle': '2026 Earprint Wrapped & 3D Video Reel',
    'v11.wrappedBody': 'Explore an interactive year in review. With under 5 hours of listening or fewer than 3 active days, First Card gives you a shorter recap. Export a spinning 3D slab offline as a 1080×1920 MP4 at 30 fps or a 540×960 GIF at 15 fps.',
    'v11.foilsTitle': 'Series 4 Tiers & 4 Custom Foils',
    'v11.foilsBody': 'Collect across six Series 4 liquid-silk tiers (Brushed Mist to Prism Aurora) or apply Gold Bullion, Obsidian Prism, Sakura Pearl, or Raw Titanium finishes to cards and Dossier slabs.',
    'v11.engravingTitle': 'Slab Engraving & 2100×2800 Posters',
    'v11.engravingBody': 'Engrave a custom title (up to 24 characters) and serial tag (up to 16) per card, and export crisp 2100×2800 collector posters and Dossier carousels watermark-free.',
    'v11.vaultTitle': 'Retire to Vault & Hall of Fame',
    'v11.vaultBody': 'Archive past, sold, or unused AirPods and Beats out of your active Collection while keeping full lifetime stats, farewell notes, Hall of Fame Farewell Posters, and one-tap restore.',
    'v11.archiveTitle': 'Multi-Year CSV & JSON Summary Export',
    'v11.archiveBody': 'Export your multi-year daily totals and listening session summaries locally as RFC 4180 CSV or structured JSON.',
    'v11.sessionsTitle': 'Live Listening Session & Shortcuts',
    'v11.sessionsBody': 'View recent loudness and your rest countdown on Dynamic Island and the Lock Screen; tap to open that device card. Start or stop in Settings, or run Shortcuts to start, stop, or reset the rest timer.',

    'privacy.eyebrow': '07 / ON-DEVICE ARCHITECTURE · CC-BY 4.0',
    'privacy.title': 'Read-only HealthKit. Zero servers.',
    'privacy.lead': 'Earprint processes your listening history on your iPhone. Release builds request read-only Headphone Audio Levels (toShare: []) and follow Apple’s Data Not Collected policy.',
    'privacy.card1Kicker': 'SINGLE HK TYPE',
    'privacy.card1Title': 'Headphone Audio Levels Only',
    'privacy.card1Body': 'Reads only HKQuantityType(.headphoneAudioExposure) with toShare: []. Never accesses heart rate, sleep, mic, location, or track titles.',
    'privacy.card2Kicker': 'ENCRYPTED SANDBOX',
    'privacy.card2Title': 'Local Cache & App Group',
    'privacy.card2Body': 'Incremental HKAnchoredObjectQueryDescriptor writes aggregates to listening-aggregate.json under iOS file protection and group.com.popcornnn.earprint.',
    'privacy.card3Kicker': 'ZERO TELEMETRY',
    'privacy.card3Title': 'No Accounts, Servers, or SDKs',
    'privacy.card3Body': 'Earprint uses no analytics, crash reporting, or advertising SDKs. Posters, archives, and reels stay on your iPhone until you choose to share them.',
    'privacy.card4Kicker': 'OPEN SOURCE',
    'privacy.card4Title': 'Inspect Every Line on GitHub',
    'privacy.card4Body': 'Full SwiftUI, RealityKit, HealthKit, WidgetKit, and test suite source code is auditable publicly on GitHub.',
    'privacy.policyLink': 'Read Full Bilingual Privacy Policy →',
    'privacy.supportLink': 'Open Complete Support & FAQ →',

    'faq.heading': 'Quick Answers',
    'faq.q1': 'Why are no headphones showing up yet?',
    'faq.a1': 'Ensure Settings → Privacy & Security → Health → Earprint has Headphone Audio Levels enabled. Note iOS records samples only while audio actively plays — silent ANC does not generate Health samples.',
    'faq.q2': 'Which headphones get interactive 3D cards?',
    'faq.a2': 'Supported AirPods and Beats models identified in Apple Health mint interactive 3D collectible cards with sculpted .usdz models (including multi-zone Beats models) and retail finishes. Other Bluetooth headphones logged in Apple Health stay tracked in 28-day Earprint Rings, weekly WHO budgets, and exports (with generic 3D models previewable in Model Gallery).',
    'faq.q3': 'How do the 6 collector tiers unlock?',
    'faq.a3': 'Cards upgrade automatically across the Series 4 palette by lifetime listening hours: Brushed Mist (0h+), Arctic Ice (25h+), Glacier Teal (120h+), Deep Cobalt (400h+), Smoked Titanium (1,000h+), and Prism Aurora (2,000h+).',
    'faq.q4': 'Is Earprint affiliated with Apple or a medical device?',
    'faq.a4': 'No. Earprint is an independent app by Weizhi Wang and is not affiliated with, sponsored by, or endorsed by Apple Inc. Acoustic metrics and WHO budgets are informational only and not a medical device.',
    'faq.qPro': 'Is Earprint free?',
    'faq.aPro': 'Yes. Earprint v1.1 is 100% free with no ads, subscriptions, or paywalls — including 3D cards, Retire to Vault & Hall of Fame, four custom foils, slab engraving, 2026 Wrapped reels, multi-year exports, and Live Listening Sessions.',
    'faq.qSession': 'How does Live Listening Session work?',
    'faq.aSession': 'Start or stop a headphone listening session manually in Settings (or automatically when connected headphones match a card), and view recent loudness and the rest countdown on Dynamic Island or the Lock Screen. Tap the Live Activity to open that device card, or use Apple Shortcuts to start the session, reset the rest timer, or stop it.',

    'credits.caption': 'Bundled 3D Model Attributions (CC-BY 4.0)',
    'finale.title': 'Cast your listening history.',
    'finale.body': 'Free on iOS 18+. Strictly read-only Apple Health integration, 6 foil tiers, 28-day acoustic rings, PSA Device Dossier, and 41 custom app icons.',
    'finale.cta': 'Get Earprint on the App Store',
    'finale.meta': 'Bundle ID: com.popcornnn.earprint · Developer: Weizhi Wang · wmax43906@gmail.com',

    'footer.disclaimer1': 'Earprint is an independent app developed by Weizhi Wang and is not affiliated with, sponsored by, or endorsed by Apple Inc. Apple, Apple Health, AirPods, AirPods Pro, and AirPods Max are trademarks of Apple Inc. Beats is a trademark of Beats Electronics, LLC.',
    'footer.disclaimer2': 'Earprint visualizations, WHO / ITU H.870 weekly budget estimates, and Ear Grade scores are for personal informational and collectible purposes only and are not a medical device.',
    'footer.showcase': 'Showcase',

    'tiers.bronze.name': 'Brushed Mist',
    'tiers.bronze.finish': 'Liquid Satin',
    'tiers.silver.name': 'Arctic Ice',
    'tiers.silver.finish': 'Frosted Glass',
    'tiers.sapphire.name': 'Glacier Teal',
    'tiers.sapphire.finish': 'Aqua Enamel',
    'tiers.platinum.name': 'Deep Cobalt',
    'tiers.platinum.finish': 'Sapphire Silk',
    'tiers.obsidian.name': 'Smoked Titanium',
    'tiers.obsidian.finish': 'Forged Carbon',
    'tiers.holo.name': 'Prism Aurora',
    'tiers.holo.finish': 'Chromatic Prism',

    'back.avgDb': 'Avg Leq',
    'back.longest': 'Longest',
    'back.active': 'Active',
    'back.sessions': 'Sessions',
    'rings.sumTotal': '28-Day Total',
    'rings.sumLeq': 'Energy Avg Leq',
    'rings.sumSessions': 'Sessions',
    'poster.dark': 'Dark',
    'poster.light': 'Light',
    'icon.bgAuto': 'Auto',
    'icon.bgLight': 'Light',
    'icon.bgDark': 'Dark',
    'icon.bgHolo': 'Holo',
    'table.model': 'Model',
    'table.work': 'Source Work',
    'table.creator': 'Creator',
    'table.license': 'License',

    'sub.backHome': '← Back to Earprint Showcase',
    'sub.privacyTitle': 'Privacy Policy · 隐私政策 — Earprint',
    'sub.supportTitle': 'Support & FAQ · 使用帮助 — Earprint'
  },

  'zh-Hans': {
    'meta.title': 'Earprint v1.1 — 3D 耳机收藏卡、年度回顾与定制卡面',
    'meta.description': 'Earprint v1.1 为支持的 AirPods 与 Beats 铸造六阶 Series 4 3D 收藏卡，新增封存入柜名人堂与四款定制卡面，另附 2026 年度回顾短片、全设备声纹环、档案导出与灵动岛实时聆听，全部免费且数据全程在本机处理。',
    'nav.cards': '3D 闪卡',
    'nav.rings': '声纹环',
    'nav.dossier': '设备档案',
    'nav.widgets': '小组件',
    'nav.pro': '年度回顾与定制',
    'nav.support': '使用帮助',
    'nav.privacy': '隐私政策',
    'nav.cta': 'App Store',
    'controls.langToggle': 'EN',
    'controls.langAria': '切换为英语',
    'controls.themeLight': '陶瓷浅色',
    'controls.themeDark': '曜石深色',
    'controls.themeLightAria': '陶瓷浅色 · 切换至博物馆浅色外观',
    'controls.themeDarkAria': '曜石深色 · 切换至曜石工作室深色外观',

    'hero.eyebrow': '01 / EARPRINT v1.1 · 只读健康数据',
    'hero.title': '把你的聆听记录铸成 3D 收藏卡。',
    'hero.lead': '支持的 AirPods 与 Beats 耳机可铸造可交互的 Series 4 六阶 3D 收藏卡，其他有 Apple「健康」记录的耳机也会在 28 天声纹环与跨年档案中完整统计。用 Wrapped 重温 2026 年，并在灵动岛关注实时聆听状态——全程本机处理。',
    'hero.ctaPrimary': '在 App Store 免费下载',
    'hero.ctaSecondary': '查看 GitHub 源码',
    'hero.spec1Val': '6 阶 SERIES 4 卡面',
    'hero.spec1Lbl': '另有 4 款金属卡面',
    'hero.spec2Val': '2026 年度回顾',
    'hero.spec2Lbl': '3D 短片与跨年摘要导出',
    'hero.spec3Val': '0 字节外传',
    'hero.spec3Lbl': '本机处理 · 无追踪',
    'hero.deviceLabel': '选择耳机',
    'hero.cardLabel': '可交互的 Earprint 3D 收藏卡',
    'hero.foilLabel': '定制金属卡面',
    'hero.foil.none': '默认等级卡面',
    'hero.foil.goldBullion': '金锭拉丝',
    'hero.foil.obsidianPrism': '曜石棱镜',
    'hero.foil.sakuraPearl': '樱花珠光',
    'hero.foil.rawTitanium': '原色钛金属',
    'hero.engravingLabel': '自定义卡片刻字',
    'hero.customTitle': '刻字标题',
    'hero.customTitlePlaceholder': '深夜录音室',
    'hero.customSerial': '自定义编号',
    'hero.customSerialPlaceholder': '珍藏版 01',

    'hero.flipFront': '翻转查看背面溯源',
    'hero.flipBack': '返回卡面正面',
    'hero.hoursLabel': '模拟累计聆听时长',
    'hero.tierQuickLabel': '快速切换稀有度阶级',
    'hero.dragHint': '拖动或倾斜卡片，实时观察金属光泽与视差',

    'showcase.eyebrow': '02 / REALITYKIT 实时 3D 与六阶金属工艺',
    'showcase.title': 'RealityKit 立体塑形，随时间淬炼晋级。',
    'showcase.lead': '支持的 AirPods 与 Beats 耳机在实时 3D 收藏底板上悬浮呈现——惯性拨转、双指缩放、长按触感飞旋，并随时长跨越 6 阶 Series 4 箔面。',
    'showcase.video1Title': '曜石深色 · AIRPODS PRO 2',
    'showcase.video2Title': '陶瓷浅色 · AIRPODS MAX',
    'showcase.pauseVideos': '暂停 3D 演示循环',
    'showcase.playVideos': '播放 3D 演示循环',
    'showcase.binderHeading': '收藏图鉴册 · 6 阶解锁门槛',

    'rings.eyebrow': '03 / 28 天声学计时盘 · WHO / ITU H.870',
    'rings.title': '28 天 × 24 小时，按能量响度精准刻画。',
    'rings.lead': '同心圆环依本地时间记录最近四周每一小时的佩戴分布与能量平均响度 Leq (dB(A))，生成专属听歌画像并追踪每周安全听力预算。',
    'rings.deviceFilterLabel': '按耳机筛选',
    'rings.personaFilterLabel': '切换听歌画像预设',
    'rings.deviceAll': '全部耳机',
    'rings.personaNight': '夜猫子',
    'rings.personaCommute': '通勤声景师',
    'rings.personaEarly': '早起鸟',
    'rings.personaAllDay': '全天候听众',
    'rings.readoutIdle': '悬停、点按或使用方向键移动声纹扇区，查看精确时段与分贝值。',
    'rings.scaleQuiet': '<60 dB(A) 冰川薄荷',
    'rings.scaleMod': '70 dB(A) 香槟金',
    'rings.scaleLoud': '82+ dB(A) 玫瑰绯红',
    'rings.whoHeading': 'WHO / ITU H.870 每周听力安全预算',
    'rings.whoFormula': '参考基准：80 dB(A) 下每周 40 小时为 100%，每升高 3 dB 允许时长减半。',
    'rings.whoDbLabel': '周能量平均响度 (Leq)',
    'rings.whoHoursLabel': '本周聆听总时长',
    'rings.whoPctLbl': '已消耗预算',
    'rings.whoAllowLbl': '当前响度每周上限',
    'rings.whoExposedLbl': '本周暴露时长',
    'rings.whoRemainLbl': '剩余安全余量',
    'rings.posterHeading': '3:4 与 9:16 分享海报实时预览',

    'dossier.eyebrow': '04 / PSA 级设备档案 · 聆听评分 EAR GRADE',
    'dossier.title': '为每张耳机收藏卡，出具声学评级报告。',
    'dossier.lead': '每张卡面背后都封存着透明可验证的 1.0–10.0 聆听评分、30 天分贝柱状趋势、24 小时放射钟盘、月度账本、里程碑与扭索纹硬件溯源证书。',
    'dossier.simHeading': '实时推演聆听评分公式',
    'dossier.simLead': '1:1 同步 DeviceDossier.swift 算法：满分 10.0 起扣，涵盖四项透明声学扣分项。',
    'dossier.dbLabel': '30 天平均响度',
    'dossier.doseLabel': 'WHO 周剂量占比',
    'dossier.loudLabel': '≥80 dB(A) 高音量占比',
    'dossier.nightLabel': '深夜时段占比 (00–05h)',
    'dossier.slabFlipFront': '翻转查看扭索纹证书',
    'dossier.slabFlipBack': '返回评级封装正面',
    'dossier.galleryTitle': 'App 双色实机画廊 · 曜石深色与陶瓷浅色',
    'dossier.tabDark': '曜石深色',
    'dossier.tabLight': '陶瓷浅色',

    'widgets.eyebrow': '05 / 原生小组件 · 灵动岛 · 41 款图标工作室',
    'widgets.title': '主屏幕、锁屏与灵动岛，无声陪伴。',
    'widgets.lead': '小号今日卡片切换器、中号直达陈列架、大号 28 天聆听环、锁屏 WHO 仪表盘、实时活动护耳倒计时，以及 41 款可换桌面图标。',
    'widgets.studioEyebrow': '图标工作室 · 1 款默认徽标 + 10 款金属配色 × 4 种底板 = 41 款图标',
    'widgets.studioTitle': '让桌面图标与你的耳机同色。',
    'widgets.bgLabel': '图标底板材质',
    'widgets.finishLabel': 'AirPods Max 官方配色 (USB-C 与 Lightning)',
    'widgets.defaultEmblemBtn': 'Earprint 默认声纹徽标',
    'v11.eyebrow': '06 / EARPRINT v1.1 · 年度回顾、封存柜与定制',
    'v11.title': '回顾这一年的耳机聆听记录。',
    'v11.price': '全部免费 · 无订阅、无付费墙',
    'v11.access': 'v1.1 全部功能、封存名人堂、3D 短片导出、四款金属卡面与跨年档案导出均免费包含。',
    'v11.wrappedTitle': '2026 Earprint 年度回顾与 3D 短片',
    'v11.wrappedBody': '浏览可交互的年度聆听回顾。聆听不足 5 小时或活跃不足 3 天时，可通过「首张卡片」查看简版回顾。可离线将旋转的 3D 收藏卡导出为 1080×1920、30 帧/秒的 MP4，或 540×960、15 帧/秒的 GIF。',
    'v11.foilsTitle': 'Series 4 六阶箔面与 4 款定制卡面',
    'v11.foilsBody': '随累计时长解锁六阶 Series 4 液态丝光箔面（雾银拉丝至棱镜极光），也可随时为收藏卡与设备档案换上金锭拉丝、曜石棱镜、樱花珠光或原色钛金属卡面。',
    'v11.engravingTitle': '收藏卡刻字与 2100×2800 无水印海报',
    'v11.engravingBody': '为每张收藏卡单独刻上最多 24 个字符的标题与 16 个字符的编号并实时预览，导出 2100×2800 高清收藏海报与档案轮播图且无底部品牌水印。',
    'v11.vaultTitle': '封存入柜与名人堂',
    'v11.vaultBody': '将闲置、出掉或退役的耳机移入封存柜，完整保留累计统计、可选告别寄语与名人堂告别海报，也可随时一键恢复展示。',
    'v11.archiveTitle': '跨年 CSV 与 JSON 摘要导出',
    'v11.archiveBody': '在本机导出历年的每日总时长与聆听会话摘要，提供 RFC 4180 格式的 CSV 或结构化 JSON。',
    'v11.sessionsTitle': '实时聆听会话与快捷指令',
    'v11.sessionsBody': '在灵动岛或锁屏查看近期音量与休息倒计时，轻点可直接打开对应耳机卡片；可在「设置」中手动开启或结束会话，或用「快捷指令」完成开始、停止与重置休息计时。',

    'privacy.eyebrow': '07 / 本机处理 · CC-BY 4.0 模型致谢',
    'privacy.title': '严格只读 Apple 健康，零服务器外传。',
    'privacy.lead': 'Earprint 在你的 iPhone 上处理聆听记录。正式版仅申请耳机音量的只读权限（toShare: []），App Store 隐私标签为「不收集数据」。',
    'privacy.card1Kicker': '单一数据类型',
    'privacy.card1Title': '仅读取耳机音量曝光',
    'privacy.card1Body': '只读取 HKQuantityType(.headphoneAudioExposure)（toShare: []），绝不访问心率、睡眠、麦克风、定位或播放歌名。',
    'privacy.card2Kicker': '沙盒加密存储',
    'privacy.card2Title': '本地汇总与小组件容器',
    'privacy.card2Body': '通过 HKAnchoredObjectQueryDescriptor 后台增量聚合至受保护的 listening-aggregate.json 与 group.com.popcornnn.earprint。',
    'privacy.card3Kicker': '零追踪零广告',
    'privacy.card3Title': '无账号、无后台、无 SDK',
    'privacy.card3Body': 'Earprint 不使用统计、崩溃报告或广告 SDK。海报、档案与短片均保存在本机，直到你主动分享。',
    'privacy.card4Kicker': '开源可审计',
    'privacy.card4Title': 'GitHub 公开全部源码',
    'privacy.card4Body': '完整 SwiftUI、RealityKit、HealthKit 与 WidgetKit 工程均可在 GitHub 公开审阅。',
    'privacy.policyLink': '阅读完整双语隐私政策 →',
    'privacy.supportLink': '查看完整使用帮助与 FAQ →',

    'faq.heading': '常见问答',
    'faq.q1': '为什么 App 里还没有显示耳机卡片？',
    'faq.a1': '请打开 iPhone 设置 → 隐私与安全性 → 健康 → Earprint，确认已开启“耳机音量”。iOS 仅在耳机播放音频时记录音量；纯开启降噪不播放声音不会写入记录。',
    'faq.q2': '哪些耳机支持可交互的 3D 收藏卡？',
    'faq.a2': '在 v1.1 中，Apple「健康」里可识别的 AirPods 和 Beats 型号会铸造可交互的 3D 收藏卡，配备精细 .usdz 3D 模型（含多分区上色 Beats 模型）与官方配色。其他有聆听记录的蓝牙耳机仍会在 28 天声纹环、每周安全预算与跨年导出中完整追踪，也可在「模型展厅」预览通用耳机 .usdz 模型。',
    'faq.q3': '6 个稀有度等级是多少小时解锁？',
    'faq.a3': '随累计聆听小时在 Series 4 阶梯间自动晋级：雾银拉丝（0h+）、极地冰蓝（25h+）、冰川青（120h+）、深钴蓝（400h+）、烟熏钛（1,000h+）、棱镜极光（2,000h+）。',
    'faq.q4': 'Earprint 与 Apple 有关联吗？属于医疗应用吗？',
    'faq.a4': 'Earprint 为独立开发者 Weizhi Wang 的作品，与 Apple Inc. 无任何关联或官方背书；所有声纹环、WHO 预算与评分仅供个人参考，不构成医疗器械。',
    'faq.qPro': 'Earprint 是免费的吗？',
    'faq.aPro': '是的。Earprint v1.1 全部功能 100% 免费开放，无广告、无订阅、无付费墙——包含 3D 耳机卡、封存入柜与名人堂、四款金属卡面、自定义刻字、2026 年度回顾短片、跨年记录导出与实时聆听会话。',
    'faq.qSession': '实时聆听会话怎么用？',
    'faq.aSession': '可在设置中手动开启或结束耳机聆听会话（佩戴已建卡耳机时也会自动同步），并在灵动岛或锁屏查看近期音量与休息倒计时；轻点实时活动可打开对应耳机卡片。通过 Apple「快捷指令」可执行开始会话、重置休息计时或结束会话。',

    'credits.caption': '内置 3D 模型开源致谢 (CC-BY 4.0)',
    'finale.title': '为你的耳机聆听史，留下一份实体档案。',
    'finale.body': '支持 iOS 18+ 免费下载。严格只读 Apple“健康”、6 阶金属闪卡、28 天声纹环、PSA 设备档案与 41 款定制图标。',
    'finale.cta': '前往 App Store 免费下载',
    'finale.meta': 'Bundle ID: com.popcornnn.earprint · 开发者: Weizhi Wang · wmax43906@gmail.com',

    'footer.disclaimer1': 'Earprint 为独立开发者 Weizhi Wang 的作品，与 Apple Inc. 无任何关联、赞助或官方背书。Apple、Apple Health、AirPods、AirPods Pro 与 AirPods Max 为 Apple Inc. 注册商标；Beats 为 Beats Electronics, LLC 的商标。',
    'footer.disclaimer2': '本应用中的声纹环、WHO / ITU H.870 每周听力预算与聆听评分仅供个人兴趣参考与展示，不构成医疗器械或临床建议。',
    'footer.showcase': '主展馆',

    'tiers.bronze.name': '雾银拉丝',
    'tiers.bronze.finish': '液态缎面',
    'tiers.silver.name': '极地冰蓝',
    'tiers.silver.finish': '凝霜玻璃',
    'tiers.sapphire.name': '冰川青',
    'tiers.sapphire.finish': '流光青釉',
    'tiers.platinum.name': '深钴蓝',
    'tiers.platinum.finish': '蓝宝丝釉',
    'tiers.obsidian.name': '烟熏钛',
    'tiers.obsidian.finish': '锻造碳钛',
    'tiers.holo.name': '棱镜极光',
    'tiers.holo.finish': '全光谱棱镜',

    'back.avgDb': '平均响度',
    'back.longest': '最长单次',
    'back.active': '活跃起止',
    'back.sessions': '佩戴次数',
    'rings.sumTotal': '28 天累计',
    'rings.sumLeq': '能量平均 Leq',
    'rings.sumSessions': '累计佩戴',
    'poster.dark': '深色',
    'poster.light': '浅色',
    'icon.bgAuto': '双拼',
    'icon.bgLight': '浅色',
    'icon.bgDark': '深色',
    'icon.bgHolo': '全息',
    'table.model': '模型资产',
    'table.work': '原始作品',
    'table.creator': '创作者',
    'table.license': '开源协议',

    'sub.backHome': '← 返回 Earprint 主展馆',
    'sub.privacyTitle': 'Privacy Policy · 隐私政策 — Earprint',
    'sub.supportTitle': 'Support & FAQ · 使用帮助 — Earprint'
  }
};

let activeLang = 'en';

export function resolveInitialLang() {
  try {
    const saved = localStorage.getItem(STORAGE_KEY);
    if (saved === 'en' || saved === 'zh-Hans') return saved;
  } catch {
    // Ignore restricted storage environments
  }
  const docLang = document.documentElement.lang;
  if (docLang === 'zh-Hans' || docLang.toLowerCase().startsWith('zh')) return 'zh-Hans';
  const navLang = (navigator.language || '').toLowerCase();
  if (navLang.startsWith('zh')) return 'zh-Hans';
  return 'en';
}

export function getLang() {
  return activeLang;
}

export function t(key) {
  return MESSAGES[activeLang]?.[key] ?? MESSAGES.en[key] ?? key;
}

export function applyTranslations(lang) {
  const normalized = lang === 'zh-Hans' ? 'zh-Hans' : 'en';
  activeLang = normalized;
  document.documentElement.lang = normalized;

  const pageTitleKey = document.body?.dataset?.titleKey || 'meta.title';
  const nextTitle = MESSAGES[normalized]?.[pageTitleKey];
  if (nextTitle) {
    document.title = nextTitle;
  }

  for (const el of document.querySelectorAll('[data-i18n]')) {
    const key = el.getAttribute('data-i18n');
    const val = MESSAGES[normalized]?.[key];
    if (val !== undefined) {
      el.textContent = val;
    }
  }

  for (const el of document.querySelectorAll('[data-i18n-html]')) {
    const key = el.getAttribute('data-i18n-html');
    const val = MESSAGES[normalized]?.[key];
    if (val !== undefined) {
      el.innerHTML = val;
    }
  }

  for (const el of document.querySelectorAll('[data-i18n-aria]')) {
    const key = el.getAttribute('data-i18n-aria');
    const val = MESSAGES[normalized]?.[key];
    if (val !== undefined) {
      el.setAttribute('aria-label', val);
    }
  }

  for (const [attribute, target] of [['data-i18n-placeholder', 'placeholder'], ['data-i18n-content', 'content']]) {
    for (const el of document.querySelectorAll(`[${attribute}]`)) {
      const val = MESSAGES[normalized]?.[el.getAttribute(attribute)];
      if (val !== undefined) el.setAttribute(target, val);
    }
  }

  const toggleBtn = document.querySelector('[data-lang-toggle]');
  if (toggleBtn) {
    const nextLangIsZh = normalized === 'en';
    toggleBtn.setAttribute('aria-pressed', String(!nextLangIsZh));
  }
}

export function setLang(lang, { persist = true, emit = true } = {}) {
  const normalized = lang === 'zh-Hans' ? 'zh-Hans' : 'en';
  if (persist) {
    try {
      localStorage.setItem(STORAGE_KEY, normalized);
    } catch {
      // Ignore restricted storage environments
    }
  }
  applyTranslations(normalized);
  if (emit) {
    document.dispatchEvent(
      new CustomEvent('earprint:langchange', {
        bubbles: true,
        detail: { lang: normalized }
      })
    );
  }
}

export function toggleLang() {
  setLang(activeLang === 'en' ? 'zh-Hans' : 'en');
}

export function initI18n() {
  const initial = resolveInitialLang();
  applyTranslations(initial);

  document.addEventListener('click', (event) => {
    const btn = event.target.closest('[data-lang-toggle]');
    if (!btn) return;
    toggleLang();
  });

  window.addEventListener('storage', (event) => {
    if (event.key === STORAGE_KEY && (event.newValue === 'en' || event.newValue === 'zh-Hans')) {
      setLang(event.newValue, { persist: false, emit: true });
    }
  });

  return initial;
}
