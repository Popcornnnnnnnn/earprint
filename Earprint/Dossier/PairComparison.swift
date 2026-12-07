import Foundation

/// Pure comparison model ("Tale of the Tape") for two headphones across a chosen dossier period.
struct PairComparison {
    enum Side: Hashable {
        case first
        case second
    }

    enum ListeningRole: String, Hashable, CaseIterable {
        case lateNight
        case commute
        case deskFocus
        case daytime
        case longSessions
        case quickWears
        case allDay
        case quietPeriod

        var title: String {
            switch self {
            case .lateNight: "Late-night"
            case .commute: "Commute"
            case .deskFocus: "Desk & focus"
            case .daytime: "Daytime"
            case .longSessions: "Long sessions"
            case .quickWears: "Quick wears"
            case .allDay: "All-day"
            case .quietPeriod: "No data"
            }
        }

        var symbol: String {
            switch self {
            case .lateNight: "moon.stars.fill"
            case .commute: "tram.fill"
            case .deskFocus: "desktopcomputer"
            case .daytime: "sun.max.fill"
            case .longSessions: "hourglass"
            case .quickWears: "bolt.fill"
            case .allDay: "clock.fill"
            case .quietPeriod: "minus.circle"
            }
        }
    }

    struct SideSummary {
        let card: HeadphoneCard
        let displayName: String
        let isRetired: Bool
        let dossier: DeviceDossier
        let stats: PeriodStats
        let role: ListeningRole
        /// Per-hour normalized amplitude (0...1 relative to this pair's own peak hour) so high-hour and sparse pairs both read clearly.
        let normalizedHours: [Double]
        /// Per-hour share of this pair's total period listening (0...1, sums to 1 when totalMinutes > 0).
        let hourShares: [Double]

        var hasListening: Bool { stats.totalMinutes > 0 }
        var totalMinutes: Double { stats.totalMinutes }
        var activeDays: Int { stats.activeDays }
        var sessionCount: Int { stats.sessionCount }
        var averageSessionMinutes: Double { stats.averagePerWear }
        var longestSessionMinutes: Double { stats.longest?.minutes ?? 0 }
        var averageDecibels: Double { stats.averageDecibels }
        var weeklyDose: Double { stats.weeklyDose }
        var peakHour: Int? { stats.peakHour?.hour }
        var grade: EarGrade { dossier.grade }
    }

    struct RoleSplitInsight: Equatable {
        let headline: String
        let detail: String
        /// 0...1 overlap between the two pairs' 24-hour listening distributions (nil when either pair has no data in the window).
        let rhythmOverlap: Double?
        let firstRole: ListeningRole
        let secondRole: ListeningRole
    }

    let period: DossierPeriod
    let first: SideSummary
    let second: SideSummary
    let roleSplit: RoleSplitInsight

    /// Energy-averaged dB(A) difference (`first - second`), nil if either pair has no audio in the period.
    var decibelDelta: Double? {
        guard first.hasListening, second.hasListening,
              first.averageDecibels > 0, second.averageDecibels > 0 else { return nil }
        return first.averageDecibels - second.averageDecibels
    }

    /// Peak combined hour across both pairs weighted by absolute listening minutes so sparse pairs cannot distort heavy-use totals.
    var defaultHighlightedHour: Int? {
        guard first.hasListening || second.hasListening else { return nil }
        return (0..<24).max { lhs, rhs in
            let lMinutes = first.stats.hours[lhs].minutes + second.stats.hours[lhs].minutes
            let rMinutes = first.stats.hours[rhs].minutes + second.stats.hours[rhs].minutes
            if abs(lMinutes - rMinutes) > 1e-9 { return lMinutes < rMinutes }
            let lShare = first.hourShares[lhs] + second.hourShares[lhs]
            let rShare = first.hourShares[rhs] + second.hourShares[rhs]
            if abs(lShare - rShare) > 1e-9 { return lShare < rShare }
            return lhs > rhs
        }
    }

    init(
        firstCard: HeadphoneCard,
        firstName: String,
        firstDossier: DeviceDossier,
        secondCard: HeadphoneCard,
        secondName: String,
        secondDossier: DeviceDossier,
        period: DossierPeriod,
        language: AppLanguage = AppLanguage.current
    ) {
        self.period = period
        let a = Self.buildSide(card: firstCard, displayName: firstName, dossier: firstDossier, period: period)
        let b = Self.buildSide(card: secondCard, displayName: secondName, dossier: secondDossier, period: period)
        self.first = a
        self.second = b
        self.roleSplit = Self.buildRoleSplit(first: a, second: b, lang: language)
    }

