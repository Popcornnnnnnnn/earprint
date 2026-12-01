import SwiftUI

struct HeadphoneLineage {
    struct Pair: Identifiable {
        let id: String
        let aliasIDs: [String]
        let name: String
        let symbol: String
        let first: Date
        let last: Date
        let recordedDays: Int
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
            // Sample ends are exclusive. An end at midnight belongs to the preceding day.
            let lastMoment = Date(timeIntervalSinceReferenceDate: last.timeIntervalSinceReferenceDate.nextDown)
            return Pair(
                id: device.id, aliasIDs: device.aliasIDs, name: device.nickname, symbol: device.model.resolvedSymbol,
                first: first, last: max(first, lastMoment),
                recordedDays: device.dailySeconds.values.count { $0.isFinite && $0 > 0 }
            )
        }
        .sorted { ($0.first, $0.id) < ($1.first, $1.id) }

        if let first = pairs.first?.first, let last = pairs.map(\.last).max(),
           let lastDay = calendar.dateInterval(of: .day, for: last) {
            bounds = DateInterval(start: calendar.startOfDay(for: first), end: lastDay.end)
        } else {
            bounds = nil
        }
    }

    func span(for pair: Pair) -> ClosedRange<Double> {
        guard let bounds, let lastDay = calendar.dateInterval(of: .day, for: pair.last) else { return 0...1 }
        let start = calendar.startOfDay(for: pair.first).timeIntervalSince(bounds.start) / bounds.duration
        let end = lastDay.end.timeIntervalSince(bounds.start) / bounds.duration
        return start...end
    }

    func pair(matching id: String) -> Pair? {
        pairs.first { $0.id == id || $0.aliasIDs.contains(id) }
    }
}

struct HeadphoneLineageView: View {
    let lineage: HeadphoneLineage

    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(DeviceLifecycleStore.self) private var lifecycleStore: DeviceLifecycleStore?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("First and last recorded listening for each pair.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondaryText)
                    if let first = lineage.pairs.first?.first, let last = lineage.pairs.map(\.last).max() {
                        HStack {
                            Text(month(first))
                            Spacer()
                            if month(first) != month(last) {
                                Text(month(last))
                            }
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.secondaryText)
                        .padding(.horizontal, 14)
                        .accessibilityHidden(true)
                    }
                    ForEach(lineage.pairs) { pair in
                        pairRow(pair)
                    }
                }
                .padding(18)
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
            }
            .foregroundStyle(Theme.primaryText)
            .background(Theme.canvasElevated.ignoresSafeArea())
            .navigationTitle("Headphone Lineage")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func pairRow(_ pair: HeadphoneLineage.Pair) -> some View {
        let retirement = lifecycleStore?.retirement(forCardID: pair.id, aliasIDs: pair.aliasIDs)
        let span = lineage.span(for: pair)
        return VStack(alignment: .leading, spacing: 9) {
            Label(pair.name, systemImage: pair.symbol)
                .font(.headline)
            timelineBar(span, isRetired: retirement != nil)
            if Calendar.current.isDate(pair.first, inSameDayAs: pair.last) {
                Text(day(pair.first))
                    .font(.subheadline)
            } else {
                Text("\(day(pair.first)) – \(day(pair.last))")
                    .font(.subheadline)
            }
            if pair.recordedDays > 0 {
                Text("\(pair.recordedDays) active days")
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
            }
            if let successorID = retirement?.successorCardID,
               let successor = lineage.pair(matching: successorID), successor.id != pair.id {
                Label("Passed to \(successor.name)", systemImage: "arrow.turn.down.right")
                    .font(.subheadline.weight(.semibold))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Theme.card, in: .rect(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Theme.cardStroke, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    private func timelineBar(_ span: ClosedRange<Double>, isRetired: Bool) -> some View {
        GeometryReader { geometry in
            let trackWidth = geometry.size.width
            let width = min(trackWidth, max(6, trackWidth * (span.upperBound - span.lowerBound)))
            let offset = min(trackWidth - width, trackWidth * span.lowerBound)
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.primaryText.opacity(0.10))
                Capsule()
                    .fill(isRetired ? Theme.secondaryText : Theme.primaryText)
                    .frame(width: width)
                    .offset(x: offset)
            }
        }
        .frame(height: 7)
        .accessibilityHidden(true)
    }

    private func month(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).year().locale(locale))
    }

    private func day(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).day().year().locale(locale))
    }
}
