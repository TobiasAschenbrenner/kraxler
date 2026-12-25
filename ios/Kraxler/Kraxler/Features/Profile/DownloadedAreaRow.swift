import SwiftUI

struct DownloadedAreaRow: View {
    let manifest: OfflineAreaManifest
    let store: OfflineDownloadsStore
    let open: () -> Void
    let remove: () -> Void

    private var area: ClimbingArea { manifest.area }
    private var ready: Bool { store.isAvailableOffline(areaID: area.id) }

    var body: some View {
        let operation = store.operation(for: area.id)
        HStack(spacing: KraxlerDesign.controlSpacing) {
            if !ready {
                Image(systemName: "exclamationmark.icloud")
                    .font(.title2)
                    .foregroundStyle(KraxlerDesign.warning)
                    .accessibilityLabel("Download incomplete")
            }

            Button(action: open) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(area.name)
                        .font(.headline)
                    Text(summary)
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    if case .failed(let message) = operation {
                        Text(message)
                            .font(.caption)
                            .foregroundStyle(KraxlerDesign.warning)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!ready || operation == .removing)
            .accessibilityIdentifier("open-download-\(area.id)")

            controls(for: operation)
                .frame(width: KraxlerDesign.controlSize, height: KraxlerDesign.controlSize)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("downloaded-area-\(area.id)")
    }

    private var summary: String {
        let count = manifest.routeCount
        let routes = count == 1 ? "1 route" : "\(count) routes"
        let date = manifest.refreshedAt.formatted(date: .abbreviated, time: .omitted)
        return "\(routes) · Updated \(date)"
    }

    @ViewBuilder
    private func controls(for operation: OfflineDownloadsStore.Operation) -> some View {
        switch operation {
        case .downloading:
            ProgressView(value: store.downloadProgress(for: area.id) ?? 0)
                .progressViewStyle(DownloadRing())
                .accessibilityLabel("Updating \(area.name)")
                .accessibilityIdentifier("download-progress-\(area.id)")
        case .paused:
            Button("Resume") { Task { await store.download(area) } }
        case .removing:
            ProgressView()
                .accessibilityLabel("Removing \(area.name)")
        case .idle, .failed:
            Menu {
                Button(ready ? "Update" : "Complete download", systemImage: "arrow.clockwise") {
                    Task { await store.download(area) }
                }
                Button("Remove", systemImage: "trash", role: .destructive) {
                    remove()
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(KraxlerDesign.controlIcon)
                    .foregroundStyle(.secondary)
                    .frame(width: KraxlerDesign.controlSize, height: KraxlerDesign.controlSize)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .tint(.secondary)
            .accessibilityLabel("Manage \(area.name)")
            .accessibilityIdentifier("download-actions-\(area.id)")
        }
    }
}
