import SwiftUI

struct LibrarySyncStatus: View {
    let store: PersonalRoutesStore

    var body: some View {
        Group {
            if store.cacheFailed {
                Text("Couldn’t save the Library on this device.")
                    .foregroundStyle(KraxlerDesign.warning)
            } else if store.pendingCount > 0 {
                HStack {
                    Label("\(store.pendingCount) waiting to sync", systemImage: "icloud.and.arrow.up")
                        .foregroundStyle(.secondary)
                    if store.syncFailed {
                        Button("Retry") { Task { await store.syncPending() } }
                            .frame(minHeight: 44)
                            .accessibilityIdentifier("library-retry-sync")
                    }
                }
                .accessibilityIdentifier("library-pending")
            }
        }
        .font(.footnote)
        .padding(.bottom, 4)
    }
}
