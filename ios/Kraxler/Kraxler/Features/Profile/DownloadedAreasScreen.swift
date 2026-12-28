import SwiftUI

struct DownloadedAreasScreen: View {
    let offlineDownloadsStore: OfflineDownloadsStore
    @Binding var selectedArea: ClimbingArea?
    @Environment(\.cardSections) private var sections

    var body: some View {
        downloadList
            .scrollingCardHeader { header }
            .cardBackNavigation()
            .cardPageBackground()
            .tint(KraxlerDesign.accent)
            .toolbar(.hidden, for: .navigationBar)
            .task { await offlineDownloadsStore.load() }
    }

    private var header: some View {
        CardHeader(backID: "downloads-back") {
            Text("Downloads")
                .font(KraxlerDesign.navigationTitle)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("downloaded-areas-screen")
            Color.clear.frame(width: KraxlerDesign.controlSize, height: 1)
        }
    }

    private var downloadList: some View {
        let downloads = offlineDownloadsStore.downloadedAreas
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
                        area: area,
                        store: offlineDownloadsStore,
                        open: { selectedArea = area },
                        remove: { remove(area) }
                    )
                    .id(area.id)
                    // A custom row tint replaces the system's swipe background. Give
                    // the floating card the same rounded trailing edge as the full list.
                    .listRowBackground(sections.tint.map { tint in
                        RoundedRectangle(cornerRadius: KraxlerDesign.cardRadius)
                            .fill(tint)
                            .padding(.horizontal, KraxlerDesign.cardContentGap)
                            .padding(.vertical, 3)
                    })
                    .listRowSeparator(sections.tint == nil ? .automatic : .hidden)
                    .listRowSeparatorTint(.primary.opacity(0.18))
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        if offlineDownloadsStore.operation(for: area.id) != .removing {
                            let label = offlineDownloadsStore.hasTransfer(area.id) ? "Cancel download" : "Remove download"
                            // The destructive role slides the trash button across the row.
                            // The store already removes the row as soon as cleanup starts.
                            Button {
                                remove(area)
                            } label: {
                                Label(label, systemImage: "trash")
                            }
                            .labelStyle(.iconOnly)
                            .tint(KraxlerDesign.warning)
                            .accessibilityLabel(Text(label))
                            .accessibilityIdentifier("remove-download-" + area.id)
                        }
                    }
                }
                .cardScrolling(firstRow: downloads.first?.id)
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
        Task { await offlineDownloadsStore.remove(areaID: area.id) }
    }
}
