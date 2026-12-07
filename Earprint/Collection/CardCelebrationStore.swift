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

/// Persists highest-seen card rarities locally so initial HealthKit sync seeds silently
/// while subsequent card discoveries and tier promotions surface a dismissible reveal.
@MainActor
@Observable
final class CardCelebrationStore {
    private struct PersistedState: Codable, Equatable {
        var hasBaseline: Bool = false
        var highestSeenTierByCardID: [String: Rarity] = [:]
    }

    static let defaultStorageKey = "earprint.cardCelebrationState"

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
    /// - Initial non-sample sync establishes baseline tiers silently without queuing reveals.
    /// - Subsequent syncs queue `.minted` for newly discovered cards and `.tierUp` when a card reaches a higher tier.
    func reconcile(
        cards: [HeadphoneCard],
        isSampleData: Bool,
        isLoading: Bool = false,
        retiredCardIDs: Set<String> = []
    ) {
        guard !isSampleData, !isLoading, !cards.isEmpty else { return }

        if !state.hasBaseline {
            for card in cards {
                recordTier(card.rarity, for: card)
            }
            state.hasBaseline = true
            persist()
            return
        }

        var didChangeState = false
        var newlyQueued: [CardCelebration] = []

        for card in cards {
            let previous = highestSeenTier(for: card)
            let isRetired = retiredCardIDs.contains(card.id)
            if let previous {
                if Self.rank(of: card.rarity) > Self.rank(of: previous) {
                    if !isRetired {
                        let celebration = CardCelebration.tierUp(card: card, from: previous, to: card.rarity)
                        if !pendingCelebrations.contains(where: { $0.id == celebration.id }) {
                            newlyQueued.append(celebration)
                        }
                    }
                    recordTier(card.rarity, for: card)
                    didChangeState = true
                } else if state.highestSeenTierByCardID[card.id] == nil {
                    // Preserve alias-resolved tier on the card's primary ID after merges/renames.
                    recordTier(previous, for: card)
                    didChangeState = true
                }
            } else {
                if !isRetired {
                    let celebration = CardCelebration.minted(card: card)
                    if !pendingCelebrations.contains(where: { $0.id == celebration.id }) {
                        newlyQueued.append(celebration)
                    }
                }
                recordTier(card.rarity, for: card)
                didChangeState = true
            }
        }

        if didChangeState {
            persist()
        }
        if !newlyQueued.isEmpty {
            // Surface tier promotions ahead of fresh bronze mints so milestones feel prominent.
            let prioritized = newlyQueued.sorted { lhs, rhs in
                let lRank = Self.rank(of: lhs.targetRarity)
                let rRank = Self.rank(of: rhs.targetRarity)
                if lRank != rRank { return lRank > rRank }
                return lhs.lifetimeMinutes > rhs.lifetimeMinutes
            }
            pendingCelebrations.append(contentsOf: prioritized)
        }
    }

    func dismissCurrent() {
        guard !pendingCelebrations.isEmpty else { return }
        pendingCelebrations.removeFirst()
    }

    func dismissAll() {
        pendingCelebrations.removeAll()
    }

    func highestSeenTier(for card: HeadphoneCard) -> Rarity? {
        let keys = [card.id] + card.aliasIDs
        return keys
            .compactMap { state.highestSeenTierByCardID[$0] }
            .max { Self.rank(of: $0) < Self.rank(of: $1) }
    }

    static func rank(of rarity: Rarity) -> Int {
        Rarity.allAscending.firstIndex(of: rarity) ?? 0
    }

    private func recordTier(_ rarity: Rarity, for card: HeadphoneCard) {
        let keys = [card.id] + card.aliasIDs
        for key in keys {
            if let existing = state.highestSeenTierByCardID[key],
               Self.rank(of: existing) >= Self.rank(of: rarity) {
                continue
            }
            state.highestSeenTierByCardID[key] = rarity
        }
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(state) {
            defaults.set(data, forKey: storageKey)
        }
    }
}
