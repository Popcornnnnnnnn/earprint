import SwiftUI
import UIKit
import Vision
import XCTest
@testable import Earprint

@MainActor
final class CardCelebrationTests: XCTestCase {
    private func makeStore() throws -> (CardCelebrationStore, String) {
        let suite = "CardCelebrationTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        return (CardCelebrationStore(defaults: defaults, storageKey: "test.state"), suite)
    }

    private func cleanup(suite: String) {
        UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
    }

    private func makeCard(
        id: String,
        nickname: String = "AirPods Pro",
        model: String = "AirPods Pro 2 · USB-C",
        hours: Double,
        aliasIDs: [String] = [],
        modelKey: HeadphoneModelKey = .airpodsPro
    ) -> HeadphoneCard {
        HeadphoneCard(
            id: id,
            nickname: nickname,
            model: model,
            symbol: "airpodspro",
            lifetimeMinutes: hours * 60,
            sessions: max(1, Int(hours)),
            longestMinutes: 60,
            averageDecibels: 66,
            firstMet: "2026.01.01",
            lastUsed: "today",
            serial: 1,
            grid: ListeningGrid(minutes: Array(repeating: Array(repeating: 0, count: 24), count: 28),
                                decibels: Array(repeating: Array(repeating: 0, count: 24), count: 28)),
            modelKey: modelKey,
            kind: modelKey.kind,
            aliasIDs: aliasIDs
        )
    }

    func testInitialSyncEstablishesBaselineSilentlyIncludingEmptyArchive() throws {
        let (store, suite) = try makeStore()
        defer { cleanup(suite: suite) }

        let initialCards = [
            makeCard(id: "pro", hours: 180),
            makeCard(id: "max", nickname: "AirPods Max", model: "AirPods Max", hours: 40, modelKey: .airpodsMax),
        ]

        // Sample data, loading state, or uncompleted initial sync never seed baseline.
        store.reconcile(cards: initialCards, isSampleData: true)
        store.reconcile(cards: initialCards, isSampleData: false, isLoading: true)
        store.reconcile(cards: initialCards, isSampleData: false, isLoading: false, hasCompletedSync: false)
        XCTAssertFalse(store.hasBaseline)
        XCTAssertTrue(store.pendingCelebrations.isEmpty)

        // First real completed sync with 0 cards seeds an empty baseline so the first-ever card celebrates later.
        store.reconcile(cards: [], isSampleData: false, isLoading: false, hasCompletedSync: true)
        XCTAssertTrue(store.hasBaseline)
        XCTAssertTrue(store.pendingCelebrations.isEmpty)

        store.reconcile(cards: [makeCard(id: "first", hours: 1)], isSampleData: false, hasCompletedSync: true)
        XCTAssertEqual(store.pendingCelebrations.count, 1)
        XCTAssertEqual(store.currentCelebration?.kind, .minted)
    }

    func testSubsequentSyncDetectsTierPromotionAndNewMintWithoutDuplicates() throws {
        let (store, suite) = try makeStore()
        defer { cleanup(suite: suite) }

        let baseline = [makeCard(id: "pro", hours: 118)] // silver (25..<120h)
        store.reconcile(cards: baseline, isSampleData: false)
        XCTAssertTrue(store.pendingCelebrations.isEmpty)

        let grown = [
            makeCard(id: "pro", hours: 121),
            makeCard(id: "buds", nickname: "Beats Fit Pro", model: "Beats Fit Pro", hours: 3, modelKey: .beatsEarbuds),
        ]
        store.reconcile(cards: grown, isSampleData: false)
        XCTAssertEqual(store.pendingCelebrations.count, 2)
        XCTAssertEqual(store.currentCelebration?.cardID, "pro")
        XCTAssertEqual(store.currentCelebration?.kind, .tierUp(from: .silver, to: .sapphire))

        // Identical reconcile never duplicates.
        store.reconcile(cards: grown, isSampleData: false)
        XCTAssertEqual(store.pendingCelebrations.count, 2)

        let batch = store.dequeuePendingBatch()
        XCTAssertEqual(batch.count, 2)
        XCTAssertTrue(store.pendingCelebrations.isEmpty)

        // Reloading from persistence does not re-trigger.
        let reloaded = CardCelebrationStore(defaults: try XCTUnwrap(UserDefaults(suiteName: suite)), storageKey: "test.state")
        reloaded.reconcile(cards: grown, isSampleData: false)
        XCTAssertTrue(reloaded.pendingCelebrations.isEmpty)
    }

    func testPairMergeDoesNotManufactureTierUpAndSplitAllowsFuturePromotion() throws {
        let (store, suite) = try makeStore()
        defer { cleanup(suite: suite) }

        // Two separate silver cards (80h each).
        let cardA = makeCard(id: "a", hours: 80)
        let cardB = makeCard(id: "b", hours: 80)
        store.reconcile(cards: [cardA, cardB], isSampleData: false)
        XCTAssertTrue(store.pendingCelebrations.isEmpty)

        // Merging A + B sums hours to 160h (sapphire), but membership merged -> must NOT fire false tier-up.
        let merged = makeCard(id: "a", hours: 160, aliasIDs: ["b"])
        store.reconcile(cards: [merged], isSampleData: false)
        XCTAssertTrue(store.pendingCelebrations.isEmpty)
        XCTAssertEqual(store.highestSeenTier(for: merged), .sapphire)

        // Splitting back to A (80h, silver) lowers A's high-water mark so future real growth to 125h can celebrate.
        store.reconcile(cards: [cardA, cardB], isSampleData: false)
        XCTAssertTrue(store.pendingCelebrations.isEmpty)
        XCTAssertEqual(store.highestSeenTier(for: cardA), .silver)

        let genuinelyGrownA = makeCard(id: "a", hours: 125)
        store.reconcile(cards: [genuinelyGrownA, cardB], isSampleData: false)
        XCTAssertEqual(store.pendingCelebrations.count, 1)
        XCTAssertEqual(store.currentCelebration?.kind, .tierUp(from: .silver, to: .sapphire))
    }

