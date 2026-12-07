import Foundation

/// Habit and hearing achievement seals derived deterministically from `DeviceDossier`
/// without any extra persistence or cache bloat.
enum CollectorSealKind: String, CaseIterable, Identifiable, Hashable, Sendable {
    case guardianOfQuiet
    case whisperCollector
    case marathoner
    case nightOwl
    case steadyRhythm
    case club365

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .guardianOfQuiet: "checkmark.shield.fill"
        case .whisperCollector: "speaker.wave.1.fill"
        case .marathoner: "flame.fill"
        case .nightOwl: "moon.stars.fill"
        case .steadyRhythm: "waveform.path.ecg"
        case .club365: "calendar"
        }
    }

    var titleKey: String {
        switch self {
        case .guardianOfQuiet: "Guardian of Quiet"
        case .whisperCollector: "Whisper Collector"
        case .marathoner: "Marathoner"
        case .nightOwl: "Night Owl"
        case .steadyRhythm: "Steady Rhythm"
        case .club365: "365-Day Club"
        }
    }

    var requirementKey: String {
        switch self {
        case .guardianOfQuiet: "4 straight weeks <\u{00A0}50% WHO"
        case .whisperCollector: "100h+ at ≤ 65 dB(A)"
        case .marathoner: "4h+ single session"
        case .nightOwl: "20h+ late night (22–04)"
        case .steadyRhythm: "14-day listening streak"
        case .club365: "365 active listening days"
        }
    }

    /// Fixed evaluation thresholds.
    static let quietWeeksTarget = 4
    static let quietDoseCeiling = 0.50
    static let whisperHoursTarget = 100.0
    static let whisperMinutesTarget = whisperHoursTarget * 60.0
    static let whisperDecibelCeiling = 65.0
    static let marathonMinutesTarget = 240.0
    static let nightOwlHoursTarget = 20.0
    static let nightOwlMinutesTarget = nightOwlHoursTarget * 60.0
    static let steadyStreakDaysTarget = 14
    static let club365ActiveDaysTarget = 365
}

/// Evaluation result for a single Collector Seal on one device dossier.
struct CollectorSealEvaluation: Identifiable, Hashable, Sendable {
    let kind: CollectorSealKind
    let isUnlocked: Bool
    /// Normalized progress in `0...1`.
    let progress: Double
    /// Achieved value in the seal's native unit (weeks, minutes, or days).
    let currentValue: Double
    /// Target value in the seal's native unit.
    let targetValue: Double
    /// Exact calendar date when the threshold was first crossed, if unlocked.
    let unlockedDate: Date?

    var id: CollectorSealKind { kind }

    func progressSummary(in language: AppLanguage) -> String {
        switch kind {
        case .guardianOfQuiet:
            let count = Int(currentValue.rounded(.down))
            return language.text("%1$lld/%2$lld wks", min(count, CollectorSealKind.quietWeeksTarget), CollectorSealKind.quietWeeksTarget)
        case .whisperCollector:
            let hours = Int((currentValue / 60).rounded(.down))
            return language.text("%1$lld/%2$lldh", min(hours, Int(CollectorSealKind.whisperHoursTarget)), Int(CollectorSealKind.whisperHoursTarget))
        case .marathoner:
            let mins = min(currentValue, CollectorSealKind.marathonMinutesTarget)
            if mins <= 0 {
                return language.text("0m / 4h")
            }
            return language.text("%@ / 4h", mins.minutesText(in: language))
        case .nightOwl:
            let clampedMinutes = min(currentValue, CollectorSealKind.nightOwlMinutesTarget)
            let tenths = Int(floor((clampedMinutes / 60.0) * 10.0))
            let targetHours = Int(CollectorSealKind.nightOwlHoursTarget)
            if tenths % 10 == 0 {
                return language.text("%1$lld/%2$lldh", tenths / 10, targetHours)
            } else {
                let formatted = String(format: "%.1f", Double(tenths) / 10.0)
                return language.text("%1$@/%2$lldh", formatted, targetHours)
            }
        case .steadyRhythm:
            let count = Int(currentValue.rounded(.down))
            return language.text("%1$lld/%2$lldd", min(count, CollectorSealKind.steadyStreakDaysTarget), CollectorSealKind.steadyStreakDaysTarget)
        case .club365:
            let count = Int(currentValue.rounded(.down))
            return language.text("%1$lld/%2$lldd", min(count, CollectorSealKind.club365ActiveDaysTarget), CollectorSealKind.club365ActiveDaysTarget)
        }
    }
}

