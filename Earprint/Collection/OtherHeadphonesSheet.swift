import SwiftUI

struct OtherHeadphonesSheet: View {
    let pairs: [HeadphoneCard]

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(pairs) { pair in
                        Label {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(pair.nickname)
                                if pairs.contains(where: { $0.id != pair.id && $0.nickname == pair.nickname }) {
                                    Text("Pair \(pair.serial)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        } icon: {
                            Image(systemName: pair.symbol)
                        }
                    }
                } footer: {
                    Text("These headphones are tracked in Rings. A dedicated 3D model is required for a Collection card.")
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
