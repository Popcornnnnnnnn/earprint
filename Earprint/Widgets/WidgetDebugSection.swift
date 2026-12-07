#if DEBUG
import SwiftUI

/// Debug controls on the Data probe tab: widget snapshot publishing.
struct WidgetDebugSection: View {
    @ObservedObject var library: HeadphoneLibrary
    @Environment(DeviceLifecycleStore.self) private var lifecycleStore: DeviceLifecycleStore?
    @State private var published: Date?

    var body: some View {
        Section {
            Button {
                let combinedSummary = library.summary(forCardID: nil)
                let snapshot: WidgetSnapshot = if let lifecycleStore {
                    WidgetSnapshot.forApp(
                        summary: combinedSummary,
                        allCards: library.cards,
                        lifecycleStore: lifecycleStore,
                        isSample: library.isShowingSampleData,
                        listening: library.snapshot
                    )
                } else {
                    WidgetSnapshot(
                        summary: combinedSummary,
                        cards: library.cards,
                        allCards: library.cards,
                        isSample: library.isShowingSampleData,
                        listening: library.snapshot
                    )
                }
                WidgetPublisher.enqueue(snapshot)
                published = Date()
            } label: {
                Label(published == nil ? "Publish widget snapshot" : "Snapshot published", systemImage: "square.grid.2x2")
            }
        } header: {
            Text("Widgets · debug")
        } footer: {
            Text("Debug-only controls for publishing App Group snapshots using current library data.")
        }
    }
}
#endif
