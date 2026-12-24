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
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("library-pending")
                    if store.syncFailed {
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
        }
        .font(.footnote)
        .padding(.bottom, 4)
    }
}
