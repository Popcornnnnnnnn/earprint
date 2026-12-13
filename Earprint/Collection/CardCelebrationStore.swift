import Foundation
import Observation

/// A single mint or tier-up reveal event queued after incremental HealthKit syncs.
struct CardCelebration: Identifiable, Equatable, Hashable, Sendable {
    enum Kind: Equatable, Hashable, Sendable {
        case minted
        case tierUp(from: Rarity, to: Rarity)
    }

    let id: String
    let cardID: String
    let kind: Kind
    let targetRarity: Rarity
    let lifetimeMinutes: Double

    static func minted(card: HeadphoneCard) -> Self {
        Self(
            id: "\(card.id):minted:\(card.rarity.rawValue)",
            cardID: card.id,
            kind: .minted,
            targetRarity: card.rarity,
            lifetimeMinutes: card.lifetimeMinutes
        )
    }

    static func tierUp(card: HeadphoneCard, from: Rarity, to: Rarity) -> Self {
        Self(
            id: "\(card.id):tierUp:\(from.rawValue)->\(to.rawValue)",
            cardID: card.id,
            kind: .tierUp(from: from, to: to),
            targetRarity: to,
            lifetimeMinutes: card.lifetimeMinutes
        )
    }
}

/// Persists highest-seen card rarities and membership sets locally so initial HealthKit syncs
/// and manual pair merges stay quiet while genuine listening growth triggers a dismissible reveal.
@MainActor
@Observable
final class CardCelebrationStore {
    private struct PersistedState: Codable, Equatable {
        var hasBaseline: Bool = false
        var highestSeenTierByCardID: [String: Rarity] = [:]
        var membershipByCardID: [String: [String]] = [:]
    }

    nonisolated static let defaultStorageKey = "earprint.cardCelebrationState"

    private let defaults: UserDefaults
    private let storageKey: String
    private var state: PersistedState

    private(set) var pendingCelebrations: [CardCelebration] = []

    var currentCelebration: CardCelebration? { pendingCelebrations.first }
    var hasBaseline: Bool { state.hasBaseline }

    init(defaults: UserDefaults = .standard, storageKey: String = CardCelebrationStore.defaultStorageKey) {
        self.defaults = defaults
        self.storageKey = storageKey
        if let data = defaults.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode(PersistedState.self, from: data) {
            self.state = decoded
        } else {
            self.state = PersistedState()
        }
    }

