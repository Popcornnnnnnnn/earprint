import XCTest
@testable import Earprint

final class DeviceCatalogTests: XCTestCase {
    private let utcCalendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }()

    func testManualSplitSeparatesSameNameAndKeepsRawTotalsAndArchiveIDs() throws {
        let first = DeviceDescriptor(name: "AirPods Pro", model: "0x2024", localIdentifier: "first")
        let other = DeviceDescriptor(name: "AirPods Pro", model: "0x2024", localIdentifier: "other")
        let now = Date(timeIntervalSince1970: 1_795_000_000)
        var aggregate = ListeningAggregate()
        aggregate.ingest([
            RawListeningSample(start: now - 1_800, end: now - 1_200, decibels: 62, device: first),
            RawListeningSample(start: now - 900, end: now, decibels: 70, device: other)
        ], now: now, calendar: utcCalendar)
        let grouped = LibrarySnapshot(aggregate: aggregate, now: now, calendar: utcCalendar)
        let card = try XCTUnwrap(grouped.cards().first)
        XCTAssertEqual(card.id, first.identityKey)
        XCTAssertEqual(card.aliasIDs, [other.identityKey])

        var overrides = PairGroupingOverrides()
        overrides.split(other.identityKey, from: card)
        let split = LibrarySnapshot(aggregate: aggregate, now: now, calendar: utcCalendar, grouping: overrides)
        let cards = split.cards()
        XCTAssertEqual(split.lifetimeSeconds, grouped.lifetimeSeconds)
        XCTAssertEqual(cards.first { $0.id == first.identityKey }?.lifetimeMinutes, 10)
        XCTAssertEqual(cards.first { $0.id == other.identityKey }?.lifetimeMinutes, 15)
        XCTAssertEqual(cards.flatMap(\.aliasIDs), [])
        XCTAssertEqual(HeadphoneLineage(devices: split.devices).pairs.count, 2)
        XCTAssertEqual(WrappedAggregator.history(aggregate: aggregate, cards: cards, calendar: utcCalendar).first?.topDeviceMinutes, 15)
        let archive = ArchiveExporter.archive(aggregate: aggregate, cards: cards, now: now)
        XCTAssertEqual(archive.devices.map(\.cardID), [first.identityKey, other.identityKey])
        XCTAssertEqual(archive.devices.map(\.seconds), [600, 900])
    }

    func testManualMergePersistsTheSelectedIdentityAndAliasesAcrossMissingRecords() throws {
        let original = DeviceDescriptor(name: "Original", model: "0x2024", localIdentifier: "original")
        let replacement = DeviceDescriptor(name: "Replacement", model: "0x2024", localIdentifier: "replacement")
        let spare = DeviceDescriptor(name: "Spare", model: "0x2024", localIdentifier: "spare")
        let now = Date(timeIntervalSince1970: 1_795_000_000)
        var aggregate = ListeningAggregate()
        aggregate.ingest([
            RawListeningSample(start: now - 1_800, end: now - 1_200, decibels: 66, device: original),
            RawListeningSample(start: now - 900, end: now, decibels: 62, device: replacement),
            RawListeningSample(start: now - 600, end: now, decibels: 58, device: spare)
        ], now: now, calendar: utcCalendar)
        let originalSnapshot = LibrarySnapshot(aggregate: aggregate, now: now, calendar: utcCalendar)
        let originalCard = try XCTUnwrap(originalSnapshot.cards().first { $0.id == original.identityKey })
        let kept = try XCTUnwrap(originalSnapshot.cards().first { $0.id == replacement.identityKey })

        let suite = "DeviceCatalogTests.Grouping.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var grouping = PairGroupingOverrides()
        grouping.merge(keeping: kept, absorbing: originalCard)
        try grouping.save(defaults: defaults)
        let persisted = PairGroupingOverrides.load(defaults: defaults)
        XCTAssertEqual(persisted, grouping)

        let merged = LibrarySnapshot(aggregate: aggregate, now: now, calendar: utcCalendar, grouping: persisted)
        let mergedCard = try XCTUnwrap(merged.cards().first { $0.id == kept.id })
        XCTAssertEqual(mergedCard.nickname, kept.nickname)
        XCTAssertEqual(mergedCard.firstMet, originalCard.firstMet)
        XCTAssertEqual(mergedCard.serial, kept.serial)
        XCTAssertEqual(mergedCard.lifetimeMinutes, 25)
        XCTAssertEqual(mergedCard.aliasIDs, [original.identityKey])
        XCTAssertEqual(merged.devices.count, 2)

        var withoutKeptRecord = aggregate
        withoutKeptRecord.devices.removeValue(forKey: kept.id)
        let rebuilt = LibrarySnapshot(aggregate: withoutKeptRecord, now: now, calendar: utcCalendar, grouping: persisted)
        XCTAssertEqual(rebuilt.cards().first { $0.id == kept.id }?.aliasIDs, [original.identityKey])
        XCTAssertEqual(rebuilt.summary(for: original.identityKey)?.lifetimeMinutes, 10)

        var withoutAlias = aggregate
        withoutAlias.devices.removeValue(forKey: original.identityKey)
        let removedAlias = LibrarySnapshot(aggregate: withoutAlias, now: now, calendar: utcCalendar, grouping: persisted)
        XCTAssertEqual(removedAlias.cards().first { $0.id == kept.id }?.aliasIDs, [original.identityKey])
    }

    // MARK: - Product ID mapping

    func testAirPodsPro2USBCProductIDMapping() {
        let device = DeviceDescriptor(
            name: "🧸's AirPods Pro",
            manufacturer: "Apple Inc.",
            model: "0x2024",
            localIdentifier: "AA:BB:CC:DD:EE:FF-tacl"
        )
        let info = HeadphoneModelCatalog.resolve(device)
        XCTAssertEqual(info.productID, 0x2024)
        XCTAssertEqual(info.marketingName, "AirPods Pro 2 · USB-C")
        XCTAssertEqual(info.key, .airpodsPro)
        XCTAssertEqual(info.key.kind, .earbuds)
        XCTAssertTrue(info.isApple)
    }

    func testProductIDParsingCaseInsensitiveBareHexAndHardwareFallback() {
        XCTAssertEqual(HeadphoneModelCatalog.productID(from: "0x2024"), 0x2024)
        XCTAssertEqual(HeadphoneModelCatalog.productID(from: "0X200e"), 0x200E)
        XCTAssertEqual(HeadphoneModelCatalog.productID(from: "2024"), 0x2024)
        // Non-Apple bare numbers should NOT be misread as Bluetooth PIDs
        XCTAssertNil(HeadphoneModelCatalog.productID(from: "1234"))
        XCTAssertNil(HeadphoneModelCatalog.productID(from: "2026.1"))

        let viaHardware = DeviceDescriptor(manufacturer: "Apple Inc.", model: nil, hardwareVersion: "0x201F")
        let info = HeadphoneModelCatalog.resolve(viaHardware)
        XCTAssertEqual(info.marketingName, "AirPods Max · USB-C")
        XCTAssertEqual(info.key, .airpodsMax)
        XCTAssertEqual(info.key.kind, .overEar)

        let beats = DeviceDescriptor(manufacturer: "Apple Inc.", model: "0x2012")
        let beatsInfo = HeadphoneModelCatalog.resolve(beats)
        XCTAssertEqual(beatsInfo.marketingName, "Beats Fit Pro")
        XCTAssertEqual(beatsInfo.key, .beatsEarbuds)
        XCTAssertEqual(beatsInfo.key.kind, .sportBuds)
    }

    func testUnknownAppleAndThirdPartyFallbacks() {
        // Unmapped future Apple PID keeps the hex ID visible and guesses shape from nickname
        let futureApple = DeviceDescriptor(name: "Alex's AirPods Max", manufacturer: "Apple Inc.", model: "0x2099")
        let futureInfo = HeadphoneModelCatalog.resolve(futureApple)
        XCTAssertEqual(futureInfo.productID, 0x2099)
        XCTAssertTrue(futureInfo.marketingName.contains("0x2099"))
        XCTAssertEqual(futureInfo.key, .airpodsMax)

        // Third-party over-ear headphone
        let sony = DeviceDescriptor(name: "WH-1000XM5", manufacturer: "Sony", model: "WH-1000XM5")
        let sonyInfo = HeadphoneModelCatalog.resolve(sony)
        XCTAssertEqual(sonyInfo.key, .overEarGeneric)
        XCTAssertEqual(sonyInfo.key.kind, .overEar)
        XCTAssertFalse(sonyInfo.isApple)

        // Third-party in-ear buds
        let buds = DeviceDescriptor(name: "WF-1000XM5", manufacturer: "Sony", model: "WF-1000XM5")
        XCTAssertEqual(HeadphoneModelCatalog.resolve(buds).key, .earbudsGeneric)

        // Nil device falls back cleanly
        let nilInfo = HeadphoneModelCatalog.resolve(nil)
        XCTAssertEqual(nilInfo, HeadphoneModelCatalog.unknownHeadphones)
    }

    // MARK: - Device identity & rename merging

    func testMergesRenamedPhysicalDevicesViaLocalIdentifier() {
        let now = Date(timeIntervalSince1970: 1_795_000_000)
        let earlier = now.addingTimeInterval(-7200)
        let later = now.addingTimeInterval(-1800)

        // Same physical AirPods Pro renamed by the user; one carries "-tacl" suffix and one doesn't
        let oldDescriptor = DeviceDescriptor(
            name: "AirPods Pro",
            manufacturer: "Apple Inc.",
            model: "0x2024",
            localIdentifier: "AA:BB:CC:DD:EE:01-tacl"
        )
        let newDescriptor = DeviceDescriptor(
            name: "🧸's AirPods Pro",
            manufacturer: "Apple Inc.",
            model: "0x2024",
            localIdentifier: "aa:bb:cc:dd:ee:01"
        )
        XCTAssertEqual(oldDescriptor.identityKey, newDescriptor.identityKey)

        var agg = ListeningAggregate()
        agg.ingest([
            RawListeningSample(start: earlier, end: earlier.addingTimeInterval(600), decibels: 62, device: oldDescriptor),
            RawListeningSample(start: later, end: later.addingTimeInterval(1200), decibels: 66, device: newDescriptor),
        ], now: now, calendar: utcCalendar)

        let snap = LibrarySnapshot(aggregate: agg, now: now, calendar: utcCalendar)
        XCTAssertEqual(snap.devices.count, 1)
        let dev = snap.devices[0]
        XCTAssertEqual(dev.nickname, "🧸's AirPods Pro")
        XCTAssertEqual(dev.otherNames, ["AirPods Pro"])
        XCTAssertEqual(dev.lifetimeSeconds, 1800, accuracy: 0.001)
        XCTAssertEqual(dev.sessionCount, 2)
    }

    func testHostDeviceFiltering() {
        XCTAssertTrue(DeviceDescriptor(name: "iPhone", model: "iPhone15,2").isHostDevice)
        XCTAssertTrue(DeviceDescriptor(name: "Apple Watch", model: "Watch6,1").isHostDevice)
        XCTAssertTrue(DeviceDescriptor(name: "iPad Pro", model: "iPad14,3").isHostDevice)
        // Nicknames referencing a Mac or iPhone must NOT be filtered out
        XCTAssertFalse(DeviceDescriptor(name: "MacBook's AirPods", manufacturer: "Apple Inc.", model: "0x2024").isHostDevice)
        XCTAssertFalse(DeviceDescriptor(name: "iPhone's Buds", manufacturer: "Sony", model: "WF-1000XM5").isHostDevice)

        let now = Date(timeIntervalSince1970: 1_795_000_000)
        var agg = ListeningAggregate()
        agg.ingest([
            RawListeningSample(
                start: now.addingTimeInterval(-600),
                end: now,
                decibels: 65,
                device: DeviceDescriptor(name: "iPhone", model: "iPhone17,1")
            )
        ], now: now, calendar: utcCalendar)
        XCTAssertEqual(agg.hostSamples, 1)
        XCTAssertTrue(agg.isEmpty)
    }

    // MARK: - Disk cache round-trip

    func testAggregateCacheRoundTripAndVersionInvalidation() throws {
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("earprint-cache-test-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tempURL) }

        let now = Date(timeIntervalSince1970: 1_795_000_000)
        let device = DeviceDescriptor(name: "Studio Max", manufacturer: "Apple Inc.", model: "0x201F", localIdentifier: "MAX-01")
        var agg = ListeningAggregate()
        agg.ingest([
            RawListeningSample(start: now.addingTimeInterval(-1200), end: now.addingTimeInterval(-600), decibels: 64, device: device)
        ], now: now, calendar: utcCalendar)

        let cache = AggregateCache(url: tempURL)
        cache.save(aggregate: agg, anchor: nil)

        let loaded = try XCTUnwrap(cache.load())
        XCTAssertEqual(loaded.aggregate.totalSamples, 1)
        XCTAssertEqual(loaded.aggregate.devices[device.identityKey]?.seconds ?? 0, 600, accuracy: 0.001)

        // Schema version mismatch must drop the stale cache cleanly
        var stale = agg
        stale.version = ListeningAggregate.schemaVersion + 1
        cache.save(aggregate: stale, anchor: nil)
        XCTAssertNil(cache.load())
    }

    func testCollectiblesExcludeThirdPartyAndKeepThemInRingsStats() {
        let now = Date(timeIntervalSince1970: 1_795_000_000)
        let models = [
            DeviceDescriptor(name: "AirPods Pro", manufacturer: "Apple Inc.", model: "0x2027", localIdentifier: "one"),
            DeviceDescriptor(name: "Spare AirPods Pro", manufacturer: "0x004C", model: "0x2027", localIdentifier: "two"),
            DeviceDescriptor(name: "Bose QC Ultra", manufacturer: "0x009E", model: "0x2027", localIdentifier: "three"),
            DeviceDescriptor(name: "Redmi Buds", manufacturer: "0x0094", model: "0x04", localIdentifier: "four"),
            DeviceDescriptor(name: "AirPods 4", manufacturer: "Apple Inc.", model: "0x201B", localIdentifier: "five"),
            DeviceDescriptor(name: "Gym Beats", manufacturer: "Apple Inc.", model: "0x2012", localIdentifier: "six"),
        ]
        var aggregate = ListeningAggregate()
        aggregate.ingest(models.map { device in
            RawListeningSample(start: now.addingTimeInterval(-600), end: now, decibels: 62, device: device)
        }, now: now, calendar: utcCalendar)
        let snapshot = LibrarySnapshot(aggregate: aggregate, now: now, calendar: utcCalendar)
        let cards = snapshot.cards(now: now, calendar: utcCalendar)

        // All 6 devices remain in Rings/listening totals, but only AirPods & Beats mint Collection cards.
        XCTAssertEqual(snapshot.devices.count, 6)
        let resolvedBose = HeadphoneModelCatalog.resolve(models[2])
        let resolvedRedmi = HeadphoneModelCatalog.resolve(models[3])
        XCTAssertFalse(resolvedBose.isApple)
        XCTAssertEqual(resolvedBose.marketingName, "Bose QC Ultra")
        XCTAssertEqual(resolvedRedmi.marketingName, "Redmi Buds")
        XCTAssertEqual(snapshot.lifetimeSeconds, 3600, accuracy: 0.001)
        XCTAssertEqual(Set(cards.map(\.id)), Set(["lid:one", "lid:two", "lid:five", "lid:six"]))
        XCTAssertEqual(cards.first { $0.id == "lid:five" }?.modelKey.collectibleArtwork, "CardRenderAirPods4")
        XCTAssertEqual(cards.first { $0.id == "lid:five" }?.modelAssetName, "AirPods4")
        XCTAssertEqual(cards.first { $0.id == "lid:one" }?.modelAssetName, "AirPodsPro")
        XCTAssertEqual(cards.first { $0.id == "lid:two" }?.modelAssetName, "AirPodsPro")
        XCTAssertEqual(cards.first { $0.id == "lid:six" }?.modelKey.collectibleArtwork, "CardRenderBeatsFit")
        XCTAssertEqual(cards.first { $0.id == "lid:six" }?.modelAssetName, "BeatsBuds")

        guard let summary = snapshot.homeSummary(now: now, calendar: utcCalendar) else {
            return XCTFail("Real listening should still produce a summary")
        }
        let widget = WidgetSnapshot(summary: summary, cards: cards, isSample: false, listening: snapshot,
                                    now: now, calendar: utcCalendar)
        XCTAssertEqual(widget.today.minutes, 60, accuracy: 0.001)
        XCTAssertEqual(widget.today.decibels ?? 0, 62, accuracy: 0.001)
        XCTAssertEqual(Set(widget.cards.map(\.id)), Set(cards.map(\.id)))
    }

    @MainActor
    func testGenericCardsPersistPerPairAndKeepListeningHistoryWhenHidden() throws {
        let now = Date(timeIntervalSince1970: 1_795_000_000)
        let headphones = DeviceDescriptor(name: "Sony WH-1000XM5", manufacturer: "Sony", localIdentifier: "test-sony")
        let buds = DeviceDescriptor(name: "Travel Buds", localIdentifier: "test-travel-buds")
        let readings: [DeviceDescriptor?] = [headphones, buds, DeviceDescriptor(), nil]
        var aggregate = ListeningAggregate()
        aggregate.ingest(readings.map { device in
            RawListeningSample(start: now - 600, end: now, decibels: 62, device: device)
        }, now: now, calendar: utcCalendar)

        let suite = "GenericCards.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let cache = AggregateCache(url: FileManager.default.temporaryDirectory.appendingPathComponent("\(suite).json"))
        defer {
            defaults.removePersistentDomain(forName: suite)
            cache.clear()
        }
        cache.save(aggregate: aggregate, anchor: nil)
        let library = HeadphoneLibrary(cache: cache, defaults: defaults)

        XCTAssertTrue(library.cards.isEmpty)
        XCTAssertEqual(Set(library.genericCards.map(\.id)), [headphones.identityKey, buds.identityKey])
        library.setGenericCardMinted(true, id: ListeningAggregate.unattributedKey)
        XCTAssertTrue(library.mintedGenericCardIDs.isEmpty)

        library.setGenericCardMinted(true, id: headphones.identityKey)
        let sonyCard = try XCTUnwrap(library.cards.first)
        XCTAssertEqual(library.cards.map(\.id), [headphones.identityKey])
        XCTAssertEqual(sonyCard.modelAssetName, "HeadphoneGeneric")
        XCTAssertEqual(sonyCard.model, "Sony WH-1000XM5")
        XCTAssertEqual(library.dossier(for: sonyCard)?.hardware.manufacturer, "Sony")

        let reloaded = HeadphoneLibrary(cache: cache, defaults: defaults)
        XCTAssertEqual(reloaded.cards.map(\.id), [headphones.identityKey])
        reloaded.setGenericCardMinted(true, id: buds.identityKey)
        let budCard = try XCTUnwrap(reloaded.cards.first { $0.id == buds.identityKey })
        XCTAssertEqual(budCard.modelAssetName, "EarbudsGeneric")
        XCTAssertEqual(reloaded.dossier(for: budCard)?.hardware.manufacturer, "—")

        reloaded.setGenericCardMinted(false, id: headphones.identityKey)
        let reopened = HeadphoneLibrary(cache: cache, defaults: defaults)
        XCTAssertEqual(reopened.cards.map(\.id), [buds.identityKey])
        XCTAssertEqual(reopened.snapshot?.lifetimeSeconds, 2400)
        XCTAssertNotNil(reopened.snapshot?.summary(for: headphones.identityKey))
    }

    @MainActor
    func testHiddenGenericPairsPreserveGroupingAndPreventAmbiguousRouteMatches() async throws {
        let now = Date(timeIntervalSince1970: 1_795_000_000)
        let first = DeviceDescriptor(name: "Travel Buds", localIdentifier: "generic-first")
        let other = DeviceDescriptor(name: "Travel Buds", localIdentifier: "generic-other")
        var aggregate = ListeningAggregate()
        aggregate.ingest([
            RawListeningSample(start: now - 1800, end: now - 1200, decibels: 62, device: first),
            RawListeningSample(start: now - 600, end: now, decibels: 62, device: other),
        ], now: now, calendar: utcCalendar)
        let suite = "GenericGrouping.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let cache = AggregateCache(url: FileManager.default.temporaryDirectory.appendingPathComponent("\(suite).json"))
        let priorGrouping = PairGroupingOverrides.load()
        defer {
            try? priorGrouping.save()
            defaults.removePersistentDomain(forName: suite)
            cache.clear()
        }
        cache.save(aggregate: aggregate, anchor: nil)
        let library = HeadphoneLibrary(cache: cache, defaults: defaults)
        library.setGenericCardMinted(true, id: first.identityKey)

        let visible = try XCTUnwrap(library.cards.first)
        let routeMonitor = ActiveAudioRouteMonitor(readOutputNames: { [visible.nickname] })
        XCTAssertTrue(routeMonitor.isCurrentlyWorn(visible, among: library.cards))
        XCTAssertFalse(routeMonitor.isCurrentlyWorn(visible, among: library.cards + library.hiddenGenericCards))
        let widget = WidgetSnapshot(summary: library.homeSummary, cards: library.cards, isSample: false,
                                    listening: library.snapshot)
        XCTAssertEqual(widget.cards.map(\.id), [first.identityKey])
        let reloaded = try JSONDecoder().decode(WidgetSnapshot.self, from: JSONEncoder().encode(widget))
        XCTAssertNil(reloaded.activeCard(matching: [visible.nickname]))

        library.setGenericCardMinted(true, id: other.identityKey)
        let didMerge = await library.applyPairGrouping(.merge(keepID: first.identityKey, otherID: other.identityKey),
                                                       lifecycle: DeviceLifecycleStore(defaults: defaults),
                                                       colors: DeviceColorStore(defaults: defaults))
        XCTAssertTrue(didMerge)
        let merged = try XCTUnwrap(library.cards.first)
        XCTAssertEqual(merged.id, first.identityKey)
        XCTAssertEqual(merged.aliasIDs, [other.identityKey])
        XCTAssertEqual(merged.lifetimeMinutes, 20)
        let groupedWidget = WidgetSnapshot(summary: library.homeSummary, cards: library.cards, isSample: false,
                                           listening: library.snapshot)
        XCTAssertEqual(groupedWidget.activeCard(matching: [visible.nickname])?.id, merged.id)

        library.setGenericCardMinted(false, id: merged.id)
        XCTAssertTrue(library.cards.isEmpty)
        let wrapped = WrappedAggregator.history(aggregate: aggregate, cards: library.archiveCards, calendar: utcCalendar)
        XCTAssertEqual(wrapped.first?.topDeviceMinutes, 20)
        let archive = ArchiveExporter.archive(aggregate: aggregate, cards: library.archiveCards)
        XCTAssertEqual(archive.devices.map(\.cardID), [first.identityKey, first.identityKey])
    }

    func testMatchingAirPodsAccessoryIDsCombineHistoryAndKeepEarlierCardIdentity() throws {
        let now = utcCalendar.startOfDay(for: Date(timeIntervalSince1970: 1_795_000_000)).addingTimeInterval(3600)
        let pro = DeviceDescriptor(name: "Alex’s AirPods", manufacturer: "Apple Inc.", model: "0x2027",
                                   localIdentifier: "first-tacl")
        let proAlias = DeviceDescriptor(name: " ALEX'S AIRPODS ", manufacturer: "0x004C", model: "0x2028",
                                        localIdentifier: "alias")
        let otherGeneration = DeviceDescriptor(name: "Alex’s AirPods", manufacturer: "Apple Inc.", model: "0x2024",
                                               localIdentifier: "other")
        var aggregate = ListeningAggregate()
        aggregate.ingest([
            RawListeningSample(start: now.addingTimeInterval(-900), end: now.addingTimeInterval(-480),
                               decibels: 60, device: pro, source: "Watch"),
            RawListeningSample(start: now.addingTimeInterval(-600), end: now.addingTimeInterval(-300),
                               decibels: 70, device: proAlias, source: "Phone"),
            RawListeningSample(start: now.addingTimeInterval(-400), end: now,
                               decibels: 65, device: otherGeneration),
        ], now: now, calendar: utcCalendar)

        let snapshot = LibrarySnapshot(aggregate: aggregate, now: now, calendar: utcCalendar)
        let combined = try XCTUnwrap(snapshot.devices.first { $0.id == "lid:first" })
        let cards = snapshot.cards(now: now, calendar: utcCalendar)
        let linkedCard = try XCTUnwrap(cards.first { $0.matches(id: "lid:alias") })

        XCTAssertEqual(aggregate.devices.count, 3)
        XCTAssertEqual(snapshot.totalSamples, 3)
        XCTAssertEqual(snapshot.devices.count, 2)
        XCTAssertEqual(snapshot.lifetimeSeconds, 1120, accuracy: 0.001)
        XCTAssertEqual(combined.nickname, "ALEX'S AIRPODS")
        XCTAssertEqual(combined.otherNames, ["Alex’s AirPods"])
        XCTAssertEqual(combined.sources, ["Phone", "Watch"])
        XCTAssertEqual(combined.first, now.addingTimeInterval(-900))
        XCTAssertEqual(combined.last, now.addingTimeInterval(-300))
        XCTAssertEqual(combined.activeDays, 1)
        XCTAssertEqual(combined.sampleCount, 2)
        XCTAssertEqual(combined.sessionCount, 1)
        XCTAssertEqual(combined.longestSession, 600, accuracy: 0.001)
        XCTAssertEqual(combined.weekSeconds, 720, accuracy: 0.001)
        XCTAssertEqual(combined.grid.minutes[27][0], 12, accuracy: 0.001)
        let energy = HearingBudget.energy(decibels: 60, seconds: 420) + HearingBudget.energy(decibels: 70, seconds: 300)
        XCTAssertEqual(combined.weeklyBudget, HearingBudget.dose(energy: energy), accuracy: 0.00001)
        XCTAssertEqual(linkedCard.id, "lid:first")
        XCTAssertEqual(linkedCard.serial, 1)
        XCTAssertEqual(cards.first { $0.id == "lid:other" }?.serial, 3)
    }

    func testAirPods4CaseArtworkIsSpecificToFourthGenerationVariants() {
        let fourthGeneration = [0x2019, 0x201B, 0x201C, 0x201E, 0x2020]
        for id in fourthGeneration {
            XCTAssertEqual(HeadphoneModelCatalog.byProductID[id]?.key.collectionArtwork, "CardRenderAirPodsOpen")
            XCTAssertEqual(HeadphoneModelCatalog.byProductID[id]?.key.collectibleArtwork, "CardRenderAirPods4")
            XCTAssertEqual(HeadphoneModelCatalog.byProductID[id]?.key.collectibleModel, "AirPods4")
        }
        XCTAssertNotNil(Bundle.main.url(forResource: "AirPods4", withExtension: "usdz"))
        XCTAssertEqual(HeadphoneModelCatalog.byProductID[0x2013]?.key.collectibleArtwork, "CardRenderAirPodsOpen")
        XCTAssertEqual(HeadphoneModelCatalog.byProductID[0x2030]?.key.collectibleArtwork, "CardRenderAirPodsOpen")
    }

    #if DEBUG
    func testSimulatorSeederHKSampleRoundTripThroughPipeline() {
        let now = Date(timeIntervalSince1970: 1_795_000_000)
        let raw = HealthKitSeeder.buildRawSamples(now: now, calendar: utcCalendar)
        XCTAssertGreaterThan(raw.count, 100)

        // Constructs real HKQuantitySample objects with HKDevice + metadata and converts back via HealthIngestor.plain
        let hkSamples = HealthKitSeeder.makeHKSamples(from: raw)
        let roundTripped = hkSamples.map(HealthIngestor.plain)

        var agg = ListeningAggregate()
        agg.ingest(roundTripped, now: now, calendar: utcCalendar)
        let snap = LibrarySnapshot(aggregate: agg, now: now, calendar: utcCalendar)

        // All headphone types are tracked, while the host iPhone is filtered out.
        XCTAssertEqual(snap.devices.count, 5)
        XCTAssertGreaterThan(snap.hostSamples, 0)
        XCTAssertEqual(snap.invalidSamples, 0)

        let cards = snap.cards(now: now, calendar: utcCalendar)
        XCTAssertEqual(cards.count, 3)
        XCTAssertEqual(Set(snap.genericCards(now: now, calendar: utcCalendar).compactMap(\.modelAssetName)),
                       ["HeadphoneGeneric", "EarbudsGeneric"])
        XCTAssertEqual(cards.first?.model, "AirPods Pro 2 · USB-C")
        XCTAssertEqual(cards.first?.modelKey, .airpodsPro)
        XCTAssertEqual(cards.first?.kind, .earbuds)
        XCTAssertEqual(cards.first { $0.modelKey == .beatsEarbuds }?.modelAssetName, "BeatsBuds")
        // Earlier nickname merged into otherNames via localIdentifier
        XCTAssertEqual(snap.devices.first?.otherNames, ["AirPods Pro"])

        let summary = snap.homeSummary(now: now, calendar: utcCalendar)
        XCTAssertNotNil(summary)
        XCTAssertGreaterThan(summary?.weekMinutes ?? 0, 0)
    }
    #endif
}
