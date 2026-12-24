import SwiftUI

struct DownloadedAreasScreen: View {
    let offlineDownloadsStore: OfflineDownloadsStore
    @State private var pendingRemoval: OfflineAreaManifest?

    var body: some View {
        let downloads = offlineDownloadsStore.downloadedManifests.filter { $0.id != pendingRemoval?.id }
        Group {
            if downloads.isEmpty {
                ContentUnavailableView(
                    "No downloads",
                    systemImage: "icloud.and.arrow.down",
                    description: nil
                )
            } else {
                List(downloads) { manifest in
                    DownloadedAreaRow(manifest: manifest, store: offlineDownloadsStore) {
                        scheduleRemoval(manifest)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        if !offlineDownloadsStore.operation(for: manifest.id).isInProgress {
                            Button(role: .destructive) {
                                scheduleRemoval(manifest)
                            } label: {
                                Label("Remove download", systemImage: "trash")
                            }
                            .labelStyle(.iconOnly)
                            .accessibilityIdentifier("remove-download-" + manifest.id)
                        }
                    }
                }
                .cardScrolling()
                .listStyle(.plain)
                .contentMargins(.top, 0, for: .scrollContent)
                .scrollContentBackground(.hidden)
            }
        }
        .containerBackground(.clear, for: .navigation)
        .tint(KraxlerDesign.accent)
        .toolbar(.hidden, for: .navigationBar)
        .safeAreaInset(edge: .top, spacing: 0) {
            CardHeader {
                CardBackButton()
                    .accessibilityIdentifier("downloads-back")
                Spacer()
            }
            .overlay {
                Text("Downloads")
                    .font(KraxlerDesign.navigationTitle)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("downloaded-areas-screen")
            }
            .padding(.top, KraxlerDesign.grabberHeight)
            .padding(.bottom, KraxlerDesign.controlSpacing)
        }
        .safeAreaInset(edge: .bottom) {
            if let pendingRemoval {
                HStack {
                    Text(pendingRemoval.area.name).lineLimit(1)
                    Spacer()
                    Button("Undo") { self.pendingRemoval = nil }
                        .buttonStyle(KraxlerPillButtonStyle())
                        .accessibilityIdentifier("undo-download-removal")
                }
                .padding(.horizontal)
                .padding(.bottom, 8)
            }
        }
        .task { await offlineDownloadsStore.load() }
        .task(id: pendingRemoval?.id) {
            guard let pendingRemoval else { return }
            do { try await Task.sleep(for: .seconds(5)) } catch { return }
            guard self.pendingRemoval?.id == pendingRemoval.id else { return }
            finishRemoval()
        }
        .onDisappear { finishRemoval() }
    }

    private func scheduleRemoval(_ manifest: OfflineAreaManifest) {
        finishRemoval()
        pendingRemoval = manifest
    }

    // Defer removing the map, records and photos until undo expires or the user leaves.
    private func finishRemoval() {
        guard let pendingRemoval else { return }
        self.pendingRemoval = nil
        Task { await offlineDownloadsStore.remove(areaID: pendingRemoval.id) }
    }
}
