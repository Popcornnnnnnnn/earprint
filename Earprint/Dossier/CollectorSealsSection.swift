import SwiftUI

/// Visual styling for individual Collector Seal medallions, tuned for WCAG AA contrast
/// in both Light and Dark appearances.
extension CollectorSealKind {
    func accent(for colorScheme: ColorScheme) -> Color {
        switch self {
        case .guardianOfQuiet:
            return colorScheme == .light
                ? Color(red: 0.08, green: 0.45, blue: 0.24)
                : Color(red: 0.38, green: 0.85, blue: 0.56)
        case .whisperCollector:
            return colorScheme == .light
                ? Color(red: 0.04, green: 0.44, blue: 0.48)
                : Color(red: 0.36, green: 0.86, blue: 0.88)
        case .marathoner:
            return colorScheme == .light
                ? Color(red: 0.66, green: 0.31, blue: 0.04)
                : Color(red: 0.98, green: 0.67, blue: 0.32)
        case .nightOwl:
            return colorScheme == .light
                ? Color(red: 0.24, green: 0.27, blue: 0.66)
                : Color(red: 0.64, green: 0.70, blue: 0.98)
        case .steadyRhythm:
            return colorScheme == .light
                ? Color(red: 0.11, green: 0.36, blue: 0.70)
                : Color(red: 0.48, green: 0.75, blue: 0.98)
        case .club365:
            return colorScheme == .light
                ? Color(red: 0.56, green: 0.38, blue: 0.04)
                : Theme.trophyGold
        }
    }
}

/// Dossier tile showing unlocked and in-progress Collector Seals for a single headphone pair.
struct DossierCollectorSealsCard: View {
    let evaluations: [CollectorSealEvaluation]
    let calendar: Calendar

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.locale) private var locale

    private var resolvedLanguage: AppLanguage {
        AppLanguage.systemResolved(preferredLanguages: [locale.identifier])
    }

    var body: some View {
        let unlockedCount = evaluations.filter(\.isUnlocked).count
        let isAX = dynamicTypeSize.isAccessibilitySize
        let headerLayout = isAX
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))

        VStack(alignment: .leading, spacing: 14) {
            headerLayout {
                Text(verbatim: resolvedLanguage.text("Collector Seals"))
                    .font(.headline.weight(.bold))
                    .foregroundStyle(DossierPalette.primaryText)
                    .accessibilityAddTraits(.isHeader)
                if !isAX { Spacer(minLength: 8) }
                Text(verbatim: resolvedLanguage.text("%1$lld of %2$lld earned", unlockedCount, evaluations.count))
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(DossierPalette.dim)
            }

            CollectorSealGrid(
                items: evaluations.map { eval in
                    let footer: String
                    if eval.isUnlocked {
                        footer = eval.unlockedDate.map {
                            DateText.shortMonthYear($0, calendar: calendar, locale: resolvedLanguage.locale)
                        } ?? resolvedLanguage.text("Earned")
                    } else {
                        footer = eval.progressSummary(in: resolvedLanguage)
                    }
                    return CollectorSealTileModel(
                        kind: eval.kind,
                        isUnlocked: eval.isUnlocked,
                        progress: eval.progress,
                        footerText: footer,
                        useElevatedCanvas: false
                    )
                },
                resolvedLanguage: resolvedLanguage
            )
        }
        .dossierTile()
    }
}

/// Collection-level Collector Seals section displayed inside `CardTiersView`.
struct BinderCollectorSealsSection: View {
    let summaries: [CollectorSealBinderSummary]
    var calendar: Calendar = .current
    var accent: Color = Rarity.bronze.accent

    @Environment(\.locale) private var locale

    private var resolvedLanguage: AppLanguage {
        AppLanguage.systemResolved(preferredLanguages: [locale.identifier])
    }

    var body: some View {
        let unlockedCount = summaries.filter(\.isUnlocked).count

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(verbatim: resolvedLanguage.text("COLLECTOR SEALS"))
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .tracking(1.6)
                    .foregroundStyle(Theme.secondaryText)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Text(verbatim: "\(unlockedCount)/\(summaries.count)")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Theme.surfaceFill, in: Capsule())
                    .foregroundStyle(accent)
            }
            .padding(.horizontal, 2)

            CollectorSealGrid(
                items: summaries.map { summary in
                    let footer: String
                    if summary.isUnlocked {
                        footer = summary.compactAttribution(calendar: calendar, language: resolvedLanguage)
                            ?? resolvedLanguage.text("Unlocked")
                    } else {
                        footer = summary.lockedDetail(language: resolvedLanguage)
                    }
                    return CollectorSealTileModel(
                        kind: summary.kind,
                        isUnlocked: summary.isUnlocked,
                        progress: summary.progress,
                        footerText: footer,
                        useElevatedCanvas: true
                    )
                },
                resolvedLanguage: resolvedLanguage
            )
        }
    }
}

// MARK: - Shared Symmetrical Grid & Medallion Tile