    /// Disambiguates duplicate nicknames in the comparable pool while keeping unique nicknames concise.
    static func displayNames(
        for cards: [HeadphoneCard],
        isSampleData: Bool,
        language: AppLanguage = AppLanguage.current
    ) -> [String: String] {
        var baseCounts: [String: Int] = [:]
        var baseModelCounts: [String: Int] = [:]
        for card in cards {
            let base = isSampleData ? card.model : card.nickname
            baseCounts[base, default: 0] += 1
            baseModelCounts["\(base)\u{0}\(card.model)", default: 0] += 1
        }
        var result: [String: String] = [:]
        for card in cards {
            let base = isSampleData ? card.model : card.nickname
            if (baseCounts[base] ?? 0) > 1 {
                let modelCollision = (baseModelCounts["\(base)\u{0}\(card.model)"] ?? 0) > 1
                if base != card.model && !modelCollision {
                    result[card.id] = "\(base) · \(card.model)"
                } else if card.serial > 0 {
                    let prefix = base != card.model ? "\(base) · \(card.model)" : base
                    result[card.id] = language.text("%1$@ · #%2$lld", prefix, card.serial)
                } else {
                    result[card.id] = base != card.model ? "\(base) · \(card.model)" : base
                }
            } else {
                result[card.id] = base
            }
        }
        return result
    }

    // MARK: - Builders

    // Aligned with `DeviceDossier`'s 22:00–04:00 late-night definition and `DualDayClock`'s visual night band (6h = 25% of day).
    private static let commuteHours: Set<Int> = [7, 8, 9, 17, 18, 19]
    private static let daytimeHours: Set<Int> = [10, 11, 12, 13, 14, 15, 16]
    private static let lateNightHours: Set<Int> = [22, 23, 0, 1, 2, 3]

    private static func buildSide(
        card: HeadphoneCard,
        displayName: String,
        dossier: DeviceDossier,
        period: DossierPeriod
    ) -> SideSummary {
        let stats = dossier.stats(period)
        let hourMinutes = (0..<24).map { h in
            stats.hours.indices.contains(h) ? max(0, stats.hours[h].minutes) : 0
        }
        let hourTotal = hourMinutes.reduce(0, +)
        let peakMinutes = hourMinutes.max() ?? 0
        let normalized = hourMinutes.map { peakMinutes > 0 ? $0 / peakMinutes : 0 }
        let shares = hourMinutes.map { hourTotal > 0 ? $0 / hourTotal : 0 }

        let commuteShare = commuteHours.reduce(0.0) { $0 + shares[$1] }
        let daytimeShare = daytimeHours.reduce(0.0) { $0 + shares[$1] }
        let lateNightShare = lateNightHours.reduce(0.0) { $0 + shares[$1] }

        let role = classifyRole(
            hasListening: hourTotal > 0 && stats.totalMinutes > 0,
            commuteShare: commuteShare,
            daytimeShare: daytimeShare,
            lateNightShare: lateNightShare,
            averageSessionMinutes: stats.averagePerWear
        )

        return SideSummary(
            card: card,
            displayName: displayName,
            isRetired: dossier.isRetired,
            dossier: dossier,
            stats: stats,
            role: role,
            normalizedHours: normalized,
            hourShares: shares
        )
    }

    private static func classifyRole(
        hasListening: Bool,
        commuteShare: Double,
        daytimeShare: Double,
        lateNightShare: Double,
        averageSessionMinutes: Double
    ) -> ListeningRole {
        guard hasListening else { return .quietPeriod }
        // Require the dominant time window to clear both its uniform baseline (25% / 25% / 29%)
        // and the other windows so evenly distributed 24-hour listening lands in `.allDay`.
        if lateNightShare >= 0.35 && lateNightShare >= commuteShare && lateNightShare >= daytimeShare {
            return .lateNight
        }
        if commuteShare >= 0.42 && commuteShare >= lateNightShare && commuteShare >= daytimeShare {
            return .commute
        }
        if daytimeShare >= 0.45 && daytimeShare >= lateNightShare && daytimeShare >= commuteShare {
            return averageSessionMinutes >= 45 ? .deskFocus : .daytime
        }
        if averageSessionMinutes >= 60 { return .longSessions }
        if averageSessionMinutes > 0 && averageSessionMinutes <= 20 { return .quickWears }
        return .allDay
    }

