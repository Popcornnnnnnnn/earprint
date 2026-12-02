import SwiftUI

struct GenericCardsSheet: View {
    let cards: [HeadphoneCard]
    let mintedIDs: Set<String>
    let onSetMinted: (Bool, String) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(cards) { card in
                        Toggle(isOn: Binding(
                            get: { mintedIDs.contains(card.id) },
                            set: { onSetMinted($0, card.id) }
                        )) {
                            Label {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(card.nickname)
                                    if cards.contains(where: { $0.id != card.id && $0.nickname == card.nickname }) {
                                        Text("Card \(card.serial)")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            } icon: {
                                Image(systemName: card.symbol)
                            }
                        }
                    }
                } header: {
                    Text("Mint card")
                } footer: {
                    Text("These cards use generic artwork. Listening history stays in Rings when a card is hidden.")
                }
            }
            .navigationTitle("Other headphones")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
