import Foundation

/// Metadata is bundled. The only network identifiers are content hashes from this manifest.
struct CollectionModel: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let brand: String
    let model: String
    let kind: HeadphoneKind
    let author: String
    let title: String
    let source: URL
    let sha256: String?
    let bytes: Int
    let bundled: String?
    let aliases: [String]

    var name: String { brand == "Apple" ? model : "\(brand) \(model)" }
    var asset: String { bundled ?? id }
    var symbol: String { kind == .earbuds ? "earbuds" : "headphones" }
    var info: HeadphoneModelInfo {
        HeadphoneModelInfo(productID: nil, marketingName: name, shortName: model,
                           key: .catalog(id), symbol: symbol, fallbackSymbol: "headphones", isApple: brand == "Apple")
    }

    static let all: [Self] = {
        guard let url = Bundle.main.url(forResource: "HeadphoneModels", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let entries = try? JSONDecoder().decode([Self].self, from: data) else { return [] }
        var seen = Set<String>()
        return entries.filter { seen.insert($0.id).inserted }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }()
    static let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    static func normalized(_ text: String) -> String {
        text.lowercased().filter { $0.isLetter || $0.isNumber || $0 == "+" }
    }

    // Only whole model names and explicit aliases. Prefix matching would confuse e.g.
    // QC35 with QC35 II, WH with WF, and the two QuietComfort Ultra form factors.
    private static let lookup: [String: Self] = {
        var candidates: [String: Set<Self>] = [:]
        for entry in all {
            for alias in [entry.name, entry.brand + entry.model, entry.model] + entry.aliases {
                let key = normalized(alias)
                if !key.isEmpty { candidates[key, default: []].insert(entry) }
            }
        }
        return candidates.compactMapValues { $0.count == 1 ? $0.first : nil }
    }()

    static func match(_ device: DeviceDescriptor) -> Self? {
        let vendor = normalized(device.manufacturer ?? "")
        let knownBrands = ["sony", "bose", "samsung", "jbl", "sennheiser", "apple", "beats", "huawei"]
        for text in [device.model, device.name].compactMap({ $0 }) {
            let value = normalized(text)
            guard !value.isEmpty, let entry = lookup[value] ?? lookup[vendor + value] else { continue }
            let brand = normalized(entry.brand)
            if let known = knownBrands.first(where: { vendor.hasPrefix($0) }),
               known != brand && !(known == "apple" && brand == "beats") { continue }
            // Avoid treating generic nicknames like "Crusher", "Major IV" or "A30" as a device.
            if value == normalized(entry.model), !vendor.contains(brand),
               !entry.aliases.map(normalized).contains(value), !value.hasPrefix("airpods") { continue }
            return entry
        }
        return nil
    }

    func matches(search: String) -> Bool {
        let needle = Self.normalized(search)
        return needle.isEmpty || ([name, brand + model] + aliases).contains { Self.normalized($0).contains(needle) }
    }
}

/// Local display preferences keyed by accessory identity. Nothing in the Health archive is rewritten.
struct ModelAssignments {
    private let defaults: UserDefaults
    private static let key = "collection.modelAssignments.v1"
    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    var values: [String: String] { defaults.dictionary(forKey: Self.key) as? [String: String] ?? [:] }
    func set(_ choice: String?, for id: String) {
        var next = values
        next[id] = choice
        defaults.set(next, forKey: Self.key)
    }

    func applying(to snapshot: LibrarySnapshot) -> LibrarySnapshot {
        let choices = values
        guard !choices.isEmpty else { return snapshot }
        var result = snapshot
        for index in result.devices.indices {
            let pair = result.devices[index]
            guard !pair.isUnattributed, let id = choices[pair.id] else { continue }
            if let entry = CollectionModel.byID[id] {
                result.devices[index].model = entry.info
            } else if id == "HeadphoneGeneric" || id == "EarbudsGeneric" {
                let buds = id == "EarbudsGeneric"
                let label = pair.collectionName
                result.devices[index].model = HeadphoneModelInfo(
                    productID: nil, marketingName: label, shortName: label, key: .genericCard(buds ? .earbuds : .overEar),
                    symbol: buds ? "earbuds" : "headphones", fallbackSymbol: "headphones", isApple: false)
            }
        }
        return result
    }
}
