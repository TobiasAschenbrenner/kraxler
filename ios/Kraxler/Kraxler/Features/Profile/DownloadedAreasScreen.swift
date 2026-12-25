import SwiftUI

struct DownloadedAreasScreen: View {
    let offlineDownloadsStore: OfflineDownloadsStore
    @Binding var selectedArea: ClimbingArea?
    @Environment(\.cardSections) private var sections
    @State private var pendingRemoval: OfflineAreaManifest?

    var body: some View {
        VStack(spacing: 0) {
            header
            downloadList.clipped()
        }
        .containerBackground(.clear, for: .navigation)
        .tint(KraxlerDesign.accent)
        .toolbar(.hidden, for: .navigationBar)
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

    private var header: some View {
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

    private var downloadList: some View {
        let downloads = offlineDownloadsStore.downloadedManifests.filter { $0.id != pendingRemoval?.id }
        return Group {
            if downloads.isEmpty {
                ContentUnavailableView(
                    "No downloads",
                    systemImage: "icloud.and.arrow.down",
                    description: nil
                )
            } else {
                List(downloads) { manifest in
                    DownloadedAreaRow(
                        manifest: manifest,
                        store: offlineDownloadsStore,
                        open: { selectedArea = manifest.area },
                        remove: { scheduleRemoval(manifest) }
                    )
                    .listRowBackground(sections.tint)
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        if !offlineDownloadsStore.operation(for: manifest.id).isInProgress {
                            Button(role: .destructive) {
                                scheduleRemoval(manifest)
                            } label: {
                                Label("Remove download", systemImage: "trash")
                            }
                            .labelStyle(.iconOnly)
                            .tint(.red)
                            .accessibilityLabel("Remove download")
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
