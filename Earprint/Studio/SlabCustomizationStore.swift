import Foundation
import Observation

struct CardCustomization: Codable, Equatable, Hashable, Sendable {
    static let maxPurchasePrice = 1_000_000.0

    var proFoil: ProFoilStyle? = nil
    var engravedTitle = ""
    var customSerial = ""
    var purchasePrice: Double? = nil
    var purchaseCurrencyCode: String? = nil
    var purchaseDate: Date? = nil

    init(
        proFoil: ProFoilStyle? = nil,
        engravedTitle: String = "",
        customSerial: String = "",
        purchasePrice: Double? = nil,
        purchaseCurrencyCode: String? = nil,
        purchaseDate: Date? = nil
    ) {
        self.proFoil = proFoil
        self.engravedTitle = engravedTitle
        self.customSerial = customSerial
        self.purchasePrice = purchasePrice
        self.purchaseCurrencyCode = purchaseCurrencyCode
        self.purchaseDate = purchaseDate
    }

    private enum CodingKeys: String, CodingKey {
        case proFoil
        case engravedTitle
        case customSerial
        case purchasePrice
        case purchaseCurrencyCode
        case purchaseDate
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.proFoil = try container.decodeIfPresent(ProFoilStyle.self, forKey: .proFoil)
        self.engravedTitle = try container.decodeIfPresent(String.self, forKey: .engravedTitle) ?? ""
        self.customSerial = try container.decodeIfPresent(String.self, forKey: .customSerial) ?? ""
        self.purchasePrice = try container.decodeIfPresent(Double.self, forKey: .purchasePrice)
        self.purchaseCurrencyCode = try container.decodeIfPresent(String.self, forKey: .purchaseCurrencyCode)
        self.purchaseDate = try container.decodeIfPresent(Date.self, forKey: .purchaseDate)
    }

    var sanitized: Self {
        let cleanPrice = Self.cleanPrice(purchasePrice)
        let cleanCurrency = cleanPrice != nil ? Self.cleanCurrencyCode(purchaseCurrencyCode) : nil
        let cleanDate = Self.cleanDate(purchaseDate)
        return Self(
            proFoil: proFoil,
            engravedTitle: Self.clean(engravedTitle, limit: 24),
            customSerial: Self.clean(customSerial, limit: 16),
            purchasePrice: cleanPrice,
            purchaseCurrencyCode: cleanCurrency,
            purchaseDate: cleanDate
        )
    }

    private static func clean(_ value: String, limit: Int) -> String {
        let singleLine = value.components(separatedBy: .newlines).joined(separator: " ")
        return String(singleLine.trimmingCharacters(in: .whitespacesAndNewlines).prefix(limit))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func cleanPrice(_ value: Double?) -> Double? {
        guard let value, value.isFinite, value > 0 else { return nil }
        let clamped = min(value, maxPurchasePrice)
        let rounded = (clamped * 100).rounded() / 100
        return rounded > 0 ? rounded : nil
    }

    private static func cleanCurrencyCode(_ code: String?) -> String? {
        guard let code else { return nil }
        let normalized = code
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
        guard normalized.count == 3,
              normalized.unicodeScalars.allSatisfy({ $0.value >= 65 && $0.value <= 90 }) else {
            return nil
        }
        return normalized
    }

    private static let earliestValidPurchaseDate = Date(timeIntervalSince1970: 946_684_800) // 2000-01-01T00:00:00Z

    private static func cleanDate(_ date: Date?) -> Date? {
        guard let date, date.timeIntervalSince1970.isFinite else { return nil }
        let ceiling = Date().addingTimeInterval(86_400)
        guard date >= earliestValidPurchaseDate, date <= ceiling else { return nil }
        return date
    }
}

@MainActor @Observable
final class SlabCustomizationStore {
    static let shared = SlabCustomizationStore()

    private static let storageKey = "earprint.slabCustomizations"
    private let defaults: UserDefaults
    private var entries: [String: CardCustomization]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.storageKey),
           let stored = try? JSONDecoder().decode([String: CardCustomization].self, from: data) {
            entries = stored.mapValues(\.sanitized)
        } else {
            entries = [:]
        }
    }

    func customization(for cardID: String) -> CardCustomization {
        entries[cardID] ?? CardCustomization()
    }

    /// Resolves saved customization by canonical `card.id`, falling back to any merged `aliasIDs`.
    func customization(for card: HeadphoneCard) -> CardCustomization {
        if let direct = entries[card.id] {
            return direct
        }
        for alias in card.aliasIDs {
            if let inherited = entries[alias] {
                return inherited
            }
        }
        return CardCustomization()
    }

    func update(cardID: String, customization: CardCustomization) {
        let value = customization.sanitized
        if value == CardCustomization() {
            reset(cardID: cardID)
        } else {
            entries[cardID] = value
            persist()
        }
    }

    /// Updates or clears customization for a card and cleans up any legacy `aliasIDs` entries
    /// so merged cards never resurrect cleared metadata.
    func update(for card: HeadphoneCard, customization: CardCustomization) {
        let value = customization.sanitized
        if value == CardCustomization() {
            reset(for: card)
        } else {
            entries[card.id] = value
            for alias in card.aliasIDs where alias != card.id {
                entries.removeValue(forKey: alias)
            }
            persist()
        }
    }

    func reset(cardID: String) {
        guard entries.removeValue(forKey: cardID) != nil else { return }
        persist()
    }

    /// Removes customization stored under `card.id` and any merged `aliasIDs`.
    func reset(for card: HeadphoneCard) {
        var removed = entries.removeValue(forKey: card.id) != nil
        for alias in card.aliasIDs {
            if entries.removeValue(forKey: alias) != nil {
                removed = true
            }
        }
        if removed {
            persist()
        }
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(entries) {
            defaults.set(data, forKey: Self.storageKey)
        }
    }
}