/// Collection-level (or single-card-scoped) summary for one Collector Seal inside `CardTiersView`.
struct CollectorSealBinderSummary: Identifiable, Equatable {
    let kind: CollectorSealKind
    let isSingleDevice: Bool
    let unlockedCards: [HeadphoneCard]
    let firstAchiever: HeadphoneCard?
    let achievedDate: Date?
    let closestCard: HeadphoneCard?
    let bestEvaluation: CollectorSealEvaluation

    var id: CollectorSealKind { kind }
    var isUnlocked: Bool { !unlockedCards.isEmpty }
    var progress: Double { bestEvaluation.progress }

    func compactAttribution(calendar: Calendar = .current, language: AppLanguage = AppLanguage.current) -> String? {
        guard let firstAchiever else { return nil }
        let dateText = achievedDate.map { DateText.shortMonthYear($0, calendar: calendar, locale: language.locale) }
        if isSingleDevice {
            return dateText ?? language.text("Unlocked")
        }
        let extra = unlockedCards.count - 1
        let shortModel = CardTierBinderSummary.shortModelName(firstAchiever.model)
        let prefix = extra > 0 ? "\(shortModel) +\(extra)" : shortModel
        if let dateText {
            return "\(prefix) · \(dateText)"
        }
        return prefix
    }

    func lockedDetail(language: AppLanguage = AppLanguage.current) -> String {
        let metric = bestEvaluation.progressSummary(in: language)
        guard !isSingleDevice, let closestCard, bestEvaluation.progress > 0 else {
            return metric
        }
        let shortModel = CardTierBinderSummary.shortModelName(closestCard.model)
        return "\(shortModel) · \(metric)"
    }
}

/// Deterministic evaluator for all Collector Seals from existing `DeviceDossier` aggregates.
enum CollectorSealEvaluator {

    static func evaluate(dossier: DeviceDossier) -> [CollectorSealEvaluation] {
        evaluate(
            days: dossier.days,
            sessions: dossier.sessions,
            longestSession: dossier.longestSession,
            now: dossier.now,
            calendar: dossier.calendar
        )
    }

    static func evaluate(
        days: [DayStat],
        sessions: [WearSession],
        longestSession: WearSession?,
        now: Date,
        calendar: Calendar
    ) -> [CollectorSealEvaluation] {
        [
            evaluateGuardianOfQuiet(days: days, now: now, calendar: calendar),
            evaluateWhisperCollector(sessions: sessions, now: now),
            evaluateMarathoner(sessions: sessions, longestSession: longestSession),
            evaluateNightOwl(days: days, now: now),
            evaluateSteadyRhythm(days: days, now: now),
            evaluateClub365(days: days, now: now),
        ]
    }

    /// Evaluates Collector Seals across a collection (all scoped cards, or one selected card).
    static func evaluateCollection(
        cards: [HeadphoneCard],
        dossiersByCardID: [String: DeviceDossier],
        selectedCardID: String?
    ) -> [CollectorSealBinderSummary] {
        let evalMap = dossiersByCardID.mapValues(\.collectorSeals)
        return evaluateCollection(
            cards: cards,
            evaluationsByCardID: evalMap,
            selectedCardID: selectedCardID
        )
    }

