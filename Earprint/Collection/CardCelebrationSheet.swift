import SwiftUI

/// Tactile foil-evolution reveal sheet shown when syncing unlocks a new card or promotes an existing pair's rarity tier.
/// Supports stepping through a multi-reveal batch inside one continuous sheet with zero dismiss/re-present races.
struct CardCelebrationSheet: View {
    let celebrations: [CardCelebration]
    let cardForID: (String) -> HeadphoneCard?
    var colorForCard: ((HeadphoneCard) -> DeviceColorOption?)? = nil
    let onInspectCard: (String) -> Void
    let onDismiss: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var currentIndex = 0
    @State private var revealed = false
    @State private var foilSweep: CGFloat = -1.2

    init(
        celebrations: [CardCelebration],
        cardForID: @escaping (String) -> HeadphoneCard?,
        colorForCard: ((HeadphoneCard) -> DeviceColorOption?)? = nil,
        onInspectCard: @escaping (String) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.celebrations = celebrations
        self.cardForID = cardForID
        self.colorForCard = colorForCard
        self.onInspectCard = onInspectCard
        self.onDismiss = onDismiss
    }

    /// Convenience single-celebration initializer used by previews and tests.
    init(
        celebration: CardCelebration,
        card: HeadphoneCard,
        colorOption: DeviceColorOption? = nil,
        onInspectCard: @escaping () -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.init(
            celebrations: [celebration],
            cardForID: { _ in card },
            colorForCard: { _ in colorOption },
            onInspectCard: { _ in onInspectCard() },
            onDismiss: onDismiss
        )
    }

    private var resolvedLanguage: AppLanguage {
        AppLanguage.systemResolved(preferredLanguages: [locale.identifier])
    }

    private var activeCelebration: CardCelebration? {
        guard celebrations.indices.contains(currentIndex) else { return nil }
        return celebrations[currentIndex]
    }

    private var hasMore: Bool {
        currentIndex + 1 < celebrations.count
    }

    private func cardSnapshot(for celebration: CardCelebration) -> HeadphoneCard? {
        guard var card = cardForID(celebration.cardID) else { return nil }
        // Keep the rendered foil tier & duration aligned with the queued milestone even if later syncs advanced the live card.
        card.lifetimeMinutes = celebration.lifetimeMinutes
        return card
    }

    private func eyebrowColor(for rarity: Rarity) -> Color {
        if colorScheme == .dark {
            return Color.white.opacity(0.92)
        }
        return rarity.accent(for: .light)
    }

    private func headlineText(for celebration: CardCelebration) -> String {
        switch celebration.kind {
        case .minted:
            return resolvedLanguage.text("New Card Minted")
        case .tierUp(_, let to):
            return resolvedLanguage.text("Promoted to %@", resolvedLanguage.text(to.displayName))
        }
    }

    private func eyebrowText(for celebration: CardCelebration) -> String {
        switch celebration.kind {
        case .minted:
            return resolvedLanguage.text("NEW ARRIVAL")
        case .tierUp:
            return resolvedLanguage.text("TIER UP")
        }
    }

    private func subtitleText(for celebration: CardCelebration, card: HeadphoneCard) -> String {
        let time = celebration.lifetimeMinutes
            .minutesText(in: resolvedLanguage)
            .replacingOccurrences(of: " ", with: "\u{00A0}")
        switch celebration.kind {
        case .minted:
            return resolvedLanguage.text("%1$@ joined your Collection with %2$@ recorded.", card.nickname, time)
        case .tierUp(_, let to):
            return resolvedLanguage.text(
                "%1$@ crossed %2$lld hours and evolved into %3$@ foil.",
                card.nickname,
                Int(to.minimumHours),
                resolvedLanguage.text(to.displayName)
            )
        }
    }

