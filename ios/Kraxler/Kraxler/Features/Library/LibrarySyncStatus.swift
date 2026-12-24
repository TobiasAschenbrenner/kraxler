import SwiftUI

struct LibrarySyncStatus: View {
    let store: PersonalRoutesStore

    var body: some View {
        Group {
            if store.cacheFailed {
                Text("Couldn’t save the Library on this device.")
                    .foregroundStyle(KraxlerDesign.warning)
            } else if store.syncFailed && store.pendingCount > 0 {
                HStack {
                    Text("Couldn’t sync changes.")
                    Button {
                        Task { await store.syncPending() }
                    } label: {
                        Text("Retry")
                            .frame(minWidth: 48, minHeight: 48)
                            .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("library-retry-sync")
                }
            }
        }
        .font(.footnote)
        .padding(.bottom, 4)
    }
}