    /// Evaluates Collector Seals across a collection from precomputed per-card evaluations.
    static func evaluateCollection(
        cards: [HeadphoneCard],
        evaluationsByCardID: [String: [CollectorSealEvaluation]],
        selectedCardID: String?
    ) -> [CollectorSealBinderSummary] {
        let scopedCards: [HeadphoneCard]
        if let selectedCardID, let match = cards.first(where: { $0.matches(id: selectedCardID) }) {
            scopedCards = [match]
        } else {
            scopedCards = cards
        }
        let isSingleDevice = scopedCards.count == 1

        var evaluationsByCard: [(card: HeadphoneCard, evals: [CollectorSealKind: CollectorSealEvaluation])] = []
        evaluationsByCard.reserveCapacity(scopedCards.count)
        for card in scopedCards {
            guard let list = evaluationsByCardID[card.id] else { continue }
            let map = Dictionary(uniqueKeysWithValues: list.map { ($0.kind, $0) })
            evaluationsByCard.append((card, map))
        }

        return CollectorSealKind.allCases.map { kind in
            var unlockedEntries: [(card: HeadphoneCard, eval: CollectorSealEvaluation)] = []
            var bestLockedCard: HeadphoneCard? = nil
            var bestLockedEval: CollectorSealEvaluation? = nil

            for entry in evaluationsByCard {
                guard let eval = entry.evals[kind] else { continue }
                if eval.isUnlocked {
                    unlockedEntries.append((entry.card, eval))
                } else if let currentBest = bestLockedEval, let currentBestCard = bestLockedCard {
                    let isBetter: Bool
                    if eval.progress != currentBest.progress {
                        isBetter = eval.progress > currentBest.progress
                    } else if eval.currentValue != currentBest.currentValue {
                        isBetter = eval.currentValue > currentBest.currentValue
                    } else if entry.card.lifetimeMinutes != currentBestCard.lifetimeMinutes {
                        isBetter = entry.card.lifetimeMinutes > currentBestCard.lifetimeMinutes
                    } else {
                        isBetter = entry.card.id < currentBestCard.id
                    }
                    if isBetter {
                        bestLockedEval = eval
                        bestLockedCard = entry.card
                    }
                } else {
                    bestLockedEval = eval
                    bestLockedCard = entry.card
                }
            }

            unlockedEntries.sort { lhs, rhs in
                let ld = lhs.eval.unlockedDate ?? .distantFuture
                let rd = rhs.eval.unlockedDate ?? .distantFuture
                if ld != rd { return ld < rd }
                if lhs.card.lifetimeMinutes != rhs.card.lifetimeMinutes {
                    return lhs.card.lifetimeMinutes > rhs.card.lifetimeMinutes
                }
                return lhs.card.id < rhs.card.id
            }

            let unlockedCards = unlockedEntries.map(\.card)
            let firstEntry = unlockedEntries.first
            let fallbackEmpty = emptyEvaluation(for: kind)

            return CollectorSealBinderSummary(
                kind: kind,
                isSingleDevice: isSingleDevice,
                unlockedCards: unlockedCards,
                firstAchiever: firstEntry?.card,
                achievedDate: firstEntry?.eval.unlockedDate,
                closestCard: (firstEntry == nil && (bestLockedEval?.progress ?? 0) > 0) ? bestLockedCard : nil,
                bestEvaluation: firstEntry?.eval ?? bestLockedEval ?? fallbackEmpty
            )
        }
    }

    // MARK: - Individual Seal Evaluators

