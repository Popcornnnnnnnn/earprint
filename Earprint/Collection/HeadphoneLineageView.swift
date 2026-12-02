import SwiftUI

struct HeadphoneLineage {
    struct Pair: Identifiable {
        let id: String
        let aliasIDs: [String]
        let name: String
        let searchNames: [String]
        let symbol: String
        let first: Date
        let last: Date
        let recordedDays: Int
        let spanDays: Int?
        let lifetimeMinutes: Double
        let sessionCount: Int
    }

    let pairs: [Pair]
    let bounds: DateInterval?
    private let calendar: Calendar

    init(devices: [DeviceSummary], calendar: Calendar = .current) {
        self.calendar = calendar
        pairs = devices.compactMap { device in
            guard !device.isUnattributed, let first = device.first, let last = device.last, first <= last else {
                return nil
            }
            let firstDay = calendar.startOfDay(for: first)
            let lastDay = calendar.startOfDay(for: last)
            // Sample ends are exclusive. Resolve a day boundary before formatting either date.
            let finalDay = last == lastDay && last > first
                ? calendar.startOfDay(for: last.addingTimeInterval(-1)) : lastDay
            let localDays = Self.recordedDayCount(for: device, calendar: calendar)
            let name = device.isOtherHeadphone ? device.collectionName : device.nickname
            return Pair(
                id: device.id, aliasIDs: device.aliasIDs,
                name: name,
                searchNames: [name, device.model.marketingName] + device.otherNames,
                symbol: device.model.resolvedSymbol,
                first: firstDay, last: finalDay,
                recordedDays: localDays ?? device.dailySeconds.values.count { $0.isFinite && $0 > 0 },
                spanDays: localDays.map { _ in
                    // Noon keeps both endpoints on the same hour when a DST change skips midnight.
                    let start = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: firstDay) ?? firstDay
                    let end = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: finalDay) ?? finalDay
                    return (calendar.dateComponents([.day], from: start, to: end).day ?? 0) + 1
                },
                lifetimeMinutes: device.lifetimeSeconds / 60,
                sessionCount: device.sessionCount
            )
        }
        .sorted { ($0.first, $0.id) < ($1.first, $1.id) }

        if let first = pairs.first?.first, let last = pairs.map(\.last).max(),
           let lastDay = calendar.dateInterval(of: .day, for: last) {
            bounds = DateInterval(start: first, end: lastDay.end)
        } else {
            bounds = nil
        }
    }

    private static func recordedDayCount(for device: DeviceSummary, calendar: Calendar) -> Int? {
        let sessions = device.wearSessions
        let sessionSeconds = sessions.reduce(0) { $0 + $1.minutes * 60 }
        // Older snapshots may only have day totals. Their original time zones cannot be recovered.
        guard !sessions.isEmpty, abs(sessionSeconds - device.lifetimeSeconds) < 0.001 else { return nil }
        var dayCache = DayCache(calendar: calendar)
        var days: Set<Int> = []
        for session in sessions {
            var cursor = session.start
            let end = session.spanEnd ?? session.end
            while cursor < end {
                let day = dayCache.day(containing: cursor)
                guard day.end > cursor else { return nil }
                days.insert(day.key)
                cursor = day.end
            }
        }
        return days.count
    }

    func span(for pair: Pair) -> ClosedRange<Double> {
        guard let bounds, let lastDay = calendar.dateInterval(of: .day, for: pair.last) else { return 0...1 }
        let start = pair.first.timeIntervalSince(bounds.start) / bounds.duration
        let end = lastDay.end.timeIntervalSince(bounds.start) / bounds.duration
        return start...end
    }

    func pair(matching id: String) -> Pair? {
        pairs.first { $0.id == id || $0.aliasIDs.contains(id) }
    }

    func formattedMonth(_ date: Date, locale: Locale) -> String {
        DateText.formatTemplate(date, template: "yMMM", calendar: calendar, locale: locale)
    }

    func formattedMonths(from start: Date, to end: Date, locale: Locale) -> String {
        let formatter = DateIntervalFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateTemplate = "yMMM"
        return formatter.string(from: start, to: end)
    }

    func formattedDay(_ date: Date, locale: Locale) -> String {
        DateText.formatTemplate(date, template: "yMMMd", calendar: calendar, locale: locale)
    }

    func formattedDates(for pair: Pair, locale: Locale) -> String {
        guard pair.first != pair.last else { return formattedDay(pair.first, locale: locale) }
        var style = Date.IntervalFormatStyle(date: .abbreviated, time: .omitted)
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        style.locale = locale
        return style.format(pair.first..<pair.last)
    }
}

