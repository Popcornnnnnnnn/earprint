import Foundation

/// Explicit partitions of HealthKit accessory records. The dictionary is flat so a record always
/// resolves directly to its card, even after multiple merges or if one source is temporarily absent.
struct PairGroupingOverrides: Codable, Equatable, Sendable {
    private static let storageKey = "earprint.pairGrouping.v1"
    private var cardByRecord: [String: String] = [:]

    func cardID(for recordID: String) -> String? { cardByRecord[recordID] }

    func records(assignedTo cardID: String) -> [String] {
        cardByRecord.lazy.filter { $0.value == cardID }.map(\.key).sorted()
    }

    private func records(in cardID: String, including observed: [String]) -> Set<String> {
        Set(observed + [cardID]).union(records(assignedTo: cardID))
    }

    mutating func merge(keeping card: HeadphoneCard, absorbing other: HeadphoneCard) {
        let members = records(in: card.id, including: card.aliasIDs)
            .union(records(in: other.id, including: other.aliasIDs))
        for record in members { cardByRecord[record] = card.id }
    }

    mutating func split(_ recordID: String, from card: HeadphoneCard) {
        for record in records(in: card.id, including: card.aliasIDs) { cardByRecord[record] = card.id }
        cardByRecord[recordID] = recordID
    }

    static func load(defaults: UserDefaults = .standard) -> Self {
        guard let data = defaults.data(forKey: storageKey),
              let value = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
        return value
    }

    func save(defaults: UserDefaults = .standard) throws {
        defaults.set(try JSONEncoder().encode(self), forKey: Self.storageKey)
    }
}

enum PairGroupingChange: Sendable {
    case merge(keepID: String, otherID: String)
    case split(cardID: String, recordID: String)
}

/// Short, local description of a raw record for the split picker.
struct PairListeningRecord: Identifiable, Sendable {
    let id: String
    let nickname: String
    let serial: Int
    let first: Date?
    let last: Date?
    let minutes: Double
}