    /// 4 consecutive completed active calendar weeks each strictly under 50% of the WHO weekly budget.
    /// In-progress weeks (`weekEnd > now`) are excluded so the seal cannot unlock mid-week and later un-earn.
    private static func evaluateGuardianOfQuiet(days: [DayStat], now: Date, calendar: Calendar) -> CollectorSealEvaluation {
        let target = CollectorSealKind.quietWeeksTarget
        guard !days.isEmpty else {
            return emptyEvaluation(for: .guardianOfQuiet)
        }

        var weekTotals: [Date: (minutes: Double, energy: Double, weekEnd: Date, lastActiveDay: Date)] = [:]
        for day in days where day.minutes > 0 {
            let interval = calendar.dateInterval(of: .weekOfYear, for: day.date)
            let weekStart = interval?.start ?? day.date
            let weekEnd = interval?.end ?? calendar.date(byAdding: .day, value: 7, to: weekStart) ?? day.date
            // Exclude incomplete current calendar weeks so weekly dose is final and monotonic.
            guard weekEnd <= now else { continue }
            var existing = weekTotals[weekStart] ?? (0, 0, weekEnd, day.date)
            existing.minutes += day.minutes
            existing.energy += day.energy
            if day.date > existing.lastActiveDay {
                existing.lastActiveDay = day.date
            }
            weekTotals[weekStart] = existing
        }

        guard let firstWeek = weekTotals.keys.min(), let lastWeek = weekTotals.keys.max() else {
            return emptyEvaluation(for: .guardianOfQuiet)
        }

        var streak = 0
        var bestStreak = 0
        var unlockedDate: Date? = nil
        var cursor = firstWeek

        while cursor <= lastWeek {
            if let bucket = weekTotals[cursor], bucket.minutes > 0 {
                let dose = HearingBudget.dose(energy: bucket.energy * 60)
                if dose < CollectorSealKind.quietDoseCeiling {
                    streak += 1
                    if streak > bestStreak { bestStreak = streak }
                    if streak == target && unlockedDate == nil {
                        unlockedDate = min(bucket.lastActiveDay, now)
                    }
                } else {
                    streak = 0
                }
            } else {
                streak = 0
            }

            let nextWeek = calendar.dateInterval(of: .weekOfYear, for: cursor)?.end
                ?? calendar.date(byAdding: .day, value: 7, to: cursor)
            guard let nextWeek, nextWeek > cursor else { break }
            cursor = nextWeek
        }

        let unlocked = bestStreak >= target
        return CollectorSealEvaluation(
            kind: .guardianOfQuiet,
            isUnlocked: unlocked,
            progress: min(1.0, Double(bestStreak) / Double(target)),
            currentValue: Double(bestStreak),
            targetValue: Double(target),
            unlockedDate: unlockedDate
        )
    }

    /// 100h+ accumulated in listening sessions at <= 65.0 dB(A).
    private static func evaluateWhisperCollector(sessions: [WearSession], now: Date) -> CollectorSealEvaluation {
        let targetMinutes = CollectorSealKind.whisperMinutesTarget
        var cumulative = 0.0
        var unlockedDate: Date? = nil

        for session in sessions {
            guard session.minutes > 0,
                  session.averageDecibels > 0,
                  session.averageDecibels <= CollectorSealKind.whisperDecibelCeiling else {
                continue
            }
            let before = cumulative
            cumulative += session.minutes
            if before < targetMinutes && cumulative >= targetMinutes && unlockedDate == nil {
                let remainingMinutes = max(0, targetMinutes - before)
                let date = session.start.addingTimeInterval(remainingMinutes * 60)
                unlockedDate = min(date, now)
            }
        }

        return CollectorSealEvaluation(
            kind: .whisperCollector,
            isUnlocked: cumulative >= targetMinutes,
            progress: min(1.0, cumulative / targetMinutes),
            currentValue: cumulative,
            targetValue: targetMinutes,
            unlockedDate: unlockedDate
        )
    }

    /// Single uninterrupted wear session >= 4 hours (240 minutes).
    private static func evaluateMarathoner(sessions: [WearSession], longestSession: WearSession?) -> CollectorSealEvaluation {
        let targetMinutes = CollectorSealKind.marathonMinutesTarget
        let longest = longestSession?.minutes ?? 0
        let firstQualifying = sessions.first { $0.minutes >= targetMinutes }
        return CollectorSealEvaluation(
            kind: .marathoner,
            isUnlocked: firstQualifying != nil,
            progress: min(1.0, longest / targetMinutes),
            currentValue: longest,
            targetValue: targetMinutes,
            unlockedDate: firstQualifying?.start
        )
    }

