import Foundation

/// Display-ready stats for a headphone and its matching accessory records.
struct DeviceSummary: Identifiable, Sendable {
    var id: String
    var aliasIDs: [String]
    var nickname: String
    /// Earlier nicknames of the same physical device.
    var otherNames: [String]
    var model: HeadphoneModelInfo
    var descriptor: DeviceDescriptor?
    var isUnattributed: Bool

    var sampleCount: Int
    var lifetimeSeconds: Double
    var averageDecibels: Double?
    var recentSessionDecibels: Double? = nil
    var sessionCount: Int
    var longestSession: TimeInterval
    var averageSession: TimeInterval
    var first: Date?
    var last: Date?
    var lastSampleStart: Date? = nil
    var activeDays: Int
    var sources: [String]

    /// Last 28 local days × 24 hours, oldest day first, today last.
    var grid: ListeningGrid
    var weekSeconds: Double
    var weekDecibels: Double?
    /// Share of the WHO weekly budget used in the last 7 local days (today + 6), 1.0 = 100 %.
    var weeklyBudget: Double
    var tierAchievedDates: [Rarity: Date] = [:]
    var wearSessions: [WearSession] = []
    var dailySeconds: [Int: Double] = [:]
    var archivalDailyByBucketKey: [String: [Int: Double]] = [:]

    var canMintGenericCard: Bool {
        guard !isUnattributed, lifetimeSeconds > 0, model.key.collectibleArtwork == nil, let descriptor else {
            return false
        }
        return [descriptor.name, descriptor.model, descriptor.localIdentifier, descriptor.udiDeviceIdentifier]
            .contains { DeviceDescriptor.clean($0) != nil }
    }

    var collectionName: String {
        guard canMintGenericCard else { return model.marketingName }
        return DeviceDescriptor.clean(descriptor?.name) ?? DeviceDescriptor.clean(descriptor?.model) ?? model.marketingName
    }
}

struct LibrarySnapshot: Sendable {
    var generatedAt: Date
    /// Sorted by lifetime listening, most first.
    var devices: [DeviceSummary]
    var totalSamples: Int
    var hostSamples: Int
    var invalidSamples: Int
    private(set) var sourceSerials: [String: Int]
    let pairRecords: [String: PairListeningRecord]
    private let indexedArchivalBucketKeys: Set<String>

    var isEmpty: Bool { devices.isEmpty }
    var lifetimeSeconds: Double { devices.reduce(0) { $0 + $1.lifetimeSeconds } }

    /// The headphone to feature on the home screen: most listening this week, else most lifetime.
    var primary: DeviceSummary? {
        devices.max { a, b in
            (a.weekSeconds, a.lifetimeSeconds) < (b.weekSeconds, b.lifetimeSeconds)
        }
    }

    static let gridDays = 28

    init(
        aggregate: ListeningAggregate,
        now: Date = Date(),
        calendar: Calendar = .current,
        cutoffScopes: [RetirementCutoffScope] = [],
        grouping: PairGroupingOverrides = .init()
    ) {
        generatedAt = now
        totalSamples = aggregate.totalSamples
        hostSamples = aggregate.hostSamples
        invalidSamples = aggregate.invalidSamples
        indexedArchivalBucketKeys = aggregate.indexedArchivalBucketKeys
        let sources = aggregate.devices.values
            .filter { $0.sampleCount > 0 }
            .sorted { ($0.first ?? .distantFuture, $0.key) < ($1.first ?? .distantFuture, $1.key) }
        sourceSerials = Dictionary(uniqueKeysWithValues: sources.enumerated().map { ($1.key, $0 + 1) })
        pairRecords = Dictionary(uniqueKeysWithValues: sources.enumerated().map { index, source in
            (source.key, PairListeningRecord(
                id: source.key, nickname: source.descriptor?.displayName ?? "Headphones", serial: index + 1,
                first: source.first, last: source.last, minutes: source.seconds / 60
            ))
        })
        devices = Dictionary(grouping: sources) { source in
            DeviceGroup(source, grouping: grouping)
        }
            .map { key, group in
                let groupCutoffs = Array(Set(
                    cutoffScopes
                        .filter { scope in group.contains {
                            scope.matches(deviceKey: $0.key, descriptor: $0.descriptor, grouping: grouping)
                        } }
                        .map { $0.cutoff.timeIntervalSince1970 }
                )).sorted()
                var combined = DeviceAccumulator.combining(group, splitCutoffs: groupCutoffs)
                if case let .manual(cardID) = key {
                    combined.key = cardID
                    // Preserve the selected card's name and hardware when that record is available.
                    if let descriptor = group.first(where: { $0.key == cardID })?.descriptor {
                        combined.descriptor = descriptor
                    }
                }
                return Self.summary(
                    for: combined,
                    aliasIDs: (group.map(\.key) + grouping.records(assignedTo: combined.key).filter { recordID in
                        !group.contains { $0.key == recordID }
                    }).filter { $0 != combined.key },
                    now: now,
                    calendar: calendar
                )
            }
            .sorted { ($0.lifetimeSeconds, $0.id) > ($1.lifetimeSeconds, $1.id) }
    }

