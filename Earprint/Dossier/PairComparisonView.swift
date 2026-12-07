import SwiftUI

/// Head-to-head comparison ("Tale of the Tape") for any two tracked headphones.
struct PairComparisonView: View {
    let cards: [HeadphoneCard]
    var initialFirstID: String? = nil
    var isSampleData: Bool = false
    var librarySyncToken: Date? = nil
    var dossierForCard: ((HeadphoneCard, DeviceRetirement?) -> DeviceDossier?)? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(DeviceLifecycleStore.self) private var lifecycleStore: DeviceLifecycleStore?
    @Environment(DeviceColorStore.self) private var colorStore: DeviceColorStore?

    @State private var firstID: String
    @State private var secondID: String
    @State private var period: DossierPeriod = .all
    @State private var selectedHour: Int? = nil
    @State private var cachedDossiers: [String: DeviceDossier] = [:]
    @State private var cachedRevision: DossierCacheKey? = nil

    private struct DossierCacheKey: Equatable {
        let firstID: String
        let secondID: String
        let firstRetirement: DeviceRetirement?
        let secondRetirement: DeviceRetirement?
        let librarySyncToken: Date?
        let isSampleData: Bool
    }

    init(
        cards: [HeadphoneCard],
        initialFirstID: String? = nil,
        isSampleData: Bool = false,
        librarySyncToken: Date? = nil,
        dossierForCard: ((HeadphoneCard, DeviceRetirement?) -> DeviceDossier?)? = nil
    ) {
        self.cards = cards
        self.initialFirstID = initialFirstID
        self.isSampleData = isSampleData
        self.librarySyncToken = librarySyncToken
        self.dossierForCard = dossierForCard

        let resolvedFirst = cards.first(where: { $0.id == initialFirstID })?.id ?? cards.first?.id ?? ""
        let resolvedSecond = cards.first(where: { $0.id != resolvedFirst })?.id ?? resolvedFirst
        _firstID = State(initialValue: resolvedFirst)
        _secondID = State(initialValue: resolvedSecond)
    }

    private var resolvedLanguage: AppLanguage {
        AppLanguage.systemResolved(preferredLanguages: [locale.identifier])
    }

    private var displayNames: [String: String] {
        PairComparison.displayNames(for: cards, isSampleData: isSampleData, language: resolvedLanguage)
    }

    private var resolvedPair: (HeadphoneCard, HeadphoneCard)? {
        guard cards.count >= 2 else { return nil }
        let first = cards.first(where: { $0.id == firstID }) ?? cards[0]
        let second = cards.first(where: { $0.id == secondID && $0.id != first.id })
            ?? cards.first(where: { $0.id != first.id })
            ?? cards[1]
        return (first, second)
    }

    private var currentCacheKey: DossierCacheKey? {
        guard let (a, b) = resolvedPair else { return nil }
        return DossierCacheKey(
            firstID: a.id,
            secondID: b.id,
            firstRetirement: lifecycleStore?.retirement(for: a),
            secondRetirement: lifecycleStore?.retirement(for: b),
            librarySyncToken: librarySyncToken,
            isSampleData: isSampleData
        )
    }

    private func buildDossier(for card: HeadphoneCard, retirement: DeviceRetirement?) -> DeviceDossier? {
        if let real = dossierForCard?(card, retirement) {
            return real
        }
        if isSampleData {
            return DeviceDossier.sample(for: card, retirement: retirement)
        }
        return nil
    }

    private func refreshDossiersIfNeeded() {
        guard let (a, b) = resolvedPair, let key = currentCacheKey else { return }
        guard cachedRevision != key else { return }
        var next = cachedDossiers
        if cachedRevision?.librarySyncToken != key.librarySyncToken || cachedRevision?.isSampleData != key.isSampleData {
            next.removeAll()
        }
        // Rebuild only when an entry is absent or its retirement metadata changed.
        if next[a.id]?.retirement != key.firstRetirement || next[a.id] == nil {
            next[a.id] = buildDossier(for: a, retirement: key.firstRetirement)
        }
        if next[b.id]?.retirement != key.secondRetirement || next[b.id] == nil {
            next[b.id] = buildDossier(for: b, retirement: key.secondRetirement)
        }
        cachedDossiers = next
        cachedRevision = key
    }

    private var comparison: PairComparison? {
        guard let (a, b) = resolvedPair,
              let dossierA = cachedDossiers[a.id],
              let dossierB = cachedDossiers[b.id] else { return nil }
        let names = displayNames
        return PairComparison(
            firstCard: a,
            firstName: names[a.id] ?? a.nickname,
            firstDossier: dossierA,
            secondCard: b,
            secondName: names[b.id] ?? b.nickname,
            secondDossier: dossierB,
            period: period,
            language: resolvedLanguage
        )
    }