private struct CollectorSealTileModel: Identifiable {
    let kind: CollectorSealKind
    let isUnlocked: Bool
    let progress: Double
    let footerText: String
    /// `true` when rendered directly on `Theme.canvas` (CardTiersView), `false` when nested inside a `.dossierTile()` card.
    let useElevatedCanvas: Bool

    var id: CollectorSealKind { kind }
}

private struct CollectorSealGrid: View {
    let items: [CollectorSealTileModel]
    let resolvedLanguage: AppLanguage

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: 10) {
                ForEach(items) { item in
                    CollectorSealTile(model: item, resolvedLanguage: resolvedLanguage)
                }
            }
        } else {
            let rowPairs = stride(from: 0, to: items.count, by: 2).map { start in
                Array(items[start..<min(start + 2, items.count)])
            }
            Grid(horizontalSpacing: 10, verticalSpacing: 10) {
                ForEach(Array(rowPairs.enumerated()), id: \.offset) { _, pair in
                    GridRow {
                        ForEach(pair) { item in
                            CollectorSealTile(model: item, resolvedLanguage: resolvedLanguage)
                        }
                        if pair.count == 1 {
                            Color.clear
                                .gridCellUnsizedAxes([.vertical])
                        }
                    }
                }
            }
        }
    }
}

private struct CollectorSealTile: View {
    let model: CollectorSealTileModel
    let resolvedLanguage: AppLanguage

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let accent = model.kind.accent(for: colorScheme)
        let isLight = colorScheme == .light
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        let titleText = resolvedLanguage.text(model.kind.titleKey)
        let requirementText = resolvedLanguage.text(model.kind.requirementKey)
        let statusAccessibility = model.isUnlocked
            ? resolvedLanguage.text("Earned")
            : resolvedLanguage.text("In progress")

        let cardFill: Color = {
            if model.isUnlocked {
                return model.useElevatedCanvas
                    ? Theme.card
                    : accent.opacity(isLight ? 0.08 : 0.13)
            } else {
                return model.useElevatedCanvas
                    ? Theme.card
                    : DossierPalette.surfaceFill
            }
        }()

        let borderColor: Color = {
            if model.isUnlocked {
                return accent.opacity(isLight ? 0.78 : 0.52)
            } else {
                return isLight
                    ? Color.black.opacity(0.40)
                    : Color.white.opacity(0.26)
            }
        }()

        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 8) {
                ZStack {
                    Circle()
                        .fill(model.isUnlocked
                            ? accent.opacity(isLight ? 0.14 : 0.22)
                            : DossierPalette.surfaceFill)
                        .frame(width: 34, height: 34)
                        .overlay(
                            Circle()
                                .strokeBorder(
                                    model.isUnlocked ? accent.opacity(isLight ? 0.42 : 0.55) : DossierPalette.hairline,
                                    lineWidth: 1.2
                                )
                        )
                    Image(systemName: model.kind.symbol)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(model.isUnlocked ? accent : DossierPalette.dim)
                        .accessibilityHidden(true)
                }

                Spacer(minLength: 4)

                if model.isUnlocked {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(accent)
                        .accessibilityHidden(true)
                } else {
                    let pct = min(99, max(0, Int(floor(min(max(model.progress, 0), 1) * 100))))
                    Text(verbatim: "\(pct)%")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(DossierPalette.dim)
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: titleText)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(model.isUnlocked ? DossierPalette.primaryText : DossierPalette.primaryText.opacity(0.84))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                Text(verbatim: requirementText)
                    .font(.caption)
                    .foregroundStyle(DossierPalette.dim)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 2)

            if model.isUnlocked {
                Text(verbatim: model.footerText)
                    .font(.caption2.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(accent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            } else {
                VStack(alignment: .leading, spacing: 5) {
                    GeometryReader { geo in
                        let clamped = min(max(model.progress, 0), 1)
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(isLight ? Color.black.opacity(0.42) : Color.white.opacity(0.36))
                            if clamped > 0 {
                                Capsule()
                                    .fill(accent.opacity(isLight ? 0.82 : 0.88))
                                    .frame(width: min(geo.size.width, max(5, geo.size.width * clamped)))
                            }
                        }
                    }
                    .frame(height: 4.5)

                    Text(verbatim: model.footerText)
                        .font(.caption2.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(DossierPalette.dim)
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                }
            }
        }
        .padding(13)
        .frame(
            maxWidth: .infinity,
            minHeight: dynamicTypeSize.isAccessibilitySize ? nil : 164,
            maxHeight: .infinity,
            alignment: .topLeading
        )
        .background {
            if model.isUnlocked && model.useElevatedCanvas {
                shape.fill(cardFill)
                    .overlay(shape.fill(accent.opacity(isLight ? 0.055 : 0.11)))
            } else {
                shape.fill(cardFill)
            }
        }
        .overlay(shape.strokeBorder(borderColor, lineWidth: model.isUnlocked ? 1.35 : 1.0))
        .shadow(
            color: (model.useElevatedCanvas && isLight) ? Theme.cardShadow.opacity(0.55) : .clear,
            radius: 6,
            y: 2
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(titleText), \(statusAccessibility), \(requirementText), \(model.footerText)")
    }
}
