import CryptoKit
import Foundation
import RealityKit
import XCTest
@testable import Earprint

final class OnDemandModelTests: XCTestCase {
    func testNameOnlyAppleHeadphonesKeepTheirOriginalGalleryFamilies() {
        let cases: [(String, HeadphoneModelKey)] = [
            ("AirPods Pro", .airpodsPro), ("AirPods Max", .airpodsMax), ("AirPods 4", .airpods)
        ]
        for (name, expected) in cases {
            for vendor in ["Apple Inc.", nil] {
                let device = DeviceDescriptor(name: name, manufacturer: vendor)
                XCTAssertEqual(HeadphoneModelCatalog.resolve(device).key, expected, name)
            }
        }
    }

    func testCatalogAndMatching() throws {
        let entries = CollectionModel.all
        XCTAssertEqual(entries.count, 81)
        XCTAssertEqual(Set(entries.map(\.id)).count, entries.count)
        for entry in entries {
            XCTAssertEqual(entry.source.host, "sketchfab.com")
            XCTAssertFalse(entry.author.isEmpty)
            let device = DeviceDescriptor(name: "Custom nickname", manufacturer: entry.brand, model: entry.model)
            XCTAssertEqual(CollectionModel.match(device)?.id, entry.id, entry.name)
            XCTAssertNotNil(UIImage(named: entry.id), entry.id)
            if let sha = entry.sha256 {
                XCTAssertEqual(sha.count, 64)
                XCTAssertGreaterThan(entry.bytes, 0)
                XCTAssertNil(Bundle.main.url(forResource: sha, withExtension: "usdz"))
            } else {
                XCTAssertNotNil(Bundle.main.url(forResource: try XCTUnwrap(entry.bundled), withExtension: "usdz"))
            }
        }
        for label in ["WH-1000XM4", "Sony WH1000XM4", "LE_WH-1000XM4"] {
            XCTAssertEqual(HeadphoneModelCatalog.resolve(DeviceDescriptor(name: label)).key, .catalog("sony-wh-1000xm4"))
        }
        for label in ["WF-1000XM4", "XM4", "WH-1000XM4C", "Bose QC Ultra", "My headphones", "Crusher"] {
            XCTAssertNil(HeadphoneModelCatalog.resolve(DeviceDescriptor(name: label)).key.catalogModel)
        }
        XCTAssertNil(CollectionModel.match(DeviceDescriptor(name: "WH-1000XM4", manufacturer: "JBL")))
        XCTAssertEqual(HeadphoneModelCatalog.resolve(DeviceDescriptor(name: "Beats Mixr")).key, .catalog("beats-mixr"))
        XCTAssertEqual(HeadphoneModelCatalog.resolve(DeviceDescriptor(name: "WH-1000XM4", model: "0x2024")).key, .airpodsPro)
        XCTAssertEqual(CollectionModel.all.filter { $0.matches(search: "xm4") }.count, 1)
    }

    func testAssignmentsPreserveIdentityAndHistory() throws {
        let now = Date()
        let device = DeviceDescriptor(name: "Train", localIdentifier: "my-unknown-pair")
        var aggregate = ListeningAggregate()
        aggregate.ingest([RawListeningSample(start: now - 3600, end: now, decibels: 65, device: device)],
                         now: now, calendar: .current)
        let source = LibrarySnapshot(aggregate: aggregate, now: now, calendar: .current)
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let choices = ModelAssignments(defaults: defaults)
        XCTAssertTrue(source.cards().isEmpty)
        for choice in ["sony-wh-1000xm4", "HeadphoneGeneric", "EarbudsGeneric"] {
            choices.set(choice, for: device.identityKey)
            let edited = ModelAssignments(defaults: defaults).applying(to: source)
            let card = try XCTUnwrap(edited.cards().first)
            XCTAssertEqual(card.id, device.identityKey)
            XCTAssertEqual(card.modelAssetName, choice)
            XCTAssertEqual(card.lifetimeMinutes, 60)
            XCTAssertEqual(card.nickname, "Train")
            XCTAssertTrue(edited.genericCards(now: now, calendar: .current).isEmpty)
            XCTAssertEqual(edited.lifetimeSeconds, source.lifetimeSeconds)
        }
        choices.set(nil, for: device.identityKey)
        XCTAssertTrue(choices.applying(to: source).cards().isEmpty)
    }

