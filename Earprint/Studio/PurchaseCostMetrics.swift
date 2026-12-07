import Foundation

/// Derived purchase cost metrics for one headphone card across lifetime and active period windows.
struct PurchaseCostSnapshot: Equatable, Sendable {
    let purchasePrice: Double
    let currencyCode: String
    let purchaseDate: Date?
    /// Inclusive calendar days owned up to `referenceDate` (frozen at retirement when vaulted).
    let daysOwned: Int?
    let lifetimeMinutes: Double
    let period: DossierPeriod
    let periodMinutes: Double
    let isRetired: Bool

    /// Cost per listening hour across the pair's lifetime; `nil` when zero listening minutes exist.
    var lifetimeCostPerHour: Double? {
        PurchaseCostMetrics.costPerHour(price: purchasePrice, minutes: lifetimeMinutes)
    }

    /// Cost per listening hour within the active `period` window; `nil` when zero minutes exist in that period.
    var periodCostPerHour: Double? {
        PurchaseCostMetrics.costPerHour(price: purchasePrice, minutes: periodMinutes)
    }

    /// Amortized purchase price per calendar day owned; `nil` when ownership start is unavailable or in the future.
    var costPerDayOwned: Double? {
        guard let daysOwned, daysOwned > 0 else { return nil }
        let value = purchasePrice / Double(daysOwned)
        return value.isFinite ? value : nil
    }
}

/// Pure on-device purchase cost calculations, parsing, and locale-aware currency formatting.
enum PurchaseCostMetrics {

    static let curatedCurrencyCodes: [String] = [
        "USD", "CNY", "EUR", "GBP", "JPY", "SGD", "HKD", "TWD", "CAD", "AUD", "KRW", "CHF"
    ]

    static func defaultCurrencyCode(for locale: Locale = .current, systemLocale: Locale = .current) -> String {
        if let code = validISOCurrencyCode(locale.currency?.identifier) {
            return code
        }
        if locale.identifier.lowercased().hasPrefix("zh") {
            return "CNY"
        }
        if let systemCode = validISOCurrencyCode(systemLocale.currency?.identifier) {
            return systemCode
        }
        return "USD"
    }

    private static func validISOCurrencyCode(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let upper = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard upper.count == 3,
              upper.unicodeScalars.allSatisfy({ $0.value >= 65 && $0.value <= 90 }) else {
            return nil
        }
        return upper
    }

    static func selectableCurrencyCodes(for locale: Locale = .current, including currentCode: String? = nil) -> [String] {
        var result: [String] = []
        let candidates = [currentCode, defaultCurrencyCode(for: locale)].compactMap { $0 } + curatedCurrencyCodes
        for code in candidates {
            let upper = code.uppercased()
            if !result.contains(upper) {
                result.append(upper)
            }
        }
        return result
    }

    /// Safe cost-per-hour calculation with strict zero-division and non-finite guards.
    static func costPerHour(price: Double, minutes: Double) -> Double? {
        guard price.isFinite, price > 0, minutes.isFinite, minutes > 0 else { return nil }
        let hours = minutes / 60.0
        guard hours > 0 else { return nil }
        let value = price / hours
        return value.isFinite ? value : nil
    }

    /// Inclusive calendar days owned from `start` through `end`, returning `nil` if `start` is after `end`.
    static func inclusiveDaysOwned(from start: Date, to end: Date, calendar: Calendar) -> Int? {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        let sComps = calendar.dateComponents([.year, .month, .day], from: start)
        let eComps = calendar.dateComponents([.year, .month, .day], from: end)
        guard let sUTC = utc.date(from: DateComponents(year: sComps.year, month: sComps.month, day: sComps.day)),
              let eUTC = utc.date(from: DateComponents(year: eComps.year, month: eComps.month, day: eComps.day)),
              let delta = utc.dateComponents([.day], from: sUTC, to: eUTC).day else {
            return nil
        }
        guard delta >= 0 else { return nil }
        return delta + 1
    }

    static func snapshot(
        customization: CardCustomization?,
        dossier: DeviceDossier,
        period: DossierPeriod = .all,
        fallbackLocale: Locale = .current
    ) -> PurchaseCostSnapshot? {
        guard let clean = customization?.sanitized, let price = clean.purchasePrice else { return nil }
        let currency = clean.purchaseCurrencyCode ?? defaultCurrencyCode(for: fallbackLocale)
        let start = clean.purchaseDate ?? dossier.firstWear
        let daysOwned = start.flatMap { inclusiveDaysOwned(from: $0, to: dossier.now, calendar: dossier.calendar) }
        let periodStats = dossier.stats(period)
        return PurchaseCostSnapshot(
            purchasePrice: price,
            currencyCode: currency,
            purchaseDate: clean.purchaseDate,
            daysOwned: daysOwned,
            lifetimeMinutes: dossier.lifetimeMinutes,
            period: period,
            periodMinutes: periodStats.totalMinutes,
            isRetired: dossier.isRetired
        )
    }