    var body: some View {
        let isLight = colorScheme == .light
        NavigationStack {
            Group {
                if let celebration = activeCelebration, let card = cardSnapshot(for: celebration) {
                    let pillTint = celebration.targetRarity.accent(for: colorScheme)
                    ScrollView {
                        VStack(spacing: 22) {
                            VStack(spacing: 8) {
                                HStack(spacing: 6) {
                                    Image(systemName: celebration.kind == .minted ? "sparkles" : "crown.fill")
                                        .font(.caption.weight(.bold))
                                    Text(verbatim: eyebrowText(for: celebration))
                                        .font(.caption.weight(.heavy))
                                        .tracking(1.4)
                                }
                                .foregroundStyle(eyebrowColor(for: celebration.targetRarity))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 5)
                                .background(pillTint.opacity(isLight ? 0.12 : 0.24), in: Capsule())
                                .overlay(Capsule().strokeBorder(pillTint.opacity(isLight ? 0.30 : 0.48), lineWidth: 0.75))

                                Text(verbatim: headlineText(for: celebration))
                                    .font(.title2.weight(.bold))
                                    .multilineTextAlignment(.center)
                                    .foregroundStyle(Theme.primaryText)
                                    .accessibilityAddTraits(.isHeader)

                                Text(verbatim: subtitleText(for: celebration, card: card))
                                    .font(.subheadline)
                                    .foregroundStyle(Theme.secondaryText)
                                    .multilineTextAlignment(.center)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(.top, 12)

                            CardHorizontalFront(
                                card: card,
                                tilt: CGSize(width: 0.18, height: -0.10),
                                colorOption: colorForCard?(card)
                            )
                            .transaction { $0.animation = nil }
                            .overlay {
                                if !reduceMotion {
                                    GeometryReader { geo in
                                        LinearGradient(
                                            colors: [.clear, .white.opacity(0.28), .clear],
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        )
                                        .frame(width: geo.size.width * 0.45, height: geo.size.height * 2.2)
                                        .rotationEffect(.degrees(18))
                                        .position(
                                            x: geo.size.width * (0.5 + foilSweep * 0.9),
                                            y: geo.size.height * 0.5
                                        )
                                        .allowsHitTesting(false)
                                    }
                                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                                }
                            }
                            .shadow(
                                color: celebration.targetRarity.glow.opacity(isLight ? 0.24 : 0.42),
                                radius: revealed ? 22 : 8,
                                y: revealed ? 10 : 4
                            )
                            .scaleEffect(revealed || reduceMotion ? 1 : 0.92)
                            .opacity(revealed || reduceMotion ? 1 : 0.4)

                            if case .tierUp(let from, let to) = celebration.kind {
                                tierEvolutionBar(from: from, to: to)
                            } else {
                                mintSummaryRow(for: celebration)
                            }

                            if celebrations.count > 1 {
                                Text(resolvedLanguage.text("Reveal %1$lld of %2$lld", currentIndex + 1, celebrations.count))
                                    .font(.caption.weight(.semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(Theme.secondaryText)
                            }
                        }
                        .frame(maxWidth: 460)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 16)
                        .frame(maxWidth: .infinity)
                    }
                    .scrollIndicators(.hidden)
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        VStack(spacing: 12) {
                            Button {
                                onInspectCard(celebration.cardID)
                            } label: {
                                Label("View Card", systemImage: "rectangle.stack.fill")
                                    .font(.subheadline.weight(.bold))
                                    .frame(maxWidth: .infinity, minHeight: 50)
                                    .foregroundStyle(Theme.invertedText)
                                    .background(
                                        isLight ? Theme.invertedFill : Color(red: 0.949, green: 0.957, blue: 0.973),
                                        in: Capsule()
                                    )
                            }
                            .buttonStyle(EarprintPressStyle())

                            Button {
                                advanceOrDismiss()
                            } label: {
                                Text(LocalizedStringKey(hasMore ? "Next Reveal" : "Continue"))
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity, minHeight: 50)
                                    .foregroundStyle(Theme.primaryText)
                                    .background(Theme.card, in: Capsule())
                                    .overlay(
                                        Capsule().strokeBorder(
                                            isLight ? Color.black.opacity(0.14) : Theme.controlStroke,
                                            lineWidth: 1
                                        )
                                    )
                            }
                            .buttonStyle(EarprintPressStyle())
                        }
                        .frame(maxWidth: 460)
                        .padding(.horizontal, 20)
                        .padding(.top, 12)
                        .padding(.bottom, 18)
                        .frame(maxWidth: .infinity)
                        .background(
                            Theme.canvas.opacity(0.94)
                                .ignoresSafeArea(edges: .bottom)
                        )
                    }
                    .background {
                        ZStack {
                            Theme.canvas.ignoresSafeArea()
                            RadialGradient(
                                colors: [celebration.targetRarity.glow.opacity(isLight ? 0.14 : 0.24), .clear],
                                center: .top,
                                startRadius: 20,
                                endRadius: 380
                            )
                            .ignoresSafeArea()
                        }
                    }
                } else {
                    Color.clear.onAppear { onDismiss() }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: onDismiss)
                }
            }
        }
        .sensoryFeedback(.success, trigger: currentIndex)
        .sensoryFeedback(.success, trigger: revealed)
        .onAppear { triggerRevealAnimation() }
    }

    private func advanceOrDismiss() {
        if hasMore {
            revealed = false
            foilSweep = -1.2
            withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) {
                currentIndex += 1
            }
            triggerRevealAnimation()
        } else {
            onDismiss()
        }
    }

    private func triggerRevealAnimation() {
        if reduceMotion {
            revealed = true
        } else {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.78)) {
                revealed = true
            }
            withAnimation(.easeInOut(duration: 1.05).delay(0.18)) {
                foilSweep = 1.4
            }
        }
    }

    private func tierEvolutionBar(from: Rarity, to: Rarity) -> some View {
        let isAX = dynamicTypeSize.isAccessibilitySize
        let layout = isAX
            ? AnyLayout(VStackLayout(alignment: .center, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 10))

        return layout {
            tierChip(from, isTarget: false)
            Image(systemName: isAX ? "arrow.down" : "arrow.right")
                .font(.caption.weight(.bold))
                .foregroundStyle(Theme.secondaryText)
                .accessibilityHidden(true)
            tierChip(to, isTarget: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .elevatedCard(cornerRadius: 18, padding: 0)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            resolvedLanguage.text(
                "Upgraded from %1$@ to %2$@",
                resolvedLanguage.text(from.displayName),
                resolvedLanguage.text(to.displayName)
            )
        )
    }

    private func tierChip(_ rarity: Rarity, isTarget: Bool) -> some View {
        let threshold = rarity.minimumHours > 0
            ? resolvedLanguage.text("%lldh+", Int(rarity.minimumHours))
            : resolvedLanguage.text("0h+")
        return VStack(spacing: 4) {
            Text(verbatim: resolvedLanguage.text(rarity.displayName).uppercased())
                .font(.caption2.weight(.heavy))
                .tracking(0.6)
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.82)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .frame(minWidth: 96)
                .background(rarity.foil, in: Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(isTarget ? 0.45 : 0.2), lineWidth: isTarget ? 1.1 : 0.75))
            Text(verbatim: threshold)
                .font(.caption2.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(isTarget ? Theme.primaryText : Theme.secondaryText)
        }
        .frame(maxWidth: .infinity)
    }

    private func mintSummaryRow(for celebration: CardCelebration) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Starting tier")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.secondaryText)
                Text(verbatim: resolvedLanguage.text(celebration.targetRarity.displayName))
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.primaryText)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text("Recorded")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.secondaryText)
                Text(celebration.lifetimeMinutes.minutesText(in: resolvedLanguage))
                    .font(.subheadline.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.primaryText)
            }
        }
        .elevatedCard(cornerRadius: 18, padding: 14)
        .accessibilityElement(children: .combine)
    }
}