    /// Reconciles live Collection cards against persisted highest-seen tiers.
    /// - First completed real sync establishes the baseline silently (including when 0 cards exist yet, so the user's very first card later celebrates).
    /// - Subsequent syncs queue `.minted` for newly discovered cards and `.tierUp` for genuine listening promotions, suppressing merge-driven jumps and retired cards.
    func reconcile(
        cards: [HeadphoneCard],
        isSampleData: Bool,
        isLoading: Bool = false,
        hasCompletedSync: Bool = true,
        retiredCardIDs: Set<String> = []
    ) {
        guard !isSampleData, !isLoading, hasCompletedSync else { return }

        if !state.hasBaseline {
            for card in cards {
                recordCard(card, tier: card.rarity)
            }
            state.hasBaseline = true
            persist()
            return
        }

        var didChangeState = false
        var newlyQueued: [CardCelebration] = []

        for card in cards {
            let currentMembers = Self.members(of: card)
            let previousTier = highestSeenTier(for: card)
            let membershipChanged = Self.membershipTransition(
                currentMembers: currentMembers,
                storedMemberships: state.membershipByCardID,
                knownTiers: state.highestSeenTierByCardID
            )
            let isRetired = retiredCardIDs.contains(card.id)

            if let previousTier {
                let currentRank = Self.rank(of: card.rarity)
                let previousRank = Self.rank(of: previousTier)
                if currentRank > previousRank {
                    // Genuine growth only when card membership did not just merge or expand.
                    if !isRetired && !membershipChanged.mergedOrExpanded {
                        let celebration = CardCelebration.tierUp(card: card, from: previousTier, to: card.rarity)
                        if !pendingCelebrations.contains(where: { $0.id == celebration.id }) {
                            newlyQueued.append(celebration)
                        }
                    }
                    recordCard(card, tier: card.rarity, allowDowngrade: false)
                    didChangeState = true
                } else if membershipChanged.shrank && currentRank < previousRank {
                    // After a manual split reduces hours on a card, allow future legitimate growth to re-trigger.
                    recordCard(card, tier: card.rarity, allowDowngrade: true)
                    didChangeState = true
                } else if state.highestSeenTierByCardID[card.id] == nil || state.membershipByCardID[card.id] != Array(currentMembers).sorted() {
                    recordCard(card, tier: previousTier, allowDowngrade: false)
                    didChangeState = true
                }
            } else {
                if !isRetired {
                    let celebration = CardCelebration.minted(card: card)
                    if !pendingCelebrations.contains(where: { $0.id == celebration.id }) {
                        newlyQueued.append(celebration)
                    }
                }
                recordCard(card, tier: card.rarity, allowDowngrade: false)
                didChangeState = true
            }
        }

        if didChangeState {
            persist()
        }
        if !newlyQueued.isEmpty {
            let prioritized = newlyQueued.sorted { lhs, rhs in
                let lRank = Self.rank(of: lhs.targetRarity)
                let rRank = Self.rank(of: rhs.targetRarity)
                if lRank != rRank { return lRank > rRank }
                return lhs.lifetimeMinutes > rhs.lifetimeMinutes
            }
            pendingCelebrations.append(contentsOf: prioritized)
        }
    }

    /// Atomically drains the currently queued celebrations into a single presentation batch.
    func dequeuePendingBatch() -> [CardCelebration] {
        guard !pendingCelebrations.isEmpty else { return [] }
        let batch = pendingCelebrations
        pendingCelebrations.removeAll()
        return batch
    }

    func highestSeenTier(for card: HeadphoneCard) -> Rarity? {
        Self.members(of: card)
            .compactMap { state.highestSeenTierByCardID[$0] }
            .max { Self.rank(of: $0) < Self.rank(of: $1) }
    }

    static func rank(of rarity: Rarity) -> Int {
        Rarity.allAscending.firstIndex(of: rarity) ?? 0
    }

    private static func members(of card: HeadphoneCard) -> Set<String> {
        Set([card.id] + card.aliasIDs)
    }

    private static func membershipTransition(
        currentMembers: Set<String>,
        storedMemberships: [String: [String]],
        knownTiers: [String: Rarity]
    ) -> (mergedOrExpanded: Bool, shrank: Bool) {
        var priorGroups: Set<[String]> = []
        var sawUnknownMember = false
        for key in currentMembers {
            if let recorded = storedMemberships[key] {
                priorGroups.insert(recorded)
            } else if knownTiers[key] != nil {
                priorGroups.insert([key])
            } else {
                sawUnknownMember = true
            }
        }
        guard !priorGroups.isEmpty else { return (false, false) }
        // Merging two previously separate cards produces >1 prior group; absorbing a brand-new alias adds an unknown member.
        let mergedOrExpanded = priorGroups.count > 1 || sawUnknownMember
        let priorUnion = priorGroups.reduce(into: Set<String>()) { $0.formUnion($1) }
        let shrank = !priorUnion.isSubset(of: currentMembers)
        return (mergedOrExpanded, shrank)
    }

    private func recordCard(_ card: HeadphoneCard, tier: Rarity, allowDowngrade: Bool = false) {
        let members = Array(Self.members(of: card)).sorted()
        for key in members {
            state.membershipByCardID[key] = members
            if !allowDowngrade,
               let existing = state.highestSeenTierByCardID[key],
               Self.rank(of: existing) >= Self.rank(of: tier) {
                continue
            }
            state.highestSeenTierByCardID[key] = tier
        }
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(state) {
            defaults.set(data, forKey: storageKey)
        }
    }
}