    private enum DeviceGroup: Hashable {
        case accessory(String)
        case airPods(product: String, nickname: String)
        case manual(String)

        init(_ device: DeviceAccumulator, grouping: PairGroupingOverrides) {
            if let cardID = grouping.cardID(for: device.key) {
                self = .manual(cardID)
                return
            }
            let model = HeadphoneModelCatalog.resolve(device.descriptor)
            guard let productID = model.productID,
                  let product = HeadphoneModelCatalog.byProductID[productID],
                  product.key.collectibleArtwork != nil,
                  let name = DeviceDescriptor.clean(device.descriptor?.name) else {
                self = .accessory(device.key)
                return
            }
            let nickname = name.lowercased()
                .replacingOccurrences(of: "\u{2019}", with: "'")
                .replacingOccurrences(of: "\u{2018}", with: "'")
            self = .airPods(product: product.marketingName, nickname: nickname)
        }
    }

    private static func summary(for acc: DeviceAccumulator, aliasIDs: [String], now: Date, calendar: Calendar) -> DeviceSummary {
        let unattributed = acc.key == ListeningAggregate.unattributedKey
        let model = unattributed ? HeadphoneModelCatalog.unknownHeadphones : HeadphoneModelCatalog.resolve(acc.descriptor)
        let nickname = unattributed ? "Unknown headphones"
            : DeviceDescriptor.clean(acc.descriptor?.name) ?? model.shortName
        let window = gridWindow(slots: acc.slots, now: now, calendar: calendar, days: gridDays)
        let sessions = acc.sessions
        let tierDates = achievedTierDates(for: acc, now: now, calendar: calendar)
        let fallbackDB = acc.averageDecibels ?? 62
        let wearSessions: [WearSession] = sessions.spans.compactMap { span in
            let activeSeconds = span.effectiveSeconds
            guard activeSeconds > 0 else { return nil }
            let avgDB = span.averageDecibels ?? fallbackDB
            let peakDB = span.peakDecibels > 0 ? max(span.peakDecibels, avgDB) : 0
            return WearSession(
                start: Date(timeIntervalSince1970: span.start),
                minutes: activeSeconds / 60,
                averageDecibels: avgDB,
                peakDecibels: peakDB,
                isEstimated: false,
                spanEnd: Date(timeIntervalSince1970: span.end)
            )
        }
        let recentSessionDecibels: Double?
        if let latestSpan = sessions.spans.max(by: { $0.end < $1.end }),
           now.timeIntervalSince(Date(timeIntervalSince1970: latestSpan.end)) <= 30 * 60,
           let spanDB = latestSpan.averageDecibels,
           spanDB > 0 {
            recentSessionDecibels = spanDB
        } else {
            recentSessionDecibels = nil
        }
        return DeviceSummary(
            id: acc.key,
            aliasIDs: aliasIDs,
            nickname: nickname,
            otherNames: acc.names.filter { $0 != nickname },
            model: model,
            descriptor: acc.descriptor,
            isUnattributed: unattributed,
            sampleCount: acc.sampleCount,
            lifetimeSeconds: acc.seconds,
            averageDecibels: acc.averageDecibels,
            recentSessionDecibels: recentSessionDecibels,
            sessionCount: sessions.count,
            longestSession: sessions.longest,
            averageSession: sessions.count > 0 ? sessions.totalSpan / Double(sessions.count) : 0,
            first: acc.first,
            last: acc.last,
            lastSampleStart: acc.lastSampleStart,
            activeDays: acc.activeDays,
            sources: acc.sources.sorted(),
            grid: window.grid,
            weekSeconds: window.weekSeconds,
            weekDecibels: HearingBudget.averageDecibels(energy: window.weekEnergy, seconds: window.weekSeconds),
            weeklyBudget: HearingBudget.dose(energy: window.weekEnergy),
            tierAchievedDates: tierDates,
            wearSessions: wearSessions,
            dailySeconds: acc.daily,
            archivalDailyByBucketKey: acc.archivalDailyByBucketKey
        )
    }

