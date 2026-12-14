import SwiftUI

struct DownloadedAreaRow: View {
    let manifest: OfflineAreaManifest
    let store: OfflineDownloadsStore

    private var area: ClimbingArea { manifest.area }
    private var ready: Bool { store.isAvailableOffline(areaID: area.id) }

    var body: some View {
        let operation = store.operation(for: area.id)
        HStack(spacing: KraxlerDesign.controlSpacing) {
            Image(systemName: ready ? "checkmark.icloud" : "exclamationmark.icloud")
                .font(.title2)
                .foregroundStyle(ready ? KraxlerDesign.actionColor : KraxlerDesign.warning)
                .accessibilityLabel(ready ? "Available offline" : "Download incomplete")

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
        case .removing:
            ProgressView()
                .accessibilityLabel("Removing \(area.name)")
        case .idle, .failed:
            Menu {
                Button(ready ? "Update" : "Complete download", systemImage: "arrow.clockwise") {
                    Task { await store.download(area) }
                }
                Button("Remove", systemImage: "trash", role: .destructive) {
                    Task { await store.remove(areaID: area.id) }
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(KraxlerDesign.controlIcon)
                    .foregroundStyle(KraxlerDesign.actionColor)
                    .frame(width: KraxlerDesign.controlSize, height: KraxlerDesign.controlSize)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Manage \(area.name)")
            .accessibilityIdentifier("download-actions-\(area.id)")
        }
    }
}
