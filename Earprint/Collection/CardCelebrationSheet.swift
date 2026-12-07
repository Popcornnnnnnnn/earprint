import SwiftUI

/// Tactile foil-evolution reveal sheet shown when syncing unlocks a new card or promotes an existing pair's rarity tier.
struct CardCelebrationSheet: View {
    let celebration: CardCelebration
    let card: HeadphoneCard
    var queueIndex: Int = 1
    var queueTotal: Int = 1
    var colorOption: DeviceColorOption? = nil
    let onInspectCard: () -> Void
    let onDismiss: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var revealed = false
    @State private var foilSweep: CGFloat = -1.2

    private var resolvedLanguage: AppLanguage {
        AppLanguage.systemResolved(preferredLanguages: [locale.identifier])
    }

    private var accent: Color {
        celebration.targetRarity.accent(for: colorScheme)
    }

    private var headlineText: String {
        switch celebration.kind {
        case .minted:
            return resolvedLanguage.text("New Card Minted")
        case .tierUp(_, let to):
            return resolvedLanguage.text("Promoted to %@", resolvedLanguage.text(to.displayName))
        }
    }

    private var eyebrowText: String {
        switch celebration.kind {
        case .minted:
            return resolvedLanguage.text("NEW ARRIVAL")
        case .tierUp:
            return resolvedLanguage.text("TIER UP")
        }
    }

    private var subtitleText: String {
        let time = celebration.lifetimeMinutes.minutesText(in: resolvedLanguage)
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
            ScrollView {
                VStack(spacing: 20) {
                    VStack(spacing: 8) {
                        HStack(spacing: 6) {
                            Image(systemName: celebration.kind == .minted ? "sparkles" : "crown.fill")
                                .font(.caption.weight(.bold))
                            Text(verbatim: eyebrowText)
                                .font(.caption.weight(.heavy))
                                .tracking(1.4)
                        }
                        .foregroundStyle(accent)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(accent.opacity(isLight ? 0.12 : 0.18), in: Capsule())
                        .overlay(Capsule().strokeBorder(accent.opacity(0.32), lineWidth: 0.75))

                        Text(verbatim: headlineText)
                            .font(.title2.weight(.bold))
                            .multilineTextAlignment(.center)
                            .foregroundStyle(Theme.primaryText)
                            .accessibilityAddTraits(.isHeader)

                        Text(verbatim: subtitleText)
                            .font(.subheadline)
                            .foregroundStyle(Theme.secondaryText)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.top, 4)

                    // Collector foil card showcase with subtle reveal lift and shimmer sweep.
                    ZStack {
                        CardHorizontalFront(
                            card: card,
                            tilt: revealed ? CGSize(width: 0.18, height: -0.10) : .zero,
                            colorOption: colorOption
                        )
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
                    }

                    if case .tierUp(let from, let to) = celebration.kind {
                        tierEvolutionBar(from: from, to: to)
                    } else {
                        mintSummaryRow
                    }

                    if queueTotal > 1 {
                        Text(resolvedLanguage.text("Reveal %1$lld of %2$lld", queueIndex, queueTotal))
                            .font(.caption.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(Theme.tertiaryText)
                    }

                    VStack(spacing: 10) {
                        Button {
                            onInspectCard()
                        } label: {
                            Label("View Card", systemImage: "rectangle.stack.fill")
                                .font(.subheadline.weight(.bold))
                                .frame(maxWidth: .infinity, minHeight: 50)
                                .foregroundStyle(Theme.invertedText)
                                .background(Theme.invertedFill, in: Capsule())
                        }
                        .buttonStyle(EarprintPressStyle())

                        Button {
                            onDismiss()
                        } label: {
                            Text(LocalizedStringKey(queueIndex < queueTotal ? "Next Reveal" : "Continue"))
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity, minHeight: 46)
                                .foregroundStyle(Theme.primaryText)
                                .background(Theme.card, in: Capsule())
                                .overlay(Capsule().strokeBorder(Theme.controlStroke, lineWidth: 1))
                        }
                        .buttonStyle(EarprintPressStyle())
                    }
                    .padding(.top, 4)
                }
                .frame(maxWidth: 460)
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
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
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: onDismiss)
                }
            }
        }
        .sensoryFeedback(.success, trigger: revealed)
        .onAppear {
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
            Text(verbatim: resolvedLanguage.text(rarity.shortName).uppercased())
                .font(.caption2.weight(.heavy))
                .tracking(0.8)
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(rarity.foil, in: Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(isTarget ? 0.45 : 0.2), lineWidth: isTarget ? 1.1 : 0.75))
            Text(verbatim: threshold)
                .font(.caption2.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(isTarget ? Theme.primaryText : Theme.secondaryText)
        }
        .frame(maxWidth: .infinity)
    }

    private var mintSummaryRow: some View {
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