    private static func achievedTierDates(for acc: DeviceAccumulator, now: Date, calendar: Calendar) -> [Rarity: Date] {
        var dates: [Rarity: Date] = [:]
        if let first = acc.first {
            dates[.bronze] = first
        }
        var cumulativeSeconds = 0.0
        for (dayKey, seconds) in acc.daily.sorted(by: { $0.key < $1.key }) where seconds > 0 {
            cumulativeSeconds += seconds
            let year = dayKey / 10_000
            let month = (dayKey / 100) % 100
            let day = dayKey % 100
            let dayDate = calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? now
            if dates[.bronze] == nil {
                dates[.bronze] = dayDate
            }
            for tier in Rarity.allAscending.dropFirst() where dates[tier] == nil {
                if cumulativeSeconds >= tier.minimumHours * 3600 {
                    dates[tier] = dayDate
                }
            }
        }
        for tier in Rarity.allAscending.dropFirst() where dates[tier] == nil && acc.seconds >= tier.minimumHours * 3600 {
            dates[tier] = acc.last ?? now
        }
        return dates
    }

    struct GridWindow {
        var grid: ListeningGrid
        var weekSeconds: Double
        var weekEnergy: Double
    }

    /// Buckets 15-minute slots into local day × hour cells using the calendar's *current* time zone.
    /// DST: the repeated autumn hour adds into the same hour cell; the skipped spring hour stays empty.
    /// Precomputes the `days` local day intervals once so normal 24-hour days resolve in O(1) arithmetic
    /// without invoking `Calendar` on every 15-minute slot.
    static func gridWindow(slots: [Int: SlotTotals], now: Date, calendar: Calendar, days: Int) -> GridWindow {
        var seconds = Array(repeating: Array(repeating: 0.0, count: 24), count: days)
        var energy = seconds
        guard days > 0 else {
            return GridWindow(grid: ListeningGrid(minutes: [], decibels: []), weekSeconds: 0, weekEnergy: 0)
        }

        let today = calendar.startOfDay(for: now)
        let firstDay = calendar.date(byAdding: .day, value: -(days - 1), to: today) ?? today

        var dayStarts = [Double](repeating: 0, count: days)
        var dayEnds = [Double](repeating: 0, count: days)
        var uniformDay = [Bool](repeating: false, count: days)
        let tz = calendar.timeZone

        for d in 0..<days {
            let startDate = calendar.date(byAdding: .day, value: d, to: firstDay) ?? firstDay
            let endDate = calendar.date(byAdding: .day, value: d + 1, to: firstDay) ?? startDate.addingTimeInterval(86_400)
            let s = startDate.timeIntervalSince1970
            let e = endDate.timeIntervalSince1970
            dayStarts[d] = s
            dayEnds[d] = e
            uniformDay[d] = (e - s == 86_400)
                && tz.secondsFromGMT(for: startDate) == tz.secondsFromGMT(for: Date(timeIntervalSince1970: e - 1))
        }

        let firstStart = dayStarts[0]
        let nowEpoch = now.timeIntervalSince1970
        let lastDayEnd = dayEnds[days - 1]
        var weekSeconds = 0.0, weekEnergy = 0.0

        for (index, slot) in slots where slot.seconds > 0 {
            let t = Double(index) * ListeningAggregate.slotLength
            guard t >= firstStart, t <= nowEpoch, t < lastDayEnd else { continue }

            var day = min(days - 1, max(0, Int((t - firstStart) / 86_400)))
            while day + 1 < days && t >= dayStarts[day + 1] { day += 1 }
            while day > 0 && t < dayStarts[day] { day -= 1 }
            guard t >= dayStarts[day] && t < dayEnds[day] else { continue }

            let hour: Int
            if uniformDay[day] {
                hour = min(23, max(0, Int((t - dayStarts[day]) / 3600)))
            } else {
                hour = calendar.component(.hour, from: Date(timeIntervalSince1970: t))
            }
            guard hour >= 0 && hour < 24 else { continue }

            seconds[day][hour] += slot.seconds
            energy[day][hour] += slot.energy
            if day >= days - 7 {
                weekSeconds += slot.seconds
                weekEnergy += slot.energy
            }
        }

        var minutes = seconds
        var decibels = seconds
        for d in 0..<days {
            for h in 0..<24 {
                minutes[d][h] = seconds[d][h] / 60
                decibels[d][h] = HearingBudget.averageDecibels(energy: energy[d][h], seconds: seconds[d][h]) ?? 0
            }
        }
        return GridWindow(grid: ListeningGrid(minutes: minutes, decibels: decibels), weekSeconds: weekSeconds, weekEnergy: weekEnergy)
    }
}

