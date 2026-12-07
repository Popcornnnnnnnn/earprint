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

    func testInitialSyncEstablishesBaselineSilently() throws {
        let (store, suite) = try makeStore()
        defer { cleanup(suite: suite) }

        let initialCards = [
            makeCard(id: "pro", hours: 180), // sapphire
            makeCard(id: "max", nickname: "AirPods Max", model: "AirPods Max", hours: 40, modelKey: .airpodsMax), // silver
        ]

        // Sample data and loading state never seed baseline.
        store.reconcile(cards: initialCards, isSampleData: true)
        XCTAssertFalse(store.hasBaseline)
        XCTAssertTrue(store.pendingCelebrations.isEmpty)

        store.reconcile(cards: initialCards, isSampleData: false, isLoading: true)
        XCTAssertFalse(store.hasBaseline)
        XCTAssertTrue(store.pendingCelebrations.isEmpty)

        // First real completed sync seeds silently.
        store.reconcile(cards: initialCards, isSampleData: false, isLoading: false)
        XCTAssertTrue(store.hasBaseline)
        XCTAssertTrue(store.pendingCelebrations.isEmpty)
        XCTAssertEqual(store.highestSeenTier(for: initialCards[0]), .sapphire)
        XCTAssertEqual(store.highestSeenTier(for: initialCards[1]), .silver)
    }

    func testSubsequentSyncDetectsTierPromotionAndNewMintWithoutDuplicates() throws {
        let (store, suite) = try makeStore()
        defer { cleanup(suite: suite) }

        let baseline = [makeCard(id: "pro", hours: 118)] // silver (25..<120h)
        store.reconcile(cards: baseline, isSampleData: false)
        XCTAssertTrue(store.pendingCelebrations.isEmpty)

        // Growth crosses 120h -> sapphire promotion, plus a brand-new card minted.
        let grown = [
            makeCard(id: "pro", hours: 121),
            makeCard(id: "buds", nickname: "Beats Fit Pro", model: "Beats Fit Pro", hours: 3, modelKey: .beatsEarbuds),
        ]
        store.reconcile(cards: grown, isSampleData: false)
        XCTAssertEqual(store.pendingCelebrations.count, 2)
        // Higher target tier surfaces first.
        XCTAssertEqual(store.currentCelebration?.cardID, "pro")
        XCTAssertEqual(store.currentCelebration?.kind, .tierUp(from: .silver, to: .sapphire))

        // Reconciling again with identical cards never duplicates queued celebrations.
        store.reconcile(cards: grown, isSampleData: false)
        XCTAssertEqual(store.pendingCelebrations.count, 2)

        store.dismissCurrent()
        XCTAssertEqual(store.currentCelebration?.cardID, "buds")
        XCTAssertEqual(store.currentCelebration?.kind, .minted)

        store.dismissCurrent()
        XCTAssertNil(store.currentCelebration)

        // Reloading from persistence retains highest-seen tiers and does not re-trigger.
        let reloaded = CardCelebrationStore(defaults: try XCTUnwrap(UserDefaults(suiteName: suite)), storageKey: "test.state")
        reloaded.reconcile(cards: grown, isSampleData: false)
        XCTAssertTrue(reloaded.pendingCelebrations.isEmpty)
    }

    func testAliasResolutionPreventsFalseMintAfterPairMergeAndSkipsRetired() throws {
        let (store, suite) = try makeStore()
        defer { cleanup(suite: suite) }

        let original = makeCard(id: "old-id", hours: 50) // silver
        store.reconcile(cards: [original], isSampleData: false)

        // Card primary ID changed after merge, carrying `old-id` as alias at same tier -> no false mint.
        let merged = makeCard(id: "new-id", hours: 55, aliasIDs: ["old-id"])
        let retired = makeCard(id: "vaulted", nickname: "Old Pair", hours: 500)
        store.reconcile(cards: [merged, retired], isSampleData: false, retiredCardIDs: ["vaulted"])
        XCTAssertTrue(store.pendingCelebrations.isEmpty)
        XCTAssertEqual(store.highestSeenTier(for: merged), .silver)
    }

    func testRendersTierUpAndMintCelebrationSheets() throws {
        let exportDir = ProcessInfo.processInfo.environment["EARPRINT_EXPORT_CELEBRATION_SNAPSHOTS"]
            .flatMap { val -> URL? in
                guard !val.isEmpty, val != "0" else { return nil }
                return val == "1" ? FileManager.default.temporaryDirectory : URL(fileURLWithPath: val)
            }
        let card = makeCard(id: "pro", nickname: "AirPods Pro 2", model: "AirPods Pro 2 · USB-C", hours: 402.5)
        let tierUp = CardCelebration.tierUp(card: card, from: .sapphire, to: .platinum)

        let configs: [(name: String, style: UIUserInterfaceStyle, locale: Locale)] = [
            ("light", .light, Locale(identifier: "en")),
            ("dark", .dark, Locale(identifier: "en")),
            ("zh", .light, Locale(identifier: "zh-Hans")),
        ]
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let previousKeyWindow = scene?.windows.first(where: \.isKeyWindow)
        defer { previousKeyWindow?.makeKeyAndVisible() }

        for cfg in configs {
            let root = CardCelebrationSheet(
                celebration: tierUp,
                card: card,
                queueIndex: 1,
                queueTotal: 2,
                onInspectCard: {},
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
            if cfg.name == "light", let cgImage = image.cgImage {
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                try VNImageRequestHandler(cgImage: cgImage).perform([request])
                let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
                let joined = lines.joined(separator: " ")
                XCTAssertTrue(joined.contains("TIER UP"), "Expected TIER UP eyebrow, got: \(lines)")
                XCTAssertTrue(joined.contains("400h+"), "Expected 400h+ milestone threshold, got: \(lines)")
                XCTAssertTrue(joined.contains("View Card"), "Expected View Card CTA, got: \(lines)")
            }
            if let exportDir, let data = image.pngData() {
                try data.write(to: exportDir.appendingPathComponent("earprint-celebration-\(cfg.name).png"))
            }
        }
    }
}