    var body: some View {
        NavigationStack {
            Group {
                if cards.count < 2 {
                    ContentUnavailableView(
                        "Need two headphones",
                        systemImage: "headphones",
                        description: Text("Connect at least two headphones to compare their listening habits side by side.")
                    )
                } else if let comparison {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            pairSelectorBar(comparison)
                            periodPicker
                            roleSplitCard(comparison)
                            rhythmOverlayCard(comparison)
                            taleOfTheTapeCard(comparison)
                        }
                        .frame(maxWidth: 620)
                        .padding(.horizontal, 18)
                        .padding(.top, 10)
                        .padding(.bottom, 32)
                        .frame(maxWidth: .infinity)
                    }
                    .scrollIndicators(.hidden)
                } else if cachedRevision == currentCacheKey {
                    ContentUnavailableView(
                        "Listening history unavailable",
                        systemImage: "heart.text.square",
                        description: Text("Connect Apple Health to load listening history for these headphones.")
                    )
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .foregroundStyle(Theme.primaryText)
            .background(Theme.canvas.ignoresSafeArea())
            .navigationTitle("Compare Pairs")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .onAppear {
            refreshDossiersIfNeeded()
        }
        .onChange(of: currentCacheKey) { _, _ in
            refreshDossiersIfNeeded()
        }
        .onChange(of: period) { _, _ in
            selectedHour = nil
        }
        .onChange(of: firstID) { _, _ in
            selectedHour = nil
        }
        .onChange(of: secondID) { _, _ in
            selectedHour = nil
        }
    }

    // MARK: - Pair Selector & Period Picker

    private func pairSelectorBar(_ comparison: PairComparison) -> some View {
        let isAX = dynamicTypeSize.isAccessibilitySize
        let layout = isAX
            ? AnyLayout(VStackLayout(alignment: .center, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 2))

        return layout {
            pairMenu(
                side: .first,
                current: comparison.first,
                accent: PairComparisonPalette.first(colorScheme)
            )

            Button {
                withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) {
                    let prevFirst = comparison.first.card.id
                    firstID = comparison.second.card.id
                    secondID = prevFirst
                }
            } label: {
                Image(systemName: "arrow.left.arrow.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.primaryText)
                    .frame(width: 34, height: 34)
                    .background(Theme.card, in: Circle())
                    .overlay(Circle().strokeBorder(Theme.controlStroke, lineWidth: 1))
                    .shadow(color: Theme.cardShadow.opacity(0.6), radius: 4, y: 1.5)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(EarprintPressStyle())
            .sensoryFeedback(.selection, trigger: firstID)
            .accessibilityLabel("Swap headphones")

            pairMenu(
                side: .second,
                current: comparison.second,
                accent: PairComparisonPalette.second(colorScheme)
            )
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func pairMenu(
        side: PairComparison.Side,
        current: PairComparison.SideSummary,
        accent: Color
    ) -> some View {
        let names = displayNames
        return Menu {
            ForEach(cards) { candidate in
                let label = names[candidate.id] ?? candidate.nickname
                let isSelected = candidate.id == current.card.id
                Button {
                    select(candidateID: candidate.id, for: side, currentFirst: firstID, currentSecond: secondID)
                } label: {
                    if isSelected {
                        Label(label, systemImage: "checkmark")
                    } else {
                        Label(label, systemImage: candidate.symbol)
                    }
                }
            }
        } label: {
            let isAX = dynamicTypeSize.isAccessibilitySize
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    pairAvatar(card: current.card, accent: accent)
                    Spacer(minLength: 4)
                    if current.isRetired {
                        Text("Vaulted")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Theme.secondaryText)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Theme.surfaceFill, in: Capsule())
                    }
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Theme.tertiaryText)
                        .accessibilityHidden(true)
                }

                Spacer(minLength: 0)

                VStack(alignment: .leading, spacing: 2) {
                    Text(current.displayName)
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(Theme.primaryText)
                        .lineLimit(isAX ? 2 : 1)
                        .minimumScaleFactor(0.85)
                        .frame(minHeight: isAX ? nil : 16, alignment: .bottomLeading)
                        .multilineTextAlignment(.leading)
                    Text(current.totalMinutes > 0 ? current.totalMinutes.minutesText(in: resolvedLanguage) : "—")
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.secondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(accent.opacity(colorScheme == .light ? 0.34 : 0.42), lineWidth: 1.1)
            )
            .shadow(color: Theme.cardShadow.opacity(0.65), radius: 6, y: 2)
        }
        .buttonStyle(EarprintPressStyle())
        .accessibilityLabel(LocalizedStringKey(side == .first ? "First headphone" : "Second headphone"))
        .accessibilityValue(current.displayName)
    }