private extension DeviceAccumulator {
    /// The first accessory keeps its key. Only the snapshot combines records; the cache retains each source.
    static func combining(_ devices: [Self], splitCutoffs: [TimeInterval] = []) -> Self {
        var combined = devices[0]

        for device in devices.dropFirst() {
            combined.sampleCount += device.sampleCount
            combined.seconds += device.seconds
            combined.energy += device.energy
            if device.descriptorDate >= combined.descriptorDate {
                combined.descriptor = device.descriptor
                combined.descriptorDate = device.descriptorDate
            }
            if let last = device.last {
                combined.last = max(combined.last ?? last, last)
            }
            if let lastStart = device.lastSampleStart {
                combined.lastSampleStart = max(combined.lastSampleStart ?? lastStart, lastStart)
            }
            for name in device.names where !combined.names.contains(name) {
                combined.names.append(name)
            }
            combined.sources.formUnion(device.sources)
            combined.daily.merge(device.daily, uniquingKeysWith: +)
            for (bucketKey, days) in device.archivalDailyByBucketKey {
                combined.archivalDailyByBucketKey[bucketKey, default: [:]].merge(days, uniquingKeysWith: +)
            }
            for (index, totals) in device.slots {
                combined.slots[index, default: SlotTotals()].seconds += totals.seconds
                combined.slots[index, default: SlotTotals()].energy += totals.energy
            }
        }

        guard devices.count > 1 || !splitCutoffs.isEmpty || combined.sessions.spans.count > 1 else {
            return combined
        }

        let spans = devices.flatMap { $0.sessions.spans }.sorted { $0.start < $1.start }
        combined.sessions = SessionSet()
        for span in spans {
            combined.sessions.insert(
                start: span.start,
                end: span.end,
                gap: ListeningAggregate.sessionGap,
                listeningSeconds: span.effectiveSeconds,
                energy: span.energy,
                peakDecibels: span.peakDecibels,
                splitCutoffs: splitCutoffs
            )
        }
        return combined
    }
}

// MARK: - Mapping to the existing view models

extension LibrarySnapshot {
    func cards(now: Date = Date(), calendar: Calendar = .current, mintedGenericIDs: Set<String> = []) -> [HeadphoneCard] {
        devices.filter { device in
            if device.model.key.collectibleArtwork != nil { return !device.isUnattributed }
            return device.canMintGenericCard && (mintedGenericIDs.contains(device.id)
                || device.aliasIDs.contains(where: mintedGenericIDs.contains))
        }.map { card(for: $0, now: now, calendar: calendar) }
    }

