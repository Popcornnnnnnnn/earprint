import SwiftUI
import UIKit
import Vision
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
        // Late-night pair: after-midnight 01:00 wears (60m each, 62 dB) verifying 22:00–04:00 midnight wrap.
        let nightSessions = (1...5).map { day in
            WearSession(start: date(2026, 6, day, hour: 1), minutes: 60, averageDecibels: 62, peakDecibels: 66, isEstimated: false)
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

    func testUniformDayClassifiesAsAllDayNotLateNight() {
        let now = date(2026, 6, 15, hour: 23, minute: 59)
        // One 30m session in every single hour of the day (uniform 24h distribution).
        let uniformSessions = (0..<24).map { hour in
            WearSession(start: date(2026, 6, 10, hour: hour), minutes: 30, averageDecibels: 66, peakDecibels: 70, isEstimated: false)
        }
        // Early-morning 05:00 listening should NOT be classified as late-night (night band is 22:00–04:00).
        let earlyMorningSessions = [
            WearSession(start: date(2026, 6, 10, hour: 5), minutes: 35, averageDecibels: 66, peakDecibels: 70, isEstimated: false)
        ]

        let cardA = makeCard(id: "u", nickname: "All Day", model: "AirPods Pro 2")
        let cardB = makeCard(id: "e", nickname: "Early", model: "AirPods 4", modelKey: .airpods4)
        let dossierA = makeDossier(id: "u", nickname: "All Day", model: "AirPods Pro 2", sessions: uniformSessions, now: now)
        let dossierB = makeDossier(id: "e", nickname: "Early", model: "AirPods 4", sessions: earlyMorningSessions, now: now)

        let comparison = PairComparison(
            firstCard: cardA, firstName: "All Day", firstDossier: dossierA,
            secondCard: cardB, secondName: "Early", secondDossier: dossierB,
            period: .all
        )
        XCTAssertEqual(comparison.first.role, .allDay)
        XCTAssertEqual(comparison.second.role, .allDay)
    }

    func testPeakCombinedHourWeightsAbsoluteMinutesNotSparseShares() {
        let now = date(2026, 6, 20, hour: 20)
        // Heavy pair: 300 minutes split across 09:00 (200m) and 14:00 (100m).
        let heavySessions = [
            WearSession(start: date(2026, 6, 10, hour: 9), minutes: 60, averageDecibels: 68, peakDecibels: 72, isEstimated: false),
            WearSession(start: date(2026, 6, 11, hour: 9), minutes: 60, averageDecibels: 68, peakDecibels: 72, isEstimated: false),
            WearSession(start: date(2026, 6, 12, hour: 9), minutes: 80, averageDecibels: 68, peakDecibels: 72, isEstimated: false),
            WearSession(start: date(2026, 6, 13, hour: 14), minutes: 100, averageDecibels: 68, peakDecibels: 72, isEstimated: false),
        ]
        // Sparse pair: single 5-minute session at 03:00 (100% of its own share, but only 5 minutes).
        let sparseSessions = [
            WearSession(start: date(2026, 6, 14, hour: 3), minutes: 5, averageDecibels: 64, peakDecibels: 66, isEstimated: false)
        ]

        let cardA = makeCard(id: "heavy", nickname: "Daily", model: "AirPods Pro 2")
        let cardB = makeCard(id: "sparse", nickname: "Spare", model: "AirPods 4", modelKey: .airpods4)
        let dossierA = makeDossier(id: "heavy", nickname: "Daily", model: "AirPods Pro 2", sessions: heavySessions, now: now)
        let dossierB = makeDossier(id: "sparse", nickname: "Spare", model: "AirPods 4", sessions: sparseSessions, now: now)

        let comparison = PairComparison(
            firstCard: cardA, firstName: "Daily", firstDossier: dossierA,
            secondCard: cardB, secondName: "Spare", secondDossier: dossierB,
            period: .all
        )
        // Combined absolute peak must be 09:00 (180m in the 09:00 hour bin), not 03:00 (5m).
        XCTAssertEqual(comparison.defaultHighlightedHour, 9)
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

    func testHandlesOneEmptyAndBothEmptyPeriodsGracefully() {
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

        // Both pairs empty in `.week`: no peak hour, no dB delta, no overlap.
        let bothEmpty = PairComparison(
            firstCard: cardOld, firstName: "AirPods 4", firstDossier: dossierOld,
            secondCard: cardNew, secondName: "AirPods Pro", secondDossier: dossierOld,
            period: .week
        )
        XCTAssertNil(bothEmpty.defaultHighlightedHour)
        XCTAssertNil(bothEmpty.decibelDelta)
        XCTAssertNil(bothEmpty.roleSplit.rhythmOverlap)
        XCTAssertEqual(bothEmpty.first.role, .quietPeriod)
        XCTAssertEqual(bothEmpty.second.role, .quietPeriod)

        let allTime = PairComparison(
            firstCard: cardOld, firstName: "AirPods 4", firstDossier: dossierOld,
            secondCard: cardNew, secondName: "AirPods Pro", secondDossier: dossierNew,
            period: .all
        )
        XCTAssertTrue(allTime.first.hasListening)
        XCTAssertEqual(allTime.roleSplit.rhythmOverlap ?? 0, 1.0, accuracy: 0.001)
    }

    func testDisplayNamesDisambiguatesDuplicateNicknamesAndSampleData() {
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

        let sampleNames = PairComparison.displayNames(for: [unique, sameModelA, sameModelB], isSampleData: true)
        XCTAssertEqual(sampleNames["u"], "AirPods Max")
        XCTAssertTrue(sampleNames["c"]?.contains("#3") == true)
        XCTAssertTrue(sampleNames["d"]?.contains("#4") == true)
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

    @MainActor
    func testRendersVaultedFourDigitHoursStressLayouts() throws {
        let now = date(2026, 12, 7, hour: 19)
        let suite = "PairComparisonTests.Stress.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let lifecycle = DeviceLifecycleStore(defaults: defaults)

        let cardA = makeCard(
            id: "airpods-4-anc",
            nickname: "AirPods 4 (ANC)",
            model: "AirPods 4 (ANC)",
            serial: 1,
            modelKey: .airpods4,
            lifetimeMinutes: 82_462 // 1,374h 22m
        )
        let cardB = makeCard(
            id: "airpods-pro-2",
            nickname: "AirPods Pro 2 · USB-C",
            model: "AirPods Pro 2 · USB-C",
            serial: 2,
            modelKey: .airpodsPro,
            lifetimeMinutes: 33_514 // 558h 34m
        )

        let retirement = DeviceRetirement(
            retiredAt: date(2026, 11, 20),
            reason: .upgraded,
            calendar: utcCalendar
        )
        lifecycle.saveRetirement(retirement, for: cardA)

        // Generate realistic sessions totaling ~1,374h 22m for A (before retirement) and ~558h 34m for B.
        let sessionsA: [WearSession] = (0..<500).map { i in
            let dayOffset = -(i + 20)
            let day = utcCalendar.date(byAdding: .day, value: dayOffset, to: now)!
            let hour = [8, 9, 14, 18, 20, 21][i % 6]
            let start = utcCalendar.date(bySettingHour: hour, minute: 0, second: 0, of: day) ?? day
            let mins = i == 0 ? 162.0 : 164.93
            return WearSession(start: start, minutes: mins, averageDecibels: 61, peakDecibels: 68, isEstimated: false)
        }
        let sessionsB: [WearSession] = (0..<300).map { i in
            let dayOffset = -i
            let day = utcCalendar.date(byAdding: .day, value: dayOffset, to: now)!
            let hour = [9, 13, 15, 20, 22, 23][i % 6]
            let start = utcCalendar.date(bySettingHour: hour, minute: 0, second: 0, of: day) ?? day
            let mins = i == 0 ? 114.0 : 111.71
            return WearSession(start: start, minutes: mins, averageDecibels: 59, peakDecibels: 65, isEstimated: false)
        }

        let dossierA = makeDossier(id: cardA.id, nickname: cardA.nickname, model: cardA.model, sessions: sessionsA, retirement: retirement, now: now)
        let dossierB = makeDossier(id: cardB.id, nickname: cardB.nickname, model: cardB.model, sessions: sessionsB, now: now)
        let dossiers = [cardA.id: dossierA, cardB.id: dossierB]

        let exportDir = ProcessInfo.processInfo.environment["EARPRINT_EXPORT_COMPARE_SNAPSHOTS"]
            .flatMap { val -> URL? in
                guard !val.isEmpty, val != "0" else { return nil }
                return val == "1" ? FileManager.default.temporaryDirectory : URL(fileURLWithPath: val)
            }
        let configs: [(name: String, style: UIUserInterfaceStyle, locale: Locale)] = [
            ("light", .light, Locale(identifier: "en")),
            ("dark", .dark, Locale(identifier: "en")),
            ("zh", .light, Locale(identifier: "zh-Hans")),
        ]

        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first
        let previousKeyWindow = scene?.windows.first(where: \.isKeyWindow)
        defer { previousKeyWindow?.makeKeyAndVisible() }

        for cfg in configs {
            let root = PairComparisonView(
                cards: [cardA, cardB],
                initialFirstID: cardA.id,
                isSampleData: false,
                dossierForCard: { card, _ in dossiers[card.id] }
            )
            .environment(lifecycle)
            .environment(\.locale, cfg.locale)
            .preferredColorScheme(cfg.style == .dark ? .dark : .light)

            let host = UIHostingController(rootView: root)
            host.overrideUserInterfaceStyle = cfg.style
            let window = scene.map { UIWindow(windowScene: $0) } ?? UIWindow(frame: CGRect(x: 0, y: 0, width: 393, height: 852))
            window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
            window.overrideUserInterfaceStyle = cfg.style
            window.rootViewController = host
            window.makeKeyAndVisible()
            host.view.frame = window.bounds
            host.view.setNeedsLayout()
            host.view.layoutIfNeeded()
            RunLoop.current.run(until: Date().addingTimeInterval(0.35))
            host.view.layoutIfNeeded()

            let renderer = UIGraphicsImageRenderer(bounds: window.bounds)
            let image = renderer.image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            window.isHidden = true
            window.rootViewController = nil
            window.windowScene = nil

            XCTAssertGreaterThan(image.size.width, 300)
            if cfg.name == "light", let cgImage = image.cgImage {
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                let handler = VNImageRequestHandler(cgImage: cgImage)
                try handler.perform([request])
                let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
                let joined = lines.joined(separator: " ")
                XCTAssertTrue(joined.contains("Vaulted"), "Expected Vaulted badge in rendered header, got: \(lines)")
                XCTAssertTrue(joined.contains("1,374h"), "Expected full 4-digit duration in rendered header, got: \(lines)")
                XCTAssertTrue(joined.contains("USB-C"), "Expected untruncated AirPods Pro 2 · USB-C in rendered header, got: \(lines)")
            }
            if let exportDir, let data = image.pngData() {
                try data.write(to: exportDir.appendingPathComponent("earprint-compare-stress-\(cfg.name).png"))
            }
        }
    }
}