    /// Parses user-entered price text supporting both dot and comma decimals, thousands separators, and currency symbols.
    static func parsePrice(_ raw: String, locale: Locale = .current) -> Double? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // Reject explicit negative signs or non-numeric garbage early.
        if trimmed.contains("-") || trimmed.contains("−") { return nil }

        // Strip common currency symbols and whitespace, keeping digits, '.', and ','.
        let allowed = CharacterSet(charactersIn: "0123456789.,")
        var filtered = ""
        for scalar in trimmed.unicodeScalars {
            if allowed.contains(scalar) {
                filtered.unicodeScalars.append(scalar)
            } else if CharacterSet.whitespacesAndNewlines.contains(scalar)
                || scalar == "$" || scalar == "¥" || scalar == "￥"
                || scalar == "€" || scalar == "£" || scalar == "₩" {
                continue
            } else {
                return nil
            }
        }
        guard !filtered.isEmpty else { return nil }

        let normalized: String
        let dotCount = filtered.filter { $0 == "." }.count
        let commaCount = filtered.filter { $0 == "," }.count
        let prefersCommaDecimal = locale.decimalSeparator == ","

        if dotCount > 0 && commaCount > 0 {
            // Both separators present: whichever appears last is the decimal separator.
            if let lastDot = filtered.lastIndex(of: "."), let lastComma = filtered.lastIndex(of: ",") {
                if lastDot > lastComma {
                    normalized = filtered.replacingOccurrences(of: ",", with: "")
                } else {
                    normalized = filtered.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")
                }
            } else {
                return nil
            }
        } else if commaCount == 1 && dotCount == 0 {
            let parts = filtered.split(separator: ",", omittingEmptySubsequences: false)
            if parts.count == 2, parts[1].count <= 2 {
                // e.g. "249,50" (decimal comma)
                normalized = filtered.replacingOccurrences(of: ",", with: ".")
            } else if parts.count == 2, parts[1].count == 3, !prefersCommaDecimal {
                // e.g. "1,899" in dot-decimal locales
                normalized = filtered.replacingOccurrences(of: ",", with: "")
            } else if prefersCommaDecimal {
                normalized = filtered.replacingOccurrences(of: ",", with: ".")
            } else {
                return nil
            }
        } else if dotCount == 1 && commaCount == 0 {
            let parts = filtered.split(separator: ".", omittingEmptySubsequences: false)
            if parts.count == 2, parts[1].count == 3, prefersCommaDecimal {
                // e.g. "1.899" in comma-decimal locales (thousands separator)
                normalized = filtered.replacingOccurrences(of: ".", with: "")
            } else {
                normalized = filtered
            }
        } else if commaCount > 1 && dotCount == 0 {
            normalized = filtered.replacingOccurrences(of: ",", with: "")
        } else if dotCount > 1 && commaCount == 0 {
            if prefersCommaDecimal {
                normalized = filtered.replacingOccurrences(of: ".", with: "")
            } else {
                return nil
            }
        } else {
            normalized = filtered
        }

        guard let parsed = Double(normalized),
              parsed.isFinite,
              parsed > 0,
              parsed <= CardCustomization.maxPurchasePrice else {
            return nil
        }
        let rounded = (parsed * 100).rounded() / 100
        return rounded > 0 ? rounded : nil
    }

    static func formatEditablePrice(_ price: Double?, locale: Locale = .current) -> String {
        guard let price, price.isFinite, price > 0 else { return "" }
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = locale
        formatter.usesGroupingSeparator = false
        let isWhole = abs(price - price.rounded()) < 0.005
        formatter.minimumFractionDigits = isWhole ? 0 : 2
        formatter.maximumFractionDigits = isWhole ? 0 : 2
        return formatter.string(from: NSNumber(value: price))
            ?? (isWhole ? String(format: "%.0f", price) : String(format: "%.2f", price))
    }

    /// Formats an amount in the saved currency using the given display locale.
    /// Whole purchase amounts omit `.00` when `compactWhole` is true; per-hour/day rates keep standard currency precision.
    static func formatCurrency(
        _ amount: Double,
        currencyCode: String,
        locale: Locale = .current,
        compactWhole: Bool = false
    ) -> String {
        guard amount.isFinite else { return "—" }
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = currencyCode
        formatter.locale = locale
        if compactWhole && abs(amount - amount.rounded()) < 0.005 {
            formatter.maximumFractionDigits = 0
            formatter.minimumFractionDigits = 0
        }
        return formatter.string(from: NSNumber(value: amount)) ?? String(format: "%.2f %@", amount, currencyCode)
    }

    static func currencySymbol(for currencyCode: String, locale: Locale = .current) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = currencyCode
        formatter.locale = locale
        return formatter.currencySymbol ?? currencyCode
    }
}
