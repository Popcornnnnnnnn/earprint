import SwiftUI

/// Assignments only affect presentation. A user can reset to the current HealthKit match.
struct OtherHeadphonesSheet: View {
    let pairs: [HeadphoneCard]
    let assign: (String?, String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(pairs) { pair in
                        NavigationLink {
                            ModelBrowser(pair: pair) { choice in
                                assign(choice, pair.id)
                                dismiss()
                            }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: pair.symbol).frame(width: 32)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(pair.nickname)
                                    if pairs.contains(where: { $0.id != pair.id && $0.nickname == pair.nickname }) {
                                        Text("Pair \(pair.serial)").font(.caption)
                                    }
                                    if pair.modelKey.hasDedicatedModel {
                                        Text(pair.model).font(.footnote).foregroundStyle(.secondary)
                                    } else {
                                        Text("Choose a model").font(.footnote).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                } footer: {
                    Text("Choose a 3D model for each pair. This only changes the card, never your listening history.")
                }
            }
            .navigationTitle("Match headphones")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

extension CollectionModel {
    var previewCard: HeadphoneCard {
        HeadphoneCard(id: "preview-" + id, nickname: model, model: name, symbol: symbol,
                      lifetimeMinutes: 0, sessions: 0, longestMinutes: 0, averageDecibels: 0,
                      firstMet: "", lastUsed: "", serial: 0, grid: ListeningGrid(minutes: [], decibels: []),
                      modelKey: info.key, kind: kind)
    }
}

struct ModelBrowser: View {
    var pair: HeadphoneCard?
    var choose: ((String?) -> Void)?
    @State private var search = ""
    @State private var preview: HeadphoneCard?

    private var selection: String? {
        guard let pair else { return nil }
        return ModelAssignments().values[pair.id]
    }

    var body: some View {
        let matches = CollectionModel.all.filter { $0.matches(search: search) }
        List {
            if let choose, search.isEmpty {
                Section {
                    choice("Automatic matching", icon: "wand.and.stars", id: nil, choose: choose)
                    choice("Generic headphones", icon: "headphones", id: "HeadphoneGeneric", choose: choose)
                    choice("Generic earbuds", icon: "earbuds", id: "EarbudsGeneric", choose: choose)
                }
            }
            Section {
                ForEach(matches) { entry in
                    HStack(spacing: 8) {
                        Button {
                            if let choose { choose(entry.id) } else { preview = entry.previewCard }
                        } label: {
                            HStack(spacing: 12) {
                                HeadphoneArtwork(card: entry.previewCard, showsShadow: false)
                                    .frame(width: 52, height: 52)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(entry.name).font(.subheadline.weight(.semibold))
                                    HStack(spacing: 4) {
                                        if entry.sha256 == nil {
                                            Text("Included")
                                        } else {
                                            Image(systemName: "icloud.and.arrow.down")
                                            Text(ByteCountFormatter.string(fromByteCount: Int64(entry.bytes), countStyle: .file))
                                        }
                                        Text("· " + entry.author).lineLimit(1)
                                    }.font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 0)
                                if entry.id == selection { Image(systemName: "checkmark").foregroundStyle(Color.accentColor) }
                            }
                            .contentShape(Rectangle())
                        }.buttonStyle(.plain)
                        Menu {
                            Button("Preview in 3D", systemImage: "cube") { preview = entry.previewCard }
                            Link(entry.title + " · " + entry.author, destination: entry.source)
                            Link("CC BY 4.0", destination: URL(string: "https://creativecommons.org/licenses/by/4.0/")!)
                        } label: {
                            Image(systemName: "ellipsis.circle").frame(width: 38, height: 44)
                        }
                        .accessibilityLabel("Model details")
                        .buttonStyle(.borderless)
                    }
                }
            } header: {
                Text("3D models")
            } footer: {
                Text("Opening a 3D card downloads its model if needed. Downloads are cached on this device. Models are adapted for scale, materials and performance under CC BY 4.0. Use the menu for the original work and license.")
            }
        }
        .navigationTitle(pair?.nickname ?? AppLanguage.current.text("3D models"))
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search brand or model")
        .overlay {
            if matches.isEmpty && !search.isEmpty { ContentUnavailableView.search(text: search) }
        }
        .fullScreenCover(item: $preview) { card in
            CardDetail(card: card, isModelPreview: true) { preview = nil }
        }
    }

    private func choice(_ title: LocalizedStringKey, icon: String, id: String?, choose: @escaping (String?) -> Void) -> some View {
        Button { choose(id) } label: {
            HStack {
                Label(title, systemImage: icon)
                Spacer()
                if selection == id { Image(systemName: "checkmark").foregroundStyle(Color.accentColor) }
            }
        }.buttonStyle(.plain)
    }
}