    /// 20h+ accumulated during late-night hours (22:00-04:00).
    private static func evaluateNightOwl(days: [DayStat], now: Date) -> CollectorSealEvaluation {
        let targetMinutes = CollectorSealKind.nightOwlMinutesTarget
        var cumulative = 0.0
        var unlockedDate: Date? = nil

        for day in days {
            let lateMinutes = day.hourMinutes[22] + day.hourMinutes[23]
                + day.hourMinutes[0] + day.hourMinutes[1]
                + day.hourMinutes[2] + day.hourMinutes[3]
            guard lateMinutes > 0 else { continue }
            let before = cumulative
            cumulative += lateMinutes
            if before < targetMinutes && cumulative >= targetMinutes && unlockedDate == nil {
                unlockedDate = min(day.date, now)
            }
        }

        return CollectorSealEvaluation(
            kind: .nightOwl,
            isUnlocked: cumulative >= targetMinutes,
            progress: min(1.0, cumulative / targetMinutes),
            currentValue: cumulative,
            targetValue: targetMinutes,
            unlockedDate: unlockedDate
        )
    }

    /// 14 consecutive active calendar days with listening recorded.
    private static func evaluateSteadyRhythm(days: [DayStat], now: Date) -> CollectorSealEvaluation {
        let target = CollectorSealKind.steadyStreakDaysTarget
        var streak = 0
        var bestStreak = 0
        var unlockedDate: Date? = nil

        for day in days {
            if day.minutes > 0 {
                streak += 1
                if streak > bestStreak { bestStreak = streak }
                if streak == target && unlockedDate == nil {
                    unlockedDate = min(day.date, now)
                }
            } else {
                streak = 0
            }
        }

        return CollectorSealEvaluation(
            kind: .steadyRhythm,
            isUnlocked: bestStreak >= target,
            progress: min(1.0, Double(bestStreak) / Double(target)),
            currentValue: Double(bestStreak),
            targetValue: Double(target),
            unlockedDate: unlockedDate
        )
    }

    /// 365 distinct active listening days recorded.
    private static func evaluateClub365(days: [DayStat], now: Date) -> CollectorSealEvaluation {
        let target = CollectorSealKind.club365ActiveDaysTarget
        var activeDays = 0
        var unlockedDate: Date? = nil

        for day in days where day.minutes > 0 {
            activeDays += 1
            if activeDays == target && unlockedDate == nil {
                unlockedDate = min(day.date, now)
            }
        }

        return CollectorSealEvaluation(
            kind: .club365,
            isUnlocked: activeDays >= target,
            progress: min(1.0, Double(activeDays) / Double(target)),
            currentValue: Double(activeDays),
            targetValue: Double(target),
            unlockedDate: unlockedDate
        )
    }

    private static func emptyEvaluation(for kind: CollectorSealKind) -> CollectorSealEvaluation {
        let target: Double = switch kind {
        case .guardianOfQuiet: Double(CollectorSealKind.quietWeeksTarget)
        case .whisperCollector: CollectorSealKind.whisperMinutesTarget
        case .marathoner: CollectorSealKind.marathonMinutesTarget
        case .nightOwl: CollectorSealKind.nightOwlMinutesTarget
        case .steadyRhythm: Double(CollectorSealKind.steadyStreakDaysTarget)
        case .club365: Double(CollectorSealKind.club365ActiveDaysTarget)
        }
        return CollectorSealEvaluation(
            kind: kind,
            isUnlocked: false,
            progress: 0,
            currentValue: 0,
            targetValue: target,
            unlockedDate: nil
        )
    }
}
