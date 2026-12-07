import SwiftUI
import UIKit
import Vision
import XCTest
@testable import Earprint

final class PurchaseCostTests: XCTestCase {

    private var utcCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }

    private func makeDate(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        utcCalendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private func makeHardware() -> DossierHardware {
        DossierHardware(
            deviceName: "AirPods Pro 2",
            manufacturer: "Apple Inc.",
            productID: "0x2024",
            modelName: "AirPods Pro 2 · USB-C",
            hardwareVersion: nil,
            firmwareVersion: nil,
            sourceName: "iPhone",
            sourceBundleID: "com.apple.health"
        )
    }

    private func makeCard(id: String = "pro2", aliasIDs: [String] = [], lifetimeMinutes: Double = 24_000) -> HeadphoneCard {
        HeadphoneCard(
            id: id,
            nickname: "AirPods Pro 2",
            model: "AirPods Pro 2 · USB-C",
            symbol: "airpodspro",
            lifetimeMinutes: lifetimeMinutes,
            sessions: 400,
            longestMinutes: 195,
            averageDecibels: 65,
            firstMet: "2025.03.12",
            lastUsed: "today",
            serial: 1,
            grid: ListeningGrid(
                minutes: Array(repeating: Array(repeating: 15, count: 24), count: 28),
                decibels: Array(repeating: Array(repeating: 65, count: 24), count: 28)
            ),
            modelKey: .airpodsPro,
            kind: HeadphoneModelKey.airpodsPro.kind,
            aliasIDs: aliasIDs
        )
    }

    private func makeDossier(
        sessions: [WearSession],
        retirement: DeviceRetirement? = nil,
        now: Date
    ) -> DeviceDossier {
        DeviceDossier(
            id: "pro2",
            nickname: "AirPods Pro 2",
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

    // MARK: - Serialization, Backward Compatibility, & Persistence

    @MainActor
    func testSerializationBackwardCompatibilityAndReset() throws {
        // Legacy payload without purchase keys decodes cleanly.
        let legacyJSON = #"{"proFoil":"goldBullion","engravedTitle":"Studio","customSerial":"PRO-01"}"#
        let decodedLegacy = try JSONDecoder().decode(CardCustomization.self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(decodedLegacy.proFoil, .goldBullion)
        XCTAssertEqual(decodedLegacy.engravedTitle, "Studio")
        XCTAssertEqual(decodedLegacy.customSerial, "PRO-01")
        XCTAssertNil(decodedLegacy.purchasePrice)
        XCTAssertNil(decodedLegacy.purchaseCurrencyCode)
        XCTAssertNil(decodedLegacy.purchaseDate)

        // Round-trip persistence in SlabCustomizationStore + alias inheritance + clearing.
        let suite = "PurchaseCostTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let purchaseDay = makeDate(2025, 3, 12, hour: 0)
        let store = SlabCustomizationStore(defaults: defaults)
        store.update(
            cardID: "old-id",
            customization: CardCustomization(
                purchasePrice: 249.994,
                purchaseCurrencyCode: " usd ",
                purchaseDate: purchaseDay
            )
        )

        let reloaded = SlabCustomizationStore(defaults: defaults)
        let saved = reloaded.customization(for: "old-id")
        XCTAssertEqual(saved.purchasePrice, 249.99)
        XCTAssertEqual(saved.purchaseCurrencyCode, "USD")
        XCTAssertEqual(saved.purchaseDate, purchaseDay)

        // Merged card inherits saved metadata via aliasIDs.
        let mergedCard = makeCard(id: "merged-id", aliasIDs: ["old-id"])
        XCTAssertEqual(reloaded.customization(for: mergedCard).purchasePrice, 249.99)

        // Updating merged card migrates entry to canonical ID and removes stale alias entry.
        reloaded.update(
            for: mergedCard,
            customization: CardCustomization(purchasePrice: 199, purchaseCurrencyCode: "USD", purchaseDate: purchaseDay)
        )
        let afterUpdate = SlabCustomizationStore(defaults: defaults)
        XCTAssertEqual(afterUpdate.customization(for: mergedCard).purchasePrice, 199)
        XCTAssertEqual(afterUpdate.customization(for: "old-id"), CardCustomization())

        // Clearing via merged card removes BOTH canonical and alias-inherited entries (never resurrects!).
        afterUpdate.update(
            cardID: "old-id",
            customization: CardCustomization(purchasePrice: 299, purchaseCurrencyCode: "USD")
        )
        afterUpdate.reset(cardID: "merged-id")
        XCTAssertEqual(afterUpdate.customization(for: mergedCard).purchasePrice, 299)
        afterUpdate.update(for: mergedCard, customization: CardCustomization())
        let cleared = SlabCustomizationStore(defaults: defaults)
        XCTAssertEqual(cleared.customization(for: mergedCard), CardCustomization())
        XCTAssertEqual(cleared.customization(for: "old-id"), CardCustomization())
    }

    func testNonProUserCanSaveEditAndClearPurchaseMetadataWithoutPaywall() {
        let free = ProAccessSnapshot.free
        let empty = CardCustomization()
        let withPurchase = CardCustomization(
            purchasePrice: 249,
            purchaseCurrencyCode: "USD",
            purchaseDate: makeDate(2025, 3, 12)
        )
        let editedPurchase = CardCustomization(
            purchasePrice: 199,
            purchaseCurrencyCode: "EUR",
            purchaseDate: makeDate(2025, 4, 1)
        )

        // Adding, editing, and clearing purchase metadata must NEVER trigger a Pro paywall.
        XCTAssertNil(CustomizeSlabSheet.requiredPaywallFeature(original: empty, updated: withPurchase, proAccess: free))
        XCTAssertNil(CustomizeSlabSheet.requiredPaywallFeature(original: withPurchase, updated: editedPurchase, proAccess: free))
        XCTAssertNil(CustomizeSlabSheet.requiredPaywallFeature(original: editedPurchase, updated: empty, proAccess: free))

        // Pro foil / engraving edits still gate cleanly for non-Pro users.
        var withFoil = withPurchase
        withFoil.proFoil = .goldBullion
        XCTAssertEqual(CustomizeSlabSheet.requiredPaywallFeature(original: withPurchase, updated: withFoil, proAccess: free), .foilShaders)

        var withEngraving = withPurchase
        withEngraving.engravedTitle = "Studio"
        XCTAssertEqual(CustomizeSlabSheet.requiredPaywallFeature(original: withPurchase, updated: withEngraving, proAccess: free), .slabEngraving)
    }

    func testCurrencyDefaultsFormattingAndEditableRoundTrip() {
        // Regionless zh-Hans maps to CNY; explicit regional locales use their own currency.
        XCTAssertEqual(
            PurchaseCostMetrics.defaultCurrencyCode(for: Locale(identifier: "zh-Hans"), systemLocale: Locale(identifier: "en_US")),
            "CNY"
        )
        XCTAssertEqual(
            PurchaseCostMetrics.defaultCurrencyCode(for: Locale(identifier: "en_SG"), systemLocale: Locale(identifier: "en_US")),
            "SGD"
        )
        XCTAssertEqual(
            PurchaseCostMetrics.defaultCurrencyCode(for: Locale(identifier: "en_US"), systemLocale: Locale(identifier: "en_US")),
            "USD"
        )

        let codes = PurchaseCostMetrics.selectableCurrencyCodes(for: Locale(identifier: "zh-Hans"), including: "EUR")
        XCTAssertEqual(codes.first, "EUR")
        XCTAssertEqual(codes.dropFirst().first, "CNY")
        XCTAssertEqual(Set(codes).count, codes.count)

        // Zero-decimal currency (JPY) and compactWhole formatting
        let jpy = PurchaseCostMetrics.formatCurrency(39800, currencyCode: "JPY", locale: Locale(identifier: "ja_JP"), compactWhole: true)
        XCTAssertTrue(jpy.contains("39,800") && !jpy.contains("."), "Unexpected JPY format: \(jpy)")

        let usdCompact = PurchaseCostMetrics.formatCurrency(249.0, currencyCode: "USD", locale: Locale(identifier: "en_US"), compactWhole: true)
        XCTAssertEqual(usdCompact, "$249")
        let usdRate = PurchaseCostMetrics.formatCurrency(0.62, currencyCode: "USD", locale: Locale(identifier: "en_US"))
        XCTAssertEqual(usdRate, "$0.62")

        // Locale-aware editable price round-trip (EN dot vs DE comma)
        let enUS = Locale(identifier: "en_US")
        let deDE = Locale(identifier: "de_DE")
        XCTAssertEqual(PurchaseCostMetrics.formatEditablePrice(249.0, locale: enUS), "249")
        XCTAssertEqual(PurchaseCostMetrics.formatEditablePrice(249.5, locale: enUS), "249.50")
        let deEditable = PurchaseCostMetrics.formatEditablePrice(249.5, locale: deDE)
        XCTAssertEqual(deEditable, "249,50")
        XCTAssertEqual(PurchaseCostMetrics.parsePrice(deEditable, locale: deDE), 249.5)
    }

    // MARK: - Sanitization & Parsing

    func testSanitizationAndPriceParsing() {
        let invalidPrices: [Double] = [0, -1, -249.5, .nan, .infinity, -.infinity, 0.001]
        for bad in invalidPrices {
            let clean = CardCustomization(purchasePrice: bad, purchaseCurrencyCode: "USD").sanitized
            XCTAssertNil(clean.purchasePrice, "Expected nil price for \(bad)")
            XCTAssertNil(clean.purchaseCurrencyCode, "Currency code should clear when price is invalid")
        }

        let capped = CardCustomization(purchasePrice: 9_999_999, purchaseCurrencyCode: " cny ").sanitized
        XCTAssertEqual(capped.purchasePrice, CardCustomization.maxPurchasePrice)
        XCTAssertEqual(capped.purchaseCurrencyCode, "CNY")

        XCTAssertNil(CardCustomization(purchasePrice: 100, purchaseCurrencyCode: "US").sanitized.purchaseCurrencyCode)
        XCTAssertNil(CardCustomization(purchasePrice: 100, purchaseCurrencyCode: "123").sanitized.purchaseCurrencyCode)
        XCTAssertNil(CardCustomization(purchasePrice: 100, purchaseCurrencyCode: "$US").sanitized.purchaseCurrencyCode)

        // Date range sanitization rejects pre-2000 and far-future dates while keeping valid dates
        let tooOld = makeDate(1995, 1, 1)
        let farFuture = Date().addingTimeInterval(365 * 86_400)
        let validPast = makeDate(2025, 3, 12)
        XCTAssertNil(CardCustomization(purchaseDate: tooOld).sanitized.purchaseDate)
        XCTAssertNil(CardCustomization(purchaseDate: farFuture).sanitized.purchaseDate)
        XCTAssertEqual(CardCustomization(purchaseDate: validPast).sanitized.purchaseDate, validPast)

        // Price parser edge cases
        let enUS = Locale(identifier: "en_US")
        let deDE = Locale(identifier: "de_DE")
        XCTAssertEqual(PurchaseCostMetrics.parsePrice("249", locale: enUS), 249.0)
        XCTAssertEqual(PurchaseCostMetrics.parsePrice("249.99", locale: enUS), 249.99)
        XCTAssertEqual(PurchaseCostMetrics.parsePrice("$1,899", locale: enUS), 1899.0)
        XCTAssertEqual(PurchaseCostMetrics.parsePrice("¥1,899.50", locale: enUS), 1899.5)
        XCTAssertEqual(PurchaseCostMetrics.parsePrice("249,50", locale: deDE), 249.5)
        XCTAssertEqual(PurchaseCostMetrics.parsePrice("1.899", locale: deDE), 1899.0)
        XCTAssertNil(PurchaseCostMetrics.parsePrice("9999999", locale: enUS)) // Over maxPurchasePrice rejected with UI feedback
        XCTAssertNil(PurchaseCostMetrics.parsePrice("", locale: enUS))
        XCTAssertNil(PurchaseCostMetrics.parsePrice("0", locale: enUS))
        XCTAssertNil(PurchaseCostMetrics.parsePrice("-50", locale: enUS))
        XCTAssertNil(PurchaseCostMetrics.parsePrice("abc", locale: enUS))
        XCTAssertNil(PurchaseCostMetrics.parsePrice("12.34.56", locale: enUS))
    }

    // MARK: - Zero-Division, Period Math, Future Date, & Vaulted Cutoff

    func testZeroDivisionSubHourPeriodAndVaultedEdgeCases() {
        let now = makeDate(2026, 4, 15, hour: 12)
        let custom = CardCustomization(purchasePrice: 240, purchaseCurrencyCode: "USD", purchaseDate: makeDate(2026, 1, 1, hour: 0))

        // Zero listening minutes -> nil cost/hr (no division by zero or infinity)
        let emptyDossier = makeDossier(sessions: [], now: now)
        let emptySnap = PurchaseCostMetrics.snapshot(customization: custom, dossier: emptyDossier, period: .all)
        XCTAssertNotNil(emptySnap)
        XCTAssertNil(emptySnap?.lifetimeCostPerHour)
        XCTAssertNil(emptySnap?.periodCostPerHour)
        XCTAssertEqual(emptySnap?.daysOwned, 105) // Jan 1..Apr 15 inclusive (31+28+31+15 = 105)
        XCTAssertEqual(emptySnap?.costPerDayOwned ?? 0, 240.0 / 105.0, accuracy: 0.001)

        // Sub-hour listening (30 min = 0.5h) -> $240 / 0.5h = $480/hr
        let subHourDossier = makeDossier(
            sessions: [WearSession(start: makeDate(2026, 4, 15, hour: 9), minutes: 30, averageDecibels: 64, peakDecibels: 68, isEstimated: false)],
            now: now
        )
        let subHourSnap = PurchaseCostMetrics.snapshot(customization: custom, dossier: subHourDossier, period: .week)
        XCTAssertEqual(subHourSnap?.lifetimeCostPerHour ?? 0, 480.0, accuracy: 0.001)
        XCTAssertEqual(subHourSnap?.periodCostPerHour ?? 0, 480.0, accuracy: 0.001)

        // Multi-period: 120h (7200m) in Jan 2026 (outside Week/Month, inside Year/All) + 2h (120m) in last 7 days
        let multiSessions = [
            WearSession(start: makeDate(2026, 1, 10, hour: 10), minutes: 7200, averageDecibels: 65, peakDecibels: 70, isEstimated: false),
            WearSession(start: makeDate(2026, 4, 12, hour: 10), minutes: 120, averageDecibels: 65, peakDecibels: 70, isEstimated: false),
        ]
        let multiDossier = makeDossier(sessions: multiSessions, now: now)
        let weekSnap = PurchaseCostMetrics.snapshot(customization: custom, dossier: multiDossier, period: .week)!
        let allSnap = PurchaseCostMetrics.snapshot(customization: custom, dossier: multiDossier, period: .all)!
        XCTAssertEqual(weekSnap.periodCostPerHour ?? 0, 120.0, accuracy: 0.01) // $240 / 2h = $120/h
        XCTAssertEqual(allSnap.lifetimeCostPerHour ?? 0, 240.0 / 122.0, accuracy: 0.01)

        // Future purchase date -> daysOwned & costPerDayOwned are nil
        let futureCustom = CardCustomization(purchasePrice: 240, purchaseCurrencyCode: "USD", purchaseDate: makeDate(2026, 12, 1))
        let futureSnap = PurchaseCostMetrics.snapshot(customization: futureCustom, dossier: multiDossier, period: .all)!
        XCTAssertNil(futureSnap.daysOwned)
        XCTAssertNil(futureSnap.costPerDayOwned)

        // Vaulted pair freezes ownership days at retirement cutoff (Feb 10, 2026 -> 41 days from Jan 1, not 105)
        let retirement = DeviceRetirement(
            retiredDay: .init(date: makeDate(2026, 2, 10), calendar: utcCalendar),
            timeZoneIdentifier: "UTC",
            reason: .upgraded,
            farewellNote: "Served faithfully"
        )
        let vaultedDossier = makeDossier(sessions: multiSessions, retirement: retirement, now: now)
        let vaultedSnap = PurchaseCostMetrics.snapshot(customization: custom, dossier: vaultedDossier, period: .all)!
        XCTAssertTrue(vaultedSnap.isRetired)
        XCTAssertEqual(vaultedSnap.daysOwned, 41) // Jan 1..Feb 10 inclusive
        XCTAssertEqual(vaultedSnap.lifetimeCostPerHour ?? 0, 2.0, accuracy: 0.01) // $240 / 120h = $2.00/hr
    }

    // MARK: - Exported Posters & 3x Visual Snapshots

    @MainActor
    func testSharePostersIncludeCostWhenSetAndOmitWhenUnset() throws {
        let now = makeDate(2026, 4, 15, hour: 12)
        let retirement = DeviceRetirement(
            retiredDay: .init(date: makeDate(2026, 3, 20), calendar: utcCalendar),
            timeZoneIdentifier: "UTC",
            reason: .upgraded,
            farewellNote: "Every commute and late-night album."
        )
        let sessions = [
            WearSession(start: makeDate(2025, 3, 12, hour: 10), minutes: 12_000, averageDecibels: 64, peakDecibels: 69, isEstimated: false),
            WearSession(start: makeDate(2025, 9, 15, hour: 14), minutes: 12_000, averageDecibels: 65, peakDecibels: 70, isEstimated: false),
        ]
        let vaultedDossier = makeDossier(sessions: sessions, retirement: retirement, now: now)
        let card = makeCard(lifetimeMinutes: vaultedDossier.lifetimeMinutes)
        let color = DeviceColorOption.defaultOption(for: card.modelKey)

        let priced = CardCustomization(
            purchasePrice: 249,
            purchaseCurrencyCode: "USD",
            purchaseDate: makeDate(2025, 3, 12)
        )

        // Vault Farewell poster WITH price ($249 / 400h = $0.62/hr)
        let pricedPages = DossierShareRenderer.renderPages(
            card: card,
            dossier: vaultedDossier,
            period: .all,
            color: color,
            isSampleData: false,
            format: .simple,
            options: .default,
            customization: priced,
            scheme: .light,
            locale: Locale(identifier: "en_US"),
            scale: 3
        )
        XCTAssertEqual(pricedPages.count, 1)
        let pricedText = try recognizeText(in: pricedPages[0].uiImage, languages: ["en-US"]).joined(separator: " ")
        XCTAssertTrue(pricedText.contains("$0.62") && pricedText.contains("$249"), "Expected cost/hr and price in Farewell poster OCR: \(pricedText)")

        // Vault Farewell poster WITHOUT price -> omits cleanly
        let unpricedPages = DossierShareRenderer.renderPages(
            card: card,
            dossier: vaultedDossier,
            period: .all,
            color: color,
            isSampleData: false,
            format: .simple,
            options: .default,
            customization: nil,
            scheme: .light,
            locale: Locale(identifier: "en_US"),
            scale: 2
        )
        XCTAssertEqual(unpricedPages.count, 1)
        let unpricedText = try recognizeText(in: unpricedPages[0].uiImage, languages: ["en-US"]).joined(separator: " ")
        XCTAssertFalse(unpricedText.contains("/ hr"), "Unpriced poster must omit cost per hour: \(unpricedText)")

        // Export Farewell posters (Light EN, Dark EN, Light zh-Hans) when requested
        if let dir = ProcessInfo.processInfo.environment["EARPRINT_EXPORT_COST_SNAPSHOTS"], !dir.isEmpty {
            let baseURL = URL(fileURLWithPath: dir, isDirectory: true)
            try? pricedPages[0].pngData.write(to: baseURL.appendingPathComponent("earprint-cost-farewell-light.png"))

            let darkFarewell = DossierShareRenderer.renderPages(
                card: card, dossier: vaultedDossier, period: .all, color: color, isSampleData: false,
                format: .simple, options: .default, customization: priced, scheme: .dark,
                locale: Locale(identifier: "en_US"), scale: 3
            )
            try? darkFarewell.first?.pngData.write(to: baseURL.appendingPathComponent("earprint-cost-farewell-dark.png"))

            let zhPriced = CardCustomization(purchasePrice: 1899, purchaseCurrencyCode: "CNY", purchaseDate: makeDate(2025, 3, 12))
            let zhFarewell = DossierShareRenderer.renderPages(
                card: card, dossier: vaultedDossier, period: .all, color: color, isSampleData: false,
                format: .simple, options: .default, customization: zhPriced, scheme: .light,
                locale: Locale(identifier: "zh-Hans"), scale: 3
            )
            try? zhFarewell.first?.pngData.write(to: baseURL.appendingPathComponent("earprint-cost-farewell-zh.png"))
        }
    }

    @MainActor
    func testPurchaseCostViewsRenderCleanlyInLightDarkAndChinese() throws {
        let now = makeDate(2026, 4, 15, hour: 12)
        let sessions = [
            WearSession(start: makeDate(2025, 3, 12, hour: 10), minutes: 22_800, averageDecibels: 64, peakDecibels: 69, isEstimated: false),
            WearSession(start: makeDate(2026, 4, 2, hour: 10), minutes: 1_200, averageDecibels: 65, peakDecibels: 70, isEstimated: false),
        ]
        let dossier = makeDossier(sessions: sessions, now: now)
        let card = makeCard(lifetimeMinutes: dossier.lifetimeMinutes)

        let usdCustom = CardCustomization(purchasePrice: 249, purchaseCurrencyCode: "USD", purchaseDate: makeDate(2025, 3, 12))
        let cnyCustom = CardCustomization(purchasePrice: 1899, purchaseCurrencyCode: "CNY", purchaseDate: makeDate(2025, 3, 12))
        let usdSnap = PurchaseCostMetrics.snapshot(customization: usdCustom, dossier: dossier, period: .month, fallbackLocale: Locale(identifier: "en_US"))!
        let cnySnap = PurchaseCostMetrics.snapshot(customization: cnyCustom, dossier: dossier, period: .month, fallbackLocale: Locale(identifier: "zh-Hans"))!

        let lightCards = renderInWindow(
            ScrollView {
                VStack(spacing: 16) {
                    DossierPurchaseValueCard(
                        snapshot: usdSnap,
                        accent: DossierContrast.accentColor(rarity: dossier.rarity, proFoil: nil, colorScheme: .light),
                        calendar: utcCalendar,
                        onEdit: {}
                    )
                    ActivityPeriodCostStrip(
                        snapshot: usdSnap,
                        accent: DossierContrast.accentColor(rarity: dossier.rarity, proFoil: nil, colorScheme: .light)
                    )
                }
                .padding(18)
            }
            .background(DossierPalette.ink),
            colorScheme: .light,
            locale: Locale(identifier: "en_US"),
            height: 400
        )

        let darkCards = renderInWindow(
            ScrollView {
                VStack(spacing: 16) {
                    DossierPurchaseValueCard(
                        snapshot: usdSnap,
                        accent: DossierContrast.accentColor(rarity: dossier.rarity, proFoil: nil, colorScheme: .dark),
                        calendar: utcCalendar,
                        onEdit: {}
                    )
                    ActivityPeriodCostStrip(
                        snapshot: usdSnap,
                        accent: DossierContrast.accentColor(rarity: dossier.rarity, proFoil: nil, colorScheme: .dark)
                    )
                }
                .padding(18)
            }
            .background(DossierPalette.ink),
            colorScheme: .dark,
            locale: Locale(identifier: "en_US"),
            height: 400
        )

        let zhCards = renderInWindow(
            ScrollView {
                VStack(spacing: 16) {
                    DossierPurchaseValueCard(
                        snapshot: cnySnap,
                        accent: DossierContrast.accentColor(rarity: dossier.rarity, proFoil: nil, colorScheme: .light),
                        calendar: utcCalendar,
                        onEdit: {}
                    )
                    ActivityPeriodCostStrip(
                        snapshot: cnySnap,
                        accent: DossierContrast.accentColor(rarity: dossier.rarity, proFoil: nil, colorScheme: .light)
                    )
                }
                .padding(18)
            }
            .background(DossierPalette.ink),
            colorScheme: .light,
            locale: Locale(identifier: "zh-Hans"),
            height: 400
        )

        // CustomizeSlabSheet preview with pre-populated purchase details
        let suite = "PurchaseCostTests.Sheet.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SlabCustomizationStore(defaults: defaults)
        store.update(cardID: card.id, customization: usdCustom)

        let lightSheet = renderInWindow(
            CustomizeSlabSheet(card: card, dossier: dossier)
                .environment(store),
            colorScheme: .light,
            locale: Locale(identifier: "en_US"),
            height: 852
        )
        let darkSheet = renderInWindow(
            CustomizeSlabSheet(card: card, dossier: dossier)
                .environment(store),
            colorScheme: .dark,
            locale: Locale(identifier: "en_US"),
            height: 852
        )
        store.update(cardID: card.id, customization: cnyCustom)
        let zhSheet = renderInWindow(
            CustomizeSlabSheet(card: card, dossier: dossier)
                .environment(store),
            colorScheme: .light,
            locale: Locale(identifier: "zh-Hans"),
            height: 852
        )

        if let dir = ProcessInfo.processInfo.environment["EARPRINT_EXPORT_COST_SNAPSHOTS"], !dir.isEmpty {
            let baseURL = URL(fileURLWithPath: dir, isDirectory: true)
            try? lightCards.pngData()?.write(to: baseURL.appendingPathComponent("earprint-cost-cards-light.png"))
            try? darkCards.pngData()?.write(to: baseURL.appendingPathComponent("earprint-cost-cards-dark.png"))
            try? zhCards.pngData()?.write(to: baseURL.appendingPathComponent("earprint-cost-cards-zh.png"))
            try? lightSheet.pngData()?.write(to: baseURL.appendingPathComponent("earprint-cost-sheet-light.png"))
            try? darkSheet.pngData()?.write(to: baseURL.appendingPathComponent("earprint-cost-sheet-dark.png"))
            try? zhSheet.pngData()?.write(to: baseURL.appendingPathComponent("earprint-cost-sheet-zh.png"))
        }

        let enText = try recognizeText(in: lightCards, languages: ["en-US"]).joined(separator: " ")
        XCTAssertTrue(enText.contains("Cost & Value"), "Missing Cost & Value header: \(enText)")
        XCTAssertTrue(enText.contains("$0.62"), "Missing lifetime cost/hr: \(enText)")
        XCTAssertTrue(enText.contains("$249"), "Missing purchase price: \(enText)")
        XCTAssertTrue(enText.contains("$12.45"), "Missing 30-day period cost/hr ($249 / 20h): \(enText)")

        let zhText = try recognizeText(in: zhCards, languages: ["zh-Hans", "en-US"]).joined(separator: " ")
        XCTAssertTrue(zhText.contains("成本与价值"), "Missing zh header: \(zhText)")
        XCTAssertTrue(zhText.contains("每小时成本"), "Missing zh cost/hr label: \(zhText)")
        XCTAssertFalse(zhText.contains("Cost & Value"), "Untranslated English leaked into zh-Hans: \(zhText)")
    }

    @MainActor
    private func renderInWindow<V: View>(
        _ view: V,
        colorScheme: ColorScheme,
        locale: Locale,
        height: CGFloat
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