    private static func buildRoleSplit(
        first: SideSummary,
        second: SideSummary,
        lang: AppLanguage
    ) -> RoleSplitInsight {

        if !first.hasListening && !second.hasListening {
            return RoleSplitInsight(
                headline: lang.text("No listening in this period"),
                detail: lang.text("Try switching to All Time to compare lifetime habits."),
                rhythmOverlap: nil,
                firstRole: first.role,
                secondRole: second.role
            )
        }
        if !first.hasListening {
            return RoleSplitInsight(
                headline: lang.text("%@ carried this period", second.displayName),
                detail: lang.text("%@ had no listening in this window — switch to All Time for full career stats.", first.displayName),
                rhythmOverlap: nil,
                firstRole: first.role,
                secondRole: second.role
            )
        }
        if !second.hasListening {
            return RoleSplitInsight(
                headline: lang.text("%@ carried this period", first.displayName),
                detail: lang.text("%@ had no listening in this window — switch to All Time for full career stats.", second.displayName),
                rhythmOverlap: nil,
                firstRole: first.role,
                secondRole: second.role
            )
        }

        // Histogram intersection in [0, 1]: 1 = identical 24-hour wearing rhythm, 0 = completely disjoint hours.
        let overlap = min(1, max(0, (0..<24).reduce(0.0) { $0 + min(first.hourShares[$1], second.hourShares[$1]) }))
        let overlapPct = Int((overlap * 100).rounded())

        let nameA = first.displayName.replacingOccurrences(of: " · ", with: "\u{00A0}·\u{00A0}")
        let nameB = second.displayName.replacingOccurrences(of: " · ", with: "\u{00A0}·\u{00A0}")
        let headline: String
        if first.role != second.role {
            headline = lang.text(
                "%1$@ leans %2$@ · %3$@ leans %4$@",
                nameA,
                lang.text(first.role.title),
                nameB,
                lang.text(second.role.title)
            )
        } else if overlap >= 0.68 {
            headline = lang.text("Shared %@ rhythm (%lld%% overlap)", lang.text(first.role.title), overlapPct)
        } else if let peakA = first.peakHour, let peakB = second.peakHour, peakA != peakB {
            headline = lang.text(
                "%1$@ peaks at %2$@ · %3$@ peaks at %4$@",
                nameA,
                DossierFormat.hourLabel(peakA),
                nameB,
                DossierFormat.hourLabel(peakB)
            )
        } else {
            headline = lang.text("Both lean %@ (%lld%% overlap)", lang.text(first.role.title), overlapPct)
        }

        let detail = secondaryDetail(first: first, second: second, overlapPct: overlapPct, lang: lang)
        return RoleSplitInsight(
            headline: headline,
            detail: detail,
            rhythmOverlap: overlap,
            firstRole: first.role,
            secondRole: second.role
        )
    }

    private static func secondaryDetail(
        first: SideSummary,
        second: SideSummary,
        overlapPct: Int,
        lang: AppLanguage
    ) -> String {
        if first.averageDecibels > 0, second.averageDecibels > 0 {
            let dbDiff = first.averageDecibels - second.averageDecibels
            if abs(dbDiff) >= 3.0 {
                let louder = dbDiff > 0 ? first.displayName : second.displayName
                let rounded = Int(abs(dbDiff).rounded())
                return lang.text("%1$@ runs about %2$lld dB(A) louder · %3$lld%% schedule overlap.", louder, rounded, overlapPct)
            }
        }
        if first.averageSessionMinutes > 0, second.averageSessionMinutes > 0 {
            let ratio = max(first.averageSessionMinutes, second.averageSessionMinutes)
                / max(1, min(first.averageSessionMinutes, second.averageSessionMinutes))
            if ratio >= 1.4 {
                let longer = first.averageSessionMinutes >= second.averageSessionMinutes ? first : second
                return lang.text(
                    "%1$@ averages longer wears (%2$@) · %3$lld%% schedule overlap.",
                    longer.displayName,
                    longer.averageSessionMinutes.minutesText(in: lang),
                    overlapPct
                )
            }
        }
        if let peakA = first.peakHour, let peakB = second.peakHour, peakA != peakB {
            return lang.text(
                "Peak hours: %1$@ vs %2$@ · %3$lld%% schedule overlap.",
                DossierFormat.hourLabel(peakA),
                DossierFormat.hourLabel(peakB),
                overlapPct
            )
        }
        return lang.text("%lld%% 24-hour schedule overlap across this period.", overlapPct)
    }
}
