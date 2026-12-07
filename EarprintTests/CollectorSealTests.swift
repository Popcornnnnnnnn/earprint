import XCTest
import SwiftUI
import UIKit
import Vision
@testable import Earprint

final class CollectorSealTests: XCTestCase {

    private var utcCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        cal.firstWeekday = 2 // Monday
        return cal
    }

    private func makeDate(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12, minute: Int = 0) -> Date {
        utcCalendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    private func makeHardware(name: String = "Test AirPods") -> DossierHardware {
        DossierHardware(
            deviceName: name,
            manufacturer: "Apple Inc.",
            productID: "0x2024",
            modelName: "AirPods Pro 2",
            hardwareVersion: nil,
            firmwareVersion: nil,
            sourceName: "iPhone",
            sourceBundleID: "com.apple.health"
        )
    }

    private func makeDossier(
        id: String = "pair-1",
        sessions: [WearSession],
        retirement: DeviceRetirement? = nil,
        now: Date
    ) -> DeviceDossier {
        DeviceDossier(
            id: id,
            nickname: "Test Pair",
            symbol: "airpodspro",
            serial: 1,
            hardware: makeHardware(),
            sessions: sessions,
            otherDevicesDailyMinutes: [:],
            sampleCount: sessions.count * 4,
            lastSynced: now,
            retirement: retirement,
            now: now,
            calendar: utcCalendar
        )
    }

    private func makeCard(
        id: String,
        model: String,
        lifetimeMinutes: Double,
        symbol: String = "airpodspro",
        modelKey: HeadphoneModelKey = .airpodsPro
    ) -> HeadphoneCard {
        HeadphoneCard(
            id: id,
            nickname: model,
            model: model,
            symbol: symbol,
            lifetimeMinutes: lifetimeMinutes,
            sessions: 100,
            longestMinutes: 120,
            averageDecibels: 64,
            firstMet: "2025.01.01",
            lastUsed: "today",
            serial: 1,
            grid: ListeningGrid(
                minutes: Array(repeating: Array(repeating: 0, count: 24), count: 28),
                decibels: Array(repeating: Array(repeating: 0, count: 24), count: 28)
            ),
            modelKey: modelKey,
            kind: modelKey.kind
        )
    }

    // MARK: - Guardian of Quiet Boundaries

    func testGuardianOfQuietThresholdAndYearBoundary() {
        // 3 consecutive quiet weeks -> locked (3/4)
        let w1 = makeDate(2025, 12, 15, hour: 10)
        let w2 = makeDate(2025, 12, 22, hour: 10)
        let w3 = makeDate(2025, 12, 29, hour: 10)
        let w4 = makeDate(2026, 1, 5, hour: 10) // Crosses Dec -> Jan year boundary

        let threeWeekSessions = [w1, w2, w3].map {
            WearSession(start: $0, minutes: 60, averageDecibels: 65, peakDecibels: 70, isEstimated: false)
        }
        // On Jan 5, weeks w1/w2/w3 are all completed (week 3 ended Jan 5 00:00) -> 3/4 locked.
        let threeWeekDossier = makeDossier(sessions: threeWeekSessions, now: makeDate(2026, 1, 5, hour: 12))
        let threeEval = threeWeekDossier.collectorSeals.first { $0.kind == .guardianOfQuiet }!
        XCTAssertFalse(threeEval.isUnlocked)
        XCTAssertEqual(threeEval.currentValue, 3)
        XCTAssertEqual(threeEval.progress, 0.75, accuracy: 0.001)
        XCTAssertNil(threeEval.unlockedDate)

        // Mid-week 4 (Jan 10, while week Jan 5-11 is still in progress) must NOT unlock early!
        let fourWeekSessions = [w1, w2, w3, w4].map {
            WearSession(start: $0, minutes: 60, averageDecibels: 65, peakDecibels: 70, isEstimated: false)
        }
        let midWeek4Dossier = makeDossier(sessions: fourWeekSessions, now: makeDate(2026, 1, 10, hour: 12))
        let midWeek4Eval = midWeek4Dossier.collectorSeals.first { $0.kind == .guardianOfQuiet }!
        XCTAssertFalse(midWeek4Eval.isUnlocked, "Incomplete current week must not unlock Guardian of Quiet early")
        XCTAssertEqual(midWeek4Eval.currentValue, 3)

        // Once week 4 completes (Jan 12 00:00 UTC) across the Dec -> Jan year boundary -> unlocked!
        let fourWeekDossier = makeDossier(sessions: fourWeekSessions, now: makeDate(2026, 1, 12, hour: 0))
        let fourEval = fourWeekDossier.collectorSeals.first { $0.kind == .guardianOfQuiet }!
        XCTAssertTrue(fourEval.isUnlocked)
        XCTAssertEqual(fourEval.currentValue, 4)
        XCTAssertEqual(fourEval.progress, 1.0, accuracy: 0.001)
        XCTAssertNotNil(fourEval.unlockedDate)

        // Exact 50% WHO dose (20h = 1200 min at 80 dB) breaks streak (requires strictly < 50%)
        let loudW4 = WearSession(start: w4, minutes: 1200, averageDecibels: 80.0, peakDecibels: 82.0, isEstimated: false)
        let w5 = makeDate(2026, 1, 12, hour: 10)
        let loudBreakSessions = threeWeekSessions + [
            loudW4,
            WearSession(start: w5, minutes: 60, averageDecibels: 65, peakDecibels: 70, isEstimated: false),
        ]
        let loudBreakDossier = makeDossier(sessions: loudBreakSessions, now: makeDate(2026, 1, 20))
        let loudBreakEval = loudBreakDossier.collectorSeals.first { $0.kind == .guardianOfQuiet }!
        XCTAssertFalse(loudBreakEval.isUnlocked)
        XCTAssertEqual(loudBreakEval.currentValue, 3)

        // Silent gap week also breaks streak (2 quiet + 1 gap + 2 quiet -> bestStreak = 2)
        let gapSessions = [w1, w2, w4, w5].map {
            WearSession(start: $0, minutes: 60, averageDecibels: 65, peakDecibels: 70, isEstimated: false)
        }
        let gapDossier = makeDossier(sessions: gapSessions, now: makeDate(2026, 1, 20))
        let gapEval = gapDossier.collectorSeals.first { $0.kind == .guardianOfQuiet }!
        XCTAssertFalse(gapEval.isUnlocked)
        XCTAssertEqual(gapEval.currentValue, 2)
    }

    func testGuardianOfQuietAcrossDSTSpringForward() {
        var nyCal = Calendar(identifier: .gregorian)
        nyCal.timeZone = TimeZone(identifier: "America/New_York")!
        nyCal.firstWeekday = 1 // Sunday (US DST spring-forward is Sunday Mar 8, 2026)

        let weekDates = [
            nyCal.date(from: DateComponents(year: 2026, month: 2, day: 24, hour: 10))!,
            nyCal.date(from: DateComponents(year: 2026, month: 3, day: 3, hour: 10))!,
            nyCal.date(from: DateComponents(year: 2026, month: 3, day: 10, hour: 10))!, // DST week (167h)
            nyCal.date(from: DateComponents(year: 2026, month: 3, day: 17, hour: 10))!,
        ]
        let sessions = weekDates.map {
            WearSession(start: $0, minutes: 60, averageDecibels: 64, peakDecibels: 68, isEstimated: false)
        }
        let now = nyCal.date(from: DateComponents(year: 2026, month: 3, day: 23, hour: 10))!
        let dossier = DeviceDossier(
            id: "dst-pair",
            nickname: "DST Pair",
            symbol: "airpodspro",
            serial: 1,
            hardware: makeHardware(),
            sessions: sessions,
            otherDevicesDailyMinutes: [:],
            sampleCount: 16,
            lastSynced: now,
            now: now,
            calendar: nyCal
        )
        let eval = dossier.collectorSeals.first { $0.kind == .guardianOfQuiet }!
        XCTAssertTrue(eval.isUnlocked, "4 consecutive completed weeks spanning US spring-forward DST must unlock")
        XCTAssertEqual(eval.currentValue, 4)
    }

    // MARK: - Whisper Collector Boundaries

    func testWhisperCollectorBoundaries() {
        let base = makeDate(2026, 1, 1, hour: 10)
        // 99.9h (5994 min) at exactly 65.0 dB(A) -> locked
        var almostSessions: [WearSession] = []
        for i in 0..<99 {
            almostSessions.append(WearSession(
                start: base.addingTimeInterval(Double(i) * 86_400),
                minutes: 60,
                averageDecibels: 65.0,
                peakDecibels: 68.0,
                isEstimated: false
            ))
        }
        almostSessions.append(WearSession(
            start: base.addingTimeInterval(99 * 86_400),
            minutes: 54,
            averageDecibels: 65.0,
            peakDecibels: 68.0,
            isEstimated: false
        ))
        let almostDossier = makeDossier(sessions: almostSessions, now: base.addingTimeInterval(105 * 86_400))
        let almostEval = almostDossier.collectorSeals.first { $0.kind == .whisperCollector }!
        XCTAssertFalse(almostEval.isUnlocked)
        XCTAssertEqual(almostEval.currentValue, 5994, accuracy: 0.01)

        // +6 min at 65.0 dB(A) -> exactly 6000 min (100h) -> unlocked
        var exactSessions = almostSessions
        exactSessions.append(WearSession(
            start: base.addingTimeInterval(100 * 86_400),
            minutes: 6,
            averageDecibels: 65.0,
            peakDecibels: 67.0,
            isEstimated: false
        ))
        let exactDossier = makeDossier(sessions: exactSessions, now: base.addingTimeInterval(105 * 86_400))
        let exactEval = exactDossier.collectorSeals.first { $0.kind == .whisperCollector }!
        XCTAssertTrue(exactEval.isUnlocked)
        XCTAssertEqual(exactEval.progress, 1.0, accuracy: 0.001)
        XCTAssertNotNil(exactEval.unlockedDate)

        // 100h at 65.1 dB(A) -> locked (0 progress)
        let slightlyLouderSessions = (0..<100).map { i in
            WearSession(
                start: base.addingTimeInterval(Double(i) * 86_400),
                minutes: 60,
                averageDecibels: 65.1,
                peakDecibels: 70.0,
                isEstimated: false
            )
        }
        let louderDossier = makeDossier(sessions: slightlyLouderSessions, now: base.addingTimeInterval(105 * 86_400))
        let louderEval = louderDossier.collectorSeals.first { $0.kind == .whisperCollector }!
        XCTAssertFalse(louderEval.isUnlocked)
        XCTAssertEqual(louderEval.currentValue, 0, accuracy: 0.01)
    }

    // MARK: - Marathoner, Night Owl, Steady Rhythm, 365-Day Club Boundaries

    func testMarathonerAndNightOwlBoundaries() {
        let day = makeDate(2026, 2, 1, hour: 13)
        let shortDossier = makeDossier(
            sessions: [WearSession(start: day, minutes: 239, averageDecibels: 66, peakDecibels: 70, isEstimated: false)],
            now: makeDate(2026, 2, 2)
        )
        let shortEval = shortDossier.collectorSeals.first { $0.kind == .marathoner }!
        XCTAssertFalse(shortEval.isUnlocked)
        XCTAssertEqual(shortEval.currentValue, 239, accuracy: 0.01)

        let marathonDossier = makeDossier(
            sessions: [WearSession(start: day, minutes: 240, averageDecibels: 66, peakDecibels: 70, isEstimated: false)],
            now: makeDate(2026, 2, 2)
        )
        let marathonEval = marathonDossier.collectorSeals.first { $0.kind == .marathoner }!
        XCTAssertTrue(marathonEval.isUnlocked)
        XCTAssertEqual(marathonEval.unlockedDate, day)

        // Night Owl: 19h 59m (1199 min) between 22:00-04:00 -> locked; 20h (1200 min) -> unlocked
        var nightSessions: [WearSession] = []
        let nightBase = makeDate(2026, 1, 1, hour: 23, minute: 0)
        for i in 0..<19 {
            nightSessions.append(WearSession(
                start: nightBase.addingTimeInterval(Double(i) * 86_400),
                minutes: 60,
                averageDecibels: 64,
                peakDecibels: 68,
                isEstimated: false
            ))
        }
        nightSessions.append(WearSession(
            start: nightBase.addingTimeInterval(19 * 86_400),
            minutes: 59,
            averageDecibels: 64,
            peakDecibels: 68,
            isEstimated: false
        ))
        let almostNight = makeDossier(sessions: nightSessions, now: makeDate(2026, 2, 1))
        XCTAssertFalse(almostNight.collectorSeals.first { $0.kind == .nightOwl }!.isUnlocked)

        nightSessions.append(WearSession(
            start: nightBase.addingTimeInterval(20 * 86_400),
            minutes: 1,
            averageDecibels: 64,
            peakDecibels: 68,
            isEstimated: false
        ))
        let unlockedNight = makeDossier(sessions: nightSessions, now: makeDate(2026, 2, 1))
        XCTAssertTrue(unlockedNight.collectorSeals.first { $0.kind == .nightOwl }!.isUnlocked)

        // Cross-midnight (23:30 -> 00:30) and early-morning (01:00 -> 02:30) sessions count cleanly
        let crossMidnightSessions = [
            WearSession(start: makeDate(2026, 2, 1, hour: 23, minute: 30), minutes: 60, averageDecibels: 64, peakDecibels: 68, isEstimated: false),
            WearSession(start: makeDate(2026, 2, 2, hour: 1, minute: 0), minutes: 90, averageDecibels: 64, peakDecibels: 68, isEstimated: false),
            // Daytime 10:00 -> 12:00 must be ignored by Night Owl
            WearSession(start: makeDate(2026, 2, 2, hour: 10, minute: 0), minutes: 120, averageDecibels: 64, peakDecibels: 68, isEstimated: false),
        ]
        let crossDossier = makeDossier(sessions: crossMidnightSessions, now: makeDate(2026, 2, 5))
        let crossEval = crossDossier.collectorSeals.first { $0.kind == .nightOwl }!
        XCTAssertEqual(crossEval.currentValue, 150, accuracy: 0.01) // 2.5h = 150m
        XCTAssertEqual(crossEval.progressSummary(in: .english), "2.5/20h")
    }

    func testSteadyRhythmAndClub365Boundaries() {
        let start = makeDate(2025, 1, 1, hour: 10)
        // 13 consecutive days -> locked; 14 consecutive days -> unlocked
        let thirteen = (0..<13).map { i in
            WearSession(start: start.addingTimeInterval(Double(i) * 86_400), minutes: 30, averageDecibels: 64, peakDecibels: 68, isEstimated: false)
        }
        let d13 = makeDossier(sessions: thirteen, now: start.addingTimeInterval(20 * 86_400))
        XCTAssertFalse(d13.collectorSeals.first { $0.kind == .steadyRhythm }!.isUnlocked)

        let fourteen = (0..<14).map { i in
            WearSession(start: start.addingTimeInterval(Double(i) * 86_400), minutes: 30, averageDecibels: 64, peakDecibels: 68, isEstimated: false)
        }
        let d14 = makeDossier(sessions: fourteen, now: start.addingTimeInterval(20 * 86_400))
        XCTAssertTrue(d14.collectorSeals.first { $0.kind == .steadyRhythm }!.isUnlocked)

        // 364 active days -> locked; 365 active days -> unlocked
        let days364 = (0..<364).map { i in
            WearSession(start: start.addingTimeInterval(Double(i) * 86_400), minutes: 15, averageDecibels: 66, peakDecibels: 70, isEstimated: false)
        }
        let d364 = makeDossier(sessions: days364, now: start.addingTimeInterval(370 * 86_400))
        XCTAssertFalse(d364.collectorSeals.first { $0.kind == .club365 }!.isUnlocked)

        var days365 = days364
        days365.append(WearSession(start: start.addingTimeInterval(364 * 86_400), minutes: 15, averageDecibels: 66, peakDecibels: 70, isEstimated: false))
        let d365 = makeDossier(sessions: days365, now: start.addingTimeInterval(370 * 86_400))
        XCTAssertTrue(d365.collectorSeals.first { $0.kind == .club365 }!.isUnlocked)
    }

    // MARK: - Multi-Device vs Single-Device Attribution & Vaulted Clipping

    func testMultiDeviceAndSingleDeviceAttribution() {
        let now = makeDate(2026, 4, 10)
        let cardA = makeCard(id: "pair-a", model: "AirPods Pro 2", lifetimeMinutes: 12_000)
        let cardB = makeCard(id: "pair-b", model: "AirPods Max", lifetimeMinutes: 9_000)

        // Pair A: unlocked Marathoner first (Jan 5), 20 active days (closer to 365-Day Club)
        let sessionsA = (0..<20).map { i in
            WearSession(
                start: makeDate(2026, 1, 5, hour: 10).addingTimeInterval(Double(i) * 86_400),
                minutes: i == 0 ? 250 : 30,
                averageDecibels: 70,
                peakDecibels: 74,
                isEstimated: false
            )
        }
        let dossierA = makeDossier(id: cardA.id, sessions: sessionsA, now: now)

        // Pair B: unlocked Marathoner later (Mar 2), unlocked Whisper Collector (100h @ 62 dB), 100 active days
        let sessionsB = (0..<100).map { i in
            WearSession(
                start: makeDate(2025, 11, 22, hour: 14).addingTimeInterval(Double(i) * 86_400),
                minutes: i == 99 ? 260 : 60,
                averageDecibels: 62,
                peakDecibels: 66,
                isEstimated: false
            )
        }
        let dossierB = makeDossier(id: cardB.id, sessions: sessionsB, now: now)
        let dossiers = [cardA.id: dossierA, cardB.id: dossierB]

        // All Pairs scope
        let allSummaries = CollectorSealEvaluator.evaluateCollection(
            cards: [cardA, cardB],
            dossiersByCardID: dossiers,
            selectedCardID: nil
        )
        let allMarathon = allSummaries.first { $0.kind == .marathoner }!
        XCTAssertTrue(allMarathon.isUnlocked)
        XCTAssertEqual(allMarathon.unlockedCards.map(\.id), [cardA.id, cardB.id])
        XCTAssertEqual(allMarathon.firstAchiever?.id, cardA.id)
        let marathonAttr = allMarathon.compactAttribution(calendar: utcCalendar, language: .english) ?? ""
        XCTAssertTrue(marathonAttr.contains("AirPods Pro 2 +1"), "Expected multi-device +1 attribution, got: \(marathonAttr)")

        let allWhisper = allSummaries.first { $0.kind == .whisperCollector }!
        XCTAssertTrue(allWhisper.isUnlocked)
        XCTAssertEqual(allWhisper.firstAchiever?.id, cardB.id)

        let allClub = allSummaries.first { $0.kind == .club365 }!
        XCTAssertFalse(allClub.isUnlocked)
        XCTAssertEqual(allClub.closestCard?.id, cardB.id) // 100 days > 20 days

        // Single-device scope (Pair A only)
        let pairASummaries = CollectorSealEvaluator.evaluateCollection(
            cards: [cardA, cardB],
            dossiersByCardID: dossiers,
            selectedCardID: cardA.id
        )
        let singleMarathon = pairASummaries.first { $0.kind == .marathoner }!
        XCTAssertTrue(singleMarathon.isUnlocked)
        XCTAssertEqual(singleMarathon.unlockedCards.map(\.id), [cardA.id])
        let singleAttr = singleMarathon.compactAttribution(calendar: utcCalendar, language: .english) ?? ""
        XCTAssertFalse(singleAttr.contains("+1"), "Single-device attribution should not show +1: \(singleAttr)")

        let singleWhisper = pairASummaries.first { $0.kind == .whisperCollector }!
        XCTAssertFalse(singleWhisper.isUnlocked)
        XCTAssertNil(singleWhisper.closestCard)

        // Single-card library treats All Pairs as single-device (no redundant model name prefix)
        let soloSummaries = CollectorSealEvaluator.evaluateCollection(
            cards: [cardA],
            dossiersByCardID: [cardA.id: dossierA],
            selectedCardID: nil
        )
        XCTAssertTrue(soloSummaries.first { $0.kind == .marathoner }!.isSingleDevice)
    }

    func testVaultedDossierClipsPostRetirementSessions() {
        let retireDate = makeDate(2026, 2, 1)
        let retirement = DeviceRetirement(
            retiredDay: .init(date: retireDate, calendar: utcCalendar),
            timeZoneIdentifier: "UTC",
            reason: .upgraded,
            farewellNote: "Great run"
        )
        let sessions = [
            WearSession(start: makeDate(2026, 1, 10, hour: 12), minutes: 60, averageDecibels: 64, peakDecibels: 68, isEstimated: false),
            // After retirement cutoff: should be clipped out and never unlock Marathoner
            WearSession(start: makeDate(2026, 2, 10, hour: 12), minutes: 300, averageDecibels: 64, peakDecibels: 68, isEstimated: false),
        ]
        let dossier = makeDossier(sessions: sessions, retirement: retirement, now: makeDate(2026, 3, 1))
        XCTAssertFalse(dossier.collectorSeals.first { $0.kind == .marathoner }!.isUnlocked)
    }

    // MARK: - 3x Visual Render & Vision OCR Verification

    @MainActor
    func testCollectorSealsRenderCleanlyInLightDarkAndChinese() throws {
        let now = makeDate(2026, 4, 15)
        // Construct a realistic showcase dossier with 3 unlocked seals (Guardian of Quiet, Marathoner, Steady Rhythm)
        // and 3 in-progress seals (Whisper Collector 72%, Night Owl 60%, 365-Day Club 49%).
        var sessions: [WearSession] = []
        let start = makeDate(2025, 10, 15, hour: 14)
        for dayOffset in 0..<180 {
            let day = start.addingTimeInterval(Double(dayOffset) * 86_400)
            // 180 active days, 24 min @ 63 dB each = 72h quiet listening
            sessions.append(WearSession(
                start: day,
                minutes: dayOffset == 40 ? 255 : 24,
                averageDecibels: 63.0,
                peakDecibels: 67.0,
                isEstimated: false
            ))
            if dayOffset < 24 {
                // 24 late-night sessions * 30m = 12h late night (60%)
                sessions.append(WearSession(
                    start: day.addingTimeInterval(9 * 3600), // 23:00 UTC
                    minutes: 30,
                    averageDecibels: 66.0,
                    peakDecibels: 70.0,
                    isEstimated: false
                ))
            }
        }
        let dossierA = makeDossier(id: "pro2", sessions: sessions, now: now)
        let cardA = makeCard(id: "pro2", model: "AirPods Pro 2", lifetimeMinutes: dossierA.lifetimeMinutes)
        let cardB = makeCard(
            id: "max",
            model: "AirPods Max",
            lifetimeMinutes: 7_200,
            symbol: "airpodsmax",
            modelKey: .airpodsMax
        )
        let dossierB = DeviceDossier.sample(for: cardB, now: now)
        let preloaded = [cardA.id: dossierA, cardB.id: dossierB]

        let exportDir = ProcessInfo.processInfo.environment["EARPRINT_EXPORT_SEALS_SNAPSHOTS"]

        // 1. Dossier Certificate Card (Light, Dark, zh-Hans)
        let lightDossier = renderInWindow(
            ScrollView {
                DossierCollectorSealsCard(evaluations: dossierA.collectorSeals, calendar: utcCalendar)
                    .padding(18)
            }
            .background(DossierPalette.ink),
            colorScheme: .light,
            locale: Locale(identifier: "en_US")
        )
        let darkDossier = renderInWindow(
            ScrollView {
                DossierCollectorSealsCard(evaluations: dossierA.collectorSeals, calendar: utcCalendar)
                    .padding(18)
            }
            .background(DossierPalette.ink),
            colorScheme: .dark,
            locale: Locale(identifier: "en_US")
        )
        let zhDossier = renderInWindow(
            ScrollView {
                DossierCollectorSealsCard(evaluations: dossierA.collectorSeals, calendar: utcCalendar)
                    .padding(18)
            }
            .background(DossierPalette.ink),
            colorScheme: .light,
            locale: Locale(identifier: "zh-Hans")
        )

        // 2. CardTiersView Binder + Seals (Light, Dark, zh-Hans)
        let lightBinder = renderInWindow(
            NavigationStack {
                CardTiersView(ownedCards: [cardA, cardB], showsDoneButton: true, preloadedDossiers: preloaded)
            },
            colorScheme: .light,
            locale: Locale(identifier: "en_US"),
            height: 1360
        )
        let darkBinder = renderInWindow(
            NavigationStack {
                CardTiersView(ownedCards: [cardA, cardB], showsDoneButton: true, preloadedDossiers: preloaded)
            },
            colorScheme: .dark,
            locale: Locale(identifier: "en_US"),
            height: 1360
        )
        let zhBinder = renderInWindow(
            NavigationStack {
                CardTiersView(ownedCards: [cardA, cardB], showsDoneButton: true, preloadedDossiers: preloaded)
            },
            colorScheme: .light,
            locale: Locale(identifier: "zh-Hans"),
            height: 1360
        )

        if let dir = exportDir, !dir.isEmpty {
            let baseURL = URL(fileURLWithPath: dir, isDirectory: true)
            try? lightDossier.pngData()?.write(to: baseURL.appendingPathComponent("earprint-seals-dossier-light.png"))
            try? darkDossier.pngData()?.write(to: baseURL.appendingPathComponent("earprint-seals-dossier-dark.png"))
            try? zhDossier.pngData()?.write(to: baseURL.appendingPathComponent("earprint-seals-dossier-zh.png"))
            try? lightBinder.pngData()?.write(to: baseURL.appendingPathComponent("earprint-seals-binder-light.png"))
            try? darkBinder.pngData()?.write(to: baseURL.appendingPathComponent("earprint-seals-binder-dark.png"))
            try? zhBinder.pngData()?.write(to: baseURL.appendingPathComponent("earprint-seals-binder-zh.png"))
        }

        let enLines = try recognizeText(in: lightDossier, languages: ["en-US"])
        let enJoined = enLines.joined(separator: " ")
        XCTAssertTrue(enJoined.contains("Collector Seals"), "Missing header in OCR: \(enJoined)")
        XCTAssertTrue(enJoined.contains("Guardian of Quiet"), "Missing Guardian of Quiet in OCR: \(enJoined)")
        XCTAssertTrue(enJoined.contains("Whisper Collector"), "Missing Whisper Collector in OCR: \(enJoined)")
        XCTAssertTrue(enJoined.contains("Marathoner"), "Missing Marathoner in OCR: \(enJoined)")
        XCTAssertTrue(enJoined.contains("Night Owl"), "Missing Night Owl in OCR: \(enJoined)")
        XCTAssertTrue(enJoined.contains("Steady Rhythm"), "Missing Steady Rhythm in OCR: \(enJoined)")
        XCTAssertTrue(enJoined.contains("365-Day Club"), "Missing 365-Day Club in OCR: \(enJoined)")

        let zhLines = try recognizeText(in: zhDossier, languages: ["zh-Hans", "en-US"])
        let zhJoined = zhLines.joined(separator: " ")
        XCTAssertTrue(zhJoined.contains("收藏印章"), "Missing zh header in OCR: \(zhJoined)")
        XCTAssertTrue(zhJoined.contains("静谧守护者"), "Missing zh Guardian of Quiet in OCR: \(zhJoined)")
        XCTAssertTrue(zhJoined.contains("马拉松听众"), "Missing zh Marathoner in OCR: \(zhJoined)")
        XCTAssertFalse(zhJoined.contains("Collector Seals"), "Untranslated English header leaked into zh-Hans: \(zhJoined)")
    }

    @MainActor
    private func renderInWindow<V: View>(
        _ view: V,
        colorScheme: ColorScheme,
        locale: Locale,
        height: CGFloat = 680
    ) -> UIImage {
        let size = CGSize(width: 393, height: height)
        let root = view
            .environment(\.colorScheme, colorScheme)
            .environment(\.locale, locale)
            .frame(width: size.width, height: size.height)

        let host = UIHostingController(rootView: root)
        host.overrideUserInterfaceStyle = colorScheme == .dark ? .dark : .light
        host.view.frame = CGRect(origin: .zero, size: size)
        host.view.backgroundColor = colorScheme == .dark ? .black : .systemBackground

        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first
        let previousKeyWindow = scene?.windows.first(where: \.isKeyWindow)
        let window = scene.map { UIWindow(windowScene: $0) } ?? UIWindow(frame: CGRect(origin: .zero, size: size))
        window.frame = CGRect(origin: .zero, size: size)
        window.overrideUserInterfaceStyle = colorScheme == .dark ? .dark : .light
        window.rootViewController = host
        window.isHidden = false
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            window.rootViewController = nil
            window.windowScene = nil
            previousKeyWindow?.makeKeyAndVisible()
        }

        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.35))

        let format = UIGraphicsImageRendererFormat()
        format.scale = 3.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { _ in
            window.drawHierarchy(in: CGRect(origin: .zero, size: size), afterScreenUpdates: true)
        }
    }

    private func recognizeText(in image: UIImage, languages: [String]) throws -> [String] {
        guard let cgImage = image.cgImage else {
            XCTFail("Missing CGImage")
            return []
        }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = languages
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        try handler.perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
    }
}
