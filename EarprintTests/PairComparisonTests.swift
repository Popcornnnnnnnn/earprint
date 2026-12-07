import XCTest
@testable import Earprint

final class PairComparisonTests: XCTestCase {
    private var utcCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12, minute: Int = 0) -> Date {
        utcCalendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    private func makeCard(
        id: String,
        nickname: String,
        model: String,
        serial: Int = 1,
        modelKey: HeadphoneModelKey = .airpodsPro,
        lifetimeMinutes: Double = 60
    ) -> HeadphoneCard {
        HeadphoneCard(
            id: id,
            nickname: nickname,
            model: model,
            symbol: "airpodspro",
            lifetimeMinutes: lifetimeMinutes,
            sessions: 4,
            longestMinutes: 30,
            averageDecibels: 68,
            firstMet: "2026.01.01",
            lastUsed: "today",
            serial: serial,
            grid: ListeningGrid(minutes: Array(repeating: Array(repeating: 0, count: 24), count: 28),
                                decibels: Array(repeating: Array(repeating: 0, count: 24), count: 28)),
            modelKey: modelKey,
            kind: modelKey.kind
        )
    }

    private func makeDossier(
        id: String,
        nickname: String,
        model: String,
        sessions: [WearSession],
        retirement: DeviceRetirement? = nil,
        now: Date
    ) -> DeviceDossier {
        DeviceDossier(
            id: id,
            nickname: nickname,
            symbol: "airpodspro",
            serial: 1,
            hardware: DossierHardware(
                deviceName: nickname,
                manufacturer: "Apple Inc.",
                productID: "0x2024",
                modelName: model,
                hardwareVersion: nil,
                firmwareVersion: nil,
                sourceName: "Apple Health",
                sourceBundleID: "com.apple.Health"
            ),
            sessions: sessions,
            otherDevicesDailyMinutes: [:],
            sampleCount: sessions.count,
            lastSynced: now,
            retirement: retirement,
            now: now,
            calendar: utcCalendar
        )
    }

    func testDetectsCommuteVsLateNightRoleSplitAndLowOverlap() throws {
        let now = date(2026, 6, 15, hour: 20)
        // Commute pair: 08:00 and 18:00 wears (45m each, 74 dB)
        let commuteSessions = (1...5).flatMap { day in
            [
                WearSession(start: date(2026, 6, day, hour: 8), minutes: 45, averageDecibels: 74, peakDecibels: 79, isEstimated: false),
                WearSession(start: date(2026, 6, day, hour: 18), minutes: 45, averageDecibels: 74, peakDecibels: 79, isEstimated: false),
            ]
        }
        // Late-night pair: 23:00 wears (60m each, 62 dB)
        let nightSessions = (1...5).map { day in
            WearSession(start: date(2026, 6, day, hour: 23), minutes: 60, averageDecibels: 62, peakDecibels: 66, isEstimated: false)
        }

        let cardA = makeCard(id: "a", nickname: "AirPods Pro", model: "AirPods Pro 2")
        let cardB = makeCard(id: "b", nickname: "AirPods Max", model: "AirPods Max", modelKey: .airpodsMax)
        let dossierA = makeDossier(id: "a", nickname: "AirPods Pro", model: "AirPods Pro 2", sessions: commuteSessions, now: now)
        let dossierB = makeDossier(id: "b", nickname: "AirPods Max", model: "AirPods Max", sessions: nightSessions, now: now)

        let comparison = PairComparison(
            firstCard: cardA, firstName: "AirPods Pro", firstDossier: dossierA,
            secondCard: cardB, secondName: "AirPods Max", secondDossier: dossierB,
            period: .all
        )

        XCTAssertEqual(comparison.first.role, .commute)
        XCTAssertEqual(comparison.second.role, .lateNight)
        XCTAssertEqual(comparison.roleSplit.rhythmOverlap ?? -1, 0, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(comparison.decibelDelta), 12, accuracy: 0.1)
        XCTAssertEqual(comparison.first.activeDays, 5)
        XCTAssertEqual(comparison.second.activeDays, 5)
        XCTAssertTrue(comparison.roleSplit.headline.contains("AirPods Pro"))
        XCTAssertTrue(comparison.roleSplit.headline.contains("AirPods Max"))
    }

    func testDetectsDeskFocusVsQuickWearsAndNormalizesImbalancedHours() {
        let now = date(2026, 6, 20, hour: 20)
        // Heavy desk pair: 10 sessions of 90m starting 13:00 (900m total)
        let deskSessions = (1...10).map { day in
            WearSession(start: date(2026, 6, day, hour: 13), minutes: 90, averageDecibels: 65, peakDecibels: 70, isEstimated: false)
        }
        // Sparse quick-wear pair: 1 single-day 15m session at 20:00 (15m total — 60x smaller!)
        let sparseSessions = [
            WearSession(start: date(2026, 6, 18, hour: 20), minutes: 15, averageDecibels: 66, peakDecibels: 69, isEstimated: false)
        ]

        let cardA = makeCard(id: "desk", nickname: "Studio", model: "AirPods Max", modelKey: .airpodsMax, lifetimeMinutes: 900)
        let cardB = makeCard(id: "quick", nickname: "Gym", model: "Beats Fit Pro", modelKey: .beatsEarbuds, lifetimeMinutes: 15)
        let dossierA = makeDossier(id: "desk", nickname: "Studio", model: "AirPods Max", sessions: deskSessions, now: now)
        let dossierB = makeDossier(id: "quick", nickname: "Gym", model: "Beats Fit Pro", sessions: sparseSessions, now: now)

        let comparison = PairComparison(
            firstCard: cardA, firstName: "Studio", firstDossier: dossierA,
            secondCard: cardB, secondName: "Gym", secondDossier: dossierB,
            period: .all
        )

        XCTAssertEqual(comparison.first.role, .deskFocus)
        XCTAssertEqual(comparison.second.role, .quickWears)
        // Both pairs reach 1.0 at their own peak hour despite 60x volume difference.
        XCTAssertEqual(comparison.first.normalizedHours.max() ?? 0, 1.0, accuracy: 0.001)
        XCTAssertEqual(comparison.second.normalizedHours.max() ?? 0, 1.0, accuracy: 0.001)
        XCTAssertEqual(comparison.first.hourShares.reduce(0, +), 1.0, accuracy: 0.001)
        XCTAssertEqual(comparison.second.hourShares.reduce(0, +), 1.0, accuracy: 0.001)
        XCTAssertEqual(comparison.second.activeDays, 1)
    }

    func testHandlesEmptyPeriodAndRetiredPairGracefully() {
        let now = date(2026, 6, 20, hour: 20)
        let oldSessions = [
            WearSession(start: date(2026, 2, 10, hour: 9), minutes: 40, averageDecibels: 70, peakDecibels: 75, isEstimated: false)
        ]
        let recentSessions = [
            WearSession(start: date(2026, 6, 19, hour: 9), minutes: 50, averageDecibels: 68, peakDecibels: 72, isEstimated: false)
        ]

        let cardOld = makeCard(id: "old", nickname: "AirPods 4", model: "AirPods 4")
        let cardNew = makeCard(id: "new", nickname: "AirPods Pro", model: "AirPods Pro 2")
        let dossierOld = makeDossier(id: "old", nickname: "AirPods 4", model: "AirPods 4", sessions: oldSessions, now: now)
        let dossierNew = makeDossier(id: "new", nickname: "AirPods Pro", model: "AirPods Pro 2", sessions: recentSessions, now: now)

        let weekly = PairComparison(
            firstCard: cardOld, firstName: "AirPods 4", firstDossier: dossierOld,
            secondCard: cardNew, secondName: "AirPods Pro", secondDossier: dossierNew,
            period: .week
        )

        XCTAssertFalse(weekly.first.hasListening)
        XCTAssertTrue(weekly.second.hasListening)
        XCTAssertEqual(weekly.first.role, .quietPeriod)
        XCTAssertNil(weekly.roleSplit.rhythmOverlap)
        XCTAssertNil(weekly.decibelDelta)
        XCTAssertFalse(weekly.first.grade.hasRecentData)
        XCTAssertTrue(weekly.second.grade.hasRecentData)
        XCTAssertEqual(weekly.defaultHighlightedHour, 9)

        let allTime = PairComparison(
            firstCard: cardOld, firstName: "AirPods 4", firstDossier: dossierOld,
            secondCard: cardNew, secondName: "AirPods Pro", secondDossier: dossierNew,
            period: .all
        )
        XCTAssertTrue(allTime.first.hasListening)
        XCTAssertEqual(allTime.roleSplit.rhythmOverlap ?? 0, 1.0, accuracy: 0.001)
    }

    func testDisplayNamesDisambiguatesDuplicateNicknamesAndIdenticalModels() {
        let unique = makeCard(id: "u", nickname: "Studio Max", model: "AirPods Max", serial: 1, modelKey: .airpodsMax)
        let dupModelA = makeCard(id: "a", nickname: "My AirPods", model: "AirPods Pro 2", serial: 1, modelKey: .airpodsPro)
        let dupModelB = makeCard(id: "b", nickname: "My AirPods", model: "AirPods 4", serial: 2, modelKey: .airpods4)
        let sameModelA = makeCard(id: "c", nickname: "Work", model: "AirPods Pro 2", serial: 3, modelKey: .airpodsPro)
        let sameModelB = makeCard(id: "d", nickname: "Work", model: "AirPods Pro 2", serial: 4, modelKey: .airpodsPro)

        let names = PairComparison.displayNames(for: [unique, dupModelA, dupModelB, sameModelA, sameModelB], isSampleData: false)
        XCTAssertEqual(names["u"], "Studio Max")
        XCTAssertEqual(names["a"], "My AirPods · AirPods Pro 2")
        XCTAssertEqual(names["b"], "My AirPods · AirPods 4")
        XCTAssertNotEqual(names["c"], names["d"])
        XCTAssertTrue(names["c"]?.contains("#3") == true)
        XCTAssertTrue(names["d"]?.contains("#4") == true)
    }

    func testUnmodeledGenericPairBuildsDossierForComparison() throws {
        let now = date(2026, 6, 20, hour: 18)
        let apple = DeviceDescriptor(name: "AirPods Pro", model: "0x2024", localIdentifier: "apple-1")
        let sony = DeviceDescriptor(name: "WH-1000XM5", model: "Sony", localIdentifier: "sony-1")
        var aggregate = ListeningAggregate()
        aggregate.ingest([
            RawListeningSample(start: date(2026, 6, 19, hour: 8), end: date(2026, 6, 19, hour: 9), decibels: 72, device: apple),
            RawListeningSample(start: date(2026, 6, 19, hour: 22), end: date(2026, 6, 19, hour: 23), decibels: 64, device: sony),
        ], now: now, calendar: utcCalendar)

        let snapshot = LibrarySnapshot(aggregate: aggregate, now: now, calendar: utcCalendar)
        let modeled = try XCTUnwrap(snapshot.cards(now: now, calendar: utcCalendar).first)
        let unmodeled = try XCTUnwrap(snapshot.genericCards(now: now, calendar: utcCalendar).first)
        let dossierA = try XCTUnwrap(snapshot.dossier(forCardID: modeled.id, now: now, calendar: utcCalendar))
        let dossierB = try XCTUnwrap(snapshot.dossier(forCardID: unmodeled.id, now: now, calendar: utcCalendar))

        let comparison = PairComparison(
            firstCard: modeled, firstName: modeled.nickname, firstDossier: dossierA,
            secondCard: unmodeled, secondName: unmodeled.nickname, secondDossier: dossierB,
            period: .all
        )
        XCTAssertEqual(comparison.first.totalMinutes, 60, accuracy: 0.01)
        XCTAssertEqual(comparison.second.totalMinutes, 60, accuracy: 0.01)
        XCTAssertEqual(comparison.first.role, .commute)
        XCTAssertEqual(comparison.second.role, .lateNight)
    }
}