    private func pairAvatar(card: HeadphoneCard, accent: Color) -> some View {
        ZStack {
            Circle()
                .fill(accent.opacity(colorScheme == .light ? 0.12 : 0.18))
                .frame(width: 28, height: 28)
                .overlay(Circle().strokeBorder(accent.opacity(0.32), lineWidth: 1))
            if card.modelKey.hasDedicatedModel {
                HeadphoneArtwork(
                    card: card,
                    colorOption: colorStore?.selectedColor(for: card),
                    showsChargingCase: false,
                    showsShadow: false
                )
                .frame(width: 20, height: 20)
            } else {
                Image(systemName: card.symbol)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(accent)
            }
        }
        .accessibilityHidden(true)
    }

    private func select(
        candidateID: String,
        for side: PairComparison.Side,
        currentFirst: String,
        currentSecond: String
    ) {
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.22)) {
            switch side {
            case .first:
                if candidateID == currentSecond {
                    secondID = currentFirst
                }
                firstID = candidateID
            case .second:
                if candidateID == currentFirst {
                    firstID = currentSecond
                }
                secondID = candidateID
            }
        }
    }

    private var periodPicker: some View {
        Picker("Comparison Period", selection: $period) {
            ForEach(DossierPeriod.allCases) { p in
                Text(LocalizedStringKey(p.title)).tag(p)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .sensoryFeedback(.selection, trigger: period)
    }

    // MARK: - Role Split Card

    private func roleSplitCard(_ comparison: PairComparison) -> some View {
        let colorA = PairComparisonPalette.first(colorScheme)
        let colorB = PairComparisonPalette.second(colorScheme)
        let isAX = dynamicTypeSize.isAccessibilitySize
        let pillLayout = isAX
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Role Split")
                    .font(.headline.weight(.bold))
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                Text(LocalizedStringKey(period.windowTitle))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.secondaryText)
            }

            pillLayout {
                rolePill(
                    name: comparison.first.displayName,
                    role: comparison.first.role,
                    color: colorA,
                    side: .first
                )
                rolePill(
                    name: comparison.second.displayName,
                    role: comparison.second.role,
                    color: colorB,
                    side: .second
                )
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: comparison.roleSplit.headline)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                Text(verbatim: comparison.roleSplit.detail)
                    .font(.footnote)
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .elevatedCard(cornerRadius: 22, padding: 16)
    }

    private func rolePill(
        name: String,
        role: PairComparison.ListeningRole,
        color: Color,
        side: PairComparison.Side
    ) -> some View {
        HStack(spacing: 6) {
            sideMarker(side: side, color: color)
            Image(systemName: role.symbol)
                .font(.caption.weight(.semibold))
                .foregroundStyle(color)
                .accessibilityHidden(true)
            Text(LocalizedStringKey(role.title))
                .font(.caption.weight(.bold))
                .foregroundStyle(Theme.primaryText)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(color.opacity(colorScheme == .light ? 0.09 : 0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(color.opacity(0.24), lineWidth: 0.75)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name): \(resolvedLanguage.text(role.title))")
    }

    // MARK: - 24-Hour DayClock Overlay Card

    private func rhythmOverlayCard(_ comparison: PairComparison) -> some View {
        let colorA = PairComparisonPalette.first(colorScheme)
        let colorB = PairComparisonPalette.second(colorScheme)
        let activeHour = selectedHour ?? comparison.defaultHighlightedHour

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("24-Hour Rhythm")
                        .font(.headline.weight(.bold))
                        .accessibilityAddTraits(.isHeader)
                    Text("Tap or hold and drag the ring to compare any hour")
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                }
                Spacer(minLength: 8)
                if selectedHour != nil {
                    Button {
                        selectedHour = nil
                    } label: {
                        Text("Reset")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                            .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }

            DualDayClock(
                comparison: comparison,
                selectedHour: $selectedHour
            )
            .frame(maxWidth: 268)
            .frame(maxWidth: .infinity)

            if let hour = activeHour {
                hourReadoutStrip(comparison: comparison, hour: hour, colorA: colorA, colorB: colorB)
            }
        }
        .elevatedCard(cornerRadius: 22, padding: 16)
    }

    private func hourReadoutStrip(
        comparison: PairComparison,
        hour: Int,
        colorA: Color,
        colorB: Color
    ) -> some View {
        let statA = comparison.first.stats.hours[hour]
        let statB = comparison.second.stats.hours[hour]
        let shareA = Int((comparison.first.hourShares[hour] * 100).rounded())
        let shareB = Int((comparison.second.hourShares[hour] * 100).rounded())
        let isAX = dynamicTypeSize.isAccessibilitySize
        let layout = isAX
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 10))

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(LocalizedStringKey(selectedHour == nil ? "Peak combined hour" : "Selected hour"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.secondaryText)
                Text(DossierFormat.hourLabel(hour))
                    .font(.caption.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.primaryText)
            }

            layout {
                hourCell(
                    name: comparison.first.displayName,
                    stat: statA,
                    sharePct: shareA,
                    color: colorA,
                    side: .first
                )
                hourCell(
                    name: comparison.second.displayName,
                    stat: statB,
                    sharePct: shareB,
                    color: colorB,
                    side: .second
                )
            }
        }
        .padding(12)
        .background(Theme.surfaceFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Theme.hairline, lineWidth: 0.75)
        )
    }

    private func hourCell(
        name: String,
        stat: HourStat,
        sharePct: Int,
        color: Color,
        side: PairComparison.Side
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                sideMarker(side: side, color: color)
                Text(name)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(1)
            }
            if stat.minutes > 0 {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(stat.minutes.minutesText(in: resolvedLanguage))
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.primaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    if stat.averageDecibels > 0 {
                        Text("\(Int(stat.averageDecibels.rounded())) dB(A)")
                            .font(.caption.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(Theme.levelTextColor(db: stat.averageDecibels))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
                Text("\(sharePct)% of this pair's listening")
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundStyle(Theme.tertiaryText)
                    .lineLimit(1)
            } else {
                Text("—")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.tertiaryText)
                Text("No listening at this hour")
                    .font(.caption2)
                    .foregroundStyle(Theme.tertiaryText)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Tale of the Tape Card

    private func taleOfTheTapeCard(_ comparison: PairComparison) -> some View {
        let a = comparison.first
        let b = comparison.second
        let colorA = PairComparisonPalette.first(colorScheme)
        let colorB = PairComparisonPalette.second(colorScheme)
        let dbNote: String? = comparison.decibelDelta.map { delta in
            let rounded = Int(abs(delta).rounded())
            if rounded == 0 {
                return resolvedLanguage.text("Same energy-averaged level")
            }
            let louder = delta > 0 ? a.displayName : b.displayName
            return resolvedLanguage.text("%1$@ +%2$lld dB(A) louder", louder, rounded)
        }

        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Tale of the Tape")
                    .font(.headline.weight(.bold))
                    .accessibilityAddTraits(.isHeader)
                HStack(spacing: 12) {
                    legendChip(name: a.displayName, color: colorA, side: .first)
                    Spacer(minLength: 8)
                    legendChip(name: b.displayName, color: colorB, side: .second)
                }
            }

            VStack(spacing: 14) {
                tapeRow(
                    titleKey: "Listening time",
                    leftName: a.displayName,
                    rightName: b.displayName,
                    leftText: a.hasListening ? a.totalMinutes.minutesText(in: resolvedLanguage) : "—",
                    rightText: b.hasListening ? b.totalMinutes.minutesText(in: resolvedLanguage) : "—",
                    leftValue: a.totalMinutes,
                    rightValue: b.totalMinutes,
                    leftColor: colorA,
                    rightColor: colorB
                )
                tapeDivider
                tapeRow(
                    titleKey: "Active days",
                    leftName: a.displayName,
                    rightName: b.displayName,
                    leftText: a.activeDays > 0 ? "\(a.activeDays)" : "—",
                    rightText: b.activeDays > 0 ? "\(b.activeDays)" : "—",
                    leftValue: Double(a.activeDays),
                    rightValue: Double(b.activeDays),
                    leftColor: colorA,
                    rightColor: colorB
                )
                tapeDivider
                tapeRow(
                    titleKey: "Avg session",
                    leftName: a.displayName,
                    rightName: b.displayName,
                    leftText: a.sessionCount > 0 ? a.averageSessionMinutes.minutesText(in: resolvedLanguage) : "—",
                    rightText: b.sessionCount > 0 ? b.averageSessionMinutes.minutesText(in: resolvedLanguage) : "—",
                    leftValue: a.averageSessionMinutes,
                    rightValue: b.averageSessionMinutes,
                    leftColor: colorA,
                    rightColor: colorB
                )
                tapeDivider
                tapeRow(
                    titleKey: "Longest session",
                    leftName: a.displayName,
                    rightName: b.displayName,
                    leftText: a.longestSessionMinutes > 0 ? a.longestSessionMinutes.minutesText(in: resolvedLanguage) : "—",
                    rightText: b.longestSessionMinutes > 0 ? b.longestSessionMinutes.minutesText(in: resolvedLanguage) : "—",
                    leftValue: a.longestSessionMinutes,
                    rightValue: b.longestSessionMinutes,
                    leftColor: colorA,
                    rightColor: colorB
                )
                tapeDivider
                tapeRow(
                    titleKey: "Avg loudness (Leq)",
                    subtitle: dbNote,
                    leftName: a.displayName,
                    rightName: b.displayName,
                    leftText: a.averageDecibels > 0 ? "\(Int(a.averageDecibels.rounded())) dB(A)" : "—",
                    rightText: b.averageDecibels > 0 ? "\(Int(b.averageDecibels.rounded())) dB(A)" : "—",
                    leftValue: a.averageDecibels,
                    rightValue: b.averageDecibels,
                    fixedScaleMax: 100,
                    leftColor: colorA,
                    rightColor: colorB,
                    leftInk: a.averageDecibels > 0 ? Theme.levelTextColor(db: a.averageDecibels) : Theme.tertiaryText,
                    rightInk: b.averageDecibels > 0 ? Theme.levelTextColor(db: b.averageDecibels) : Theme.tertiaryText
                )
                tapeDivider
                tapeRow(
                    titleKey: "Weekly WHO dose",
                    leftName: a.displayName,
                    rightName: b.displayName,
                    leftText: a.hasListening ? "\(Int((a.weeklyDose * 100).rounded()))%" : "—",
                    rightText: b.hasListening ? "\(Int((b.weeklyDose * 100).rounded()))%" : "—",
                    leftValue: a.hasListening ? Double(Int((a.weeklyDose * 100).rounded())) : 0,
                    rightValue: b.hasListening ? Double(Int((b.weeklyDose * 100).rounded())) : 0,
                    leftColor: colorA,
                    rightColor: colorB
                )
                tapeDivider
                tapeRow(
                    titleKey: "Ear Grade",
                    subtitle: resolvedLanguage.text("Based on recent 30-day listening"),
                    leftName: a.displayName,
                    rightName: b.displayName,
                    leftText: a.grade.hasRecentData ? "\(a.grade.scoreText) · \(resolvedLanguage.text(a.grade.label))" : resolvedLanguage.text("UNGRADED"),
                    rightText: b.grade.hasRecentData ? "\(b.grade.scoreText) · \(resolvedLanguage.text(b.grade.label))" : resolvedLanguage.text("UNGRADED"),
                    leftValue: a.grade.hasRecentData ? a.grade.score : 0,
                    rightValue: b.grade.hasRecentData ? b.grade.score : 0,
                    fixedScaleMax: 10,
                    leftColor: colorA,
                    rightColor: colorB
                )
            }
        }
        .elevatedCard(cornerRadius: 22, padding: 16)
    }

    private var tapeDivider: some View {
        Rectangle().fill(Theme.hairline).frame(height: 1)
    }

    private func legendChip(name: String, color: Color, side: PairComparison.Side) -> some View {
        HStack(spacing: 5) {
            sideMarker(side: side, color: color)
            Text(name)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
    }

    private func tapeRow(
        titleKey: String,
        subtitle: String? = nil,
        leftName: String,
        rightName: String,
        leftText: String,
        rightText: String,
        leftValue: Double,
        rightValue: Double,
        fixedScaleMax: Double? = nil,
        leftColor: Color,
        rightColor: Color,
        leftInk: Color? = nil,
        rightInk: Color? = nil
    ) -> some View {
        let scaleMax = fixedScaleMax ?? max(leftValue, rightValue)
        let leftFrac = scaleMax > 0 ? min(1, max(0, leftValue / scaleMax)) : 0
        let rightFrac = scaleMax > 0 ? min(1, max(0, rightValue / scaleMax)) : 0
        let isAX = dynamicTypeSize.isAccessibilitySize
        let spokenTitle = resolvedLanguage.text(titleKey)
        let spokenSummary: String = if let subtitle {
            "\(spokenTitle): \(leftName) \(leftText), \(rightName) \(rightText). \(subtitle)"
        } else {
            "\(spokenTitle): \(leftName) \(leftText), \(rightName) \(rightText)"
        }

        return VStack(alignment: .leading, spacing: 7) {
            if isAX {
                VStack(alignment: .leading, spacing: 4) {
                    Text(LocalizedStringKey(titleKey))
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.secondaryText)
                    HStack {
                        sideMarker(side: .first, color: leftColor)
                        Text(leftText)
                            .font(.subheadline.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(leftInk ?? Theme.primaryText)
                    }
                    HStack {
                        sideMarker(side: .second, color: rightColor)
                        Text(rightText)
                            .font(.subheadline.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(rightInk ?? Theme.primaryText)
                    }
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(leftText)
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(leftInk ?? Theme.primaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Text(LocalizedStringKey(titleKey))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.secondaryText)
                        .multilineTextAlignment(.center)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)

                    Text(rightText)
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(rightInk ?? Theme.primaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }

            // Symmetrical twin comparative bars extending outward from center.
            GeometryReader { geo in
                let gap: CGFloat = 4
                let half = max(0, (geo.size.width - gap) / 2)
                HStack(spacing: gap) {
                    ZStack(alignment: .trailing) {
                        Capsule().fill(Theme.surfaceFill)
                        if leftFrac > 0 {
                            Capsule()
                                .fill(leftColor)
                                .frame(width: max(6, half * leftFrac))
                        }
                    }
                    .frame(width: half, height: 6)

                    ZStack(alignment: .leading) {
                        Capsule().fill(Theme.surfaceFill)
                        if rightFrac > 0 {
                            Capsule()
                                .fill(rightColor)
                                .frame(width: max(6, half * rightFrac))
                        }
                    }
                    .frame(width: half, height: 6)
                }
            }
            .frame(height: 6)
            .accessibilityHidden(true)

            if let subtitle {
                Text(verbatim: subtitle)
                    .font(.caption2)
                    .foregroundStyle(Theme.tertiaryText)
                    .frame(maxWidth: .infinity, alignment: isAX ? .leading : .center)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenSummary)
    }

    private func sideMarker(side: PairComparison.Side, color: Color) -> some View {
        Group {
            switch side {
            case .first:
                Circle()
                    .fill(color)
                    .frame(width: 7, height: 7)
            case .second:
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(color)
                    .frame(width: 7, height: 7)
                    .rotationEffect(.degrees(45))
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Adaptive Color-Blind-Safe Comparison Palette

enum PairComparisonPalette {
    static func first(_ scheme: ColorScheme) -> Color {
        scheme == .light
            ? Color(red: 0.06, green: 0.36, blue: 0.85)
            : Color(red: 0.34, green: 0.67, blue: 1.00)
    }

    static func second(_ scheme: ColorScheme) -> Color {
        scheme == .light
            ? Color(red: 0.72, green: 0.29, blue: 0.00)
            : Color(red: 1.00, green: 0.64, blue: 0.28)
    }
}

// MARK: - Overlaid 24-Hour Dual DayClock

/// 24-hour dial overlaying two headphones side by side inside each hour wedge.
/// Each pair is scaled to its own peak hour so high-hour and sparse pairs both stay legible.
struct DualDayClock: View {
    let comparison: PairComparison
    @Binding var selectedHour: Int?

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .caption2) private var bezelLabelSize: CGFloat = 11
    @ScaledMetric(relativeTo: .title3) private var centerTitleSize: CGFloat = 20

    var body: some View {
        let colorA = PairComparisonPalette.first(colorScheme)
        let colorB = PairComparisonPalette.second(colorScheme)
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            let outer = size / 2 - 26
            let innerRadius = max(28, outer * 0.58)
            let labelDiameter = max(56, innerRadius * (dynamicTypeSize.isAccessibilitySize ? 1.72 : 1.56))
            ZStack {
                dial(outerRadius: outer, innerRadius: innerRadius, colorA: colorA, colorB: colorB)
                centerLabel(colorA: colorA, colorB: colorB)
                    .frame(width: labelDiameter)
                ForEach([(0, "00"), (6, "06"), (12, "12"), (18, "18")], id: \.0) { hour, label in
                    let angle = (Double(hour) * 15 - 90) * .pi / 180
                    let baseR = outer + 18
                    let r = (hour == 6 || hour == 18) ? baseR + 2 : baseR
                    Text(label)
                        .font(.system(size: min(bezelLabelSize, 13), weight: hour == 0 ? .bold : .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(hour == 0 ? Theme.primaryText.opacity(0.88) : Theme.secondaryText)
                        .position(x: center.x + r * cos(angle), y: center.y + r * sin(angle))
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .contentShape(Circle())
            .onTapGesture { location in
                select(location, center: center, innerRadius: innerRadius, outerRadius: outer, toggle: true)
            }
            .gesture(
                LongPressGesture(minimumDuration: 0.2)
                    .sequenced(before: DragGesture(minimumDistance: 0))
                    .onChanged { value in
                        if case .second(true, let drag?) = value {
                            select(drag.location, center: center, innerRadius: innerRadius, outerRadius: outer, toggle: false)
                        }
                    }
            )
        }
        .aspectRatio(1, contentMode: .fit)
        .sensoryFeedback(.selection, trigger: selectedHour)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("24-hour rhythm comparison")
        .accessibilityValue(accessibilityValue)
        .accessibilityHint("Swipe up or down to inspect hours")
        .accessibilityAdjustableAction { direction in
            selectedHour = EarprintDialMath.adjustedHour(current: selectedHour, direction: direction)
        }
        .dialClearAccessibilityAction(isActive: selectedHour != nil) {
            selectedHour = nil
        }
    }

    private var resolvedLanguage: AppLanguage {
        AppLanguage.systemResolved(preferredLanguages: [locale.identifier])
    }

    private var accessibilityValue: String {
        guard let hour = selectedHour ?? comparison.defaultHighlightedHour else {
            return resolvedLanguage.text("No listening data")
        }
        let aMin = comparison.first.stats.hours[hour].minutes
        let bMin = comparison.second.stats.hours[hour].minutes
        let aText = aMin > 0 ? aMin.minutesText(in: resolvedLanguage) : resolvedLanguage.text("no listening")
        let bText = bMin > 0 ? bMin.minutesText(in: resolvedLanguage) : resolvedLanguage.text("no listening")
        return "\(DossierFormat.hourLabel(hour)): \(comparison.first.displayName) \(aText), \(comparison.second.displayName) \(bText)"
    }

    private func select(_ location: CGPoint, center: CGPoint, innerRadius: CGFloat, outerRadius: CGFloat, toggle: Bool) {
        let dx = location.x - center.x
        let dy = location.y - center.y
        let distance = sqrt(dx * dx + dy * dy)
        if distance < innerRadius || distance > outerRadius + 18 {
            if toggle { selectedHour = nil }
            return
        }
        var degrees = atan2(dy, dx) * 180 / .pi + 90
        if degrees < 0 { degrees += 360 }
        let hour = Int(degrees / 15) % 24
        selectedHour = (toggle && selectedHour == hour) ? nil : hour
    }

    @ViewBuilder
    private func centerLabel(colorA: Color, colorB: Color) -> some View {
        if let hour = selectedHour ?? comparison.defaultHighlightedHour {
            let shareA = Int((comparison.first.hourShares[hour] * 100).rounded())
            let shareB = Int((comparison.second.hourShares[hour] * 100).rounded())
            VStack(spacing: 2) {
                Text(verbatim: resolvedLanguage.text(selectedHour == nil ? "PEAK" : "SELECTED"))
                    .font(.system(size: 10.5, weight: .bold, design: .rounded))
                    .tracking(0.35)
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(1)
                Text(DossierFormat.hourLabel(hour))
                    .font(.system(size: min(max(16, centerTitleSize), 21), weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(1)
                    .contentTransition(reduceMotion ? .identity : .numericText(value: Double(hour)))
                HStack(spacing: 6) {
                    Text("\(shareA)%")
                        .foregroundStyle(colorA)
                    Text("·")
                        .foregroundStyle(Theme.tertiaryText)
                    Text("\(shareB)%")
                        .foregroundStyle(colorB)
                }
                .font(.caption.weight(.bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            }
            .multilineTextAlignment(.center)
            .animation(reduceMotion ? nil : .snappy, value: hour)
        } else {
            Text("No listening yet")
                .font(.caption.weight(.medium))
                .foregroundStyle(Theme.secondaryText)
                .multilineTextAlignment(.center)
        }
    }

    private func dial(
        outerRadius outer: CGFloat,
        innerRadius inner: CGFloat,
        colorA: Color,
        colorB: Color
    ) -> some View {
        let isLight = colorScheme == .light
        let trackFill = isLight ? Color.black.opacity(0.08) : Color.white.opacity(0.09)
        let innerDiscFill = isLight ? Color.black.opacity(0.035) : Color.white.opacity(0.045)
        let highlighted = selectedHour ?? comparison.defaultHighlightedHour

        return Canvas { context, canvasSize in
            let c = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)

            func wedge(startDeg: Double, endDeg: Double, from r0: CGFloat, to r1: CGFloat) -> Path {
                let a0 = Angle.degrees(startDeg - 90)
                let a1 = Angle.degrees(endDeg - 90)
                var p = Path()
                p.addArc(center: c, radius: r1, startAngle: a0, endAngle: a1, clockwise: false)
                p.addArc(center: c, radius: r0, startAngle: a1, endAngle: a0, clockwise: true)
                p.closeSubpath()
                return p
            }

            func fullSector(_ hour: Int, from r0: CGFloat, to r1: CGFloat, gap: Double = 2.0) -> Path {
                wedge(
                    startDeg: Double(hour) * 15 + gap / 2,
                    endDeg: Double(hour + 1) * 15 - gap / 2,
                    from: r0,
                    to: r1
                )
            }

            // Outer day/night bezel + 24 subtle hour tracks.
            var dayBand = Path()
            var nightBand = Path()
            var tracks = Path()
            for hour in 0..<24 {
                let band = fullSector(hour, from: outer + 5.8, to: outer + 8.8, gap: 0.6)
                if hour >= 22 || hour < 4 {
                    nightBand.addPath(band)
                } else {
                    dayBand.addPath(band)
                }
                tracks.addPath(fullSector(hour, from: inner, to: outer, gap: 2.0))
            }
            context.fill(dayBand, with: .color(isLight ? Color.black.opacity(0.08) : Color.white.opacity(0.10)))
            context.fill(nightBand, with: .color(isLight ? Color(red: 0.22, green: 0.28, blue: 0.48).opacity(0.55) : Color(red: 0.52, green: 0.60, blue: 0.88).opacity(0.44)))
            context.fill(tracks, with: .color(trackFill))

            let rMid = (inner + outer) / 2
            context.stroke(
                Path(ellipseIn: CGRect(x: c.x - rMid, y: c.y - rMid, width: rMid * 2, height: rMid * 2)),
                with: .color(isLight ? Color.black.opacity(0.10) : Color.white.opacity(0.12)),
                style: StrokeStyle(lineWidth: 0.75, dash: [3, 3])
            )

            // Paired twin radial bars inside each 15° hour slot: leading half = Pair A, trailing half = Pair B.
            for hour in 0..<24 {
                let baseStart = Double(hour) * 15 + 1.2
                let mid = Double(hour) * 15 + 7.5
                let baseEnd = Double(hour + 1) * 15 - 1.2
                let dimmed = selectedHour != nil && selectedHour != hour

                let tA = CGFloat(comparison.first.normalizedHours[hour])
                if tA > 0 {
                    let r1 = inner + (outer - inner) * max(0.10, tA)
                    let opacity = dimmed ? 0.28 : (0.72 + 0.28 * Double(tA))
                    context.fill(
                        wedge(startDeg: baseStart, endDeg: mid - 0.5, from: inner, to: r1),
                        with: .color(colorA.opacity(opacity))
                    )
                }

                let tB = CGFloat(comparison.second.normalizedHours[hour])
                if tB > 0 {
                    let r1 = inner + (outer - inner) * max(0.10, tB)
                    let opacity = dimmed ? 0.28 : (0.72 + 0.28 * Double(tB))
                    context.fill(
                        wedge(startDeg: mid + 0.5, endDeg: baseEnd, from: inner, to: r1),
                        with: .color(colorB.opacity(opacity))
                    )
                }
            }

            if let highlighted {
                let outline = fullSector(highlighted, from: inner, to: outer, gap: 1.0)
                if selectedHour != nil {
                    let halo = (isLight ? Color.white : Color.black).opacity(0.75)
                    context.stroke(outline, with: .color(halo), style: StrokeStyle(lineWidth: 2.8, lineJoin: .round))
                    context.stroke(outline, with: .color(Theme.primaryText.opacity(0.92)), style: StrokeStyle(lineWidth: 1.6, lineJoin: .round))
                } else {
                    context.stroke(outline, with: .color(Theme.primaryText.opacity(isLight ? 0.65 : 0.80)), style: StrokeStyle(lineWidth: 1.3, lineJoin: .round))
                }
            }

            context.fill(
                Path(ellipseIn: CGRect(x: c.x - (inner - 1), y: c.y - (inner - 1), width: (inner - 1) * 2, height: (inner - 1) * 2)),
                with: .color(innerDiscFill)
            )
        }
    }
}
