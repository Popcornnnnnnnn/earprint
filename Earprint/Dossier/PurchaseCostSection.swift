import SwiftUI

/// Overview tile displaying purchase price, lifetime cost per hour, and cost per day owned.
/// Only rendered when the user has recorded an optional purchase price on the card.
struct DossierPurchaseValueCard: View {
    let snapshot: PurchaseCostSnapshot
    let accent: Color
    let calendar: Calendar
    var onEdit: (() -> Void)? = nil

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.locale) private var locale

    private var resolvedLanguage: AppLanguage {
        AppLanguage.systemResolved(preferredLanguages: [locale.identifier])
    }

    var body: some View {
        let displayLocale = resolvedLanguage.locale
        let isAX = dynamicTypeSize.isAccessibilitySize
        let priceText = PurchaseCostMetrics.formatCurrency(
            snapshot.purchasePrice,
            currencyCode: snapshot.currencyCode,
            locale: displayLocale,
            compactWhole: true
        )
        let perHourText = snapshot.lifetimeCostPerHour.map {
            PurchaseCostMetrics.formatCurrency($0, currencyCode: snapshot.currencyCode, locale: displayLocale)
        } ?? "—"
        let perDayText = snapshot.costPerDayOwned.map {
            PurchaseCostMetrics.formatCurrency($0, currencyCode: snapshot.currencyCode, locale: displayLocale)
        } ?? "—"

        let daysSubtitle: String? = snapshot.daysOwned.map { days in
            if snapshot.isRetired {
                return resolvedLanguage.text("%lldd career", days)
            }
            return resolvedLanguage.text("%lldd owned", days)
        }

        let headerLayout = isAX
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))

        VStack(alignment: .leading, spacing: 14) {
            headerLayout {
                Text(verbatim: resolvedLanguage.text("Cost & Value"))
                    .font(.headline.weight(.bold))
                    .foregroundStyle(DossierPalette.primaryText)
                    .accessibilityAddTraits(.isHeader)

                if !isAX { Spacer(minLength: 8) }

                HStack(spacing: 8) {
                    if let purchaseDate = snapshot.purchaseDate {
                        Text(verbatim: resolvedLanguage.text("Bought %@", DateText.dotted(purchaseDate, calendar: calendar)))
                            .font(.caption.weight(.medium))
                            .monospacedDigit()
                            .foregroundStyle(DossierPalette.dim)
                            .lineLimit(1)
                    }
                    if let onEdit {
                        Button(action: onEdit) {
                            Text(verbatim: resolvedLanguage.text("Edit"))
                                .font(.caption.weight(.bold))
                                .foregroundStyle(accent)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .frame(minHeight: 29)
                                .background(accent.opacity(colorScheme == .light ? 0.12 : 0.18), in: Capsule())
                                .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(resolvedLanguage.text("Edit purchase details"))
                    }
                }
            }

            if isAX {
                VStack(alignment: .leading, spacing: 10) {
                    costMetricCell(
                        title: resolvedLanguage.text("Cost / hour"),
                        value: perHourText,
                        subtitle: resolvedLanguage.text("All-time"),
                        valueColor: accent,
                        isLeading: true
                    )
                    Rectangle().fill(DossierPalette.hairline).frame(height: 1)
                    costMetricCell(
                        title: resolvedLanguage.text("Cost / day"),
                        value: perDayText,
                        subtitle: daysSubtitle,
                        valueColor: DossierPalette.primaryText,
                        isLeading: true
                    )
                    Rectangle().fill(DossierPalette.hairline).frame(height: 1)
                    costMetricCell(
                        title: resolvedLanguage.text("Purchase price"),
                        value: priceText,
                        subtitle: snapshot.currencyCode,
                        valueColor: DossierPalette.primaryText,
                        isLeading: true
                    )
                }
            } else {
                HStack(spacing: 0) {
                    costMetricCell(
                        title: resolvedLanguage.text("Cost / hour"),
                        value: perHourText,
                        subtitle: resolvedLanguage.text("All-time"),
                        valueColor: accent,
                        isLeading: true
                    )
                    Rectangle()
                        .fill(DossierPalette.hairline)
                        .frame(width: 1)
                        .padding(.vertical, 2)
                    costMetricCell(
                        title: resolvedLanguage.text("Cost / day"),
                        value: perDayText,
                        subtitle: daysSubtitle,
                        valueColor: DossierPalette.primaryText,
                        isLeading: false
                    )
                    Rectangle()
                        .fill(DossierPalette.hairline)
                        .frame(width: 1)
                        .padding(.vertical, 2)
                    costMetricCell(
                        title: resolvedLanguage.text("Purchase price"),
                        value: priceText,
                        subtitle: snapshot.currencyCode,
                        valueColor: DossierPalette.primaryText,
                        isLeading: false
                    )
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .dossierTile()
    }

    private func costMetricCell(
        title: String,
        value: String,
        subtitle: String?,
        valueColor: Color,
        isLeading: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(verbatim: title)
                .font(.caption.weight(.medium))
                .foregroundStyle(DossierPalette.dim)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Text(verbatim: value)
                .font(.system(.title3, design: .rounded, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(valueColor)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            if let subtitle {
                Text(verbatim: subtitle)
                    .font(.caption2.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(DossierPalette.dim)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .padding(.leading, dynamicTypeSize.isAccessibilitySize ? 0 : (isLeading ? 0 : 10))
        .padding(.trailing, dynamicTypeSize.isAccessibilitySize ? 0 : 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Compact period-aware cost strip displayed on the Activity tab when a purchase price is recorded.
struct ActivityPeriodCostStrip: View {
    let snapshot: PurchaseCostSnapshot
    let accent: Color

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.locale) private var locale

    private var resolvedLanguage: AppLanguage {
        AppLanguage.systemResolved(preferredLanguages: [locale.identifier])
    }

    var body: some View {
        let displayLocale = resolvedLanguage.locale
        let isAX = dynamicTypeSize.isAccessibilitySize
        let periodRate = snapshot.periodCostPerHour.map {
            PurchaseCostMetrics.formatCurrency($0, currencyCode: snapshot.currencyCode, locale: displayLocale)
        } ?? "—"
        let lifetimeRate = snapshot.lifetimeCostPerHour.map {
            PurchaseCostMetrics.formatCurrency($0, currencyCode: snapshot.currencyCode, locale: displayLocale)
        } ?? "—"
        let periodWindowTitle = resolvedLanguage.text(snapshot.period.windowTitle)

        Group {
            if isAX {
                VStack(alignment: .leading, spacing: 10) {
                    metricBlock(
                        eyebrow: periodWindowTitle,
                        value: periodRate,
                        unit: snapshot.periodCostPerHour != nil ? resolvedLanguage.text("/ hr") : nil,
                        valueColor: accent
                    )
                    if snapshot.period != .all {
                        Rectangle().fill(DossierPalette.hairline).frame(height: 1)
                        metricBlock(
                            eyebrow: resolvedLanguage.text("All-time"),
                            value: lifetimeRate,
                            unit: snapshot.lifetimeCostPerHour != nil ? resolvedLanguage.text("/ hr") : nil,
                            valueColor: DossierPalette.primaryText
                        )
                    }
                }
            } else {
                HStack(spacing: 12) {
                    metricBlock(
                        eyebrow: periodWindowTitle,
                        value: periodRate,
                        unit: snapshot.periodCostPerHour != nil ? resolvedLanguage.text("/ hr") : nil,
                        valueColor: accent
                    )
                    if snapshot.period != .all {
                        Rectangle()
                            .fill(DossierPalette.hairline)
                            .frame(width: 1, height: 32)
                        metricBlock(
                            eyebrow: resolvedLanguage.text("All-time"),
                            value: lifetimeRate,
                            unit: snapshot.lifetimeCostPerHour != nil ? resolvedLanguage.text("/ hr") : nil,
                            valueColor: DossierPalette.primaryText
                        )
                    }
                }
            }
        }
        .dossierTile(padding: 14)
    }

    private func metricBlock(eyebrow: String, value: String, unit: String?, valueColor: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: resolvedLanguage.text("Cost / hour · %@", eyebrow))
                .font(.caption.weight(.medium))
                .foregroundStyle(DossierPalette.dim)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(verbatim: value)
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(valueColor)
                if let unit {
                    Text(verbatim: unit)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(DossierPalette.dim)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