    private actor Requests {
        var urls = [URL]()
        func record(_ url: URL) { urls.append(url) }
    }

    func testIntegrityDeduplicationAndOfflineCache() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let payload = Data([80, 75, 3, 4, 10, 32])
        let hash = SHA256.hash(data: payload).map { String(format: "%02x", $0) }.joined()
        let model = CollectionModel(id: "test", brand: "Test", model: "Example", kind: .overEar,
                                    author: "Test", title: "Example", source: URL(string: "https://example.com")!,
                                    sha256: hash, bytes: payload.count, bundled: nil, aliases: [])
        let calls = Requests()
        let cache = ModelAssetCache(directory: root) { url in
            await calls.record(url)
            try await Task.sleep(for: .milliseconds(35))
            return payload
        }
        let initial = try await cache.file(for: model, download: false)
        XCTAssertNil(initial)
        async let a = cache.file(for: model, download: true)
        async let b = cache.file(for: model, download: true)
        let first = try await a
        let second = try await b
        let path = try XCTUnwrap(first)
        XCTAssertEqual(path, second)
        let urls = await calls.urls
        XCTAssertEqual(urls.count, 1)
        XCTAssertEqual(urls.first?.lastPathComponent, hash + ".usdz")
        XCTAssertNil(urls.first?.query)
        let offline = ModelAssetCache(directory: root) { _ in throw URLError(.notConnectedToInternet) }
        let hit = try await offline.file(for: model, download: true)
        XCTAssertEqual(hit, path)
        try Data([80, 75, 3, 4, 10, 33]).write(to: path)
        let missing = try await offline.file(for: model, download: false)
        XCTAssertNil(missing)
        do {
            _ = try await offline.file(for: model, download: true)
            XCTFail("An offline miss must fail")
        } catch is URLError {}
        let bad = ModelAssetCache(directory: root) { _ in Data([80, 75, 3, 4, 10, 33]) }
        do {
            _ = try await bad.file(for: model, download: true)
            XCTFail("Invalid content must never enter the cache")
        } catch ModelAssetCache.Failure.corrupt {}
        XCTAssertFalse(FileManager.default.fileExists(atPath: path.path))
        _ = try await cache.file(for: model, download: true)
        let retried = await calls.urls
        XCTAssertEqual(retried.count, 2)
    }

    func testCacheEvictsOldestPackAndDoesNotFetchDuringPrewarming() async throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let calls = Requests()
        let cache = ModelAssetCache(directory: folder, budget: 5) { url in
            await calls.record(url)
            return Data([80, 75, 3, 4, 1])
        }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let stale = folder.appending(path: "old.usdz")
        try Data(repeating: 0, count: 5).write(to: stale)
        let data = Data([80, 75, 3, 4, 1])
        let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        let model = CollectionModel(id: "test", brand: "Test", model: "Example", kind: .overEar,
                                    author: "Test", title: "Example", source: URL(string: "https://example.com")!,
                                    sha256: hash, bytes: data.count, bundled: nil, aliases: [])
        _ = try await cache.file(for: model, download: false)
        let initialRequests = await calls.urls
        XCTAssertTrue(initialRequests.isEmpty)
        _ = try await cache.file(for: model, download: true)
        XCTAssertFalse(FileManager.default.fileExists(atPath: stale.path))
        let current = try await cache.file(for: model, download: false)
        XCTAssertNotNil(current)
    }

    #if targetEnvironment(simulator)
    @MainActor
    func testStagedPacksDecodeInRealityKit() async throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "docs/site/models", directoryHint: .isDirectory)
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let cache = ModelAssetCache(directory: folder) { url in
            try Data(contentsOf: root.appending(path: url.lastPathComponent))
        }
        for entry in CollectionModel.all where entry.sha256 != nil {
            do {
                let file = try await cache.file(for: entry, download: true)
                let entity = try await Entity(contentsOf: XCTUnwrap(file))
                let box = entity.visualBounds(relativeTo: nil)
                let size = max(box.extents.x, box.extents.y, box.extents.z)
                XCTAssertTrue(size.isFinite && size > 0, entry.id)
            } catch {
                XCTFail("\(entry.id) — \(error)")
            }
        }
    }
    #endif
}