    func genericCards(now: Date, calendar: Calendar) -> [HeadphoneCard] {
        devices.filter(\.canMintGenericCard).map { card(for: $0, now: now, calendar: calendar) }
    }

    private func card(for d: DeviceSummary, now: Date, calendar: Calendar) -> HeadphoneCard {
        let name = d.collectionName
        return HeadphoneCard(
            id: d.id,
            nickname: d.model.key.collectibleArtwork == nil ? name : d.nickname,
            model: name,
            symbol: d.model.resolvedSymbol,
            lifetimeMinutes: d.lifetimeSeconds / 60,
            sessions: d.sessionCount,
            longestMinutes: d.wearSessions.map(\.minutes).max() ?? (d.longestSession / 60),
            averageDecibels: (d.averageDecibels ?? 0).rounded(),
            firstMet: d.first.map { DateText.dotted($0, calendar: calendar) } ?? "—",
            lastUsed: d.last.map { DateText.relativeDay($0, now: now, calendar: calendar) } ?? "—",
            serial: serial(for: d),
            grid: d.grid,
            modelKey: d.model.key,
            kind: d.model.key.kind,
            aliasIDs: d.aliasIDs,
            tierAchievedDates: d.tierAchievedDates,
            lastWearDate: d.last,
            lastWearStartDate: d.lastSampleStart
        )
    }

    func serial(for device: DeviceSummary) -> Int {
        sourceSerials[device.id] ?? device.aliasIDs.compactMap { sourceSerials[$0] }.min() ?? 0
    }

    func homeSummary(now: Date = Date(), calendar: Calendar = .current) -> ListeningSummary? {
        guard let d = primary else { return nil }
        return Self.listeningSummary(for: d, now: now, calendar: calendar)
    }

    func summary(for deviceID: String, now: Date = Date(), calendar: Calendar = .current) -> ListeningSummary? {
        guard let d = devices.first(where: { $0.id == deviceID || $0.aliasIDs.contains(deviceID) }) else { return nil }
        return Self.listeningSummary(for: d, now: now, calendar: calendar)
    }

    /// Combines every discovered headphone pair into an all-devices weekly Earprint & WHO exposure summary.
    func combinedHomeSummary(now: Date = Date(), calendar: Calendar = .current) -> ListeningSummary? {
        guard !devices.isEmpty else { return nil }
        if devices.count == 1, let only = devices.first {
            return Self.listeningSummary(for: only, now: now, calendar: calendar)
        }

        let dayCount = devices.map(\.grid.days).max() ?? Self.gridDays
        var combinedMinutes = Array(repeating: Array(repeating: 0.0, count: 24), count: dayCount)
        var combinedEnergy = combinedMinutes

        for d in devices {
            let dayOffset = max(0, dayCount - d.grid.days)
            for day in 0..<d.grid.days {
                let targetDay = dayOffset + day
                for hour in 0..<24 {
                    let mins = d.grid.minutes[day][hour]
                    guard mins > 0 else { continue }
                    let db = d.grid.decibels[day][hour]
                    combinedMinutes[targetDay][hour] += mins
                    combinedEnergy[targetDay][hour] += pow(10, db / 10) * mins
                }
            }
        }

        var combinedDecibels = Array(repeating: Array(repeating: 0.0, count: 24), count: dayCount)
        for day in 0..<dayCount {
            for hour in 0..<24 where combinedMinutes[day][hour] > 0 {
                combinedDecibels[day][hour] = 10 * log10(combinedEnergy[day][hour] / combinedMinutes[day][hour])
            }
        }

        let totalLifetimeSeconds = devices.reduce(0) { $0 + $1.lifetimeSeconds }
        let totalSessions = devices.reduce(0) { $0 + $1.sessionCount }
        let longest = devices.map(\.longestSession).max() ?? 0
        let avgSession = totalSessions > 0 ? totalLifetimeSeconds / Double(totalSessions) : 0
        let earliestFirst = devices.compactMap(\.first).min()
        let totalBudget = devices.reduce(0) { $0 + $1.weeklyBudget }

        return ListeningSummary(
            deviceName: AppLanguage.current.text("All Headphones"),
            deviceModel: AppLanguage.current.text("%lld pairs", devices.count),
            deviceSymbol: "headphones",
            periodLabel: DateText.weekRange(endingAt: now, calendar: calendar),
            periodEndDate: now,
            grid: ListeningGrid(minutes: combinedMinutes, decibels: combinedDecibels),
            lifetimeMinutes: totalLifetimeSeconds / 60,
            sessions: totalSessions,
            averageSessionMinutes: avgSession / 60,
            longestSessionMinutes: longest / 60,
            firstUse: earliestFirst.map { DateText.dotted($0, calendar: calendar) } ?? "—",
            weeklyBudgetOverride: totalBudget
        )
    }