    func testRetiredCardTierUpAndMintAreSuppressed() throws {
        let (store, suite) = try makeStore()
        defer { cleanup(suite: suite) }

        let vaulted = makeCard(id: "vaulted", nickname: "Old Pair", hours: 115)
        store.reconcile(cards: [vaulted], isSampleData: false)

        let promotedRetired = makeCard(id: "vaulted", nickname: "Old Pair", hours: 130)
        let newRetired = makeCard(id: "vaulted-2", nickname: "Older Pair", hours: 10)
        store.reconcile(
            cards: [promotedRetired, newRetired],
            isSampleData: false,
            retiredCardIDs: ["vaulted", "vaulted-2"]
        )
        XCTAssertTrue(store.pendingCelebrations.isEmpty)
    }

    func testRendersTierUpAndMintCelebrationSheets() throws {
        let exportDir = ProcessInfo.processInfo.environment["EARPRINT_EXPORT_CELEBRATION_SNAPSHOTS"]
            .flatMap { val -> URL? in
                guard !val.isEmpty, val != "0" else { return nil }
                return val == "1" ? FileManager.default.temporaryDirectory : URL(fileURLWithPath: val)
            }
        let proCard = makeCard(id: "pro", nickname: "AirPods Pro 2", model: "AirPods Pro 2 · USB-C", hours: 402.5)
        let budsCard = makeCard(id: "buds", nickname: "Beats Fit Pro", model: "Beats Fit Pro", hours: 2.5, modelKey: .beatsEarbuds)
        let tierUp = CardCelebration.tierUp(card: proCard, from: .sapphire, to: .platinum)
        let minted = CardCelebration.minted(card: budsCard)
        let batch = [tierUp, minted]
        let cardsByID = [proCard.id: proCard, budsCard.id: budsCard]

        let configs: [(name: String, items: [CardCelebration], style: UIUserInterfaceStyle, locale: Locale)] = [
            ("light", batch, .light, Locale(identifier: "en")),
            ("dark", batch, .dark, Locale(identifier: "en")),
            ("zh", batch, .light, Locale(identifier: "zh-Hans")),
            ("mint", [minted], .light, Locale(identifier: "en")),
        ]
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let previousKeyWindow = scene?.windows.first(where: \.isKeyWindow)
        defer { previousKeyWindow?.makeKeyAndVisible() }

        for cfg in configs {
            let root = CardCelebrationSheet(
                celebrations: cfg.items,
                cardForID: { cardsByID[$0] },
                onInspectCard: { _ in },
                onDismiss: {}
            )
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
            RunLoop.current.run(until: Date().addingTimeInterval(0.4))
            host.view.layoutIfNeeded()

            let renderer = UIGraphicsImageRenderer(bounds: window.bounds)
            let image = renderer.image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            window.isHidden = true
            window.rootViewController = nil
            window.windowScene = nil

            XCTAssertGreaterThan(image.size.width, 300)
            if let cgImage = image.cgImage, cfg.name == "light" || cfg.name == "zh" || cfg.name == "mint" {
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                request.recognitionLanguages = cfg.name == "zh" ? ["zh-Hans", "en-US"] : ["en-US"]
                try VNImageRequestHandler(cgImage: cgImage).perform([request])
                let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
                let joined = lines.joined(separator: " ")
                switch cfg.name {
                case "light":
                    XCTAssertTrue(joined.contains("TIER UP"), "Expected TIER UP, got: \(lines)")
                    XCTAssertTrue(joined.contains("DEEP COBALT"), "Expected DEEP COBALT pill, got: \(lines)")
                    XCTAssertTrue(joined.contains("2026.01.01"), "Expected untruncated card footer date, got: \(lines)")
                    XCTAssertTrue(joined.contains("View Card"), "Expected View Card CTA, got: \(lines)")
                case "zh":
                    XCTAssertTrue(joined.contains("稀有度晋升"), "Expected zh-Hans eyebrow, got: \(lines)")
                    XCTAssertTrue(joined.contains("晋升至深钴蓝"), "Expected tight zh-Hans headline, got: \(lines)")
                    XCTAssertTrue(joined.contains("查看卡片"), "Expected zh-Hans CTA, got: \(lines)")
                case "mint":
                    XCTAssertTrue(joined.contains("New Card Minted"), "Expected mint headline, got: \(lines)")
                    XCTAssertTrue(joined.contains("Starting tier"), "Expected mint summary row, got: \(lines)")
                default:
                    break
                }
            }
            if let exportDir, let data = image.pngData() {
                try data.write(to: exportDir.appendingPathComponent("earprint-celebration-\(cfg.name).png"))
            }
        }
    }
}
