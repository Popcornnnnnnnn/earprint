import SwiftUI

struct PairGroupingSheet: View {
    let card: HeadphoneCard
    let records: [PairListeningRecord]
    let mergeCandidates: [HeadphoneCard]
    let onApply: (PairGroupingChange) async -> Bool

    @Environment(\.dismiss) private var dismiss
    @Environment(\.calendar) private var calendar
    @Environment(\.locale) private var locale
    @State private var pending: PairGroupingChange?
    @State private var showConfirmation = false
    @State private var saving = false
    @State private var showError = false

    private var language: AppLanguage { .systemResolved(preferredLanguages: [locale.identifier]) }

    var body: some View {
        NavigationStack {
            List {
                Section("Keep this card") {
                    pairLabel(card)
                }
                if !records.isEmpty {
                    Section {
                        ForEach(records) { record in
                            Button {
                                confirm(.split(cardID: card.id, recordID: record.id))
                            } label: {
                                recordLabel(record.nickname, detail: Text(recordDetail(record)), isAction: true)
                            }
                        }
                    } header: {
                        Text("Separate a listening record")
                    } footer: {
                        Text("The selected record gets its own card. The other records stay together.")
                    }
                }
                if !mergeCandidates.isEmpty {
                    Section {
                        ForEach(mergeCandidates) { other in
                            Button {
                                confirm(.merge(keepID: card.id, otherID: other.id))
                            } label: {
                                pairLabel(other, isAction: true)
                            }
                        }
                    } header: {
                        Text("Merge another card into this one")
                    } footer: {
                        Text("Choose an active pair of the same model. This card keeps its settings and Vault status.")
                    }
                }
            }
            .navigationTitle("Pair Records")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.disabled(saving)
                }
            }
            .disabled(saving)
            .overlay { if saving { ProgressView() } }
            .confirmationDialog("Change pair records?", isPresented: $showConfirmation, presenting: pending) { change in
                switch change {
                case .merge: Button("Merge Cards") { apply(change) }
                case .split: Button("Separate Record") { apply(change) }
                }
            } message: { _ in
                Text("This updates the cards and keeps your original listening records.")
            }
            .alert("Couldn’t update pair records", isPresented: $showError) {
                Button("OK", role: .cancel) { dismiss() }
            } message: {
                Text("Open Pair Records again and choose the records to change.")
            }
        }
        .interactiveDismissDisabled(saving)
    }

    private func pairLabel(_ pair: HeadphoneCard, isAction: Bool = false) -> some View {
        let serial = pair.serial.formatted(.number.grouping(.never).locale(locale))
        return recordLabel(
            pair.nickname,
            detail: Text("Card \(serial) · \(pair.firstMet) · \(pair.lifetimeMinutes.minutesText(in: language))"),
            isAction: isAction
        )
    }

    private func recordLabel(_ name: String, detail: Text, isAction: Bool) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text(name).font(.headline).foregroundStyle(Theme.primaryText)
                detail.font(.subheadline).foregroundStyle(Theme.secondaryText)
            }
            Spacer(minLength: 0)
            if isAction {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.secondaryText)
                    .accessibilityHidden(true)
            }
        }
        .contentShape(Rectangle())
    }

    private func recordDetail(_ record: PairListeningRecord) -> String {
        let serial = record.serial.formatted(.number.grouping(.never).locale(locale))
        let duration = record.minutes.minutesText(in: language)
        let lastMoment = record.last.map { end in
            if let first = record.first, first < end, calendar.startOfDay(for: end) == end {
                return end.addingTimeInterval(-1)
            }
            return end
        }
        let dates = [record.first, lastMoment].compactMap { $0 }.map {
            DateText.formatTemplate($0, template: "yMMMd", calendar: calendar, locale: locale)
        }
        let period = dates.first == dates.last ? dates.first : dates.joined(separator: " – ")
        return language.text("Record %@ · %@", serial, [period, duration].compactMap { $0 }.joined(separator: " · "))
    }

    private func confirm(_ change: PairGroupingChange) {
        pending = change
        showConfirmation = true
    }

    private func apply(_ change: PairGroupingChange) {
        saving = true
        Task {
            let applied = await onApply(change)
            saving = false
            if applied { dismiss() } else { showError = true }
        }
    }
}