    private static func listeningSummary(for d: DeviceSummary, now: Date, calendar: Calendar) -> ListeningSummary {
        ListeningSummary(
            deviceName: d.nickname,
            deviceModel: d.model.marketingName,
            deviceSymbol: d.model.resolvedSymbol,
            periodLabel: DateText.weekRange(endingAt: now, calendar: calendar),
            periodEndDate: now,
            grid: d.grid,
            lifetimeMinutes: d.lifetimeSeconds / 60,
            sessions: d.sessionCount,
            averageSessionMinutes: d.averageSession / 60,
            longestSessionMinutes: d.longestSession / 60,
            firstUse: d.first.map { DateText.dotted($0, calendar: calendar) } ?? "—",
            weeklyBudgetOverride: d.weeklyBudget
        )
    }

    func dossier(
        forCardID id: String,
        retirement: DeviceRetirement? = nil,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> DeviceDossier? {
        guard let d = devices.first(where: { $0.id == id || $0.aliasIDs.contains(id) }) else { return nil }
        let effectiveCalendar = retirement?.retiredCalendar ?? calendar
        let cutoff = retirement?.careerCutoffEnd
        var others: [Date: Double] = [:]
        if let retirement, let cutoff {
            let retirementBucketKey = RetirementCutoffScope.bucketKey(
                cutoff: cutoff,
                timeZoneIdentifier: retirement.timeZoneIdentifier
            )
            let cutoffDayStart = effectiveCalendar.dateInterval(of: .day, for: retirement.careerEndMoment)?.start
                ?? effectiveCalendar.startOfDay(for: retirement.careerEndMoment)
            for other in devices where other.id != d.id {
                if indexedArchivalBucketKeys.contains(retirementBucketKey),
                   let exactDays = other.archivalDailyByBucketKey[retirementBucketKey] {
                    Self.addDailySeconds(exactDays, in: effectiveCalendar, maxDayStart: nil, into: &others)
                } else if !other.wearSessions.isEmpty {
                    for session in other.wearSessions {
                        guard session.start < cutoff else { continue }
                        var cursor = session.start
                        let sessionEnd = min(session.end, cutoff)
                        while cursor < sessionEnd {
                            let interval = effectiveCalendar.dateInterval(of: .day, for: cursor)
                            let dayStart = interval?.start ?? effectiveCalendar.startOfDay(for: cursor)
                            let dayEnd = interval?.end ?? cursor.addingTimeInterval(86_400)
                            let sliceEnd = min(sessionEnd, dayEnd)
                            let mins = sliceEnd.timeIntervalSince(cursor) / 60
                            if mins > 0 {
                                others[dayStart, default: 0] += mins
                            }
                            if sliceEnd <= cursor { break }
                            cursor = sliceEnd
                        }
                    }
                } else {
                    Self.addDailySeconds(other.dailySeconds, in: effectiveCalendar, maxDayStart: cutoffDayStart, into: &others)
                }
            }
        } else {
            for other in devices where other.id != d.id {
                Self.addDailySeconds(other.dailySeconds, in: effectiveCalendar, maxDayStart: nil, into: &others)
            }
        }
        let desc = d.descriptor
        let productID = d.model.productID.map { String(format: "0x%04X", $0) }
            ?? DeviceDescriptor.clean(desc?.model)
            ?? "—"
        let name = d.canMintGenericCard ? d.collectionName : d.nickname
        let hardware = DossierHardware(
            deviceName: name,
            manufacturer: DeviceDescriptor.clean(desc?.manufacturer) ?? (d.model.isApple ? "Apple Inc." : "—"),
            productID: productID,
            modelName: d.model.marketingName,
            hardwareVersion: desc?.hardwareVersion?.trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty,
            firmwareVersion: desc?.firmwareVersion?.trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty,
            sourceName: Self.friendlySourceName(bundleIDs: d.sources),
            sourceBundleID: d.sources.first ?? "com.apple.Health"
        )
        return DeviceDossier(
            id: d.id,
            nickname: name,
            symbol: d.model.resolvedSymbol,
            serial: serial(for: d),
            hardware: hardware,
            sessions: d.wearSessions,
            otherDevicesDailyMinutes: others,
            sampleCount: d.sampleCount,
            lastSynced: generatedAt,
            retirement: retirement,
            liveLastSampleStart: d.lastSampleStart,
            liveLastSampleEnd: d.last,
            now: now,
            calendar: effectiveCalendar
        )
    }

    private static func addDailySeconds(
        _ dailySeconds: [Int: Double],
        in calendar: Calendar,
        maxDayStart: Date?,
        into target: inout [Date: Double]
    ) {
        for (dayKey, secs) in dailySeconds where secs > 0 {
            let year = dayKey / 10_000
            let month = (dayKey / 100) % 100
            let day = dayKey % 100
            if let noon = calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)),
               let dayStart = calendar.dateInterval(of: .day, for: noon)?.start {
                if let maxDayStart, dayStart > maxDayStart { continue }
                target[dayStart, default: 0] += secs / 60
            }
        }
    }

    private static func friendlySourceName(bundleIDs: [String]) -> String {
        if bundleIDs.contains(where: { $0.hasPrefix("com.apple.health") }) {
            return "Apple Health"
        }
        return bundleIDs.first?.nonEmpty ?? "Apple Health"
    }
}

private extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}

enum DateText {
    private struct FormatterKey: Hashable {
        let format: String
        let isTemplate: Bool
        let calendarID: Calendar.Identifier
        let timeZoneID: String
        let localeID: String
    }

    private final class FormatterPool: @unchecked Sendable {
        private let lock = NSLock()
        private var cache: [FormatterKey: DateFormatter] = [:]

        func string(from date: Date, format: String, isTemplate: Bool, calendar: Calendar, locale: Locale) -> String {
            let key = FormatterKey(
                format: format,
                isTemplate: isTemplate,
                calendarID: calendar.identifier,
                timeZoneID: calendar.timeZone.identifier,
                localeID: locale.identifier
            )
            lock.lock()
            defer { lock.unlock() }
            let formatter: DateFormatter
            if let existing = cache[key] {
                formatter = existing
            } else {
                let f = DateFormatter()
                f.calendar = calendar
                f.timeZone = calendar.timeZone
                f.locale = locale
                if isTemplate {
                    f.setLocalizedDateFormatFromTemplate(format)
                } else {
                    f.dateFormat = format
                }
                cache[key] = f
                formatter = f
            }
            return formatter.string(from: date)
        }
        func date(from text: String, format: String, calendar: Calendar, locale: Locale) -> Date? {
            let key = FormatterKey(
                format: format,
                isTemplate: false,
                calendarID: calendar.identifier,
                timeZoneID: calendar.timeZone.identifier,
                localeID: locale.identifier
            )
            lock.lock()
            defer { lock.unlock() }
            let formatter: DateFormatter
            if let existing = cache[key] {
                formatter = existing
            } else {
                let f = DateFormatter()
                f.calendar = calendar
                f.timeZone = calendar.timeZone
                f.locale = locale
                f.dateFormat = format
                cache[key] = f
                formatter = f
            }
            return formatter.date(from: text)
        }
    }

