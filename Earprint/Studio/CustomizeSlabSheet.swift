import SwiftUI

struct CustomizeSlabSheet: View {
    let card: HeadphoneCard
    let dossier: DeviceDossier

    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.proAccess) private var proAccess
    @Environment(ProEntitlementStore.self) private var proStore: ProEntitlementStore?
    @Environment(SlabCustomizationStore.self) private var customizationStore: SlabCustomizationStore?
    @State private var draft = CardCustomization()
    @State private var original: CardCustomization?
    @State private var priceInput = ""
    @State private var currencyCode = ""
    @State private var hasPurchaseDate = false
    @State private var purchaseDateDraft = Date()
    @State private var paywallFeature: ProFeature?

    private var store: SlabCustomizationStore { customizationStore ?? .shared }

    private var resolvedLanguage: AppLanguage {
        AppLanguage.systemResolved(preferredLanguages: [locale.identifier])
    }

    private var effectiveCurrencyCode: String {
        currencyCode.isEmpty ? PurchaseCostMetrics.defaultCurrencyCode(for: locale) : currencyCode
    }

    private var parsedPrice: Double? {
        PurchaseCostMetrics.parsePrice(priceInput, locale: locale)
    }

    /// WCAG 1.4.11 >= 3:1 interactive input boundary stroke against `DossierPalette.panel`.
    private var inputControlBorder: Color {
        colorScheme == .light
            ? Color(red: 0.54, green: 0.56, blue: 0.62)
            : Color(red: 0.39, green: 0.41, blue: 0.48)
    }

    private var hasInvalidPriceInput: Bool {
        !priceInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && parsedPrice == nil
    }

    private var liveDraftWithPurchase: CardCustomization {
        var copy = draft
        copy.purchasePrice = parsedPrice
        copy.purchaseCurrencyCode = parsedPrice != nil ? effectiveCurrencyCode : nil
        copy.purchaseDate = hasPurchaseDate ? purchaseDateDraft : nil
        return copy
    }

    var body: some View {
        let accent = DossierContrast.accentColor(rarity: card.rarity, proFoil: nil, colorScheme: colorScheme)

        NavigationStack {
            VStack(spacing: 0) {
                let preview = liveDraftWithPurchase.sanitized
                VStack(spacing: 6) {
                    GradingSlab(
                        card: card,
                        dossier: dossier,
                        tilt: CGSize(width: 0.24, height: -0.16),
                        animateSeal: false,
                        proFoil: preview.proFoil,
                        engravedSubtitle: preview.engravedTitle,
                        customSerialTag: preview.customSerial,
                        usesSavedCustomization: false
                    )
                    .scaleEffect(0.50)
                    .frame(width: SlabMetrics.width * 0.50, height: SlabMetrics.height * 0.50)
                    .rotation3DEffect(.degrees(4), axis: (x: 0, y: 1, z: 0), perspective: 0.7)
                    .shadow(color: (preview.proFoil?.glow ?? card.rarity.glow).opacity(colorScheme == .light ? 0.14 : 0.26), radius: 14, y: 6)
                }
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity)
                .background(DossierPalette.surfaceFill.opacity(0.6))
                .overlay(alignment: .bottom) {
                    Rectangle().fill(DossierPalette.hairline).frame(height: 1)
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        purchaseSection(accent: accent)

                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text(verbatim: resolvedLanguage.text("Foil finish")).font(.headline)
                                Spacer()
                                if liveDraftWithPurchase != CardCustomization() {
                                    Button(resolvedLanguage.text("Reset")) {
                                        withAnimation(.snappy(duration: 0.2)) {
                                            draft = CardCustomization()
                                            priceInput = ""
                                            currencyCode = PurchaseCostMetrics.defaultCurrencyCode(for: locale)
                                            hasPurchaseDate = false
                                            purchaseDateDraft = min(dossier.firstWear ?? Date(), Date())
                                        }
                                    }
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(accent)
                                }
                            }
                            swatch(nil)
                            ForEach(ProFoilStyle.allCases) { style in
                                swatch(style)
                            }
                        }

                        VStack(alignment: .leading, spacing: 10) {
                            Text(verbatim: resolvedLanguage.text("Slab engraving")).font(.headline)

                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(verbatim: resolvedLanguage.text("Title")).font(.caption.weight(.semibold)).foregroundStyle(DossierPalette.dim)
                                    Spacer()
                                    Text("\(min(draft.engravedTitle.count, 24))/24")
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(DossierPalette.faint)
                                }
                                TextField(resolvedLanguage.text("Engraved title"), text: $draft.engravedTitle)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 10)
                                    .background(DossierPalette.panel, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DossierPalette.hairline, lineWidth: 1))
                            }

                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(verbatim: resolvedLanguage.text("Serial tag")).font(.caption.weight(.semibold)).foregroundStyle(DossierPalette.dim)
                                    Spacer()
                                    Text("\(min(draft.customSerial.count, 16))/16")
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(DossierPalette.faint)
                                }
                                TextField(resolvedLanguage.text("Serial tag"), text: $draft.customSerial)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 10)
                                    .background(DossierPalette.panel, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DossierPalette.hairline, lineWidth: 1))
                            }

                            Text(verbatim: resolvedLanguage.text("Up to 24 characters for the title and 16 for the serial tag."))
                                .font(.footnote)
                                .foregroundStyle(DossierPalette.dim)
                        }
                    }
                    .padding()
                    .frame(maxWidth: 540)
                    .frame(maxWidth: .infinity)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .foregroundStyle(DossierPalette.primaryText)
            .background(DossierPalette.ink.ignoresSafeArea())
            .navigationTitle(resolvedLanguage.text("Customize Slab"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(resolvedLanguage.text("Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(resolvedLanguage.text("Save"), action: save)
                        .disabled(hasInvalidPriceInput)
                }
            }
            .onAppear {
                guard original == nil else { return }
                let stored = store.customization(for: card)
                // Mirror share-sheet entitlement behavior so lapsed-Pro users do not see
                // locked Pro fields pre-selected or re-persisted under a merged card ID.
                let effectiveStored = CardCustomization(
                    proFoil: proAccess.isUnlocked(.foilShaders) ? stored.proFoil : nil,
                    engravedTitle: proAccess.isUnlocked(.slabEngraving) ? stored.engravedTitle : "",
                    customSerial: proAccess.isUnlocked(.slabEngraving) ? stored.customSerial : "",
                    purchasePrice: stored.purchasePrice,
                    purchaseCurrencyCode: stored.purchaseCurrencyCode,
                    purchaseDate: stored.purchaseDate
                ).sanitized
                original = effectiveStored
                draft = effectiveStored
                priceInput = PurchaseCostMetrics.formatEditablePrice(effectiveStored.purchasePrice, locale: locale)
                currencyCode = effectiveStored.purchaseCurrencyCode
                    ?? PurchaseCostMetrics.defaultCurrencyCode(for: locale)
                let now = Date()
                if let savedDate = effectiveStored.purchaseDate {
                    hasPurchaseDate = true
                    purchaseDateDraft = min(savedDate, now)
                } else {
                    hasPurchaseDate = false
                    purchaseDateDraft = min(dossier.firstWear ?? now, now)
                }
            }
            .sheet(item: $paywallFeature) { feature in
                if let proStore {
                    PaywallView(store: proStore, highlightedFeature: feature)
                        .environment(\.locale, locale)
                        .preferredColorScheme(colorScheme)
                }
            }
        }
    }

    // MARK: - Purchase & Cost Section

    @ViewBuilder
    private func purchaseSection(accent: Color) -> some View {
        let displayLocale = resolvedLanguage.locale
        let codes = PurchaseCostMetrics.selectableCurrencyCodes(for: displayLocale, including: effectiveCurrencyCode)
        let previewSnapshot = PurchaseCostMetrics.snapshot(
            customization: liveDraftWithPurchase,
            dossier: dossier,
            period: .all,
            fallbackLocale: displayLocale
        )
        let hasAnyPurchaseInput = !priceInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || hasPurchaseDate

        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: resolvedLanguage.text("Purchase & Cost"))
                    .font(.headline)
                Spacer()
                if hasAnyPurchaseInput {
                    Button(resolvedLanguage.text("Clear")) {
                        withAnimation(.snappy(duration: 0.2)) {
                            priceInput = ""
                            hasPurchaseDate = false
                            purchaseDateDraft = min(dossier.firstWear ?? Date(), Date())
                        }
                    }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(accent)
                    .frame(minWidth: 44, minHeight: 32, alignment: .trailing)
                    .contentShape(Rectangle())
                } else {
                    Text(verbatim: resolvedLanguage.text("Optional"))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(DossierPalette.dim)
                }
            }

            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(verbatim: resolvedLanguage.text("Purchase price"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(DossierPalette.dim)

                    HStack(spacing: 8) {
                        Menu {
                            ForEach(codes, id: \.self) { code in
                                Button {
                                    currencyCode = code
                                } label: {
                                    let symbol = PurchaseCostMetrics.currencySymbol(for: code, locale: displayLocale)
                                    Text(verbatim: "\(code) (\(symbol))")
                                }
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Text(verbatim: effectiveCurrencyCode)
                                    .font(.subheadline.weight(.bold))
                                    .monospacedDigit()
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.caption2.weight(.semibold))
                                    .accessibilityHidden(true)
                            }
                            .foregroundStyle(DossierPalette.primaryText)
                            .padding(.horizontal, 11)
                            .frame(minHeight: 42)
                            .background(DossierPalette.surfaceFill, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .strokeBorder(inputControlBorder, lineWidth: 1.2)
                            )
                        }
                        .accessibilityLabel(resolvedLanguage.text("Currency"))

                        TextField(resolvedLanguage.text("e.g. 249"), text: $priceInput)
                            .keyboardType(.decimalPad)
                            .monospacedDigit()
                            .padding(.horizontal, 12)
                            .frame(minHeight: 42)
                            .background(DossierPalette.panel, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .strokeBorder(hasInvalidPriceInput ? Theme.loudText : inputControlBorder, lineWidth: 1.2)
                            )
                    }

                    if hasInvalidPriceInput {
                        Text(verbatim: resolvedLanguage.text("Enter a positive amount to calculate cost per hour."))
                            .font(.caption)
                            .foregroundStyle(Theme.loudText)
                    } else if let previewSnapshot {
                        let perHour = previewSnapshot.lifetimeCostPerHour.map {
                            PurchaseCostMetrics.formatCurrency($0, currencyCode: previewSnapshot.currencyCode, locale: displayLocale)
                        }
                        let perDay = previewSnapshot.costPerDayOwned.map {
                            PurchaseCostMetrics.formatCurrency($0, currencyCode: previewSnapshot.currencyCode, locale: displayLocale)
                        }
                        HStack(spacing: 6) {
                            Image(systemName: "chart.line.downtrend.xyaxis")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(accent)
                                .accessibilityHidden(true)
                            if let perHour, let perDay {
                                Text(verbatim: resolvedLanguage.text("%1$@ / hr · %2$@ / day", perHour, perDay))
                            } else if let perHour {
                                Text(verbatim: resolvedLanguage.text("%@ / hr", perHour))
                            } else if let perDay {
                                Text(verbatim: resolvedLanguage.text("%@ / day", perDay))
                            } else {
                                Text(verbatim: resolvedLanguage.text("Cost per hour appears once listening is recorded."))
                            }
                        }
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(accent)
                        .padding(.top, 2)
                    }
                }

                Rectangle()
                    .fill(DossierPalette.hairline)
                    .frame(height: 1)

                VStack(alignment: .leading, spacing: 8) {
                    Toggle(isOn: $hasPurchaseDate.animation(.snappy(duration: 0.2))) {
                        Text(verbatim: resolvedLanguage.text("Purchase date"))
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(DossierPalette.primaryText)
                    }
                    .tint(accent)

                    if hasPurchaseDate {
                        HStack {
                            Text(verbatim: resolvedLanguage.text("Date"))
                                .font(.subheadline)
                                .foregroundStyle(DossierPalette.dim)
                            Spacer()
                            DatePicker(
                                resolvedLanguage.text("Purchase date"),
                                selection: $purchaseDateDraft,
                                in: ...Date(),
                                displayedComponents: .date
                            )
                            .datePickerStyle(.compact)
                            .labelsHidden()
                            .fixedSize()
                            .environment(\.locale, locale)
                        }
                    }
                }
            }
            .padding(14)
            .background(DossierPalette.panel, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(DossierPalette.hairline, lineWidth: 1)
            )

            Text(verbatim: resolvedLanguage.text("Stored on this device only. Used to calculate cost per listening hour and cost per day owned."))
                .font(.footnote)
                .foregroundStyle(DossierPalette.dim)
        }
    }

    private func swatch(_ style: ProFoilStyle?) -> some View {
        let isSelected = draft.proFoil == style
        let borderHighlight = style?.accent ?? card.rarity.accent
        return Button {
            draft.proFoil = style
        } label: {
            HStack(spacing: 12) {
                FoilSurface(rarity: card.rarity, tilt: CGSize(width: 0.2, height: -0.1), proFoil: style)
                    .frame(width: 54, height: 38)
                    .clipShape(.rect(cornerRadius: 8))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.18), lineWidth: 1)
                    )
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    if let style {
                        Text(verbatim: resolvedLanguage.text(style.shortName)).fontWeight(.semibold)
                        Text(verbatim: resolvedLanguage.text(style.subtitle))
                            .font(.caption)
                            .foregroundStyle(DossierPalette.dim)
                    } else {
                        Text(verbatim: resolvedLanguage.text("Default Tier")).fontWeight(.semibold)
                        Text(verbatim: resolvedLanguage.text(card.rarity.title))
                            .font(.caption)
                            .foregroundStyle(DossierPalette.dim)
                    }
                }
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(Theme.quietColor)
                } else {
                    Circle()
                        .strokeBorder(DossierPalette.hairline, lineWidth: 1.4)
                        .frame(width: 20, height: 20)
                }
            }
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(isSelected ? DossierPalette.panel : DossierPalette.surfaceFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(isSelected ? borderHighlight.opacity(0.65) : DossierPalette.hairline, lineWidth: isSelected ? 1.4 : 0.9)
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    static func requiredPaywallFeature(
        original: CardCustomization,
        updated: CardCustomization,
        proAccess: ProAccessSnapshot
    ) -> ProFeature? {
        let value = updated.sanitized
        let changesFoil = value.proFoil != nil && value.proFoil != original.proFoil
        let changesEngraving = (!value.engravedTitle.isEmpty && value.engravedTitle != original.engravedTitle)
            || (!value.customSerial.isEmpty && value.customSerial != original.customSerial)
        if changesFoil && !proAccess.isUnlocked(.foilShaders) {
            return .foilShaders
        }
        if changesEngraving && !proAccess.isUnlocked(.slabEngraving) {
            return .slabEngraving
        }
        return nil
    }

    private func save() {
        guard !hasInvalidPriceInput else { return }
        let value = liveDraftWithPurchase.sanitized
        let original = original ?? CardCustomization()
        // Purchase price and purchase date are free core features — never gated behind Pro.
        if let feature = Self.requiredPaywallFeature(original: original, updated: value, proAccess: proAccess) {
            if proStore != nil {
                paywallFeature = feature
            } else {
                ProPaywallRequester.request(feature: feature)
            }
            return
        }
        store.update(for: card, customization: value)
        dismiss()
    }
}