struct HeadphoneLineageView: View {
    let lineage: HeadphoneLineage
    var cards: [HeadphoneCard] = []

    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(DeviceLifecycleStore.self) private var lifecycleStore: DeviceLifecycleStore?

    @State private var query = ""
    @State private var isSearchPresented = false
    @State private var scrollPosition = ScrollPosition(idType: String.self)
    @State private var highlightedPairID: String?
    @State private var expandedPairID: String?

    private var visiblePairs: [HeadphoneLineage.Pair] {
        let search = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !search.isEmpty else { return lineage.pairs }
        return lineage.pairs.filter { pair in
            pair.searchNames.contains { $0.localizedStandardContains(search) }
        }
    }

    var body: some View {
        NavigationStack {
            let pairs = visiblePairs
            VStack(spacing: 0) {
                if let bounds = lineage.bounds {
                    timelineScale(bounds)
                        .padding(.horizontal, 14)
                        .frame(maxWidth: 620)
                        .padding(.horizontal, 18)
                        .padding(.top, 8)
                        .padding(.bottom, 12)
                        .frame(maxWidth: .infinity)
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(Theme.hairline).frame(height: 1)
                        }
                }

                if pairs.isEmpty {
                    ContentUnavailableView("No matching headphones", systemImage: "magnifyingglass")
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(pairs) { pair in
                                VStack(spacing: 0) {
                                    if pair.id != pairs.first?.id {
                                        Rectangle()
                                            .fill(Theme.hairline)
                                            .frame(height: 1)
                                            .padding(.horizontal, 14)
                                            .accessibilityHidden(true)
                                    }
                                    pairRow(pair)
                                        .padding(.horizontal, 14)
                                        .background {
                                            if highlightedPairID == pair.id {
                                                Color.accentColor.opacity(0.14)
                                            }
                                        }
                                }
                            }
                        }
                        .scrollTargetLayout()
                        .background(Theme.card)
                        .clipShape(.rect(cornerRadius: 18))
                        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Theme.cardStroke, lineWidth: 1))
                        .frame(maxWidth: 620)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity)
                    }
                    .scrollPosition($scrollPosition)
                    .scrollDismissesKeyboard(.interactively)
                }
            }
            .foregroundStyle(Theme.primaryText)
            .background(Theme.canvasElevated.ignoresSafeArea())
            .navigationTitle("Headphone Lineage")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, isPresented: $isSearchPresented,
                        placement: .navigationBarDrawer(displayMode: .always), prompt: "Find a pair")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func timelineScale(_ bounds: DateInterval) -> some View {
        let last = bounds.end.addingTimeInterval(-1)
        let startMonth = lineage.formattedMonth(bounds.start, locale: locale)
        let endMonth = lineage.formattedMonth(last, locale: locale)
        return VStack(alignment: .leading, spacing: 5) {
            Text("First to last listen")
                .font(.caption)
                .foregroundStyle(Theme.secondaryText)
            ViewThatFits(in: .horizontal) {
                HStack {
                    Text(startMonth).fixedSize()
                    Spacer(minLength: 8)
                    if startMonth != endMonth {
                        Text(endMonth).fixedSize()
                    }
                }
                Text(lineage.formattedMonths(from: bounds.start, to: last, locale: locale))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.caption.weight(.semibold))

            HStack(spacing: 0) {
                Rectangle().frame(width: 1, height: 6)
                Rectangle().frame(height: 1)
                Rectangle().frame(width: 1, height: 6)
            }
            .foregroundStyle(Theme.secondaryText.opacity(0.5))
            .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
    }

    private func pairRow(_ pair: HeadphoneLineage.Pair) -> some View {
        let retirement = lifecycleStore?.retirement(forCardID: pair.id, aliasIDs: pair.aliasIDs)
        let isExpanded = expandedPairID == pair.id
        return VStack(alignment: .leading, spacing: 6) {
            Button {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                    expandedPairID = isExpanded ? nil : pair.id
                }
            } label: {
                pairDetails(pair, isVaulted: retirement != nil, isExpanded: isExpanded)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .accessibilityElement(children: .combine)
            }
            .buttonStyle(.plain)
            .accessibilityValue(isExpanded ? Text("Expanded") : Text("Collapsed"))
            .accessibilityAddTraits(highlightedPairID == pair.id ? .isSelected : [])

            if isExpanded {
                expandedStats(for: pair)
            }

            if let successorID = retirement?.successorCardID {
                if let successor = lineage.pair(matching: successorID) {
                    if successor.id != pair.id {
                        Button {
                            jump(to: successor)
                        } label: {
                            HStack(alignment: .firstTextBaseline) {
                                Label("Passed to \(displayName(for: successor))", systemImage: "arrow.turn.down.right")
                                Spacer(minLength: 8)
                                Image(systemName: "chevron.forward")
                                    .accessibilityHidden(true)
                            }
                            .font(.caption.weight(.semibold))
                            .frame(minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(Color.accentColor)
                        .accessibilityHint("Jumps to this pair in the timeline")
                    }
                } else {
                    Label("Successor unavailable", systemImage: "arrow.turn.down.right")
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 12)
    }

    private func expandedStats(for pair: HeadphoneLineage.Pair) -> some View {
        let language = AppLanguage.systemResolved(preferredLanguages: [locale.identifier])
        return VStack(spacing: 8) {
            LabeledContent("Listening time", value: pair.lifetimeMinutes.minutesText(in: language))
            LabeledContent("Sessions", value: pair.sessionCount.formatted(.number.locale(locale)))
        }
        .font(.subheadline)
        .monospacedDigit()
        .padding(10)
        .background(Theme.surfaceFill, in: .rect(cornerRadius: 10))
    }

    private func jump(to pair: HeadphoneLineage.Pair) {
        query = ""
        isSearchPresented = false
        highlightedPairID = pair.id
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) {
            scrollPosition.scrollTo(id: pair.id, anchor: .center)
        }
    }

    private func pairDetails(_ pair: HeadphoneLineage.Pair, isVaulted: Bool, isExpanded: Bool) -> some View {
        let name = Label {
            Text(displayName(for: pair))
        } icon: {
            Image(systemName: pair.symbol)
                .font(.system(size: 17))
                .frame(width: 24)
                .accessibilityHidden(true)
        }
        .font(.headline)
        let dates = Text(lineage.formattedDates(for: pair, locale: locale))
            .font(.caption)
            .foregroundStyle(Theme.secondaryText)

        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if isVaulted {
                    let badge = Text("Vaulted")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Theme.surfaceFill, in: Capsule())
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            name.fixedSize(horizontal: true, vertical: false)
                            Spacer(minLength: 0)
                            badge.fixedSize(horizontal: true, vertical: false)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            name
                            badge
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    name
                    Spacer(minLength: 0)
                }
                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.secondaryText)
                    .accessibilityHidden(true)
            }

            timelineBar(lineage.span(for: pair), isSingleDay: pair.first == pair.last, isRetired: isVaulted)
            if pair.recordedDays == 0 {
                dates
            } else {
                let days = listeningDays(for: pair).font(.caption.weight(.semibold))
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        dates.fixedSize(horizontal: true, vertical: false)
                        Spacer(minLength: 0)
                        days.fixedSize(horizontal: true, vertical: false)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        dates
                        days
                    }
                }
            }
        }
    }

    private func displayName(for pair: HeadphoneLineage.Pair) -> String {
        guard lineage.pairs.contains(where: { $0.id != pair.id && $0.name == pair.name }),
              let card = cards.first(where: { $0.matches(id: pair.id) }) else { return pair.name }
        return "\(pair.name) · \(card.model) · \(card.serial)"
    }

    private func listeningDays(for pair: HeadphoneLineage.Pair) -> Text {
        if let spanDays = pair.spanDays, spanDays > 1, pair.recordedDays <= spanDays {
            return Text("Listened on \(pair.recordedDays) of \(spanDays) days")
        }
        return Text("\(pair.recordedDays) active days")
    }

    private func timelineBar(_ span: ClosedRange<Double>, isSingleDay: Bool, isRetired: Bool) -> some View {
        GeometryReader { geometry in
            let trackWidth = geometry.size.width
            let rangeWidth = trackWidth * (span.upperBound - span.lowerBound)
            let width = min(trackWidth, isSingleDay ? 7 : max(8, rangeWidth))
            let midpoint = trackWidth * (span.upperBound + span.lowerBound) / 2
            let center = min(trackWidth - width / 2, max(width / 2, midpoint))
            let ink = isRetired ? Theme.secondaryText : Theme.primaryText
            ZStack {
                Capsule().fill(Theme.surfaceFillStrong).frame(height: 2)
                if isSingleDay {
                    Circle().fill(ink)
                        .frame(width: width, height: width)
                        .position(x: center, y: geometry.size.height / 2)
                } else {
                    Capsule()
                        .fill(ink.opacity(0.12))
                        .overlay(Capsule().strokeBorder(ink, lineWidth: 1.5))
                        .frame(width: width)
                        .position(x: center, y: geometry.size.height / 2)
                }
            }
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }
}