    private static let pool = FormatterPool()
    private static let posixLocale = Locale(identifier: "en_US_POSIX")

    static func parse(_ text: String, dateFormat: String, calendar: Calendar, locale: Locale = posixLocale) -> Date? {
        pool.date(from: text, format: dateFormat, calendar: calendar, locale: locale)
    }

    static func format(_ date: Date, dateFormat: String, calendar: Calendar, locale: Locale = posixLocale) -> String {
        pool.string(from: date, format: dateFormat, isTemplate: false, calendar: calendar, locale: locale)
    }

    static func formatTemplate(_ date: Date, template: String, calendar: Calendar, locale: Locale) -> String {
        pool.string(from: date, format: template, isTemplate: true, calendar: calendar, locale: locale)
    }

    /// "2026.10.30"
    static func dotted(_ date: Date, calendar: Calendar) -> String {
        format(date, dateFormat: "yyyy.MM.dd", calendar: calendar)
    }

    /// "Oct 30"
    static func monthDay(_ date: Date, calendar: Calendar) -> String {
        formatTemplate(date, template: "MMM d", calendar: calendar, locale: AppLanguage.current.locale)
    }

    /// Concise tier achievement date: "Oct '25" in English or "25年10月" in Chinese.
    static func shortMonthYear(_ date: Date, calendar: Calendar, locale: Locale = AppLanguage.current.locale) -> String {
        let comps = calendar.dateComponents([.year, .month], from: date)
        let yy = (comps.year ?? 0) % 100
        let m = comps.month ?? 1
        if locale.identifier.hasPrefix("zh") {
            return "\(yy)年\(m)月"
        }
        let month = format(date, dateFormat: "MMM", calendar: calendar, locale: AppLanguage.english.locale)
        let year = format(date, dateFormat: "yy", calendar: calendar, locale: AppLanguage.english.locale)
        return "\(month) '\(year)"
    }

    /// Stable date strings consumed by the sample dossier's parser.
    static func relativeDay(_ date: Date, now: Date, calendar: Calendar) -> String {
        if calendar.isDate(date, inSameDayAs: now) { return "Today" }
        if let y = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: y) { return "Yesterday" }
        if calendar.component(.year, from: date) == calendar.component(.year, from: now) {
            return format(date, dateFormat: "MMM d", calendar: calendar)
        }
        return dotted(date, calendar: calendar)
    }

    /// Formats a dossier date range in `calendar` so travel never shifts archived dates.
    static func range(_ start: Date, _ end: Date, calendar: Calendar, locale: Locale = AppLanguage.current.locale) -> String {
        if calendar.isDate(start, equalTo: end, toGranularity: .month) {
            let startText = formatTemplate(start, template: "MMM d", calendar: calendar, locale: locale)
            let endDay = locale.identifier.hasPrefix("zh")
                ? formatTemplate(end, template: "d", calendar: calendar, locale: locale)
                : "\(calendar.component(.day, from: end))"
            return "\(startText) – \(endDay)"
        }
        if calendar.isDate(start, equalTo: end, toGranularity: .year) {
            let startText = formatTemplate(start, template: "MMM d", calendar: calendar, locale: locale)
            let endText = formatTemplate(end, template: "MMM d", calendar: calendar, locale: locale)
            return "\(startText) – \(endText)"
        }
        let startText = formatTemplate(start, template: "MMM y", calendar: calendar, locale: locale)
        let endText = formatTemplate(end, template: "MMM y", calendar: calendar, locale: locale)
        return "\(startText) – \(endText)"
    }

    /// "Nov 12 – 18" or "Oct 29 – Nov 4" for the last 7 local days.
    static func weekRange(endingAt now: Date, calendar: Calendar) -> String {
        let end = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -6, to: end) ?? end
        let sameMonth = calendar.component(.month, from: start) == calendar.component(.month, from: end)
        let tail = sameMonth && AppLanguage.current == .english
            ? format(end, dateFormat: "d", calendar: calendar) : monthDay(end, calendar: calendar)
        return "\(monthDay(start, calendar: calendar)) – \(tail)"
    }
}
