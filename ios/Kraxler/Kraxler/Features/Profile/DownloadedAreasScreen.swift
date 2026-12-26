import SwiftUI

struct DownloadedAreasScreen: View {
    let offlineDownloadsStore: OfflineDownloadsStore
    @Binding var selectedArea: ClimbingArea?
    @Environment(\.cardSections) private var sections
    @State private var pendingRemoval: OfflineAreaManifest?

    var body: some View {
        downloadList
            .safeAreaBar(edge: .top, spacing: 0) { header.contentShape(Rectangle()) }
            .scrollEdgeEffectStyle(.soft, for: .top)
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
        let downloads = offlineDownloadsStore.downloadedAreas.filter { $0.id != pendingRemoval?.id }
        return Group {
            if downloads.isEmpty {
                ContentUnavailableView(
                    "No downloads",
                    systemImage: "icloud.and.arrow.down",
                    description: nil
                )
            } else {
                List(downloads) { area in
                    DownloadedAreaRow(
                        area: area, isLastRow: downloads.count > 1 && area.id == downloads.last?.id,
                        store: offlineDownloadsStore,
                        open: { selectedArea = area },
                        remove: { remove(area) }
                    )
                    .listRowBackground(sections.tint)
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        if offlineDownloadsStore.operation(for: area.id) != .removing {
                            let label = offlineDownloadsStore.hasTransfer(area.id) ? "Cancel download" : "Remove download"
                            Button(role: .destructive) {
                                remove(area)
                            } label: {
                                Label(label, systemImage: "trash")
                            }
                            .labelStyle(.iconOnly)
                            .tint(.red)
                            .accessibilityLabel(Text(label))
                            .accessibilityIdentifier("remove-download-" + area.id)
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

    private func remove(_ area: ClimbingArea) {
        if offlineDownloadsStore.hasTransfer(area.id) {
            Task { await offlineDownloadsStore.cancel(area.id) }
            return
        }
        finishRemoval()
        pendingRemoval = offlineDownloadsStore.manifest(for: area.id)
    }

    // Defer removing the map, records and photos until undo expires or the user leaves.
    private func finishRemoval() {
        guard let pendingRemoval else { return }
        self.pendingRemoval = nil
        Task { await offlineDownloadsStore.remove(areaID: pendingRemoval.id) }
    }
}
